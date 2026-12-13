// SPDX-License-Identifier: MIT
//! fopen: a file opened as a stream, by a mode of "r", "w" or "a", with
//! "+", "b" and "x".

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");
const _heap = @import("../memory/_heap.zig");
const _errno = @import("../context/_errno.zig");
const _path = @import("../posix/_path.zig");
const _open = @import("../posix/_open.zig");

/// A file opened as a stream, by a mode of "r", "w" or "a", with "+",
/// "b" and "x"; null, errno saying why.
///
/// SYNOPSIS:
/// ```zig
/// fn fopen(base: *LibCBase, name: [*:0]const u8, mode: [*:0]const u8) ?*libc.FILE
/// ```
///
/// SINCE: 1.0. LVO -368.
///
/// INPUTS:
/// - `name`: the file, as dos.library names one (`Work:dir/file`); a
///   name without a device is in the process's current directory.
/// - `mode`: "r", "w" or "a", and after it "+", "b", both in either
///   order, or neither; with "w", an "x" among them or not.
///
/// RESULT:
/// The stream. Null with errno EINVAL for a mode that is none of these,
/// ENOMEM when there is no memory for the stream, and otherwise what
/// dos's `Open` failed with: ENOENT for a file that is not there, EISDIR
/// for a directory, EBUSY for a file another has for itself, ENODEV for
/// a device nobody knows. With "w", EACCES for a file whose protection
/// forbids writing it (and with "+" reading it). With "x", EEXIST for a
/// name that is there.
///
/// BEHAVIOR:
/// - "r": a file that is there, to be read from its start (dos's
///   MODE_OLDFILE).
/// - "w": a new file, or one that is there emptied, to be written. On a
///   file system the file is opened shared (MODE_READWRITE) and cut to
///   nothing (`SetFileSize`), as `open` with O_CREAT and O_TRUNC does;
///   a console, NIL:, a pipe or another device that is no file system
///   is opened by MODE_NEWFILE, so that a console knows nobody reads
///   from it.
/// - "a": a file that is there or a new one, to be written at its end:
///   every write goes to the end the file has then, wherever the stream
///   was moved to (MODE_READWRITE).
/// - "+" lets the stream be read and written both. "r+" neither makes
///   nor empties the file; "a+" reads from the file's start until it is
///   moved, and still writes at its end.
/// - "b" changes nothing: a stream gives and takes the file's bytes as
///   they are, a text stream too.
/// - "x" (C11), with "w" alone: the file must not be there - a file, a
///   directory or anything else of that name makes the call fail with
///   EEXIST and is left as it is. "rx" and "ax" are no modes (EINVAL).
///
/// A stream that may not be read refuses every read, and one that may
/// not be written every write: 0 or EOF, its error mark set, errno
/// EBADF. The stream is put on the opener's list, so that `fflush(null)`
/// writes it out and `CloseLibrary` closes it.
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
/// The stream is the opener's: `fclose` closes its file and frees it,
/// and what a program leaves open goes when the library is closed, its
/// bytes written out. One opener's streams are one task's at a time.
///
/// NOTES:
/// - Every file a stream has open is shared, one opened by "w" too
///   (since 1.5; before, "w" had it for itself alone, and opening it
///   again failed with EBUSY): another stream or a descriptor can open
///   and read it while it is written, and finds there what has been
///   written out (`fflush`). Only a file another program has opened by
///   dos's MODE_NEWFILE is refused, with EBUSY.
/// - Buffering is dos's: a stream to a console is written out at each
///   line's end, any other when its buffer is full, at `fflush` and at
///   `fclose`. `setvbuf` changes it.
///
/// BUGS:
/// - "x" looks for the name and then makes the file, in two calls of
///   dos's (`Lock`, `Open`): a file another task makes between the two
///   is emptied, where C wants the call to fail. dos has no one call
///   that makes a file only when there is none.
/// - An appending stream looks for the file's end when a write follows
///   anything but a write. What another stream adds to the same file
///   between two writes of this one is written over.
///
/// SEE ALSO:
/// `fclose`, `fflush`, `setvbuf`, `libc_stream`
pub fn fopen(base: *LibCBase, name: [*:0]const u8, mode: [*:0]const u8) callconv(.c) ?*libc.FILE {
    const way = wayOf(mode) orelse {
        _errno.set(base, libc.EINVAL);
        return null;
    };
    // The stream first: a file made and then not handed out would stay.
    const block = _heap.alloc(base, @sizeOf(_stream.Stream)) orelse {
        _errno.set(base, libc.ENOMEM);
        return null;
    };
    const stream: *_stream.Stream = @ptrCast(@alignCast(block));
    var translated: _path.Buffer = undefined;
    const dos_name = _path.toDos(base, name, &translated) orelse {
        _heap.release(base, block);
        return null;
    };
    const handle = openBy(base, dos_name, way) orelse {
        _heap.release(base, block);
        return null;
    };
    stream.* = .{ .next = base.streams.opened, .handle = handle, .flags = way.flags | _stream.F_OWNED };
    if (base.dos.IsInteractive(handle)) stream.flags |= _stream.F_CONSOLE;
    base.streams.opened = stream;
    return _stream.fileOf(stream);
}

/// What a mode asks for: dos's way of opening, the stream's flags,
/// whether the file must not be there ("x"), and whether it is emptied
/// ("w").
pub const Way = struct { open: i32, flags: u32, exclusive: bool = false, empty: bool = false };

/// The file `name` opened as `way` asks. Null with errno: EEXIST for a
/// name that is there when it must not be, EACCES for a file "w" may
/// not write, else what dos's `Open` or `SetFileSize` failed with.
pub fn openBy(base: *LibCBase, name: [*:0]const u8, way: Way) ?*dos.FileHandle {
    if (way.exclusive) {
        // A file another has for itself cannot be locked, and is there.
        const lock = base.dos.Lock(name, dos.SHARED_LOCK);
        if (lock != null or base.dos.IoErr() == dos.ERROR_OBJECT_IN_USE) {
            base.dos.UnLock(lock);
            _errno.set(base, libc.EEXIST);
            return null;
        }
    }
    // "w" on a file system: shared, and emptied after. A console is
    // left its MODE_NEWFILE, which tells it nobody reads from it.
    if (way.empty and base.dos.IsFileSystem(name)) return openEmptied(base, name, way);
    return base.dos.Open(name, way.open) orelse {
        _errno.set(base, _stream.dosError(base));
        return null;
    };
}

/// A file on a file system opened shared (MODE_READWRITE) and cut to
/// nothing, as `open` with O_CREAT and O_TRUNC opens one.
fn openEmptied(base: *LibCBase, name: [*:0]const u8, way: Way) ?*dos.FileHandle {
    const handle = base.dos.Open(name, dos.MODE_READWRITE) orelse {
        _errno.set(base, _stream.dosError(base));
        return null;
    };
    const access: c_int = if (way.flags & _stream.F_READ != 0) libc.O_RDWR else libc.O_WRONLY;
    if (_open.forbidden(base, handle, access)) {
        _ = base.dos.Close(handle);
        _errno.set(base, libc.EACCES);
        return null;
    }
    if (base.dos.SetFileSize(handle, 0, dos.OFFSET_BEGINNING) < 0) {
        const failed = base.dos.IoErr();
        const code = _stream.dosError(base);
        _ = base.dos.Close(handle);
        // A file system that cannot cut a file empties it as dos's
        // MODE_NEWFILE does, the file the stream's alone then.
        if (failed == dos.ERROR_ACTION_NOT_KNOWN or failed == dos.ERROR_NOT_IMPLEMENTED) {
            return base.dos.Open(name, way.open) orelse {
                _errno.set(base, _stream.dosError(base));
                return null;
            };
        }
        _errno.set(base, code);
        return null;
    }
    return handle;
}

/// A mode string read: its first letter, then "+" and "b" at most once
/// each, and with "w" an "x" at most once. Null for anything else.
pub fn wayOf(mode: [*:0]const u8) ?Way {
    var way: Way = switch (mode[0]) {
        'r' => .{ .open = dos.MODE_OLDFILE, .flags = _stream.F_READ },
        'w' => .{ .open = dos.MODE_NEWFILE, .flags = _stream.F_WRITE, .empty = true },
        'a' => .{ .open = dos.MODE_READWRITE, .flags = _stream.F_WRITE | _stream.F_APPEND },
        else => return null,
    };
    var both = false;
    var binary = false;
    var at: usize = 1;
    while (mode[at] != 0) : (at += 1) {
        switch (mode[at]) {
            '+' => {
                if (both) return null;
                both = true;
            },
            'b' => {
                if (binary) return null;
                binary = true;
            },
            'x' => {
                if (way.exclusive or mode[0] != 'w') return null;
                way.exclusive = true;
            },
            else => return null,
        }
    }
    if (both) way.flags |= _stream.F_READ | _stream.F_WRITE;
    return way;
}
