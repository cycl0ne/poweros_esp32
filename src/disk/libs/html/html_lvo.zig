// SPDX-License-Identifier: MIT
//! html.library's jump table: every `lvo<Name>` wrapper, the table of
//! them in slot order, and the checks that hold the table to the SDK's
//! contract - the signatures and the documented LVOs at compile time, the
//! slots and the forwarding in the tests at the end.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const html = sdk.html;
const utility = sdk.utility;
const vec = exec.vec;
const HTMLBase = @import("html_base.zig").HTMLBase;
const html_init = @import("html_init.zig");

const ParseHTMLTagList = @import("document/parsehtmltaglist.zig").ParseHTMLTagList;
const ReadHTMLFile = @import("document/readhtmlfile.zig").ReadHTMLFile;
const DisposeHTMLDocument = @import("document/disposehtmldocument.zig").DisposeHTMLDocument;
const FindHTMLElement = @import("find/findhtmlelement.zig").FindHTMLElement;
const QueryHTML = @import("find/queryhtml.zig").QueryHTML;
const QueryHTMLAll = @import("find/queryhtmlall.zig").QueryHTMLAll;
const GetHTMLAttribute = @import("find/gethtmlattribute.zig").GetHTMLAttribute;
const HTMLText = @import("write/htmltext.zig").HTMLText;
const CreateHTMLElement = @import("build/createhtmlelement.zig").CreateHTMLElement;
const CreateHTMLText = @import("build/createhtmltext.zig").CreateHTMLText;
const SetHTMLAttribute = @import("build/sethtmlattribute.zig").SetHTMLAttribute;
const InsertHTMLNode = @import("build/inserthtmlnode.zig").InsertHTMLNode;
const RemoveHTMLNode = @import("build/removehtmlnode.zig").RemoveHTMLNode;
const FormatHTML = @import("write/formathtml.zig").FormatHTML;

/// html.library's interface, as the SDK generates it from
/// sdk/fd/html_lib.fd.
const interface = sdk.interface.html;
const LVO = interface.LVO;

comptime {
    for (@typeInfo(LVO).@"struct".decls) |d| {
        const f = @field(@This(), "lvo" ++ d.name);
        if (!exec.libraries.sameSignature(@TypeOf(&f), @field(interface.Fn, d.name))) {
            @compileError("html.library: lvo" ++ d.name ++ " does not match the SDK's type");
        }
    }
}

// Every call's contract is in the list, once, and documents the LVO the
// .fd gives it.
comptime {
    @setEvalBranchQuota(10_000_000);
    exec.libraries.checkContractFiles(&contract_files, LVO, "html.library", "pub fn ");
}

/// The files whose call carries its contract, above `pub fn <Name>`.
const contract_files = [_][]const u8{
    @embedFile("document/parsehtmltaglist.zig"),
    @embedFile("document/readhtmlfile.zig"),
    @embedFile("document/disposehtmldocument.zig"),
    @embedFile("find/findhtmlelement.zig"),
    @embedFile("find/queryhtml.zig"),
    @embedFile("find/queryhtmlall.zig"),
    @embedFile("find/gethtmlattribute.zig"),
    @embedFile("write/htmltext.zig"),
    @embedFile("build/createhtmlelement.zig"),
    @embedFile("build/createhtmltext.zig"),
    @embedFile("build/sethtmlattribute.zig"),
    @embedFile("build/inserthtmlnode.zig"),
    @embedFile("build/removehtmlnode.zig"),
    @embedFile("write/formathtml.zig"),
};

fn lvoParseHTMLTagList(base: *HTMLBase, bytes: [*]const u8, length: usize, tags: ?[*]const utility.TagItem) callconv(.c) ?*html.Document {
    return ParseHTMLTagList(base, bytes, length, tags);
}
fn lvoReadHTMLFile(base: *HTMLBase, name: [*:0]const u8, tags: ?[*]const utility.TagItem) callconv(.c) ?*html.Document {
    return ReadHTMLFile(base, name, tags);
}
fn lvoDisposeHTMLDocument(base: *HTMLBase, document: ?*html.Document) callconv(.c) void {
    return DisposeHTMLDocument(base, document);
}
fn lvoFindHTMLElement(base: *HTMLBase, document: ?*const html.Document, id: [*:0]const u8) callconv(.c) ?*html.Node {
    return FindHTMLElement(base, document, id);
}
fn lvoQueryHTML(base: *HTMLBase, from: ?*const html.Node, selector: [*:0]const u8) callconv(.c) ?*html.Node {
    return QueryHTML(base, from, selector);
}
fn lvoQueryHTMLAll(base: *HTMLBase, from: ?*const html.Node, selector: [*:0]const u8, into: ?[*]*html.Node, room: u32) callconv(.c) u32 {
    return QueryHTMLAll(base, from, selector, into, room);
}
fn lvoGetHTMLAttribute(base: *HTMLBase, element: ?*const html.Node, name: [*:0]const u8) callconv(.c) ?[*:0]const u8 {
    return GetHTMLAttribute(base, element, name);
}
fn lvoHTMLText(base: *HTMLBase, node: ?*const html.Node, buffer: ?[*]u8, size: usize) callconv(.c) usize {
    return HTMLText(base, node, buffer, size);
}
fn lvoCreateHTMLElement(base: *HTMLBase, document: *html.Document, name: [*:0]const u8) callconv(.c) ?*html.Node {
    return CreateHTMLElement(base, document, name);
}
fn lvoCreateHTMLText(base: *HTMLBase, document: *html.Document, text: [*]const u8, length: u32) callconv(.c) ?*html.Node {
    return CreateHTMLText(base, document, text, length);
}
fn lvoSetHTMLAttribute(base: *HTMLBase, element: *html.Node, name: [*:0]const u8, value: ?[*:0]const u8) callconv(.c) bool {
    return SetHTMLAttribute(base, element, name, value);
}
fn lvoInsertHTMLNode(base: *HTMLBase, parent: *html.Node, node: *html.Node, before: ?*html.Node) callconv(.c) bool {
    return InsertHTMLNode(base, parent, node, before);
}
fn lvoRemoveHTMLNode(base: *HTMLBase, node: *html.Node) callconv(.c) void {
    return RemoveHTMLNode(base, node);
}
fn lvoFormatHTML(base: *HTMLBase, node: ?*const html.Node, buffer: ?[*]u8, size: usize, flags: u32) callconv(.c) usize {
    return FormatHTML(base, node, buffer, size, flags);
}

/// The jump table, in slot order: the standard vectors, then one
/// `lvo<Name>` per `.fd` line.
pub const vectors = [_]*const anyopaque{
    vec(exec.libOpen),
    vec(exec.libClose),
    vec(html_init.expungeVector),
    vec(exec.libExtFunc),
    vec(lvoParseHTMLTagList),
    vec(lvoReadHTMLFile),
    vec(lvoDisposeHTMLDocument),
    vec(lvoFindHTMLElement),
    vec(lvoQueryHTML),
    vec(lvoQueryHTMLAll),
    vec(lvoGetHTMLAttribute),
    vec(lvoHTMLText),
    vec(lvoCreateHTMLElement),
    vec(lvoCreateHTMLText),
    vec(lvoSetHTMLAttribute),
    vec(lvoInsertHTMLNode),
    vec(lvoRemoveHTMLNode),
    vec(lvoFormatHTML),
};

// --- tests (host: ./zig build test) -----------------------------------------

const testing = std.testing;

test "the jump table: the standard four, then this library's own" {
    try testing.expectEqual(@as(usize, 4 + @typeInfo(LVO).@"struct".decls.len), vectors.len);
    inline for (@typeInfo(LVO).@"struct".decls) |d| {
        const index: usize = @intCast(@divExact(-@field(LVO, d.name), exec.slot_size) - 1);
        try testing.expectEqual(vec(@field(@This(), "lvo" ++ d.name)), vectors[index]);
    }
}

test "every wrapper hands its parameters on, in order, to the call it is named after" {
    try exec.libraries.checkForwarding(@embedFile("html_lvo.zig"), LVO, &.{});
}
