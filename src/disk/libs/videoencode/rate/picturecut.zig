// SPDX-License-Identifier: MIT
//! PictureCut: whether a picture starts a new scene after its reference,
//! the figures SceneCut weighs measured here from the two pictures'
//! brightness - for an encoder whose own measure of a picture is another.

const sdk = @import("sdk");
const ve = sdk.videoencode;
const base_file = @import("../videoencode_base.zig");
const VideoEncodeBase = base_file.VideoEncodeBase;

/// Whether a picture starts a new scene after the picture before it.
///
/// SYNOPSIS:
/// ```zig
/// fn PictureCut(base: *VideoEncodeBase, source: [*]const u8, source_stride: usize, reference: [*]const u8, reference_stride: usize, width: u32, height: u32) bool
/// ```
///
/// SINCE: 1.1. LVO -84.
///
/// INPUTS:
/// - `source`, `source_stride` - the picture's brightness, a sample a
///   byte, rows `source_stride` bytes apart.
/// - `reference`, `reference_stride` - the brightness of the picture it
///   would be predicted from, as the encoder reconstructed it.
/// - `width`, `height` - the samples of both to weigh.
///
/// RESULT:
/// SceneCut's answer: true where the picture is to be coded as a key
/// picture, the rate control told `VERATE_CUT`.
///
/// BEHAVIOR:
/// Each 16x16 area wholly inside `width` x `height` is measured by
/// `VEDIST_SATD4` against its own mean - its key complexity - and
/// against the same area of `reference` - its difference -, the less of
/// the two its inter complexity; the sums go to SceneCut. An area cut
/// by the right or the bottom edge is left out.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no: it measures a whole picture.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated or kept; both pictures are only read.
///
/// NOTES:
/// It costs two 16x16 SATDs an area, some sixteen thousand on a 1080p
/// picture, and runs on the caller's core: on one core of a Ryzen 9
/// 9950X 0.63 ms a 720p picture and 1.4 ms a 1080p one, a quarter of a
/// percent of a picture's encode in H.265 at `VENC_PRESET_FASTEST` or
/// less, a tenth of one in AV1. An encoder that measures its pictures
/// this way already - by 16x16 areas and `VEDIST_SATD4` - hands its own
/// sums to SceneCut instead.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `SceneCut`, `MeasureCut`, `BlockDistortion`, `RatePicture`
///
/// EXAMPLES:
/// ```zig
/// const due = since_key >= gop;
/// const cut = !due and veb.PictureCut(source.planes[0], source.stride[0], reference.planes[0], reference.stride[0], width, height);
/// const kind = if (cut) videoencode.VERATE_CUT else if (due) videoencode.VERATE_KEY else videoencode.VERATE_INTER;
/// ```
pub fn PictureCut(base: *VideoEncodeBase, source: [*]const u8, source_stride: usize, reference: [*]const u8, reference_stride: usize, width: u32, height: u32) bool {
    const veb = base_file.interface(base);
    var key: u64 = 0;
    var inter: u64 = 0;
    var difference: u64 = 0;
    var y: usize = 0;
    while (y + 16 <= height) : (y += 16) {
        var x: usize = 0;
        while (x + 16 <= width) : (x += 16) {
            const area = source + y * source_stride + x;
            var sum: u32 = 0;
            for (0..16) |row| {
                for (area[row * source_stride ..][0..16]) |sample| sum += sample;
            }
            const flat: [16 * 16]u8 = @splat(@intCast((sum + 128) >> 8));
            const own = veb.BlockDistortion(ve.VEDIST_SATD4, area, source_stride, &flat, 16, 16, 16);
            const predicted = veb.BlockDistortion(ve.VEDIST_SATD4, area, source_stride, reference + y * reference_stride + x, reference_stride, 16, 16);
            key += own;
            inter += @min(own, predicted);
            difference += predicted;
        }
    }
    return veb.SceneCut(key, inter, difference);
}
