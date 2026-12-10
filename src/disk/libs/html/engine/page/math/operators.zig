// SPDX-License-Identifier: MIT
//! An operator's properties (`<mo>`, since 1.53): MathML Core's operator
//! dictionary as Chrome has it - Blink's compact table of categories
//! (`mathml_operator_dictionary.cc`, the spec's own encoding), the
//! categories' spaces and flags (`mathml_operator_element.cc`) -, and
//! the `<mo>`'s attributes over it: `form`, `stretchy`, `symmetric`,
//! `largeop` and `movablelimits` as `true` or `false` in any case,
//! `lspace` and `rspace` as a CSS length or a percentage of the
//! dictionary's, `minsize` and `maxsize` as a length or a percentage of
//! the operator's size unstretched. Values Chrome does not take - a
//! named space, a number with no unit, `calc()` - are as if not given.
//!
//! The operator's text is its token's: its text nodes' data, white space
//! and all, none where it holds an element (Blink's `GetTokenContent`).

const std = @import("std");
const css = @import("sdk").css;
const sdk_html = @import("sdk").html;
const seam = @import("../seam.zig");
const flow = @import("../flow.zig");
const box_mod = @import("../box.zig");
const tree = @import("../../tree.zig");
const utf8 = @import("sdk").utility.utf8;
const lengths = @import("lengths.zig");

const Layout = flow.Layout;
const Box = box_mod.Box;
const Node = tree.Node;

/// Where an operator stands in what it is in (MathML Core's 3.2.4.1,
/// worked out by the caller), or as its `form` attribute says.
pub const Form = enum { prefix, infix, postfix };

/// A length the dictionary or an attribute gives a stretched operator's
/// least or greatest size: none (`auto`), 64ths of a pixel, or a
/// percentage of its size unstretched.
pub const Size = union(enum) {
    auto,
    length: i32,
    percent: f32,

    /// The size, `unstretched` for a percentage of it; `auto`'s own
    /// where it is that.
    pub fn of(s: Size, unstretched: i32, auto: i32) i32 {
        return switch (s) {
            .auto => auto,
            .length => |v| v,
            .percent => |p| flow.percentOf(p, unstretched),
        };
    }
};

/// What an operator is laid out by.
pub const Properties = struct {
    /// The form it was looked up in: its attribute's, or the caller's.
    form: Form,
    /// The space before it and after it, in 64ths: never below 0.
    lspace: i32,
    rspace: i32,
    stretchy: bool = false,
    symmetric: bool = false,
    largeop: bool = false,
    movablelimits: bool = false,
    /// Its `accent`, `fence` and `separator` attributes: true where they
    /// are `true`. Chrome lays nothing out by them (an accent is a
    /// `munder`'s or `mover`'s own attribute there).
    accent: bool = false,
    fence: bool = false,
    separator: bool = false,
    minsize: Size = .auto,
    maxsize: Size = .auto,
    /// It stretches up and down - every operator but those Chrome
    /// stretches across (`IsVerticalMathCharacter`).
    vertical: bool = true,
    /// Its text, where it is one character; null for none, or more.
    char: ?u21 = null,
};

/// A dictionary category, as Blink numbers them.
pub const Category = enum(u4) { none, force_default, a, b, c, d_e_k, f_g, h, i, j, l, m };

/// Each category's spaces, in 18ths of an em, and its flags.
pub const Spacing = struct { lspace: u3, rspace: u3, stretchy: bool = false, symmetric: bool = false, largeop: bool = false, movablelimits: bool = false };

const categories = [_]Spacing{
    .{ .lspace = 5, .rspace = 5 }, // none
    .{ .lspace = 5, .rspace = 5 }, // force_default
    .{ .lspace = 5, .rspace = 5, .stretchy = true }, // A
    .{ .lspace = 4, .rspace = 4 }, // B
    .{ .lspace = 3, .rspace = 3 }, // C
    .{ .lspace = 0, .rspace = 0 }, // D, E, K
    .{ .lspace = 0, .rspace = 0, .stretchy = true, .symmetric = true }, // F, G
    .{ .lspace = 3, .rspace = 3, .symmetric = true, .largeop = true }, // H
    .{ .lspace = 0, .rspace = 0, .stretchy = true }, // I
    .{ .lspace = 3, .rspace = 3, .symmetric = true, .largeop = true, .movablelimits = true }, // J
    .{ .lspace = 3, .rspace = 0 }, // L
    .{ .lspace = 0, .rspace = 3 }, // M
};

/// A category's spaces and flags.
pub fn spacingOf(c: Category) Spacing {
    return categories[@intFromEnum(c)];
}

/// The operators of two ASCII characters, mapped onto U+0320 and on.
const two_ascii = [_]*const [2]u8{ "!!", "!=", "&&", "**", "*=", "++", "+=", "--", "-=", "->", "//", "/=", ":=", "<=", "<>", "==", ">=", "||" };

/// MathML Core's compact dictionary (its hexadecimal table): each entry
/// a key - a character, U+2000 to U+2BFF moved down to U+0400, its form
/// in bits 12 and 13 (infix 0, prefix 1, postfix 2) - with its category
/// in the high bits, and how many keys after it are of the same.
const compact = [_]struct { u16, u4 }{
    .{ 0x8025, 0 },  .{ 0x802A, 0 },  .{ 0x402B, 0 },  .{ 0x402D, 0 },  .{ 0x802E, 0 },  .{ 0x402F, 0 }, .{ 0x803F, 1 },  .{ 0xC05C, 0 },
    .{ 0x805E, 0 },  .{ 0xC05F, 0 },  .{ 0x40B1, 0 },  .{ 0x80B7, 0 },  .{ 0x80D7, 0 },  .{ 0x40F7, 0 }, .{ 0x4322, 0 },  .{ 0x8323, 0 },
    .{ 0x832E, 0 },  .{ 0x8422, 0 },  .{ 0x8443, 0 },  .{ 0x4444, 0 },  .{ 0xC461, 3 },  .{ 0x0590, 5 }, .{ 0x059A, 15 }, .{ 0x05AA, 4 },
    .{ 0x05B0, 5 },  .{ 0x05B9, 0 },  .{ 0x05BC, 15 }, .{ 0x05CC, 9 },  .{ 0x05DA, 15 }, .{ 0x05EA, 6 }, .{ 0x05F3, 12 }, .{ 0xC606, 0 },
    .{ 0x4612, 4 },  .{ 0x8617, 2 },  .{ 0x4627, 3 },  .{ 0x4636, 0 },  .{ 0x4638, 0 },  .{ 0x8640, 0 }, .{ 0x468C, 2 },  .{ 0x4693, 3 },
    .{ 0x8697, 0 },  .{ 0x4698, 0 },  .{ 0x8699, 2 },  .{ 0x469D, 2 },  .{ 0x86A0, 1 },  .{ 0x86BA, 0 }, .{ 0x46BB, 2 },  .{ 0x86C4, 3 },
    .{ 0x86C9, 3 },  .{ 0x46CE, 1 },  .{ 0x46D2, 1 },  .{ 0x8705, 1 },  .{ 0x0B94, 0 },  .{ 0x4B95, 2 }, .{ 0x0B99, 0 },  .{ 0x0B9B, 6 },
    .{ 0x0BA5, 1 },  .{ 0x0BA8, 7 },  .{ 0x0BB1, 0 },  .{ 0x0BB3, 0 },  .{ 0x0BB5, 0 },  .{ 0x0BB8, 0 }, .{ 0x0BBA, 4 },  .{ 0x8BCB, 0 },
    .{ 0x8BCD, 0 },  .{ 0x0BF0, 1 },  .{ 0x0BF4, 11 }, .{ 0x0D00, 15 }, .{ 0x0D10, 15 }, .{ 0x0D20, 0 }, .{ 0x0D34, 3 },  .{ 0x0D42, 15 },
    .{ 0x0D52, 15 }, .{ 0x0D62, 15 }, .{ 0x0D72, 3 },  .{ 0x0D7C, 3 },  .{ 0x4DB8, 0 },  .{ 0x4DBC, 0 }, .{ 0x4DC4, 1 },  .{ 0x8DC6, 2 },
    .{ 0x8DD4, 3 },  .{ 0x8DE2, 0 },  .{ 0x4DF5, 6 },  .{ 0x8E1D, 1 },  .{ 0x4E1F, 15 }, .{ 0x8E2F, 8 }, .{ 0x4E38, 2 },  .{ 0x8E3B, 2 },
    .{ 0x4E3E, 0 },  .{ 0x8E3F, 0 },  .{ 0x4E40, 15 }, .{ 0x8E50, 0 },  .{ 0x4E51, 15 }, .{ 0x4E61, 2 }, .{ 0x8E64, 1 },  .{ 0x4EDB, 0 },
    .{ 0x8EDC, 1 },  .{ 0x4EF6, 0 },  .{ 0x4EFB, 0 },  .{ 0x4EFD, 0 },  .{ 0x8EFE, 0 },  .{ 0x0F04, 3 }, .{ 0x0F0C, 5 },  .{ 0x0F30, 14 },
    .{ 0x0F40, 12 }, .{ 0x0F60, 5 },  .{ 0x0F6A, 3 },  .{ 0x0F70, 3 },  .{ 0x0F7A, 3 },  .{ 0x0F80, 7 }, .{ 0x0F95, 0 },  .{ 0x0FA0, 15 },
    .{ 0x0FB8, 0 },  .{ 0x1021, 0 },  .{ 0x5028, 0 },  .{ 0x102B, 0 },  .{ 0x102D, 0 },  .{ 0x505B, 0 }, .{ 0x507B, 1 },  .{ 0x10AC, 0 },
    .{ 0x10B1, 0 },  .{ 0x1331, 0 },  .{ 0x5416, 0 },  .{ 0x1418, 0 },  .{ 0x141C, 0 },  .{ 0x1600, 1 }, .{ 0x1603, 1 },  .{ 0x1607, 0 },
    .{ 0xD60F, 2 },  .{ 0x1612, 1 },  .{ 0x161F, 3 },  .{ 0x962B, 8 },  .{ 0x1634, 1 },  .{ 0x163C, 0 }, .{ 0x16BE, 1 },  .{ 0xD6C0, 3 },
    .{ 0x5708, 0 },  .{ 0x570A, 0 },  .{ 0x1710, 0 },  .{ 0x1719, 0 },  .{ 0x5729, 0 },  .{ 0x5B72, 0 }, .{ 0x1B95, 1 },  .{ 0x1BC0, 0 },
    .{ 0x5BE6, 0 },  .{ 0x5BE8, 0 },  .{ 0x5BEA, 0 },  .{ 0x5BEC, 0 },  .{ 0x5BEE, 0 },  .{ 0x5D80, 0 }, .{ 0x5D83, 0 },  .{ 0x5D85, 0 },
    .{ 0x5D87, 0 },  .{ 0x5D89, 0 },  .{ 0x5D8B, 0 },  .{ 0x5D8D, 0 },  .{ 0x5D8F, 0 },  .{ 0x5D91, 0 }, .{ 0x5D93, 0 },  .{ 0x5D95, 0 },
    .{ 0x5D97, 0 },  .{ 0x5D99, 0 },  .{ 0x1D9B, 15 }, .{ 0x1DAB, 4 },  .{ 0x5DD8, 0 },  .{ 0x5DDA, 0 }, .{ 0x5DFC, 0 },  .{ 0xDE00, 10 },
    .{ 0x9E0B, 15 }, .{ 0x9E1B, 1 },  .{ 0xDE1D, 1 },  .{ 0x1EEC, 1 },  .{ 0xDEFC, 0 },  .{ 0xDEFF, 0 }, .{ 0x2021, 1 },  .{ 0x2025, 2 },
    .{ 0x6029, 0 },  .{ 0x605D, 0 },  .{ 0xA05E, 1 },  .{ 0x2060, 0 },  .{ 0x607C, 1 },  .{ 0xA07E, 0 }, .{ 0x20A8, 0 },  .{ 0xA0AF, 0 },
    .{ 0x20B0, 0 },  .{ 0x20B2, 2 },  .{ 0x20B8, 1 },  .{ 0xA2C6, 1 },  .{ 0xA2C9, 0 },  .{ 0x22CA, 1 }, .{ 0xA2CD, 0 },  .{ 0x22D8, 2 },
    .{ 0xA2DC, 0 },  .{ 0x22DD, 0 },  .{ 0xA2F7, 0 },  .{ 0xA302, 0 },  .{ 0x2311, 0 },  .{ 0x2320, 0 }, .{ 0x2325, 0 },  .{ 0x2327, 0 },
    .{ 0x2331, 0 },  .{ 0x6416, 0 },  .{ 0x2419, 2 },  .{ 0x241D, 2 },  .{ 0x2432, 5 },  .{ 0xA43E, 0 }, .{ 0x2457, 0 },  .{ 0x24DB, 1 },
    .{ 0x6709, 0 },  .{ 0x670B, 0 },  .{ 0xA722, 1 },  .{ 0x672A, 0 },  .{ 0xA7B4, 1 },  .{ 0x27CD, 0 }, .{ 0xA7DC, 5 },  .{ 0x6B73, 0 },
    .{ 0x6BE7, 0 },  .{ 0x6BE9, 0 },  .{ 0x6BEB, 0 },  .{ 0x6BED, 0 },  .{ 0x6BEF, 0 },  .{ 0x6D80, 0 }, .{ 0x6D84, 0 },  .{ 0x6D86, 0 },
    .{ 0x6D88, 0 },  .{ 0x6D8A, 0 },  .{ 0x6D8C, 0 },  .{ 0x6D8E, 0 },  .{ 0x6D90, 0 },  .{ 0x6D92, 0 }, .{ 0x6D94, 0 },  .{ 0x6D96, 0 },
    .{ 0x6D98, 1 },  .{ 0x6DD9, 0 },  .{ 0x6DDB, 0 },  .{ 0x6DFD, 0 },
};

/// The dictionary's category of `text` in `form`; `.none` where it has
/// none (Blink's `FindCategory`).
pub fn categoryOf(text: []const u8, form: Form) Category {
    var key: u32 = 0;
    const first = utf8.read(text);
    if (first.length == 0) return .none;
    const units = utf16Length(text);
    if (units == 1) {
        if (first.char < 0x320 or first.char > 0x3FF) key = first.char;
    } else if (units == 2) {
        if (first.char == 0x1EEF0 or first.char == 0x1EEF1) {
            // The Arabic operators past the BMP.
            return if (form == .postfix) .i else .none;
        }
        if (first.char <= 0xFFFF and first.length < text.len) {
            const second = utf8.read(text[first.length..]);
            if (second.char == 0x338 or second.char == 0x20D2) {
                key = first.char;
            } else if (text.len == 2) {
                for (two_ascii, 0..) |op, i| {
                    if (std.mem.eql(u8, op, text)) key = 0x320 + @as(u32, @intCast(i));
                }
            }
        }
    }
    if (key == 0) return .none;
    // The categories the compact table does not hold.
    if (form == .infix and (key == '|' or key == 0x223C)) return .force_default;
    if (form == .prefix and ((key >= 0x2145 and key <= 0x2146) or key == 0x2202 or (key >= 0x221A and key <= 0x221C))) return .l;
    if (form == .infix and (key == ',' or key == ':' or key == ';')) return .m;
    if (key >= 0x2000 and key <= 0x2BFF) {
        key -= 0x1C00;
    } else if (key > 0x3FF) return .none;
    switch (form) {
        .infix => {},
        .prefix => key |= 0x1000,
        .postfix => key |= 0x2000,
    }
    // The last entry at or before the key.
    var lo: usize = 0;
    var hi: usize = compact.len;
    while (lo < hi) {
        const mid = (lo + hi) / 2;
        if (key < (compact[mid][0] & 0x3FFF)) hi = mid else lo = mid + 1;
    }
    if (lo == 0) return .none;
    const entry = compact[lo - 1];
    if (key > (entry[0] & 0x3FFF) + entry[1]) return .none;
    return switch (entry[0] >> 12) {
        0x0 => .a,
        0x4 => .b,
        0x8 => .c,
        0x1, 0x2, 0xC => .d_e_k,
        0x5, 0x6 => .f_g,
        0x9 => .h,
        0xA => .i,
        0xD => .j,
        else => .none,
    };
}

/// How many UTF-16 units `text` is.
fn utf16Length(text: []const u8) usize {
    var n: usize = 0;
    var at: usize = 0;
    while (at < text.len) {
        const r = utf8.read(text[at..]);
        at += @max(1, r.length);
        n += if (r.char > 0xFFFF) 2 else 1;
    }
    return n;
}

/// The operators Chrome stretches across rather than up and down
/// (Blink's `kStretchyOperatorWithInlineAxis`).
const across = [_]u16{
    0x003D, 0x005E, 0x005F, 0x007E, 0x00AF, 0x02C6, 0x02C7, 0x02C9, 0x02CD,
    0x02DC, 0x02F7, 0x0302, 0x0332, 0x203E, 0x20D0, 0x20D1, 0x20D6, 0x20D7,
    0x20E1, 0x2190, 0x2192, 0x2194, 0x2198, 0x2199, 0x219C, 0x219D, 0x219E,
    0x21A0, 0x21A2, 0x21A3, 0x21A4, 0x21A6, 0x21A9, 0x21AA, 0x21AB, 0x21AC,
    0x21AD, 0x21B4, 0x21B9, 0x21BC, 0x21BD, 0x21C0, 0x21C1, 0x21C4, 0x21C6,
    0x21C7, 0x21C9, 0x21CB, 0x21CC, 0x21D0, 0x21D2, 0x21D4, 0x21DA, 0x21DB,
    0x21DC, 0x21DD, 0x21E0, 0x21E2, 0x21E4, 0x21E5, 0x21E6, 0x21E8, 0x21F0,
    0x21F6, 0x21FD, 0x21FE, 0x21FF, 0x23B4, 0x23B5, 0x23DC, 0x23DD, 0x23DE,
    0x23DF, 0x23E0, 0x23E1, 0x2500, 0x27F5, 0x27F6, 0x27F7, 0x27F8, 0x27F9,
    0x27FA, 0x27FB, 0x27FC, 0x27FD, 0x27FE, 0x27FF, 0x290C, 0x290D, 0x290E,
    0x290F, 0x2910, 0x294E, 0x2950, 0x2952, 0x2953, 0x2956, 0x2957, 0x295A,
    0x295B, 0x295E, 0x295F, 0x2B45, 0x2B46, 0xFE35, 0xFE36, 0xFE37, 0xFE38,
};

/// Whether an operator of the character `char` (null for a text of
/// none or more) stretches up and down rather than across.
pub fn isVertical(char: ?u21) bool {
    const c = char orelse return true;
    if (c == 0x1EEF0 or c == 0x1EEF1) return false;
    if (c > 0xFFFF) return true;
    return std.sort.binarySearch(u16, &across, @as(u16, @intCast(c)), struct {
        fn order(key: u16, item: u16) std.math.Order {
            return std.math.order(key, item);
        }
    }.order) == null;
}

/// The token's text of `node` (Blink's `GetTokenContent`), into `room`:
/// its text children's data joined; null where it holds an element, or
/// more text than `room`.
pub fn tokenText(node: *const Node, room: []u8) ?[]const u8 {
    var n: usize = 0;
    var child = node.first;
    while (child) |c| : (child = c.next) {
        switch (c.kind) {
            sdk_html.HTML_TEXT => {
                const t = if (c.text) |p| p[0..c.length] else "";
                if (n + t.len > room.len) return null;
                @memcpy(room[n..][0..t.len], t);
                n += t.len;
            },
            sdk_html.HTML_COMMENT, sdk_html.HTML_PI => {},
            else => return null,
        }
    }
    return room[0..n];
}

/// The dictionary's category for `text` in `form`, or in the other forms
/// where it has none in that one and `form` was not given (MathML Core's
/// 3.2.4.2, steps 2 to 4).
pub fn lookUp(text: []const u8, form: Form, explicit: bool) Category {
    if (text.len == 0) return .none;
    const found = categoryOf(text, form);
    if (found != .none or explicit) return found;
    for ([_]Form{ .infix, .postfix, .prefix }) |other| {
        if (other == form) continue;
        const c = categoryOf(text, other);
        if (c != .none) return c;
    }
    return .none;
}

/// The properties of the operator `mo` - an `<mo>`'s box - in `form`
/// as its place says, overridden by its attributes, its lengths at its
/// font (MathML Core's 3.2.4.2, as Blink has it).
pub fn of(l: *Layout, mo: *const Box, form: Form) Properties {
    const node = mo.node orelse return .{ .form = form, .lspace = spaceOf(mo, 5), .rspace = spaceOf(mo, 5) };
    var room: [64]u8 = undefined;
    const text = tokenText(node, &room) orelse "";
    var used = form;
    var explicit = false;
    if (tree.attributeValue(node, "form")) |v| {
        if (std.ascii.eqlIgnoreCase(v, "prefix")) {
            used = .prefix;
            explicit = true;
        } else if (std.ascii.eqlIgnoreCase(v, "infix")) {
            used = .infix;
            explicit = true;
        } else if (std.ascii.eqlIgnoreCase(v, "postfix")) {
            used = .postfix;
            explicit = true;
        }
    }
    const category = lookUp(text, used, explicit);
    const s = categories[@intFromEnum(category)];
    const char = @import("font.zig").onlyChar(text);
    var p = Properties{
        .form = used,
        .lspace = spaceOf(mo, s.lspace),
        .rspace = spaceOf(mo, s.rspace),
        .stretchy = booleanOf(node, "stretchy") orelse s.stretchy,
        .symmetric = booleanOf(node, "symmetric") orelse s.symmetric,
        .largeop = booleanOf(node, "largeop") orelse s.largeop,
        .movablelimits = booleanOf(node, "movablelimits") orelse s.movablelimits,
        .accent = booleanOf(node, "accent") orelse false,
        .fence = booleanOf(node, "fence") orelse false,
        .separator = booleanOf(node, "separator") orelse false,
        .vertical = isVertical(char),
        .char = char,
    };
    if (lengthOf(l, mo, tree.attributeValue(node, "lspace"))) |v| p.lspace = @max(0, v.of(p.lspace, p.lspace));
    if (lengthOf(l, mo, tree.attributeValue(node, "rspace"))) |v| p.rspace = @max(0, v.of(p.rspace, p.rspace));
    if (lengthOf(l, mo, tree.attributeValue(node, "minsize"))) |v| p.minsize = v;
    if (lengthOf(l, mo, tree.attributeValue(node, "maxsize"))) |v| p.maxsize = v;
    return p;
}

/// A dictionary space of `eighteenths` of the operator's em, in 64ths:
/// as Blink multiplies its whole pixels by it (`FontSize()`: 11 of
/// 11.2), the fraction below a 64th dropped.
fn spaceOf(mo: *const Box, eighteenths: u3) i32 {
    const size: f32 = @floatFromInt(@import("font.zig").wholeSize(mo.style.font.size));
    return seam.fromPx(@as(f32, @floatFromInt(eighteenths)) / 18.0 * size);
}

/// An attribute that is `true` or `false`, in any case; null for any
/// other value, or none.
fn booleanOf(node: *const Node, name: []const u8) ?bool {
    const v = tree.attributeValue(node, name) orelse return null;
    if (std.ascii.eqlIgnoreCase(v, "true")) return true;
    if (std.ascii.eqlIgnoreCase(v, "false")) return false;
    return null;
}

/// An attribute's CSS `<length-percentage>` (Blink's `ParseMathLength`),
/// read as `lengths.parse` reads it for the hints - the one reading of
/// a MathML length -: a length at `box`'s font, its unit resolved as
/// css.library resolves it, or a percentage; null for none, or one
/// Chrome does not take - a number with no unit but 0, a named space,
/// `calc()`.
pub fn lengthOf(l: *Layout, box: *const Box, value: ?[]const u8) ?Size {
    const parsed = lengths.parse(value orelse return null) orelse return null;
    if (parsed.unit == .percent) return .{ .percent = parsed.value };
    if (parsed.value == 0) return .{ .length = 0 };
    // The unit: the letters after the number, which ends in a digit.
    const text = std.mem.trim(u8, value.?, lengths.space);
    var from = text.len;
    while (from > 0 and std.ascii.isAlphabetic(text[from - 1])) from -= 1;
    const unit = text[from..];
    const per = pixelsPer(l, box, unit) orelse return null;
    return .{ .length = seam.fromPx(@floatCast(std.math.clamp(@as(f64, parsed.value) * per, -1e9, 1e9))) };
}

/// How many pixels one `unit` is for `box`, as css.library works it out
/// for the hint the same attribute makes (`calc.Environment.px`): CSS
/// Values 4's absolute units; the font-relative ones of the box's font,
/// or with an `r` before them of the root's; the viewport's, whichever
/// of its sizes - small, large, dynamic - they name, one size on a page
/// that does not resize its bars, a formula's lines running across; a
/// container's as the small viewport's, as css.library takes them where
/// no container is queried. Null for a unit CSS does not have.
fn pixelsPer(l: *Layout, box: *const Box, unit: []const u8) ?f64 {
    const absolute = [_]struct { []const u8, f64 }{
        .{ "px", 1 },           .{ "in", 96 },          .{ "cm", 96.0 / 2.54 }, .{ "mm", 96.0 / 25.4 },
        .{ "q", 96.0 / 101.6 }, .{ "pt", 96.0 / 72.0 }, .{ "pc", 16 },
    };
    for (absolute) |a| {
        if (eq(unit, a[0])) return a[1];
    }
    const fonts = [_][]const u8{ "em", "ex", "cap", "ch", "ic", "lh" };
    for (fonts) |name| {
        if (eq(unit, name)) return fontUnit(l, box.style, name);
        if (unit.len == name.len + 1 and (unit[0] == 'r' or unit[0] == 'R') and eq(unit[1..], name)) {
            const root = l.root orelse return fontUnit(l, box.style, name);
            return fontUnit(l, root.style, name);
        }
    }
    // The viewport as it stands on the screen: a page laid out turned
    // has its two sizes swapped while it is (`flow.layoutRoot`).
    const turned = l.principal.vertical();
    const w = px(if (turned) l.viewport_height else l.viewport_width) / 100;
    const h = px(if (turned) l.viewport_width else l.viewport_height) / 100;
    const sized = if (unit.len > 2 and (eq(unit[0..2], "sv") or eq(unit[0..2], "lv") or eq(unit[0..2], "dv") or eq(unit[0..2], "cq"))) unit[2..] else if (unit.len > 1 and (unit[0] == 'v' or unit[0] == 'V')) unit[1..] else return null;
    if (eq(sized, "w") or eq(sized, "i")) return w;
    if (eq(sized, "h") or eq(sized, "b")) return h;
    if (eq(sized, "min")) return @min(w, h);
    if (eq(sized, "max")) return @max(w, h);
    return null;
}

/// One `name` (`em`, `ex`, `cap`, `ch`, `ic`, `lh`) of the font of
/// `style`, in pixels, as css.library has it: the face's measure - what
/// html.library's font hook tells css.library -, or CSS's fallback
/// where the face has none (half an em, seven tenths, half, a whole
/// one); `lh` the line's height as `line-height` says, `normal` 1.2 em.
fn fontUnit(l: *Layout, style: *const css.Style, name: []const u8) f64 {
    const size: f64 = style.font.size;
    if (eq(name, "em")) return size;
    if (eq(name, "lh")) {
        const lh = style.font.line_height;
        return switch (lh.kind) {
            .normal => size * 1.2,
            .number => size * lh.value,
            .length => lh.value,
        };
    }
    const face = l.face(style.font) catch null;
    const m: ?*const seam.Metrics = if (face) |f| &f.metrics else null;
    if (eq(name, "ex")) return if (m != null and m.?.x_height > 0) px(m.?.x_height) else size / 2;
    if (eq(name, "ch")) return if (m != null and m.?.zero > 0) px(m.?.zero) else size / 2;
    if (eq(name, "cap")) return if (m != null and m.?.cap_height > 0) px(m.?.cap_height) else size * 0.7;
    return if (m != null and m.?.ideograph > 0) px(m.?.ideograph) else size;
}

fn px(v: i32) f64 {
    return @as(f64, @floatFromInt(v)) / seam.unit;
}

fn eq(a: []const u8, b: []const u8) bool {
    return std.ascii.eqlIgnoreCase(a, b);
}
