// SPDX-License-Identifier: MIT
//! ogg.container: a container module in LIBS:codecs/ - Ogg Opus files
//! written, opened by media.library for a writer.
//!
//! The ROM tag is ogg/ogg_init.zig, the kind's code ogg/writer.zig, the
//! base, init, Expunge and jump table every module shares
//! mcontainer_module.zig.

const sdk = @import("sdk");
const ExecBase = sdk.interface.exec.ExecBase;
const ogg_init = @import("ogg/ogg_init.zig");

comptime {
    _ = &ogg_init.ogg_container_tag;
}

/// A module is not a command.
export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    sdk.exec.kprintf(sys, "%s is a container module, not a command\n", .{ogg_init.LIBRARY_NAME});
    return 20; // RETURN_FAIL, without opening dos.library to say it
}

/// The "$VER:" string, which `Version <file>` looks for.
export const version_tag: [ogg_init.LIBRARY_VERSION_STRING.len:0]u8 linksection(".version") = ogg_init.LIBRARY_VERSION_STRING.*;
