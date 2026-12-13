// SPDX-License-Identifier: MIT
//! What the calls that read a number from a wide string share: the
//! number's characters copied into a string of bytes, which the calls of
//! `stdlib/` then read, and the place they stopped at told as a place in
//! the wide string.
//!
//! A number is written in ASCII, whatever the script around it: white
//! space, a sign, digits and letters, a point, and for `nan(...)` two
//! brackets and the underscore. `make` passes over the white space -
//! `iswspace`'s, so a space of Unicode counts - and copies the run of
//! such characters behind it; the first character that is none of them
//! ends the number in any case. A short run is copied into the `Copy`
//! itself, a long one into a block of the opener's heap.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _heap = @import("../memory/_heap.zig");
const _errno = @import("../context/_errno.zig");
const _class = @import("../wctype/_class.zig");

pub const Copy = struct {
    /// The number's characters as bytes, with a NUL.
    bytes: [*:0]u8 = undefined,
    /// Where in the wide string the first of them stands.
    start: usize = 0,
    /// `bytes` is a block of the heap.
    owned: bool = false,
    small: [80]u8 = undefined,

    /// The copy made of the number at the start of `text`. False, with
    /// errno ENOMEM, when a long one found no memory.
    pub fn make(copy: *Copy, base: *LibCBase, text: [*:0]const libc.wchar_t) bool {
        var start: usize = 0;
        while (text[start] != 0 and _class.is(base, text[start], .space)) start += 1;
        var length: usize = 0;
        while (belongs(text[start + length])) length += 1;
        copy.start = start;
        copy.owned = length >= copy.small.len;
        const bytes: [*]u8 = if (copy.owned)
            _heap.alloc(base, length + 1) orelse {
                _errno.set(base, libc.ENOMEM);
                return false;
            }
        else
            &copy.small;
        for (bytes[0..length], text[start..][0..length]) |*byte, character| byte.* = @intCast(character);
        bytes[length] = 0;
        copy.bytes = @ptrCast(bytes);
        return true;
    }

    /// `end` told where in `text` the reading stopped, from where it
    /// stopped in the copy; the start of `text` when nothing was read.
    pub fn tell(copy: *const Copy, text: [*:0]const libc.wchar_t, end: ?*?[*:0]libc.wchar_t, stopped: ?[*:0]u8) void {
        const told = end orelse return;
        const read = @intFromPtr(stopped.?) - @intFromPtr(copy.bytes);
        told.* = @constCast(if (read == 0) text else text + copy.start + read);
    }

    pub fn free(copy: *Copy, base: *LibCBase) void {
        if (copy.owned) _heap.release(base, @ptrCast(copy.bytes));
        copy.owned = false;
    }
};

/// Whether a wide character can be part of a number as C writes one.
fn belongs(character: libc.wchar_t) bool {
    return switch (character) {
        '0'...'9', 'a'...'z', 'A'...'Z', '+', '-', '.', '(', ')', '_' => true,
        else => false,
    };
}
