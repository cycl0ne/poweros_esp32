// SPDX-License-Identifier: MIT
//! libc_open: what C's `open` is - a file opened as a descriptor.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _open = @import("_open.zig");

/// Opens a file as a descriptor, by O_* flags.
///
/// SYNOPSIS:
/// ```zig
/// fn libc_open(base: *LibCBase, path: [*:0]const u8, flags: c_int, mode: libc.mode_t) c_int
/// ```
///
/// SINCE: 1.2. LVO -1508.
///
/// INPUTS:
/// - `path`: the file (`posix/_path.zig` says how a path is read).
/// - `flags`: O_RDONLY, O_WRONLY or O_RDWR, and any of O_CREAT, O_EXCL,
///   O_TRUNC, O_APPEND, O_NONBLOCK, O_DIRECTORY, O_CLOEXEC. O_SYNC and
///   O_DSYNC are kept and change nothing; O_NOCTTY and O_NOFOLLOW are
///   ignored.
/// - `mode`: the protection a file made by O_CREAT gets, less the bits
///   of `umask`; not looked at otherwise.
///
/// RESULT:
/// The descriptor: the lowest number that is free. -1 with errno:
/// EINVAL for flags that name none of the three ways, EEXIST for
/// O_CREAT with O_EXCL when the name is taken, ENOENT for a file that
/// is not there without O_CREAT, EISDIR for a directory opened to be
/// written, EACCES for a file whose protection forbids the way it is
/// opened, ENOTDIR for O_DIRECTORY on a file, EMFILE when 1024
/// descriptors are open, ENOMEM, and otherwise what dos's `Open` failed
/// with (EBUSY for a file somebody has for itself alone, ENODEV for a
/// device nobody knows).
///
/// BEHAVIOR:
/// - Without O_CREAT the file must be there (dos's MODE_OLDFILE). With
///   it a file that is not there is made (MODE_READWRITE) and given the
///   protection `mode & ~umask` asks for: the user's r, w and x, which
///   is all dos keeps.
/// - O_EXCL with O_CREAT fails when the name is taken.
/// - O_TRUNC cuts a file that was there to nothing, unless it is
///   opened for reading alone.
/// - O_APPEND makes every `write` go to the end the file has then.
/// - O_NONBLOCK is kept for F_GETFL; a console's `read` fails with
///   EAGAIN instead of waiting for a line. A file is never waited for.
/// - A directory opened for reading alone gives a descriptor that
///   `fstat`, `fsync`, `fchdir` and `close` take, and `read` refuses
///   with EISDIR.
///
/// The file is shared: it can be opened again while the descriptor is
/// open, by a descriptor or a stream. C's `open` is in the program
/// (`sdk/libc/variadic.c`), since it takes `...`: it hands this call
/// the mode when O_CREAT is among the flags, and 0 otherwise.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: the heap's; none may be held around it, since it waits.
/// - Process: a Task will do. dos keeps the reason a call failed for a
///   process alone, though: from a task that is none errno is EIO,
///   whatever went wrong.
///
/// OWNERSHIP:
/// The descriptor is the opener's until `close`; what is open when the
/// library is closed is closed with it.
///
/// BUGS:
/// - O_EXCL looks and then makes: two programs that do so at the same
///   moment may both be told they made the file.
/// - A file made with a mode that takes the user's w away is
///   protected from the start: where the handler looks at the bits at
///   each write, the descriptor that made it cannot write it either.
///
/// SEE ALSO:
/// `creat`, `close`, `read`, `write`, `libc_fcntl`, `fdopen`
pub fn libc_open(base: *LibCBase, path: [*:0]const u8, flags: c_int, mode: libc.mode_t) callconv(.c) c_int {
    return _open.openPath(base, path, flags, mode);
}
