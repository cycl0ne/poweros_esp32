// SPDX-License-Identifier: MIT
//! freopen: a stream closed and opened again on another file, or on its
//! own by another mode - the same `FILE`, so that `stdout` may be made a
//! file.

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");
const _temporary = @import("_temporary.zig");
const _heap = @import("../memory/_heap.zig");
const _errno = @import("../context/_errno.zig");
const fopen_zig = @import("fopen.zig");
const _fd = @import("../posix/_fd.zig");
const _path = @import("../posix/_path.zig");

/// A stream closed and opened again on the file `name`, by a mode as
/// `fopen` takes one; the stream, or null with errno, the stream closed.
///
/// SYNOPSIS:
/// ```zig
/// fn freopen(base: *LibCBase, name: ?[*:0]const u8, mode: [*:0]const u8, stream: *libc.FILE) ?*libc.FILE
/// ```
///
/// SINCE: 1.1. LVO -468.
///
/// INPUTS:
/// - `name`: the file to open, as `fopen` takes a name. Null for the
///   file the stream has now, to be opened again by `mode`.
/// - `mode`: as `fopen`'s: "r", "w" or "a", with "+", "b" and "x".
/// - `stream`: a stream of `fopen` or one of the opener's standard
///   three; it may be one that was closed, if it is a standard one.
///
/// RESULT:
/// `stream`, now on the new file. Null with errno, and the stream closed
/// for good - a stream of `fopen` freed, as `fclose` leaves it:
/// - EINVAL for a mode that is none;
/// - EBADF for a stream that is none of the opener's, which is not
///   touched, and for a null `name` on a stream without a handle;
/// - what dos's `NameFromFH` failed with, for a null `name` on a handle
///   that has no name;
/// - what `fopen` fails with for the name and the mode.
///
/// BEHAVIOR:
/// The stream is closed first, as `fclose` closes it - written out, its
/// file closed (and deleted, when `tmpfile` made it), the bytes pushed
/// back dropped - and whether that went well is not looked at. Then the
/// file is opened as `fopen` opens it and put under the same `FILE`, its
/// end and error marks clear.
///
/// A standard stream keeps being that stream: `stdout` made a file by
/// `freopen("log", "w", stdout)` is where `printf` writes from then on,
/// and what `system` starts writes there too. The process's own handle
/// is not closed - it is the shell's - only left; the new file is the
/// library's, closed by `fclose` or with the library. The standard error
/// stream still hands every write on at once.
///
/// The stream's descriptors go the stream's way (1.2). A standard
/// stream's number - 0, 1 or 2 - names the new file from then on, so
/// `write(1, ...)` goes where `printf` goes. A descriptor `fileno` made
/// on the handle of a stream of `fopen`'s is closed with that handle. A
/// stream `fdopen` made closes the descriptor it was made of, and is a
/// stream of `fopen`'s on the new file.
///
/// `name` is a path as `fopen` takes one: POSIX's when the program
/// switched those on (`libc_posix_paths`).
///
/// With a null `name` the file is the one dos names for the stream's
/// handle (`NameFromFH`), asked before the stream is closed, and opened
/// again by that name: "w" empties it, as it does a file opened by name.
///
/// CONTEXT:
/// - Waits: yes: for the files' handlers.
/// - Interrupts: no.
/// - Locks: the heap's; none may be held around it, since it waits.
/// - Process: a Task will do; errno is then EIO for whatever dos
///   refused.
///
/// OWNERSHIP:
/// The stream stays the opener's. After a failure a stream of `fopen`
/// is freed and its pointer must not be used again; a standard stream
/// is closed and may be handed to `freopen` once more.
///
/// NOTES:
/// - A console, a pipe or another handle without a name cannot be
///   opened again by a null `name`: the stream is then closed.
/// - The process's `Input()` and `Output()` stay what they were: only
///   the C library's streams, and the commands `system` runs, see the
///   new file.
///
/// SEE ALSO:
/// `fopen`, `fclose`, `system`
pub fn freopen(base: *LibCBase, name: ?[*:0]const u8, mode: [*:0]const u8, stream: *libc.FILE) callconv(.c) ?*libc.FILE {
    const one = _stream.of(stream);
    const standard = _stream.isStandard(base, one);
    if (!standard and linkOf(base, one) == null) {
        _errno.set(base, libc.EBADF);
        return null;
    }
    var failure: c_int = 0;
    const way = fopen_zig.wayOf(mode);
    if (way == null) failure = libc.EINVAL;
    // The file's own name, asked of the handle while it is open.
    var own: [libc.FILENAME_MAX]u8 = undefined;
    var translated: _path.Buffer = undefined;
    var named: [*:0]const u8 = @ptrCast(&own);
    if (name) |given| {
        // A POSIX path, when the program has those, made dos's.
        if (_path.toDos(base, given, &translated)) |dos_name| {
            named = dos_name;
        } else if (failure == 0) {
            failure = base.errno_value;
        }
    }
    if (name == null and failure == 0) {
        if (one.handle == null) {
            failure = libc.EBADF;
        } else if (!base.dos.NameFromFH(one.handle, &own, own.len)) {
            failure = _stream.dosError(base);
        }
    }

    // The stream closed, as fclose closes it; its memory stays.
    const temporary = _temporary.take(base, one);
    // Its descriptors first (fileno, fdopen): none is left on a handle
    // that goes.
    _fd.streamReopens(base, one);
    if (one.handle) |handle| {
        const errno_before = base.errno_value;
        if (standard) {
            _ = _stream.closeStandard(base, one);
        } else {
            _ = base.dos.Close(handle);
        }
        // Whether the old file closed well is not the call's answer.
        base.errno_value = errno_before;
    }
    if (temporary) |entry| _temporary.remove(base, entry);
    const kept = one.flags & (_stream.F_STANDARD | _stream.F_UNBUFFERED);
    one.handle = null;
    one.pushed_count = 0;
    one.flags = kept;

    if (failure == 0) {
        if (fopen_zig.openBy(base, named, way.?)) |handle| {
            one.handle = handle;
            one.flags = kept | way.?.flags | _stream.F_OWNED;
            if (base.dos.IsInteractive(handle)) one.flags |= _stream.F_CONSOLE;
            // A standard stream's number follows it to the file.
            _fd.streamReopened(base, one);
            return stream;
        }
        failure = base.errno_value;
    }
    // It could not be opened: the stream is closed for good.
    if (!standard) {
        const link = linkOf(base, one).?;
        link.* = one.next;
        _heap.release(base, @ptrCast(one));
    }
    _errno.set(base, failure);
    return null;
}

/// The link of the opener's list that leads to `stream`; null when the
/// stream is not on it.
fn linkOf(base: *LibCBase, stream: *_stream.Stream) ?*?*_stream.Stream {
    var link: *?*_stream.Stream = &base.streams.opened;
    while (link.*) |one| : (link = &one.next) {
        if (one == stream) return link;
    }
    return null;
}
