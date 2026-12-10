// SPDX-License-Identifier: MIT
//! html.library: a page's bytes read into a tree as the HTML standard
//! reads them, with scripting off - or as XML -, looked through, built
//! and changed, and written out again; and since 1.1 styled, laid out
//! and drawn as a page. It lives in LIBS: on the 64-bit disks.
//!
//! The reading, the tree, the writing and the page's layout are the
//! `html` module's (engine/, tested on the host on its own); the library
//! hands its calls to it with exec's memory. A document's nodes and
//! strings all come from one memory pool of its own, given back in one
//! call. Finding by a selector goes through css.library, opened for the
//! call: the module walks the tree as a cascade walks one
//! (engine/query.zig). A page keeps css.library open for its styles, and
//! diskfont.library and graphics.library for its text, through the
//! module's seams (page/_page.zig), and unicode.library for what each
//! character of it is and where it breaks; since 1.3 truetypeshaping.library
//! too, opened the first time a page has text that may read from right
//! to left, for the levels of Unicode's bidirectional algorithm; since
//! 1.4 vector.library, opened the first time a page is drawn with an
//! effect - rounded corners, a gradient, a shadow, an outline, a group
//! less opaque, transformed, filtered, blended, clipped or masked -,
//! which it draws on layers of graphics.library 0.63 that keep their
//! alpha (engine/page/fx.zig).
//!
//! The jump table is html_lvo.zig, the ROM tag, init and expunge
//! html_init.zig, the base html_base.zig. Each call is a file under its
//! area: `document/` (a document read and given back), `find/` (an
//! element found by id, by selector, an attribute's value, a node's
//! text), `build/` (nodes made, attributes set, nodes put in and taken
//! out), `write/` (a node written out) and `page/` (a page made, laid
//! out, drawn and asked what is where, and since 1.2 told what the user
//! does: a state given an element, the text marked).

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
