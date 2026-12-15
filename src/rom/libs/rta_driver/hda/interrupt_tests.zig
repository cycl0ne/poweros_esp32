// SPDX-License-Identifier: MPL-2.0
//! The controller's interrupt, its reset and its streams' starts and
//! stops on a controller that sends its message as a machine's does: once
//! as its interrupt goes from nothing raised to something raised, and not
//! again while anything stays raised (`interrupt.zig`). The registers are
//! a model's (`regs.bench`), which keeps each stream's status, run bit and
//! reset, the controller's reset and what a codec announces after it, and
//! counts the messages sent.

const std = @import("std");
const testing = std.testing;
const kexec = @import("../../exec/exec.zig");
const regs = @import("regs.zig");
const interrupt = @import("interrupt.zig");
const controller = @import("controller.zig");
const Controller = controller.Controller;
const stream_file = @import("stream.zig");

/// A controller of four input and four output streams, one codec on its
/// link, its interrupt sent as a message on each rise.
const Model = struct {
    bench: regs.Bench = .{ .read = &read, .write = &write },
    mem: [size]u8 = @splat(0),
    /// Messages sent: rises of the interrupt.
    messages: u32 = 0,
    level: bool = false,
    /// When stream `from`'s status is cleared, stream `to` ends a buffer
    /// at that moment.
    end_on_clear: ?struct { from: u32, to: u32 } = null,
    /// A stream whose run bit does not clear until it is reset.
    stuck_run: ?u32 = null,
    /// The reset asserted while a stream or a ring still ran.
    reset_while_running: bool = false,

    const base: usize = 0x4000_0000;
    const streams = 8;
    const size = regs.stream_base + streams * regs.stream_stride;
    /// Four output streams, four input streams, 64-bit addresses.
    const capability: u16 = 0x4401;

    fn of(b: *regs.Bench) *Model {
        return @fieldParentPtr("bench", b);
    }

    fn sd(which: u32, offset: usize) usize {
        return regs.stream_base + regs.stream_stride * which + offset;
    }

    fn get(m: *Model, at: usize, width: u8) u32 {
        var value: u32 = 0;
        for (0..width) |k| value |= @as(u32, m.mem[at + k]) << @intCast(8 * k);
        return value;
    }

    fn put(m: *Model, at: usize, width: u8, value: u32) void {
        for (0..width) |k| m.mem[at + k] = @truncate(value >> @intCast(8 * k));
    }

    fn status(m: *Model) u32 {
        var sts: u32 = 0;
        for (0..streams) |which| {
            if (m.mem[sd(@intCast(which), regs.sdsts)] & interrupt.stream_raised != 0) sts |= @as(u32, 1) << @intCast(which);
        }
        if (m.mem[regs.rirbsts] & (regs.rirbsts_rintfl | regs.rirbsts_oirs) != 0) sts |= regs.intsts_cis;
        if (m.get(regs.statests, 2) & m.get(regs.wakeen, 2) != 0) sts |= regs.intsts_cis;
        if (sts & m.get(regs.intctl, 4) != 0) sts |= regs.intsts_gis;
        return sts;
    }

    /// The message sent where the interrupt rises.
    fn settle(m: *Model) void {
        const gate = m.get(regs.intctl, 4);
        const now = gate & regs.intctl_gie != 0 and m.status() & gate & regs.intsts_streams != 0;
        if (now and !m.level) m.messages += 1;
        m.level = now;
    }

    /// Stream `which` ends a buffer.
    fn end(m: *Model, which: u32) void {
        m.mem[sd(which, regs.sdsts)] |= regs.sdsts_bcis;
        m.settle();
    }

    fn read(b: *regs.Bench, address: usize, width: u8) u32 {
        const m = of(b);
        const at = address - base;
        if (at == regs.intsts) return m.status();
        return m.get(at, width);
    }

    fn write(b: *regs.Bench, address: usize, width: u8, value: u32) void {
        const m = of(b);
        const at = address - base;
        defer m.settle();
        if (at == regs.intsts or at == regs.gcap) return;
        if (at == regs.statests or at == regs.rirbsts) {
            m.put(at, width, m.get(at, width) & ~value);
            return;
        }
        if (at == regs.gctl) {
            const was = m.mem[regs.gctl] & 1;
            if (was == 1 and value & 1 == 0) {
                for (0..streams) |which| {
                    if (m.mem[sd(@intCast(which), regs.sdctl)] & regs.sdctl_run != 0) m.reset_while_running = true;
                }
                if ((m.mem[regs.corbctl] | m.mem[regs.rirbctl]) & 0x02 != 0) m.reset_while_running = true;
                // Everything but the resume well - which codecs answered,
                // which may wake the machine - back to nothing.
                const kept_statests = m.get(regs.statests, 2);
                const kept_wakeen = m.get(regs.wakeen, 2);
                m.mem = @splat(0);
                m.put(regs.statests, 2, kept_statests);
                m.put(regs.wakeen, 2, kept_wakeen);
                m.stuck_run = null;
            } else if (was == 0 and value & 1 == 1) {
                m.put(regs.statests, 2, m.get(regs.statests, 2) | 1);
            }
            m.put(at, 4, value & 1);
            m.put(regs.gcap, 2, capability);
            return;
        }
        if (at >= regs.stream_base and at < size and width == 1) {
            const which: u32 = @intCast((at - regs.stream_base) / regs.stream_stride);
            const inside = (at - regs.stream_base) % regs.stream_stride;
            if (inside == regs.sdsts) {
                const cleared = m.mem[at] & @as(u8, @truncate(value));
                m.mem[at] &= ~@as(u8, @truncate(value));
                if (m.end_on_clear) |e| {
                    if (e.from == which and cleared != 0) {
                        // Within the server: no message for it while the
                        // other is still raised.
                        m.mem[sd(e.to, regs.sdsts)] |= regs.sdsts_bcis;
                    }
                }
                return;
            }
            if (inside == regs.sdctl) {
                var byte: u8 = @truncate(value);
                if (byte & regs.sdctl_srst != 0) {
                    // A stream's reset stops it whatever its run bit said.
                    byte = regs.sdctl_srst;
                    if (m.stuck_run == which) m.stuck_run = null;
                } else if (m.stuck_run == which) byte |= regs.sdctl_run;
                m.mem[at] = byte;
                return;
            }
        }
        m.put(at, width, value);
    }
};

/// What a server is told: each stream whose buffer ended, counted.
const Ends = struct {
    counted: *[Model.streams]u32,

    pub fn ended(e: Ends, which: u32) void {
        e.counted[which] += 1;
    }
};

/// The server as it was: the status read once, what it named served.
fn serveOnce(at: usize, ends: Ends) void {
    const raised = regs.read32(at, regs.intsts) & regs.intsts_streams;
    for (0..Model.streams) |which| {
        if (raised & (@as(u32, 1) << @intCast(which)) == 0) continue;
        if (interrupt.clear(regs.streamAt(at, @intCast(which))) & regs.sdsts_bcis != 0) ends.ended(@intCast(which));
    }
}

fn withModel(m: *Model) void {
    regs.bench = &m.bench;
}

fn modelGone() void {
    regs.bench = null;
}

test "a way out that ends as the way in is cleared: served in the same call, and the controller's message comes again" {
    var m: Model = .{};
    withModel(&m);
    defer modelGone();
    var counted: [Model.streams]u32 = @splat(0);
    // The way in is descriptor 0, the way out descriptor 4, both in the
    // gate.
    m.put(regs.intctl, 4, regs.intctl_gie | 1 | (1 << 4));
    m.end_on_clear = .{ .from = 0, .to = 4 };
    m.end(0);
    try testing.expectEqual(@as(u32, 1), m.messages);
    try testing.expect(interrupt.serve(Model.base, Ends{ .counted = &counted }));
    try testing.expectEqual(@as(u32, 1), counted[0]);
    try testing.expectEqual(@as(u32, 1), counted[4]);
    try testing.expect(!m.level);
    // The next end sends a message again.
    m.end_on_clear = null;
    m.end(4);
    try testing.expectEqual(@as(u32, 2), m.messages);
    try testing.expect(interrupt.serve(Model.base, Ends{ .counted = &counted }));
    try testing.expectEqual(@as(u32, 2), counted[4]);
    // Nothing raised: not this controller's.
    try testing.expect(!interrupt.serve(Model.base, Ends{ .counted = &counted }));
}

test "the server as it was leaves the way out raised, and no message comes again: every stream stopped" {
    var m: Model = .{};
    withModel(&m);
    defer modelGone();
    var counted: [Model.streams]u32 = @splat(0);
    m.put(regs.intctl, 4, regs.intctl_gie | 1 | (1 << 4));
    m.end_on_clear = .{ .from = 0, .to = 4 };
    m.end(0);
    serveOnce(Model.base, Ends{ .counted = &counted });
    m.end_on_clear = null;
    try testing.expectEqual(@as(u32, 0), counted[4]);
    try testing.expect(m.level);
    // A second of ends on both: no message, so no server, ever.
    for (0..200) |_| {
        m.end(0);
        m.end(4);
    }
    try testing.expectEqual(@as(u32, 1), m.messages);
}

test "a stream nobody plays has what it raised cleared, and the controller's own causes too" {
    var m: Model = .{};
    withModel(&m);
    defer modelGone();
    var counted: [Model.streams]u32 = @splat(0);
    m.put(regs.intctl, 4, regs.intctl_gie | (1 << 6));
    m.mem[Model.sd(6, regs.sdsts)] = regs.sdsts_fifoe | regs.sdsts_bcis;
    m.mem[regs.rirbsts] = regs.rirbsts_rintfl;
    m.settle();
    try testing.expect(interrupt.serve(Model.base, Ends{ .counted = &counted }));
    try testing.expectEqual(@as(u8, 0), m.mem[Model.sd(6, regs.sdsts)]);
    try testing.expectEqual(@as(u8, 0), m.mem[regs.rirbsts]);
    try testing.expectEqual(@as(u32, 0), m.status() & ~regs.intsts_gis);
}

test "a stream that raises again and again is let go of after ten rounds" {
    const Again = struct {
        m: *Model,
        rounds: u32 = 0,
        pub fn ended(a: *@This(), which: u32) void {
            a.rounds += 1;
            a.m.mem[Model.sd(which, regs.sdsts)] |= regs.sdsts_bcis;
        }
    };
    var m: Model = .{};
    withModel(&m);
    defer modelGone();
    m.put(regs.intctl, 4, regs.intctl_gie | (1 << 5));
    m.end(5);
    var again = Again{ .m = &m };
    try testing.expect(interrupt.serve(Model.base, &again));
    try testing.expectEqual(@as(u32, interrupt.passes), again.rounds);
}

test "a controller left running: every stream and ring stopped before the reset, what was raised cleared, no codec may wake it" {
    var m: Model = .{};
    withModel(&m);
    defer modelGone();
    // As a firmware or the system before left it: out of reset, an
    // output stream and the command ring running, a stream's end raised,
    // the interrupt on and a codec allowed to wake it.
    m.put(regs.gctl, 4, 1);
    m.put(regs.gcap, 2, Model.capability);
    m.mem[Model.sd(5, regs.sdctl)] = regs.sdctl_run | regs.sdctl_ioce;
    m.mem[Model.sd(5, regs.sdsts)] = regs.sdsts_bcis;
    m.mem[Model.sd(1, regs.sdctl)] = regs.sdctl_run;
    m.mem[regs.corbctl] = regs.corbctl_run;
    m.put(regs.wakeen, 2, 1);
    m.put(regs.statests, 2, 1);
    m.put(regs.intctl, 4, regs.intctl_gie | regs.intctl_cie | (1 << 5));
    m.settle();
    var hw = Controller{ .sys = undefined, .at = Model.base };
    try testing.expectEqual(@as(?u16, 1), controller.reset(&hw));
    try testing.expect(!m.reset_while_running);
    try testing.expectEqual(@as(u32, 4), hw.out_streams);
    try testing.expectEqual(@as(u32, 4), hw.in_streams);
    try testing.expectEqual(@as(u32, 0), m.get(regs.wakeen, 2));
    try testing.expectEqual(@as(u32, 0), m.get(regs.statests, 2));
    try testing.expectEqual(@as(u32, 0), m.status());
    try testing.expectEqual(@as(u32, 1), m.get(regs.gctl, 4));
}

test "a codec a firmware found that is gone since is not read as there after the reset" {
    var m: Model = .{};
    withModel(&m);
    defer modelGone();
    // Out of reset, the codecs on the first two lines announced before;
    // only the first answers this reset.
    m.put(regs.gctl, 4, 1);
    m.put(regs.gcap, 2, Model.capability);
    m.put(regs.statests, 2, 0b11);
    var hw = Controller{ .sys = undefined, .at = Model.base };
    try testing.expectEqual(@as(?u16, 1), controller.reset(&hw));
    try testing.expectEqual(@as(u32, 0), m.get(regs.statests, 2));
}

test "a stream whose run bit will not clear is reset to stop it, its gate closed and its list let go of; a start the controller takes runs" {
    try kexec.setUp();
    defer kexec.deinit();
    var m: Model = .{};
    withModel(&m);
    defer modelGone();
    m.put(regs.gctl, 4, 1);
    m.put(regs.gcap, 2, Model.capability);
    var hw = Controller{ .sys = kexec.SysBase.iface(), .at = Model.base, .out_streams = 4, .in_streams = 4, .wide = true };
    hw.sys.InitSemaphore(&hw.lock);
    var list: [4]stream_file.Entry align(128) = undefined;
    var s: stream_file.Stream = .{
        .hw = &hw,
        .descriptor = 4,
        .tag = 1,
        .buffers = 0x1000,
        .count = 4,
        .bytes = 1024,
        .list = &list,
    };
    // Started: going, in the gate, nothing left raised from before.
    m.mem[Model.sd(4, regs.sdsts)] = regs.sdsts_bcis;
    try testing.expectEqual(@as(?stream_file.Failed, null), stream_file.up(&s, 0x11));
    try testing.expect(m.mem[Model.sd(4, regs.sdctl)] & regs.sdctl_run != 0);
    try testing.expect(m.get(regs.intctl, 4) & (1 << 4) != 0);
    try testing.expectEqual(@as(u8, 0), m.mem[Model.sd(4, regs.sdsts)]);
    // Its run bit stuck: stopped by its reset all the same.
    m.stuck_run = 4;
    m.end(4);
    stream_file.down(&s);
    try testing.expectEqual(@as(u8, 0), m.mem[Model.sd(4, regs.sdctl)] & regs.sdctl_run);
    try testing.expectEqual(@as(u32, 0), m.get(regs.intctl, 4) & (1 << 4));
    try testing.expectEqual(@as(u8, 0), m.mem[Model.sd(4, regs.sdsts)]);
    try testing.expectEqual(@as(u32, 0), m.get(Model.sd(4, regs.sdbdplbase), 4));
    try kexec.expectNoLeaks();
}

test "a start whose run bit never reads back is said at once, not waited on" {
    try kexec.setUp();
    defer kexec.deinit();
    const Stubborn = struct {
        model: Model = .{},
        fn write(b: *regs.Bench, address: usize, width: u8, value: u32) void {
            const m = Model.of(b);
            const at = address - Model.base;
            // The run bit never takes.
            const v = if (at == Model.sd(4, regs.sdctl)) value & ~@as(u32, regs.sdctl_run) else value;
            Model.write(b, address, width, v);
            _ = m;
        }
    };
    var stubborn: Stubborn = .{};
    stubborn.model.bench.write = &Stubborn.write;
    withModel(&stubborn.model);
    defer modelGone();
    var hw = Controller{ .sys = kexec.SysBase.iface(), .at = Model.base, .out_streams = 4, .in_streams = 4, .wide = true };
    hw.sys.InitSemaphore(&hw.lock);
    var list: [4]stream_file.Entry align(128) = undefined;
    var s: stream_file.Stream = .{ .hw = &hw, .descriptor = 4, .tag = 1, .buffers = 0x1000, .count = 4, .bytes = 1024, .list = &list };
    try testing.expectEqual(@as(?stream_file.Failed, .run), stream_file.up(&s, 0x11));
    stream_file.down(&s);
    try testing.expectEqual(@as(u32, 0), stubborn.model.get(regs.intctl, 4) & (1 << 4));
}
