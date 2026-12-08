// SPDX-License-Identifier: MPL-2.0
//! unicode.library's jump table: every `lvo<Name>` wrapper, the table of
//! them in slot order, and the checks that hold the table to the SDK's
//! contract - the signatures and the documented LVOs at compile time, the
//! slots and the forwarding in the tests at the end.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const unicode = sdk.unicode;
const vec = exec.vec;
const unicode_base = @import("unicode_base.zig");
const UnicodeBase = unicode_base.UnicodeBase;
const FoldChar = @import("case/foldchar.zig").FoldChar;
const UpperChar = @import("case/upperchar.zig").UpperChar;
const LowerChar = @import("case/lowerchar.zig").LowerChar;
const TitleChar = @import("case/titlechar.zig").TitleChar;
const FullCase = @import("case/fullcase.zig").FullCase;
const IsCased = @import("case/iscased.zig").IsCased;
const IsCaseIgnorable = @import("case/iscaseignorable.zig").IsCaseIgnorable;
const IsFinalSigma = @import("case/isfinalsigma.zig").IsFinalSigma;
const CharClass = @import("chars/charclass.zig").CharClass;
const CharWidth = @import("chars/charwidth.zig").CharWidth;
const CharEmoji = @import("chars/charemoji.zig").CharEmoji;
const FullWidthChar = @import("chars/fullwidthchar.zig").FullWidthChar;
const BaseLetter = @import("chars/baseletter.zig").BaseLetter;
const MirrorChar = @import("chars/mirrorchar.zig").MirrorChar;
const ComposeChars = @import("chars/composechars.zig").ComposeChars;
const ClusterEnd = @import("clusters/clusterend.zig").ClusterEnd;
const ClusterStart = @import("clusters/clusterstart.zig").ClusterStart;
const IsPictured = @import("clusters/ispictured.zig").IsPictured;
const CompareFolded = @import("compare/comparefolded.zig").CompareFolded;
const NextLineBreak = @import("breaks/nextlinebreak.zig").NextLineBreak;
const NextWordBreak = @import("breaks/nextwordbreak.zig").NextWordBreak;
const GetCharSet = @import("sets/getcharset.zig").GetCharSet;
const GetCharStrings = @import("sets/getcharstrings.zig").GetCharStrings;
const FoldCharSet = @import("sets/foldcharset.zig").FoldCharSet;
const IsIdStart = @import("chars/isidstart.zig").IsIdStart;
const IsIdContinue = @import("chars/isidcontinue.zig").IsIdContinue;
const IsSpace = @import("chars/isspace.zig").IsSpace;
const IsSoftDotted = @import("chars/issoftdotted.zig").IsSoftDotted;
const CombiningClass = @import("chars/combiningclass.zig").CombiningClass;
const NormalizeText = @import("normal/normalizetext.zig").NormalizeText;
const IsNormalized = @import("normal/isnormalized.zig").IsNormalized;
const CharScript = @import("chars/charscript.zig").CharScript;
const CharJoining = @import("chars/charjoining.zig").CharJoining;
const CharBidi = @import("chars/charbidi.zig").CharBidi;
const BracketPair = @import("chars/bracketpair.zig").BracketPair;
const DecomposeChar = @import("normal/decomposechar.zig").DecomposeChar;
const CharOrientation = @import("chars/charorientation.zig").CharOrientation;

/// unicode.library's interface, as the SDK generates it from
/// sdk/fd/unicode_lib.fd.
const interface = sdk.interface.unicode;
const LVO = interface.LVO;

comptime {
    for (@typeInfo(LVO).@"struct".decls) |d| {
        const f = @field(@This(), "lvo" ++ d.name);
        if (!exec.libraries.sameSignature(@TypeOf(&f), @field(interface.Fn, d.name))) {
            @compileError("unicode.library: lvo" ++ d.name ++ " does not match the SDK's type");
        }
    }
}

// Every call's contract is in the list, once, and documents the LVO the
// .fd gives it.
comptime {
    @setEvalBranchQuota(10_000_000);
    exec.libraries.checkContractFiles(&contract_files, LVO, "unicode.library", "pub fn ");
}

/// The files whose call carries its contract, above `pub fn <Name>`.
const contract_files = [_][]const u8{
    @embedFile("case/foldchar.zig"),
    @embedFile("case/upperchar.zig"),
    @embedFile("case/lowerchar.zig"),
    @embedFile("case/titlechar.zig"),
    @embedFile("case/fullcase.zig"),
    @embedFile("case/iscased.zig"),
    @embedFile("case/iscaseignorable.zig"),
    @embedFile("case/isfinalsigma.zig"),
    @embedFile("chars/charclass.zig"),
    @embedFile("chars/charwidth.zig"),
    @embedFile("chars/charemoji.zig"),
    @embedFile("chars/fullwidthchar.zig"),
    @embedFile("chars/baseletter.zig"),
    @embedFile("chars/mirrorchar.zig"),
    @embedFile("chars/composechars.zig"),
    @embedFile("clusters/clusterend.zig"),
    @embedFile("clusters/clusterstart.zig"),
    @embedFile("clusters/ispictured.zig"),
    @embedFile("compare/comparefolded.zig"),
    @embedFile("breaks/nextlinebreak.zig"),
    @embedFile("breaks/nextwordbreak.zig"),
    @embedFile("sets/getcharset.zig"),
    @embedFile("sets/getcharstrings.zig"),
    @embedFile("sets/foldcharset.zig"),
    @embedFile("chars/isidstart.zig"),
    @embedFile("chars/isidcontinue.zig"),
    @embedFile("chars/isspace.zig"),
    @embedFile("chars/issoftdotted.zig"),
    @embedFile("chars/combiningclass.zig"),
    @embedFile("normal/normalizetext.zig"),
    @embedFile("normal/isnormalized.zig"),
    @embedFile("chars/charscript.zig"),
    @embedFile("chars/charjoining.zig"),
    @embedFile("chars/charbidi.zig"),
    @embedFile("chars/bracketpair.zig"),
    @embedFile("normal/decomposechar.zig"),
    @embedFile("chars/charorientation.zig"),
};

fn lvoFoldChar(ub: *UnicodeBase, char: u32) callconv(.c) u32 {
    return FoldChar(ub, char);
}
fn lvoUpperChar(ub: *UnicodeBase, char: u32) callconv(.c) u32 {
    return UpperChar(ub, char);
}
fn lvoLowerChar(ub: *UnicodeBase, char: u32) callconv(.c) u32 {
    return LowerChar(ub, char);
}
fn lvoTitleChar(ub: *UnicodeBase, char: u32) callconv(.c) u32 {
    return TitleChar(ub, char);
}
fn lvoFullCase(ub: *UnicodeBase, char: u32, how: u32, into: *[3]u32) callconv(.c) u32 {
    return FullCase(ub, char, how, into);
}
fn lvoIsCased(ub: *UnicodeBase, char: u32) callconv(.c) bool {
    return IsCased(ub, char);
}
fn lvoIsCaseIgnorable(ub: *UnicodeBase, char: u32) callconv(.c) bool {
    return IsCaseIgnorable(ub, char);
}
fn lvoIsFinalSigma(ub: *UnicodeBase, before: [*]const u8, before_length: usize, after: [*]const u8, after_length: usize) callconv(.c) bool {
    return IsFinalSigma(ub, before, before_length, after, after_length);
}
fn lvoCharClass(ub: *UnicodeBase, char: u32) callconv(.c) unicode.Class {
    return CharClass(ub, char);
}
fn lvoCharWidth(ub: *UnicodeBase, char: u32) callconv(.c) u32 {
    return CharWidth(ub, char);
}
fn lvoCharEmoji(ub: *UnicodeBase, char: u32) callconv(.c) unicode.Emoji {
    return CharEmoji(ub, char);
}
fn lvoFullWidthChar(ub: *UnicodeBase, char: u32) callconv(.c) u32 {
    return FullWidthChar(ub, char);
}
fn lvoBaseLetter(ub: *UnicodeBase, char: u32) callconv(.c) u32 {
    return BaseLetter(ub, char);
}
fn lvoMirrorChar(ub: *UnicodeBase, char: u32) callconv(.c) u32 {
    return MirrorChar(ub, char);
}
fn lvoComposeChars(ub: *UnicodeBase, first: u32, second: u32) callconv(.c) u32 {
    return ComposeChars(ub, first, second);
}
fn lvoClusterEnd(ub: *UnicodeBase, text: [*]const u8, length: usize, start: usize) callconv(.c) usize {
    return ClusterEnd(ub, text, length, start);
}
fn lvoClusterStart(ub: *UnicodeBase, text: [*]const u8, length: usize, at: usize) callconv(.c) usize {
    return ClusterStart(ub, text, length, at);
}
fn lvoIsPictured(ub: *UnicodeBase, cluster: [*]const u8, length: usize) callconv(.c) bool {
    return IsPictured(ub, cluster, length);
}
fn lvoCompareFolded(ub: *UnicodeBase, one: [*]const u8, one_length: usize, other: [*]const u8, other_length: usize) callconv(.c) i32 {
    return CompareFolded(ub, one, one_length, other, other_length);
}
fn lvoNextLineBreak(ub: *UnicodeBase, breaker: *unicode.LineBreaker, place: *unicode.LineBreak) callconv(.c) bool {
    return NextLineBreak(ub, breaker, place);
}
fn lvoNextWordBreak(ub: *UnicodeBase, breaker: *unicode.WordBreaker, at: *usize) callconv(.c) bool {
    return NextWordBreak(ub, breaker, at);
}
fn lvoGetCharSet(ub: *UnicodeBase, name: [*:0]const u8, value: ?[*:0]const u8, flags: u32, into: ?[*][2]u32, capacity: u32) callconv(.c) u32 {
    return GetCharSet(ub, name, value, flags, into, capacity);
}
fn lvoGetCharStrings(ub: *UnicodeBase, name: [*:0]const u8, flags: u32, into: ?[*]u8, size: u32) callconv(.c) u32 {
    return GetCharStrings(ub, name, flags, into, size);
}
fn lvoFoldCharSet(ub: *UnicodeBase, set: [*]const [2]u32, count: u32, how: u32, into: ?[*][2]u32, capacity: u32) callconv(.c) u32 {
    return FoldCharSet(ub, set, count, how, into, capacity);
}
fn lvoIsIdStart(ub: *UnicodeBase, char: u32) callconv(.c) bool {
    return IsIdStart(ub, char);
}
fn lvoIsIdContinue(ub: *UnicodeBase, char: u32) callconv(.c) bool {
    return IsIdContinue(ub, char);
}
fn lvoIsSpace(ub: *UnicodeBase, char: u32) callconv(.c) bool {
    return IsSpace(ub, char);
}
fn lvoIsSoftDotted(ub: *UnicodeBase, char: u32) callconv(.c) bool {
    return IsSoftDotted(ub, char);
}
fn lvoCombiningClass(ub: *UnicodeBase, char: u32) callconv(.c) u32 {
    return CombiningClass(ub, char);
}
fn lvoNormalizeText(ub: *UnicodeBase, text: [*]const u8, length: usize, form: u32, into: ?[*]u8, size: usize) callconv(.c) usize {
    return NormalizeText(ub, text, length, form, into, size);
}
fn lvoIsNormalized(ub: *UnicodeBase, text: [*]const u8, length: usize, form: u32) callconv(.c) bool {
    return IsNormalized(ub, text, length, form);
}
fn lvoCharScript(ub: *UnicodeBase, char: u32, how: u32) callconv(.c) u32 {
    return CharScript(ub, char, how);
}
fn lvoCharJoining(ub: *UnicodeBase, char: u32) callconv(.c) u32 {
    return CharJoining(ub, char);
}
fn lvoCharBidi(ub: *UnicodeBase, char: u32) callconv(.c) u32 {
    return CharBidi(ub, char);
}
fn lvoBracketPair(ub: *UnicodeBase, char: u32, other: *u32) callconv(.c) u32 {
    return BracketPair(ub, char, other);
}
fn lvoDecomposeChar(ub: *UnicodeBase, char: u32, into: *[2]u32) callconv(.c) u32 {
    return DecomposeChar(ub, char, into);
}
fn lvoCharOrientation(ub: *UnicodeBase, char: u32) callconv(.c) unicode.VerticalOrientation {
    return CharOrientation(ub, char);
}

/// The jump table, in slot order: the standard vectors, then one
/// `lvo<Name>` per `.fd` line.
pub const vectors = [_]*const anyopaque{
    vec(exec.libOpen),
    vec(exec.libClose),
    vec(unicode_base.expunge),
    vec(exec.libExtFunc),
    vec(lvoFoldChar),
    vec(lvoUpperChar),
    vec(lvoLowerChar),
    vec(lvoTitleChar),
    vec(lvoFullCase),
    vec(lvoIsCased),
    vec(lvoIsCaseIgnorable),
    vec(lvoIsFinalSigma),
    vec(lvoCharClass),
    vec(lvoCharWidth),
    vec(lvoCharEmoji),
    vec(lvoFullWidthChar),
    vec(lvoBaseLetter),
    vec(lvoMirrorChar),
    vec(lvoComposeChars),
    vec(lvoClusterEnd),
    vec(lvoClusterStart),
    vec(lvoIsPictured),
    vec(lvoCompareFolded),
    vec(lvoNextLineBreak),
    vec(lvoNextWordBreak),
    vec(lvoGetCharSet),
    vec(lvoGetCharStrings),
    vec(lvoFoldCharSet),
    vec(lvoIsIdStart),
    vec(lvoIsIdContinue),
    vec(lvoIsSpace),
    vec(lvoIsSoftDotted),
    vec(lvoCombiningClass),
    vec(lvoNormalizeText),
    vec(lvoIsNormalized),
    vec(lvoCharScript),
    vec(lvoCharJoining),
    vec(lvoCharBidi),
    vec(lvoBracketPair),
    vec(lvoDecomposeChar),
    vec(lvoCharOrientation),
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
    try exec.libraries.checkForwarding(@embedFile("unicode_lvo.zig"), LVO, &.{});
}
