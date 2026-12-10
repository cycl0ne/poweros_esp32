// SPDX-License-Identifier: MIT
//! The font files diskfont.library unpacks, without the library: WOFF
//! and WOFF2 (`AddFontData`, since 1.19), for the host's tools -
//! tools/htmlcompare, which draws web-platform-tests' pages with their
//! own fonts - that hand the code memory and compression of their own.

pub const woff = @import("_woff.zig");
pub const woff2 = @import("_woff2.zig");
