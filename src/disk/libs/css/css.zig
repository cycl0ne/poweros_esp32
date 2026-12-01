// SPDX-License-Identifier: MIT
//! css.library: style sheets read, matched against the elements a
//! program walks it through, and cascaded into each one's computed style,
//! on the disk in LIBS:.
//!
//! A program reads its sheets (`sheet/`), adds them to a cascade
//! (`cascade/`), and hands each element of its tree to `StyleElement` as
//! it enters it and to `LeaveElement` once its children are done; what
//! comes back is a `css.Style` the cascade keeps. `selector/` reads a
//! selector on its own and matches it, `colour/` reads a colour. The
//! reading and the styling themselves are the `css` module (`style/`),
//! which makes no call of exec's: the library hands it exec's memory, and
//! the host tests use it as it is.
//!
//! The jump table is css_lvo.zig, the ROM tag, init and expunge
//! css_init.zig, the base css_base.zig.

const sdk = @import("sdk");
const ExecBase = sdk.interface.exec.ExecBase;
const css_init = @import("css_init.zig");

comptime {
    _ = &css_init.css_library_tag;
}

/// The ROM tag, for the host tests that make the library from it.
pub const css_library_tag = css_init.css_library_tag;

/// A library is not a command. Whoever runs this file gets nothing done
/// and a return code that says so.
export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    sdk.exec.kprintf(sys, "%s is a library, not a command\n", .{css_init.LIBRARY_NAME});
    return 20; // RETURN_FAIL, without opening dos.library to say it
}

/// The "$VER:" string, which `Version <file>` looks for.
export const version_tag: [css_init.LIBRARY_VERSION_STRING.len:0]u8 linksection(".version") = css_init.LIBRARY_VERSION_STRING.*;
