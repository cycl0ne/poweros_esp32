// SPDX-License-Identifier: MPL-2.0
//! ClusterStart: where the cluster a byte is in starts.

const sdk = @import("sdk");
const tables = @import("unicode_tables");
const UnicodeBase = @import("../unicode_base.zig").UnicodeBase;

/// Where the cluster a byte is in starts.
///
/// SYNOPSIS:
/// ```zig
/// fn ClusterStart(ub: *UnicodeBase, text: [*]const u8, length: usize, at: usize) usize
/// ```
///
/// SINCE: 1.0. LVO -84.
///
/// INPUTS:
/// - `text`: UTF-8, `length` bytes.
/// - `at`: any byte of it.
///
/// RESULT:
/// Where the cluster that holds the byte `at` starts: `at` itself when
/// one starts there; `length` for an `at` at or past the end.
///
/// BEHAVIOR:
/// Back over the character `at` is in, then back while the character
/// before can join the one after it, to a place a cluster starts whatever
/// stands before; forward from there by `ClusterEnd` to the cluster that
/// holds `at`.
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
/// A cursor moved back steps to the cluster that holds the byte before
/// it.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ClusterEnd`
///
/// EXAMPLES:
/// ```zig
/// cursor = ub.ClusterStart(text.ptr, text.len, cursor - 1);
/// ```
pub fn ClusterStart(_: *UnicodeBase, text: [*]const u8, length: usize, at: usize) usize {
    return tables.clusterStart(text[0..length], at);
}
