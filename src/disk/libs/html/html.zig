// SPDX-License-Identifier: MIT
//! html.library: a page's bytes read into a tree as the HTML standard
//! reads them, with scripting off - or as XML -, looked through, built
//! and changed, and written out again. It lives in LIBS: on the 64-bit
//! disks.
//!
//! The reading, the tree and the writing are the `html` module's
//! (engine/, tested on the host on its own); the library hands its calls
//! to it with exec's memory. A document's nodes and strings all come
//! from one memory pool of its own, given back in one call. Finding by a
//! selector goes through css.library, opened for the call: the module
//! walks the tree as a cascade walks one (engine/query.zig).
//!
//! The jump table is html_lvo.zig, the ROM tag, init and expunge
//! html_init.zig, the base html_base.zig. Each call is a file under its
//! area: `document/` (a document read and given back), `find/` (an
//! element found by id, by selector, an attribute's value, a node's
//! text), `build/` (nodes made, attributes set, nodes put in and taken
//! out) and `write/` (a node written out).

const sdk = @import("sdk");
const ExecBase = sdk.interface.exec.ExecBase;
const html_init = @import("html_init.zig");

comptime {
    _ = &html_init.html_library_tag;
}

/// The ROM tag, for the host tests that make the library from it.
pub const html_library_tag = html_init.html_library_tag;

/// A library is not a command. Whoever runs this file gets nothing done
/// and a return code that says so.
export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    sdk.exec.kprintf(sys, "%s is a library, not a command\n", .{html_init.LIBRARY_NAME});
    return 20; // RETURN_FAIL, without opening dos.library to say it
}

/// The "$VER:" string, which `Version <file>` looks for.
export const version_tag: [html_init.LIBRARY_VERSION_STRING.len:0]u8 linksection(".version") = html_init.LIBRARY_VERSION_STRING.*;
