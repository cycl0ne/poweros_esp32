// SPDX-License-Identifier: MIT
//! videoencode.library's ROM tag, its init and its Expunge. Open and
//! Close are exec's standard ones: every opener shares the one base.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const videoencode = sdk.videoencode;
const ExecBase = sdk.interface.exec.ExecBase;
const _base = @import("videoencode_base.zig");
const VideoEncodeBase = _base.VideoEncodeBase;
const videoencode_lvo = @import("videoencode_lvo.zig");

pub const LIBRARY_NAME = videoencode.VIDEOENCODENAME;
pub const LIBRARY_VERSION = 1;
// 0: a block's distortion, lambda and the step of a QP, rate control,
//    the motion search and CABAC's bin costs - what h264.vcodec,
//    hevc.vcodec and av1.vcodec encode with.
// 1: SceneCut and PictureCut, whether a picture starts a new scene;
//    RatePicture's VERATE_CUT, after which the inter pictures start
//    afresh.
// 2: RateAgain, a new scene's first inter picture coded again at its
//    own quantiser where it took more than twice what was expected.
// 3: InitCutMeasure, MeasureCut and KeepCutPicture, PictureCut asked of
//    each picture's brightness reduced to some 480 samples across.
// 4: RateElapsed and VERATEF_TIMES: pictures that come at times of their
//    own - a screen recorded only when it changed - budgeted by the time
//    since the one before, the buffer filled by the time.
pub const LIBRARY_REVISION = 4;
const BUILD_DATE = "12.12.2026";
pub const LIBRARY_VERSION_STRING =
    "\x00$VER: " ++ LIBRARY_NAME ++ " " ++
    std.fmt.comptimePrint("{d}.{d}", .{ LIBRARY_VERSION, LIBRARY_REVISION }) ++
    " (" ++ BUILD_DATE ++ ")\r\n";

/// The base filled in.
fn init(lib: *exec.Library, seg_list: ?*anyopaque, sys_base: *ExecBase) callconv(.c) ?*exec.Library {
    const base = _base.videoEncodeBase(lib);
    const header = lib.*;
    base.* = .{ .lib = header, .sys_base = sys_base, .seg_list = seg_list };
    lib.revision = LIBRARY_REVISION;
    return lib;
}

/// The library goes when nobody has it open: the base freed, and the
/// file it was loaded from handed back.
fn expunge(lib: *exec.Library) callconv(.c) ?*anyopaque {
    if (lib.open_cnt != 0) {
        lib.flags |= exec.LIBF_DELEXP;
        return null;
    }
    const base = _base.videoEncodeBase(lib);
    const sys = base.sys_base.?;
    const seg_list = base.seg_list;
    sys.DetachLibrary(lib);
    const start: *anyopaque = @ptrFromInt(@intFromPtr(lib) - lib.neg_size);
    sys.FreeMem(start, @as(usize, lib.neg_size) + lib.pos_size);
    return seg_list;
}

pub const expungeVector = expunge;

const init_table = exec.InitTable{
    .data_size = @sizeOf(VideoEncodeBase),
    .vectors = &videoencode_lvo.vectors,
    .vector_count = videoencode_lvo.vectors.len,
    .init = &init,
};

/// AUTOINIT: the library is in LIBS:, and is made when it is first
/// opened - ramlib loads the file and hands this tag to InitResident. In
/// `.resident`, which program.ld KEEPs.
pub export const videoencode_library_tag: exec.Resident linksection(".resident") = .{
    .match_tag = &videoencode_library_tag,
    .flags = exec.RTF_AUTOINIT,
    .version = LIBRARY_VERSION,
    .type = .library,
    .pri = 0,
    .name = LIBRARY_NAME,
    .id_string = LIBRARY_VERSION_STRING[1..], // past the NUL: a C string
    .init = &init_table,
};
