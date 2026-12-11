// SPDX-License-Identifier: MIT
//! A frame written in AAC's syntax - ISO/IEC 14496-3 4.4.2 - as the
//! decoder reads it (`../_aac.zig`, `../ics.zig`): a raw data block of a
//! single channel element or a channel pair element, fill elements where
//! the bit rate wants bytes the sound did not, and the end element; and
//! the AudioSpecificConfig a container keeps for the track.
//!
//! **A channel pair** is always written with a common window: both
//! channels share the window sequence, its shape, the bands coded and the
//! grouping, which M/S stereo needs, and which the encoder gives them
//! anyway. Pulses, TNS and gain control are never used: each flag is a 0.

const ics = @import("../ics.zig");
const Writer = @import("writer.zig").Writer;
const quantise = @import("quantise.zig");
const codebook = @import("codebook.zig");

const SCE: u32 = 0;
const CPE: u32 = 1;
const FIL: u32 = 6;
const END: u32 = 7;

/// The bits of ics_info.
pub fn infoBits(info: *const ics.Info) u32 {
    return if (info.short()) 1 + 2 + 1 + 4 + 7 else 1 + 2 + 1 + 6 + 1;
}

/// ics_info: the window sequence and shape, the bands coded, and for
/// short windows their grouping - a bit for each window after the first,
/// set when it is in the group of the one before.
pub fn writeInfo(w: *Writer, info: *const ics.Info) void {
    w.put(0, 1);
    w.put(info.sequence, 2);
    w.put(info.shape, 1);
    if (info.short()) {
        w.put(info.max_sfb, 4);
        var grouping: u32 = 0;
        var window: usize = 0;
        for (0..info.groups) |g| {
            for (0..info.group_len[g]) |n| {
                if (window != 0) grouping = (grouping << 1) | @intFromBool(n != 0);
                window += 1;
            }
        }
        w.put(grouping, 7);
    } else {
        w.put(info.max_sfb, 6);
        w.put(0, 1); // no predictor
    }
}

/// An individual channel stream: the global gain, the window info unless
/// a pair shares it (`with_info`), the sections, the scale factors, the
/// flags of the tools not used, the lines. Writes the bits
/// `quantise.code` counted, and the info's.
pub fn writeChannel(w: *Writer, info: *const ics.Info, with_info: bool, coded: *const quantise.Coded) void {
    w.put(coded.global_gain, 8);
    if (with_info) writeInfo(w, info);
    const short = info.short();
    const width: u32 = if (short) 3 else 5;
    const escape: u32 = (@as(u32, 1) << @intCast(width)) - 1;
    var section: usize = 0;
    for (0..info.groups) |g| {
        for (0..coded.section_count[g]) |_| {
            const one = coded.sections[section];
            section += 1;
            w.put(one.book, 4);
            var length: u32 = one.length;
            while (length >= escape) : (length -= escape) w.put(escape, width);
            w.put(length, width);
        }
    }
    const max_sfb: usize = info.max_sfb;
    const count = @as(usize, info.groups) * max_sfb;
    var last: i32 = coded.global_gain;
    for (0..count) |index| {
        if (coded.book[index] == 0) continue;
        codebook.writeScalefactor(w, @as(i32, coded.sf[index]) - last);
        last = coded.sf[index];
    }
    w.put(0, 3); // pulses, TNS, gain control
    var window: usize = 0;
    for (0..info.groups) |g| {
        const len: usize = info.group_len[g];
        for (0..max_sfb) |band| {
            const book = coded.book[g * max_sfb + band];
            if (book == 0) continue;
            const start = info.offsets[band];
            const end = info.offsets[band + 1];
            for (0..len) |n| {
                const at = (window + n) * 128;
                codebook.writeLines(w, book, coded.quant[at + start .. at + end]);
            }
        }
        window += len;
    }
}

/// The bits of a single channel element whose channel takes
/// `channel_bits`.
pub fn singleBits(info: *const ics.Info, channel_bits: u32) u32 {
    return 3 + 4 + infoBits(info) + channel_bits;
}

pub fn writeSingle(w: *Writer, info: *const ics.Info, coded: *const quantise.Coded) void {
    w.put(SCE, 3);
    w.put(0, 4);
    writeChannel(w, info, true, coded);
}

/// The bits of a channel pair element with a common window, M/S as
/// `ms_present` says (0 none, 1 band by band, 2 all), its channels taking
/// `channel_bits` together.
pub fn pairBits(info: *const ics.Info, ms_present: u32, channel_bits: u32) u32 {
    const flags: u32 = if (ms_present == 1) @as(u32, info.groups) * info.max_sfb else 0;
    return 3 + 4 + 1 + infoBits(info) + 2 + flags + channel_bits;
}

pub fn writePair(w: *Writer, info: *const ics.Info, ms_present: u32, ms: []const bool, left: *const quantise.Coded, right: *const quantise.Coded) void {
    w.put(CPE, 3);
    w.put(0, 4);
    w.put(1, 1); // a common window
    writeInfo(w, info);
    w.put(ms_present, 2);
    if (ms_present == 1) {
        const count = @as(usize, info.groups) * info.max_sfb;
        for (ms[0..count]) |used| w.bit(used);
    }
    writeChannel(w, info, false, left);
    writeChannel(w, info, false, right);
}

/// The bits fill elements of `bytes` bytes take, each element holding up
/// to 269.
pub fn fillBits(bytes: u32) u32 {
    var left = bytes;
    var total: u32 = 0;
    while (left > 0) {
        const count: u32 = @min(left, 269);
        total += 3 + 4 + (if (count >= 15) @as(u32, 8) else 0) + 8 * count;
        left -= count;
    }
    return total;
}

/// Fill elements of `bytes` bytes: an extension of type fill, its
/// nibble 0 and then bytes of 0xA5.
pub fn writeFill(w: *Writer, bytes: u32) void {
    var left = bytes;
    while (left > 0) {
        const count: u32 = @min(left, 269);
        left -= count;
        w.put(FIL, 3);
        if (count >= 15) {
            w.put(15, 4);
            w.put(count - 14, 8);
        } else {
            w.put(count, 4);
        }
        w.put(0, 4); // EXT_FILL
        w.put(0, 4); // its fill nibble
        for (1..count) |_| w.put(0xA5, 8);
    }
}

pub fn writeEnd(w: *Writer) void {
    w.put(END, 3);
    w.alignByte();
}

/// The AudioSpecificConfig of an AAC-LC stream at the rate of index
/// `rate_index` in `channels` channels, into `out`: its bytes, 2.
pub fn audioSpecificConfig(out: []u8, rate_index: u8, channels: u8) u32 {
    var w: Writer = .{ .bytes = out.ptr, .room = out.len };
    w.put(2, 5); // AAC-LC
    w.put(rate_index, 4);
    w.put(channels, 4);
    w.put(0, 1); // frames of 1024
    w.put(0, 1); // no core coder
    w.put(0, 1); // no extension
    w.alignByte();
    return @intCast(w.length());
}
