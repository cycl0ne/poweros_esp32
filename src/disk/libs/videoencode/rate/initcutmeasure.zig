// SPDX-License-Identifier: MIT
//! InitCutMeasure: a cut measure set up for pictures of one size - how
//! far each is reduced, and the bytes its two reduced pictures take.

const sdk = @import("sdk");
const ve = sdk.videoencode;
const VideoEncodeBase = @import("../videoencode_base.zig").VideoEncodeBase;
const _rate = @import("_rate.zig");

/// A cut measure set up for pictures `width` x `height`.
///
/// SYNOPSIS:
/// ```zig
/// fn InitCutMeasure(base: *VideoEncodeBase, measure: *VeCutMeasure, width: u32, height: u32) usize
/// ```
///
/// SINCE: 1.3. LVO -92.
///
/// INPUTS:
/// - `measure` - the caller's; set up whole.
/// - `width`, `height` - the pictures' brightness, in samples.
///
/// RESULT:
/// The bytes of the two reduced pictures, for the caller to allocate and
/// set `measure.planes` to; 0 where a reduced picture holds no 16x16
/// area - `planes` then stays null, and no cut is measured.
///
/// BEHAVIOR:
/// A picture is reduced by the largest square, 2, 4, 8 or 16 samples
/// across, that leaves it at least `VECUT_WIDTH` samples wide: 1080p and
/// 4K to 480 x 270, 720p to 640 x 360; a picture under 960 samples wide
/// is measured whole. PictureCut's 16x16 areas then span a thirtieth to
/// a sixtieth of the picture's width, whatever its size. Nothing is
/// kept yet: the first picture `MeasureCut` is given has no reference.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes.
/// - Locks: none needed: the measure is the caller's.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated: the memory `planes` points to is the caller's,
/// and freed by the caller once the measure is done with.
///
/// NOTES:
/// None.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `MeasureCut`, `KeepCutPicture`, `PictureCut`
///
/// EXAMPLES:
/// ```zig
/// const bytes = veb.InitCutMeasure(&enc.cuts, width, height);
/// if (bytes != 0) enc.cuts.planes = @ptrCast(sys.AllocVec(bytes, exec.MEMF_ANY) orelse return error.NoMemory);
/// ```
pub fn InitCutMeasure(_: *VideoEncodeBase, measure: *ve.VeCutMeasure, width: u32, height: u32) usize {
    var shift: u5 = 0;
    while (shift < _rate.cut_most_shift and (width >> (shift + 1)) >= ve.VECUT_WIDTH) shift += 1;
    const reduced_width = width >> shift;
    const reduced_height = height >> shift;
    measure.* = .{ .shift = shift, .width = reduced_width, .height = reduced_height, .planes = null, .current = 0, .kept = false };
    if (reduced_width < 16 or reduced_height < 16) return 0;
    return 2 * @as(usize, reduced_width) * reduced_height;
}
