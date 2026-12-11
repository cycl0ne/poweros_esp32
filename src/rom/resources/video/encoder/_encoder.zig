// SPDX-License-Identifier: MPL-2.0
//! The encoders on the chip: which one the machine has, the shape each
//! has, and what every encoder checks of the parameters it is opened
//! with.
//!
//! An encoder is a backend's session, chosen by the chip the resource is
//! built for (`Backend`): an AMD graphics device's on x86-64
//! (`_vcn.zig`), the VideoCore firmware's on the BCM2711
//! (`_videocore.zig`, over `_mmal.zig`), none elsewhere. Each call takes
//! the resource's lock and hands the encoder to its backend, a type with
//! these - checked when it is built:
//!
//!   fn codecs(vb, codec, ?*VideoEncLimits) u32   the codecs, and one's limits
//!   fn open(vb, *const VideoEncParams) Error!*Self
//!   fn info(*Self, *VideoEncInfo) u32
//!   fn feed(*Self, *const VideoEncPicture) u32
//!   fn receive(*Self, *VideoEncPacket) u32
//!   fn release(*Self, *VideoEncPacket) void
//!   fn flush(*Self) void
//!   fn close(*Self) void                         the session's memory freed too
//!
//! `open` is called once the parameters fit the limits `codecs` gave;
//! it wakes the chip where nothing has yet. A machine whose chip has no
//! encoder has `None`: no codecs, so every open is refused.

const sdk = @import("sdk");
const types = sdk.resources.video;
const VideoBase = @import("../video_base.zig").VideoBase;
const video_init = @import("../video_init.zig");
const engine = video_init.engine;
const Engine = video_init.Engine;

/// Why an open failed, each a VDERR_* (`code`).
pub const Error = error{ Unsupported, NoEngine, NoMemory, Busy };

/// The VDERR_* an open's error answers.
pub fn code(why: Error) u32 {
    return switch (why) {
        error.Unsupported => types.VDERR_UNSUPPORTED,
        error.NoEngine => types.VDERR_NO_ENGINE,
        error.NoMemory => types.VDERR_NO_MEMORY,
        error.Busy => types.VDERR_BUSY,
    };
}

/// The encoder a chip has: an AMD graphics device's (`_vcn.zig`), the
/// VideoCore firmware's (`_videocore.zig`), or none.
pub fn BackendOf(comptime chip_engine: Engine) type {
    return switch (chip_engine) {
        .vcn => @import("_vcn.zig").Vcn,
        .bcm2711 => @import("_videocore.zig").VideoCore,
        else => None,
    };
}

/// The encoder of the chip the resource is built for.
pub const Backend = BackendOf(engine);

comptime {
    checkShape(Backend);
}

/// The backend's session behind an encoder's handle.
pub fn of(encoder: *types.VideoEncoder) *Backend {
    return @ptrCast(@alignCast(encoder));
}

/// A session's handle, as the caller has it: a pointer to a backend's
/// session.
pub fn handle(session: anytype) *types.VideoEncoder {
    return @ptrCast(session);
}

/// Whether `params` are inside `limits`, which `codecs` gave for its
/// codec: a size inside them and even both ways, a format among them, a
/// frame rate, a way of spending bits and a preset the API has, a bit
/// rate where one is to be kept to, and quantisers of the codec's range
/// - 0 to 51, AV1's qindexes 0 to 255.
pub fn fits(params: *const types.VideoEncParams, limits: *const types.VideoEncLimits) bool {
    const w = params.width;
    const h = params.height;
    if (w < limits.least_width or h < limits.least_height) return false;
    if (w > limits.most_width or h > limits.most_height) return false;
    if (w % 2 != 0 or h % 2 != 0) return false;
    if (params.format >= 32 or limits.formats & (@as(u32, 1) << @intCast(params.format)) == 0) return false;
    if (params.rate_num == 0 or params.rate_den == 0) return false;
    if (params.rate_control > types.VERC_CBR or params.preset > types.VEPRESET_HIGH_QUALITY) return false;
    if (params.rate_control != types.VERC_CQP and params.bit_rate == 0) return false;
    const most_qp: u32 = if (params.codec == types.VDCODEC_AV1) 255 else 51;
    if (params.qp_i > most_qp or params.qp_p > most_qp) return false;
    return true;
}

/// The pictures from one key picture to the next that `params` ask for:
/// `gop`, or two seconds' worth at their frame rate - at least one.
pub fn gopOf(params: *const types.VideoEncParams) u32 {
    if (params.gop != 0) return params.gop;
    const two_seconds = @as(u64, params.rate_num) * 2 / @max(1, params.rate_den);
    return @intCast(@max(1, @min(two_seconds, 0xFFFF)));
}

/// A chip without an encoder: no codecs, and an open refused. Its other
/// calls are never reached - no encoder is ever handed out - but answer
/// as one that failed would.
pub const None = struct {
    vb: *VideoBase,

    pub fn codecs(vb: *VideoBase, codec: u32, limits: ?*types.VideoEncLimits) u32 {
        _ = vb;
        _ = codec;
        _ = limits;
        return 0;
    }

    pub fn open(vb: *VideoBase, params: *const types.VideoEncParams) Error!*None {
        _ = vb;
        _ = params;
        return error.Unsupported;
    }

    pub fn info(n: *None, into: *types.VideoEncInfo) u32 {
        _ = n;
        _ = into;
        return types.VDERR_UNSUPPORTED;
    }

    pub fn feed(n: *None, picture: *const types.VideoEncPicture) u32 {
        _ = n;
        _ = picture;
        return types.VDERR_UNSUPPORTED;
    }

    pub fn receive(n: *None, packet: *types.VideoEncPacket) u32 {
        _ = n;
        _ = packet;
        return types.VDERR_UNSUPPORTED;
    }

    pub fn release(n: *None, packet: *types.VideoEncPacket) void {
        _ = n;
        _ = packet;
    }

    pub fn flush(n: *None) void {
        _ = n;
    }

    pub fn close(n: *None) void {
        _ = n;
    }
};

/// Stops the build where `T` lacks one of a backend's functions, or has
/// it with another type.
fn checkShape(comptime T: type) void {
    const want = .{
        .{ "codecs", fn (*VideoBase, u32, ?*types.VideoEncLimits) u32 },
        .{ "open", fn (*VideoBase, *const types.VideoEncParams) Error!*T },
        .{ "info", fn (*T, *types.VideoEncInfo) u32 },
        .{ "feed", fn (*T, *const types.VideoEncPicture) u32 },
        .{ "receive", fn (*T, *types.VideoEncPacket) u32 },
        .{ "release", fn (*T, *types.VideoEncPacket) void },
        .{ "flush", fn (*T) void },
        .{ "close", fn (*T) void },
    };
    inline for (want) |one| {
        if (!@hasDecl(T, one[0])) @compileError("video.resource: an encoder without " ++ one[0]);
        if (@TypeOf(@field(T, one[0])) != one[1]) @compileError("video.resource: an encoder's " ++ one[0] ++ " has another type");
    }
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;

test "parameters inside the limits, and outside" {
    const limits: types.VideoEncLimits = .{
        .least_width = 128,
        .least_height = 128,
        .most_width = 4096,
        .most_height = 2304,
        .align_width = 16,
        .align_height = 16,
        .formats = 1 << types.VEFMT_NV12 | 1 << types.VEFMT_I420,
    };
    var p: types.VideoEncParams = .{ .width = 1920, .height = 1080 };
    try testing.expect(fits(&p, &limits));
    p.width = 1921;
    try testing.expect(!fits(&p, &limits));
    p.width = 4098;
    try testing.expect(!fits(&p, &limits));
    p = .{ .width = 1920, .height = 1080, .format = types.VEFMT_BGRA32 };
    try testing.expect(!fits(&p, &limits));
    p = .{ .width = 1920, .height = 1080, .rate_control = types.VERC_ABR };
    try testing.expect(!fits(&p, &limits));
    p.bit_rate = 8_000_000;
    try testing.expect(fits(&p, &limits));
    p.rate_den = 0;
    try testing.expect(!fits(&p, &limits));
}

test "the GOP: as asked, or two seconds' worth" {
    try testing.expectEqual(@as(u32, 60), gopOf(&.{ .rate_num = 30, .rate_den = 1 }));
    try testing.expectEqual(@as(u32, 47), gopOf(&.{ .rate_num = 24000, .rate_den = 1001 }));
    try testing.expectEqual(@as(u32, 1), gopOf(&.{ .gop = 1 }));
    try testing.expectEqual(@as(u32, 1), gopOf(&.{ .rate_num = 1, .rate_den = 4 }));
}

test "every chip's encoder has a backend's shape" {
    comptime {
        checkShape(BackendOf(.vcn));
        checkShape(BackendOf(.bcm2711));
        checkShape(None);
    }
}

test "an open's errors as the calls answer them" {
    try testing.expectEqual(types.VDERR_UNSUPPORTED, code(error.Unsupported));
    try testing.expectEqual(types.VDERR_NO_ENGINE, code(error.NoEngine));
    try testing.expectEqual(types.VDERR_NO_MEMORY, code(error.NoMemory));
    try testing.expectEqual(types.VDERR_BUSY, code(error.Busy));
}
