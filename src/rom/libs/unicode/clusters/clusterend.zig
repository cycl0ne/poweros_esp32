// SPDX-License-Identifier: MPL-2.0
//! ClusterEnd: where a cluster ends.

const sdk = @import("sdk");
const tables = @import("unicode_tables");
const UnicodeBase = @import("../unicode_base.zig").UnicodeBase;

/// Where a cluster ends.
///
/// SYNOPSIS:
/// ```zig
/// fn ClusterEnd(ub: *UnicodeBase, text: [*]const u8, length: usize, start: usize) usize
/// ```
///
/// SINCE: 1.0. LVO -80.
///
/// INPUTS:
/// - `text`: UTF-8, `length` bytes.
/// - `start`: where a cluster starts - 0, or what this or `ClusterStart`
///   answered.
///
/// RESULT:
/// The byte behind the last of the cluster that starts at `start`;
/// `length` for the last cluster and for a `start` at or past the end.
///
/// BEHAVIOR:
/// Unicode's extended grapheme clusters (UAX #29): a letter with its
/// marks, a carriage return with its line feed, a Hangul syllable written
/// as its parts, consonants a virama joins, two regional indicators that
/// are a flag, pictographs a joiner makes one. A byte that is no UTF-8 is
/// read as U+FFFD.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes - it reads the text and constant tables only.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated.
///
/// NOTES:
/// Nothing is drawn, moved over or cut inside a cluster: a cursor steps
/// from one end to the next.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ClusterStart`, `IsPictured`
///
/// EXAMPLES:
/// ```zig
/// var at: usize = 0;
/// while (at < text.len) : (at = ub.ClusterEnd(text.ptr, text.len, at)) count += 1;
/// ```
pub fn ClusterEnd(_: *UnicodeBase, text: [*]const u8, length: usize, start: usize) usize {
    return tables.clusterEnd(text[0..length], start);
}
