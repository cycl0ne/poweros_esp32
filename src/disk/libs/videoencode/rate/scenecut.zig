// SPDX-License-Identifier: MIT
//! SceneCut: whether a picture starts a new scene, from what the encoder
//! measured of it - so that it is coded as a key picture, a place a
//! player can start at, and the rate control told so.

const sdk = @import("sdk");
const VideoEncodeBase = @import("../videoencode_base.zig").VideoEncodeBase;
const _rate = @import("_rate.zig");

/// Whether a picture starts a new scene.
///
/// SYNOPSIS:
/// ```zig
/// fn SceneCut(base: *VideoEncodeBase, key_complexity: u64, inter_complexity: u64, difference: u64) bool
/// ```
///
/// SINCE: 1.1. LVO -80.
///
/// INPUTS:
/// - `key_complexity` - the picture's brightness measured as a key
///   picture: the SATD of each 16x16 area against its own mean, summed.
/// - `difference` - the SATD of each area against the reference's
///   prediction - the area unmoved, or moved as the encoder has reason
///   to expect -, summed.
/// - `inter_complexity` - of each area the less of the two, summed.
///
/// All three by `VEDIST_SATD4`, without `least_complexity`: the bounds
/// below were found by that measure (PictureCut's).
///
/// RESULT:
/// True where the picture starts a new scene: the encoder codes it as a
/// key picture and tells RatePicture `VERATE_CUT`. False where it is
/// coded as an inter picture, and for a picture with no detail at all
/// (`key_complexity` 0).
///
/// BEHAVIOR:
/// A picture is a cut where its reference predicts it hardly better
/// than its own areas' means do - `inter_complexity` at least 0.985 of
/// `key_complexity` - and where it differs from the reference by more
/// than noise does: `difference` at least twice `key_complexity`. The
/// first says an inter picture would cost about as much as a key
/// picture, so the key picture costs little more and gives a player a
/// place to start. The second keeps a still picture of grain or noise -
/// whose means predict it as well as its reference does, while it lies
/// some 1.4 times its key complexity from the reference - an inter
/// picture.
///
/// Measured on a 1080p film and two 720p clips, each cut came out at
/// 0.988 to 1.0 and 2.5 to 22 times; the busiest pictures that are not
/// cuts at up to 0.982 - those of them at 0.97 or more below 2 times -,
/// and coded as inter pictures they took a third fewer bits than as key
/// pictures.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated or kept.
///
/// NOTES:
/// The interval between key pictures is the encoder's to keep: it asks
/// SceneCut of a picture that is not due to be a key picture anyway,
/// and counts the interval from the last key picture, cut or not.
///
/// BUGS:
/// A picture lit very differently all over from the last - a flash, a
/// fade of a few pictures - may be taken for a cut: the means leave the
/// light out, the reference does not. Measured with flashes put into
/// the 1080p film and a 720p clip: a white picture, with no detail, is
/// no cut; a picture whose every sample is lit half the way to white is
/// one (1.0, 9.7 and 6.7 times); one 60 levels brighter came out at
/// 0.980 and 0.982, 3.5 and 2.9 times, one 30 levels brighter at 0.91
/// and 0.90 - neither a cut. A flash picture taken for a cut is coded as
/// a key picture: that it is a moment of other light and not a new
/// scene shows only in the pictures after it, which an encoder that
/// codes each picture as it comes has not seen.
///
/// The picture after a flash, the old scene back, is a cut too - after
/// the white and the halfway ones and after one of those 60 levels
/// brighter, at 0.995 to 1.0 and 3.4 to 10.4 times - though against the
/// picture before the flash it is none (0.06 to 0.97). It is coded as a
/// key picture all the same: the flash, its only reference, predicts it
/// no better than its own areas do, and coded as an inter picture it
/// took as many bits or more for a picture no better - within 0.1 dB
/// in H.265 and AV1, 0.13 to 0.32 dB worse in H.264 at FASTEST, whose
/// inter pictures code intra macroblocks with fewer modes. The picture
/// before the flash, as a second reference, would predict it.
///
/// SEE ALSO:
/// `PictureCut`, `RatePicture`, `InitRateControl`
///
/// EXAMPLES:
/// ```zig
/// // The sums of the encoder's own measure, by 16x16 areas.
/// const cut = !due and veb.SceneCut(key_complexity, complexity, difference);
/// const kind = if (cut) videoencode.VERATE_CUT else if (due) videoencode.VERATE_KEY else videoencode.VERATE_INTER;
/// const qp = veb.RatePicture(&control, if (cut) key_complexity else complexity, kind, units, rows);
/// ```
pub fn SceneCut(_: *VideoEncodeBase, key_complexity: u64, inter_complexity: u64, difference: u64) bool {
    if (key_complexity == 0) return false;
    const key: f64 = @floatFromInt(key_complexity);
    return @as(f64, @floatFromInt(inter_complexity)) >= _rate.cut_inter_share * key and
        @as(f64, @floatFromInt(difference)) >= _rate.cut_difference * key;
}
