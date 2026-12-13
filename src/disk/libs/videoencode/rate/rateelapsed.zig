// SPDX-License-Identifier: MIT
//! RateElapsed: the time from one picture to the next, where each comes
//! at a time of its own - the bits it brought into the buffer, and the
//! next picture's budget.

const sdk = @import("sdk");
const ve = sdk.videoencode;
const VideoEncodeBase = @import("../videoencode_base.zig").VideoEncodeBase;

/// Tells the control how long after the picture before the next one
/// comes, and whether a key picture is due by the time.
///
/// SYNOPSIS:
/// ```zig
/// fn RateElapsed(base: *VideoEncodeBase, control: *VeRateControl, seconds: f64) bool
/// ```
///
/// SINCE: 1.4. LVO -104.
///
/// INPUTS:
/// - `control` - from InitRateControl, with `VERATEF_TIMES`.
/// - `seconds` - from the picture before to the one about to be planned
///   (RatePicture), each at the time it is shown; below 0 taken as 0.
///
/// RESULT:
/// True where `gop` pictures' time at `rate` has passed since the last
/// key picture was planned - half a picture's time sooner, for times
/// rounded to the microsecond -: the picture is to be a key picture.
/// False without `VERATEF_TIMES`.
///
/// BEHAVIOR:
/// Under an average bit rate the buffer takes the bits the bit rate
/// brought in that time, as a decoder's buffer fills while it waits, up
/// to its size; bits it has no room for are not owed - the spending the
/// control makes up over two seconds counts only what the buffer held,
/// so a desktop still for a minute is not made up for by the pictures
/// after it.
///
/// RatePicture plans the next picture as if the pictures went on at
/// `rate`, since what follows a pause is not known: motion that goes on
/// after it would otherwise start from a quantiser the pictures after it
/// climb back from only slowly, overshooting the rate. A picture after a
/// pause - more than a picture's time at the rate - may then be finer
/// than that plan, by as much as an inter picture's quantiser moves from
/// the last (three QPs), where the bits its time brought and the buffer
/// allow (`picture_bits`, the time's bits or a picture's at the rate,
/// whichever is more). A picture that comes sooner than a picture's time
/// at the rate is planned as one at the rate; the buffer bounds it.
///
/// The time since the last key picture is counted under a constant
/// quantiser too; RatePicture of a key picture or a cut starts it again.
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
/// It is called before every picture but the first, which is planned
/// with a picture's bits at the rate and a buffer nine tenths full. A
/// stream whose pictures come at most `rate` a second has its key
/// pictures `gop` pictures' time apart at most this way, however few
/// came between - and where they come at the rate, as many pictures
/// apart as counted.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `InitRateControl`, `RatePicture`, `RateCoded`
///
/// EXAMPLES:
/// ```zig
/// var key = !enc.coded_any or enc.since_key >= enc.gop;
/// if (enc.coded_any and veb.RateElapsed(&enc.control, @as(f64, @floatFromInt(time - enc.last_time)) / 1e6)) key = true;
/// const qp = veb.RatePicture(&enc.control, complexity, if (key) ve.VERATE_KEY else ve.VERATE_INTER, mbs, mb_rows);
/// ```
pub fn RateElapsed(_: *VideoEncodeBase, control: *ve.VeRateControl, seconds: f64) bool {
    const settings = &control.settings;
    if (settings.flags & ve.VERATEF_TIMES == 0) return false;
    const elapsed = @max(0, seconds);
    control.since_key += elapsed;
    if (settings.mode != ve.VERATE_CONSTANT) {
        const arrived = settings.bit_rate * elapsed;
        control.picture_bits = @max(arrived, settings.bit_rate / settings.rate);
        control.fill += arrived;
        control.most_fill = @max(control.most_fill, control.fill);
        // Bits stop coming while the buffer is full, and are not owed.
        const spilled = @max(0, control.fill - settings.buffer);
        control.fill -= spilled;
        control.wanted += arrived - spilled;
    }
    return control.since_key * settings.rate + 0.5 >= @as(f64, @floatFromInt(@max(1, settings.gop)));
}
