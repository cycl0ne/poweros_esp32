// SPDX-License-Identifier: MIT
//! fwrite: `count` items of `size` bytes written.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");

/// `count` items of `size` bytes written; how many whole items were.
///
/// SYNOPSIS:
/// ```zig
/// fn fwrite(base: *LibCBase, items: ?*const anyopaque, size: usize, count: usize, stream: *libc.FILE) usize
/// ```
///
/// SINCE: 1.0. LVO -172.
///
/// INPUTS:
/// - `items`: the bytes: `count` times `size` of them. Null writes
///   nothing and answers 0.
/// - `size`: the bytes of one item.
/// - `count`: how many items there are.
/// - `stream`: a stream that may be written.
///
/// RESULT:
/// `count`; fewer on an error alone, the stream's error mark set and
/// errno saying why (ENOSPC for a full disk). 0 without touching the
/// stream when `size` or `count` is 0. 0 with the error mark set and
/// errno EBADF for a stream that may not be written or has no handle,
/// EOVERFLOW when `count` times `size` is more than a `size_t` holds.
///
/// BEHAVIOR:
/// The bytes go into dos's buffer for the handle (`FWrite`), and from
/// there to the file when the buffer is full, at a line's end on a
/// console, at `fflush` and at `fclose`; as many bytes as the buffer
/// holds, or more, go straight to the handler. So a write that answers
/// `count` may still fail later, and `fflush` or `fclose` tells.
///
/// A stream opened by "a" writes at the end its file has then. On a
/// stream opened for both ways, bytes pushed back are dropped and the
/// write goes where `ftell` says the stream is; what was read ahead is
/// handed back by dos before it writes.
///
/// CONTEXT:
/// - Waits: yes, when the buffer goes out: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do.
///
/// NOTES:
/// - After a write that failed, where the stream stands is not known:
///   part of the bytes may be in the file.
/// - The opener's standard error stream holds nothing back: what is
///   written to it is with the handler when the call is back, until
///   `setvbuf` says otherwise. If the process has no error output of
///   its own, that is its output's handle, and what waited there goes
///   out with it.
///
/// SEE ALSO:
/// `fread`, `fputc`, `fputs`, `fflush`, `ferror`
pub fn fwrite(base: *LibCBase, items: ?*const anyopaque, size: usize, count: usize, stream: *libc.FILE) callconv(.c) usize {
    if (size == 0 or count == 0) return 0;
    const one = _stream.of(stream);
    const source: [*]const u8 = @ptrCast(items orelse return 0);
    const bytes = std.math.mul(usize, size, count) catch {
        _stream.fail(base, one, libc.EOVERFLOW);
        return 0;
    };
    return _stream.write(base, one, source, bytes) / size;
}
