// SPDX-License-Identifier: MIT
//! unicode.library for the tests that shape without the library's jump
//! table: the one on the host's exec list, made when there is none, and
//! exec brought up first where no test has it up. It stays for the
//! tests after; one that brings exec up anew has it made again.

const sdk = @import("sdk");
const host_rom = @import("host_rom");
const UnicodeBase = sdk.interface.unicode.UnicodeBase;

/// The library's base.
pub fn base() *UnicodeBase {
    const kexec = host_rom.exec;
    if (!kexec.initialized) kexec.setUp() catch @panic("exec on the host");
    const sys = kexec.SysBase;
    if (kexec.FindName(sys, &sys.lib_list, sdk.unicode.UNICODENAME)) |node| {
        const lib: *sdk.exec.Library = @fieldParentPtr("node", node);
        return @ptrCast(lib);
    }
    return host_rom.unicode.makeForTests() catch @panic("unicode.library on the host");
}
