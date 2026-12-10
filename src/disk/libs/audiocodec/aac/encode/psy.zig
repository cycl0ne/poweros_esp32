// SPDX-License-Identifier: MIT
//! The encoder's psychoacoustic model: for each scale factor band of a
//! frame, its energy and the noise it may carry unheard.
//!
//! It works on the spectrum the frame is coded from, band by band, rather
//! than on a transform of its own: the bands are the ones the noise is
//! shaped in, and a model of their energies costs no second transform.
//!
//! **A band's own threshold** is its energy less a signal-to-noise ratio
//! between 6 dB, for a band that is noise - noise masks noise close to its
//! own level - and 20 dB for one that is a tone, which masks far less. How
//! tonal a band is comes from its spectral flatness: the geometric mean of
//! its lines' energies over their arithmetic mean, -30 dB and below a tone,
//! near 0 dB noise. Low bands are held to more, whatever their flatness:
//! 24 dB up to 2 Bark, falling a dB a Bark to 6 dB at 20 Bark. A band
//! there is a few lines wide, too few for its flatness to tell a tone, and
//! holds the one or two partials of a bass or a voice's fundamental, which
//! mask far less than their energy says; noise in them is what is heard
//! first.
//!
//! **Spreading**: a band's threshold reaches the bands beside it, falling
//! 15 dB per Bark towards higher frequencies and 27 dB per Bark towards
//! lower ones, as masking spreads upward more than down. Each band keeps
//! the highest of its own threshold and its neighbours' spread onto it,
//! in a pass up the bands and one down. The Bark scale is Traunmüller's,
//! 26.81 f / (1960 + f) - 0.53.
//!
//! **The threshold in quiet** is Terhardt's: 3.64 (f/kHz)^-0.8 - 6.5
//! e^(-0.6 (f/kHz - 3.3)^2) + 10^-3 (f/kHz)^4 dB, at the band's most
//! sensitive line, with a full-scale sine at 96 dB. Noise of power P in a
//! band is (N^2 / 2) P of its lines' energy in a transform of N samples.
//!
//! **Pre-echo**: a long window's threshold rises at most twofold from one
//! frame to the next, so the noise of a frame that grows loud late does
//! not spread before it. Short windows are taken as noise, each on its
//! own: what they hold is an attack.

const tables = @import("../tables.zig");

/// The most bands a long window has: 51 at 32 kHz.
pub const max_long = 52;
/// The most bands a short window has.
pub const max_short = 16;

/// The bands at the stream's rate, and what is worked out for them once.
pub const Model = struct {
    long_bands: u8 = 0,
    short_bands: u8 = 0,
    long_offsets: []const u16 = &.{},
    short_offsets: []const u16 = &.{},
    /// What a band's threshold becomes on the band above it, by band
    /// above; and on the band below it, by band below.
    long_up: [max_long]f32 = @splat(0),
    long_down: [max_long]f32 = @splat(0),
    short_up: [max_short]f32 = @splat(0),
    short_down: [max_short]f32 = @splat(0),
    /// The threshold in quiet of each band, in its lines' energy.
    long_quiet: [max_long]f32 = @splat(0),
    short_quiet: [max_short]f32 = @splat(0),
    /// The most of its energy a band's own threshold may be, by where it
    /// lies: 10^(-ratio / 10) of its least signal-to-noise ratio.
    long_keep: [max_long]f32 = @splat(1),
    short_keep: [max_short]f32 = @splat(1),
};

/// A full-scale sine's power, 32768^2 / 2, at 96 dB: the power of 0 dB.
const zero_db_power: f64 = 536870912.0 * 2.5118864315095795e-10;

/// The model for the bands at `rate`, whose index into the band tables is
/// `rate_index`.
pub fn init(model: *Model, rate_index: u8, rate: u32) void {
    model.* = .{
        .long_bands = tables.num_swb_long[rate_index],
        .short_bands = tables.num_swb_short[rate_index],
        .long_offsets = tables.swb_offset_long[rate_index],
        .short_offsets = tables.swb_offset_short[rate_index],
    };
    const hertz: f64 = @floatFromInt(rate);
    spread(model.long_offsets, model.long_bands, hertz / 2048.0, &model.long_up, &model.long_down);
    spread(model.short_offsets, model.short_bands, hertz / 256.0, &model.short_up, &model.short_down);
    quiet(model.long_offsets, model.long_bands, hertz / 2048.0, 2048.0, &model.long_quiet);
    quiet(model.short_offsets, model.short_bands, hertz / 256.0, 256.0, &model.short_quiet);
    keepMost(model.long_offsets, model.long_bands, hertz / 2048.0, &model.long_keep);
    keepMost(model.short_offsets, model.short_bands, hertz / 256.0, &model.short_keep);
}

/// Each band's least signal-to-noise ratio, as the most of its energy its
/// threshold may be: 24 dB up to 2 Bark, a dB less a Bark above, 6 dB from
/// 20 Bark on, at the band's middle.
fn keepMost(offsets: []const u16, bands: u8, width: f64, out: []f32) void {
    for (0..bands) |band| {
        const middle = (@as(f64, @floatFromInt(offsets[band])) + @as(f64, @floatFromInt(offsets[band + 1]))) * 0.5 * width;
        const ratio = @max(6.0, @min(24.0, 26.0 - bark(middle)));
        out[band] = @floatCast(fromDecibels(-ratio));
    }
}

fn bark(hertz: f64) f64 {
    return 26.81 * hertz / (1960.0 + hertz) - 0.53;
}

/// 10^(decibels / 10).
fn fromDecibels(decibels: f64) f64 {
    return @exp2(decibels * 0.33219280948873623);
}

/// The spreading factors between neighbouring bands, `width` hertz a line.
fn spread(offsets: []const u16, bands: u8, width: f64, up: []f32, down: []f32) void {
    var before: f64 = 0;
    for (0..bands) |band| {
        const middle = (@as(f64, @floatFromInt(offsets[band])) + @as(f64, @floatFromInt(offsets[band + 1]))) * 0.5 * width;
        const here = bark(middle);
        if (band == 0) {
            up[0] = 0;
        } else {
            const distance = here - before;
            up[band] = @floatCast(fromDecibels(-15.0 * distance));
            down[band - 1] = @floatCast(fromDecibels(-27.0 * distance));
        }
        before = here;
    }
    down[bands - 1] = 0;
}

/// Terhardt's threshold in quiet, in dB, at `hertz`.
fn quietDecibels(hertz: f64) f64 {
    const khz = @max(hertz, 20.0) / 1000.0;
    const shifted = khz - 3.3;
    return 3.64 * @exp2(-0.8 * @log2(khz)) - 6.5 * @exp(-0.6 * shifted * shifted) + 0.001 * khz * khz * khz * khz;
}

/// Each band's threshold in quiet, in the energy of a transform of `size`
/// samples: at its most sensitive line.
fn quiet(offsets: []const u16, bands: u8, width: f64, size: f64, out: []f32) void {
    for (0..bands) |band| {
        var lowest: f64 = 200.0;
        for (offsets[band]..offsets[band + 1]) |line| {
            lowest = @min(lowest, quietDecibels((@as(f64, @floatFromInt(line)) + 0.5) * width));
        }
        out[band] = @floatCast(size * size * 0.5 * zero_db_power * fromDecibels(lowest));
    }
}

/// Each band's energy and threshold before spreading, over `lines`
/// (`offsets` the window's bands), the band taken as a tone or as noise
/// by its flatness when `tonal`, and its threshold at most `keep_most` of
/// its energy.
fn ownThresholds(lines: [*]const f32, offsets: []const u16, bands: u8, tonal: bool, keep_most: []const f32, energy: []f32, threshold: []f32) void {
    for (0..bands) |band| {
        const start = offsets[band];
        const end = offsets[band + 1];
        var sum: f32 = 0;
        var logs: f32 = 0;
        for (start..end) |k| {
            const power = lines[k] * lines[k];
            sum += power;
            if (tonal) logs += @log(power + 1.0);
        }
        energy[band] = sum;
        // The signal-to-noise ratio, 6 to 20 dB, as 10^(-ratio / 10).
        var keep: f32 = 0.2511886;
        if (tonal and sum > 0) {
            const count: f32 = @floatFromInt(end - start);
            // ln(geometric / arithmetic mean) in dB: 10 / ln 10.
            const flatness = (logs / count - @log(sum / count + 1.0)) * 4.3429448;
            const tone = @min(1.0, @max(0.0, flatness / -30.0));
            keep = @exp2(-(6.0 + 14.0 * tone) * 0.33219281);
        }
        threshold[band] = sum * @min(keep, keep_most[band]);
    }
}

/// The thresholds spread over the bands, up then down, and held above
/// the threshold in quiet.
fn spreadThresholds(bands: u8, up: []const f32, down: []const f32, quiet_level: []const f32, threshold: []f32) void {
    for (1..bands) |band| threshold[band] = @max(threshold[band], threshold[band - 1] * up[band]);
    var band: usize = bands - 1;
    while (band > 0) {
        band -= 1;
        threshold[band] = @max(threshold[band], threshold[band + 1] * down[band]);
    }
    for (0..bands) |b| threshold[b] = @max(threshold[b], quiet_level[b]);
}

/// A long window's 1024 lines: each band's energy and threshold.
/// `previous` is each band's threshold in the frame before, which a long
/// frame after a long one may not more than double; it is left this
/// frame's.
pub fn long(model: *const Model, spectrum: [*]const f32, previous: *[max_long]f32, after_long: bool, energy: []f32, threshold: []f32) void {
    const bands = model.long_bands;
    ownThresholds(spectrum, model.long_offsets, bands, true, &model.long_keep, energy, threshold);
    spreadThresholds(bands, &model.long_up, &model.long_down, &model.long_quiet, threshold);
    for (0..bands) |band| {
        if (after_long) threshold[band] = @max(@min(threshold[band], 2.0 * previous[band]), model.long_quiet[band]);
        previous[band] = threshold[band];
    }
}

/// Eight short windows' lines, 128 each: each window's bands' energies
/// and thresholds, `max_short` to a window.
pub fn short(model: *const Model, spectrum: [*]const f32, energy: *[8][max_short]f32, threshold: *[8][max_short]f32) void {
    const bands = model.short_bands;
    for (0..8) |w| {
        ownThresholds(spectrum + 128 * w, model.short_offsets, bands, false, &model.short_keep, &energy[w], &threshold[w]);
        spreadThresholds(bands, &model.short_up, &model.short_down, &model.short_quiet, &threshold[w]);
    }
}
