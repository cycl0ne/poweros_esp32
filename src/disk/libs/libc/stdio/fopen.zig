// SPDX-License-Identifier: MIT
//! fopen: a file opened as a stream, by a mode of "r", "w" or "a", with
//! "+" and "b".

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");
const _heap = @import("../memory/_heap.zig");
const _errno = @import("../context/_errno.zig");

/// A file opened as a stream, by a mode of "r", "w" or "a", with "+"
/// and "b"; null, errno saying why.
///
/// SYNOPSIS:
/// ```zig
/// fn fopen(base: *LibCBase, name: [*:0]const u8, mode: [*:0]const u8) ?*libc.FILE
/// ```
///
/// SINCE: 1.0. LVO -156.
///
/// INPUTS:
/// - `name`: the file, as dos.library names one (`Work:dir/file`); a
///   name without a device is in the process's current directory.
/// - `mode`: "r", "w" or "a", and after it "+", "b", both in either
///   order, or neither.
///
/// RESULT:
/// The stream. Null with errno EINVAL for a mode that is none of these,
/// ENOMEM when there is no memory for the stream, and otherwise what
/// dos's `Open` failed with: ENOENT for a file that is not there, EISDIR
/// for a directory, EBUSY for a file another has for itself, ENODEV for
/// a device nobody knows.
///
/// BEHAVIOR:
/// - "r": a file that is there, to be read from its start (dos's
///   MODE_OLDFILE).
/// - "w": a new file, or one that is there emptied, to be written
///   (MODE_NEWFILE).
/// - "a": a file that is there or a new one, to be written at its end:
///   every write goes to the end the file has then, wherever the stream
///   was moved to (MODE_READWRITE).
/// - "+" lets the stream be read and written both. "r+" neither makes
///   nor empties the file; "a+" reads from the file's start until it is
///   moved, and still writes at its end.
/// - "b" changes nothing: a stream gives and takes the file's bytes as
///   they are, a text stream too.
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
/// - A file opened by "w" is the stream's alone until it is closed:
///   opening it again, by any mode, fails with EBUSY. Files opened by
///   "r" and "a" are shared.
/// - Buffering is dos's: a stream to a console is written out at each
///   line's end, any other when its buffer is full, at `fflush` and at
///   `fclose`. `setvbuf` changes it.
///
/// BUGS:
/// - C11's "x" (fail when the file is there) is not known: EINVAL.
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
    const handle = base.dos.Open(name, way.open) orelse {
        _errno.set(base, _stream.dosError(base));
        _heap.release(base, block);
        return null;
    };
    stream.* = .{ .next = base.streams.opened, .handle = handle, .flags = way.flags | _stream.F_OWNED };
    if (base.dos.IsInteractive(handle)) stream.flags |= _stream.F_CONSOLE;
    base.streams.opened = stream;
    return _stream.fileOf(stream);
}

/// What a mode asks for: dos's way of opening, and the stream's flags.
const Way = struct { open: i32, flags: u32 };

/// A mode string read: its first letter, then "+" and "b" at most once
/// each. Null for anything else.
fn wayOf(mode: [*:0]const u8) ?Way {
    var way: Way = switch (mode[0]) {
        'r' => .{ .open = dos.MODE_OLDFILE, .flags = _stream.F_READ },
        'w' => .{ .open = dos.MODE_NEWFILE, .flags = _stream.F_WRITE },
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
            else => return null,
        }
    }
    if (both) way.flags |= _stream.F_READ | _stream.F_WRITE;
    return way;
}
