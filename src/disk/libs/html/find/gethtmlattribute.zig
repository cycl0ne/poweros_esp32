// SPDX-License-Identifier: MIT
//! GetHTMLAttribute: an attribute's value.

const std = @import("std");
const sdk = @import("sdk");
const html = sdk.html;
const engine = @import("html");
const HTMLBase = @import("../html_base.zig").HTMLBase;

/// The value of an element's attribute, as `getAttribute()` reads it.
///
/// SYNOPSIS:
/// ```zig
/// fn GetHTMLAttribute(hb: *HTMLBase, element: ?*const html.Node, name: [*:0]const u8) ?[*:0]const u8
/// ```
///
/// SINCE: 1.0. LVO -44.
///
/// INPUTS:
/// - `element`: the element; null, or another kind of node, has none.
/// - `name`: the attribute's qualified name, UTF-8 - `href`,
///   `xlink:href`, `xml:lang`.
///
/// RESULT:
/// Its value, UTF-8 with a NUL; null where it has none of that name.
///
/// BEHAVIOR:
/// The name is matched against each attribute's prefix and local name
/// together, as written. On an HTML element of a document read as HTML
/// it is matched in any case of ASCII letters, as the attributes'
/// names there are all lower case; elsewhere - SVG's, MathML's, any of
/// an XML document - as given. Where two attributes have that name,
/// which only XML in two namespaces gives, the first is found. The
/// value's `length` in the node's `attributes` counts a NUL it may hold.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe in itself; nothing is allocated.
/// - Locks: none taken; the caller keeps other tasks off the document.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The value is the document's, good until the attribute is set again
/// or taken away, or the document is given back.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `SetHTMLAttribute`, `FindHTMLElement`
///
/// EXAMPLES:
/// ```zig
/// const href = hb.GetHTMLAttribute(link, "href") orelse continue;
/// ```
pub fn GetHTMLAttribute(_: *HTMLBase, element: ?*const html.Node, name: [*:0]const u8) ?[*:0]const u8 {
    const node = element orelse return null;
    if (node.kind != html.HTML_ELEMENT) return null;
    const a = engine.dom.getAttribute(node, std.mem.span(name)) orelse return null;
    return a.value;
}
