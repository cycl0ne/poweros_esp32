// SPDX-License-Identifier: MIT
//! A compiled pattern's groups as its header and names hold them: the
//! count in the header, the names after the program, one NUL-ended name
//! a group from group 1 on, empty for a group without one.

const sdk = @import("sdk");
const regexp = sdk.regexp;
const _buffer = @import("../compile/_buffer.zig");
const _program = @import("../program/_program.zig");

fn bytesOf(re: *const regexp.RegExp) [*]const u8 {
    return @ptrCast(re);
}

/// The groups, the whole match counted.
pub fn countOf(re: *const regexp.RegExp) u32 {
    return bytesOf(re)[_program.header_groups];
}

/// Group `index`'s name; null for none.
pub fn nameOf(re: *const regexp.RegExp, index: u32) ?[*:0]const u8 {
    const bytes = bytesOf(re);
    if (index == 0 or index >= countOf(re)) return null;
    if (_buffer.getU16(bytes + _program.header_flags) & _program.flag_named_groups == 0) return null;
    var at: usize = _program.header_size + _buffer.getU32(bytes + _program.header_length);
    var group: u32 = 1;
    while (group < index) : (group += 1) {
        while (bytes[at] != 0) at += 1;
        at += 1;
    }
    if (bytes[at] == 0) return null;
    return @ptrCast(bytes + at);
}
