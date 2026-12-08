// SPDX-License-Identifier: MPL-2.0
//! IsNormalized: whether a text is in one of Unicode's normal forms.

const sdk = @import("sdk");
const unicode = sdk.unicode;
const unicode_base = @import("../unicode_base.zig");
const UnicodeBase = unicode_base.UnicodeBase;
const normal = @import("_normal.zig");

/// Whether a text is in one of Unicode's normal forms.
///
/// SYNOPSIS:
/// ```zig
/// fn IsNormalized(ub: *UnicodeBase, text: [*]const u8, length: usize, form: u32) bool
/// ```
///
/// SINCE: 1.4. LVO -140.
///
/// INPUTS:
/// - `text`, `length`: the text, UTF-8.
/// - `form`: `UNICODE_NFC`, `UNICODE_NFD`, `UNICODE_NFKC` or
///   `UNICODE_NFKD`.
///
/// RESULT:
/// True when `NormalizeText` would give the text back as it is; false
/// when it would not, for a text that is no UTF-8, and for a `form`
/// that is none of the four.
///
/// BEHAVIOR:
/// Unicode's quick check first: a mark out of the order of its class,
/// or a character the form never holds (NFD_QC, NFC_QC, NFKD_QC,
/// NFKC_QC of No), answers false at once; a text with none that the
/// form may not hold (Maybe) answers true. Otherwise the text is walked
/// to its form and compared as it comes, nothing copied.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no - a run of more than 32 marks allocates.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is kept.
///
/// NOTES:
/// A text of ASCII alone is in every form. On the ESP32s, whose ROM has
/// no normal forms, the answer is true for such a text and false for
/// any other.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `NormalizeText`
///
/// EXAMPLES:
/// ```zig
/// if (!ub.IsNormalized(name.ptr, name.len, sdk.unicode.UNICODE_NFC)) return error.NotComposed;
/// ```
pub fn IsNormalized(ub: *UnicodeBase, text: [*]const u8, length: usize, form: u32) bool {
    const bytes = text[0..length];
    if (!unicode_base.property_tables) {
        for (bytes) |byte| {
            if (byte >= 0x80) return false;
        }
        return form <= unicode.UNICODE_NFKD;
    }
    if (form > unicode.UNICODE_NFKD) return false;
    switch (normal.quickCheck(bytes, form)) {
        .yes => return true,
        .no => return false,
        .maybe => {},
    }
    var out: normal.Output = .{ .compare = bytes };
    var walk = normal.Normalizer.init(ub.sys_base, &out, form).?;
    walk.walk(bytes);
    return !walk.failed and !out.differs and out.needed == length;
}
