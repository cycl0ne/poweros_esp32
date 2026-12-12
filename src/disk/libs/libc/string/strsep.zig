// SPDX-License-Identifier: MIT
//! strsep: the next field of a string cut at the first of `separators`,
//! `text` moved behind it; null when `text` holds null.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _bytes = @import("_bytes.zig");

/// Cuts the next field off a string, empty fields among them.
///
/// SYNOPSIS:
/// ```zig
/// fn strsep(base: *LibCBase, text: *?[*:0]u8, separators: [*:0]const u8) ?[*:0]u8
/// ```
///
/// SINCE: 1.1. LVO -196.
///
/// INPUTS:
/// - `text`: where the rest of the string is kept: the string at first.
///   It is moved behind the field, and to null when the field was the
///   last.
/// - `separators`: the bytes that end a field.
///
/// RESULT:
/// The field: what `text` held when the call was made. Null when it held
/// null.
///
/// BEHAVIOR:
/// The first byte of the string that is one of `separators` is made a
/// NUL, and `text` is told the byte behind it. When there is none, the
/// whole rest is the field and `text` becomes null. Two separators next
/// to each other have an empty field between them, which `strtok` would
/// pass over; the place is the caller's own, so fields of several strings
/// may be cut in turns.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The field is a part of the caller's own string, which is written into.
///
/// SEE ALSO:
/// `strtok_r`, `strcspn`
pub fn strsep(_: *LibCBase, text: *?[*:0]u8, separators: [*:0]const u8) callconv(.c) ?[*:0]u8 {
    const field = text.* orelse return null;
    const set = _bytes.Set.of(separators);
    var at: usize = 0;
    while (field[at] != 0 and !set.has(field[at])) at += 1;
    if (field[at] == 0) {
        text.* = null;
    } else {
        field[at] = 0;
        text.* = field + at + 1;
    }
    return field;
}
