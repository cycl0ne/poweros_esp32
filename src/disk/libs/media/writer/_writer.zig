// SPDX-License-Identifier: MIT
//! A file being written: where its bytes go, the buffer in front of it,
//! the going back to a place already written, and the growing blocks a
//! kind lays out its boxes and holds its packets in.
//!
//! **The bytes** go to a file the library made, one the program has
//! open, or the program's write function, through a buffer of
//! `out_buffer` bytes: a kind hands them over in the pieces it makes them
//! in - a box head, a packet - and they are handed on a buffer at a time.
//! `position` counts every byte written, those in the buffer with them,
//! from where the container begins.
//!
//! **Going back** (`patch`) is how a kind fills in what it knew only
//! later - a size, a length, where its cues went. A place still in the
//! buffer is changed there; one already handed on is written again where
//! it lies, which a file can do and a write function cannot - `patch`
//! says false then, and the kind leaves the place as it was written:
//! every such place is one a reader can do without.
//!
//! **A failure** is kept: the first MERR_* the writing met stays in
//! `failed`, nothing is written after it, and every call answers it.
//!
//! This file is compiled into the library and into each container
//! module, as `file/_file.zig` is; the writer's layout is the SDK's
//! (sdk/libs/media/mcontainer.zig).

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const media = sdk.media;
const mcontainer = sdk.mcontainer;
const MContainerBase = sdk.interface.mcontainer.MContainerBase;

pub const Writer = mcontainer.MediaContainerWriter;
pub const WriterTrack = mcontainer.MContainerWriterTrack;

/// The buffer in front of the output.
pub const out_buffer = 64 * 1024;

/// The most tracks a file is written with.
pub const max_tracks = mcontainer.MCONTAINER_MOST_TRACKS;

pub fn writerOf(public: *media.MediaWriter) *Writer {
    return @ptrCast(@alignCast(public));
}

pub fn publicOf(writer: *Writer) *media.MediaWriter {
    return @ptrCast(writer);
}

/// The writer's module, as its calls are made.
pub fn moduleOf(writer: *Writer) ?*MContainerBase {
    return @ptrCast(writer.module);
}

/// The kind's state, cleared, in memory of its own: made once, and given
/// back at CloseContainerWriter. Null when there is no memory for it.
pub fn stateOf(writer: *Writer, comptime T: type) ?*T {
    const made = writer.state orelse writer.base.sys_base.AllocVec(@sizeOf(T), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return null;
    writer.state = made;
    return @ptrCast(@alignCast(made));
}

/// The first error the writing met kept, and answered.
pub fn fail(writer: *Writer, code: i32) i32 {
    if (writer.failed == media.MERR_OK) writer.failed = code;
    return writer.failed;
}

/// Whether a place already handed on can be written again: a file can.
pub fn seekable(writer: *const Writer) bool {
    return writer.file != null;
}

/// Bytes handed on to where they go, whole: false - and MERR_WRITE kept -
/// when they would not all go.
fn handOn(writer: *Writer, bytes: []const u8) bool {
    var rest = bytes;
    if (writer.file) |handle| {
        const dl = writer.base.dos_base;
        while (rest.len > 0) {
            const want: isize = @intCast(@min(rest.len, 0x4000_0000));
            const wrote = dl.Write(handle, rest.ptr, want);
            if (wrote <= 0) {
                _ = fail(writer, media.MERR_WRITE);
                return false;
            }
            rest = rest[@intCast(wrote)..];
        }
        return true;
    }
    const write = writer.write_fn orelse {
        _ = fail(writer, media.MERR_WRITE);
        return false;
    };
    while (rest.len > 0) {
        const want: u32 = @intCast(@min(rest.len, 0x4000_0000));
        const took = write(writer.write_data, rest.ptr, want);
        if (took <= 0) {
            _ = fail(writer, media.MERR_WRITE);
            return false;
        }
        rest = rest[@intCast(@min(@as(usize, @intCast(took)), rest.len))..];
    }
    return true;
}

/// What the buffer holds handed on.
pub fn flush(writer: *Writer) bool {
    if (writer.failed != media.MERR_OK) return false;
    if (writer.buffered == 0) return true;
    const held = writer.buffered;
    writer.buffered = 0;
    return handOn(writer, writer.buffer.?[0..held]);
}

/// Bytes written at the end: into the buffer, or straight on when there
/// are more of them than it holds. False when the writing has failed.
pub fn put(writer: *Writer, bytes: []const u8) bool {
    if (writer.failed != media.MERR_OK) return false;
    var rest = bytes;
    while (rest.len > 0) {
        if (writer.buffered == 0 and rest.len >= writer.buffer_size) {
            writer.position += rest.len;
            return handOn(writer, rest);
        }
        const room = writer.buffer_size - writer.buffered;
        if (room == 0) {
            if (!flush(writer)) return false;
            continue;
        }
        const count: u32 = @intCast(@min(room, rest.len));
        @memcpy(writer.buffer.?[writer.buffered..][0..count], rest[0..count]);
        writer.buffered += count;
        writer.position += count;
        rest = rest[count..];
    }
    return true;
}

/// Bytes written again at `at`, a place written before: in the buffer
/// where it still is, else in the file. False where it cannot be - a write
/// function's bytes are gone - and when the writing has failed; a file
/// that will not take them keeps MERR_WRITE.
pub fn patch(writer: *Writer, at: u64, bytes: []const u8) bool {
    if (writer.failed != media.MERR_OK) return false;
    const held_from = writer.position - writer.buffered;
    if (at >= held_from and at + bytes.len <= writer.position) {
        const into: usize = @intCast(at - held_from);
        @memcpy(writer.buffer.?[into..][0..bytes.len], bytes);
        return true;
    }
    const handle = writer.file orelse return false;
    if (!flush(writer)) return false;
    const dl = writer.base.dos_base;
    if (dl.Seek(handle, @intCast(writer.origin + at), dos.OFFSET_BEGINNING) < 0) {
        _ = fail(writer, media.MERR_WRITE);
        return false;
    }
    const wrote = handOn(writer, bytes);
    if (dl.Seek(handle, @intCast(writer.origin + writer.position), dos.OFFSET_BEGINNING) < 0) {
        _ = fail(writer, media.MERR_WRITE);
        return false;
    }
    return wrote;
}

// --- a growing block --------------------------------------------------------------

/// Bytes in memory of their own that grow as they are added to, doubled
/// each time: a box laid out before its size is known, a fragment's
/// packets held until it is written.
pub const Grown = struct {
    bytes: ?[*]u8 = null,
    len: usize = 0,
    room: usize = 0,

    pub fn slice(grown: *const Grown) []u8 {
        return if (grown.bytes) |bytes| bytes[0..grown.len] else &.{};
    }

    /// Room for `more` bytes past its end: false without the memory.
    pub fn reserve(grown: *Grown, sys: *sdk.interface.exec.ExecBase, more: usize) bool {
        if (grown.len + more <= grown.room) return true;
        var room: usize = @max(grown.room * 2, 4096);
        while (room < grown.len + more) room *= 2;
        const fresh: [*]u8 = @ptrCast(sys.AllocVec(@intCast(room), exec.MEMF_ANY) orelse return false);
        if (grown.bytes) |old| {
            @memcpy(fresh[0..grown.len], old[0..grown.len]);
            sys.FreeVec(old);
        }
        grown.bytes = fresh;
        grown.room = room;
        return true;
    }

    /// Bytes added at its end: false without the memory.
    pub fn add(grown: *Grown, sys: *sdk.interface.exec.ExecBase, data: []const u8) bool {
        if (!grown.reserve(sys, data.len)) return false;
        @memcpy(grown.bytes.?[grown.len..][0..data.len], data);
        grown.len += data.len;
        return true;
    }

    /// Its memory given back.
    pub fn free(grown: *Grown, sys: *sdk.interface.exec.ExecBase) void {
        if (grown.bytes) |bytes| sys.FreeVec(bytes);
        grown.* = .{};
    }
};

/// A list of `T` in a growing block.
pub fn List(comptime T: type) type {
    return struct {
        const Self = @This();
        block: Grown = .{},

        pub fn items(list: *const Self) []T {
            const bytes = list.block.slice();
            if (bytes.len == 0) return &.{};
            const first: [*]T = @ptrCast(@alignCast(bytes.ptr));
            return first[0 .. bytes.len / @sizeOf(T)];
        }

        pub fn count(list: *const Self) usize {
            return list.block.len / @sizeOf(T);
        }

        pub fn append(list: *Self, sys: *sdk.interface.exec.ExecBase, item: T) bool {
            const bytes: *const [@sizeOf(T)]u8 = @ptrCast(&item);
            return list.block.add(sys, bytes);
        }

        pub fn clear(list: *Self) void {
            list.block.len = 0;
        }

        pub fn free(list: *Self, sys: *sdk.interface.exec.ExecBase) void {
            list.block.free(sys);
        }
    };
}

// --- numbers as they are written ------------------------------------------------------

pub fn putBe16(into: []u8, value: u16) void {
    into[0] = @truncate(value >> 8);
    into[1] = @truncate(value);
}

pub fn putBe32(into: []u8, value: u32) void {
    into[0] = @truncate(value >> 24);
    into[1] = @truncate(value >> 16);
    into[2] = @truncate(value >> 8);
    into[3] = @truncate(value);
}

pub fn putBe64(into: []u8, value: u64) void {
    putBe32(into[0..4], @truncate(value >> 32));
    putBe32(into[4..8], @truncate(value));
}

/// `us` microseconds in ticks of `timescale`, rounded up: what
/// `_file.micros` made a time of, given back - exactly, for a timescale
/// of a million ticks a second or fewer, since it rounded down.
pub fn ticksUp(us: i64, timescale: u32) i64 {
    const product = @as(i128, us) * timescale;
    return @intCast(-@divFloor(-product, 1_000_000));
}

/// `us` microseconds in ticks of `timescale`, to the nearest: a length of
/// time, which `_file.micros` rounded down as well.
pub fn ticksNear(us: i64, timescale: u32) i64 {
    const product = @as(i128, us) * timescale;
    return @intCast(@divFloor(product + 500_000, 1_000_000));
}

/// The writer given back: the module closed, the file it made closed,
/// the tracks' setups and the buffer freed. What the module kept is given
/// back before, at CloseContainerWriter. False when the file it made
/// would not close: what it held may not all be on the disk.
pub fn destroy(writer: *Writer) bool {
    const base = writer.base;
    const sys = base.sys_base;
    var closed = true;
    for (writer.tracks[0..writer.track_count]) |*track| {
        if (track.info.config) |config| sys.FreeVec(@ptrCast(@constCast(config)));
    }
    if (writer.owns_file) {
        if (writer.file) |handle| closed = base.dos_base.Close(handle);
    }
    if (writer.buffer) |buffer| sys.FreeVec(buffer);
    if (moduleOf(writer)) |module| sys.CloseLibrary(module.lib());
    sys.FreeVec(writer);
    return closed;
}
