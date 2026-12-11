// SPDX-License-Identifier: MIT
//! MemBench: how fast exec's AllocVec and FreeVec are, and how that holds
//! up when the memory is cut up; and how fast the memory itself is read,
//! written and copied, on one core and on several at once. Built against
//! the SDK only.
//!
//!   MemBench TEST/K,STREAM/K/N,ROUNDS/K/N,CROWD/K/N,LARGEST/K/N,MS/K/N,CORES/K/N,DMA/S,
//!            SPREAD/K/N,APART/K/N
//!
//!   MemBench                   every test
//!   MemBench TEST stream       the streams only
//!   MemBench STREAM 64         ... of 64 MiB each
//!   MemBench TEST crowd CROWD 100000
//!   MemBench TEST bandwidth    the memory's speed
//!   MemBench TEST latency      how long one load waits
//!   MemBench TEST bandwidth LARGEST 16 MS 50 CORES 2 DMA
//!   MemBench TEST bandwidth SPREAD 4 APART 1024
//!
//! Each test of the allocator is timed as a whole and given as the time
//! per call:
//!
//! - **small**: ROUNDS (100000) pairs, a block of 16 to 256 bytes taken
//!   and given back at once.
//! - **held**: 10000 blocks of 16 to 1024 bytes taken, then given back in
//!   a random order.
//! - **mixed**: ROUNDS rounds over 1000 blocks of 16 bytes to 64 KiB: one,
//!   chosen at random, given back and taken again at another size.
//! - **large**: 1000 pairs of 1 MiB, and 100 of 64 MiB.
//! - **stream**: what the RAM: disk did with a file up to ram-handler 1.4:
//!   STREAM MiB (200) in blocks of 1 KiB - 1032 bytes each, with their
//!   link - kept, then all given back.
//!   First alone. Then beside a neighbour that takes a block of 4 KiB
//!   every 38th of the stream's and gives them back 64 at a time, as posfs
//!   did with its buffers while PacketCapture wrote. Then once more, that
//!   stream kept, with no neighbour. A neighbour's block given back between
//!   the stream's is filled by three of them and a remainder that fits
//!   none, and every later block is looked for past all of those.
//! - **crowd** (since 1.1): what a program that holds many small blocks
//!   leaves the others - an html page's, say. CROWD (50000) blocks of 16
//!   to 256 bytes taken and every second given back, so the memory is
//!   that many blocks with holes between them; then 2000 pairs of 16 to
//!   4096 bytes taken and given back beside them, and the rest of the
//!   crowd given back in a random order.
//! - **cores** (since 1.1): ROUNDS rounds over 256 blocks of 16 bytes to
//!   4 KiB, one given back and taken again, first on one core, then on
//!   each core at once (`ShareWork`): how much the cores are in each
//!   other's way. Each core's time for a call is the wall clock's over
//!   the calls it made, so a core that is not held up by the others takes
//!   as long as one alone.
//!
//! The sizes are each power of two as likely as the next. A stream is cut
//! to a quarter of the largest free block. What MemBench measures is time
//! only: how many chunks each call walked needs counters in exec.
//!
//! **bandwidth** (since 1.2) is the memory's speed, in GB/s (10^9 bytes a
//! second), through buffers from 64 KiB - inside a core's caches - up to
//! LARGEST MiB (256), four times larger each, which is far past them: on
//! one core, then on 2, 3 and 4 at once, then on twice as many each time
//! up to every core the machine has, or CORES. Each core has buffers of
//! its own, two of the size, taken from MEMF_ANY - or MEMF_DMA with DMA -
//! and filled first; a size there is no memory for on as many cores as
//! asked is measured on as many as got it, and the sizes stop where not
//! one core gets it. Four ways through them, each a row:
//!
//! - **read**: the buffer loaded 64 bytes at a time into four vector
//!   registers, folded together so nothing is left out.
//! - **write**: the buffer stored 64 bytes at a time from vector registers.
//! - **copy**: exec's `CopyMem`, which is what a program's `@memcpy` calls.
//! - **vcopy**: a copy loop of the compiler's own, 64 bytes at a time
//!   through vector registers: what a copy can do on the core.
//!
//! A copy counts the bytes copied, each of which is read once and written
//! once. The cores run a measurement at once (`ShareWork`): each walks its
//! buffers a MiB at a time, round and round, until MS milliseconds (200)
//! have passed since they all began, and counts the bytes it moved in its
//! own time. A row gives, for each number of cores, the mean of one core's
//! speed and, after the slash, all of them together - the bytes every
//! core moved over the time from the first one's start to the last one's
//! end. A `*` marks a measurement the cores did not all run at once: fewer
//! of them than asked were free, or one began late. Above each size's rows
//! is where its buffers are - the lowest address and past the highest -
//! and how many cores got them.
//!
//! With SPREAD, each buffer is spread over that many places APART MiB
//! (1024) from each other, a page at each in turn - its first page at the
//! first place, its second at the second, and so on round - which is
//! what the memory's banks see of a buffer whose pages are dealt out over
//! the whole of the RAM. Its addresses jump at every page, which a core's
//! prefetching does not follow, so one core reads and writes it slower
//! than a buffer in one piece: the figures say more of several cores
//! than of one. They are all in one block, which has to be that much
//! larger: every core's pieces side by side at each place.
//!
//! **latency** (since 1.2) is how long a load takes that has to wait for
//! the one before it - which says where it was answered, a cache or the
//! memory - through a buffer of each of `bandwidth`'s sizes, on one core:
//! every 64-byte line of the buffer holds the address of the next, in an
//! order chosen at random that goes through each line once before it comes
//! back, and the chain is followed for MS milliseconds.
//!
//! Ctrl-C stops MemBench between two measurements, and what it took is
//! given back.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const timer = sdk.devices.timer;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const TimerBase = sdk.interface.timer.TimerBase;
const Printf = dos.stdio.Printf;

pub const COMMAND_NAME = "MemBench";
const VERSION_STRING = "\x00$VER: MemBench 1.2 (11.12.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

const template = "TEST/K,STREAM/K/N,ROUNDS/K/N,CROWD/K/N,LARGEST/K/N,MS/K/N,CORES/K/N,DMA/S,SPREAD/K/N,APART/K/N";
const arg_test = 0;
const arg_stream = 1;
const arg_rounds = 2;
const arg_crowd = 3;
const arg_largest = 4;
const arg_ms = 5;
const arg_cores = 6;
const arg_dma = 7;
const arg_spread = 8;
const arg_apart = 9;

const Test = enum { small, held, mixed, large, stream, crowd, cores, bandwidth, latency };

const default_stream_mib: u32 = 200;
const default_rounds: u32 = 100_000;
const held_blocks = 10_000;
const mixed_blocks = 1000;
/// A block of ram-handler 1.4: its link and 1 KiB of the file.
const stream_block = 1032;
const stream_data = 1024;
/// The neighbour beside a stream: a block of 4 KiB every
/// `neighbour_every` of the stream's, given back `neighbour_batch` at a
/// time.
const neighbour_block = 4096;
const neighbour_every = 38;
const neighbour_batch = 64;
const default_crowd: u32 = 50_000;
/// The pairs taken and given back beside a crowd.
const crowd_pairs = 2000;
/// The blocks each core keeps in `cores`.
const lane_blocks = 256;
/// `bandwidth`'s smallest buffer, its largest unless LARGEST says
/// otherwise (MiB), and how long a measurement runs unless MS does.
const smallest_buffer = 64 * 1024;
const default_largest_mib: u32 = 256;
const default_window_ms: u32 = 200;
/// How far apart SPREAD's places are unless APART says (MiB), and the
/// most places.
const default_apart_mib: u32 = 1024;
const most_places: u32 = 64;

const Run = struct {
    sys: *ExecBase,
    dl: *DosBase,
    timer_base: *TimerBase,
    random: u64 = 0x2545_F491_4F6C_DD1D,
    broken: bool = false,

    fn take(run: *Run, bytes: usize) ?*anyopaque {
        return run.sys.AllocVec(bytes, exec.MEMF_ANY);
    }

    fn give(run: *Run, memory: ?*anyopaque) void {
        run.sys.FreeVec(memory);
    }

    /// Ctrl-C, looked at every 1024th time it is asked.
    fn stopped(run: *Run, count: usize) bool {
        if (run.broken) return true;
        if (count % 1024 != 0 or run.dl.CheckSignal(exec.SIGBREAKF_CTRL_C) == 0) return false;
        _ = run.dl.PutStr("***Break\n");
        run.broken = true;
        return true;
    }

    fn next(run: *Run) u64 {
        return nextOf(&run.random);
    }

    /// From `least` to `most` (powers of two), each power as likely.
    fn size(run: *Run, comptime least: u32, comptime most: u32) u32 {
        return sizeOf(&run.random, least, most);
    }

    /// The E-clock in nanoseconds.
    fn now(run: *Run) u64 {
        var value: timer.EClockVal = .{};
        const rate = run.timer_base.ReadEClock(&value);
        const count = value.toTicks();
        return count / rate * 1_000_000_000 + count % rate * 1_000_000_000 / rate;
    }

    /// `what`: `calls` calls in `nanos`.
    fn report(run: *Run, what: [*:0]const u8, calls: u64, nanos: u64) void {
        const each = nanos * 10 / @max(calls, 1);
        _ = Printf(run.dl, "  %-44s %8lu calls %6lu.%03lu ms %6lu.%lu ns each\n", .{ what, calls, nanos / 1_000_000, nanos / 1000 % 1000, each / 10, each % 10 });
    }
};

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(lib);
    const dl: *DosBase = @ptrCast(lib);

    var argv: [10]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer dl.FreeArgs(rda);
    var only: ?Test = null;
    if (argv[arg_test] != 0) {
        const name = std.mem.span(@as([*:0]const u8, @ptrFromInt(argv[arg_test])));
        only = for (std.enums.values(Test)) |candidate| {
            if (std.ascii.eqlIgnoreCase(name, @tagName(candidate))) break candidate;
        } else {
            _ = Printf(dl, "%s: no test %s: small, held, mixed, large, stream, crowd, cores, bandwidth or latency\n", .{ COMMAND_NAME, name.ptr });
            return dos.RETURN_ERROR;
        };
    }
    const rounds = @max(number(argv[arg_rounds], default_rounds), 1);
    const crowd_blocks = @max(number(argv[arg_crowd], default_crowd), 2);
    const largest = sys.AvailMem(exec.MEMF_ANY | exec.MEMF_LARGEST);
    const stream_bytes = @min(@as(usize, number(argv[arg_stream], default_stream_mib)) << 20, largest / 4);
    const machine_cores = sys.CoreCount();
    const gauging = Gauging{
        .largest = mebibytes(argv[arg_largest], default_largest_mib),
        .window_us = @as(u64, @max(number(argv[arg_ms], default_window_ms), 1)) * 1000,
        .most_cores = @max(@min(number(argv[arg_cores], machine_cores), machine_cores), 1),
        .requirements = if (argv[arg_dma] != 0) exec.MEMF_DMA else exec.MEMF_ANY,
        .places = @max(@min(number(argv[arg_spread], 1), most_places), 1),
        .apart = mebibytes(argv[arg_apart], default_apart_mib),
    };

    var clock: timer.TimeRequest = .{};
    if (sys.OpenDevice(sdk.interface.timer.NAME, timer.UNIT_MICROHZ, &clock.node, 0) != 0) return dos.RETURN_FAIL;
    defer sys.CloseDevice(&clock.node);
    var run = Run{ .sys = sys, .dl = dl, .timer_base = @ptrCast(@alignCast(clock.node.device.?)) };

    _ = Printf(dl, "%zu KiB free, the largest block %zu KiB\n", .{ sys.AvailMem(exec.MEMF_ANY) >> 10, largest >> 10 });
    for (std.enums.values(Test)) |which| {
        if (only != null and only.? != which) continue;
        const result = switch (which) {
            .small => small(&run, rounds),
            .held => held(&run),
            .mixed => mixed(&run, rounds),
            .large => large(&run),
            .stream => streams(&run, stream_bytes / stream_data),
            .crowd => crowd(&run, crowd_blocks),
            .cores => cores(&run, rounds),
            .bandwidth => bandwidth(&run, gauging),
            .latency => latency(&run, gauging),
        };
        if (result != dos.RETURN_OK) return result;
        if (run.broken) return dos.RETURN_WARN;
    }
    _ = Printf(dl, "%zu KiB free at the end\n", .{sys.AvailMem(exec.MEMF_ANY) >> 10});
    return dos.RETURN_OK;
}

// --- small, held, mixed, large ------------------------------------------------------------

fn small(run: *Run, rounds: u32) i32 {
    _ = run.dl.PutStr("small: a block taken and given back at once\n");
    var count: u32 = 0;
    const started = run.now();
    while (count < rounds and !run.stopped(count)) : (count += 1) {
        const block = run.take(run.size(16, 256)) orelse return noMemory(run, 256);
        run.give(block);
    }
    run.report("pairs of 16 to 256 bytes", @as(u64, count) * 2, run.now() - started);
    return dos.RETURN_OK;
}

fn held(run: *Run) i32 {
    _ = run.dl.PutStr("held: blocks taken, then given back in a random order\n");
    const table = takeTable(run, held_blocks) orelse return noMemory(run, held_blocks * @sizeOf(?*anyopaque));
    defer giveTable(run, table);
    var count: usize = 0;
    var started = run.now();
    while (count < table.len and !run.stopped(count)) : (count += 1) {
        table[count] = run.take(run.size(16, 1024)) orelse break;
    }
    run.report("taken, 16 to 1024 bytes", count, run.now() - started);
    // Shuffled before the clock runs again.
    shuffle(run, table[0..count]);
    started = run.now();
    for (table[0..count]) |block| run.give(block);
    run.report("given back", count, run.now() - started);
    if (count < table.len and !run.broken) return noMemory(run, 1024);
    return dos.RETURN_OK;
}

fn mixed(run: *Run, rounds: u32) i32 {
    _ = run.dl.PutStr("mixed: one block of many given back and taken again\n");
    const table = takeTable(run, mixed_blocks) orelse return noMemory(run, mixed_blocks * @sizeOf(?*anyopaque));
    defer giveTable(run, table);
    defer for (table) |block| run.give(block);
    for (table) |*slot| slot.* = run.take(run.size(16, 64 * 1024));
    var count: u32 = 0;
    const started = run.now();
    while (count < rounds and !run.stopped(count)) : (count += 1) {
        const slot = &table[@intCast(run.next() % table.len)];
        run.give(slot.*);
        slot.* = run.take(run.size(16, 64 * 1024));
    }
    const nanos = run.now() - started;
    run.report("rounds over 1000 blocks of 16 B to 64 KiB", @as(u64, count) * 2, nanos);
    return dos.RETURN_OK;
}

fn large(run: *Run) i32 {
    _ = run.dl.PutStr("large: a large block taken and given back at once\n");
    const kinds = [_]struct { bytes: usize, pairs: u32, what: [*:0]const u8 }{
        .{ .bytes = 1 << 20, .pairs = 1000, .what = "pairs of 1 MiB" },
        .{ .bytes = 64 << 20, .pairs = 100, .what = "pairs of 64 MiB" },
    };
    for (kinds) |kind| {
        var count: u32 = 0;
        const started = run.now();
        while (count < kind.pairs and !run.stopped(count)) : (count += 1) {
            const block = run.take(kind.bytes) orelse break;
            run.give(block);
        }
        const nanos = run.now() - started;
        if (count == 0) {
            _ = Printf(run.dl, "  %-44s no block of that size\n", .{kind.what});
            continue;
        }
        run.report(kind.what, @as(u64, count) * 2, nanos);
    }
    return dos.RETURN_OK;
}

// --- the streams --------------------------------------------------------------------------

/// The blocks of a stream, and its neighbour's that are out.
const Stream = struct {
    blocks: []?*anyopaque,
    count: usize = 0,
    neighbour: [neighbour_batch]?*anyopaque = @splat(null),
    neighbour_count: usize = 0,

    /// What the neighbour holds given back.
    fn flush(stream: *Stream, run: *Run) void {
        for (stream.neighbour[0..stream.neighbour_count]) |block| run.give(block);
        stream.neighbour_count = 0;
    }

    fn free(stream: *Stream, run: *Run) void {
        for (stream.blocks[0..stream.count]) |block| run.give(block);
        stream.count = 0;
    }
};

fn streams(run: *Run, blocks: usize) i32 {
    _ = Printf(run.dl, "stream: a file of %zu MiB in %zu blocks of %u bytes, kept\n", .{ blocks * stream_data >> 20, blocks, @as(u32, stream_block) });
    if (blocks == 0) return dos.RETURN_OK;
    const first_table = takeTable(run, blocks) orelse return noMemory(run, blocks * @sizeOf(?*anyopaque));
    defer giveTable(run, first_table);
    const second_table = takeTable(run, blocks) orelse return noMemory(run, blocks * @sizeOf(?*anyopaque));
    defer giveTable(run, second_table);
    var first: Stream = .{ .blocks = first_table };
    defer first.free(run);
    var second: Stream = .{ .blocks = second_table };
    defer second.free(run);

    if (!takeStream(run, &first, false, "alone")) return noMemory(run, stream_block);
    if (run.broken) return dos.RETURN_OK;
    giveStream(run, &first, "given back");
    if (!takeStream(run, &first, true, "beside the neighbour")) return noMemory(run, stream_block);
    if (run.broken) return dos.RETURN_OK;
    if (!takeStream(run, &second, false, "again, that stream kept")) return noMemory(run, stream_block);
    if (run.broken) return dos.RETURN_OK;
    giveStream(run, &second, "the second given back");
    giveStream(run, &first, "the first given back");
    return dos.RETURN_OK;
}

/// `into`'s blocks taken, with the neighbour's beside them if
/// `neighbour`: the whole run, and its first and last eighths. False when
/// the memory ran out.
fn takeStream(run: *Run, into: *Stream, neighbour: bool, what: [*:0]const u8) bool {
    const total = into.blocks.len;
    const eighth = @max(total / 8, 1);
    const started = run.now();
    var first_eighth: u64 = 0;
    var last_started = started;
    var ok = true;
    while (into.count < total and !run.stopped(into.count)) {
        if (neighbour and into.count % neighbour_every == 0) {
            into.neighbour[into.neighbour_count] = run.take(neighbour_block) orelse {
                ok = false;
                break;
            };
            into.neighbour_count += 1;
            if (into.neighbour_count == neighbour_batch) into.flush(run);
        }
        into.blocks[into.count] = run.take(stream_block) orelse {
            ok = false;
            break;
        };
        into.count += 1;
        if (into.count == eighth) first_eighth = run.now() - started;
        if (into.count == total - eighth) last_started = run.now();
    }
    const ended = run.now();
    into.flush(run);
    if (!ok or run.broken) return ok;
    run.report(what, into.count, ended - started);
    run.report("  its first eighth", eighth, first_eighth);
    run.report("  its last eighth", eighth, ended - last_started);
    return true;
}

fn giveStream(run: *Run, from: *Stream, what: [*:0]const u8) void {
    const count = from.count;
    const started = run.now();
    from.free(run);
    run.report(what, count, run.now() - started);
}

// --- crowd and cores ----------------------------------------------------------------------

fn crowd(run: *Run, blocks: u32) i32 {
    _ = Printf(run.dl, "crowd: %u blocks of 16 to 256 bytes held, every second given back\n", .{blocks});
    const table = takeTable(run, blocks) orelse return noMemory(run, blocks * @sizeOf(?*anyopaque));
    defer giveTable(run, table);
    var count: usize = 0;
    var started = run.now();
    while (count < table.len and !run.stopped(count)) : (count += 1) {
        table[count] = run.take(run.size(16, 256)) orelse break;
    }
    run.report("taken", count, run.now() - started);
    const ran_out = count < table.len and !run.broken;
    started = run.now();
    var index: usize = 0;
    var holes: usize = 0;
    while (index < count) : (index += 2) {
        run.give(table[index]);
        table[index] = null;
        holes += 1;
    }
    run.report("every second given back", holes, run.now() - started);
    var pairs: u32 = 0;
    started = run.now();
    while (!ran_out and pairs < crowd_pairs and !run.stopped(pairs)) : (pairs += 1) {
        const block = run.take(run.size(16, 4096)) orelse break;
        run.give(block);
    }
    run.report("pairs of 16 to 4096 bytes beside them", @as(u64, pairs) * 2, run.now() - started);
    // The rest side by side in the table, shuffled before the clock runs.
    var kept: usize = 0;
    for (table[0..count]) |slot| {
        const block = slot orelse continue;
        table[kept] = block;
        kept += 1;
    }
    shuffle(run, table[0..kept]);
    started = run.now();
    for (table[0..kept]) |block| run.give(block);
    run.report("the rest given back in a random order", kept, run.now() - started);
    if (ran_out) return noMemory(run, 256);
    return dos.RETURN_OK;
}

/// What each core's part of `cores` is given: its own blocks, side by
/// side in one table.
const Lanes = struct {
    sys: *ExecBase,
    rounds: u32,
    table: []?*anyopaque,
    /// A part found no memory.
    short: bool = false,
};

fn cores(run: *Run, rounds: u32) i32 {
    const count = run.sys.CoreCount();
    _ = Printf(run.dl, "cores: a block of 256 given back and taken again, on one core and on %u at once\n", .{count});
    const table = takeTable(run, count * lane_blocks) orelse return noMemory(run, count * lane_blocks * @sizeOf(?*anyopaque));
    defer giveTable(run, table);
    var lanes = Lanes{ .sys = run.sys, .rounds = rounds, .table = table };
    var started = run.now();
    _ = run.sys.ShareWork(lane, &lanes, 1);
    run.report("rounds on one core", @as(u64, rounds) * 2, run.now() - started);
    if (count > 1 and !lanes.short) {
        started = run.now();
        const parts = run.sys.ShareWork(lane, &lanes, count);
        const nanos = run.now() - started;
        var what: [64]u8 = undefined;
        const label = std.fmt.bufPrintZ(&what, "rounds on each of {d} cores at once", .{parts}) catch unreachable;
        run.report(label.ptr, @as(u64, rounds) * 2, nanos);
        run.report("  all of them", @as(u64, rounds) * 2 * parts, nanos);
    }
    if (lanes.short) return noMemory(run, 4096);
    return dos.RETURN_OK;
}

/// One core's part of `cores`: its blocks taken, `rounds` times one of
/// them given back and taken again, then all given back.
fn lane(data: ?*anyopaque, part: u32, parts: u32) callconv(.c) void {
    _ = parts;
    const lanes: *Lanes = @ptrCast(@alignCast(data.?));
    const sys = lanes.sys;
    const blocks = lanes.table[part * lane_blocks ..][0..lane_blocks];
    var random: u64 = 0x9E37_79B9_7F4A_7C15 *% (@as(u64, part) + 1) | 1;
    for (blocks) |*slot| slot.* = sys.AllocVec(sizeOf(&random, 16, 4096), exec.MEMF_ANY);
    var round: u32 = 0;
    while (round < lanes.rounds) : (round += 1) {
        const slot = &blocks[@intCast(nextOf(&random) % lane_blocks)];
        sys.FreeVec(slot.*);
        slot.* = sys.AllocVec(sizeOf(&random, 16, 4096), exec.MEMF_ANY);
        if (slot.* == null) lanes.short = true;
    }
    for (blocks) |*slot| {
        sys.FreeVec(slot.*);
        slot.* = null;
    }
}

// --- bandwidth ----------------------------------------------------------------------------

/// What `bandwidth` is asked to do.
const Gauging = struct {
    /// The largest buffer, in bytes.
    largest: usize,
    /// How long a measurement runs.
    window_us: u64,
    /// The most cores a measurement runs on.
    most_cores: u32,
    /// Where the buffers come from.
    requirements: u32,
    /// How many places each buffer is spread over, and how far apart they
    /// are.
    places: u32,
    apart: usize,
};

/// The four ways through the buffers, a row each.
const Way = enum { read, write, copy, vcopy };

/// The registers the loops move the bytes through: 16 bytes, a vector
/// register where the core has them.
const Lane = @Vector(4, u32);
const lane_bytes = @sizeOf(Lane);
/// What a loop moves in one turn.
const turn_bytes = 4 * lane_bytes;
/// What a part moves between two looks at the clock.
const step_bytes = 1024 * 1024;
/// How long the first part waits for the others to be ready.
const gather_limit_us = 100_000;
/// How far past a core's source buffer its destination starts: not a
/// multiple of 4 KiB, so that a copy's loads and stores do not fall on
/// the same place in their pages.
const buffer_gap = 1024 + 64;
/// The buffers' alignment: a cache line on every machine.
const buffer_align = 64;
/// What of a buffer spread over several places is in one before the next
/// comes: a page.
const spread_piece = 4096;

/// One core's buffers: the block they are in, and the two inside it -
/// each in one piece, or spread over `places` places `apart` bytes from
/// each other, `piece` bytes of it in each.
const Buffers = struct {
    memory: ?*anyopaque = null,
    source: [*]u8 = undefined,
    dest: [*]u8 = undefined,
    places: usize = 1,
    apart: usize = 0,
    piece: usize = 0,

    /// Where byte `offset` of a buffer is, from its first place's start;
    /// and how many bytes from there on are next to each other.
    fn place(pair: Buffers, offset: usize, bytes: usize) struct { at: usize, run: usize } {
        if (pair.places == 1) return .{ .at = offset, .run = bytes - offset };
        const index = offset / spread_piece;
        return .{
            .at = index % pair.places * pair.apart + index / pair.places * spread_piece + offset % spread_piece,
            .run = spread_piece - offset % spread_piece,
        };
    }
};

/// What a part answers: the bytes it moved, and when it began and ended.
const Moved = struct {
    bytes: u64 = 0,
    began_us: u64 = 0,
    ended_us: u64 = 0,
    /// What its reads folded to, kept so that they are done.
    folded: u32 = 0,
};

/// What each core's part of a measurement is given.
const Gauge = struct {
    sys: *ExecBase,
    way: Way,
    /// The size of each buffer.
    bytes: usize,
    window_us: u64,
    /// Each core's buffers.
    buffers: []Buffers,
    /// Each part's answer.
    moved: []Moved,
    /// How many parts are ready; the first part's go, and when it gave it.
    ready: u32 = 0,
    go: u32 = 0,
    go_us: u64 = 0,
};

/// One measurement's figures, in hundredths of a GB/s.
const Rate = struct {
    /// The mean of each core's own.
    each: u64,
    /// All of them together.
    together: u64,
    /// Fewer parts than asked, or one began late.
    apart: bool,
};

fn bandwidth(run: *Run, gauging: Gauging) i32 {
    const most = gauging.most_cores;
    _ = Printf(run.dl, "bandwidth: GB/s on 1 to %u cores at once, a core's own / all together, %lu ms each, buffers from %s\n", .{
        most,
        gauging.window_us / 1000,
        @as([*:0]const u8, if (gauging.requirements & exec.MEMF_DMA != 0) "MEMF_DMA" else "MEMF_ANY"),
    });
    if (gauging.places > 1) {
        _ = Printf(run.dl, "each spread over %u places %zu MiB apart, a page in each in turn\n", .{ gauging.places, gauging.apart >> 20 });
    }
    const buffers_memory = run.sys.AllocVec(most * @sizeOf(Buffers), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return noMemory(run, most * @sizeOf(Buffers));
    defer run.give(buffers_memory);
    const buffers = @as([*]Buffers, @ptrCast(@alignCast(buffers_memory)))[0..most];
    const moved_memory = run.sys.AllocVec(most * @sizeOf(Moved), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return noMemory(run, most * @sizeOf(Moved));
    defer run.give(moved_memory);
    const moved = @as([*]Moved, @ptrCast(@alignCast(moved_memory)))[0..most];

    // A column for each number of cores.
    _ = Printf(run.dl, "%14s", .{@as([*:0]const u8, "")});
    var count: u32 = 1;
    while (count != 0) : (count = nextCount(count, most)) {
        if (count == 1) {
            _ = Printf(run.dl, "%9s ", .{@as([*:0]const u8, "1 core")});
        } else {
            _ = Printf(run.dl, "%10u cores ", .{count});
        }
    }
    _ = run.dl.PutStr("\n");

    var any_apart = false;
    var bytes: usize = smallest_buffer;
    while (bytes <= gauging.largest and !run.broken) : (bytes *= 4) {
        const got = if (gauging.places == 1)
            takeBuffers(run, buffers, bytes, gauging.requirements)
        else
            takeSpread(run, buffers, bytes, gauging);
        defer for (buffers[0..got]) |*pair| {
            run.give(pair.memory);
            pair.memory = null;
        };
        const mib = bytes >= 1 << 20;
        if (got == 0) {
            _ = Printf(run.dl, "%5zu %s: no memory for its buffers%s\n", .{
                if (mib) bytes >> 20 else bytes >> 10,
                @as([*:0]const u8, if (mib) "MiB" else "KiB"),
                @as([*:0]const u8, if (gauging.places > 1) ", or no room for them at a place" else ""),
            });
            break;
        }
        var lowest: usize = ~@as(usize, 0);
        var highest: usize = 0;
        for (buffers[0..got]) |pair| {
            lowest = @min(lowest, @intFromPtr(pair.source));
            highest = @max(highest, @intFromPtr(pair.dest) + (pair.places - 1) * pair.apart + pair.piece);
        }
        _ = Printf(run.dl, "%5zu %s at 0x%lx-0x%lx, %zu %s\n", .{
            if (mib) bytes >> 20 else bytes >> 10,
            @as([*:0]const u8, if (mib) "MiB" else "KiB"),
            @as(u64, lowest),
            @as(u64, highest),
            got,
            @as([*:0]const u8, if (got == 1) "core's" else "cores'"),
        });
        var gauge = Gauge{ .sys = run.sys, .way = .read, .bytes = bytes, .window_us = gauging.window_us, .buffers = buffers[0..got], .moved = moved };
        for (std.enums.values(Way)) |way| {
            _ = Printf(run.dl, "    %-10s", .{@tagName(way).ptr});
            gauge.way = way;
            count = 1;
            while (count != 0 and count <= got and !run.stopped(0)) : (count = nextCount(count, most)) {
                const rate = measure(run, &gauge, count);
                if (rate.apart) any_apart = true;
                const sign: [*:0]const u8 = if (rate.apart) "*" else " ";
                if (count == 1) {
                    _ = Printf(run.dl, "%6lu.%02lu%s", .{ rate.each / 100, rate.each % 100, sign });
                } else {
                    _ = Printf(run.dl, "  %3lu.%02lu/%4lu.%02lu%s", .{ rate.each / 100, rate.each % 100, rate.together / 100, rate.together % 100, sign });
                }
            }
            _ = run.dl.PutStr("\n");
            if (run.broken) break;
        }
    }
    if (any_apart) _ = run.dl.PutStr("* not all at once: fewer cores were free than asked, or one began late\n");
    return dos.RETURN_OK;
}

/// The number of cores after `count`: one more up to 4, then twice as
/// many, then `most`; 0 past it.
fn nextCount(count: u32, most: u32) u32 {
    if (count >= most) return 0;
    if (count < 4) return count + 1;
    return @min(count * 2, most);
}

/// Each core's buffers of `bytes` taken and filled, for as many cores as
/// there is memory for: how many that is.
fn takeBuffers(run: *Run, buffers: []Buffers, bytes: usize, requirements: u32) usize {
    for (buffers, 0..) |*pair, index| {
        const memory = run.sys.AllocVec(2 * bytes + buffer_gap + buffer_align, requirements) orelse return index;
        const source = (@intFromPtr(memory) + buffer_align - 1) & ~@as(usize, buffer_align - 1);
        pair.* = .{
            .memory = memory,
            .source = @ptrFromInt(source),
            .dest = @ptrFromInt(source + bytes + buffer_gap),
            .piece = bytes,
        };
        run.sys.SetMem(pair.source, 0x5A, bytes);
        run.sys.SetMem(pair.dest, 0, bytes);
    }
    return buffers.len;
}

/// Each core's buffers of `bytes` spread over the places `gauging` asks
/// for, a page in each in turn: one block for them all, every core's
/// pieces side by side at each place. As many cores as there is memory
/// for, and room at a place: how many that is.
fn takeSpread(run: *Run, buffers: []Buffers, bytes: usize, gauging: Gauging) usize {
    const places: usize = gauging.places;
    const piece = (bytes / spread_piece + places - 1) / places * spread_piece;
    // A core's room at each place: its two pieces, apart as `takeBuffers`
    // keeps them.
    const room = (2 * piece + 2 * buffer_gap + buffer_align - 1) & ~@as(usize, buffer_align - 1);
    var count = @min(buffers.len, gauging.apart / room);
    while (count > 0) : (count -= 1) {
        const total = @as(u64, places - 1) * gauging.apart + @as(u64, count) * room + buffer_align;
        if (total > std.math.maxInt(usize)) continue;
        const memory = run.sys.AllocVec(@intCast(total), gauging.requirements) orelse continue;
        const base = (@intFromPtr(memory) + buffer_align - 1) & ~@as(usize, buffer_align - 1);
        for (buffers[0..count], 0..) |*pair, index| {
            const source = base + index * room;
            pair.* = .{
                .memory = if (index == 0) memory else null,
                .source = @ptrFromInt(source),
                .dest = @ptrFromInt(source + piece + buffer_gap),
                .places = places,
                .apart = gauging.apart,
                .piece = piece,
            };
            for (0..places) |at| {
                run.sys.SetMem(pair.source + at * gauging.apart, 0x5A, piece);
                run.sys.SetMem(pair.dest + at * gauging.apart, 0, piece);
            }
        }
        return count;
    }
    return 0;
}

/// One measurement on `count` cores at once.
fn measure(run: *Run, gauge: *Gauge, count: u32) Rate {
    gauge.ready = 0;
    gauge.go = 0;
    gauge.go_us = 0;
    for (gauge.moved[0..count]) |*part| part.* = .{};
    const parts = run.sys.ShareWork(gaugePart, gauge, count);
    var first: u64 = ~@as(u64, 0);
    var last: u64 = 0;
    var total: u64 = 0;
    var each: u64 = 0;
    var late = false;
    for (gauge.moved[0..parts]) |part| {
        first = @min(first, part.began_us);
        last = @max(last, part.ended_us);
        total += part.bytes;
        each += part.bytes / (@max(part.ended_us - part.began_us, 1) * 10);
        if (part.began_us > gauge.go_us + gauge.window_us / 20) late = true;
    }
    return .{
        .each = each / parts,
        .together = total / (@max(last -| first, 1) * 10),
        .apart = parts != count or late,
    };
}

/// One core's part of a measurement: a step through its buffers, which
/// brings them into the caches that hold them; ready; and once every part
/// is - or the first has waited long enough - steps until the window has
/// passed.
fn gaugePart(data: ?*anyopaque, part: u32, parts: u32) callconv(.c) void {
    const gauge: *Gauge = @ptrCast(@alignCast(data.?));
    const sys = gauge.sys;
    const pair = gauge.buffers[part];
    var at: usize = 0;
    var folded = step(gauge, pair, &at);
    _ = @atomicRmw(u32, &gauge.ready, .Add, 1, .acq_rel);
    if (part == 0) {
        const waited = sys.UptimeUs();
        while (@atomicLoad(u32, &gauge.ready, .acquire) < parts and sys.UptimeUs() - waited < gather_limit_us) {}
        gauge.go_us = sys.UptimeUs();
        @atomicStore(u32, &gauge.go, 1, .release);
    } else {
        while (@atomicLoad(u32, &gauge.go, .acquire) == 0) {}
    }
    const until = gauge.go_us + gauge.window_us;
    const began = sys.UptimeUs();
    var bytes: u64 = 0;
    var now = began;
    while (true) {
        folded ^= step(gauge, pair, &at);
        bytes += step_bytes;
        now = sys.UptimeUs();
        if (now >= until) break;
    }
    gauge.moved[part] = .{ .bytes = bytes, .began_us = began, .ended_us = now, .folded = folded };
}

/// `step_bytes` moved the gauge's way through `pair`, from `at` on and
/// round from the buffer's start again; `at` left where it ended. What
/// the reads folded to.
fn step(gauge: *Gauge, pair: Buffers, at: *usize) u32 {
    var left: usize = step_bytes;
    var folded: u32 = 0;
    while (left != 0) {
        const offset = at.*;
        const where = pair.place(offset, gauge.bytes);
        const length = @min(left, where.run);
        switch (gauge.way) {
            .read => folded ^= readLoop(pair.source + where.at, length),
            .write => writeLoop(pair.dest + where.at, length),
            .copy => gauge.sys.CopyMem(pair.source + where.at, pair.dest + where.at, length),
            .vcopy => copyLoop(pair.dest + where.at, pair.source + where.at, length),
        }
        at.* = if (offset + length == gauge.bytes) 0 else offset + length;
        left -= length;
    }
    return folded;
}

/// `length` bytes from `from` on loaded - a multiple of `turn_bytes` -
/// and what they fold to.
noinline fn readLoop(from: [*]const u8, length: usize) u32 {
    @setRuntimeSafety(false);
    const lanes: [*]const Lane = @ptrCast(@alignCast(from));
    var first: Lane = @splat(0);
    var second: Lane = @splat(0);
    var third: Lane = @splat(0);
    var fourth: Lane = @splat(0);
    var index: usize = 0;
    const count = length / lane_bytes;
    while (index < count) : (index += 4) {
        first ^= lanes[index];
        second ^= lanes[index + 1];
        third ^= lanes[index + 2];
        fourth ^= lanes[index + 3];
    }
    return @reduce(.Xor, first ^ second ^ third ^ fourth);
}

/// `length` bytes from `to` on stored, a multiple of `turn_bytes`.
noinline fn writeLoop(to: [*]u8, length: usize) void {
    @setRuntimeSafety(false);
    const lanes: [*]Lane = @ptrCast(@alignCast(to));
    const value: Lane = .{ 0x5A5A_5A5A, 0xA5A5_A5A5, 0x0F0F_0F0F, 0xF0F0_F0F0 };
    var index: usize = 0;
    const count = length / lane_bytes;
    while (index < count) : (index += 4) {
        // A loop that only stores would be taken for a memset, and made a
        // call to it.
        barrier();
        lanes[index] = value;
        lanes[index + 1] = value;
        lanes[index + 2] = value;
        lanes[index + 3] = value;
    }
}

/// `length` bytes copied from `from` to `to`, a multiple of `turn_bytes`.
noinline fn copyLoop(to: [*]u8, from: [*]const u8, length: usize) void {
    @setRuntimeSafety(false);
    const source: [*]const Lane = @ptrCast(@alignCast(from));
    const dest: [*]Lane = @ptrCast(@alignCast(to));
    var index: usize = 0;
    const count = length / lane_bytes;
    while (index < count) : (index += 4) {
        // As in writeLoop: a copy loop would become a call to memcpy.
        barrier();
        const first = source[index];
        const second = source[index + 1];
        const third = source[index + 2];
        const fourth = source[index + 3];
        dest[index] = first;
        dest[index + 1] = second;
        dest[index + 2] = third;
        dest[index + 3] = fourth;
    }
}

/// Nothing, which the compiler has to take for a write to memory.
inline fn barrier() void {
    asm volatile ("" ::: .{ .memory = true });
}

comptime {
    // Every length a loop is handed is whole turns: the buffers and the
    // step are multiples of one.
    if (smallest_buffer % turn_bytes != 0 or step_bytes % turn_bytes != 0) @compileError("a buffer or a step is not whole turns");
}

// --- latency ------------------------------------------------------------------------------

/// The distance between two links of the chain: a cache line.
const link_bytes = 64;
/// How many links are followed between two looks at the clock.
const links_per_look = 65536;

fn latency(run: *Run, gauging: Gauging) i32 {
    _ = Printf(run.dl, "latency: ns for a load that waits for the one before, in a random order, %lu ms each, from %s\n", .{
        gauging.window_us / 1000,
        @as([*:0]const u8, if (gauging.requirements & exec.MEMF_DMA != 0) "MEMF_DMA" else "MEMF_ANY"),
    });
    var bytes: usize = smallest_buffer;
    while (bytes <= gauging.largest and !run.stopped(0)) : (bytes *= 4) {
        const mib = bytes >= 1 << 20;
        const size = if (mib) bytes >> 20 else bytes >> 10;
        const unit: [*:0]const u8 = if (mib) "MiB" else "KiB";
        const links = bytes / link_bytes;
        const memory = run.sys.AllocVec(bytes + buffer_align, gauging.requirements) orelse {
            _ = Printf(run.dl, "%5zu %s: no memory for it\n", .{ size, unit });
            break;
        };
        defer run.give(memory);
        const order_memory = run.sys.AllocVec(links * @sizeOf(u32), exec.MEMF_ANY) orelse {
            _ = Printf(run.dl, "%5zu %s: no memory for its order\n", .{ size, unit });
            break;
        };
        defer run.give(order_memory);
        const base = (@intFromPtr(memory) + buffer_align - 1) & ~@as(usize, buffer_align - 1);
        const order = @as([*]u32, @ptrCast(@alignCast(order_memory)))[0..links];
        // One cycle through every link (Sattolo's shuffle): link `index`
        // goes on to link `order[index]`.
        for (order, 0..) |*slot, index| slot.* = @intCast(index);
        var index = links - 1;
        while (index > 0) : (index -= 1) {
            const other: usize = @intCast(run.next() % index);
            std.mem.swap(u32, &order[index], &order[other]);
        }
        for (order, 0..) |next_link, link| {
            const at: *usize = @ptrFromInt(base + link * link_bytes);
            at.* = base + @as(usize, next_link) * link_bytes;
        }
        // Once round, so that what a cache can hold is there.
        var at = chase(base, links);
        const started = run.sys.UptimeUs();
        var followed: u64 = 0;
        var now = started;
        while (now - started < gauging.window_us) {
            at = chase(at, links_per_look);
            followed += links_per_look;
            now = run.sys.UptimeUs();
        }
        // Where the chain ended is kept, so that it is followed.
        var kept: usize = 0;
        @as(*volatile usize, &kept).* = at;
        // In hundredths of a nanosecond.
        const each = (now - started) * 100_000 / followed;
        _ = Printf(run.dl, "%5zu %s %6lu.%02lu ns\n", .{ size, unit, each / 100, each % 100 });
    }
    return dos.RETURN_OK;
}

/// Where the chain is after `count` links from `from` on: each load's
/// address the one before it read.
noinline fn chase(from: usize, count: usize) usize {
    @setRuntimeSafety(false);
    var at = from;
    var left = count;
    while (left != 0) : (left -= 1) at = @as(*const usize, @ptrFromInt(at)).*;
    return at;
}

// --- the rest -----------------------------------------------------------------------------

fn nextOf(random: *u64) u64 {
    random.* ^= random.* << 13;
    random.* ^= random.* >> 7;
    random.* ^= random.* << 17;
    return random.*;
}

/// From `least` to `most` (powers of two), each power as likely.
fn sizeOf(random: *u64, comptime least: u32, comptime most: u32) u32 {
    const low = std.math.log2_int(u32, least);
    const high = std.math.log2_int(u32, most);
    const power: u5 = @intCast(low + nextOf(random) % (high - low));
    const base = @as(u32, 1) << power;
    return base + @as(u32, @intCast(nextOf(random) % base));
}

fn shuffle(run: *Run, table: []?*anyopaque) void {
    var index = table.len;
    while (index > 1) {
        index -= 1;
        const other: usize = @intCast(run.next() % (index + 1));
        std.mem.swap(?*anyopaque, &table[index], &table[other]);
    }
}

/// A table of `count` blocks, empty.
fn takeTable(run: *Run, count: usize) ?[]?*anyopaque {
    const memory = run.sys.AllocVec(count * @sizeOf(?*anyopaque), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return null;
    const table: [*]?*anyopaque = @ptrCast(@alignCast(memory));
    return table[0..count];
}

fn giveTable(run: *Run, table: []?*anyopaque) void {
    run.give(@ptrCast(table.ptr));
}

fn number(arg: usize, default: u32) u32 {
    if (arg == 0) return default;
    return @bitCast(@as(*const i32, @ptrFromInt(arg)).*);
}

/// A number of MiB in bytes: from 1 MiB to 64 GiB, and no more than a
/// quarter of the address space, so that a few of them add up.
fn mebibytes(arg: usize, default: u32) usize {
    const mib: u64 = @max(@min(number(arg, default), 1 << 16), 1);
    return @intCast(@min(mib << 20, std.math.maxInt(usize) / 4));
}

fn noMemory(run: *Run, bytes: usize) i32 {
    _ = Printf(run.dl, "%s: no memory for a block of %zu bytes\n", .{ COMMAND_NAME, bytes });
    return dos.RETURN_FAIL;
}
