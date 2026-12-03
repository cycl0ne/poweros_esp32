// SPDX-License-Identifier: MIT
//! QueryHTMLAll: every element a selector names.

const sdk = @import("sdk");
const html = sdk.html;
const engine = @import("html");
const HTMLBase = @import("../html_base.zig").HTMLBase;
const _query = @import("_query.zig");

/// The elements at or under `from` that a CSS selector names, in the
/// order of the page, as `querySelectorAll()` finds them.
///
/// SYNOPSIS:
/// ```zig
/// fn QueryHTMLAll(hb: *HTMLBase, from: ?*const html.Node, selector: [*:0]const u8, into: ?[*]*html.Node, room: u32) u32
/// ```
///
/// SINCE: 1.0. LVO -40.
///
/// INPUTS:
/// - `from`: where to look, as `QueryHTML` takes it.
/// - `selector`: a selector list in CSS's words, UTF-8.
/// - `into`: where the elements go; null to only count them.
/// - `room`: how many `into` holds.
///
/// RESULT:
/// How many elements the selector names - more than `room` where they
/// did not all fit, the first `room` of them in `into`; 0 for none, for
/// a selector that is none, without css.library 1.3, and without the
/// memory.
///
/// BEHAVIOR:
/// As `QueryHTML`'s, all the elements found: a second call with room
/// for the answer has them all.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the document.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// `into` is the caller's; the elements are the document's.
///
/// BUGS:
/// As `QueryHTML`'s.
///
/// SEE ALSO:
/// `QueryHTML`, `FindHTMLElement`
///
/// EXAMPLES:
/// ```zig
/// var links: [64]*html.Node = undefined;
/// const count = hb.QueryHTMLAll(document.node, "a[href]", &links, links.len);
/// for (links[0..@min(count, links.len)]) |link| use(hb.GetHTMLAttribute(link, "href").?);
/// ```
pub fn QueryHTMLAll(hb: *HTMLBase, from: ?*const html.Node, selector: [*:0]const u8, into: ?[*]*html.Node, room: u32) u32 {
    const node = from orelse return 0;
    var found = engine.query.Found{ .into = if (into) |i| i[0..room] else &.{} };
    _query.query(hb, node, selector, &found);
    return found.count;
}
