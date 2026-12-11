// SPDX-License-Identifier: MIT
//! Host tests of libc.library, a test binary of their own (`./zig build
//! test-libc`): the library made from its ROM tag on the ROM's exec and
//! dos and opened (`tests/rig.zig`), every call made through its jump
//! table. One file for each area of calls.

test {
    _ = @import("libc_lvo.zig");
    _ = @import("tests/context.zig");
    _ = @import("tests/ctype.zig");
    _ = @import("tests/string.zig");
    _ = @import("tests/stdlib.zig");
    _ = @import("tests/stdio.zig");
}
