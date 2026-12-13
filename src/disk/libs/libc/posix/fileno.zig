// SPDX-License-Identifier: MIT
//! fileno: the descriptor of a stream.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("../stdio/_stream.zig");
const _fd = @import("_fd.zig");

/// The descriptor of a stream.
///
/// SYNOPSIS:
/// ```zig
/// fn fileno(base: *LibCBase, stream: *libc.FILE) c_int
/// ```
///
/// SINCE: 1.2. LVO -1568.
///
/// INPUTS:
/// - `stream`: a stream of the opener's.
///
/// RESULT:
/// The descriptor. -1 with errno EBADF for a stream that has no file
/// (one that was closed, a standard stream of a process without that
/// handle), EMFILE when 1024 descriptors are open, ENOMEM.
///
/// BEHAVIOR:
/// `stdin`, `stdout` and `stderr` answer 0, 1 and 2 while those are
/// the handles they are on. A stream `fdopen` made answers the
/// descriptor it was made of. A stream `fopen` made has no descriptor
/// until it is asked for: the first `fileno` makes one that borrows
/// the stream's handle, and every later one answers the same number.
/// `fclose` closes that descriptor with the stream.
///
/// The descriptor and the stream share one handle and so one place in
/// the file: `fstat`, `fsync`, `isatty` and `ftruncate` on the
/// descriptor see what the stream wrote, and a `read` or `write` goes
/// on where the stream is (`posix/_fd.zig`).
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no: the table is the opener's.
/// - Locks: the heap's, when a descriptor is made.
/// - Process: a Task will do.
///
/// NOTES:
/// Closing the borrowed descriptor with `close` leaves the stream as
/// it is; the next `fileno` makes another.
///
/// SEE ALSO:
/// `fdopen`, `fclose`, `dup2`
pub fn fileno(base: *LibCBase, stream: *libc.FILE) callconv(.c) c_int {
    return _fd.ofStream(base, _stream.of(stream));
}
