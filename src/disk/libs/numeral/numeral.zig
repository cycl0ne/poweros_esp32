// SPDX-License-Identifier: MIT
//! numeral.library: numbers written as text and read back from it,
//! exactly, in any radix from 2 to 36. It lives in LIBS:.
//!
//! Both ways go through whole numbers of any size (`big/_big.zig`): a
//! double's mantissa times a power of the radix, rounded once to the
//! digits wanted when a number is written, and the digits of a text
//! times a power of the radix, rounded once to the 53 bits of a double
//! - or the 24 of a float - when one is read. What each radix needs - how many digits a 32-bit
//! limb holds, how far its exponents go - is `radix/_radix.zig`.
//!
//! The jump table is numeral_lvo.zig, the ROM tag, init and expunge
//! numeral_init.zig, the base numeral_base.zig. Each call is a file under
//! its area: `format/` (a double written) and `parse/` (a text read).

const sdk = @import("sdk");
const ExecBase = sdk.interface.exec.ExecBase;
const numeral_init = @import("numeral_init.zig");

comptime {
    _ = &numeral_init.numeral_library_tag;
}

/// The ROM tag, for the host tests that make the library from it.
pub const numeral_library_tag = numeral_init.numeral_library_tag;

/// A library is not a command. Whoever runs this file gets nothing done
/// and a return code that says so.
export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    sdk.exec.kprintf(sys, "%s is a library, not a command\n", .{numeral_init.LIBRARY_NAME});
    return 20; // RETURN_FAIL, without opening dos.library to say it
}

/// The "$VER:" string, which `Version <file>` looks for.
export const version_tag: [numeral_init.LIBRARY_VERSION_STRING.len:0]u8 linksection(".version") = numeral_init.LIBRARY_VERSION_STRING.*;
