// SPDX-License-Identifier: MIT
//! RateRow: the QP of a picture's next row, from the bits its rows so far
//! took against what the picture was expected to take.

const sdk = @import("sdk");
const ve = sdk.videoencode;
const VideoEncodeBase = @import("../videoencode_base.zig").VideoEncodeBase;

/// Chooses the quantiser of the next row of a picture being coded.
///
/// SYNOPSIS:
/// ```zig
/// fn RateRow(base: *VideoEncodeBase, control: *VeRateControl, complexity_done: u64, bits: u64, done: u32) i32
/// ```
///
/// SINCE: 1.0. LVO -48.
///
/// INPUTS:
/// - `control` - after RatePicture for the picture.
/// - `complexity_done` - the complexity of the rows done, as RatePicture's
///   `complexity` counts it.
/// - `bits` - the bits the rows done took.
/// - `done` - how many rows are done.
///
/// RESULT:
/// The next row's quantiser, also in `control.row_quantiser`.
///
/// BEHAVIOR:
/// Under a constant quantiser, without `VERATEF_ROWS`, or before any row
/// is done, it stays the picture's. Otherwise the bits so far are held
/// against the picture's expected bits in proportion to the complexity
/// of its rows so far - unless they are under a tenth of it, too little
/// to tell by: the rest of the picture is coded a QP coarser when it is
/// on its way to a quarter more, two when past what the buffer holds,
/// a QP finer when to a quarter less - within three QPs finer and six
/// coarser than the picture's, and `settings.least` and `settings.most`.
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
/// The steps are whole QPs: it serves `VERATE_QP`.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `RatePicture`, `RateCoded`
///
/// EXAMPLES:
/// ```zig
/// row_qp = veb.RateRow(&enc.control, complexity_done, bits_so_far, row);
/// ```
pub fn RateRow(_: *VideoEncodeBase, control: *ve.VeRateControl, complexity_done: u64, bits: u64, done: u32) i32 {
    const settings = &control.settings;
    if (settings.mode == ve.VERATE_CONSTANT or settings.flags & ve.VERATEF_ROWS == 0 or done == 0) return control.row_quantiser;
    const least_complexity = settings.least_complexity;
    const units_done = @as(f64, @floatFromInt(done)) * @as(f64, @floatFromInt(control.units)) / @as(f64, @floatFromInt(control.rows));
    const share = (@as(f64, @floatFromInt(complexity_done)) + least_complexity * units_done) / control.complexity;
    // Too little of the picture to tell by.
    if (share < 0.1) return control.row_quantiser;
    const projected = @as(f64, @floatFromInt(bits)) / @min(1.0, share);
    const most_bits = control.fill - 0.05 * settings.buffer;
    var quantiser = control.row_quantiser;
    if (projected > most_bits) {
        quantiser += 2;
    } else if (projected > control.expected * 1.25) {
        quantiser += 1;
    } else if (projected < control.expected * 0.75) {
        quantiser -= 1;
    }
    const lowest = @max(settings.least, control.quantiser - 3);
    const highest = if (projected > most_bits) settings.most else @min(settings.most, control.quantiser + 6);
    control.row_quantiser = @max(lowest, @min(highest, quantiser));
    return control.row_quantiser;
}
