// SPDX-License-Identifier: MIT
//! fread: up to `count` items of `size` bytes read.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");

/// Up to `count` items of `size` bytes read; how many whole items were.
///
/// SYNOPSIS:
/// ```zig
/// fn fread(base: *LibCBase, items: ?*anyopaque, size: usize, count: usize, stream: *libc.FILE) usize
/// ```
///
/// SINCE: 1.0. LVO -380.
///
/// INPUTS:
/// - `items`: where the bytes go: room for `count` times `size` of
///   them. Null reads nothing and answers 0.
/// - `size`: the bytes of one item.
/// - `count`: how many items are wanted.
/// - `stream`: a stream that may be read.
///
/// RESULT:
/// How many whole items were read: `count`, or fewer at the stream's
/// end and on an error - `feof` and `ferror` tell which. 0 without
/// touching the stream when `size` or `count` is 0. 0 with the error
/// mark set and errno EBADF for a stream that may not be read or has no
/// handle, EOVERFLOW when `count` times `size` is more than a `size_t`
/// holds.
///
/// BEHAVIOR:
/// Bytes pushed back come first, the newest first, then the file's,
/// through dos's buffer (`FRead`). It reads until it has all the bytes,
/// the file ends or a read fails: from a console that is line after
/// line until there are enough. The bytes of an item that came in part
/// are in `items` and are gone from the stream, without being counted.
/// A stream whose end mark is set gives what is pushed back and nothing
/// more until `clearerr` or `fseek` clears the mark.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler, and at a console for someone
///   to type.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do.
///
/// NOTES:
/// Reading a console writes the opener's standard output and error
/// stream out first, so that what was asked can be seen.
///
/// SEE ALSO:
/// `fwrite`, `fgetc`, `fgets`, `feof`, `ferror`
pub fn fread(base: *LibCBase, items: ?*anyopaque, size: usize, count: usize, stream: *libc.FILE) callconv(.c) usize {
    if (size == 0 or count == 0) return 0;
    const one = _stream.of(stream);
    const dest: [*]u8 = @ptrCast(items orelse return 0);
    const bytes = std.math.mul(usize, size, count) catch {
        _stream.fail(base, one, libc.EOVERFLOW);
        return 0;
    };
    return _stream.read(base, one, dest, bytes) / size;
}
