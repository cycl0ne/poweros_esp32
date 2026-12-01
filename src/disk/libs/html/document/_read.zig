// SPDX-License-Identifier: MIT
//! What ParseHTMLTagList and ReadHTMLFile share: the tags read into the
//! module's options, and the bytes read into a document.

const std = @import("std");
const sdk = @import("sdk");
const html = sdk.html;
const utility = sdk.utility;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;

/// `bytes` read into a document as the tags say; null without the
/// memory.
pub fn read(hb: *HTMLBase, bytes: []const u8, tags: ?[*]const utility.TagItem) ?*html.Document {
    var options = engine.parse.Options{};
    var walk = _base.Tags{ .at = tags };
    while (walk.next()) |item| switch (item.tag) {
        html.HTMLA_Charset => if (item.data != 0) {
            const label: [*:0]const u8 = @ptrFromInt(item.data);
            options.given = engine.encoding.getEncoding(std.mem.span(label));
        },
        html.HTMLA_Address => if (item.data != 0) {
            const address: [*:0]const u8 = @ptrFromInt(item.data);
            options.address = std.mem.span(address);
        },
        html.HTMLA_XML => options.xml = item.data != 0,
        html.HTMLA_Context => if (item.data != 0) {
            const context: *const html.Node = @ptrFromInt(item.data);
            if (context.kind == html.HTML_ELEMENT) {
                options.context = context;
                options.context_quirks = if (context.document) |d| d.quirks else html.HTMLQ_NONE;
            }
        },
        else => {},
    };
    const parsed = engine.parse.parse(_base.memoryOf(hb), bytes, options) catch return null;
    return &parsed.doc.public;
}
