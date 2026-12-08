// SPDX-License-Identifier: MPL-2.0
//! IsFinalSigma: whether a capital sigma ends a word.

const sdk = @import("sdk");
const tables = @import("unicode_tables");
const unicode_base = @import("../unicode_base.zig");
const UnicodeBase = unicode_base.UnicodeBase;

/// Whether a capital sigma ends a word.
///
/// SYNOPSIS:
/// ```zig
/// fn IsFinalSigma(ub: *UnicodeBase, before: [*]const u8, before_length: usize, after: [*]const u8, after_length: usize) bool
/// ```
///
/// SINCE: 1.0. LVO -48.
///
/// INPUTS:
/// - `before`: the text before the sigma, UTF-8, `before_length` bytes.
/// - `after`: the text after it, `after_length` bytes.
///
/// RESULT:
/// True when the sigma between them ends a word and is lowered to `ς`:
/// a cased character before it, none after it, the case-ignorable ones
/// between passed over on both sides.
///
/// BEHAVIOR:
/// Unicode's Final_Sigma condition. A byte that is no UTF-8 is read as
/// U+FFFD.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes - it reads constant tables and nothing else.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated.
///
/// NOTES:
/// A caller with the text round the sigma in more than one piece gives the
/// pieces nearest it. On the ESP32s, whose ROM has not the properties
/// it reads, the answer is always false.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `FullCase`, `IsCased`, `IsCaseIgnorable`
///
/// EXAMPLES:
/// ```zig
/// const final = ub.IsFinalSigma(text.ptr, at, text[at + 2 ..].ptr, text.len - at - 2);
/// ```
pub fn IsFinalSigma(_: *UnicodeBase, before: [*]const u8, before_length: usize, after: [*]const u8, after_length: usize) bool {
    if (!unicode_base.layout_tables) return false;
    return tables.finalSigma(before[0..before_length], after[0..after_length]);
}
