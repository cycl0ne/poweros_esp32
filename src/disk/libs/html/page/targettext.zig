// SPDX-License-Identifier: MIT
//! TargetText: a URL's text directives found on the page and marked.

const std = @import("std");
const sdk = @import("sdk");
const html = sdk.html;
const graphics = sdk.graphics;
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// The text a URL's text directives name (`#:~:text=`) found on the
/// page and marked `::target-text`.
///
/// SYNOPSIS:
/// ```zig
/// fn TargetText(hb: *HTMLBase, page: *html.Page, directives: ?[*:0]const u8, box: *graphics.Rect, damage: *graphics.Rect) u32
/// ```
///
/// SINCE: 1.6. LVO -144.
///
/// INPUTS:
/// - `page`: a page `LayoutPage` laid out.
/// - `directives`: the URL's fragment directive, UTF-8 - what follows
///   `:~:` in its fragment; the fragment whole will do -, or null to
///   mark nothing.
/// - `box`: where the first text found is drawn goes, in pixels: what
///   the program scrolls to.
/// - `damage`: where what must be drawn again goes, in pixels.
///
/// RESULT:
/// How many of the directives' texts were found: 0 for none, with
/// `box` empty; `damage` where what was marked and what is are drawn,
/// empty where neither is anything.
///
/// BEHAVIOR:
/// As URL Fragment Text Directives reads them, the `text=` directives
/// joined by `&` - others passed by -, each
/// `text=[prefix-,]start[,end][,-suffix]` with its parts
/// percent-encoded; each finds the first text on the page that fits:
/// - The page's text as it is shown is searched: its white space
///   collapsed - a no-break space white space too -, generated content
///   and what is not drawn left out. A
///   block, an inline block, a float or a box positioned out of the
///   flow is a text of its own, which a start or an end does not run
///   across; the range from a start to its end may.
/// - A part found begins and ends where a word does; ASCII's capitals
///   and small letters are not told apart.
/// - A prefix is followed by the start, the suffix follows the range,
///   with nothing but white space between, across blocks as well.
///
/// The text found is drawn in the `::target-text` colours of the
/// element it is in - the system's `Mark` and `MarkText` where no rule
/// names it -, under what `MarkPage` marks. It is kept as the page is
/// laid out again, until `TargetText` is called once more.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the page.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The page keeps the places found, not `directives`.
///
/// NOTES:
/// A browser scrolls the first text found to the middle of the
/// viewport; the program does it with `box` and `ScrollNode`. Words
/// are told apart at what is no letter or digit of ASCII: a script
/// without spaces between its words is matched wherever its text is.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `MarkPage`, `ScrollNode`, `DrawPage`
///
/// EXAMPLES:
/// ```zig
/// // https://example.org/page#:~:text=an%20example
/// var box: graphics.Rect = .{};
/// var damage: graphics.Rect = .{};
/// if (hb.TargetText(page, "text=an%20example", &box, &damage) > 0) {
///     var damage2: graphics.Rect = .{};
///     _ = hb.ScrollNode(page, null, 0, box.min_y - view_height / 2, &damage2);
/// }
/// ```
pub fn TargetText(hb: *HTMLBase, page: *html.Page, directives: ?[*:0]const u8, box: *graphics.Rect, damage: *graphics.Rect) u32 {
    _ = hb;
    const h = _page.heldOf(page);
    box.* = .{};
    damage.* = .{};
    const d: ?[]const u8 = if (directives) |text| std.mem.span(text) else null;
    const found = h.page.targetText(d) catch {
        damage.* = _page.whole(h);
        return 0;
    };
    if (found.first) |r| box.* = pixelsOf(r);
    if (found.damage) |r| damage.* = pixelsOf(r);
    return @intCast(@min(found.count, std.math.maxInt(u32)));
}

fn pixelsOf(r: anytype) graphics.Rect {
    return .{
        .min_x = @divFloor(r.x, _page.seam.unit),
        .min_y = @divFloor(r.y, _page.seam.unit),
        .max_x = _page.pixelsUp(r.x + r.width),
        .max_y = _page.pixelsUp(r.y + r.height),
    };
}
