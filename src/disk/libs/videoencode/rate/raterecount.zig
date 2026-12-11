// SPDX-License-Identifier: MIT
//! RateRecount: the bits of a picture just coded set right, where what
//! was written around it came out other than RateCoded was told.

const sdk = @import("sdk");
const ve = sdk.videoencode;
const VideoEncodeBase = @import("../videoencode_base.zig").VideoEncodeBase;

/// Counts bits a picture took beyond what RateCoded was told.
///
/// SYNOPSIS:
/// ```zig
/// fn RateRecount(base: *VideoEncodeBase, control: *VeRateControl, extra: f64) void
/// ```
///
/// SINCE: 1.0. LVO -64.
///
/// INPUTS:
/// - `control` - after RateCoded for the picture.
/// - `extra` - the bits it took beyond those told; fewer where negative.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// The bits are spent, and out of the buffer: its least is kept, and it
/// holds no more than its size. The model is not taught again.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes.
/// - Locks: none needed: the control is the caller's.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated or kept.
///
/// NOTES:
/// For an encoder that learns what its headers and containers took only
/// once they are written. Under a constant quantiser nothing changes.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `RateCoded`
///
/// EXAMPLES:
/// ```zig
/// veb.RateRecount(&enc.control, @as(f64, @floatFromInt(around)) - guessed);
/// ```
pub fn RateRecount(_: *VideoEncodeBase, control: *ve.VeRateControl, extra: f64) void {
    if (control.settings.mode == ve.VERATE_CONSTANT) return;
    control.spent += extra;
    control.fill -= extra;
    control.least_fill = @min(control.least_fill, control.fill);
    control.fill = @min(control.fill, control.settings.buffer);
}
