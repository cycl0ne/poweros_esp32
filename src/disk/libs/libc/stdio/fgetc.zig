// SPDX-License-Identifier: MIT
//! fgetc: the next byte of a stream, or EOF at its end or on an error.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");

/// The next byte of a stream, or EOF at its end or on an error.
///
/// SYNOPSIS:
/// ```zig
/// fn fgetc(base: *LibCBase, stream: *libc.FILE) c_int
/// ```
///
/// SINCE: 1.0. LVO -176.
///
/// INPUTS:
/// - `stream`: a stream that may be read.
///
/// RESULT:
/// The byte, 0 to 255. EOF at the stream's end, its end mark set; EOF
/// on an error, its error mark set and errno saying why - EBADF for a
/// stream that may not be read or has no handle, otherwise what dos
/// failed with. `feof` and `ferror` tell the two apart.
///
/// BEHAVIOR:
/// The byte pushed back last comes first; then the file's next, through
/// dos's buffer. A stream whose end mark is set answers EOF without
/// asking the file again, until `clearerr`, `fseek` or `ungetc` clears
/// the mark: a console that gave an end of input is read on after
/// `clearerr`.
///
/// CONTEXT:
/// - Waits: yes, when the buffer is empty: for the file's handler, and
///   at a console for someone to type.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do.
///
/// NOTES:
/// Reading a console writes the opener's standard output and error
/// stream out first, so that what was asked can be seen.
///
/// SEE ALSO:
/// `ungetc`, `fgets`, `fread`, `feof`, `ferror`
pub fn fgetc(base: *LibCBase, stream: *libc.FILE) callconv(.c) c_int {
    return _stream.readByte(base, _stream.of(stream));
}
