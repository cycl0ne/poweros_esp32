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
/// light out, the reference does not. The made-up pictures of the tests,
/// 24 levels of 255 brighter than the last, came out at 1.0 and 1.7
/// times; at 4 levels brighter at 0.57 and 0.57.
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
