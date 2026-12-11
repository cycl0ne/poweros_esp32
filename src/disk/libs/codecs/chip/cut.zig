// SPDX-License-Identifier: MIT
//! Where the scene changes in a film coded on the chip:
//! videoencode.library's cut measure (`VeCutMeasure`) of the encoder's
//! pictures, each one's brightness reduced to some 480 samples across
//! and kept for the next, PictureCut asked of the two (`MeasureCut`) -
//! so the encoder codes a cut as a key picture, as hevc.vcodec and
//! av1.vcodec do.
//!
//! **The reference** is the picture fed before, as it was given: the
//! chip's reconstruction stays on the chip. A picture is kept as the
//! next one's reference only once the chip took it (`keep`), so a
//! picture fed again after VCERR_FULL is measured against the same one.

const sdk = @import("sdk");
const exec = sdk.exec;
const ve = sdk.videoencode;
const ExecBase = sdk.interface.exec.ExecBase;
const VideoEncodeBase = sdk.interface.videoencode.VideoEncodeBase;

/// The measure of one encoder's pictures, in its own block.
pub const Cuts = struct {
    /// videoencode.library; null where no cut is looked for - without
    /// the library, or for a picture too small to measure.
    veb: ?*VideoEncodeBase = null,
    measure: ve.VeCutMeasure = .{},
    /// The measure's two reduced pictures.
    planes: ?*anyopaque = null,
};

/// The measure begun for pictures of `width` x `height` with
/// videoencode.library `veb`, its two reduced pictures allocated: false
/// without the memory. A picture whose reduced size holds no 16x16 area
/// has no cut looked for, and nothing is allocated.
pub fn begin(cuts: *Cuts, sys: *ExecBase, veb: *VideoEncodeBase, width: u32, height: u32) bool {
    cuts.* = .{};
    const bytes = veb.InitCutMeasure(&cuts.measure, width, height);
    if (bytes == 0) return true;
    const memory = sys.AllocVec(bytes, exec.MEMF_ANY) orelse return false;
    cuts.measure.planes = @ptrCast(memory);
    cuts.planes = memory;
    cuts.veb = veb;
    return true;
}

/// The reduced pictures freed.
pub fn end(cuts: *Cuts, sys: *ExecBase) void {
    sys.FreeVec(cuts.planes);
    cuts.* = .{};
}

/// The picture whose brightness is at `luma`, rows `pitch` bytes apart,
/// reduced; where `ask` and there is a reference, whether it starts a
/// new scene after it (MeasureCut). False where no cut is looked for.
/// The picture becomes the reference only by `keep`.
pub fn next(cuts: *Cuts, luma: [*]const u8, pitch: usize, ask: bool) bool {
    const veb = cuts.veb orelse return false;
    return veb.MeasureCut(&cuts.measure, luma, pitch, ask);
}

/// The picture `next` reduced last made the reference of the next one.
pub fn keep(cuts: *Cuts) void {
    const veb = cuts.veb orelse return;
    veb.KeepCutPicture(&cuts.measure);
}
