// SPDX-License-Identifier: MIT
//! A MathML box's marks as the display list has them (since 1.53): a
//! rule a `rect` item, glyphs a `text` item that draws glyphs by their
//! numbers (`paint.Item.glyphs`) - placed from the box's corner, in its
//! font's face, the item as large as their ink - in the box's colour,
//! as Chrome's `MathMLPainter` paints them. And the text of an operator
//! drawn as glyphs of its own, which is not painted.

const std = @import("std");
const css = @import("sdk").css;
const sdk_html = @import("sdk").html;
const seam = @import("../seam.zig");
const flow = @import("../flow.zig");
const box_mod = @import("../box.zig");
const marks = @import("marks.zig");
const tree = @import("../../tree.zig");
const memory_mod = @import("../../memory.zig");

const Box = box_mod.Box;

/// A box's glyph marks as drawn: the face their glyphs are of, and the
/// box of their ink in the page, in 64ths. Its glyphs are placed from
/// the box's border box's corner, as the mark has them.
pub const Drawn = struct {
    face: *const box_mod.Face,
    x: i32,
    y: i32,
    width: i32,
    height: i32,
};

/// The glyphs of a mark of `box`, whose border box's corner is at
/// (`x`, `y`) in the page, as drawn; null where they have no ink.
pub fn drawn(l: *flow.Layout, mark: anytype, x: i32, y: i32) memory_mod.Error!?Drawn {
    if (mark.glyphs.len == 0) return null;
    const face = try l.face(mark.font);
    var ink: ?[4]i32 = null;
    for (mark.glyphs) |g| {
        const b = l.fonts.glyphBox(face.font, g.id) orelse continue;
        if (b.x_max <= b.x_min or b.y_max <= b.y_min) continue;
        const r = [4]i32{ g.x +| b.x_min, g.y -| b.y_max, g.x +| b.x_max, g.y -| b.y_min };
        ink = if (ink) |u| .{ @min(u[0], r[0]), @min(u[1], r[1]), @max(u[2], r[2]), @max(u[3], r[3]) } else r;
    }
    const u = ink orelse return null;
    return .{ .face = face, .x = x +| u[0], .y = y +| u[1], .width = u[2] -| u[0], .height = u[3] -| u[1] };
}

/// Whether a box's marks hold glyphs.
pub fn hasGlyphs(box: *const Box) bool {
    for (box.marks) |m| {
        if (m == .glyphs) return true;
    }
    return false;
}

/// Whether the text of the lines of `block` is not painted: an operator
/// drawn as glyphs of its own (`mo.stretch`) - an `<mo>`'s box, or an
/// anonymous block in one -, whose glyphs stand for it.
pub fn hidesText(block: *const Box) bool {
    var b = block;
    if (b.node == null) b = b.parent orelse return false;
    const node = b.node orelse return false;
    if (node.kind != sdk_html.HTML_ELEMENT or node.space != sdk_html.HTMLNS_MATHML) return false;
    if (!std.mem.eql(u8, tree.nameOf(node), "mo")) return false;
    return hasGlyphs(b);
}
