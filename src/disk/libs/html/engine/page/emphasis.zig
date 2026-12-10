// SPDX-License-Identifier: MIT
//! Emphasis marks (CSS Text Decoration 3's 3, row 17's part E): a mark
//! over or under each character of a text whose `text-emphasis-style`
//! is not `none` - beside it, right or left, in a column. Since 1.33.
//!
//! **The mark** is the shape's character as the spec lists them, filled
//! or open - or the first cluster of a string -, drawn in the text's
//! font at half its size (`flow.Layout.variant`) and in
//! `text-emphasis-color`. Each character - each cluster - gets one but
//! word separators and the other spaces (Z*), controls, format
//! characters and those unassigned (Cc, Cf, Cn), and punctuation (P*)
//! but the few the spec names (`marked`).
//!
//! **Where:** the spec draws the marks as if each character had its
//! mark for a ruby annotation, centred: as `ruby.zig` sets an `rt` of
//! the system's sheet (half the size, `line-height: 1`). Each mark is
//! centred on its cluster along the line, in a band half an em thick
//! (`room`) on the line's over or under side of the text's font's line
//! (`overSide`), its own font's line in it as an `rt`'s line box has it
//! (`inset`); the line grows where the band reaches past the text's
//! half-leading (`line.zig`), as ruby's annotations grow it. In a
//! column the marks stand upright, right or left of it - since 1.39
//! turned with the text where it is set sideways. Since 1.39 marks
//! beside a ruby's base go past its annotations on their side, the line
//! grown for them too (`ruby.zig`'s `growForMarks` and `reach`).
//!
//! What a mark draws is a run of text of its own (`paint.zig`), so
//! DrawPage and a host draw it as any other; it is neither found by a
//! hit nor marked.
//!
//! Not yet: a text's shadow is not cast by its marks.

const std = @import("std");
const css = @import("sdk").css;
const UnicodeBase = @import("sdk").interface.unicode.UnicodeBase;
const utf8 = @import("sdk").utility.utf8;
const tree = @import("../tree.zig");
const flat = @import("../flat.zig");
const states = @import("../states.zig");
const seam = @import("seam.zig");

/// The mark `style` draws on each character, UTF-8: its shape's
/// character (CSS Text Decoration 3's 3.1), or the first cluster of its
/// string; null for none.
pub fn markOf(unicode_base: *UnicodeBase, style: *const css.Style) ?[]const u8 {
    const e = style.text.text_emphasis_style;
    return switch (e.shape) {
        .none => null,
        .dot => if (e.open) "\u{25E6}" else "\u{2022}",
        .circle => if (e.open) "\u{25CB}" else "\u{25CF}",
        .double_circle => if (e.open) "\u{25CE}" else "\u{25C9}",
        .triangle => if (e.open) "\u{25B3}" else "\u{25B2}",
        .sesame => if (e.open) "\u{FE46}" else "\u{FE45}",
        .string => {
            const s = std.mem.span(e.string orelse return null);
            if (s.len == 0) return null;
            return s[0..unicode_base.ClusterEnd(s.ptr, s.len, 0)];
        },
    };
}

/// Whether a cluster gets a mark: not one of a space - unless a mark
/// is written on it -, a control, a format character, an unassigned one,
/// or punctuation but those the spec lists and what NFKD makes them.
pub fn marked(unicode_base: *UnicodeBase, cluster: []const u8) bool {
    if (cluster.len == 0) return false;
    const read = utf8.read(cluster);
    const char = read.char;
    return switch (unicode_base.CharClass(char)) {
        .unassigned, .control, .format => false,
        .space, .separator => @max(1, read.length) < cluster.len,
        .punctuation, .dash, .open => markedPunctuation(char),
        else => true,
    };
}

/// The punctuation that gets a mark (CSS Text Decoration 3's 3.1): `#`,
/// `%`, `&`, `@`, `§`, `¶`, the Arabic per mille, per ten thousand and
/// percent signs, `‰`, `‱`, `⁊`, `⁋`, `⁓`, `〽`, and their small and
/// full-width forms.
fn markedPunctuation(char: u32) bool {
    return switch (char) {
        0x23, 0x25, 0x26, 0x40, 0xA7, 0xB6, 0x609, 0x60A, 0x66A => true,
        0x2030, 0x2031, 0x204A, 0x204B, 0x2053, 0x303D => true,
        0xFE5F, 0xFE60, 0xFE6A, 0xFE6B, 0xFF03, 0xFF05, 0xFF06, 0xFF20 => true,
        else => false,
    };
}

/// Whether the marks of a text in `style`, set in a block whose writing
/// mode is `mode`, go on its line's over side - the top across, the
/// right in a column but `sideways-lr`'s -, else on its under side
/// (`text-emphasis-position`, as Blink sides them): `over` or `under`
/// across, and in `sideways-rl`; `right` or `left` in `vertical-rl` and
/// `vertical-lr`, and in `sideways-lr`, whose over side is its left.
/// `auto` is `over right`, `under right` for Chinese (`node`'s `lang`).
pub fn overSide(style: *const css.Style, mode: css.WritingMode, node: ?*const tree.Node) bool {
    const p = style.text.text_emphasis_position;
    const under = if (p.auto) chinese(node) else p.under;
    const left = !p.auto and p.left;
    return switch (mode) {
        .horizontal_tb, .sideways_rl => !under,
        .vertical_rl, .vertical_lr => !left,
        .sideways_lr => left,
    };
}

/// Whether `node`'s text is in Chinese, by the `lang` of the nearest
/// element that has one.
fn chinese(node: ?*const tree.Node) bool {
    var at = node;
    while (at) |n| : (at = flat.parentOf(n)) {
        if (n.kind != tree.ELEMENT) continue;
        const lang = std.mem.span(states.languageOf(n) orelse continue);
        const primary = lang[0 .. std.mem.indexOfScalar(u8, lang, '-') orelse lang.len];
        return std.ascii.eqlIgnoreCase(primary, "zh");
    }
    return false;
}

/// How thick the band the marks of a text in `style` take beside it
/// is, in 64ths: the line box of an `rt` of the system's sheet over it,
/// half the font's size with a `line-height` of 1.
pub fn room(style: *const css.Style) i32 {
    return seam.fromPx(style.font.size * 0.5);
}

/// Where in a band `band` thick the line a mark stands on is, from the
/// band's over edge, its font's line reaching `over` toward that side
/// of it and `under` toward the other: its leading split as a line
/// box's (`line.verticalAbout`), the half on the over side down to a
/// whole pixel.
pub fn inset(band: i32, over: i32, under: i32) i32 {
    const lead = band - (over + under);
    return over + @divFloor(@divTrunc(lead, 2), seam.unit) * seam.unit;
}

test "a mark's line in its band" {
    // Liberation's 8-pixel line, 7 over and 2 under, in a band of 8.
    try std.testing.expectEqual(@as(i32, 6 * 64), inset(8 * 64, 7 * 64, 2 * 64));
    try std.testing.expectEqual(@as(i32, 16 * 64), inset(20 * 64, 16 * 64, 4 * 64));
}
