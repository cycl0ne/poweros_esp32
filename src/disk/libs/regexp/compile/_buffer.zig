// SPDX-License-Identifier: MIT
//! The bytes the compiler writes: the program and the groups' names, each
//! in a block of exec's that grows by half again - a new block and a
//! copy. Numbers go in little-endian byte by byte, so the program reads
//! the same on every chip and needs no alignment; a place written before
//! its value is known is filled in later (`putU32At`), and code is moved
//! up to make room for an instruction in front of it (`insert`). A
//! failure to grow marks the buffer, and every write after it does
//! nothing, so that the compiler asks once, at the end.

const sdk = @import("sdk");
const exec = sdk.exec;
const ExecBase = sdk.interface.exec.ExecBase;

/// The largest a buffer may grow: a program's jumps are 32-bit signed
/// offsets, with room to spare.
pub const max_size: usize = 1 << 30;

pub const Buffer = struct {
    bytes: ?[*]u8 = null,
    size: usize = 0,
    capacity: usize = 0,
    /// A block could not be had, or the buffer would pass `max_size`.
    failed: bool = false,

    /// The bytes written.
    pub fn slice(buffer: *const Buffer) []u8 {
        const bytes = buffer.bytes orelse return &.{};
        return bytes[0..buffer.size];
    }

    /// The block given back.
    pub fn free(buffer: *Buffer, sys: *ExecBase) void {
        sys.FreeVec(buffer.bytes);
        buffer.* = .{};
    }

    /// Room for `more` bytes after the last; false, and the buffer
    /// marked, without it.
    pub fn claim(buffer: *Buffer, sys: *ExecBase, more: usize) bool {
        if (buffer.failed) return false;
        const wanted = buffer.size + more;
        if (wanted <= buffer.capacity) return true;
        if (wanted > max_size) {
            buffer.failed = true;
            return false;
        }
        const capacity = @max(wanted, @max(buffer.capacity + buffer.capacity / 2, 64));
        const block: [*]u8 = @ptrCast(sys.AllocVec(capacity, exec.MEMF_ANY) orelse {
            buffer.failed = true;
            return false;
        });
        if (buffer.bytes) |old| {
            @memcpy(block[0..buffer.size], old[0..buffer.size]);
            sys.FreeVec(old);
        }
        buffer.bytes = block;
        buffer.capacity = capacity;
        return true;
    }

    pub fn putByte(buffer: *Buffer, sys: *ExecBase, value: u8) void {
        if (!buffer.claim(sys, 1)) return;
        buffer.bytes.?[buffer.size] = value;
        buffer.size += 1;
    }

    pub fn putU16(buffer: *Buffer, sys: *ExecBase, value: u16) void {
        if (!buffer.claim(sys, 2)) return;
        putU16Into(buffer.bytes.? + buffer.size, value);
        buffer.size += 2;
    }

    pub fn putU32(buffer: *Buffer, sys: *ExecBase, value: u32) void {
        if (!buffer.claim(sys, 4)) return;
        putU32Into(buffer.bytes.? + buffer.size, value);
        buffer.size += 4;
    }

    pub fn putBytes(buffer: *Buffer, sys: *ExecBase, values: []const u8) void {
        if (values.len == 0 or !buffer.claim(sys, values.len)) return;
        @memcpy(buffer.bytes.?[buffer.size..][0..values.len], values);
        buffer.size += values.len;
    }

    /// A number written earlier filled in, at `at`.
    pub fn putU32At(buffer: *Buffer, at: usize, value: u32) void {
        if (buffer.failed) return;
        putU32Into(buffer.bytes.? + at, value);
    }

    /// `len` bytes made at `at`, what was there and after moved up;
    /// false without the room.
    pub fn insert(buffer: *Buffer, sys: *ExecBase, at: usize, len: usize) bool {
        if (!buffer.claim(sys, len)) return false;
        const bytes = buffer.bytes.?;
        var index = buffer.size;
        while (index > at) : (index -= 1) bytes[index - 1 + len] = bytes[index - 1];
        buffer.size += len;
        return true;
    }
};

pub fn putU16Into(into: [*]u8, value: u16) void {
    into[0] = @truncate(value);
    into[1] = @truncate(value >> 8);
}

pub fn putU32Into(into: [*]u8, value: u32) void {
    into[0] = @truncate(value);
    into[1] = @truncate(value >> 8);
    into[2] = @truncate(value >> 16);
    into[3] = @truncate(value >> 24);
}

pub fn getU16(from: [*]const u8) u16 {
    return @as(u16, from[0]) | @as(u16, from[1]) << 8;
}

pub fn getU32(from: [*]const u8) u32 {
    return @as(u32, from[0]) | @as(u32, from[1]) << 8 | @as(u32, from[2]) << 16 | @as(u32, from[3]) << 24;
}
