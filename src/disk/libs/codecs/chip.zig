// SPDX-License-Identifier: MIT
//! chip.vcodec: a codec module in LIBS:codecs/ - H.264, H.265, VP9 and
//! AV1 decoded by the board's chip, and H.264, H.265 and AV1 encoded by
//! it, through video.resource. On a board without one, or whose chip has
//! not the codec, it opens no decoder or encoder (VCERR_NOCODEC), and
//! videocodec.library tries the next module - for encoding h264.vcodec,
//! hevc.vcodec or av1.vcodec, in software.
//!
//! The ROM tag and the jump table's calls are chip/chip_init.zig, the
//! decoder chip/_chip.zig (the container's packets turned into Annex B by
//! chip/annexb.zig), the encoder chip/_encode.zig (where the scene
//! changes found by chip/cut.zig), the base, init, Expunge and jump
//! table every module shares module.zig.

const sdk = @import("sdk");
const ExecBase = sdk.interface.exec.ExecBase;
const chip_init = @import("chip/chip_init.zig");

comptime {
    _ = &chip_init.chip_vcodec_tag;
}

/// A module is not a command.
export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    sdk.exec.kprintf(sys, "%s is a codec module, not a command\n", .{chip_init.LIBRARY_NAME});
    return 20; // RETURN_FAIL, without opening dos.library to say it
}

/// The "$VER:" string, which `Version <file>` looks for.
export const version_tag: [chip_init.LIBRARY_VERSION_STRING.len:0]u8 linksection(".version") = chip_init.LIBRARY_VERSION_STRING.*;
