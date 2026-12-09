// SPDX-License-Identifier: MIT
//! The class escapes, as runs: `\d` the ten digits; `\s` white space and
//! the line terminators - tab, line tabulation, form feed, the space
//! separators (Zs), the byte order mark, line feed, carriage return and
//! the line and paragraph separators; `\w` the letters of ASCII, the
//! digits and `_`. Each capital is the same inverted. The lists are
//! fixed, so they need no sets in the ROM; the host tests hold `\s`'s
//! space separators against unicode.library's Zs.

const sdk = @import("sdk");
const ExecBase = sdk.interface.exec.ExecBase;
const _class = @import("_class.zig");
const Class = _class.Class;
const Error = _class.Error;

/// Which escape.
pub const Escape = enum { digit, space, word };

/// The escapes' runs, first and the one after the last in turn.
const digits = [_]u32{ '0', '9' + 1 };
const spaces = [_]u32{
    0x0009, 0x000D + 1,
    0x0020, 0x0020 + 1,
    0x00A0, 0x00A0 + 1,
    0x1680, 0x1680 + 1,
    0x2000, 0x200A + 1,
    0x2028, 0x2029 + 1,
    0x202F, 0x202F + 1,
    0x205F, 0x205F + 1,
    0x3000, 0x3000 + 1,
    0xFEFF, 0xFEFF + 1,
};
const word = [_]u32{ '0', '9' + 1, 'A', 'Z' + 1, '_', '_' + 1, 'a', 'z' + 1 };

/// Whether `char` is one of `\s`'s.
pub fn isSpace(char: u32) bool {
    var index: usize = 0;
    while (index < spaces.len) : (index += 2) {
        if (char < spaces[index]) return false;
        if (char < spaces[index + 1]) return true;
    }
    return false;
}

/// The escape's characters into `class`, which is empty; `inverted` for
/// its capital.
pub fn escapeClass(class: *Class, sys: *ExecBase, escape: Escape, inverted: bool) Error!void {
    const points: []const u32 = switch (escape) {
        .digit => &digits,
        .space => &spaces,
        .word => &word,
    };
    var index: usize = 0;
    while (index < points.len) : (index += 2) try class.ranges.addRun(sys, points[index], points[index + 1]);
    if (inverted) try class.ranges.invert(sys);
}
