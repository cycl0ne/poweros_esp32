// SPDX-License-Identifier: MIT
//! The unpacking engine for Brotli (RFC 7932), as `FORMAT_BROTLI` of
//! InitInflate, Inflate and Uncompress (since 1.2): the stream's header,
//! then a meta-block at a time - uncompressed, metadata passed over, or
//! compressed with its block types, context maps and prefix codes, its
//! commands of literals and copies, copies out of the window or out of
//! the static dictionary through one of its transforms.
//!
//! **A meta-block is read whole or not at all.** A Brotli meta-block
//! has no point to stop at that is cheap to come back to - a literal's
//! code hangs on the two bytes before it, the block types and the last
//! distances run on - so a meta-block is read only once all of its bits
//! are at hand, and one whose input runs out is read again from its
//! start when more comes. Until then its input is kept in the state
//! (`held`): the input a call was given is used where it lies, and only
//! what is left of it when a meta-block runs out is copied.
//!
//! **The output goes through the window.** A meta-block is unpacked
//! behind the window - the last bytes of the stream, as many as its
//! header lets a copy reach back - and handed out from there as the
//! caller's output has room; the next is read once all of it is out.
//! What was read of a meta-block that ran out is written past the
//! window and so changes nothing. The window grows with the stream up
//! to its size and the largest meta-block, so a small stream costs
//! little.
//!
//! Input past the stream's end is left to the caller where it came with
//! the call that ended it, as zlib leaves it: `total_in` is the
//! stream's length, unless the end came in input kept from before.
//!
//! Its memory comes from `sys` - exec.library's base, or anything with
//! its `AllocVec` and `FreeVec` -, so that the host's tools
//! (tools/htmlcompare) unpack with this code too.

const sdk = @import("sdk");
const exec = sdk.exec;
const compression = sdk.compression;
const tables = @import("_tables.zig");

/// What `state` points at in a Stream that InitInflate set up for
/// Brotli, first.
pub const magic: u32 = 0x4252_4F54; // "BROT"

pub const State = struct {
    magic: u32 = magic,
    phase: Phase = .reading,
    /// The window's size in bits (10 to 24); 0 until the stream's header
    /// is read.
    wbits: u8 = 0,
    /// Bits of the first byte of the input still to be read that are
    /// read already.
    bit: u8 = 0,
    /// Input kept from earlier calls, from the byte the next meta-block
    /// starts in.
    held: ?[*]u8 = null,
    held_length: usize = 0,
    held_room: usize = 0,
    /// The output: the window, then the meta-block read last, which is
    /// handed out from `out_at` on.
    window: ?[*]u8 = null,
    window_room: usize = 0,
    window_length: usize = 0,
    out_at: usize = 0,
    /// Every byte unpacked before the meta-block being read.
    produced: u64 = 0,
    /// The four last distances, as a ring; `distance_at` past the last.
    distances: [4]u32 = .{ 16, 15, 11, 4 },
    distance_at: u32 = 0,
};

pub const Phase = enum(u8) { reading, done, bad };

const Error = error{
    /// The input ends before what is being read does.
    Short,
    /// What is read is no Brotli stream.
    Bad,
    Memory,
};

/// The Brotli state of `stream`, or null when the Stream is too small or
/// was not set up for Brotli (or has been ended).
pub fn of(stream: *compression.Stream) ?*State {
    if (stream.size < @sizeOf(compression.Stream)) return null;
    const raw = stream.state orelse return null;
    const state: *State = @ptrCast(@alignCast(raw));
    return if (state.magic == magic) state else null;
}

pub fn begin(state: *State) void {
    state.* = .{};
}

pub fn end(state: *State, sys: anytype) void {
    if (state.held) |held| sys.FreeVec(held);
    if (state.window) |window| sys.FreeVec(window);
    state.held = null;
    state.window = null;
}

/// As much of the stream unpacked as the call's input and output allow.
pub fn run(state: *State, stream: *compression.Stream, finish: bool, sys: anytype) i32 {
    switch (state.phase) {
        .bad => return compression.COMPRESSERR_DATA,
        .done => {
            deliver(state, stream);
            return if (state.out_at == state.window_length) compression.COMPRESS_END else compression.COMPRESS_OK;
        },
        .reading => {},
    }
    const given: []const u8 = if (stream.next_in) |next| next[0..stream.avail_in] else &.{};
    // Input kept from before: the call's goes after it.
    var appended: usize = 0;
    if (state.held_length > 0 and given.len > 0) {
        if (!hold(state, sys, given)) return compression.COMPRESSERR_MEMORY;
        appended = given.len;
        take(stream, given.len);
    }
    var result: i32 = compression.COMPRESS_OK;
    while (true) {
        deliver(state, stream);
        if (state.out_at < state.window_length) break; // no room for more
        const from_held = state.held_length > 0;
        const source: []const u8 = if (from_held) state.held.?[0..state.held_length] else if (stream.next_in) |next| next[0..stream.avail_in] else &.{};
        var reader = Reader{ .data = source, .at = state.bit };
        const read = step(state, sys, &reader);
        if (read) |last| {
            const used = reader.at / 8;
            state.bit = @intCast(reader.at % 8);
            if (from_held) {
                drop(state, used);
            } else {
                take(stream, used);
            }
            if (last) {
                state.phase = .done;
                // Bytes past the end that came with this call are the
                // caller's again.
                const extra = @min(state.held_length, appended);
                if (extra > 0) give(stream, extra);
                state.held_length = 0;
                deliver(state, stream);
                result = if (state.out_at == state.window_length) compression.COMPRESS_END else compression.COMPRESS_OK;
                break;
            }
        } else |failed| switch (failed) {
            error.Short => {
                if (finish) {
                    result = compression.COMPRESSERR_TRUNCATED;
                    break;
                }
                // The rest of the input is kept for the next call.
                if (!from_held and source.len > 0) {
                    if (!hold(state, sys, source)) {
                        result = compression.COMPRESSERR_MEMORY;
                        break;
                    }
                    take(stream, source.len);
                }
                break;
            },
            error.Bad => {
                state.phase = .bad;
                result = compression.COMPRESSERR_DATA;
                break;
            },
            error.Memory => {
                result = compression.COMPRESSERR_MEMORY;
                break;
            },
        }
    }
    return result;
}

/// What is unpacked and not yet handed out, into the caller's output as
/// it has room.
fn deliver(state: *State, stream: *compression.Stream) void {
    const waiting = state.window_length - state.out_at;
    if (waiting == 0) return;
    const out = stream.next_out orelse return;
    const n = @min(waiting, stream.avail_out);
    if (n == 0) return;
    @memcpy(out[0..n], state.window.?[state.out_at..][0..n]);
    state.out_at += n;
    stream.next_out = out + n;
    stream.avail_out -= @intCast(n);
    stream.total_out += n;
}

fn take(stream: *compression.Stream, n: usize) void {
    if (n == 0) return;
    stream.next_in = stream.next_in.? + n;
    stream.avail_in -= @intCast(n);
    stream.total_in += n;
}

fn give(stream: *compression.Stream, n: usize) void {
    stream.next_in = stream.next_in.? - n;
    stream.avail_in += @intCast(n);
    stream.total_in -= n;
}

/// `bytes` kept after the input kept already; false without the memory.
fn hold(state: *State, sys: anytype, bytes: []const u8) bool {
    const wanted = state.held_length + bytes.len;
    if (wanted > state.held_room) {
        const room = @max(wanted + wanted / 2, 4096);
        const memory = sys.AllocVec(room, exec.MEMF_ANY) orelse return false;
        const fresh: [*]u8 = @ptrCast(memory);
        if (state.held) |old| {
            @memcpy(fresh[0..state.held_length], old[0..state.held_length]);
            sys.FreeVec(old);
        }
        state.held = fresh;
        state.held_room = room;
    }
    @memcpy(state.held.?[state.held_length..][0..bytes.len], bytes);
    state.held_length = wanted;
    return true;
}

/// The first `n` bytes of the input kept dropped.
fn drop(state: *State, n: usize) void {
    if (n == 0) return;
    const held = state.held.?;
    const left = state.held_length - n;
    var i: usize = 0;
    while (i < left) : (i += 1) held[i] = held[n + i];
    state.held_length = left;
}

/// The input as bits, the first the lowest of the first byte.
const Reader = struct {
    data: []const u8,
    /// In bits.
    at: usize,

    fn left(r: *const Reader) usize {
        return r.data.len * 8 - r.at;
    }

    /// The next 32 bits, those past the input 0.
    fn peek(r: *const Reader) u32 {
        const byte = r.at / 8;
        var v: u64 = 0;
        var i: usize = 0;
        while (i < 5 and byte + i < r.data.len) : (i += 1) v |= @as(u64, r.data[byte + i]) << @intCast(8 * i);
        return @truncate(v >> @intCast(r.at % 8));
    }

    /// `n` bits (up to 24) as a number.
    fn take(r: *Reader, n: u5) Error!u32 {
        if (n == 0) return 0;
        if (r.left() < n) return error.Short;
        const v = r.peek() & ((@as(u32, 1) << n) - 1);
        r.at += n;
        return v;
    }

    /// To the next byte's start; the bits passed over must be 0.
    fn toByte(r: *Reader) Error!void {
        const pad: u5 = @intCast((8 - r.at % 8) % 8);
        if (try r.take(pad) != 0) return error.Bad;
    }
};

/// A prefix code: how many codes there are of each length, and the
/// symbols in the order of their codes.
const Code = struct {
    count: [16]u16 = @splat(0),
    symbols: []const u16 = &.{},
    /// A code of one symbol, which is read with no bits.
    single: ?u16 = null,

    fn decode(c: *const Code, r: *Reader) Error!u16 {
        if (c.single) |s| return s;
        const v = r.peek();
        var code: i32 = 0;
        var first: i32 = 0;
        var index: i32 = 0;
        var length: u5 = 1;
        while (length < 16) : (length += 1) {
            code |= @intCast((v >> (length - 1)) & 1);
            const count: i32 = c.count[length];
            if (code - first < count) {
                if (r.left() < length) return error.Short;
                r.at += length;
                return c.symbols[@intCast(index + code - first)];
            }
            index += count;
            first += count;
            first <<= 1;
            code <<= 1;
        }
        return if (r.left() < 15) error.Short else error.Bad;
    }

    /// The code of `lengths`, its symbols kept in `room`.
    fn make(c: *Code, lengths: []const u8, room: []u16) void {
        c.* = .{};
        for (lengths) |l| c.count[l] += 1;
        c.count[0] = 0;
        var at: [16]u16 = undefined;
        at[1] = 0;
        for (1..15) |l| at[l + 1] = at[l] + c.count[l];
        for (lengths, 0..) |l, s| {
            if (l == 0) continue;
            room[at[l]] = @intCast(s);
            at[l] += 1;
        }
        c.symbols = room;
    }
};

/// The largest alphabet a prefix code is read for: the insert-and-copy
/// codes'.
const most_symbols = 704;

/// How many bits a symbol of an alphabet of `size` takes written out:
/// as many as `size - 1` needs.
fn bitsFor(size: u32) u5 {
    var n: u5 = 0;
    var v = size - 1;
    while (v != 0) : (v >>= 1) n += 1;
    return n;
}

/// A prefix code over an alphabet of `size` symbols, read: simple, of
/// one to four symbols written out, or complex, its symbols' lengths
/// coded by a code of the lengths (Section 3).
fn readCode(r: *Reader, size: u32, c: *Code, room: []u16) Error!void {
    var buffer: [most_symbols]u8 = undefined;
    const lengths = buffer[0..size];
    @memset(lengths, 0);
    const skip = try r.take(2);
    if (skip == 1) {
        const count = try r.take(2) + 1;
        const bits = bitsFor(size);
        var symbols: [4]u16 = undefined;
        for (0..count) |i| {
            const s = try r.take(bits);
            if (s >= size) return error.Bad;
            for (symbols[0..i]) |other| if (other == s) return error.Bad;
            symbols[i] = @intCast(s);
        }
        switch (count) {
            1 => {
                c.* = .{ .single = symbols[0] };
                return;
            },
            2 => {
                lengths[symbols[0]] = 1;
                lengths[symbols[1]] = 1;
            },
            3 => {
                lengths[symbols[0]] = 1;
                lengths[symbols[1]] = 2;
                lengths[symbols[2]] = 2;
            },
            else => if (try r.take(1) == 0) {
                for (symbols) |s| lengths[s] = 2;
            } else {
                lengths[symbols[0]] = 1;
                lengths[symbols[1]] = 2;
                lengths[symbols[2]] = 3;
                lengths[symbols[3]] = 3;
            },
        }
        c.make(lengths, room);
        return;
    }

    // The code of the lengths: its own lengths in their order, from
    // `skip` on, until they fill its space.
    var length_lengths: [18]u8 = @splat(0);
    var space: i32 = 32;
    var nonzero: u32 = 0;
    var only: u16 = 0;
    var i: usize = skip;
    while (i < 18) : (i += 1) {
        const ahead = r.peek() & 15;
        const bits = tables.length_bits[ahead];
        if (r.left() < bits) return error.Short;
        r.at += bits;
        const v = tables.length_value[ahead];
        length_lengths[tables.length_order[i]] = v;
        if (v != 0) {
            space -= @as(i32, 32) >> @intCast(v);
            nonzero += 1;
            only = tables.length_order[i];
            if (space <= 0) break;
        }
    }
    if (!(nonzero == 1 or space == 0)) return error.Bad;
    var length_code: Code = .{};
    var length_room: [18]u16 = undefined;
    if (nonzero == 1) length_code.single = only else length_code.make(&length_lengths, &length_room);

    // The symbols' lengths, until they fill the code's space.
    var symbol: u32 = 0;
    var previous: u8 = 8;
    var repeat: u32 = 0;
    var repeat_length: u8 = 0;
    var left: i32 = 32768;
    while (symbol < size and left > 0) {
        const p = try length_code.decode(r);
        if (p < 16) {
            repeat = 0;
            lengths[symbol] = @intCast(p);
            if (p != 0) {
                previous = @intCast(p);
                left -= @as(i32, 32768) >> @intCast(p);
            }
            symbol += 1;
            continue;
        }
        const extra: u5 = if (p == 16) 2 else 3;
        const length: u8 = if (p == 16) previous else 0;
        if (repeat_length != length) {
            repeat = 0;
            repeat_length = length;
        }
        const before = repeat;
        if (repeat > 0) {
            repeat -= 2;
            repeat <<= extra;
        }
        repeat += try r.take(extra) + 3;
        const more = repeat - before;
        if (more > size - symbol) return error.Bad;
        @memset(lengths[symbol..][0..more], repeat_length);
        symbol += more;
        if (repeat_length != 0) left -= @as(i32, @intCast(more)) << @intCast(15 - repeat_length);
    }
    if (left != 0) return error.Bad;
    c.make(lengths, room);
}

/// NBLTYPES and NTREES: 1 to 256.
fn readCount(r: *Reader) Error!u32 {
    if (try r.take(1) == 0) return 1;
    const n = try r.take(3);
    if (n == 0) return 2;
    return (@as(u32, 1) << @intCast(n)) + try r.take(@intCast(n)) + 1;
}

/// A block category's types and the block it is in.
const Blocks = struct {
    types: u32 = 1,
    type_code: Code = .{},
    length_code: Code = .{},
    type_room: [258]u16 = undefined,
    length_room: [26]u16 = undefined,
    /// What is left of the block.
    left: u32 = 1 << 24,
    current: u32 = 0,
    /// The type before the last, and the last.
    ring: [2]u32 = .{ 1, 0 },

    fn read(b: *Blocks, r: *Reader) Error!void {
        b.types = try readCount(r);
        if (b.types < 2) return;
        try readCode(r, b.types + 2, &b.type_code, &b.type_room);
        try readCode(r, 26, &b.length_code, &b.length_room);
        b.left = try b.length(r);
    }

    fn length(b: *Blocks, r: *Reader) Error!u32 {
        const s = try b.length_code.decode(r);
        return tables.count_base[s] + try r.take(tables.count_extra[s]);
    }

    /// One more of the category: the next block's type and length read
    /// where the block has ended.
    fn next(b: *Blocks, r: *Reader) Error!void {
        if (b.left == 0) {
            if (b.types < 2) {
                b.left = 1 << 24;
            } else {
                var t: u32 = try b.type_code.decode(r);
                if (t == 1) {
                    t = b.ring[1] + 1;
                } else if (t == 0) {
                    t = b.ring[0];
                } else {
                    t -= 2;
                }
                if (t >= b.types) t -= b.types;
                b.ring = .{ b.ring[1], t };
                b.current = t;
                b.left = try b.length(r);
            }
        }
        b.left -= 1;
    }
};

/// A context map (Section 7.3) of `size` entries over `trees` trees.
fn readMap(r: *Reader, trees: u32, map: []u8) Error!void {
    var most_run: u32 = 0;
    if (try r.take(1) == 1) most_run = try r.take(4) + 1;
    var c: Code = .{};
    var room: [256 + 16]u16 = undefined;
    try readCode(r, trees + most_run, &c, &room);
    var i: usize = 0;
    while (i < map.len) {
        const s = try c.decode(r);
        if (s == 0) {
            map[i] = 0;
            i += 1;
        } else if (s <= most_run) {
            const zeros = (@as(usize, 1) << @intCast(s)) + try r.take(@intCast(s));
            if (zeros > map.len - i) return error.Bad;
            @memset(map[i..][0..zeros], 0);
            i += zeros;
        } else {
            map[i] = @intCast(s - most_run);
            i += 1;
        }
    }
    if (try r.take(1) == 1) {
        // The inverse move-to-front transform.
        var order: [256]u8 = undefined;
        for (&order, 0..) |*o, k| o.* = @intCast(k);
        for (map) |*v| {
            const at = v.*;
            const value = order[at];
            v.* = value;
            var k: usize = at;
            while (k > 0) : (k -= 1) order[k] = order[k - 1];
            order[0] = value;
        }
    }
}

/// The context of a literal, of the two bytes before it, in a block
/// type's mode.
fn context(mode: u8, p1: u8, p2: u8) u8 {
    return switch (mode) {
        0 => p1 & 0x3f,
        1 => p1 >> 2,
        2 => tables.lut0[p1] | tables.lut1[p2],
        else => (tables.lut2[p1] << 3) | tables.lut2[p2],
    };
}

/// The stream's header where it is still to be read, and one
/// meta-block: unpacked into the window, the state moved on only when
/// all of it was read. Whether it was the last.
fn step(state: *State, sys: anytype, r: *Reader) Error!bool {
    var wbits = state.wbits;
    if (wbits == 0) {
        if (try r.take(1) == 0) {
            wbits = 16;
        } else {
            const n = try r.take(3);
            if (n != 0) {
                wbits = @intCast(17 + n);
            } else {
                const m = try r.take(3);
                if (m == 1) return error.Bad; // a large window: not RFC 7932's
                wbits = if (m == 0) 17 else @intCast(8 + m);
            }
        }
    }

    const last = try r.take(1) == 1;
    if (last and try r.take(1) == 1) {
        try r.toByte();
        state.wbits = wbits;
        return true;
    }
    const nibbles = try r.take(2);
    if (nibbles == 3) {
        // Metadata: passed over.
        if (try r.take(1) != 0) return error.Bad;
        const bytes = try r.take(2);
        var skip: usize = 0;
        for (0..bytes) |i| {
            const b = try r.take(8);
            if (i + 1 == bytes and bytes > 1 and b == 0) return error.Bad;
            skip |= @as(usize, b) << @intCast(8 * i);
        }
        if (bytes > 0) skip += 1;
        try r.toByte();
        if (r.left() / 8 < skip) return error.Short;
        r.at += skip * 8;
        state.wbits = wbits;
        return last;
    }
    var length: usize = 0;
    const count = nibbles + 4;
    for (0..count) |i| {
        const nibble = try r.take(4);
        if (i + 1 == count and count > 4 and nibble == 0) return error.Bad;
        length |= @as(usize, nibble) << @intCast(4 * i);
    }
    length += 1;

    const uncompressed = !last and try r.take(1) == 1;
    const base = try makeRoom(state, sys, wbits, length);
    const out = state.window.?[base..][0..length];
    var ring = Ring{ .distances = state.distances, .at = state.distance_at };
    if (uncompressed) {
        try r.toByte();
        if (r.left() / 8 < length) return error.Short;
        const from = r.at / 8;
        @memcpy(out, r.data[from..][0..length]);
        r.at += length * 8;
    } else {
        try compressed(sys, r, state.window.?, base, length, state.produced, wbits, &ring);
    }
    if (last) try r.toByte();
    // All of it read: the state moves on.
    state.wbits = wbits;
    state.distances = ring.distances;
    state.distance_at = ring.at;
    state.window_length = base + length;
    state.out_at = base;
    state.produced += length;
    return last;
}

const Ring = struct {
    distances: [4]u32,
    at: u32,

    /// The distance `back` before the last (0 the last).
    fn back(ring: *const Ring, n: u32) u32 {
        return ring.distances[(ring.at -% 1 -% n) & 3];
    }

    fn push(ring: *Ring, d: u32) void {
        ring.distances[ring.at & 3] = d;
        ring.at +%= 1;
    }
};

/// Room for a meta-block of `length` behind the window: what is before
/// the window dropped, the window moved to the start, or larger memory.
/// Where the meta-block goes.
fn makeRoom(state: *State, sys: anytype, wbits: u8, length: usize) Error!usize {
    const size = @as(usize, 1) << @intCast(wbits);
    const keep = @min(size, state.window_length);
    const wanted = keep + length;
    if (wanted > state.window_room) {
        const grown = wanted + wanted / 2;
        const memory = sys.AllocVec(grown, exec.MEMF_ANY) orelse return error.Memory;
        const fresh: [*]u8 = @ptrCast(memory);
        if (state.window) |old| {
            @memcpy(fresh[0..keep], old[state.window_length - keep ..][0..keep]);
            sys.FreeVec(old);
        }
        state.window = fresh;
        state.window_room = grown;
    } else if (state.window_length + length > state.window_room) {
        const window = state.window.?;
        const from = state.window_length - keep;
        var i: usize = 0;
        while (i < keep) : (i += 1) window[i] = window[from + i];
    } else {
        return state.window_length;
    }
    state.window_length = keep;
    state.out_at = keep;
    return keep;
}

/// Memory of `Sys`'s for the time a meta-block is read.
fn Scratch(comptime Sys: type) type {
    return struct {
        sys: Sys,
        memory: ?*anyopaque = null,

        fn get(s: *@This(), bytes: usize) Error![*]u8 {
            const memory = s.sys.AllocVec(@max(bytes, 1), exec.MEMF_ANY) orelse return error.Memory;
            s.memory = memory;
            return @ptrCast(memory);
        }

        fn free(s: *@This()) void {
            if (s.memory) |memory| s.sys.FreeVec(memory);
            s.memory = null;
        }
    };
}

/// A compressed meta-block of `length` bytes unpacked into
/// `window[base..]`, the window before it what its copies reach.
fn compressed(sys: anytype, r: *Reader, window: [*]u8, base: usize, length: usize, produced: u64, wbits: u8, ring: *Ring) Error!void {
    var literal_blocks: Blocks = .{};
    var command_blocks: Blocks = .{};
    var distance_blocks: Blocks = .{};
    try literal_blocks.read(r);
    try command_blocks.read(r);
    try distance_blocks.read(r);
    const postfix: u5 = @intCast(try r.take(2));
    const direct: u32 = try r.take(4) << postfix;
    var modes: [256]u8 = undefined;
    for (modes[0..literal_blocks.types]) |*m| m.* = @intCast(try r.take(2));

    var maps_memory = Scratch(@TypeOf(sys)){ .sys = sys };
    defer maps_memory.free();
    const literal_size = 64 * literal_blocks.types;
    const distance_size = 4 * distance_blocks.types;
    const maps = try maps_memory.get(literal_size + distance_size);
    const literal_map = maps[0..literal_size];
    const distance_map = maps[literal_size..][0..distance_size];
    const literal_trees = try readCount(r);
    if (literal_trees >= 2) try readMap(r, literal_trees, literal_map) else @memset(literal_map, 0);
    const distance_trees = try readCount(r);
    if (distance_trees >= 2) try readMap(r, distance_trees, distance_map) else @memset(distance_map, 0);

    const distance_size_symbols: u32 = 16 + direct + (@as(u32, 48) << postfix);
    var codes_memory = Scratch(@TypeOf(sys)){ .sys = sys };
    defer codes_memory.free();
    const code_count = literal_trees + command_blocks.types + distance_trees;
    const symbol_count = literal_trees * 256 + command_blocks.types * 704 + distance_trees * distance_size_symbols;
    const codes_bytes = code_count * @sizeOf(Code) + symbol_count * @sizeOf(u16);
    const block = try codes_memory.get(codes_bytes);
    const codes: [*]Code = @ptrCast(@alignCast(block));
    var symbols: [*]u16 = @ptrCast(@alignCast(block + code_count * @sizeOf(Code)));
    const literal_codes = codes[0..literal_trees];
    const command_codes = codes[literal_trees..][0..command_blocks.types];
    const distance_codes = codes[literal_trees + command_blocks.types ..][0..distance_trees];
    for (literal_codes) |*c| {
        try readCode(r, 256, c, symbols[0..256]);
        symbols += 256;
    }
    for (command_codes) |*c| {
        try readCode(r, 704, c, symbols[0..704]);
        symbols += 704;
    }
    for (distance_codes) |*c| {
        try readCode(r, distance_size_symbols, c, symbols[0..distance_size_symbols]);
        symbols += distance_size_symbols;
    }

    const farthest_back: u64 = (@as(u64, 1) << @intCast(wbits)) - 16;
    const postfix_mask: u32 = (@as(u32, 1) << postfix) - 1;
    var pos: usize = 0;
    while (pos < length) {
        try command_blocks.next(r);
        const command = try command_codes[command_blocks.current].decode(r);
        const cell = command >> 6;
        const insert_code = tables.insert_cell[cell] + ((command >> 3) & 7);
        const copy_code = tables.copy_cell[cell] + (command & 7);
        const insert = tables.insert_base[insert_code] + try r.take(tables.insert_extra[insert_code]);
        const copy = tables.copy_base[copy_code] + try r.take(tables.copy_extra[copy_code]);

        if (insert > length - pos) return error.Bad;
        for (0..insert) |_| {
            try literal_blocks.next(r);
            const q = base + pos;
            const p1: u8 = if (produced + pos >= 1) window[q - 1] else 0;
            const p2: u8 = if (produced + pos >= 2) window[q - 2] else 0;
            const t = literal_blocks.current;
            const tree = literal_map[64 * t + context(modes[t], p1, p2)];
            window[q] = @intCast(try literal_codes[tree].decode(r));
            pos += 1;
        }
        if (pos == length) break;

        var code: u32 = 0;
        if (command >= 128) {
            try distance_blocks.next(r);
            const tree = distance_map[4 * distance_blocks.current + (if (copy > 4) 3 else copy - 2)];
            code = try distance_codes[tree].decode(r);
        }
        var distance: u32 = undefined;
        if (code < 16) {
            if (code < 4) {
                distance = ring.back(code);
            } else {
                const from = ring.back(if (code < 10) 0 else 1);
                const step_in = if (code < 10) code - 4 else code - 10;
                const delta: i64 = @as(i64, @intCast(step_in / 2 + 1)) * (if (step_in % 2 == 0) @as(i64, -1) else 1);
                const d = @as(i64, from) + delta;
                if (d <= 0) return error.Bad;
                distance = @intCast(d);
            }
        } else if (code < 16 + direct) {
            distance = code - 15;
        } else {
            const x = code - direct - 16;
            const bits: u5 = @intCast(1 + (x >> (postfix + 1)));
            const high = x >> postfix;
            const low = x & postfix_mask;
            const offset = ((2 + (high & 1)) << bits) - 4;
            distance = ((offset + try r.take(bits)) << postfix) + low + direct + 1;
        }

        const reach = @min(farthest_back, produced + pos);
        if (distance > reach) {
            // A word of the static dictionary.
            if (!tables.has_dictionary or copy < 4 or copy > 24) return error.Bad;
            const word_id: usize = @intCast(distance - reach - 1);
            const shift = tables.ndbits[copy];
            const index = word_id & ((@as(usize, 1) << shift) - 1);
            const which = word_id >> shift;
            if (which >= tables.transforms.len) return error.Bad;
            const word = tables.dictionary[tables.word_offsets[copy] + index * copy ..][0..copy];
            var made: [tables.most_made]u8 = undefined;
            const n = transform(&made, word, &tables.transforms[which]);
            if (n > length - pos) return error.Bad;
            @memcpy(window[base + pos ..][0..n], made[0..n]);
            pos += n;
        } else {
            if (code != 0) ring.push(distance);
            if (copy > length - pos) return error.Bad;
            const to = base + pos;
            const from = to - distance;
            for (0..copy) |k| window[to + k] = window[from + k];
            pos += copy;
        }
    }
}

/// A dictionary word through a transform, into `out`; its length.
fn transform(out: []u8, word: []const u8, t: *const tables.Transform) usize {
    var n: usize = 0;
    @memcpy(out[0..t.prefix.len], t.prefix);
    n += t.prefix.len;
    var w = word;
    switch (t.kind) {
        .omit_first => |k| w = if (k >= w.len) w[w.len..] else w[k..],
        .omit_last => |k| w = if (k >= w.len) w[0..0] else w[0 .. w.len - k],
        else => {},
    }
    const start = n;
    @memcpy(out[n..][0..w.len], w);
    n += w.len;
    const written = out[start..n];
    switch (t.kind) {
        .upper_first => if (written.len > 0) {
            _ = ferment(written, 0);
        },
        .upper_all => {
            var i: usize = 0;
            while (i < written.len) i += ferment(written, i);
        },
        else => {},
    }
    @memcpy(out[n..][0..t.suffix.len], t.suffix);
    n += t.suffix.len;
    return n;
}

/// The RFC's upper case of the character at `at`: how many bytes it
/// takes.
fn ferment(word: []u8, at: usize) usize {
    const c = word[at];
    if (c < 192) {
        if (c >= 'a' and c <= 'z') word[at] = c ^ 32;
        return 1;
    }
    if (c < 224) {
        if (at + 1 < word.len) word[at + 1] ^= 32;
        return 2;
    }
    if (at + 2 < word.len) word[at + 2] ^= 5;
    return 3;
}
