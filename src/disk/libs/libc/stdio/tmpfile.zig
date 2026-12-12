// SPDX-License-Identifier: MIT
//! tmpfile: a new file in T: opened for reading and writing, deleted when
//! its stream is closed; null with errno.

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");
const _temporary = @import("_temporary.zig");
const _errno = @import("../context/_errno.zig");
const fopen = @import("fopen.zig").fopen;
const fclose = @import("fclose.zig").fclose;

/// Opens a new file in `T:` that is deleted when its stream is closed.
///
/// SYNOPSIS:
/// ```zig
/// fn tmpfile(base: *LibCBase) ?*libc.FILE
/// ```
///
/// SINCE: 1.1. LVO -472.
///
/// RESULT:
/// The stream, opened as by "w+b": empty, to be written and read. Null
/// with errno ENOMEM when there is no memory, EEXIST when no free name
/// was found, and otherwise what `fopen` fails with - ENODEV when there
/// is no `T:`.
///
/// BEHAVIOR:
/// The file is `T:tmp`, the opener's task and a count in hexadecimal, a
/// name no file has. It is the stream's alone while it is open. `fclose`
/// deletes it once it is closed; so does `freopen`, and closing the
/// library, for a program that left the stream open or ended by `exit`.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The stream is the opener's, as one of `fopen`.
///
/// BUGS:
/// The file has a name while it is open, where POSIX's has none: `Dir T:`
/// shows it. A program that is ended from outside, not through the
/// library's close, leaves it behind; `T:` is in RAM on most machines and
/// goes with the next start.
///
/// SEE ALSO:
/// `tmpnam`, `fopen`, `fclose`
pub fn tmpfile(base: *LibCBase) callconv(.c) ?*libc.FILE {
    var name: _temporary.Name = undefined;
    if (!_temporary.makeName(base, &name)) {
        _errno.set(base, libc.EEXIST);
        return null;
    }
    const file = fopen(base, @ptrCast(&name), "w+b") orelse return null;
    if (!_temporary.note(base, _stream.of(file), &name)) {
        _ = fclose(base, file);
        _ = base.dos.DeleteFile(@ptrCast(&name));
        _errno.set(base, libc.ENOMEM);
        return null;
    }
    return file;
}
