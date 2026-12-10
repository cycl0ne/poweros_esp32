// SPDX-License-Identifier: MIT
//! A channel of a frame quantised and its bits counted: the scale factor
//! of each band, the lines in AAC's power law, the best codebook for each
//! band and the sections they make - at an offset the encoder's rate
//! control chooses (`encoder.zig`).
//!
//! **The scale factor** of a band comes from the noise the band may carry
//! (`psy.zig`). A line q stands for |q|^(4/3) 2^((sf - 100) / 4), so
//! with q = (|x| / step)^(3/4), step = 2^((sf - 100) / 4), the error in q
//! is even within a step and its noise in x is about (4/27) step^(3/2)
//! sqrt|x| a line. Summed over a band - the sum of sqrt|x| its `form` -
//! that is the allowed noise when sf = 100 + 8/3 log2(6.75 T / form). The
//! offset adds to every band's: each step of it lets the noise grow by
//! 2^(3/8), 1.1 dB, everywhere at once - but never below the threshold in
//! quiet, which no noise is heard under, so bits a frame has over are not
//! spent on sound nobody hears. A band whose energy is below the noise it
//! may carry is not sent at all.
//!
//! **A line** is floor(|x|^(3/4) / step^(3/4) + 0.4054), its sign kept:
//! rounded a little below the middle, which costs less noise than it
//! saves bits where most values are small. Its magnitude is held to 8191,
//! what an escape can say, by a scale factor no smaller than that needs,
//! and a band's scale factor to 60 from the band before's, what their
//! difference can say.
//!
//! **The codebooks**: each band is counted in the smallest pair of books
//! its largest value fits and the pair after - the larger books cost less
//! for some spreads of values - and a band with nothing in it in book 0,
//! or in any book at the cost of its zeros, which can be cheaper than the
//! section it would end. Sections are then chosen over the bands of each
//! group by the cheapest run: a band either goes on in the section before
//! or starts one of its own (its book and length, 4 + 5 bits for a long
//! window, 4 + 3 for a short one).

const ics = @import("../ics.zig");
const codebook = @import("codebook.zig");

pub const max_bands = ics.max_bands;

/// What a channel of a frame is coded from: its lines, window after
/// window, and each coding band's energy and threshold - group after
/// group, `max_sfb` bands each - with what the scale factor is worked out
/// from.
pub const Source = struct {
    lines: [*]f32,
    /// Each line's |x|^(3/4).
    powered: [*]f32,
    energy: [max_bands]f32 = @splat(0),
    threshold: [max_bands]f32 = @splat(0),
    /// The threshold in quiet, which the offset never takes the
    /// threshold below.
    quiet: [max_bands]f32 = @splat(0),
    /// The sum of sqrt|x| over the band's lines, in every window of its
    /// group; and the largest |x|^(3/4) among them.
    form: [max_bands]f32 = @splat(0),
    peak: [max_bands]f32 = @splat(0),
};

/// A run of bands coded in one book.
pub const Section = struct {
    book: u8,
    length: u8,
};

/// What a channel of a frame is coded as.
pub const Coded = struct {
    /// The quantised lines, window after window.
    quant: [*]i32,
    sf: [max_bands]i16 = @splat(0),
    book: [max_bands]u8 = @splat(0),
    global_gain: u8 = 0,
    /// The sections, group after group, and how many each group has.
    sections: [max_bands]Section = undefined,
    section_count: [8]u8 = @splat(0),
    /// Whether a band holds any value: one that does not and has a book
    /// is coded as its zeros.
    filled: [max_bands]bool = @splat(false),
    /// What the bands cost in each book, a section's book chosen from
    /// them, and which book the band before was in for each.
    cost: [max_bands][12]u32 = undefined,
    came_from: [max_bands][12]u8 = undefined,
};

const never: u32 = 0x3FFF_FFFF;

/// The bits a run of all-zero values takes in each book, a codeword for
/// four lines (books 1 to 4) or two.
fn zeroBits(book: u8) u32 {
    const values = [4]i32{ 0, 0, 0, 0 };
    return codebook.countBits(book, values[0..codebook.dimension(book)]);
}

/// The channel quantised and its sections chosen at `offset`: the bits
/// its stream takes without its window info - the global gain, the
/// sections, the scale factors, the three flags of tools not used, and
/// the lines.
pub fn code(info: *const ics.Info, source: *const Source, offset: i32, coded: *Coded) u32 {
    const max_sfb: usize = info.max_sfb;
    const offsets = info.offsets;
    const loosen = @exp2(0.375 * @as(f32, @floatFromInt(offset)));
    var before: ?i32 = null;
    var window: usize = 0;
    for (0..info.groups) |g| {
        const len: usize = info.group_len[g];
        for (0..max_sfb) |band| {
            const index = g * max_sfb + band;
            const start = offsets[band];
            const end = offsets[band + 1];
            const allowed = @max(source.threshold[index] * loosen, source.quiet[index]);
            var filled = false;
            if (source.energy[index] > allowed and source.form[index] > 0) {
                const ideal = 100.0 + 2.6666667 * @log2(6.75 * allowed / source.form[index]);
                var sf: i32 = @intFromFloat(@round(@max(-1000.0, @min(1000.0, ideal))));
                // No magnitude past what an escape says.
                const lowest: i32 = @as(i32, @intFromFloat(@floor(100.0 + 5.3333333 * @log2(@max(source.peak[index], 1e-30) / 8191.5)))) + 1;
                sf = @max(sf, lowest);
                sf = @max(0, @min(255, sf));
                if (before) |last| sf = @max(last - 60, @min(last + 60, sf));
                const scale = @exp2(-0.1875 * @as(f32, @floatFromInt(sf - 100)));
                var largest: u32 = 0;
                for (0..len) |w| {
                    const at = (window + w) * 128;
                    for (start..end) |k| {
                        const raw = source.powered[at + k] * scale + 0.4054;
                        const magnitude: u32 = @intFromFloat(@min(raw, 8191.0));
                        largest = @max(largest, magnitude);
                        const value: i32 = @intCast(magnitude);
                        coded.quant[at + k] = if (source.lines[at + k] < 0) -value else value;
                    }
                }
                if (largest != 0) {
                    filled = true;
                    before = sf;
                    coded.sf[index] = @intCast(sf);
                    costBand(coded, index, window, len, start, end, largest);
                }
            }
            coded.filled[index] = filled;
            if (!filled) {
                for (0..len) |w| @memset(coded.quant[(window + w) * 128 + start ..][0 .. end - start], 0);
                const lines: u32 = @intCast((end - start) * len);
                coded.cost[index][0] = 0;
                for (1..12) |book| {
                    const per = zeroBits(@intCast(book));
                    // Its zeros, and a scale factor the same as the one
                    // before: one bit.
                    coded.cost[index][book] = per * lines / @as(u32, @intCast(codebook.dimension(@intCast(book)))) + 1;
                }
            }
        }
        window += len;
    }
    return chooseSections(info, coded);
}

/// A band's cost in the smallest pair of books its values fit and the
/// pair after; the other books never.
fn costBand(coded: *Coded, index: usize, window: usize, len: usize, start: usize, end: usize, largest: u32) void {
    const row = &coded.cost[index];
    row.* = @splat(never);
    const first = codebook.smallestBook(largest);
    const last: u8 = if (first == 11) 11 else @min(11, first + 3);
    var book = first;
    while (book <= last) : (book += 1) {
        var bits: u32 = 0;
        for (0..len) |w| {
            const at = (window + w) * 128;
            bits += codebook.countBits(book, coded.quant[at + start .. at + end]);
        }
        row[book] = bits;
    }
}

/// The bits a section of `length` bands takes before its lines.
pub fn sectionBits(length: u32, short: bool) u32 {
    const width: u32 = if (short) 3 else 5;
    const escape: u32 = (@as(u32, 1) << @intCast(width)) - 1;
    return 4 + width * (length / escape + 1);
}

/// The sections of each group chosen by their cost, the books and scale
/// factors set from them, and the channel's bits counted.
fn chooseSections(info: *const ics.Info, coded: *Coded) u32 {
    const max_sfb: usize = info.max_sfb;
    const short = info.short();
    const opening: u32 = sectionBits(1, short);
    var total: u32 = 8 + 3; // the global gain; pulses, TNS and gain control: none
    var section_at: usize = 0;
    for (0..info.groups) |g| {
        coded.section_count[g] = 0;
        if (max_sfb == 0) continue;
        const first = g * max_sfb;
        // best[book]: the cheapest coding of the bands so far whose last
        // section is in `book`.
        var best: [12]u32 = undefined;
        for (0..12) |book| {
            const own = coded.cost[first][book];
            best[book] = if (own >= never) never else own + opening;
            coded.came_from[first][book] = @intCast(book);
        }
        for (1..max_sfb) |band| {
            const index = first + band;
            var cheapest: u32 = never;
            var cheapest_book: u8 = 0;
            for (0..12) |book| {
                if (best[book] < cheapest) {
                    cheapest = best[book];
                    cheapest_book = @intCast(book);
                }
            }
            var next: [12]u32 = undefined;
            for (0..12) |book| {
                const own = coded.cost[index][book];
                if (own >= never) {
                    next[book] = never;
                    continue;
                }
                const go_on = best[book];
                const anew = cheapest + opening;
                if (go_on <= anew) {
                    next[book] = go_on + own;
                    coded.came_from[index][book] = @intCast(book);
                } else {
                    next[book] = anew + own;
                    coded.came_from[index][book] = cheapest_book;
                }
            }
            best = next;
        }
        // Back from the cheapest end: each band's book.
        var book: u8 = 0;
        var lowest: u32 = never;
        for (0..12) |candidate| {
            if (best[candidate] < lowest) {
                lowest = best[candidate];
                book = @intCast(candidate);
            }
        }
        var band: usize = max_sfb;
        while (band > 0) {
            band -= 1;
            coded.book[first + band] = book;
            book = coded.came_from[first + band][book];
        }
        // The runs of one book are the sections.
        var start: usize = 0;
        while (start < max_sfb) {
            var stop = start + 1;
            while (stop < max_sfb and coded.book[first + stop] == coded.book[first + start]) stop += 1;
            coded.sections[section_at] = .{ .book = coded.book[first + start], .length = @intCast(stop - start) };
            section_at += 1;
            coded.section_count[g] += 1;
            total += sectionBits(@intCast(stop - start), short);
            start = stop;
        }
    }

    // The scale factors: a band coded as its zeros takes the one before's -
    // the first real band's when none came before.
    const count = @as(usize, info.groups) * max_sfb;
    var gain: ?i32 = null;
    for (0..count) |index| {
        if (coded.book[index] != 0 and coded.filled[index]) {
            gain = coded.sf[index];
            break;
        }
    }
    const global: i32 = gain orelse 100;
    coded.global_gain = @intCast(global);
    var last: i32 = global;
    for (0..count) |index| {
        const book = coded.book[index];
        if (book == 0) continue;
        if (!coded.filled[index]) coded.sf[index] = @intCast(last);
        const difference = @as(i32, coded.sf[index]) - last;
        total += codebook.scalefactorBits(difference);
        last = coded.sf[index];
        total += coded.cost[index][book] - @as(u32, if (coded.filled[index]) 0 else 1);
    }
    return total;
}
