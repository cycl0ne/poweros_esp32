// SPDX-License-Identifier: MIT
//! Bytes read from and written to a file's descriptor: what `read`,
//! `write`, `pread` and `pwrite` share. dos's unbuffered `Read` and
//! `Write` do the work, on the handle a stream may be on as well
//! (`_fd.zig` says how the two share it).

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _stream = @import("../stdio/_stream.zig");
const _fd = @import("_fd.zig");

/// The most bytes one call of dos's reads or writes.
const call_max: usize = std.math.maxInt(isize);

fn fail(base: *LibCBase, code: c_int) isize {
    _errno.set(base, code);
    return -1;
}

/// Up to `count` bytes read from a file where its descriptor stands.
/// How many: 0 at the file's end and past it, fewer than asked from a
/// console, which gives the line typed. -1 with errno EBADF for a
/// descriptor opened for writing alone, EAGAIN for a console with
/// O_NONBLOCK that has nothing typed, EFAULT for bytes asked of no
/// buffer: a null one is looked at only when `count` is not 0.
pub fn readFile(base: *LibCBase, description: *_fd.Description, buffer: ?[*]u8, count: usize) isize {
    if (!_fd.readable(description)) return fail(base, libc.EBADF);
    if (count == 0) return 0;
    const dest = buffer orelse return fail(base, libc.EFAULT);
    if (description.beyond >= 0) return 0;
    if (description.console) {
        if (description.status & libc.O_NONBLOCK != 0 and !base.dos.WaitForChar(description.handle, 0)) return fail(base, libc.EAGAIN);
        // Someone is about to be asked: what the program wrote for
        // them is shown first.
        for (base.streams.standard[1..]) |*stream| {
            if (stream.handle) |handle| _ = base.dos.Flush(handle);
        }
    }
    const length: isize = @intCast(@min(count, call_max));
    // At a console a break does not wait for the line.
    const got = if (description.console and description.handle != null)
        @import("../signal/_signal.zig").consoleRead(base, description.handle.?, dest, length)
    else
        base.dos.Read(description.handle, dest, length);
    if (got < 0) return fail(base, _stream.dosError(base));
    return got;
}

/// `count` bytes written to a file where its descriptor stands: at the
/// file's end with O_APPEND, and after the file was grown to there
/// when it stands past the end. How many were written: fewer than
/// asked when the disk filled after some. -1 with errno EBADF for a
/// descriptor opened for reading alone, ENOSPC when nothing could be
/// written, EPIPE for a pipe nobody reads, EFAULT for bytes of no
/// buffer: a null one is looked at only when `count` is not 0.
pub fn writeFile(base: *LibCBase, description: *_fd.Description, buffer: ?[*]const u8, count: usize) isize {
    if (!_fd.writable(description)) return fail(base, libc.EBADF);
    if (count == 0) return 0;
    const bytes = buffer orelse return fail(base, libc.EFAULT);
    if (!description.console) {
        if (description.status & libc.O_APPEND != 0) {
            description.beyond = -1;
            _ = base.dos.Seek(description.handle, 0, dos.OFFSET_END);
        } else if (!_fd.settle(base, description)) {
            return -1;
        }
    }
    var done: usize = 0;
    while (done < count) {
        const wrote = base.dos.Write(description.handle, bytes + done, @intCast(@min(count - done, call_max)));
        if (wrote <= 0) {
            if (done != 0) break;
            if (wrote == 0) return fail(base, libc.ENOSPC);
            return fail(base, if (base.dos.IoErr() == dos.ERROR_BROKEN_PIPE) libc.EPIPE else _stream.dosError(base));
        }
        done += @intCast(wrote);
    }
    return @intCast(done);
}
