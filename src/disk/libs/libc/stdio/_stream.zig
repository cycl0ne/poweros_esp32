// SPDX-License-Identifier: MIT
//! A stream: a dos file handle, and what C keeps of it that dos does
//! not - which way it may be used, whether its end was reached, whether
//! a call on it failed, the bytes `ungetc` pushed back, and whether the
//! handle is the library's to close.
//!
//! **dos does the buffering** (`FRead`, `FWrite`, `SetVBuf`, `Flush`),
//! so a stream holds no buffer of its own. A handle of dos's turns
//! around by itself - a read writes the waiting bytes out first, a write
//! seeks back over what was read ahead - and its `Seek` empties the
//! buffer before it moves, so `Seek(handle, 0, OFFSET_CURRENT)` is the
//! place the caller is at, whatever the buffer held. Every read here is
//! an `FRead` and every write an `FWrite`: their answers tell the end
//! (0) from an error (-1) without `IoErr()`, which a task that is no
//! process has none of.
//!
//! **What is pushed back is the stream's own.** dos's `UnGetC` loses its
//! characters at the next `Seek`, and `ftell` is a `Seek`; so `ungetc`
//! keeps its bytes here (`Stream.pushed`), every read takes them first,
//! and the place a stream is at is dos's less the bytes pushed back.
//!
//! **The streams of an opener** are in its base (`Streams`): the
//! standard three, which are the opener's process's `Input()`,
//! `Output()` and `ErrorOutput()` and are not closed with the library,
//! and a list of every stream `fopen` made. A process without an error
//! output has its output for one, as dos's own commands take it. The
//! standard error stream holds nothing back, as C wants it: each write
//! to it is handed on to the handler before the call is back.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _heap = @import("../memory/_heap.zig");

/// A read came to the stream's end.
pub const F_EOF: u32 = 1 << 0;
/// A read or a write failed.
pub const F_ERROR: u32 = 1 << 1;
/// The handle was opened by `fopen`, and is closed with the stream.
pub const F_OWNED: u32 = 1 << 2;
/// The stream may be read.
pub const F_READ: u32 = 1 << 3;
/// The stream may be written.
pub const F_WRITE: u32 = 1 << 4;
/// Every write goes to the file's end ("a").
pub const F_APPEND: u32 = 1 << 5;
/// One of the standard three: in the base, not on the heap.
pub const F_STANDARD: u32 = 1 << 6;
/// The handle is a console: it has no place to seek to, and a read of
/// it writes the standard output out first.
pub const F_CONSOLE: u32 = 1 << 7;
/// An appending stream's handle stands at the file's end: the last thing
/// done with it was a write.
pub const F_AT_END: u32 = 1 << 8;
/// `setvbuf` changed how a handle that is not the library's buffers:
/// `kept_mode` is put back when the stream is closed.
pub const F_BUFFER_SET: u32 = 1 << 9;
/// Every write is handed on to the handler before the call is back: the
/// standard error stream, until `setvbuf` says how it is to buffer.
pub const F_UNBUFFERED: u32 = 1 << 10;

/// How many bytes `ungetc` can push back.
pub const push_max = 8;

/// What a `FILE *` points at.
pub const Stream = extern struct {
    /// The next stream `fopen` made, on the opener's list.
    next: ?*Stream = null,
    /// dos's handle; null for a standard stream that was closed, or that
    /// the opener's task never had.
    handle: ?*dos.FileHandle = null,
    flags: u32 = 0,
    /// How many bytes are pushed back.
    pushed_count: u8 = 0,
    /// With F_BUFFER_SET: the mode the handle buffered in before
    /// `setvbuf` (dos's BUF_*).
    kept_mode: u8 = 0,
    /// The bytes pushed back, the next to be read last.
    pushed: [push_max]u8 = @splat(0),
};

/// What a base holds of its streams.
pub const Streams = extern struct {
    /// The opener's standard input, output and error stream.
    standard: [3]Stream = @splat(.{}),
    /// The streams `fopen` made and `fclose` has not closed, the newest
    /// first.
    opened: ?*Stream = null,
};

/// The most bytes one call of dos's reads or writes.
const call_max: usize = std.math.maxInt(isize);

/// The stream a `FILE *` is.
pub fn of(file: *libc.FILE) *Stream {
    return @ptrCast(@alignCast(file));
}

/// The `FILE *` a stream is handed out as.
pub fn fileOf(stream: *Stream) *libc.FILE {
    return @ptrCast(stream);
}

/// The opener's standard streams made from its process's input, output
/// and error output, as they are when the library is opened; a process
/// that has no error output has its output for it. A task that is no
/// process has none: its three streams have no handle, and every call
/// on them fails.
pub fn openStandard(base: *LibCBase) void {
    const output = base.dos.Output();
    const handles = [3]?*dos.FileHandle{ base.dos.Input(), output, base.dos.ErrorOutput() orelse output };
    const flags = [3]u32{ F_READ, F_WRITE, F_WRITE | F_UNBUFFERED };
    for (&base.streams.standard, handles, flags) |*stream, handle, way| {
        stream.* = .{ .handle = handle, .flags = way | F_STANDARD };
        if (base.dos.IsInteractive(handle)) stream.flags |= F_CONSOLE;
    }
}

/// Every stream of the opener written out, and the ones `fopen` made
/// closed: the library is being closed. Their memory goes with the heap.
pub fn closeAll(base: *LibCBase) void {
    for (&base.streams.standard) |*stream| _ = closeStandard(base, stream);
    while (base.streams.opened) |stream| {
        base.streams.opened = stream.next;
        if (stream.handle) |handle| _ = base.dos.Close(handle);
        stream.handle = null;
    }
}

/// Whether a stream is one of the base's standard three.
pub fn isStandard(base: *LibCBase, stream: *const Stream) bool {
    for (&base.streams.standard) |*standard| {
        if (standard == stream) return true;
    }
    return false;
}

/// A standard stream closed: written out, its handle buffering as it did
/// before `setvbuf` - once no other standard stream that changed it has
/// the handle -, and the stream without a handle from now on. The
/// handle itself is the process's and stays open. False, errno saying
/// why, when the stream was closed already or its bytes could not be
/// written.
pub fn closeStandard(base: *LibCBase, stream: *Stream) bool {
    const handle = stream.handle orelse {
        _errno.set(base, libc.EBADF);
        return false;
    };
    var written = true;
    if (stream.flags & F_OWNED != 0) {
        // A file `freopen` put under the stream: the library's to close.
        if (!base.dos.Close(handle)) {
            _errno.set(base, dosError(base));
            written = false;
        }
        stream.handle = null;
        stream.pushed_count = 0;
        stream.flags &= ~(F_OWNED | F_BUFFER_SET | F_AT_END | F_CONSOLE);
        return written;
    }
    if (stream.flags & F_WRITE != 0 and !base.dos.Flush(handle)) {
        _errno.set(base, dosError(base));
        written = false;
    }
    stream.handle = null;
    stream.pushed_count = 0;
    if (stream.flags & F_BUFFER_SET != 0) {
        // The last of the streams on the handle that changed its mode
        // puts it back: one still open goes on as it was told to.
        const shared = for (&base.streams.standard) |*other| {
            if (other.handle == handle and other.flags & F_BUFFER_SET != 0) break true;
        } else false;
        if (!shared) _ = base.dos.SetVBuf(handle, null, stream.kept_mode, -1);
    }
    stream.flags &= ~(F_BUFFER_SET | F_AT_END);
    return written;
}

/// Before `setvbuf` changes how a handle that is not the library's
/// buffers: the mode it has is kept, once, to be put back when the
/// stream is closed. Two standard streams on one handle keep the same
/// mode, the one the handle had before either changed it.
pub fn keepMode(base: *LibCBase, stream: *Stream, handle: *dos.FileHandle) void {
    if (stream.flags & F_BUFFER_SET != 0) return;
    stream.kept_mode = handle.buf_mode;
    for (&base.streams.standard) |*other| {
        if (other.handle == handle and other.flags & F_BUFFER_SET != 0) stream.kept_mode = other.kept_mode;
    }
    stream.flags |= F_BUFFER_SET;
}

/// A stream of `fopen` closed: taken off the opener's list, its handle
/// closed - which writes its bytes out - and its memory given back.
/// False, errno saying why, when the stream is not on the list (it is
/// then not touched) or its last bytes could not be written.
pub fn closeOpened(base: *LibCBase, stream: *Stream) bool {
    var link: *?*Stream = &base.streams.opened;
    while (link.*) |one| : (link = &one.next) {
        if (one == stream) break;
    } else {
        _errno.set(base, libc.EBADF);
        return false;
    }
    link.* = stream.next;
    var closed = true;
    if (stream.handle) |handle| {
        if (!base.dos.Close(handle)) {
            _errno.set(base, dosError(base));
            closed = false;
        }
    }
    stream.handle = null;
    _heap.release(base, @ptrCast(stream));
    return closed;
}

/// The errno value for the dos call that failed just now: IoErr()'s,
/// and EIO when dos names no reason.
pub fn dosError(base: *LibCBase) c_int {
    const code = _errno.fromDos(base.dos.IoErr());
    return if (code == 0) libc.EIO else code;
}

/// A read or a write of the stream failed: its error mark set, and errno
/// to `code`.
pub fn fail(base: *LibCBase, stream: *Stream, code: c_int) void {
    stream.flags |= F_ERROR;
    _errno.set(base, code);
}

/// The stream's handle when it may be read. Null, the error mark set
/// and errno EBADF, for a stream opened for writing alone or one without
/// a handle.
pub fn readHandle(base: *LibCBase, stream: *Stream) ?*dos.FileHandle {
    if (stream.flags & F_READ != 0) {
        if (stream.handle) |handle| return handle;
    }
    fail(base, stream, libc.EBADF);
    return null;
}

/// The stream's handle when it may be written. Null, the error mark set
/// and errno EBADF, for a stream opened for reading alone or one without
/// a handle.
pub fn writeHandle(base: *LibCBase, stream: *Stream) ?*dos.FileHandle {
    if (stream.flags & F_WRITE != 0) {
        if (stream.handle) |handle| return handle;
    }
    fail(base, stream, libc.EBADF);
    return null;
}

/// The stream's handle when it has a place that can be asked for and
/// set. Null with errno EBADF for a stream without a handle, ESPIPE for
/// a console.
pub fn seekHandle(base: *LibCBase, stream: *Stream) ?*dos.FileHandle {
    const handle = stream.handle orelse {
        _errno.set(base, libc.EBADF);
        return null;
    };
    if (stream.flags & F_CONSOLE != 0) {
        _errno.set(base, libc.ESPIPE);
        return null;
    }
    return handle;
}

/// The stream's handle with nothing waiting in it to be written, for a
/// call that moves the stream or asks where it is. Null as `seekHandle`
/// answers it, and with the error mark and errno when the waiting bytes
/// could not be written.
pub fn settledHandle(base: *LibCBase, stream: *Stream) ?*dos.FileHandle {
    const handle = seekHandle(base, stream) orelse return null;
    if (stream.flags & F_WRITE != 0 and !base.dos.Flush(handle)) {
        fail(base, stream, dosError(base));
        return null;
    }
    return handle;
}

/// The errno value for a `Seek` that failed just now: ESPIPE when the
/// file's handler knows no seeking, otherwise as `dosError`.
pub fn seekError(base: *LibCBase) c_int {
    if (base.dos.IoErr() == dos.ERROR_ACTION_NOT_KNOWN) return libc.ESPIPE;
    return dosError(base);
}

/// Up to `want` bytes read into `dest`: the bytes pushed back first, the
/// newest first, then the file's. How many were read: fewer than `want`
/// at the stream's end, which sets its end mark, or on an error, which
/// sets its error mark and errno. A stream whose end mark is set gives
/// what is pushed back and no more, until the mark is cleared.
pub fn read(base: *LibCBase, stream: *Stream, dest: [*]u8, want: usize) usize {
    @import("../signal/_signal.zig").poll(base); // 1.1: Ctrl-C is SIGINT, looked for before a read
    const handle = readHandle(base, stream) orelse return 0;
    var got: usize = 0;
    while (got < want and stream.pushed_count > 0) : (got += 1) {
        stream.pushed_count -= 1;
        dest[got] = stream.pushed[stream.pushed_count];
    }
    if (got == want or stream.flags & F_EOF != 0) return got;
    // Someone at a console is about to be asked: what the program wrote
    // for them is shown first.
    if (stream.flags & F_CONSOLE != 0) flushOutput(base);
    stream.flags &= ~F_AT_END;
    while (got < want) {
        const chunk: isize = @intCast(@min(want - got, call_max));
        // At a console a break does not wait for the line (`consoleRead`).
        const count = if (stream.flags & F_CONSOLE != 0)
            @import("../signal/_signal.zig").consoleRead(base, handle, dest + got, chunk)
        else
            base.dos.FRead(handle, dest + got, chunk);
        if (count < 0) {
            fail(base, stream, dosError(base));
            break;
        }
        if (count == 0) {
            stream.flags |= F_EOF;
            break;
        }
        got += @intCast(count);
    }
    return got;
}

/// The stream's next byte, 0 to 255, or EOF at its end or on an error,
/// the marks set as `read` sets them.
pub fn readByte(base: *LibCBase, stream: *Stream) c_int {
    var byte: [1]u8 = undefined;
    if (read(base, stream, &byte, 1) != 1) return libc.EOF;
    return byte[0];
}

/// `length` bytes written. How many were: fewer on an error alone, which
/// sets the stream's error mark and errno; no bytes are no call at all.
/// An appending stream is at its file's end first; bytes pushed back are
/// dropped, and the stream stands where it would without them. On a
/// stream that holds nothing back the bytes are with the handler when
/// the call is back, or the call has failed and answers 0.
pub fn write(base: *LibCBase, stream: *Stream, bytes: [*]const u8, length: usize) usize {
    @import("../signal/_signal.zig").poll(base); // 1.1: Ctrl-C is SIGINT, looked for before a write
    if (length == 0) return 0;
    const handle = writeHandle(base, stream) orelse return 0;
    const seeks = stream.flags & F_CONSOLE == 0;
    if (stream.flags & F_APPEND != 0) {
        // The end is looked for when the write follows anything but a
        // write. A handler that cannot seek has one place to write to.
        if (seeks and stream.flags & F_AT_END == 0) _ = base.dos.Seek(handle, 0, dos.OFFSET_END);
        stream.flags |= F_AT_END;
    } else if (seeks and stream.pushed_count > 0) {
        // C wants a seek between a read and a write. Without one the
        // write goes where `ftell` says the stream is; a byte pushed back
        // before the file's start has no such place, and the seek fails.
        _ = base.dos.Seek(handle, -@as(i64, stream.pushed_count), dos.OFFSET_CURRENT);
    }
    stream.pushed_count = 0;
    var done: usize = 0;
    while (done < length) {
        const count = base.dos.FWrite(handle, bytes + done, @intCast(@min(length - done, call_max)));
        if (count <= 0) {
            fail(base, stream, if (count == 0) libc.ENOSPC else dosError(base));
            stream.flags &= ~F_AT_END;
            break;
        }
        done += @intCast(count);
    }
    if (done == length and stream.flags & F_UNBUFFERED != 0 and !base.dos.Flush(handle)) {
        fail(base, stream, dosError(base));
        return 0;
    }
    return done;
}

/// What the stream holds to be written, written out. False, with the
/// error mark and errno, when it could not be, or the stream has no
/// handle. A stream that may only be read is left as it is.
pub fn flush(base: *LibCBase, stream: *Stream) bool {
    const handle = stream.handle orelse {
        fail(base, stream, libc.EBADF);
        return false;
    };
    if (stream.flags & F_WRITE == 0) return true;
    if (base.dos.Flush(handle)) return true;
    fail(base, stream, dosError(base));
    return false;
}

/// The opener's standard output and error stream written out, before a
/// console is read.
fn flushOutput(base: *LibCBase) void {
    for (base.streams.standard[1..]) |*stream| {
        if (stream.handle) |handle| _ = base.dos.Flush(handle);
    }
}

/// Every stream of the opener that has a handle written out. False when
/// one of them could not be, its error mark set and errno saying why.
pub fn flushAll(base: *LibCBase) bool {
    var all = true;
    for (&base.streams.standard) |*stream| {
        if (stream.handle != null and !flush(base, stream)) all = false;
    }
    var next = base.streams.opened;
    while (next) |stream| : (next = stream.next) {
        if (stream.handle != null and !flush(base, stream)) all = false;
    }
    return all;
}
