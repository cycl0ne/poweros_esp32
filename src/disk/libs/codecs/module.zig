// SPDX-License-Identifier: MIT
//! What every codec module in LIBS:codecs/ has in common: its base - exec's
//! Library header, exec, and what it was loaded from - its init and its
//! Expunge, and its jump table: the standard four vectors, then the calls
//! of sdk/fd/vcodec_lib.fd, each handed on to the module's own function of
//! that name.
//!
//! A module's own file gives its tag (a `ResidentVCodec`: what it decodes
//! and encodes) and its functions, as `pub fn GetVCodecInfo(base: *Base,
//! ...)` and so on; `Module(revision, Calls)` makes the rest. A module that
//! encodes has the five encoder calls among its `Calls` as well
//! (`OpenVEncoder` to `ReceiveVEncoderPacket`); one without them encodes
//! nothing, and its slots answer so - `OpenVEncoder` with VCERR_NOCODEC.
//! An encoder that converts pictures of RGB itself has
//! `SendVEncoderPicture` too; one without it answers that call with
//! VCERR_UNSUPPORTED, and is sent frames.
//! Every opener shares the one base; a decoder or an encoder opened is its
//! opener's. A decoder or an encoder that works on every core has its
//! workers from `Team`.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const vc = sdk.videocodec;
const vcodec = sdk.vcodec;
const media = sdk.media;
const rtg = sdk.rtg;
const vec = exec.vec;
const ExecBase = sdk.interface.exec.ExecBase;

pub const Base = extern struct {
    lib: exec.Library,
    sys_base: *ExecBase,
    /// What LoadSeg made, handed back at the expunge.
    seg_list: ?*anyopaque = null,
};

pub fn baseOf(lib: *exec.Library) *Base {
    return @fieldParentPtr("lib", lib);
}

/// The encoder's calls of a module that encodes nothing: no encoder is
/// opened, so the others are never reached with one.
const EncodesNothing = struct {
    fn OpenVEncoder(_: *Base, _: *const vcodec.VEncParams, err: ?*i32) ?*vcodec.VCodecEncoder {
        if (err) |out| out.* = vc.VCERR_NOCODEC;
        return null;
    }
    fn CloseVEncoder(_: *Base, _: ?*vcodec.VCodecEncoder) void {}
    fn GetVEncoderInfo(_: *Base, _: *vcodec.VCodecEncoder, _: *vcodec.VEncInfo) i32 {
        return vc.VCERR_NOCODEC;
    }
    fn SendVEncoderFrame(_: *Base, _: *vcodec.VCodecEncoder, _: ?*const vc.VideoFrame) i32 {
        return vc.VCERR_NOCODEC;
    }
    fn ReceiveVEncoderPacket(_: *Base, _: *vcodec.VCodecEncoder, _: *media.MediaPacket) i32 {
        return vc.VCERR_NOCODEC;
    }
};

/// `SendVEncoderPicture` of an encoder that converts no pictures itself:
/// its caller converts them, and sends frames.
const ConvertsNoPictures = struct {
    fn SendVEncoderPicture(_: *Base, _: *vcodec.VCodecEncoder, _: *const rtg.Surface, _: i64) i32 {
        return vc.VCERR_UNSUPPORTED;
    }
};

/// A module's init, Expunge and jump table, over `Calls`' functions: the
/// decoder's seven, the encoder's five where it has them, and
/// `SendVEncoderPicture` where its encoder takes pictures of RGB.
pub fn Module(comptime revision: u16, comptime Calls: type) type {
    const Encodes = if (@hasDecl(Calls, "OpenVEncoder")) Calls else EncodesNothing;
    const Pictures = if (@hasDecl(Calls, "SendVEncoderPicture")) Calls else ConvertsNoPictures;
    return struct {
        /// The base filled in. Nothing else is opened: a decoder opens
        /// what it needs for itself.
        fn init(lib: *exec.Library, seg_list: ?*anyopaque, sys_base: *ExecBase) callconv(.c) ?*exec.Library {
            const base = baseOf(lib);
            const header = lib.*;
            base.* = .{ .lib = header, .sys_base = sys_base, .seg_list = seg_list };
            lib.revision = revision;
            return lib;
        }

        /// The module goes when nobody has it open: the base freed, and the
        /// file it was loaded from handed back.
        fn expunge(lib: *exec.Library) callconv(.c) ?*anyopaque {
            if (lib.open_cnt != 0) {
                lib.flags |= exec.LIBF_DELEXP;
                return null;
            }
            const base = baseOf(lib);
            const sys = base.sys_base;
            const seg_list = base.seg_list;
            sys.DetachLibrary(lib);
            const start: *anyopaque = @ptrFromInt(@intFromPtr(lib) - lib.neg_size);
            sys.FreeMem(start, @as(usize, lib.neg_size) + lib.pos_size);
            return seg_list;
        }

        fn lvoGetVCodecInfo(base: *Base, decoder: *vcodec.VCodecDecoder, info: *vcodec.VCodecInfo) callconv(.c) i32 {
            return Calls.GetVCodecInfo(base, decoder, info);
        }
        fn lvoOpenVCodec(base: *Base, params: *const vcodec.VCodecParams, err: ?*i32) callconv(.c) ?*vcodec.VCodecDecoder {
            return Calls.OpenVCodec(base, params, err);
        }
        fn lvoCloseVCodec(base: *Base, decoder: ?*vcodec.VCodecDecoder) callconv(.c) void {
            return Calls.CloseVCodec(base, decoder);
        }
        fn lvoSendVCodecPacket(base: *Base, decoder: *vcodec.VCodecDecoder, packet: *const vcodec.VCodecPacket) callconv(.c) i32 {
            return Calls.SendVCodecPacket(base, decoder, packet);
        }
        fn lvoReceiveVCodecFrame(base: *Base, decoder: *vcodec.VCodecDecoder, frame: *vc.VideoFrame) callconv(.c) i32 {
            return Calls.ReceiveVCodecFrame(base, decoder, frame);
        }
        fn lvoReleaseVCodecFrame(base: *Base, decoder: *vcodec.VCodecDecoder, frame: *vc.VideoFrame) callconv(.c) void {
            return Calls.ReleaseVCodecFrame(base, decoder, frame);
        }
        fn lvoFlushVCodec(base: *Base, decoder: *vcodec.VCodecDecoder) callconv(.c) void {
            return Calls.FlushVCodec(base, decoder);
        }
        fn lvoOpenVEncoder(base: *Base, params: *const vcodec.VEncParams, err: ?*i32) callconv(.c) ?*vcodec.VCodecEncoder {
            return Encodes.OpenVEncoder(base, params, err);
        }
        fn lvoCloseVEncoder(base: *Base, encoder: ?*vcodec.VCodecEncoder) callconv(.c) void {
            return Encodes.CloseVEncoder(base, encoder);
        }
        fn lvoGetVEncoderInfo(base: *Base, encoder: *vcodec.VCodecEncoder, info: *vcodec.VEncInfo) callconv(.c) i32 {
            return Encodes.GetVEncoderInfo(base, encoder, info);
        }
        fn lvoSendVEncoderFrame(base: *Base, encoder: *vcodec.VCodecEncoder, frame: ?*const vc.VideoFrame) callconv(.c) i32 {
            return Encodes.SendVEncoderFrame(base, encoder, frame);
        }
        fn lvoReceiveVEncoderPacket(base: *Base, encoder: *vcodec.VCodecEncoder, packet: *media.MediaPacket) callconv(.c) i32 {
            return Encodes.ReceiveVEncoderPacket(base, encoder, packet);
        }
        fn lvoSendVEncoderPicture(base: *Base, encoder: *vcodec.VCodecEncoder, picture: *const rtg.Surface, time: i64) callconv(.c) i32 {
            return Pictures.SendVEncoderPicture(base, encoder, picture, time);
        }

        // Each wrapper is the type the SDK gives its slot.
        comptime {
            const interface = sdk.interface.vcodec;
            for (@typeInfo(interface.LVO).@"struct".decls) |d| {
                const f = @field(@This(), "lvo" ++ d.name);
                if (!exec.libraries.sameSignature(@TypeOf(&f), @field(interface.Fn, d.name))) {
                    @compileError("codec module: lvo" ++ d.name ++ " does not match the SDK's type");
                }
            }
        }

        /// The jump table, in slot order: the standard vectors, then one
        /// `lvo<Name>` per `.fd` line.
        pub const vectors = [_]*const anyopaque{
            vec(exec.libOpen),
            vec(exec.libClose),
            vec(expunge),
            vec(exec.libExtFunc),
            vec(lvoGetVCodecInfo),
            vec(lvoOpenVCodec),
            vec(lvoCloseVCodec),
            vec(lvoSendVCodecPacket),
            vec(lvoReceiveVCodecFrame),
            vec(lvoReleaseVCodecFrame),
            vec(lvoFlushVCodec),
            vec(lvoOpenVEncoder),
            vec(lvoCloseVEncoder),
            vec(lvoGetVEncoderInfo),
            vec(lvoSendVEncoderFrame),
            vec(lvoReceiveVEncoderPacket),
            vec(lvoSendVEncoderPicture),
        };

        pub const init_table = exec.InitTable{
            .data_size = @sizeOf(Base),
            .vectors = &vectors,
            .vector_count = vectors.len,
            .init = &init,
        };
    };
}

/// A slot no frame lent out holds, of the first `held`.
pub fn freeSlot(lent: []const bool, held: u32) ?u32 {
    for (lent[0..@min(held, lent.len)], 0..) |taken, slot| {
        if (!taken) return @intCast(slot);
    }
    return null;
}

/// The slot a frame was lent in, by what `private` holds - the slot
/// after 1, and the module's mark - or null for one that is not lent.
pub fn slotOf(lent: []const bool, frame: *const vc.VideoFrame, mark: u32) ?u32 {
    if (frame.private[1] != mark) return null;
    const slot = frame.private[0];
    if (slot == 0 or slot > lent.len or !lent[slot - 1]) return null;
    return slot - 1;
}

/// Workers at most, and each one's stack: the standard task stack.
pub const most_workers = 8;
const worker_stack: usize = if (@sizeOf(usize) == 8) 32 * 1024 else 16 * 1024;

/// The cores the machine runs, counted as far as a team and its caller
/// use them: `most_workers` and one more.
pub fn coresOf(sys: *ExecBase) u32 {
    var cores: u32 = 0;
    var times: exec.CoreTimes = .{};
    while (cores <= most_workers and sys.ReadCoreTimes(cores, &times)) cores += 1;
    return cores;
}

/// A decoder's or an encoder's workers, when it works on every core: a
/// task on each core, a decoder's on every one, an encoder's on each but
/// its caller's, which codes beside them. They run a step below the
/// caller's priority, so that the caller gets a core at once to hand over
/// packets and take pictures; each waits by a waitable of its own, the
/// workers' and then the caller's, with a bit in `armed` while it looks
/// whether to wait. `Cores` is the codec's way to them, which each codec
/// here declares alike: `ctx`, `workers`, `run`, `arm`, `sleep`, `wake`.
pub fn Team(comptime Cores: type) type {
    return struct {
        const T = @This();

        /// A worker task: the job it is handed - its code and what it
        /// works on, 0 while there is none - and the message its end is
        /// told by, to the port `stop` gives it.
        const Worker = struct {
            task: exec.Task = .{},
            ended: exec.Message = .{},
            team: *T = undefined,
            index: u32 = 0,
            job: usize = 0,
            arg: usize = 0,
            stack: ?*anyopaque = null,
        };

        sys: *ExecBase = undefined,
        cores: Cores = undefined,
        workers: [most_workers]Worker = @splat(.{}),
        count: u32 = 0,
        waitables: [most_workers + 1]exec.Waitable = @splat(.{}),
        armed: u32 = 0,
        quit: bool = false,

        fn ofCtx(ctx: *anyopaque) *T {
            return @ptrCast(@alignCast(ctx));
        }

        fn run(ctx: *anyopaque, worker: u32, job: *const fn (*anyopaque) void, arg: *anyopaque) void {
            const team = ofCtx(ctx);
            const w = &team.workers[worker];
            w.arg = @intFromPtr(arg);
            @atomicStore(usize, &w.job, @intFromPtr(job), .seq_cst);
            team.sys.SignalWaitable(&team.waitables[worker]);
        }

        fn arm(ctx: *anyopaque, who: u32) void {
            const team = ofCtx(ctx);
            team.sys.ResetWaitable(&team.waitables[who]);
            _ = @atomicRmw(u32, &team.armed, .Or, @as(u32, 1) << @intCast(who), .seq_cst);
        }

        fn sleep(ctx: *anyopaque, who: u32) void {
            const team = ofCtx(ctx);
            const one = [1]*exec.Waitable{&team.waitables[who]};
            _ = team.sys.WaitForAny(&one, 1, exec.WAIT_FOREVER);
        }

        fn wake(ctx: *anyopaque) void {
            const team = ofCtx(ctx);
            var armed = @atomicRmw(u32, &team.armed, .Xchg, 0, .seq_cst);
            while (armed != 0) : (armed &= armed - 1) team.sys.SignalWaitable(&team.waitables[@ctz(armed)]);
        }

        /// A worker named `name` on each core, when there are more than
        /// one; `count` says how many there are.
        pub fn start(team: *T, sys: *ExecBase, name: [*:0]const u8) void {
            const cores = coresOf(sys);
            team.startWorkers(sys, name, if (cores < 2) 0 else @min(cores, most_workers));
        }

        /// `workers` workers named `name`, `most_workers` at most - fewer
        /// where memory runs short; `count` says how many there are. For
        /// an encoder, whose caller works beside them: a worker on each
        /// core but the caller's.
        pub fn startWorkers(team: *T, sys: *ExecBase, name: [*:0]const u8, workers: u32) void {
            team.sys = sys;
            if (workers == 0) return;
            // A step below the caller, which wants a core at once when it
            // has packets to hand over or a picture to take.
            const pri = sys.FindTask(null).?.node.pri -| 1;
            for (team.workers[0..@min(workers, most_workers)], 0..) |*w, i| {
                const stack = sys.AllocVec(worker_stack, exec.MEMF_ANY) orelse break;
                w.* = .{ .team = team, .index = @intCast(i), .stack = stack };
                w.task = .{
                    .node = .{ .type = .task, .pri = pri, .name = name },
                    .sp_lower = @intFromPtr(stack),
                    .sp_upper = @intFromPtr(stack) + worker_stack,
                };
                w.task.end_msg = &w.ended;
                _ = sys.AddTask(&w.task, &work, null);
                team.count += 1;
            }
            team.cores = .{ .ctx = team, .workers = team.count, .run = run, .arm = arm, .sleep = sleep, .wake = wake };
        }

        /// The workers ended, once nothing runs on their stacks any more.
        /// Their ends are told to a port of the task that stops them,
        /// which need not be the one that started them: a film a page
        /// plays is opened on the page's layout process and closed by
        /// whoever disposes of the page, and a port's signal is its own
        /// task's. Without a port to be had, to one that wakes nobody,
        /// looked at each millisecond.
        pub fn stop(team: *T) void {
            if (team.count == 0) return;
            const sys = team.sys;
            const made = sys.CreateMsgPort();
            var quiet = exec.MsgPort{ .flags = exec.PA_IGNORE };
            if (made == null) quiet.msg_list.init(.message);
            const ends = made orelse &quiet;
            for (team.workers[0..team.count]) |*w| w.ended.reply_port = ends;
            @atomicStore(bool, &team.quit, true, .seq_cst);
            for (team.waitables[0..team.count]) |*w| sys.SignalWaitable(w);
            var never: exec.Waitable = .{};
            const asleep = [1]*exec.Waitable{&never};
            var gone: u32 = 0;
            while (gone < team.count) {
                if (sys.GetMsg(ends) != null) {
                    gone += 1;
                } else if (made != null) {
                    _ = sys.WaitPort(ends);
                } else {
                    _ = sys.WaitForAny(&asleep, 1, 1000);
                }
            }
            for (team.workers[0..team.count]) |*w| sys.FreeVec(w.stack);
            if (made) |port| sys.DeleteMsgPort(port);
            team.count = 0;
        }

        /// A worker's code: the jobs it is handed, until it is told to
        /// end.
        fn work(sys: *ExecBase) callconv(.c) void {
            const w: *Worker = @fieldParentPtr("task", sys.FindTask(null).?);
            const team = w.team;
            while (true) {
                arm(team, w.index);
                const job = @atomicRmw(usize, &w.job, .Xchg, 0, .acq_rel);
                if (job != 0) {
                    const code: *const fn (*anyopaque) void = @ptrFromInt(job);
                    code(@ptrFromInt(w.arg));
                    continue;
                }
                if (@atomicLoad(bool, &team.quit, .acquire)) return;
                sleep(team, w.index);
            }
        }
    };
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = std.testing;

test "a module's jump table: the standard four, then the calls in the .fd's order; without an encoder's calls, none opened" {
    const Calls = struct {
        fn GetVCodecInfo(_: *Base, _: *vcodec.VCodecDecoder, _: *vcodec.VCodecInfo) i32 {
            return 0;
        }
        fn OpenVCodec(_: *Base, _: *const vcodec.VCodecParams, _: ?*i32) ?*vcodec.VCodecDecoder {
            return null;
        }
        fn CloseVCodec(_: *Base, _: ?*vcodec.VCodecDecoder) void {}
        fn SendVCodecPacket(_: *Base, _: *vcodec.VCodecDecoder, _: *const vcodec.VCodecPacket) i32 {
            return 0;
        }
        fn ReceiveVCodecFrame(_: *Base, _: *vcodec.VCodecDecoder, _: *vc.VideoFrame) i32 {
            return 0;
        }
        fn ReleaseVCodecFrame(_: *Base, _: *vcodec.VCodecDecoder, _: *vc.VideoFrame) void {}
        fn FlushVCodec(_: *Base, _: *vcodec.VCodecDecoder) void {}
    };
    const M = Module(0, Calls);
    const LVO = sdk.interface.vcodec.LVO;
    try testing.expectEqual(@as(usize, 4 + @typeInfo(LVO).@"struct".decls.len), M.vectors.len);
    inline for (@typeInfo(LVO).@"struct".decls) |d| {
        const index: usize = @intCast(@divExact(-@field(LVO, d.name), exec.slot_size) - 1);
        try testing.expectEqual(vec(@field(M, "lvo" ++ d.name)), M.vectors[index]);
    }
    var base: Base = undefined;
    var err: i32 = vc.VCERR_OK;
    const params: vcodec.VEncParams = .{ .codec = vc.VCODEC_H264, .width = 64, .height = 48 };
    try testing.expectEqual(@as(?*vcodec.VCodecEncoder, null), M.lvoOpenVEncoder(&base, &params, &err));
    try testing.expectEqual(vc.VCERR_NOCODEC, err);
    // An encoder that converts no pictures itself is sent frames.
    const surface: rtg.Surface = .{ .width = 64, .height = 48, .format = .bgra32 };
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, M.lvoSendVEncoderPicture(&base, @ptrFromInt(0x1000), &surface, 0));
}

test "the slots of the frames lent: the first free, and a frame's back by its mark" {
    var lent = [_]bool{ true, false, true, false };
    try testing.expectEqual(@as(?u32, 1), freeSlot(&lent, 4));
    try testing.expectEqual(@as(?u32, null), freeSlot(&lent, 1));
    var frame: vc.VideoFrame = .{};
    frame.private = .{ 3, 0x1234, 0 };
    try testing.expectEqual(@as(?u32, 2), slotOf(&lent, &frame, 0x1234));
    try testing.expectEqual(@as(?u32, null), slotOf(&lent, &frame, 0x4321));
    frame.private[0] = 2;
    try testing.expectEqual(@as(?u32, null), slotOf(&lent, &frame, 0x1234));
}
