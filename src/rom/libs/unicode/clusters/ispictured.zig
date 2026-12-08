// SPDX-License-Identifier: MPL-2.0
//! IsPictured: whether a cluster is drawn as a picture.

const sdk = @import("sdk");
const tables = @import("unicode_tables");
const UnicodeBase = @import("../unicode_base.zig").UnicodeBase;

/// Whether a cluster is drawn as a picture.
///
/// SYNOPSIS:
/// ```zig
/// fn IsPictured(ub: *UnicodeBase, cluster: [*]const u8, length: usize) bool
/// ```
///
/// SINCE: 1.0. LVO -88.
///
/// INPUTS:
/// - `cluster`: one cluster as `ClusterEnd` cuts them, UTF-8, `length`
///   bytes.
///
/// RESULT:
/// True for an emoji drawn as a picture: its first character one by
/// default (a face, a flag's regional indicator, a skin tone), one a skin
/// tone stands behind, or one U+FE0F asks the picture of (`❤️`, the digit
/// of a keycap) - and none U+FE0E asks the text of. False for an empty
/// cluster and one whose first character is no emoji.
///
/// BEHAVIOR:
/// The first character's `CharEmoji`, then the selectors and tones behind
/// it.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes - it reads the cluster and constant tables only.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated.
///
/// NOTES:
/// Who chooses the font a cluster is drawn in asks, and the console for
/// the two cells such a cluster takes.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CharEmoji`, `ClusterEnd`, `CharWidth`
///
/// EXAMPLES:
/// ```zig
/// const end = ub.ClusterEnd(text.ptr, text.len, at);
/// if (ub.IsPictured(text[at..end].ptr, end - at)) cells = 2;
/// ```
pub fn IsPictured(_: *UnicodeBase, cluster: [*]const u8, length: usize) bool {
    return tables.pictured(cluster[0..length]);
}
