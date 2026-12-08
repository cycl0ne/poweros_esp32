// SPDX-License-Identifier: MIT
//! unicode.library for the engine's own tests: exec brought up on the
//! host and the library made the first time a test asks, then kept for
//! every test of the run - a page laid out in a test asks it what each
//! character is. Only the engine's test run takes this file; the library
//! and the tools hand a page the base they opened.

const host_rom = @import("host_rom");
const UnicodeBase = @import("sdk").interface.unicode.UnicodeBase;

var made: ?*UnicodeBase = null;

/// The library's base, made at the first call.
pub fn base() *UnicodeBase {
    if (made) |unicode_base| return unicode_base;
    host_rom.exec.setUp() catch @panic("exec on the host");
    made = host_rom.unicode.makeForTests() catch @panic("unicode.library on the host");
    return made.?;
}
