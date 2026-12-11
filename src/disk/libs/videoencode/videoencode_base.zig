// SPDX-License-Identifier: MIT
//! videoencode.library's base, shared by every opener: exec's Library
//! header and what the library was loaded from. The calls keep nothing
//! between them - each works in the caller's memory - so there is
//! nothing else.

const sdk = @import("sdk");
const exec = sdk.exec;
const ExecBase = sdk.interface.exec.ExecBase;

pub const VideoEncodeBase = extern struct {
    lib: exec.Library,
    sys_base: ?*ExecBase,
    /// What LoadSeg made, handed back at the expunge.
    seg_list: ?*anyopaque = null,
};

pub fn videoEncodeBase(lib: *exec.Library) *VideoEncodeBase {
    return @fieldParentPtr("lib", lib);
}

/// The library as its own calls see it: its calls through its jump
/// table.
pub fn interface(base: *VideoEncodeBase) *sdk.interface.videoencode.VideoEncodeBase {
    return @ptrCast(base);
}
