// SPDX-License-Identifier: MIT
//! putchar: a byte written to the standard output.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");
const fputc = @import("fputc.zig").fputc;

/// Writes a byte to the standard output.
///
/// SYNOPSIS:
/// ```zig
/// fn putchar(base: *LibCBase, byte: c_int) c_int
/// ```
///
/// SINCE: 1.0. LVO -340.
///
/// INPUTS:
/// - `byte`: the byte, as an `int`; its low 8 bits are written.
///
/// RESULT:
/// The byte written, 0 to 255. EOF on an error, as `fputc` has it.
///
/// BEHAVIOR:
/// `fputc` on the opener's standard output. `putc` is `fputc` under its
/// name.
///
/// CONTEXT:
/// - Waits: yes, when the buffer goes out: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Process, whose output it is.
///
/// SEE ALSO:
/// `fputc`, `puts`
pub fn putchar(base: *LibCBase, byte: c_int) callconv(.c) c_int {
    return fputc(base, byte, _stream.fileOf(&base.streams.standard[1]));
}
