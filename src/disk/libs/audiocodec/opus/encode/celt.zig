// SPDX-License-Identifier: MIT
//! A CELT frame encoded (RFC 6716 4.3, the encoder's side): 2.5, 5, 10
//! or 20 ms of one or two channels at 48 kHz into the bytes the Opus layer
//! gives it, as celt.zig decodes them.
//!
//! **The signal** is pre-emphasised (the same filter the decoder undoes)
//! and looked at as it is - for a single tone and for an attack
//! (analysis.zig) - before the pitch pre-filter: the pitch period of the
//! frame and the gain at it, found over the frame and the 1024 samples
//! before (pitch.zig), set a comb filter that takes the period out - the
//! decoder's post-filter puts it back - when the gain is above a
//! threshold that rises for a period that jumps and for few bytes. The
//! search runs from complexity 5. A pure tone sets the filter at any
//! complexity instead, without the search: a whole number of the tone's
//! cycles, at the strongest gain. A filter that leaves the frame larger
//! (its magnitudes summed) - or, in stereo, makes one channel clearly
//! worse or neither clearly better - is taken back.
//!
//! **Short blocks**: a frame with an attack (analysis.zig) is
//! transformed as 2.5 ms blocks, their coefficients interleaved, so the
//! noise of the quantisation stays near the attack in time; one long
//! transform otherwise. From complexity 8 a long transform is taken as
//! well, its band energies what the dynamic allocation looks at. A tone
//! keeps the time-frequency resolution as the blocks have it, and gets
//! more bits in its band.
//!
//! **The bands**: each band's energy (energy.zig: coarse, then fine) and
//! its shape, the spectrum over that energy, coded as a pulse vector
//! (celt_bands.zig, in the same code that decodes it); before them the
//! time-frequency changes, the spreading, the boosts and the trim, in
//! the order the decoder reads them. The allocation is celt_alloc.zig's
//! own, which writes its choices where the decoder reads them: the bands
//! to skip, where intensity stereo starts (by the rate, with hysteresis)
//! and dual stereo (where left and right cost less than mid and side).
//!
//! **The bytes**: in CBR the frame fills what it is given. In VBR its
//! size follows a target - the bit rate less a frame's overhead, raised
//! for transients, boosted bands and changes of level, lowered for
//! correlated channels and for a spectrum that does not reach far above
//! its noise floor; constrained VBR holds the frames to a reservoir of
//! one frame's bits around the average, and drifts the target back to it.
//!
//! **Two channels or one**: the encoder takes the channels of the sound
//! (`channels`) and codes the stream's (`stream_channels`), which the
//! Opus layer may make one at low rates: the two then are averaged after
//! the transform.
//!
//! **What the signal analysis found** (`analysis`, when valid) moves the
//! bits: a tonal frame gets more in VBR and an inactive one fewer, a
//! jump of the pitch more; the pre-filter's gain is held to the pitch's
//! share of the frame; the trim leans to where the tonality rises; bands
//! that leak are boosted; and the bands coded reach no further than the
//! sound does, at the rate's least.
//!
//! **In a hybrid packet** (`start` 17) the frame follows SILK's in the
//! same range coder (`encodeWith`): only the bands from 8 kHz up, no
//! pre-filter, no time-frequency analysis - at the fewest bytes a mild
//! attack is taken in a long block with its time resolution raised, and
//! the spreading is aggressive but for an attack - and in VBR a target of
//! its own: the rate less a smaller overhead, more for a tonal frame
//! (SILK's quantisation offset says which) and for an attack, and room
//! kept for the redundancy a change of mode may need.

const tables = @import("../celt_tables.zig");
const RangeEncoder = @import("../range.zig").RangeEncoder;
const mdct = @import("../mdct.zig");
const alloc = @import("../celt_alloc.zig");
const bands = @import("../celt_bands.zig");
const pvq = @import("../celt_pvq.zig");
const pitch = @import("../pitch.zig");
const celt = @import("../celt.zig");
const analysis = @import("analysis.zig");
const energy = @import("energy.zig");
const tonality = @import("tonality.zig");

const nb = tables.bands;
const e = &tables.e_bands;
const overlap = tables.overlap;
const bitres = alloc.bitres;
const max_period = 1024;
const min_period = 15;
const max_frame = 960;

/// A bit rate that is no limit: the frame fills the bytes it is given.
pub const bitrate_max: i32 = -1;

/// What SILK said of the frame a hybrid packet's CELT part follows.
pub const SilkInfo = struct {
    /// 0 inactive, 1 unvoiced, 2 voiced.
    signal_type: i32 = 0,
    /// The quantisation offset (Q10): under 100 for a tonal frame.
    offset: i32 = 0,
};

/// Where intensity stereo starts, by the bit rate in kbit/s, and the
/// hysteresis around each step.
const intensity_thresholds = [21]f32{ 1, 2, 3, 4, 5, 6, 7, 8, 16, 24, 36, 44, 50, 56, 62, 67, 72, 79, 88, 106, 134 };
const intensity_hysteresis = [21]f32{ 1, 1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 2, 2, 2, 3, 3, 4, 5, 6, 8, 8 };

/// Room a frame is worked in, off the task's stack.
const Work = struct {
    /// Each channel's frame after the overlap of the one before, pre-
    /// emphasised and pre-filtered.
    in: [2 * (max_frame + overlap)]f32,
    /// The coefficients, a channel after another; the bands normalised.
    freq: [2 * max_frame]f32,
    x: [2 * max_frame]f32,
    /// The pre-filter's view of each channel: its memory and the frame.
    pre: [2 * (max_period + max_frame)]f32,
    pitch_buf: [(max_period + max_frame) >> 1]f32,
    pitch: pitch.Scratch,
    transform: [2 * max_frame]f32,
    transient: [max_frame + overlap]f32,
    coarse: energy.CoarseScratch,
    tf: analysis.TfScratch,
    bands: bands.EncodeScratch,
};

pub const CeltEncoder = struct {
    /// The channels of the sound handed in, and those coded.
    channels: u32,
    stream_channels: u32,
    /// 0 to 10: what is tried. See the file's notes.
    complexity: u32,
    /// The first band coded - 17 in a hybrid packet, 0 else - and the
    /// last: 21 for the full band, fewer for a narrower.
    start: u32,
    end: u32,
    /// No pre-filter, and the energies coded intra: a frame that must not
    /// lean on the one before.
    disable_pf: bool,
    force_intra: bool,
    vbr: bool,
    constrained_vbr: bool,
    /// Bits a second, or `bitrate_max`.
    bitrate: i32,

    /// The range coder's last state, which seeds the next frame's noise.
    rng: u32,
    spread_decision: u32,
    spread: analysis.SpreadState,
    coarse: energy.CoarseState,
    prefilter_period: i32,
    prefilter_gain: f32,
    prefilter_tapset: u32,
    consec_transient: u32,
    vbr_reservoir: i32,
    vbr_drift: i32,
    vbr_offset: i32,
    vbr_count: i32,
    /// The loudest sample of the overlap carried to the next frame.
    overlap_max: f32,
    stereo_saving: f32,
    intensity: u32,
    /// The average level of the spectrum, for the VBR's changes of level.
    spec_avg: f32,
    last_coded_bands: u32,
    preemph_mem: [2]f32,
    in_mem: [2][overlap]f32,
    prefilter_mem: [2][max_period]f32,
    old_band_e: [2 * nb]f32,
    energy_error: [2 * nb]f32,
    /// What the signal analysis and SILK found of the frame coded next;
    /// a reset forgets them.
    analysis: tonality.Info,
    silk_info: SilkInfo,
    work: Work,

    /// An encoder of `channels` channels, as a stream begins.
    pub fn init(st: *CeltEncoder, channels: u32, complexity: u32) void {
        st.channels = channels;
        st.stream_channels = channels;
        st.complexity = complexity;
        st.start = 0;
        st.end = nb;
        st.disable_pf = false;
        st.force_intra = false;
        st.vbr = false;
        st.constrained_vbr = true;
        st.bitrate = bitrate_max;
        st.reset();
    }

    /// Everything the frames before left forgotten.
    pub fn reset(st: *CeltEncoder) void {
        st.rng = 0;
        st.spread_decision = pvq.spread_normal;
        st.spread = .{ .tonal_average = 256, .hf_average = 0, .tapset_decision = 0 };
        st.coarse = .{ .delayed_intra = 1 };
        st.prefilter_period = 0;
        st.prefilter_gain = 0;
        st.prefilter_tapset = 0;
        st.consec_transient = 0;
        st.vbr_reservoir = 0;
        st.vbr_drift = 0;
        st.vbr_offset = 0;
        st.vbr_count = 0;
        st.overlap_max = 0;
        st.stereo_saving = 0;
        st.intensity = 0;
        st.spec_avg = 0;
        st.last_coded_bands = 0;
        st.preemph_mem = .{ 0, 0 };
        st.in_mem = @splat(@splat(0));
        st.prefilter_mem = @splat(@splat(0));
        st.old_band_e = @splat(0);
        st.energy_error = @splat(0);
        st.analysis = .{};
        st.silk_info = .{};
    }

    /// `frame_size` samples of each channel (interleaved, at 16-bit
    /// scale) coded into `out`, at most `room` bytes of it (2 to 1275):
    /// the bytes written.
    pub fn encode(st: *CeltEncoder, pcm: [*]const f32, frame_size: u32, out: [*]u8, room: u32) u32 {
        return encodeFrame(st, pcm, frame_size, out, room, null);
    }

    /// The same frame coded after what `enc` holds already - a hybrid
    /// packet's SILK part - the packet `room` bytes at most, `enc` finished:
    /// the bytes the packet came to.
    pub fn encodeWith(st: *CeltEncoder, pcm: [*]const f32, frame_size: u32, enc: *RangeEncoder, room: u32) u32 {
        return encodeFrame(st, pcm, frame_size, enc.buf, room, enc);
    }
};

/// The pre-emphasis: x[n] - 0.85 x[n-1], one channel of the interleaved
/// samples into `to`.
fn preemphasis(pcm: [*]const f32, to: [*]f32, n: usize, channels: usize, mem: *f32) void {
    var m = mem.*;
    for (0..n) |i| {
        const x = pcm[channels * i];
        to[i] = x - m;
        m = tables.preemph * x;
    }
    mem.* = m;
}

fn maxAbs(x: [*]const f32, n: usize) f32 {
    var most: f32 = 0;
    for (0..n) |i| most = @max(most, @abs(x[i]));
    return most;
}

/// What the pre-filter chose.
const Prefilter = struct {
    on: bool,
    pitch_index: i32,
    gain: f32,
    qg: u32,
};

/// The pitch pre-filter: the period and gain found (when `enabled`) and
/// the comb filter run over each channel's frame in `in`, its overlap
/// with the frame before put back in front. A pure `tone` sets the
/// period; `tf_estimate`, how sharp an attack is, turns the filter off
/// for a strong one that breaks the pitch.
fn runPrefilter(st: *CeltEncoder, n: usize, tapset: u32, enabled: bool, tf_estimate: f32, available_bytes: i32, tone: analysis.Tone) Prefilter {
    const w = &st.work;
    const cc = st.channels;
    const stride = n + overlap;
    var pre: [2][*]f32 = undefined;
    for (0..cc) |c| {
        pre[c] = @as([*]f32, &w.pre) + c * (n + max_period);
        @memcpy(pre[c][0..max_period], &st.prefilter_mem[c]);
        @memcpy(pre[c][max_period..][0..n], w.in[c * stride + overlap ..][0..n]);
    }
    var pitch_index: i32 = min_period;
    var gain: f32 = 0;
    if (enabled and tone.toneishness > 0.99) {
        // A single tone misleads the search: a whole number of its
        // cycles instead, as many as it takes to reach the shortest
        // period the filter has - or the shortest itself for a tone too
        // low for the longest, whose response near DC is close enough.
        var multiple: f32 = 1;
        while (tone.freq >= multiple * 0.39) multiple += 1;
        if (tone.freq > 0.006148) {
            const period: f64 = @floor(0.5 + 2.0 * 3.141592653589793 * @as(f64, multiple) / @as(f64, tone.freq));
            pitch_index = @min(@as(i32, @intFromFloat(period)), max_period - 2);
        }
        gain = 0.75;
    } else if (enabled and st.complexity >= 5) {
        var views: [2][*]const f32 = .{ pre[0], pre[1] };
        pitch.downsample(views[0..cc], &w.pitch_buf, max_period + n);
        // The last 1.5 octaves are not searched: short-term correlation
        // passes for a pitch there too often.
        const found = pitch.search(@as([*]const f32, &w.pitch_buf) + (max_period >> 1), &w.pitch_buf, n, max_period - 3 * min_period, &w.pitch);
        pitch_index = max_period - found;
        gain = pitch.removeDoubling(&w.pitch_buf, max_period, min_period, @intCast(n), &pitch_index, st.prefilter_period, st.prefilter_gain, &w.pitch);
        if (pitch_index > max_period - 2) pitch_index = max_period - 2;
        gain *= 0.7;
    }
    // No more than the pitch's share of the frame.
    if (st.analysis.valid) gain *= st.analysis.max_pitch_ratio;
    // The threshold, raised for a period that jumps and for few bytes,
    // lowered while the filter was strong; a period that jumps at a
    // strong attack is not filtered at all.
    var threshold: f32 = 0.2;
    if (@as(u32, @abs(pitch_index - st.prefilter_period)) * 10 > @as(u32, @intCast(pitch_index))) {
        threshold += 0.2;
        if (tf_estimate > 0.98) gain = 0;
    }
    if (available_bytes < 25) threshold += 0.1;
    if (available_bytes < 35) threshold += 0.1;
    if (st.prefilter_gain > 0.4) threshold -= 0.1;
    if (st.prefilter_gain > 0.55) threshold -= 0.1;
    threshold = @max(threshold, 0.2);
    var result: Prefilter = .{ .on = false, .pitch_index = pitch_index, .gain = 0, .qg = 0 };
    if (gain >= threshold) {
        if (@abs(gain - st.prefilter_gain) < 0.1) gain = st.prefilter_gain;
        const qg: i32 = @intFromFloat(@floor(0.5 + gain * 32.0 / 3.0) - 1);
        result.qg = @intCast(@max(0, @min(7, qg)));
        result.gain = 0.09375 * @as(f32, @floatFromInt(result.qg + 1));
        result.on = true;
    }
    // The frame's summed magnitudes before the filter and after it.
    var before: [2]f32 = .{ 0, 0 };
    var after: [2]f32 = .{ 0, 0 };
    for (0..cc) |c| {
        const chan: [*]f32 = @as([*]f32, &w.in) + c * stride;
        st.prefilter_period = @max(st.prefilter_period, min_period);
        @memcpy(chan[0..overlap], &st.in_mem[c]);
        for (0..n) |i| before[c] += @abs(chan[overlap + i]);
        celt.combFilter(chan + overlap, pre[c] + max_period, st.prefilter_period, result.pitch_index, n, -st.prefilter_gain, -result.gain, st.prefilter_tapset, tapset, &tables.window, overlap);
        for (0..n) |i| after[c] += @abs(chan[overlap + i]);
    }
    var cancel = false;
    if (cc == 2) {
        // Not when a channel gets clearly worse, nor unless one gets
        // clearly better.
        const limit: [2]f32 = .{
            0.25 * result.gain * before[0] + 0.01 * before[1],
            0.25 * result.gain * before[1] + 0.01 * before[0],
        };
        if (after[0] - before[0] > limit[0] or after[1] - before[1] > limit[1]) cancel = true;
        if (before[0] - after[0] < limit[0] and before[1] - after[1] < limit[1]) cancel = true;
    } else {
        cancel = after[0] > before[0];
    }
    if (cancel) {
        // The frame as it was, the last frame's filter faded out over
        // the overlap.
        for (0..cc) |c| {
            const chan: [*]f32 = @as([*]f32, &w.in) + c * stride;
            @memcpy(chan[overlap..][0..n], pre[c][max_period..][0..n]);
            celt.combFilter(chan + overlap, pre[c] + max_period, st.prefilter_period, result.pitch_index, overlap, -st.prefilter_gain, 0, st.prefilter_tapset, tapset, &tables.window, overlap);
        }
        result.on = false;
        result.gain = 0;
        result.qg = 0;
    }
    for (0..cc) |c| {
        const chan: [*]f32 = @as([*]f32, &w.in) + c * stride;
        @memcpy(&st.in_mem[c], chan[n..][0..overlap]);
        const mem = &st.prefilter_mem[c];
        if (n > max_period) {
            @memcpy(mem, pre[c][n..][0..max_period]);
        } else {
            for (0..max_period - n) |k| mem[k] = mem[k + n];
            @memcpy(mem[max_period - n ..], pre[c][max_period..][0..n]);
        }
    }
    return result;
}

/// The coefficients of each channel of `in` into `freq`: `blocks` short
/// transforms interleaved, or one long one; two channels averaged into
/// one when the stream has one.
fn computeMdcts(st: *CeltEncoder, short_blocks: bool, lm: u32, c_stream: u32) void {
    const w = &st.work;
    const m: usize = @as(usize, 1) << @intCast(lm);
    const n = m * tables.short_mdct;
    const blocks: usize = if (short_blocks) m else 1;
    const size: usize = if (short_blocks) tables.short_mdct else n;
    const shift: u2 = if (short_blocks) tables.max_lm else @intCast(tables.max_lm - lm);
    for (0..st.channels) |c| {
        for (0..blocks) |b| {
            mdct.forward(@as([*]const f32, &w.in) + c * (n + overlap) + b * size, @as([*]f32, &w.freq) + b + c * n, shift, blocks, &w.transform);
        }
    }
    if (st.channels == 2 and c_stream == 1) {
        for (0..n) |i| w.freq[i] = 0.5 * w.freq[i] + 0.5 * w.freq[n + i];
    }
}

/// Each band's amplitude, the square root of its energy.
fn bandEnergies(freq: [*]const f32, band_e: *[2 * nb]f32, end: u32, channels: u32, lm: u32) void {
    const lms: u5 = @intCast(lm);
    const n = tables.short_mdct << lms;
    for (0..channels) |c| {
        for (0..end) |i| {
            const from = c * n + (@as(usize, @intCast(e[i])) << lms);
            const width = @as(usize, @intCast(e[i + 1] - e[i])) << lms;
            var sum: f32 = 1e-27;
            for (0..width) |k| sum += freq[from + k] * freq[from + k];
            band_e[i + c * nb] = @sqrt(sum);
        }
    }
}

/// The amplitudes as log2 energies less each band's mean.
fn amp2Log2(band_e: *const [2 * nb]f32, log_e: *[2 * nb]f32, eff_end: u32, end: u32, channels: u32) void {
    for (0..channels) |c| {
        for (0..eff_end) |i| log_e[i + c * nb] = @log2(band_e[i + c * nb]) - tables.e_means[i];
        for (eff_end..end) |i| log_e[i + c * nb] = -14.0;
    }
}

/// Each band of `freq` over its amplitude into `x`.
fn normalise(freq: [*]const f32, x: [*]f32, band_e: *const [2 * nb]f32, end: u32, channels: u32, m: usize) void {
    const n = m * tables.short_mdct;
    for (0..channels) |c| {
        for (0..end) |i| {
            const g = 1.0 / (1e-27 + band_e[i + c * nb]);
            var j = m * @as(usize, @intCast(e[i]));
            while (j < m * @as(usize, @intCast(e[i + 1]))) : (j += 1) x[j + c * n] = freq[j + c * n] * g;
        }
    }
}

/// The VBR target, in eighths of a bit for the frame: `base_target` moved
/// by what the frame holds.
fn computeVbr(st: *const CeltEncoder, base_target: i32, lm: u32, bitrate: i32, c_stream: u32, tot_boost: i32, tf_estimate: f32, pitch_change: bool, max_depth: f32, temporal_vbr: f32) i32 {
    const lms: u5 = @intCast(lm);
    const coded_bands = if (st.last_coded_bands != 0) st.last_coded_bands else nb;
    var coded_bins: i32 = @as(i32, e[coded_bands]) << lms;
    if (c_stream == 2) coded_bins += @as(i32, e[@min(st.intensity, coded_bands)]) << lms;
    const coded_bits: f32 = @floatFromInt(coded_bins << bitres);
    var target = base_target;
    // Fewer for a frame with little going on.
    if (st.analysis.valid and st.analysis.activity < 0.4) target -= @intFromFloat(coded_bits * (0.4 - st.analysis.activity));
    if (c_stream == 2) {
        // What correlated channels save: up to 80% of the stereo's bits.
        const coded_stereo_bands = @min(st.intensity, coded_bands);
        const coded_stereo_dof: i32 = (@as(i32, e[coded_stereo_bands]) << lms) - @as(i32, @intCast(coded_stereo_bands));
        const max_frac = 0.8 * @as(f32, @floatFromInt(coded_stereo_dof)) / @as(f32, @floatFromInt(coded_bins));
        const saving = @min(st.stereo_saving, 1.0);
        const fall = @min(max_frac * @as(f32, @floatFromInt(target)), (saving - 0.1) * @as(f32, @floatFromInt(coded_stereo_dof << bitres)));
        target -= @intFromFloat(fall);
    }
    // The boosts, less their average; the attack.
    target += tot_boost - (@as(i32, 19) << lms);
    target += @intFromFloat((tf_estimate - 0.044) * @as(f32, @floatFromInt(target)));
    // More for a tonal frame, less the average, and for a jump of the
    // pitch.
    if (st.analysis.valid) {
        const tonal = @max(0.0, st.analysis.tonality - 0.15) - 0.12;
        var tonal_target = target + @as(i32, @intFromFloat(coded_bits * 1.2 * tonal));
        if (pitch_change) tonal_target += @intFromFloat(coded_bits * 0.8);
        target = tonal_target;
    }
    // No more than the depth of the spectrum above its noise floor needs.
    const bins: i32 = @as(i32, e[nb - 2]) << lms;
    var floor_depth: i32 = @intFromFloat(@as(f32, @floatFromInt(@as(i32, @intCast(c_stream)) * bins << bitres)) * max_depth);
    floor_depth = @max(floor_depth, target >> 2);
    target = @min(target, floor_depth);
    if (st.constrained_vbr) target = base_target + @as(i32, @intFromFloat(0.67 * @as(f32, @floatFromInt(target - base_target))));
    if (tf_estimate < 0.2) {
        // Changes of level, more so at low rates.
        const amount = 0.0000031 * @as(f32, @floatFromInt(@max(0, @min(32000, 96000 - bitrate))));
        const factor = temporal_vbr * amount;
        target += @intFromFloat(factor * @as(f32, @floatFromInt(target)));
    }
    return @min(2 * base_target, target);
}

fn encodeFrame(st: *CeltEncoder, pcm: [*]const f32, frame_size: u32, out: [*]u8, room_in: u32, given: ?*RangeEncoder) u32 {
    const w = &st.work;
    const cc = st.channels;
    const c_stream = st.stream_channels;
    const ci: i32 = @intCast(c_stream);
    const start = st.start;
    const hybrid = start != 0;
    const end = st.end;
    const eff_end = end;
    var lm: u32 = 0;
    while (lm <= tables.max_lm and tables.short_mdct << @intCast(lm) != frame_size) lm += 1;
    const lms: u5 = @intCast(lm);
    const m: usize = @as(usize, 1) << lms;
    const n: usize = m * tables.short_mdct;
    const stride = n + overlap;

    var nb_compressed_bytes: i32 = @intCast(@min(room_in, 1275));
    // What the packet holds already: SILK's part of a hybrid one.
    var own: RangeEncoder = undefined;
    var tell: i32 = 1;
    var tell0_frac: i32 = 1;
    var nb_filled_bytes: i32 = 0;
    if (given) |coder| {
        tell0_frac = @intCast(coder.tellFrac());
        tell = coder.tell();
        nb_filled_bytes = (tell + 4) >> 3;
    }
    var nb_available_bytes = nb_compressed_bytes - nb_filled_bytes;
    var vbr_rate: i32 = 0;
    var effective_bytes: i32 = undefined;
    if (st.vbr and st.bitrate != bitrate_max) {
        // Whole bits a frame, in eighths.
        const frames_a_second: i32 = @intCast(6 * 48000 / frame_size);
        vbr_rate = @divTrunc(st.bitrate * 6, frames_a_second) << bitres;
        effective_bytes = vbr_rate >> (3 + bitres);
    } else {
        if (st.bitrate != bitrate_max) {
            var bits_wanted: i64 = @as(i64, st.bitrate) * frame_size;
            if (tell > 1) bits_wanted += @as(i64, tell) * 48000;
            const wanted: i32 = @intCast(@divTrunc(bits_wanted + 4 * 48000, 8 * 48000));
            nb_compressed_bytes = @max(2, @min(nb_compressed_bytes, wanted));
            if (given) |coder| coder.shrink(@intCast(nb_compressed_bytes));
        }
        effective_bytes = nb_compressed_bytes - nb_filled_bytes;
    }
    if (given == null) own = RangeEncoder.init(out, @intCast(nb_compressed_bytes));
    const enc: *RangeEncoder = given orelse &own;
    const overhead: i32 = (40 * ci + 20) * ((@as(i32, 400) >> lms) - 50);
    var equiv_rate: i32 = ((nb_compressed_bytes * 8 * 50) << @intCast(3 - lm)) - overhead;
    if (st.bitrate != bitrate_max) equiv_rate = @min(equiv_rate, st.bitrate - overhead);

    if (vbr_rate > 0 and st.constrained_vbr) {
        // No more than a frame's bits above the reservoir's.
        const vbr_bound = vbr_rate;
        const max_allowed = @min(@max(if (tell == 1) @as(i32, 2) else 0, (vbr_rate + vbr_bound - st.vbr_reservoir) >> (bitres + 3)), nb_available_bytes);
        if (max_allowed < nb_available_bytes) {
            nb_compressed_bytes = nb_filled_bytes + max_allowed;
            nb_available_bytes = max_allowed;
            enc.shrink(@intCast(nb_compressed_bytes));
        }
    }
    var total_bits: i32 = nb_compressed_bytes * 8;

    // Silence: nothing louder than half a step of 16 bits.
    var sample_max = @max(st.overlap_max, maxAbs(pcm, c_stream * (n - overlap)));
    st.overlap_max = maxAbs(pcm + c_stream * (n - overlap), c_stream * overlap);
    sample_max = @max(sample_max, st.overlap_max);
    // Silence is said only at the start of a packet.
    var silence = sample_max <= 0.5;
    if (tell == 1) enc.bitLogp(silence, 15) else silence = false;
    if (silence) {
        if (vbr_rate > 0) {
            nb_compressed_bytes = @min(nb_compressed_bytes, nb_filled_bytes + 2);
            effective_bytes = nb_compressed_bytes;
            total_bits = nb_compressed_bytes * 8;
            nb_available_bytes = 2;
            enc.shrink(@intCast(nb_compressed_bytes));
        }
        // As if the rest were zeros, which they are.
        tell = nb_compressed_bytes * 8;
        enc.nbits_total += tell - enc.tell();
    }
    for (0..cc) |c| {
        preemphasis(pcm + c, @as([*]f32, &w.in) + c * stride + overlap, n, cc, &st.preemph_mem[c]);
        // The samples before the frame as they were before the pre-
        // filter: the tone and the attack are looked for in the signal
        // itself.
        @memcpy(w.in[c * stride ..][0..overlap], st.prefilter_mem[c][max_period - overlap ..]);
    }

    // A single tone; an attack that needs short blocks.
    var tone = analysis.toneDetect(&w.in, cc, stride, &w.transient);
    var transient = false;
    var short_blocks = false;
    var found: analysis.Transient = .{ .transient = false, .tf_estimate = 0, .tf_chan = 0 };
    if (st.complexity >= 1) {
        // A hybrid frame of few bytes keeps a fricative's level steady,
        // a vowel's attack still short.
        const allow_weak = hybrid and effective_bytes < 15 and st.silk_info.signal_type != 2;
        found = analysis.transientAnalysis(&w.in, stride, cc, &w.transient, allow_weak, tone);
        transient = found.transient;
    }
    // An attack is no tone.
    tone.toneishness = @min(tone.toneishness, 1.0 - found.tf_estimate);

    // The pitch pre-filter, not in a hybrid packet.
    const prefilter_tapset = st.spread.tapset_decision;
    const pf_enabled = nb_available_bytes > 12 * ci and !hybrid and !silence and tell + 16 <= total_bits and !st.disable_pf;
    const pf = runPrefilter(st, n, prefilter_tapset, pf_enabled, found.tf_estimate, nb_available_bytes, tone);
    // A strong pitch that jumps, in a frame that is tonal or not known.
    const pitch_index_f: f32 = @floatFromInt(pf.pitch_index);
    const prev_period: f32 = @floatFromInt(st.prefilter_period);
    const pitch_change = (pf.gain > 0.4 or st.prefilter_gain > 0.4) and (!st.analysis.valid or st.analysis.tonality > 0.3) and
        (pitch_index_f > 1.26 * prev_period or pitch_index_f < 0.79 * prev_period);
    if (!pf.on) {
        if (!hybrid and tell + 16 <= total_bits) enc.bitLogp(false, 1);
    } else {
        enc.bitLogp(true, 1);
        const index: u32 = @intCast(pf.pitch_index + 1);
        const octave: u5 = @intCast(32 - @clz(index) - 5);
        enc.uint(octave, 6);
        enc.bits(index - (@as(u32, 16) << octave), 4 + octave);
        enc.bits(pf.qg, 3);
        enc.icdf(prefilter_tapset, &tables.tapset_icdf, 2);
    }

    // Short blocks for an attack.
    var tf_estimate = found.tf_estimate;
    var tf_chan = found.tf_chan;
    var transient_got_disabled = false;
    if (lm > 0 and enc.tell() + 3 <= total_bits) {
        short_blocks = transient;
    } else {
        transient = false;
        transient_got_disabled = true;
    }

    var band_e: [2 * nb]f32 = undefined;
    var band_log_e: [2 * nb]f32 = undefined;
    var band_log_e2: [2 * nb]f32 = undefined;
    const second_mdct = short_blocks and st.complexity >= 8;
    if (second_mdct) {
        computeMdcts(st, false, lm, c_stream);
        bandEnergies(&w.freq, &band_e, eff_end, c_stream, lm);
        amp2Log2(&band_e, &band_log_e2, eff_end, end, c_stream);
        for (0..c_stream) |c| {
            for (0..end) |i| band_log_e2[nb * c + i] += 0.5 * @as(f32, @floatFromInt(lm));
        }
    }
    computeMdcts(st, short_blocks, lm, c_stream);
    if (cc == 2 and c_stream == 1) tf_chan = 0;
    bandEnergies(&w.freq, &band_e, eff_end, c_stream, lm);
    amp2Log2(&band_e, &band_log_e, eff_end, end, c_stream);

    // The level against its average, for the VBR.
    var temporal_vbr: f32 = 0;
    {
        var follow: f32 = -10.0;
        var frame_avg: f32 = 0;
        const offset: f32 = if (short_blocks) 0.5 * @as(f32, @floatFromInt(lm)) else 0;
        for (start..end) |i| {
            follow = @max(follow - 1.0, band_log_e[i] - offset);
            if (c_stream == 2) follow = @max(follow, band_log_e[i + nb] - offset);
            frame_avg += follow;
        }
        frame_avg /= @floatFromInt(end - start);
        temporal_vbr = @min(3.0, @max(-1.5, frame_avg - st.spec_avg));
        st.spec_avg += 0.02 * temporal_vbr;
    }
    if (!second_mdct) band_log_e2 = band_log_e;

    // An attack the time signal hid.
    if (lm > 0 and enc.tell() + 3 <= total_bits and !transient and st.complexity >= 5 and !hybrid) {
        if (analysis.patchTransient(&band_log_e, &st.old_band_e, start, end, c_stream)) {
            transient = true;
            short_blocks = true;
            computeMdcts(st, true, lm, c_stream);
            bandEnergies(&w.freq, &band_e, eff_end, c_stream, lm);
            amp2Log2(&band_e, &band_log_e, eff_end, end, c_stream);
            // The short transforms' scale against the long one's.
            for (0..c_stream) |c| {
                for (0..end) |i| band_log_e2[nb * c + i] += 0.5 * @as(f32, @floatFromInt(lm));
            }
            tf_estimate = 0.2;
        }
    }
    if (lm > 0 and enc.tell() + 3 <= total_bits) enc.bitLogp(transient, 3);

    normalise(&w.freq, &w.x, &band_e, eff_end, c_stream, m);

    // The boosts, the time-frequency resolution.
    var offsets: [nb]i32 = undefined;
    var importance: [nb]i32 = undefined;
    var spread_weight: [nb]i32 = undefined;
    const leak: ?*const [analysis.leak_bands]u8 = if (st.analysis.valid) &st.analysis.leak_boost else null;
    const dyn = analysis.dynalloc(&band_log_e, &band_log_e2, &st.old_band_e, start, end, c_stream, &offsets, 16, transient, st.vbr, st.constrained_vbr, lm, effective_bytes, &importance, &spread_weight, leak, tone);
    var tf_res: [nb]i32 = undefined;
    var tf_select: u32 = 0;
    // Not for a tone, whose resolution stays as the blocks have it.
    if (effective_bytes >= 15 * ci and !hybrid and st.complexity >= 2 and tone.toneishness < 0.98) {
        const lambda = @max(80, @divTrunc(20480, effective_bytes) + 2);
        tf_select = analysis.tfAnalysis(eff_end, transient, &tf_res, lambda, &w.x, n, lm, tf_estimate, tf_chan, &importance, &w.tf);
        for (eff_end..end) |i| tf_res[i] = tf_res[eff_end - 1];
    } else if (hybrid and found.weak) {
        // A mild attack in a long block, its time resolution raised.
        for (0..end) |i| tf_res[i] = 1;
        tf_select = 0;
    } else if (hybrid and effective_bytes < 15 and st.silk_info.signal_type != 2) {
        // 5 ms rather than 2.5 at the fewest bytes.
        for (0..end) |i| tf_res[i] = 0;
        tf_select = @intFromBool(transient);
    } else {
        for (0..end) |i| tf_res[i] = @intFromBool(transient);
        tf_select = 0;
    }

    // The coarse energies, nudged towards the last frame's error while
    // the level is steady, so its rounding does not flutter.
    var err: [2 * nb]f32 = undefined;
    for (0..c_stream) |c| {
        for (start..end) |i| {
            const at = i + c * nb;
            if (@abs(band_log_e[at] - st.old_band_e[at]) < 2.0) band_log_e[at] -= 0.25 * st.energy_error[at];
        }
    }
    energy.coarse(start, end, eff_end, &band_log_e, &st.old_band_e, total_bits, &err, enc, c_stream, lm, nb_available_bytes, st.complexity >= 4, st.force_intra, &st.coarse, &w.coarse);

    analysis.tfEncode(start, end, transient, &tf_res, lm, tf_select, enc);

    if (enc.tell() + 4 <= total_bits) {
        if (hybrid) {
            if (st.complexity == 0) {
                st.spread_decision = pvq.spread_none;
            } else if (transient) {
                st.spread_decision = pvq.spread_normal;
            } else {
                st.spread_decision = pvq.spread_aggressive;
            }
        } else if (short_blocks or st.complexity < 3 or nb_available_bytes < 10 * ci) {
            st.spread_decision = if (st.complexity == 0) pvq.spread_none else pvq.spread_normal;
        } else {
            st.spread_decision = analysis.spreadingDecision(&w.x, &st.spread, st.spread_decision, pf.on and !short_blocks, eff_end, c_stream, @intCast(m), &spread_weight);
        }
        enc.icdf(st.spread_decision, &tables.spread_icdf, 5);
    } else {
        // What the decoder takes when there is no room to say.
        st.spread_decision = pvq.spread_normal;
    }

    // The boosts written.
    var cap: [nb]i32 = undefined;
    alloc.initCaps(&cap, lm, c_stream);
    var dynalloc_logp: u32 = 6;
    total_bits <<= bitres;
    var total_boost: i32 = 0;
    var tell_frac: i32 = @intCast(enc.tellFrac());
    for (start..end) |i| {
        const width: i32 = ci * (e[i + 1] - e[i]) << lms;
        // A step is 6 bits, but no more than a bit a sample and no less
        // than an eighth.
        const quanta = @min(width << bitres, @max(6 << bitres, width));
        var loop_logp = dynalloc_logp;
        var boost: i32 = 0;
        var j: i32 = 0;
        while (tell_frac + (@as(i32, @intCast(loop_logp)) << bitres) < total_bits - total_boost and boost < cap[i]) : (j += 1) {
            const flag = j < offsets[i];
            enc.bitLogp(flag, @intCast(loop_logp));
            tell_frac = @intCast(enc.tellFrac());
            if (!flag) break;
            boost += quanta;
            total_boost += quanta;
            loop_logp = 1;
        }
        if (j != 0) dynalloc_logp = @max(2, dynalloc_logp - 1);
        offsets[i] = boost;
    }

    var dual_stereo = false;
    if (c_stream == 2) {
        // Mid and side always for 2.5 ms frames.
        if (lm != 0) dual_stereo = analysis.stereoAnalysis(&w.x, lm, n);
        st.intensity = analysis.hysteresisDecision(@floatFromInt(@divTrunc(equiv_rate, 1000)), &intensity_thresholds, &intensity_hysteresis, st.intensity);
        st.intensity = @min(end, @max(start, st.intensity));
    }

    var alloc_trim: u32 = 5;
    if (tell_frac + (6 << bitres) <= total_bits - total_boost) {
        if (start > 0) {
            st.stereo_saving = 0;
        } else {
            const slope: ?f32 = if (st.analysis.valid) st.analysis.tonality_slope else null;
            alloc_trim = analysis.allocTrim(&w.x, &band_log_e, end, lm, c_stream, n, &st.stereo_saving, tf_estimate, st.intensity, equiv_rate, slope);
        }
        enc.icdf(alloc_trim, &tables.trim_icdf, 7);
        tell_frac = @intCast(enc.tellFrac());
    }

    if (vbr_rate > 0) {
        const lm_diff: u5 = @intCast(tables.max_lm - lm);
        // No more than 510 kbit/s, which is what the allocation can use.
        nb_compressed_bytes = @min(nb_compressed_bytes, @as(i32, 1275) >> @intCast(3 - lm));
        var base_target: i32 = if (hybrid) @max(0, vbr_rate - ((9 * ci + 4) << bitres)) else vbr_rate - ((40 * ci + 20) << bitres);
        if (st.constrained_vbr) base_target += st.vbr_offset >> lm_diff;
        var target: i32 = undefined;
        if (!hybrid) {
            target = computeVbr(st, base_target, lm, equiv_rate, c_stream, dyn.tot_boost, tf_estimate, pitch_change, dyn.max_depth, temporal_vbr);
        } else {
            // More for a tonal frame than for a noisy one, more for an
            // attack - at least enough for the lowest two bands to fold.
            target = base_target;
            const step: u5 = @intCast(3 - lm);
            if (st.silk_info.offset < 100) target += @as(i32, 12 << bitres) >> step;
            if (st.silk_info.offset > 100) target -= @as(i32, 18 << bitres) >> step;
            target += @intFromFloat((tf_estimate - 0.25) * (50 << bitres));
            if (tf_estimate > 0.7) target = @max(target, 50 << bitres);
        }
        target += tell_frac;
        // Two bytes beyond what is spent, so the decoder's guards do not
        // trip; in a hybrid packet the 37 bits that say a redundant frame
        // too.
        var min_allowed = ((tell_frac + total_boost + (1 << (bitres + 3)) - 1) >> (bitres + 3)) + 2;
        if (hybrid) min_allowed = @max(min_allowed, (tell0_frac + (37 << bitres) + total_boost + (1 << (bitres + 3)) - 1) >> (bitres + 3));
        nb_available_bytes = (target + (1 << (bitres + 2))) >> (bitres + 3);
        nb_available_bytes = @max(min_allowed, nb_available_bytes);
        nb_available_bytes = @min(nb_compressed_bytes, nb_available_bytes);
        var delta = target - vbr_rate;
        target = nb_available_bytes << (bitres + 3);
        // Silence keeps the drift as it was, or the rate would soar
        // after it.
        if (silence) {
            nb_available_bytes = 2;
            target = 2 * 8 << bitres;
            delta = 0;
        }
        var alpha: f32 = 0.001;
        if (st.vbr_count < 970) {
            st.vbr_count += 1;
            alpha = 1.0 / @as(f32, @floatFromInt(st.vbr_count + 20));
        }
        if (st.constrained_vbr) {
            st.vbr_reservoir += target - vbr_rate;
            st.vbr_drift += @intFromFloat(alpha * @as(f32, @floatFromInt((delta * (@as(i32, 1) << lm_diff)) - st.vbr_offset - st.vbr_drift)));
            st.vbr_offset = -st.vbr_drift;
            if (st.vbr_reservoir < 0) {
                // Below the floor: more bits.
                const adjust = @divTrunc(-st.vbr_reservoir, 8 << bitres);
                if (!silence) nb_available_bytes += adjust;
                st.vbr_reservoir = 0;
            }
        }
        nb_compressed_bytes = @min(nb_compressed_bytes, nb_available_bytes);
        enc.shrink(@intCast(nb_compressed_bytes));
    }

    // The allocation.
    var bits: i32 = ((nb_compressed_bytes * 8) << bitres) - @as(i32, @intCast(enc.tellFrac())) - 1;
    const anti_collapse_rsv: i32 = if (transient and lm >= 2 and bits >= (@as(i32, @intCast(lm)) + 2) << bitres) 1 << bitres else 0;
    bits -= anti_collapse_rsv;
    // No further than the sound reaches, at the rate's least.
    var signal_bandwidth: u32 = end - 1;
    if (st.analysis.valid) {
        const least: u32 = if (equiv_rate < 32000 * ci) 13 else if (equiv_rate < 48000 * ci) 16 else if (equiv_rate < 60000 * ci) 18 else if (equiv_rate < 80000 * ci) 19 else 20;
        signal_bandwidth = @max(st.analysis.bandwidth, least);
    }
    var allocation: alloc.Allocation = undefined;
    alloc.compute(start, end, &offsets, &cap, @intCast(alloc_trim), bits, c_stream, lm, enc, .{
        .prev = st.last_coded_bands,
        .signal_bandwidth = signal_bandwidth,
        .intensity = st.intensity,
        .dual_stereo = dual_stereo,
    }, &allocation);
    st.intensity = allocation.intensity;
    if (st.last_coded_bands != 0) {
        st.last_coded_bands = @min(st.last_coded_bands + 1, @max(st.last_coded_bands -| 1, allocation.coded_bands));
    } else {
        st.last_coded_bands = allocation.coded_bands;
    }

    energy.fine(start, end, &st.old_band_e, &err, &allocation.fine_bits, enc, c_stream);

    // The shapes.
    var collapse_masks: [2 * nb]u8 = undefined;
    const frame: bands.Frame = .{
        .start = start,
        .end = end,
        .lm = lm,
        .short_blocks = short_blocks,
        .spread = st.spread_decision,
        .dual_stereo = allocation.dual_stereo,
        .intensity = allocation.intensity,
        .tf_res = &tf_res,
        .total_bits = nb_compressed_bytes * (8 << bitres) - anti_collapse_rsv,
        .balance = allocation.balance,
        .coded_bands = allocation.coded_bands,
        .pulses = &allocation.pulses,
        .disable_inv = false,
        .band_e = &band_e,
        .theta_rdo = c_stream == 2 and !allocation.dual_stereo and st.complexity >= 8,
    };
    bands.encodeAll(&frame, &w.x, if (c_stream == 2) @as([*]f32, &w.x) + n else null, &collapse_masks, &w.bands, enc, &st.rng);

    if (anti_collapse_rsv > 0) enc.bits(@intFromBool(st.consec_transient < 2), 1);
    energy.finalise(start, end, &st.old_band_e, &err, &allocation.fine_bits, &allocation.fine_priority, nb_compressed_bytes * 8 - enc.tell(), enc, c_stream);
    st.energy_error = @splat(0);
    for (0..c_stream) |c| {
        for (start..end) |i| st.energy_error[i + c * nb] = @max(-0.5, @min(0.5, err[i + c * nb]));
    }
    if (silence) {
        for (0..c_stream * nb) |i| st.old_band_e[i] = -28.0;
    }

    st.prefilter_period = pf.pitch_index;
    st.prefilter_gain = pf.gain;
    st.prefilter_tapset = prefilter_tapset;
    if (cc == 2 and c_stream == 1) @memcpy(st.old_band_e[nb..], st.old_band_e[0..nb]);
    for (0..cc) |c| {
        for (0..start) |i| st.old_band_e[c * nb + i] = 0;
        for (end..nb) |i| st.old_band_e[c * nb + i] = 0;
    }
    if (transient or transient_got_disabled) {
        st.consec_transient += 1;
    } else {
        st.consec_transient = 0;
    }
    st.rng = enc.rng;
    enc.done();
    return @intCast(nb_compressed_bytes);
}
