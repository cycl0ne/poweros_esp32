// SPDX-License-Identifier: MIT
//! SetHTMLAttribute: an attribute set, or taken away.

const std = @import("std");
const sdk = @import("sdk");
const html = sdk.html;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;

/// An element's attribute set to a value, as `setAttribute()` sets it,
/// or taken away, as `removeAttribute()` takes it.
///
/// SYNOPSIS:
/// ```zig
/// fn SetHTMLAttribute(hb: *HTMLBase, element: *html.Node, name: [*:0]const u8, value: ?[*:0]const u8) bool
/// ```
///
/// SINCE: 1.0. LVO -60.
///
/// INPUTS:
/// - `element`: the element.
/// - `name`: the attribute's qualified name, UTF-8.
/// - `value`: its value, UTF-8; null to take the attribute away.
///
/// RESULT:
/// True when it is set, or is no longer there; false for a node that is
/// no element, a name no attribute can have, a value that is not UTF-8,
/// and without the memory.
///
/// BEHAVIOR:
/// The attribute is found as `GetHTMLAttribute` finds it; where there is
/// one, its value is replaced and it keeps its place. Where there is
/// none, one in no namespace is added after the others, its name put in
/// lower case on an HTML element of a document read as HTML. A name may
/// hold any character but white space, NUL, `/`, `=` and `>`, as the
/// DOM has it now. Taking away an attribute that is not there does
/// nothing.
///
/// What depends on the attribute follows at once: `FindHTMLElement`
/// finds the new `id`, `QueryHTML` matches the new `class`, and a
/// template's `shadowrootmode` - read only by the parser - does nothing.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the document.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The value is copied into the document; the old one's room stays the
/// document's until it is given back.
///
/// BUGS:
/// A `select` does not choose again when an option's `selected`
/// changes; `:checked` follows the attributes as they are.
///
/// SEE ALSO:
/// `GetHTMLAttribute`, `CreateHTMLElement`
///
/// EXAMPLES:
/// ```zig
/// _ = hb.SetHTMLAttribute(link, "href", "https://example.org/");
/// _ = hb.SetHTMLAttribute(link, "target", null);
/// ```
pub fn SetHTMLAttribute(_: *HTMLBase, element: *html.Node, name: [*:0]const u8, value: ?[*:0]const u8) bool {
    if (element.kind != html.HTML_ELEMENT) return false;
    const document = element.document orelse return false;
    const wanted = std.mem.span(name);
    const v = value orelse {
        engine.dom.removeAttribute(element, wanted);
        return true;
    };
    return engine.dom.setAttribute(_base.docOf(document), element, wanted, std.mem.span(v));
}
