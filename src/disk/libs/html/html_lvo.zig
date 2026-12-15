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
const graphics = sdk.graphics;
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
const CreatePageTagList = @import("page/createpagetaglist.zig").CreatePageTagList;
const DisposePage = @import("page/disposepage.zig").DisposePage;
const LayoutPage = @import("page/layoutpage.zig").LayoutPage;
const PageSize = @import("page/pagesize.zig").PageSize;
const DrawPage = @import("page/drawpage.zig").DrawPage;
const HitPage = @import("page/hitpage.zig").HitPage;
const NodeBox = @import("page/nodebox.zig").NodeBox;
const PageText = @import("page/pagetext.zig").PageText;
const SetNodeState = @import("page/setnodestate.zig").SetNodeState;
const MarkPage = @import("page/markpage.zig").MarkPage;
const ScrollNode = @import("page/scrollnode.zig").ScrollNode;
const NodeScroll = @import("page/nodescroll.zig").NodeScroll;
const ActivateNode = @import("page/activatenode.zig").ActivateNode;
const PageKey = @import("page/pagekey.zig").PageKey;
const FormSubmission = @import("page/formsubmission.zig").FormSubmission;
const FieldValue = @import("page/fieldvalue.zig").FieldValue;
const SetFieldValue = @import("page/setfieldvalue.zig").SetFieldValue;
const TargetText = @import("page/targettext.zig").TargetText;
const ScrollTarget = @import("page/scrolltarget.zig").ScrollTarget;
const RevealNode = @import("page/revealnode.zig").RevealNode;
const PageStale = @import("page/pagestale.zig").PageStale;
const AnimatePage = @import("page/animatepage.zig").AnimatePage;
const DrawPageTagList = @import("page/drawpagetaglist.zig").DrawPageTagList;
const AbortLayout = @import("page/abortlayout.zig").AbortLayout;
const MovedPart = @import("page/movedpart.zig").MovedPart;
const MarkField = @import("page/markfield.zig").MarkField;
const FieldMarkText = @import("page/fieldmarktext.zig").FieldMarkText;
const InsertFieldText = @import("page/insertfieldtext.zig").InsertFieldText;
const FocusNode = @import("page/focusnode.zig").FocusNode;
const ResizeNode = @import("page/resizenode.zig").ResizeNode;
const SetBarState = @import("page/setbarstate.zig").SetBarState;
const PointPage = @import("page/pointpage.zig").PointPage;
const DrawMediaFrame = @import("page/drawmediaframe.zig").DrawMediaFrame;
const MediaFrameSize = @import("page/mediaframesize.zig").MediaFrameSize;
const PagePrefsChanged = @import("page/pageprefschanged.zig").PagePrefsChanged;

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
    @embedFile("page/createpagetaglist.zig"),
    @embedFile("page/disposepage.zig"),
    @embedFile("page/layoutpage.zig"),
    @embedFile("page/pagesize.zig"),
    @embedFile("page/drawpage.zig"),
    @embedFile("page/hitpage.zig"),
    @embedFile("page/nodebox.zig"),
    @embedFile("page/pagetext.zig"),
    @embedFile("page/setnodestate.zig"),
    @embedFile("page/markpage.zig"),
    @embedFile("page/scrollnode.zig"),
    @embedFile("page/nodescroll.zig"),
    @embedFile("page/activatenode.zig"),
    @embedFile("page/pagekey.zig"),
    @embedFile("page/formsubmission.zig"),
    @embedFile("page/fieldvalue.zig"),
    @embedFile("page/setfieldvalue.zig"),
    @embedFile("page/targettext.zig"),
    @embedFile("page/scrolltarget.zig"),
    @embedFile("page/revealnode.zig"),
    @embedFile("page/pagestale.zig"),
    @embedFile("page/animatepage.zig"),
    @embedFile("page/drawpagetaglist.zig"),
    @embedFile("page/abortlayout.zig"),
    @embedFile("page/movedpart.zig"),
    @embedFile("page/markfield.zig"),
    @embedFile("page/fieldmarktext.zig"),
    @embedFile("page/insertfieldtext.zig"),
    @embedFile("page/focusnode.zig"),
    @embedFile("page/resizenode.zig"),
    @embedFile("page/setbarstate.zig"),
    @embedFile("page/pointpage.zig"),
    @embedFile("page/drawmediaframe.zig"),
    @embedFile("page/mediaframesize.zig"),
    @embedFile("page/pageprefschanged.zig"),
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
fn lvoCreatePageTagList(base: *HTMLBase, document: *html.Document, tags: ?[*]const utility.TagItem) callconv(.c) ?*html.Page {
    return CreatePageTagList(base, document, tags);
}
fn lvoDisposePage(base: *HTMLBase, page: ?*html.Page) callconv(.c) void {
    return DisposePage(base, page);
}
fn lvoLayoutPage(base: *HTMLBase, page: *html.Page, width: u32, height: u32) callconv(.c) i32 {
    return LayoutPage(base, page, width, height);
}
fn lvoPageSize(base: *HTMLBase, page: *const html.Page, width: *u32, height: *u32) callconv(.c) void {
    return PageSize(base, page, width, height);
}
fn lvoDrawPage(base: *HTMLBase, page: *html.Page, rp: *graphics.RastPort, x: i32, y: i32, area: *const graphics.Rect) callconv(.c) void {
    return DrawPage(base, page, rp, x, y, area);
}
fn lvoHitPage(base: *HTMLBase, page: *html.Page, x: i32, y: i32, hit: *html.Hit) callconv(.c) bool {
    return HitPage(base, page, x, y, hit);
}
fn lvoNodeBox(base: *HTMLBase, page: *html.Page, node: *const html.Node, box: *graphics.Rect) callconv(.c) bool {
    return NodeBox(base, page, node, box);
}
fn lvoPageText(base: *HTMLBase, page: *html.Page, from: *const html.Place, to: *const html.Place, buffer: ?[*]u8, size: usize) callconv(.c) usize {
    return PageText(base, page, from, to, buffer, size);
}
fn lvoSetNodeState(base: *HTMLBase, page: *html.Page, node: *const html.Node, which: u32, set: u32, damage: *graphics.Rect) callconv(.c) bool {
    return SetNodeState(base, page, node, which, set, damage);
}
fn lvoMarkPage(base: *HTMLBase, page: *html.Page, from: ?*const html.Place, to: ?*const html.Place, damage: *graphics.Rect) callconv(.c) bool {
    return MarkPage(base, page, from, to, damage);
}
fn lvoScrollNode(base: *HTMLBase, page: *html.Page, node: ?*const html.Node, x: i32, y: i32, damage: *graphics.Rect) callconv(.c) bool {
    return ScrollNode(base, page, node, x, y, damage);
}
fn lvoNodeScroll(base: *HTMLBase, page: *html.Page, node: ?*const html.Node, scroll: *html.Scroll) callconv(.c) bool {
    return NodeScroll(base, page, node, scroll);
}

fn lvoActivateNode(base: *HTMLBase, page: *html.Page, node: ?*const html.Node, x: i32, y: i32, damage: *graphics.Rect) callconv(.c) u32 {
    return ActivateNode(base, page, node, x, y, damage);
}

fn lvoPageKey(base: *HTMLBase, page: *html.Page, key: u32, damage: *graphics.Rect) callconv(.c) u32 {
    return PageKey(base, page, key, damage);
}

fn lvoFormSubmission(base: *HTMLBase, page: *html.Page, submission: *html.Submission) callconv(.c) bool {
    return FormSubmission(base, page, submission);
}

fn lvoFieldValue(base: *HTMLBase, page: *html.Page, node: *const html.Node, buffer: ?[*]u8, size: usize) callconv(.c) usize {
    return FieldValue(base, page, node, buffer, size);
}

fn lvoSetFieldValue(base: *HTMLBase, page: *html.Page, node: *const html.Node, value: [*:0]const u8, damage: *graphics.Rect) callconv(.c) bool {
    return SetFieldValue(base, page, node, value, damage);
}

fn lvoTargetText(base: *HTMLBase, page: *html.Page, directives: ?[*:0]const u8, box: *graphics.Rect, damage: *graphics.Rect) callconv(.c) u32 {
    return TargetText(base, page, directives, box, damage);
}

fn lvoScrollTarget(base: *HTMLBase, page: *html.Page, x: i32, y: i32, dx: i32, dy: i32, to: *html.ScrollTo) callconv(.c) bool {
    return ScrollTarget(base, page, x, y, dx, dy, to);
}

fn lvoRevealNode(base: *HTMLBase, page: *html.Page, node: *const html.Node, to: *html.ScrollTo) callconv(.c) bool {
    return RevealNode(base, page, node, to);
}

fn lvoPageStale(base: *HTMLBase, page: *const html.Page) callconv(.c) bool {
    return PageStale(base, page);
}

fn lvoAnimatePage(base: *HTMLBase, page: *html.Page, damage: *graphics.Rect) callconv(.c) u32 {
    return AnimatePage(base, page, damage);
}

fn lvoDrawPageTagList(base: *HTMLBase, page: *html.Page, rp: *graphics.RastPort, x: i32, y: i32, area: *const graphics.Rect, tags: ?[*]const utility.TagItem) callconv(.c) bool {
    return DrawPageTagList(base, page, rp, x, y, area, tags);
}

fn lvoAbortLayout(base: *HTMLBase, page: *html.Page, abort: bool) callconv(.c) void {
    AbortLayout(base, page, abort);
}

fn lvoMovedPart(base: *HTMLBase, page: *html.Page, part: *graphics.Rect) callconv(.c) bool {
    return MovedPart(base, page, part);
}

fn lvoMarkField(base: *HTMLBase, page: *html.Page, x: i32, y: i32, how: u32, damage: *graphics.Rect) callconv(.c) bool {
    return MarkField(base, page, x, y, how, damage);
}

fn lvoFieldMarkText(base: *HTMLBase, page: *html.Page, buffer: ?[*]u8, size: usize) callconv(.c) usize {
    return FieldMarkText(base, page, buffer, size);
}

fn lvoInsertFieldText(base: *HTMLBase, page: *html.Page, text: [*]const u8, length: usize, damage: *graphics.Rect) callconv(.c) u32 {
    return InsertFieldText(base, page, text, length, damage);
}

fn lvoFocusNode(base: *HTMLBase, page: *html.Page) callconv(.c) ?*const html.Node {
    return FocusNode(base, page);
}

fn lvoResizeNode(base: *HTMLBase, page: *html.Page, x: i32, y: i32, how: u32, damage: *graphics.Rect) callconv(.c) bool {
    return ResizeNode(base, page, x, y, how, damage);
}

fn lvoSetBarState(base: *HTMLBase, page: *html.Page, node: ?*const html.Node, part: u32, state: u32, damage: *graphics.Rect) callconv(.c) bool {
    return SetBarState(base, page, node, part, state, damage);
}

fn lvoPointPage(base: *HTMLBase, page: *html.Page, x: i32, y: i32, damage: *graphics.Rect) callconv(.c) bool {
    return PointPage(base, page, x, y, damage);
}

fn lvoDrawMediaFrame(base: *HTMLBase, page: *html.Page, node: *const html.Node, rp: ?*graphics.RastPort, x: i32, y: i32, width: i32, height: i32) callconv(.c) u32 {
    return DrawMediaFrame(base, page, node, rp, x, y, width, height);
}

fn lvoMediaFrameSize(base: *HTMLBase, page: *html.Page, node: *const html.Node, width: *u32, height: *u32) callconv(.c) bool {
    return MediaFrameSize(base, page, node, width, height);
}

fn lvoPagePrefsChanged(base: *HTMLBase, page: *html.Page) callconv(.c) bool {
    return PagePrefsChanged(base, page);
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
    vec(lvoCreatePageTagList),
    vec(lvoDisposePage),
    vec(lvoLayoutPage),
    vec(lvoPageSize),
    vec(lvoDrawPage),
    vec(lvoHitPage),
    vec(lvoNodeBox),
    vec(lvoPageText),
    vec(lvoSetNodeState),
    vec(lvoMarkPage),
    vec(lvoScrollNode),
    vec(lvoNodeScroll),
    vec(lvoActivateNode),
    vec(lvoPageKey),
    vec(lvoFormSubmission),
    vec(lvoFieldValue),
    vec(lvoSetFieldValue),
    vec(lvoTargetText),
    vec(lvoScrollTarget),
    vec(lvoRevealNode),
    vec(lvoPageStale),
    vec(lvoAnimatePage),
    vec(lvoDrawPageTagList),
    vec(lvoAbortLayout),
    vec(lvoMovedPart),
    vec(lvoMarkField),
    vec(lvoFieldMarkText),
    vec(lvoInsertFieldText),
    vec(lvoFocusNode),
    vec(lvoResizeNode),
    vec(lvoSetBarState),
    vec(lvoPointPage),
    vec(lvoDrawMediaFrame),
    vec(lvoMediaFrameSize),
    vec(lvoPagePrefsChanged),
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
