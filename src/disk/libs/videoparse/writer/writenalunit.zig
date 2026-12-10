// SPDX-License-Identifier: MIT
//! WriteNalUnit: an RBSP made a NAL unit of H.264 or HEVC - its header,
//! its emulation prevention bytes, and a start code or its length
//! before it.

const sdk = @import("sdk");
const vp = sdk.videoparse;
const VideoParseBase = @import("../videoparse_base.zig").VideoParseBase;

/// Makes a NAL unit of an RBSP, and writes it into a byte buffer.
///
/// SYNOPSIS:
/// ```zig
/// fn WriteNalUnit(base: *VideoParseBase, out: *vp.VideoBits, codec: u32, nal_type: u32, level: u32,
///     rbsp: ?[*]const u8, bytes: u32, flags: u32) i32
/// ```
///
/// SINCE: 1.5. LVO -80.
///
/// INPUTS:
/// - `out`: the buffer, `bit_pos` on a byte: where the unit goes.
/// - `codec`: VPCODEC_H264 or VPCODEC_HEVC.
/// - `nal_type`: nal_unit_type (H264_NAL_*, HEVC_NAL_*).
/// - `level`: H.264's nal_ref_idc, 0 to 3; HEVC's TemporalId, 0 to 6.
/// - `rbsp`, `bytes`: the payload - an RBSP as the write calls make it,
///   or a slice's whole RBSP, its data and trailing bits after its
///   header. It may not overlap `out`'s buffer.
/// - `flags`: what goes before the unit: VPNAL_START_CODE (00 00 00 01),
///   VPNAL_SHORT_START_CODE (00 00 01) or VPNAL_LENGTH (the unit's
///   length in four bytes, the most significant first); none of them
///   for the unit alone.
///
/// RESULT:
/// VPERR_OK, `out.bit_pos` past the unit. VPERR_CORRUPT for a value the
/// header cannot hold, more than one of the flags, a buffer not on a
/// byte, a payload that overlaps it, a payload whose unit would end in
/// a single zero byte; VPERR_UNSUPPORTED for another
/// codec; VPERR_OVERFLOW when the buffer is too small, and
/// `out.overflow` set. On any of them `out` is as it was.
///
/// BEHAVIOR:
/// nal_unit( ) (7.3.1 of either standard): the header - H.264's byte of
/// forbidden_zero_bit, nal_ref_idc and nal_unit_type, HEVC's two of
/// forbidden_zero_bit, nal_unit_type, nuh_layer_id 0 and
/// nuh_temporal_id_plus1 - then the payload with an
/// emulation_prevention_three_byte put after each two zero bytes that a
/// byte of 0 to 3 follows, and after two zero bytes that end it. Each
/// byte of the buffer from `out.bit_pos` on is written whole.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated. The payload and the buffer stay the caller's.
///
/// NOTES:
/// The unit is at most `bytes * 3 / 2 + 7` bytes long, a start code or
/// a length included: a buffer of that size is never too small.
///
/// An RBSP ends in the byte of its stop bit, or in cabac_zero_words,
/// zero bytes in pairs; a unit's last byte is never 0. A payload ending
/// in a zero byte that no other one precedes - or one an escape cut off
/// from the zeros before it - has no unit a reader takes back the same,
/// and is refused.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `WriteH264Sps`, `WriteHevcSps`, `WriteVideoDelimiter`, `WriteObu`
///
/// EXAMPLES:
/// ```zig
/// var stream: [512]u8 = undefined;
/// var out: vp.VideoBits = .{ .buffer = &stream, .size = stream.len };
/// _ = vpb.WriteNalUnit(&out, vp.VPCODEC_H264, vp.h264.H264_NAL_SPS, 3, &rbsp, bits.bit_pos / 8, vp.VPNAL_START_CODE);
/// ```
pub fn WriteNalUnit(_: *VideoParseBase, out: *vp.VideoBits, codec: u32, nal_type: u32, level: u32, rbsp: ?[*]const u8, bytes: u32, flags: u32) i32 {
    var header: [2]u8 = undefined;
    var header_len: u32 = 0;
    switch (codec) {
        vp.VPCODEC_H264 => {
            if (nal_type > 31 or level > 3) return vp.VPERR_CORRUPT;
            header[0] = @intCast(level << 5 | nal_type);
            header_len = 1;
        },
        vp.VPCODEC_HEVC => {
            if (nal_type > 63 or level > 6) return vp.VPERR_CORRUPT;
            header[0] = @intCast(nal_type << 1);
            header[1] = @intCast(level + 1);
            header_len = 2;
        },
        else => return vp.VPERR_UNSUPPORTED,
    }
    const kinds = flags & (vp.VPNAL_START_CODE | vp.VPNAL_SHORT_START_CODE | vp.VPNAL_LENGTH);
    if (@popCount(kinds) > 1 or flags & ~kinds != 0) return vp.VPERR_CORRUPT;
    if (out.bit_pos & 7 != 0) return vp.VPERR_CORRUPT;
    if (bytes != 0 and rbsp == null) return vp.VPERR_CORRUPT;
    const payload: []const u8 = if (bytes == 0) &.{} else rbsp.?[0..bytes];

    // The unit's length: the header, the payload and the bytes put in it.
    var zeros: u32 = if (header[header_len - 1] == 0) 1 else 0;
    var unit_len: u64 = header_len;
    for (payload) |byte| {
        if (zeros >= 2 and byte <= 3) {
            unit_len += 1;
            zeros = 0;
        }
        unit_len += 1;
        zeros = if (byte == 0) zeros + 1 else 0;
    }
    if (zeros == 1) return vp.VPERR_CORRUPT;
    if (zeros >= 2) unit_len += 1;
    const prefix: u32 = if (kinds == vp.VPNAL_SHORT_START_CODE) 3 else if (kinds != 0) 4 else 0;
    if (kinds == vp.VPNAL_LENGTH and unit_len > 0xFFFF_FFFF) return vp.VPERR_CORRUPT;
    const at: u64 = out.bit_pos >> 3;
    const buffer = out.buffer orelse {
        out.overflow = true;
        return vp.VPERR_OVERFLOW;
    };
    if (bytes != 0) {
        const first = @intFromPtr(payload.ptr);
        const last = first + payload.len;
        const out_first = @intFromPtr(buffer);
        if (first < out_first + out.size and out_first < last) return vp.VPERR_CORRUPT;
    }
    if (at + prefix + unit_len > out.size or (at + prefix + unit_len) * 8 > 0xFFFF_FFFF) {
        out.overflow = true;
        return vp.VPERR_OVERFLOW;
    }

    var pos: u32 = @intCast(at);
    switch (kinds) {
        vp.VPNAL_START_CODE, vp.VPNAL_SHORT_START_CODE => {
            if (prefix == 4) {
                buffer[pos] = 0;
                pos += 1;
            }
            buffer[pos] = 0;
            buffer[pos + 1] = 0;
            buffer[pos + 2] = 1;
            pos += 3;
        },
        vp.VPNAL_LENGTH => {
            const len: u32 = @intCast(unit_len);
            buffer[pos] = @truncate(len >> 24);
            buffer[pos + 1] = @truncate(len >> 16);
            buffer[pos + 2] = @truncate(len >> 8);
            buffer[pos + 3] = @truncate(len);
            pos += 4;
        },
        else => {},
    }
    for (header[0..header_len]) |byte| {
        buffer[pos] = byte;
        pos += 1;
    }
    zeros = if (header[header_len - 1] == 0) 1 else 0;
    for (payload) |byte| {
        if (zeros >= 2 and byte <= 3) {
            buffer[pos] = 3;
            pos += 1;
            zeros = 0;
        }
        buffer[pos] = byte;
        pos += 1;
        zeros = if (byte == 0) zeros + 1 else 0;
    }
    if (zeros >= 2) {
        buffer[pos] = 3;
        pos += 1;
    }
    out.bit_pos = pos * 8;
    return vp.VPERR_OK;
}
