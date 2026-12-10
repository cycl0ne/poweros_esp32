// SPDX-License-Identifier: MPL-2.0
//! NormalizeText: a text in one of Unicode's four normal forms.

const sdk = @import("sdk");
const unicode = sdk.unicode;
const unicode_base = @import("../unicode_base.zig");
const UnicodeBase = unicode_base.UnicodeBase;
const normal = @import("_normal.zig");

/// A text in one of Unicode's four normal forms.
///
/// SYNOPSIS:
/// ```zig
/// fn NormalizeText(ub: *UnicodeBase, text: [*]const u8, length: usize, form: u32, into: ?[*]u8, size: usize) usize
/// ```
///
/// SINCE: 1.4. LVO -136.
///
/// INPUTS:
/// - `text`, `length`: the text, UTF-8.
/// - `form`: `UNICODE_NFC` (composed), `UNICODE_NFD` (taken apart),
///   `UNICODE_NFKC` or `UNICODE_NFKD` (the same with the compatibility
///   decompositions: `ﬁ` is `fi`, `²` is `2`, a full-width letter the
///   letter).
/// - `into`: where the text in its form goes; null to measure it. Not
///   `text`, nor any part of it.
/// - `size`: the bytes `into` holds.
///
/// RESULT:
/// The bytes the text takes in its form, all of them written when
/// `size` is that many or more; with fewer, the whole characters that
/// fit. `NORMAL_UNKNOWN` for a `form` that is none of the four,
/// `NORMAL_NOMEMORY` when a run of marks found no memory,
/// `NORMAL_ABSENT` where the ROM has no normal forms.
///
/// BEHAVIOR:
/// Unicode's normalization (UAX #15): every character taken apart -
/// canonically, and for NFKC and NFKD by its compatibility
/// decomposition too -, Hangul's syllables by their arithmetic; the
/// marks after a starter sorted by `CombiningClass`, marks of one class
/// in their order; for NFC and NFKC each part put together again where
/// a composition exists and the composition exclusions allow it. A
/// byte that is no UTF-8 is read as U+FFFD.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no - a run of more than 32 marks allocates.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is kept: memory a long run of marks takes is freed before it
/// returns. `into` is the caller's.
///
/// NOTES:
/// Two texts are canonically the same - `é` and `e` with U+0301 - when
/// their NFC (or NFD) is; NFKC makes `ﬁ`, `fi` and `ｆｉ` one. A text
/// grows by up to three times in NFD, and one character by up to 18 in
/// NFKD (U+FDFA). `IsNormalized` answers whether a text already is in a
/// form, mostly without walking it. The normal forms are in the ROM of
/// the 64-bit machines only.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `IsNormalized`, `CombiningClass`, `ComposeChars`
///
/// EXAMPLES:
/// ```zig
/// const size = ub.NormalizeText(text.ptr, text.len, sdk.unicode.UNICODE_NFC, null, 0);
/// if (size >= sdk.unicode.NORMAL_NOMEMORY) return error.NoForm;
/// const composed: [*]u8 = @ptrCast(sys.AllocVec(size, sdk.exec.MEMF_ANY) orelse return error.NoMemory);
/// _ = ub.NormalizeText(text.ptr, text.len, sdk.unicode.UNICODE_NFC, composed, size);
/// ```
pub fn NormalizeText(ub: *UnicodeBase, text: [*]const u8, length: usize, form: u32, into: ?[*]u8, size: usize) usize {
    if (!unicode_base.property_tables) return unicode.NORMAL_ABSENT;
    var out: normal.Output = .{ .into = into, .size = size };
    var walk = normal.Normalizer.init(ub.sys_base, &out, form) orelse return unicode.NORMAL_UNKNOWN;
    walk.walk(text[0..length]);
    if (walk.failed) return unicode.NORMAL_NOMEMORY;
    return out.needed;
}
