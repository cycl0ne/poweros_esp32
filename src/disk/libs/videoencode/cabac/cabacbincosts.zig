// SPDX-License-Identifier: MIT
//! CabacBinCosts: what a CABAC bin costs, by its context's state and
//! whether it is the most probable symbol - the table an encoder's
//! estimate of a choice's bits adds up.

const sdk = @import("sdk");
const ve = sdk.videoencode;
const VideoEncodeBase = @import("../videoencode_base.zig").VideoEncodeBase;
const _cabac = @import("_cabac.zig");

/// Fills a table of the bits a bin costs in each of a context's states.
///
/// SYNOPSIS:
/// ```zig
/// fn CabacBinCosts(base: *VideoEncodeBase, model: u32, one_bit: u32, costs: *[128]u32) void
/// ```
///
/// SINCE: 1.0. LVO -76.
///
/// INPUTS:
/// - `model` - `VECABAC_RANGE` or `VECABAC_IDEAL`: where a state's
///   probability comes from.
/// - `one_bit` - the table's units to a bit: 256 for 1/256 of a bit.
/// - `costs` - the table to fill.
///
/// RESULT:
/// `costs[context ^ bin]`, for a context's byte - its state times two
/// plus its most probable symbol - and a bin's value: an even index is
/// the most probable symbol's cost in its state, the odd one after it
/// the least probable's. A model not listed leaves the table as it was.
///
/// BEHAVIOR:
/// A bin's cost is -log2 of its symbol's probability, times `one_bit`,
/// rounded. Under `VECABAC_RANGE` the least probable symbol's probability
/// in a state is the mean, over the four quarters of the coder's range,
/// of its range (rangeTabLPS) against the quarter's middle (288 + 64 *
/// quarter). Under `VECABAC_IDEAL` it is the probability the state
/// machine was made from: 0.5 * a^state, a = (0.01875 / 0.5)^(1/63).
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// The table is the caller's; nothing is kept.
///
/// NOTES:
/// Made once, when an encoder is made: 64 states' logarithms.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `QpLambda`
///
/// EXAMPLES:
/// ```zig
/// var costs: [128]u32 = undefined;
/// veb.CabacBinCosts(videoencode.VECABAC_IDEAL, 1 << 15, &costs);
/// bits += costs[ctx[index] ^ bin];
/// ```
pub fn CabacBinCosts(_: *VideoEncodeBase, model: u32, one_bit: u32, costs: *[128]u32) void {
    const unit: f64 = @floatFromInt(one_bit);
    switch (model) {
        ve.VECABAC_RANGE => for (0..64) |state| {
            var least: f64 = 0;
            for (0..4) |quarter| {
                const lps: f64 = @floatFromInt(_cabac.range_lps[state][quarter]);
                least += lps / (288.0 + 64.0 * @as(f64, @floatFromInt(quarter)));
            }
            least /= 4;
            costs[2 * state] = @intFromFloat(@round(-@log2(1.0 - least) * unit));
            costs[2 * state + 1] = @intFromFloat(@round(-@log2(least) * unit));
        },
        ve.VECABAC_IDEAL => {
            const alpha: f64 = @exp2(@log2(0.01875 / 0.5) / 63.0);
            var p_lps: f64 = 0.5;
            for (0..64) |state| {
                costs[2 * state] = @intFromFloat(@round(-@log2(1.0 - p_lps) * unit));
                costs[2 * state + 1] = @intFromFloat(@round(-@log2(p_lps) * unit));
                p_lps *= alpha;
            }
        },
        else => {},
    }
}
