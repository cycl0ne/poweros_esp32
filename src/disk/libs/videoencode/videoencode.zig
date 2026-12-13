// SPDX-License-Identifier: MIT
//! videoencode.library: what a video encoder weighs its choices with,
//! whatever the codec - a block's distortion against a prediction, the
//! lambda that turns bits into distortion and the quantiser's step of a
//! QP, the rate control that chooses each picture's quantiser for a bit
//! rate, where the scene changes, the motion search, and what a CABAC
//! bin costs. It lives in LIBS:; h264.vcodec, hevc.vcodec and av1.vcodec
//! open it to encode, chip.vcodec to find where the scene changes.
//!
//! Every call works in the caller's memory and keeps nothing: a rate
//! control's state is a `VeRateControl` the caller holds, a cut
//! measure's a `VeCutMeasure`, a motion search's description a
//! `VeMotionSearch`. The codec's own parts - its
//! interpolation, its syntax's bits - come in as tables or through
//! hooks.
//!
//! The jump table is videoencode_lvo.zig, the ROM tag, init and expunge
//! videoencode_init.zig, the base videoencode_base.zig. Each call is a
//! file under its area: `distortion/`, `lambda/`, `rate/`, `motion/` and
//! `cabac/`. host.zig makes the library on the host without exec, for
//! the codecs' tests and tools.

const sdk = @import("sdk");
const ExecBase = sdk.interface.exec.ExecBase;
const videoencode_init = @import("videoencode_init.zig");

comptime {
    _ = &videoencode_init.videoencode_library_tag;
}

/// A library is not a command. Whoever runs this file gets nothing done
/// and a return code that says so.
export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    sdk.exec.kprintf(sys, "%s is a library, not a command\n", .{videoencode_init.LIBRARY_NAME});
    return 20; // RETURN_FAIL, without opening dos.library to say it
}

/// The "$VER:" string, which `Version <file>` looks for.
export const version_tag: [videoencode_init.LIBRARY_VERSION_STRING.len:0]u8 linksection(".version") = videoencode_init.LIBRARY_VERSION_STRING.*;
