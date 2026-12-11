// SPDX-License-Identifier: MIT
//! What libc.library 1.1's calls of `wchar.h`, `stdio.h` and `stdlib.h`
//! keep in an opener's base, and what closing the base does with it.
//!
//! One field of the base (`more`) for all of it, each part the type of
//! its own area: the wide-character calls' (`wchar/_wide.zig`), the
//! temporary files' (`stdio/_temporary.zig`), the variables `setenv`
//! changed (`stdlib/_environment.zig`) and the functions `at_quick_exit`
//! was handed.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _wide = @import("../wchar/_wide.zig");
const _temporary = @import("../stdio/_temporary.zig");
const _environment = @import("../stdlib/_environment.zig");

pub const State = extern struct {
    wide: _wide.State = .{},
    temporary: _temporary.State = .{},
    /// The variables `setenv`, `unsetenv` and `putenv` changed, each
    /// with what it was before: `stdlib/_environment.zig`'s list.
    changes: ?*anyopaque = null,
    /// What `at_quick_exit` was handed, in the order it was.
    quick_handlers: [libc.QUICK_EXIT_MAX]?libc.ExitFn = @splat(null),
    quick_count: usize = 0,
};

/// The base is being closed, its streams are closed already and its heap
/// is still there: the files of `tmpfile` are deleted, the process's
/// variables put back as they were before the opener changed them, and
/// unicode.library closed.
pub fn close(base: *LibCBase) void {
    _temporary.removeAll(base);
    _environment.restore(base);
    _wide.close(base);
}
