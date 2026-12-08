// SPDX-License-Identifier: MPL-2.0
//! What the calls that take characters apart and put them together
//! share: the combining classes of _normal_table.zig, found by halves
//! among the places they change.
//!
//! Only the 64-bit machines link it (`property_tables`).

const table = @import("_normal_table.zig");

/// A character's combining class, 0 to 254.
pub fn combiningClass(char: u32) u32 {
    const starts = &table.class_starts;
    if (char > 0x10FFFF) return 0;
    var low: usize = 0;
    var high: usize = starts.len;
    while (high - low > 1) {
        const middle = (low + high) / 2;
        if (starts[middle] >> 8 <= char) low = middle else high = middle;
    }
    return starts[low] & 0xFF;
}
