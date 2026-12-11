// SPDX-License-Identifier: MIT
//! fdopen: a stream on a descriptor.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _heap = @import("../memory/_heap.zig");
const _stream = @import("../stdio/_stream.zig");
const _fd = @import("_fd.zig");

/// Makes a stream on an open file's descriptor.
///
/// SYNOPSIS:
/// ```zig
/// fn fdopen(base: *LibCBase, fd: c_int, mode: [*:0]const u8) ?*libc.FILE
/// ```
///
/// SINCE: 1.2. LVO -1572.
///
/// INPUTS:
/// - `fd`: a file's descriptor.
/// - `mode`: "r", "w" or "a", and after it "+", "b", both or neither,
///   as `fopen` takes it. It must ask for no more than the descriptor
///   was opened for.
///
/// RESULT:
/// The stream. Null with errno EBADF for a number that names nothing,
/// EINVAL for a mode that is none or that the descriptor does not
/// allow, EISDIR for a directory, EOPNOTSUPP for a socket, ENOMEM.
///
/// BEHAVIOR:
/// The stream reads and writes the descriptor's file from where the
/// descriptor stands. "w" does not empty the file, as `fopen`'s does;
/// "a" writes at the file's end. The stream borrows the file's handle
/// and remembers the descriptor: `fclose` writes the stream out and
/// closes that descriptor, and the file is closed when no other
/// descriptor (`dup`) has it.
///
/// The stream is on the opener's list, as `fopen`'s are: `fflush(NULL)`
/// writes it out, and closing the library closes it.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: the heap's.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The stream is the opener's until `fclose`.
///
/// BUGS:
/// A socket has no handle of dos's, and so no stream: EOPNOTSUPP.
///
/// SEE ALSO:
/// `fileno`, `fopen`, `fclose`, `libc_open`
pub fn fdopen(base: *LibCBase, fd: c_int, mode: [*:0]const u8) callconv(.c) ?*libc.FILE {
    const description = _fd.fileOf(base, fd, libc.EOPNOTSUPP) orelse return null;
    var flags: u32 = switch (mode[0]) {
        'r' => _stream.F_READ,
        'w' => _stream.F_WRITE,
        'a' => _stream.F_WRITE | _stream.F_APPEND,
        else => 0,
    };
    var at: usize = 1;
    while (flags != 0 and mode[at] != 0) : (at += 1) {
        switch (mode[at]) {
            '+' => flags |= _stream.F_READ | _stream.F_WRITE,
            'b' => {},
            else => flags = 0,
        }
    }
    if (flags == 0 or
        (flags & _stream.F_READ != 0 and !_fd.readable(description)) or
        (flags & _stream.F_WRITE != 0 and !_fd.writable(description)))
    {
        _errno.set(base, libc.EINVAL);
        return null;
    }
    const block = _heap.alloc(base, @sizeOf(_stream.Stream)) orelse {
        _errno.set(base, libc.ENOMEM);
        return null;
    };
    const stream: *_stream.Stream = @ptrCast(@alignCast(block));
    stream.* = .{ .next = base.streams.opened, .handle = description.handle, .flags = flags };
    if (description.console) stream.flags |= _stream.F_CONSOLE;
    if (!_fd.remember(base, stream, fd)) {
        _heap.release(base, block);
        return null;
    }
    base.streams.opened = stream;
    return _stream.fileOf(stream);
}
