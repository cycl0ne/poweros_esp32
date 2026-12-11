// SPDX-License-Identifier: MIT
//! What the library's host tests share: exec with videoencode.library
//! made from its ROM tag and opened, and closed and expunged again with
//! nothing left behind; and random samples.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const ve = sdk.videoencode;
const host_rom = @import("host_rom");
const kexec = host_rom.exec;
const host = @import("../host.zig");
pub const VideoEncodeBase = sdk.interface.videoencode.VideoEncodeBase;

const testing = std.testing;

pub const Rig = struct {
    library: *exec.Library = undefined,
    veb: *VideoEncodeBase = undefined,

    pub fn init(rig: *Rig) !void {
        try kexec.setUp();
        const made = kexec.InitResident(kexec.SysBase, host.videoencode_library_tag, null) orelse return error.NoLibrary;
        rig.library = @ptrCast(@alignCast(made));
        rig.veb = @ptrCast(kexec.SysBase.iface().OpenLibrary(ve.VIDEOENCODENAME, 1) orelse return error.NoBase);
    }

    /// The library closed and expunged, and nothing left behind.
    pub fn deinit(rig: *Rig) !void {
        const sys = kexec.SysBase.iface();
        sys.CloseLibrary(rig.veb.lib());
        _ = sys.RemLibrary(rig.library);
        try testing.expect(kexec.FindName(kexec.SysBase, &kexec.SysBase.lib_list, ve.VIDEOENCODENAME) == null);
        try kexec.expectNoLeaks();
        kexec.deinit();
    }
};

/// A generator of the same random numbers on every run.
pub const Random = struct {
    seed: u32,

    pub fn next(random: *Random) u32 {
        random.seed = random.seed *% 1664525 +% 1013904223;
        return random.seed;
    }

    pub fn byte(random: *Random) u8 {
        return @truncate(random.next() >> 24);
    }

    /// A number from `least` to `most`, both included.
    pub fn within(random: *Random, least: i32, most: i32) i32 {
        const span: u32 = @intCast(most - least + 1);
        return least + @as(i32, @intCast((random.next() >> 8) % span));
    }
};
