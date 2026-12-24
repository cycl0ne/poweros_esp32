// SPDX-License-Identifier: MIT
//! css.library's jump table: every `lvo<Name>` wrapper, the table of them
//! in slot order, and the checks that hold the table to the SDK's
//! contract - the signatures and the documented LVOs at compile time, the
//! slots and the forwarding in the tests at the end.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const utility = sdk.utility;
const css = sdk.css;
const vec = exec.vec;
const CSSBase = @import("css_base.zig").CSSBase;
const css_init = @import("css_init.zig");

const ParseSheetTagList = @import("sheet/parsesheettaglist.zig").ParseSheetTagList;
const DisposeSheet = @import("sheet/disposesheet.zig").DisposeSheet;
const SheetImport = @import("sheet/sheetimport.zig").SheetImport;
const ImportSheet = @import("sheet/importsheet.zig").ImportSheet;
const ParseDeclarations = @import("sheet/parsedeclarations.zig").ParseDeclarations;
const DisposeDeclarations = @import("sheet/disposedeclarations.zig").DisposeDeclarations;
const CreateCascadeTagList = @import("cascade/createcascadetaglist.zig").CreateCascadeTagList;
const DisposeCascade = @import("cascade/disposecascade.zig").DisposeCascade;
const AddSheet = @import("cascade/addsheet.zig").AddSheet;
const CascadeUsesHas = @import("cascade/cascadeuseshas.zig").CascadeUsesHas;
const StyleElement = @import("cascade/styleelement.zig").StyleElement;
const StylePseudo = @import("cascade/stylepseudo.zig").StylePseudo;
const LeaveElement = @import("cascade/leaveelement.zig").LeaveElement;
const ResetCascade = @import("cascade/resetcascade.zig").ResetCascade;
const ParseSelector = @import("selector/parseselector.zig").ParseSelector;
const DisposeSelector = @import("selector/disposeselector.zig").DisposeSelector;
const MatchSelector = @import("selector/matchselector.zig").MatchSelector;
const ParseColour = @import("colour/parsecolour.zig").ParseColour;
const MarkElement = @import("cascade/markelement.zig").MarkElement;
const CascadeMarkWords = @import("cascade/cascademarkwords.zig").CascadeMarkWords;
const CalcValue = @import("value/calcvalue.zig").CalcValue;
const ParseHints = @import("sheet/parsehints.zig").ParseHints;
const EnterShadowTree = @import("cascade/entershadowtree.zig").EnterShadowTree;
const LeaveShadowTree = @import("cascade/leaveshadowtree.zig").LeaveShadowTree;
const AddSelector = @import("selector/addselector.zig").AddSelector;
const ScopeElement = @import("cascade/scopeelement.zig").ScopeElement;
const SystemColour = @import("colour/systemcolour.zig").SystemColour;
const StyleOver = @import("cascade/styleover.zig").StyleOver;
const MatchMediaA = @import("cascade/matchmedia.zig").MatchMediaA;
const SourceSizeA = @import("cascade/sourcesize.zig").SourceSizeA;
const FontFace = @import("cascade/fontface.zig").FontFace;
const StateEffects = @import("cascade/stateeffects.zig").StateEffects;
const RestartCascade = @import("cascade/restartcascade.zig").RestartCascade;
const StartTransitions = @import("cascade/starttransitions.zig").StartTransitions;
const FreeTransitions = @import("cascade/freetransitions.zig").FreeTransitions;
const GatherElement = @import("cascade/gatherelement.zig").GatherElement;
const StyleAheadTagList = @import("cascade/styleahead.zig").StyleAheadTagList;
const StyleCue = @import("cascade/stylecue.zig").StyleCue;
const AttachCueSheets = @import("cascade/attachcuesheets.zig").AttachCueSheets;
const CounterStyle = @import("cascade/counterstyle.zig").CounterStyle;
const CalcValueWith = @import("value/calcvaluewith.zig").CalcValueWith;
const StylePositionTry = @import("cascade/stylepositiontry.zig").StylePositionTry;

/// css.library's interface, as the SDK generates it from sdk/fd/css_lib.fd.
const interface = sdk.interface.css;
const LVO = interface.LVO;

comptime {
    for (@typeInfo(LVO).@"struct".decls) |d| {
        const f = @field(@This(), "lvo" ++ d.name);
        if (!exec.libraries.sameSignature(@TypeOf(&f), @field(interface.Fn, d.name))) {
            @compileError("css.library: lvo" ++ d.name ++ " does not match the SDK's type");
        }
    }
}

// Every call's contract is in the list, once, and documents the LVO the
// .fd gives it.
comptime {
    @setEvalBranchQuota(10_000_000);
    exec.libraries.checkContractFiles(&contract_files, LVO, "css.library", "pub fn ");
}

/// The files whose call carries its contract, above `pub fn <Name>`.
const contract_files = [_][]const u8{
    @embedFile("sheet/parsesheettaglist.zig"),
    @embedFile("sheet/disposesheet.zig"),
    @embedFile("sheet/sheetimport.zig"),
    @embedFile("sheet/importsheet.zig"),
    @embedFile("sheet/parsedeclarations.zig"),
    @embedFile("sheet/disposedeclarations.zig"),
    @embedFile("cascade/createcascadetaglist.zig"),
    @embedFile("cascade/disposecascade.zig"),
    @embedFile("cascade/addsheet.zig"),
    @embedFile("cascade/cascadeuseshas.zig"),
    @embedFile("cascade/styleelement.zig"),
    @embedFile("cascade/stylepseudo.zig"),
    @embedFile("cascade/leaveelement.zig"),
    @embedFile("cascade/resetcascade.zig"),
    @embedFile("selector/parseselector.zig"),
    @embedFile("selector/disposeselector.zig"),
    @embedFile("selector/matchselector.zig"),
    @embedFile("colour/parsecolour.zig"),
    @embedFile("cascade/markelement.zig"),
    @embedFile("cascade/cascademarkwords.zig"),
    @embedFile("value/calcvalue.zig"),
    @embedFile("sheet/parsehints.zig"),
    @embedFile("cascade/entershadowtree.zig"),
    @embedFile("cascade/leaveshadowtree.zig"),
    @embedFile("selector/addselector.zig"),
    @embedFile("cascade/scopeelement.zig"),
    @embedFile("colour/systemcolour.zig"),
    @embedFile("cascade/styleover.zig"),
    @embedFile("cascade/matchmedia.zig"),
    @embedFile("cascade/sourcesize.zig"),
    @embedFile("cascade/fontface.zig"),
    @embedFile("cascade/stateeffects.zig"),
    @embedFile("cascade/restartcascade.zig"),
    @embedFile("cascade/starttransitions.zig"),
    @embedFile("cascade/freetransitions.zig"),
    @embedFile("cascade/gatherelement.zig"),
    @embedFile("cascade/styleahead.zig"),
    @embedFile("cascade/stylecue.zig"),
    @embedFile("cascade/attachcuesheets.zig"),
    @embedFile("cascade/counterstyle.zig"),
    @embedFile("value/calcvaluewith.zig"),
    @embedFile("cascade/stylepositiontry.zig"),
};

fn lvoParseSheetTagList(cb: *CSSBase, text: [*]const u8, length: usize, tags: ?[*]const utility.TagItem) callconv(.c) ?*css.Sheet {
    return ParseSheetTagList(cb, text, length, tags);
}
fn lvoDisposeSheet(cb: *CSSBase, sheet: ?*css.Sheet) callconv(.c) void {
    return DisposeSheet(cb, sheet);
}
fn lvoSheetImport(cb: *CSSBase, sheet: *const css.Sheet, index: u32) callconv(.c) ?[*:0]const u8 {
    return SheetImport(cb, sheet, index);
}
fn lvoImportSheet(cb: *CSSBase, sheet: *css.Sheet, index: u32, imported: *css.Sheet) callconv(.c) bool {
    return ImportSheet(cb, sheet, index, imported);
}
fn lvoParseDeclarations(cb: *CSSBase, text: [*]const u8, length: usize) callconv(.c) ?*css.Declarations {
    return ParseDeclarations(cb, text, length);
}
fn lvoDisposeDeclarations(cb: *CSSBase, declarations: ?*css.Declarations) callconv(.c) void {
    return DisposeDeclarations(cb, declarations);
}
fn lvoCreateCascadeTagList(cb: *CSSBase, tags: ?[*]const utility.TagItem) callconv(.c) ?*css.Cascade {
    return CreateCascadeTagList(cb, tags);
}
fn lvoDisposeCascade(cb: *CSSBase, cascade: ?*css.Cascade) callconv(.c) void {
    return DisposeCascade(cb, cascade);
}
fn lvoAddSheet(cb: *CSSBase, cascade: *css.Cascade, sheet: *css.Sheet) callconv(.c) bool {
    return AddSheet(cb, cascade, sheet);
}
fn lvoCascadeUsesHas(cb: *CSSBase, cascade: *const css.Cascade) callconv(.c) bool {
    return CascadeUsesHas(cb, cascade);
}
fn lvoStyleElement(cb: *CSSBase, cascade: *css.Cascade, element: *const css.Element) callconv(.c) ?*const css.Style {
    return StyleElement(cb, cascade, element);
}
fn lvoStylePseudo(cb: *CSSBase, cascade: *css.Cascade, pseudo: u32) callconv(.c) ?*const css.Style {
    return StylePseudo(cb, cascade, pseudo);
}
fn lvoLeaveElement(cb: *CSSBase, cascade: *css.Cascade) callconv(.c) void {
    return LeaveElement(cb, cascade);
}
fn lvoResetCascade(cb: *CSSBase, cascade: *css.Cascade, tags: ?[*]const utility.TagItem) callconv(.c) void {
    return ResetCascade(cb, cascade, tags);
}
fn lvoParseSelector(cb: *CSSBase, text: [*]const u8, length: usize) callconv(.c) ?*css.Selector {
    return ParseSelector(cb, text, length);
}
fn lvoDisposeSelector(cb: *CSSBase, selector: ?*css.Selector) callconv(.c) void {
    return DisposeSelector(cb, selector);
}
fn lvoMatchSelector(cb: *CSSBase, cascade: *css.Cascade, selector: *const css.Selector) callconv(.c) bool {
    return MatchSelector(cb, cascade, selector);
}
fn lvoParseColour(cb: *CSSBase, text: [*]const u8, length: usize, colour: *u32) callconv(.c) bool {
    return ParseColour(cb, text, length, colour);
}
fn lvoMarkElement(cb: *CSSBase, cascade: *css.Cascade, element: *const css.Element) callconv(.c) bool {
    return MarkElement(cb, cascade, element);
}
fn lvoCascadeMarkWords(cb: *CSSBase, cascade: *const css.Cascade) callconv(.c) u32 {
    return CascadeMarkWords(cb, cascade);
}
fn lvoCalcValue(cb: *CSSBase, calc: *const css.Calc, basis: f32) callconv(.c) f32 {
    return CalcValue(cb, calc, basis);
}
fn lvoParseHints(cb: *CSSBase, hints: [*]const css.Hint, count: u32) callconv(.c) ?*css.Declarations {
    return ParseHints(cb, hints, count);
}
fn lvoEnterShadowTree(cb: *CSSBase, cascade: *css.Cascade, host: ?*const css.Style) callconv(.c) bool {
    return EnterShadowTree(cb, cascade, host);
}
fn lvoLeaveShadowTree(cb: *CSSBase, cascade: *css.Cascade) callconv(.c) void {
    return LeaveShadowTree(cb, cascade);
}
fn lvoAddSelector(cb: *CSSBase, cascade: *css.Cascade, selector: *const css.Selector) callconv(.c) bool {
    return AddSelector(cb, cascade, selector);
}
fn lvoScopeElement(cb: *CSSBase, cascade: *css.Cascade) callconv(.c) void {
    return ScopeElement(cb, cascade);
}
fn lvoSystemColour(cb: *CSSBase, cascade: *const css.Cascade, element: ?*const css.Style, colour: u32) callconv(.c) u32 {
    return SystemColour(cb, cascade, element, colour);
}
fn lvoStyleOver(cb: *CSSBase, cascade: *css.Cascade, pseudo: u32, up: u32, parent: *const css.Style) callconv(.c) ?*const css.Style {
    return StyleOver(cb, cascade, pseudo, up, parent);
}
fn lvoMatchMediaA(cb: *CSSBase, cascade: *css.Cascade, query: [*:0]const u8) callconv(.c) bool {
    return MatchMediaA(cb, cascade, query);
}
fn lvoSourceSizeA(cb: *CSSBase, cascade: *css.Cascade, sizes: [*:0]const u8) callconv(.c) f32 {
    return SourceSizeA(cb, cascade, sizes);
}
fn lvoFontFace(cb: *CSSBase, cascade: *css.Cascade, index: u32) callconv(.c) ?*const css.FontFace {
    return FontFace(cb, cascade, index);
}
fn lvoStateEffects(cb: *CSSBase, cascade: *css.Cascade, element: *const css.Element, states: *const css.ElementState) callconv(.c) u32 {
    return StateEffects(cb, cascade, element, states);
}
fn lvoRestartCascade(cb: *CSSBase, cascade: *css.Cascade) callconv(.c) void {
    return RestartCascade(cb, cascade);
}
fn lvoStartTransitions(cb: *CSSBase, cascade: *css.Cascade, element: *css.Element, before: *const css.Style, after: *const css.Style) callconv(.c) bool {
    return StartTransitions(cb, cascade, element, before, after);
}
fn lvoFreeTransitions(cb: *CSSBase, cascade: *css.Cascade, transitions: ?*css.Transitions) callconv(.c) void {
    return FreeTransitions(cb, cascade, transitions);
}
fn lvoGatherElement(cb: *CSSBase, cascade: *css.Cascade, element: *const css.Element) callconv(.c) bool {
    return GatherElement(cb, cascade, element);
}
fn lvoStyleAheadTagList(cb: *CSSBase, cascade: *css.Cascade, tags: ?[*]const utility.TagItem) callconv(.c) u32 {
    return StyleAheadTagList(cb, cascade, tags);
}
fn lvoStyleCue(cb: *CSSBase, cascade: *css.Cascade, node: *const css.Element, parent: *const css.Style) callconv(.c) ?*const css.Style {
    return StyleCue(cb, cascade, node, parent);
}
fn lvoAttachCueSheets(cb: *CSSBase, cascade: *css.Cascade, sheets: ?[*]const *css.Sheet, count: u32) callconv(.c) bool {
    return AttachCueSheets(cb, cascade, sheets, count);
}
fn lvoCounterStyle(cb: *CSSBase, cascade: *css.Cascade, name: [*:0]const u8) callconv(.c) ?*const css.CounterStyle {
    return CounterStyle(cb, cascade, name);
}
fn lvoCalcValueWith(cb: *CSSBase, calc: *const css.Calc, basis: f32, anchors: ?*const css.AnchorQuery) callconv(.c) f32 {
    return CalcValueWith(cb, calc, basis, anchors);
}
fn lvoStylePositionTry(cb: *CSSBase, cascade: *css.Cascade, own: *const css.Style, index: u32) callconv(.c) ?*const css.Style {
    return StylePositionTry(cb, cascade, own, index);
}

pub const vectors = [_]*const anyopaque{
    vec(css_init.openCSS),
    vec(css_init.closeCSS),
    vec(css_init.expungeCSS),
    vec(exec.libExtFunc),
    vec(lvoParseSheetTagList),
    vec(lvoDisposeSheet),
    vec(lvoSheetImport),
    vec(lvoImportSheet),
    vec(lvoParseDeclarations),
    vec(lvoDisposeDeclarations),
    vec(lvoCreateCascadeTagList),
    vec(lvoDisposeCascade),
    vec(lvoAddSheet),
    vec(lvoCascadeUsesHas),
    vec(lvoStyleElement),
    vec(lvoStylePseudo),
    vec(lvoLeaveElement),
    vec(lvoResetCascade),
    vec(lvoParseSelector),
    vec(lvoDisposeSelector),
    vec(lvoMatchSelector),
    vec(lvoParseColour),
    vec(lvoMarkElement),
    vec(lvoCascadeMarkWords),
    vec(lvoCalcValue),
    vec(lvoParseHints),
    vec(lvoEnterShadowTree),
    vec(lvoLeaveShadowTree),
    vec(lvoAddSelector),
    vec(lvoScopeElement),
    vec(lvoSystemColour),
    vec(lvoStyleOver),
    vec(lvoMatchMediaA),
    vec(lvoSourceSizeA),
    vec(lvoFontFace),
    vec(lvoStateEffects),
    vec(lvoRestartCascade),
    vec(lvoStartTransitions),
    vec(lvoFreeTransitions),
    vec(lvoGatherElement),
    vec(lvoStyleAheadTagList),
    vec(lvoStyleCue),
    vec(lvoAttachCueSheets),
    vec(lvoCounterStyle),
    vec(lvoCalcValueWith),
    vec(lvoStylePositionTry),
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
    try exec.libraries.checkForwarding(@embedFile("css_lvo.zig"), LVO, &.{});
}
