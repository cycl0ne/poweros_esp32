// SPDX-License-Identifier: MPL-2.0
//! video.resource's base: the chip's decoder - where it is, whether it
//! runs, the firmware's code buffer, an AMD graphics device's decoder and
//! its ring, or the BCM2711's H.265 block - the lock its commands are
//! given under, the decoders open on it, by their instance number, and
//! whether the VideoCore's firmware encodes.

const sdk = @import("sdk");
const exec = sdk.exec;
const ExecBase = sdk.interface.exec.ExecBase;
const vcn = @import("codec/_vcn.zig");
const bcm2711 = @import("codec/_bcm2711.zig");

/// How many decoders may be open at once.
pub const max_decoders = 8;

/// Where the chip's decoder is: asleep until the first decoder is
/// opened, then running - or dead, when it would not wake or its firmware
/// would not start.
pub const STATE_ASLEEP: u32 = 0;
pub const STATE_RUNNING: u32 = 1;
pub const STATE_DEAD: u32 = 2;

pub const VideoBase = extern struct {
    lib: exec.Library,
    sys_base: *ExecBase,
    /// The decoder's commands, one caller at a time: held for each call
    /// that gives the chip one, and while it waits for the chip's answer.
    lock: exec.SignalSemaphore,
    /// The WAVE511, or the BCM2711's H.265 block: its registers (0: the
    /// board has none), its interrupt, its state (STATE_*) and the codecs
    /// it takes (VDCODEC_*).
    vpu: usize,
    vpu_irq: u32,
    state: u32,
    codecs: u32,
    /// The firmware's version, as it said once started.
    firmware: u32,
    /// The firmware's code and temp buffer, on a 1 MiB boundary in the
    /// block allocated for it; kept while the chip runs.
    code_block: ?*anyopaque,
    code_block_size: u32,
    code: u32,
    /// The open decoders by their instance number: what the interrupt
    /// server tells. Changed under Disable.
    decoders: [max_decoders]?*anyopaque,
    /// The server on the decoder's interrupt, and whether it is hooked up.
    server: exec.Interrupt,
    hooked: bool,
    /// An AMD graphics device's decoder, where that is the machine's:
    /// where it is, its firmware's pieces and its ring.
    vcn: vcn.State,
    /// The BCM2711's H.265 block, where that is the chip's: its
    /// firmware's mailbox, its clock, and the phases' ends its interrupt
    /// server took.
    hevc: bcm2711.State,
    /// Whether the board lists the VideoCore firmware's queue, through
    /// which its H.264 encoder is reached (`encoder/_videocore.zig`).
    firmware_encoder: bool,
};
