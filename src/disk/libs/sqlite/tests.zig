// SPDX-License-Identifier: MIT
//! Host tests of sqlite.library, a test binary of their own (`./zig
//! build test-sqlite`), built only where SQLite's amalgamation was
//! fetched: SQLite compiled for the host as the library compiles it,
//! libc.library and the library made from their ROM tags on the ROM's
//! exec and dos (`tests/rig.zig`), every call made through the jump
//! table.

test {
    _ = @import("sqlite_lvo.zig");
    _ = @import("tests/calls.zig");
    _ = @import("tests/files.zig");
    _ = @import("tests/more.zig");
}
