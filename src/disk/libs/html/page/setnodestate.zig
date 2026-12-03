// SPDX-License-Identifier: MIT
//! SetNodeState: what the user does to an element, told to the page.

const sdk = @import("sdk");
const html = sdk.html;
const graphics = sdk.graphics;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// States given to an element, or taken from it: the one the pointer is
/// over, the one pressed, the one with the focus, the one gone to.
///
/// SYNOPSIS:
/// ```zig
/// fn SetNodeState(hb: *HTMLBase, page: *html.Page, node: *const html.Node, which: u32, set: u32, damage: *graphics.Rect) bool
/// ```
///
/// SINCE: 1.2. LVO -108.
///
/// INPUTS:
/// - `page`: a page of `node`'s document.
/// - `node`: the element.
/// - `which`: the states it is about, `HTMLSTATE_*` or'd together.
/// - `set`: those of them it has from now on; the others of `which` it
///   has no more.
/// - `damage`: where what must be drawn again goes, in pixels.
///
/// RESULT:
/// True where anything changed, with `damage` set; false where nothing
/// did, for a node that is not an element of the page's document, and
/// without the memory - the page then has nothing to draw until it is
/// laid out again.
///
/// BEHAVIOR:
/// Each state is held by one element at a time: given to `node`, it is
/// taken from the element that had it. What holds one passes a part of
/// it to the elements it is in - `:hover` and `:active` are theirs too,
/// and `:focus-within` and `:target-within` -, as a browser has them.
/// Where anything changed, the page is styled and laid out again for
/// the viewport `LayoutPage` last laid it out for, and `damage` is the
/// whole page; before the first `LayoutPage` the states are kept for
/// it.
///
/// CONTEXT:
/// - Waits: as `LayoutPage` waits, where it lays the page out.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the page.
/// - Process: a Process, as for `LayoutPage`.
///
/// OWNERSHIP:
/// The page keeps the node until another is given the state or the
/// page goes: it must stay in the document that long.
///
/// NOTES:
/// `HTMLSTATE_TARGET` is what a reader sets as it goes to a place on a
/// page - html.datatype's `DTM_GOTO` -, so a page draws its target as
/// its style sheet says. Until a later revision restyles only the
/// elements a state changes, the whole page is laid out again.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `LayoutPage`, `DrawPage`, `MarkPage`
///
/// EXAMPLES:
/// ```zig
/// const target = hb.FindHTMLElement(document, "notes") orelse return;
/// var damage: graphics.Rect = .{};
/// if (hb.SetNodeState(page, target, html.HTMLSTATE_TARGET, html.HTMLSTATE_TARGET, &damage)) redraw(damage);
/// ```
pub fn SetNodeState(hb: *HTMLBase, page: *html.Page, node: *const html.Node, which: u32, set: u32, damage: *graphics.Rect) bool {
    _ = hb;
    const h = _page.heldOf(page);
    damage.* = .{};
    if (node.kind != html.HTML_ELEMENT) return false;
    if (engine.tree.rootOf(node) != h.document.node) return false;
    const changed = h.page.setState(node, which, set) catch {
        damage.* = whole(h);
        return true;
    };
    if (!changed) return false;
    damage.* = whole(h);
    return true;
}

/// The whole page, in pixels.
fn whole(h: *const _page.Held) graphics.Rect {
    return .{
        .min_x = 0,
        .min_y = 0,
        .max_x = _page.pixelsUp(h.page.width),
        .max_y = _page.pixelsUp(h.page.height),
    };
}
