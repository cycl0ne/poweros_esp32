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
    _ = @import("tests/math.zig");
    _ = @import("tests/time.zig");
    _ = @import("tests/signal.zig");
    _ = @import("tests/posix.zig");
    _ = @import("tests/socket.zig");
    _ = @import("tests/string_more.zig");
    _ = @import("tests/stdio_more.zig");
    _ = @import("tests/stdlib_more.zig");
    _ = @import("tests/wchar.zig");
    _ = @import("tests/scan.zig");
    _ = @import("tests/together.zig");
    _ = @import("tests/resource.zig");
    _ = @import("tests/review.zig");
    _ = @import("tests/heap.zig");
}
