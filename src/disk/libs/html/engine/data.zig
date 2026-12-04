// SPDX-License-Identifier: MPL-2.0
//! A `data:` address's bytes, as the Fetch standard's data: URL
//! processor reads them: what follows the first comma percent-decoded,
//! and where the part before it ends in `;base64` - in any case, white
//! space around it - read as forgiving base64 (the Infra standard's):
//! ASCII white space passed over, a length of 1 more than a multiple of
//! 4 refused, the `=` at the end taken or left out. A page's pictures,
//! sheets and inline SVG pictures are had from them so, by the program
//! and htmlcompare alike.
//!
//! No memory of its own: `room` says how much the bytes may take - no
//! more than the address -, `decode` writes them into the caller's.

const std = @import("std");
const ascii = std.ascii;
const mem = std.mem;

const white = " \t\n\r\x0C";

/// The address with the white space around it taken off, where it is a
/// `data:` address with a comma; null where it is not.
fn split(address: []const u8) ?struct { head: []const u8, body: []const u8 } {
    const trimmed = mem.trim(u8, address, white);
    if (trimmed.len < 5 or !ascii.eqlIgnoreCase(trimmed[0..5], "data:")) return null;
    const comma = mem.indexOfScalarPos(u8, trimmed, 5, ',') orelse return null;
    return .{ .head = trimmed[5..comma], .body = trimmed[comma + 1 ..] };
}

/// Whether `address` is a `data:` address.
pub fn isData(address: []const u8) bool {
    const trimmed = mem.trimStart(u8, address, white);
    return trimmed.len >= 5 and ascii.eqlIgnoreCase(trimmed[0..5], "data:");
}

/// The most bytes `address`'s data decodes to: room enough for
/// `decode`; null where it is no `data:` address.
pub fn room(address: []const u8) ?usize {
    const parts = split(address) orelse return null;
    return parts.body.len;
}

/// Whether the part before the comma ends in `;base64`, spaces around
/// the word taken off.
fn isBase64(head: []const u8) bool {
    const kept = mem.trimEnd(u8, head, white);
    const semicolon = mem.lastIndexOfScalar(u8, kept, ';') orelse return false;
    return ascii.eqlIgnoreCase(mem.trim(u8, kept[semicolon + 1 ..], white), "base64");
}

fn hexValue(c: u8) ?u8 {
    return switch (c) {
        '0'...'9' => c - '0',
        'a'...'f' => c - 'a' + 10,
        'A'...'F' => c - 'A' + 10,
        else => null,
    };
}

fn base64Value(c: u8) ?u6 {
    return switch (c) {
        'A'...'Z' => @intCast(c - 'A'),
        'a'...'z' => @intCast(c - 'a' + 26),
        '0'...'9' => @intCast(c - '0' + 52),
        '+' => 62,
        '/' => 63,
        else => null,
    };
}

/// `address`'s data written into `into` (`room` bytes at least);
/// null where it is no `data:` address, `into` is too small, or its
/// base64 cannot be read.
pub fn decode(address: []const u8, into: []u8) ?[]u8 {
    const parts = split(address) orelse return null;
    if (into.len < parts.body.len) return null;
    // Percent-decoded first: a `%` not followed by two hex digits kept.
    var n: usize = 0;
    var i: usize = 0;
    const body = parts.body;
    while (i < body.len) {
        if (body[i] == '%' and i + 2 < body.len) {
            if (hexValue(body[i + 1])) |high| {
                if (hexValue(body[i + 2])) |low| {
                    into[n] = high * 16 + low;
                    n += 1;
                    i += 3;
                    continue;
                }
            }
        }
        into[n] = body[i];
        n += 1;
        i += 1;
    }
    if (!isBase64(parts.head)) return into[0..n];
    return forgiving(into[0..n]);
}

/// `text` read as forgiving base64, in place: each 4 characters give 3
/// bytes, written over those already read.
fn forgiving(text: []u8) ?[]u8 {
    // White space passed over; the `=` at the end - one or two, where
    // the rest is a multiple of 4 - taken off.
    var length: usize = 0;
    for (text) |c| {
        if (mem.indexOfScalar(u8, white, c) != null) continue;
        text[length] = c;
        length += 1;
    }
    if (length % 4 == 0 and length > 0) {
        if (text[length - 1] == '=') length -= 1;
        if (text[length - 1] == '=') length -= 1;
    }
    if (length % 4 == 1) return null;
    var bits: u32 = 0;
    var held: u5 = 0;
    var n: usize = 0;
    for (text[0..length]) |c| {
        const v = base64Value(c) orelse return null;
        bits = bits << 6 | v;
        held += 6;
        if (held >= 8) {
            held -= 8;
            text[n] = @truncate(bits >> held);
            n += 1;
        }
    }
    return text[0..n];
}

const testing = std.testing;

fn decoded(address: []const u8) ?[]const u8 {
    const S = struct {
        var buffer: [256]u8 = undefined;
    };
    const n = room(address) orelse return null;
    return decode(address, S.buffer[0..n]);
}

test "data: addresses: percent-decoded, base64 as the Infra standard forgives it, others none" {
    try testing.expectEqualStrings("<svg/>", decoded("data:image/svg+xml,%3Csvg/%3E").?);
    try testing.expectEqualStrings("a%zb%4", decoded(" DATA:,a%zb%4").?);
    try testing.expectEqualStrings("hello", decoded("data:text/plain;base64,aGVs bG8=").?);
    try testing.expectEqualStrings("hello", decoded("data:;BASE64 ,aGVsbG8").?);
    try testing.expectEqualStrings("hi", decoded("data:;base64,a%47k=").?);
    try testing.expect(decoded("data:;base64,aGVsb") == null);
    try testing.expect(decoded("data:;base64,a$Vs") == null);
    try testing.expect(decoded("http://example.com/a,b") == null);
    try testing.expect(decoded("data:no comma") == null);
    try testing.expect(isData(" data:x"));
    try testing.expect(!isData("dat"));
    var small: [2]u8 = undefined;
    try testing.expect(decode("data:,abc", &small) == null);
}
