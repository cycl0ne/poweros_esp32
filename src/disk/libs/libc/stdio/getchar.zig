// SPDX-License-Identifier: MIT
//! getchar: the next byte of the standard input.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");

/// Reads the next byte of the standard input.
///
/// SYNOPSIS:
/// ```zig
/// fn getchar(base: *LibCBase) c_int
/// ```
///
/// SINCE: 1.0. LVO -456.
///
/// INPUTS:
/// None.
///
/// RESULT:
/// The byte, 0 to 255. EOF at the input's end, with the stream's end
/// mark set, and on an error, with its error mark set and errno saying
/// why.
///
/// BEHAVIOR:
/// `fgetc` on the opener's standard input. `getc` is `fgetc` under its
/// name.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler, and at a console for a line to
///   be typed.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Process, whose input it is.
///
/// SEE ALSO:
/// `fgetc`, `fgets`, `ungetc`
pub fn getchar(base: *LibCBase) callconv(.c) c_int {
    return _stream.readByte(base, &base.streams.standard[0]);
}
