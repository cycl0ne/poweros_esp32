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
/// True where anything changed, with `damage` set - empty where no style
/// changed with it, and nothing is drawn otherwise; false where nothing
/// did, for a node that is not an element of the page's document. Without
/// the memory true, the whole page damaged, and the page has nothing to
/// draw until it is laid out again.
///
/// BEHAVIOR:
/// Each state is held by one element at a time: given to `node`, it is
/// taken from the element that had it. What holds one passes a part of
/// it to the elements it is in - `:hover` and `:active` are theirs too,
/// and `:focus-within` and `:target-within` -, as a browser has them.
/// Where anything changed, what it reaches by the page's style sheets is
/// styled again (css.library 1.14's `StateEffects`): the elements whose
/// states changed, what they hold, the siblings after them, as the rules
/// that test the states say. Where only what is drawn changed - colours,
/// backgrounds, borders' colours and corners, shadows, outlines,
/// decorations, a transform or a filter for another, the caret, the
/// pointer -, the page is painted again, not laid out, and `damage` is
/// where what is drawn changed: since 1.16 the display list painted
/// before and after are compared - where what changed moves with a
/// scroll, or something reads what is drawn under it (`backdrop-filter`),
/// it is the whole page. Since 1.19 only what the elements given new
/// styles draw is compared, found in each list, not the lists whole;
/// those are compared whole where the caret moved, or where the root's
/// or the body's style changed, whose background the canvas may take.
/// Else - a box's size, a pseudo-element that comes or goes, a state in
/// `:has()` - it is styled and laid out again whole for the viewport
/// `LayoutPage` last laid it out for, and `damage` is the whole page. Before the first `LayoutPage` the states
/// are kept for it.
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
/// Since 1.58 `HTMLSTATE_HOVER` given to an element in a `<video>` or
/// an `<audio>` with controls shows its controls while it plays, as
/// Chrome shows them as the pointer moves over it, for 2.5 seconds, and
/// taken from it hides them: `damage` is then the element's box, and
/// the answer TRUE though no style changed. A program gives it again as
/// the pointer moves.
///
/// NOTES:
/// `HTMLSTATE_TARGET` is what a reader sets as it goes to a place on a
/// page - html.datatype's `DTM_GOTO` -, so a page draws its target as
/// its style sheet says. Since 1.9 a state styles again only what it
/// reaches, and lays out nothing where only what is drawn changes: a
/// reader may give `:hover` to every element the pointer is over.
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
    damage.* = _page.redrawnPart(h);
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
