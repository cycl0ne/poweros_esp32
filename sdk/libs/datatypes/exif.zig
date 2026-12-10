// SPDX-License-Identifier: MIT
//! Exif's orientation (TIFF tag 0x0112), read out of a picture's Exif
//! block: which way the camera was held, 1 to 8, as `PDTA_Orientation`
//! takes it. The jpeg, png and webp datatypes read it - JPEG's `APP1`
//! segment, PNG's `eXIf` chunk and WebP's `EXIF` chunk all hold the same
//! TIFF structure.

/// The orientation a TIFF structure's first directory gives, 1 to 8; 1
/// for none, or for one past them or not to be read.
///
/// INPUTS:
/// - `tiff` - the structure, from its byte-order mark (`II` or `MM`).
pub fn orientation(tiff: []const u8) u32 {
    if (tiff.len < 8) return 1;
    const little = if (tiff[0] == 'I' and tiff[1] == 'I') true else if (tiff[0] == 'M' and tiff[1] == 'M') false else return 1;
    if (word(tiff, 2, little) != 42) return 1;
    const first = long(tiff, 4, little);
    if (first > tiff.len or tiff.len - first < 2) return 1;
    const count = word(tiff, first, little);
    var at: usize = first + 2;
    var i: u32 = 0;
    while (i < count and at + 12 <= tiff.len) : ({
        i += 1;
        at += 12;
    }) {
        if (word(tiff, at, little) != 0x0112) continue;
        // A SHORT, one of it, kept in the entry's own four bytes.
        if (word(tiff, at + 2, little) != 3) return 1;
        const value = word(tiff, at + 8, little);
        return if (value >= 1 and value <= 8) value else 1;
    }
    return 1;
}

const std = @import("std");

fn word(b: []const u8, at: usize, little: bool) u32 {
    return if (little) @as(u32, b[at]) | @as(u32, b[at + 1]) << 8 else @as(u32, b[at]) << 8 | b[at + 1];
}

fn long(b: []const u8, at: usize, little: bool) usize {
    return if (little)
        @as(usize, b[at]) | @as(usize, b[at + 1]) << 8 | @as(usize, b[at + 2]) << 16 | @as(usize, b[at + 3]) << 24
    else
        @as(usize, b[at]) << 24 | @as(usize, b[at + 1]) << 16 | @as(usize, b[at + 2]) << 8 | b[at + 3];
}
