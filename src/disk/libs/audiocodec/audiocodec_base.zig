// SPDX-License-Identifier: MIT
//! audiocodec.library's base: exec's Library header, what it was loaded
//! from, and the libraries it works through - dos.library for files,
//! utility.library for tags, compression.library for an Ogg page's CRC.
//! There is one base, shared by every opener;
//! a stream is its opener's own.

const sdk = @import("sdk");
const exec = sdk.exec;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const CompressionBase = sdk.interface.compression.CompressionBase;

pub const AudioCodecBase = extern struct {
    lib: exec.Library,
    sys_base: *ExecBase,
    /// What LoadSeg made, handed back at the expunge.
    seg_list: ?*anyopaque = null,
    dos_base: *DosBase,
    utility_base: *UtilityBase,
    /// compression.library 1.3 or later, which checks an Ogg page's CRC
    /// (Crc32Ogg); null where the disk has none.
    compression_base: ?*CompressionBase = null,
    /// The sound modules found in LIBS:codecs/ (modules/_modules.zig's
    /// Table), read when a stream is first opened, and the table the next
    /// reading is built in; both under `modules_lock`.
    modules: ?*anyopaque = null,
    scratch: ?*anyopaque = null,
    modules_lock: exec.SignalSemaphore = .{},
};

pub fn audioCodecBase(lib: *exec.Library) *AudioCodecBase {
    return @fieldParentPtr("lib", lib);
}

/// The library as its own calls see it: a call that uses another of its
/// calls makes it through the jump table, like anyone's.
pub fn interface(base: *AudioCodecBase) *sdk.interface.audiocodec.AudioCodecBase {
    return @ptrCast(base);
}
