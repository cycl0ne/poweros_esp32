// SPDX-License-Identifier: MIT
//! AAC's Huffman codes the other way round: the bits a band's quantised
//! lines take in a spectral codebook, and the codewords written - from
//! the decoder's own tables (`../tables.zig`), each codeword found by its
//! number as `../huffman.zig` takes the number apart.
//!
//! **A codeword's number** is its values written as digits in the book's
//! base, the first value the highest digit: in the books with signs (1, 2,
//! 5, 6) each value plus the book's offset; in the others its magnitude,
//! with a sign bit after the codeword for each value that is not 0. Book
//! 11 holds magnitudes up to 15, and 16 for a larger one, whose escape
//! follows the signs: as many 1s as its width past four, a 0, then the
//! magnitude less its top bit in that width.
//!
//! **The scale factors** are written as their difference from the one
//! before, -60 to 60, by the scale factors' own code.

const tables = @import("../tables.zig");
const Writer = @import("writer.zig").Writer;

/// The largest magnitude each book codes, book 0 (silence) first: book
/// 11 any, through its escape, up to 8191.
pub const largest = [12]u32{ 0, 1, 1, 2, 2, 4, 4, 7, 7, 12, 12, 8191 };

/// The values a codeword of `book` (1 to 11) codes: four or two.
pub fn dimension(book: u8) usize {
    return if (book <= 4) 4 else 2;
}

/// Whether `book`'s codewords carry the values' signs.
fn signed(book: u8) bool {
    return book == 1 or book == 2 or book == 5 or book == 6;
}

/// The smallest book whose values reach `magnitude`: 0 for none at all.
pub fn smallestBook(magnitude: u32) u8 {
    if (magnitude == 0) return 0;
    if (magnitude <= 1) return 1;
    if (magnitude <= 2) return 3;
    if (magnitude <= 4) return 5;
    if (magnitude <= 7) return 7;
    if (magnitude <= 12) return 9;
    return 11;
}

/// The codeword's number of the values at `values`, in `book`.
fn number(book: u8, values: [*]const i32) u32 {
    switch (book) {
        1, 2 => {
            var index: u32 = 0;
            for (0..4) |i| index = index * 3 + @as(u32, @intCast(values[i] + 1));
            return index;
        },
        3, 4 => {
            var index: u32 = 0;
            for (0..4) |i| index = index * 3 + @abs(values[i]);
            return index;
        },
        5, 6 => return @as(u32, @intCast(values[0] + 4)) * 9 + @as(u32, @intCast(values[1] + 4)),
        7, 8 => return @abs(values[0]) * 8 + @abs(values[1]),
        9, 10 => return @abs(values[0]) * 13 + @abs(values[1]),
        // An escape's magnitude stands at 16; @min would narrow to the
        // type that holds 16, which 17 times it overflows.
        else => return @as(u32, @min(@abs(values[0]), 16)) * 17 + @as(u32, @min(@abs(values[1]), 16)),
    }
}

/// The width of an escape's magnitude: its top bit's place, 4 at least.
fn escapeWidth(magnitude: u32) u32 {
    return 31 - @as(u32, @clz(magnitude));
}

/// The bits an escape of `magnitude` (16 or more) takes.
pub fn escapeBits(magnitude: u32) u32 {
    const width = escapeWidth(magnitude);
    return (width - 4) + 1 + width;
}

/// The bits `lines` take in `book` (1 to 11): their codewords, signs and
/// escapes. Every magnitude must be within the book's `largest`.
pub fn countBits(book: u8, lines: []const i32) u32 {
    const lengths = tables.spectral_bits[book - 1];
    const step = dimension(book);
    var total: u32 = 0;
    var at: usize = 0;
    if (signed(book)) {
        while (at < lines.len) : (at += step) total += lengths[number(book, lines.ptr + at)];
        return total;
    }
    while (at < lines.len) : (at += step) {
        total += lengths[number(book, lines.ptr + at)];
        for (lines[at..][0..step]) |value| {
            if (value == 0) continue;
            total += 1;
            const magnitude = @abs(value);
            if (book == 11 and magnitude >= 16) total += escapeBits(magnitude);
        }
    }
    return total;
}

/// `lines` written in `book` (1 to 11), as `countBits` counts them.
pub fn writeLines(w: *Writer, book: u8, lines: []const i32) void {
    const codes = tables.spectral_codes[book - 1];
    const lengths = tables.spectral_bits[book - 1];
    const step = dimension(book);
    var at: usize = 0;
    while (at < lines.len) : (at += step) {
        const index = number(book, lines.ptr + at);
        w.put(codes[index], lengths[index]);
        if (signed(book)) continue;
        for (lines[at..][0..step]) |value| {
            if (value != 0) w.bit(value < 0);
        }
        if (book != 11) continue;
        for (lines[at..][0..2]) |value| {
            const magnitude = @abs(value);
            if (magnitude < 16) continue;
            const width = escapeWidth(magnitude);
            w.put((@as(u32, 1) << @intCast(width - 4)) - 1, width - 4);
            w.bit(false);
            w.put(magnitude - (@as(u32, 1) << @intCast(width)), width);
        }
    }
}

/// The bits a scale factor's difference from the one before takes.
pub fn scalefactorBits(difference: i32) u32 {
    return tables.scalefactor_bits[@intCast(difference + 60)];
}

pub fn writeScalefactor(w: *Writer, difference: i32) void {
    const index: usize = @intCast(difference + 60);
    w.put(tables.scalefactor_codes[index], tables.scalefactor_bits[index]);
}

test "lines written in every book read back by the decoder's tables, in the bits counted" {
    const std = @import("std");
    const Bits = @import("../bits.zig").Bits;
    const huffman = @import("../huffman.zig");
    var random = std.Random.DefaultPrng.init(0x5eed);
    const rng = random.random();
    var buffer: [4096]u8 = undefined;
    for (1..12) |book_index| {
        const book: u8 = @intCast(book_index);
        var lines: [64]i32 = undefined;
        for (&lines) |*line| {
            const top: i32 = @intCast(if (book == 11) 3000 else largest[book]);
            line.* = rng.intRangeAtMost(i32, -top, top);
            // Small values mostly, as a spectrum has them; escapes too.
            if (book == 11 and rng.boolean()) line.* = @divTrunc(line.*, 200);
        }
        var w: Writer = .{ .bytes = &buffer, .room = buffer.len };
        writeLines(&w, book, &lines);
        try std.testing.expectEqual(@as(usize, countBits(book, &lines)), w.at);
        var bits: Bits = .{ .bytes = buffer[0..w.length()] };
        const step = dimension(book);
        var at: usize = 0;
        while (at < lines.len) : (at += step) {
            const values = huffman.spectralValues(book, &bits).?;
            var out: [4]i32 = .{ values[0], values[1], values[2], values[3] };
            if (!huffman.books[book - 1].signed) {
                for (out[0..step]) |*v| {
                    if (v.* != 0 and bits.bit()) v.* = -v.*;
                }
            }
            if (book == 11) {
                for (out[0..2]) |*v| {
                    if (v.* == 16 or v.* == -16) {
                        var width: u5 = 4;
                        while (bits.bit()) width += 1;
                        const magnitude: i32 = @intCast((@as(u32, 1) << width) + bits.read(width));
                        v.* = if (v.* < 0) -magnitude else magnitude;
                    }
                }
            }
            try std.testing.expectEqualSlices(i32, lines[at..][0..step], out[0..step]);
        }
        try std.testing.expectEqual(w.at, bits.at);
    }
    // Every scale factor difference.
    var w: Writer = .{ .bytes = &buffer, .room = buffer.len };
    var counted: u32 = 0;
    var difference: i32 = -60;
    while (difference <= 60) : (difference += 1) {
        writeScalefactor(&w, difference);
        counted += scalefactorBits(difference);
    }
    try std.testing.expectEqual(@as(usize, counted), w.at);
    var bits: Bits = .{ .bytes = buffer[0..w.length()] };
    difference = -60;
    while (difference <= 60) : (difference += 1) {
        try std.testing.expectEqual(@as(?u16, @intCast(difference + 60)), huffman.scalefactor.decode(&bits));
    }
}
