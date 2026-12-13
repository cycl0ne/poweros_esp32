// SPDX-License-Identifier: MIT
//! The signal analysis the Opus encoder decides by: how tonal the sound
//! is, how likely it is music rather than speech, whether it holds sound
//! at all, and up to which band it reaches.
//!
//! **The input** is the packet's samples as they come, the channels
//! mixed into one and taken to 24 kHz by two all-pass sections - whose
//! other branch, the band above 12 kHz, gives that band's energy - and
//! gathered until 20 ms are there.
//!
//! **Each 20 ms** is a 480-point FFT of two windows 10 ms apart, one in
//! the real part and one in the imaginary. A bin's phase moves by the
//! same step from window to window for a steady tone, so the second
//! difference of its phase, taken whole turns apart, says how tonal the
//! bin is and how noisy. In 18 bands: the energies, how tonal each band
//! is and how steady over the last 8 frames, how loud against the band's
//! own floor and peak, how much a louder neighbour leaks into it - the
//! boost the band allocation gives it - and the highest band above the
//! noise floor and not masked by those below it (20 when the energy above
//! 12 kHz counts).
//!
//! **The network** (`tonality_mlp.zig`) takes 25 features - the cepstrum
//! of the band energies and how it changes, their deviations, how much
//! the spectrum varies, the tonality, activity, steadiness, the tilt of
//! the tonality, how often the frame is quiet - through a dense layer and
//! a gated recurrent one that remembers, into two outputs: the
//! probability that the frame is music, and that it is sound rather than
//! silence or noise.
//!
//! **A packet asks** for the analysis of its time: the frame nearest it,
//! its tonality the most of that and the next frames', its bandwidth the
//! widest around it, and the probability of music averaged over the
//! frames known since, each weighed by how much sound it holds; and the
//! least and most of that a switch between speech and music has to cross
//! now, so a coder changes where the sound is quiet rather than in its
//! middle. A frame of digital silence keeps the analysis of the one
//! before.

const mdct = @import("../mdct.zig");
const mlp = @import("tonality_mlp.zig");

/// The frames whose energies say how steady a band is.
const frames_kept = 8;
/// The bands the spectrum is measured in.
const tbands = 18;
/// The samples at 24 kHz held for the FFT: 30 ms.
const buf_size = 720;
/// Frames counted, past which the count no longer matters.
const count_max = 10000;
/// The frames' analyses kept, a ring.
const detect_size = 100;
/// The bands of the tonality's sum over the high frequencies.
const tonal_skip_bands = 9;
/// What a switch between speech and music costs while there is sound.
const transition_penalty = 10;
const max_neurons = 32;
/// The bands a frame says the leakage boost of.
pub const leak_bands = 19;
const leakage_offset: f32 = 2.5;
const leakage_slope: f32 = 2.0;

/// Where each band starts, in bins of 50 Hz at 24 kHz.
const band_edges = [tbands + 1]usize{ 4, 8, 12, 16, 20, 24, 28, 32, 40, 48, 56, 64, 80, 96, 112, 136, 160, 192, 240 };

/// The deviations of the features on average, taken off.
const std_feature_bias = [9]f32{ 5.684947, 3.475288, 1.770634, 1.599784, 3.773215, 2.163313, 1.260756, 1.116868, 1.918795 };

const pi: f64 = 3.14159265358979323846;
const pi4: f32 = @floatCast(pi * pi * pi * pi);
/// Radians to turns.
const turn: f32 = @floatCast(0.5 / pi);

/// The DCT of 8 rows over 16 bands: the cepstrum of the band energies.
const dct_table = [128]f32{
    0.250000,  0.250000,  0.250000,  0.250000,  0.250000,  0.250000,  0.250000,  0.250000,
    0.250000,  0.250000,  0.250000,  0.250000,  0.250000,  0.250000,  0.250000,  0.250000,
    0.351851,  0.338330,  0.311806,  0.273300,  0.224292,  0.166664,  0.102631,  0.034654,
    -0.034654, -0.102631, -0.166664, -0.224292, -0.273300, -0.311806, -0.338330, -0.351851,
    0.346760,  0.293969,  0.196424,  0.068975,  -0.068975, -0.196424, -0.293969, -0.346760,
    -0.346760, -0.293969, -0.196424, -0.068975, 0.068975,  0.196424,  0.293969,  0.346760,
    0.338330,  0.224292,  0.034654,  -0.166664, -0.311806, -0.351851, -0.273300, -0.102631,
    0.102631,  0.273300,  0.351851,  0.311806,  0.166664,  -0.034654, -0.224292, -0.338330,
    0.326641,  0.135299,  -0.135299, -0.326641, -0.326641, -0.135299, 0.135299,  0.326641,
    0.326641,  0.135299,  -0.135299, -0.326641, -0.326641, -0.135299, 0.135299,  0.326641,
    0.311806,  0.034654,  -0.273300, -0.338330, -0.102631, 0.224292,  0.351851,  0.166664,
    -0.166664, -0.351851, -0.224292, 0.102631,  0.338330,  0.273300,  -0.034654, -0.311806,
    0.293969,  -0.068975, -0.346760, -0.196424, 0.196424,  0.346760,  0.068975,  -0.293969,
    -0.293969, 0.068975,  0.346760,  0.196424,  -0.196424, -0.346760, -0.068975, 0.293969,
    0.273300,  -0.166664, -0.338330, 0.034654,  0.351851,  0.102631,  -0.311806, -0.224292,
    0.224292,  0.311806,  -0.102631, -0.351851, -0.034654, 0.338330,  0.166664,  -0.273300,
};

/// Half the FFT's window, rising: the other half mirrors it.
const analysis_window = [240]f32{
    0.000043, 0.000171, 0.000385, 0.000685, 0.001071, 0.001541, 0.002098, 0.002739,
    0.003466, 0.004278, 0.005174, 0.006156, 0.007222, 0.008373, 0.009607, 0.010926,
    0.012329, 0.013815, 0.015385, 0.017037, 0.018772, 0.020590, 0.022490, 0.024472,
    0.026535, 0.028679, 0.030904, 0.033210, 0.035595, 0.038060, 0.040604, 0.043227,
    0.045928, 0.048707, 0.051564, 0.054497, 0.057506, 0.060591, 0.063752, 0.066987,
    0.070297, 0.073680, 0.077136, 0.080665, 0.084265, 0.087937, 0.091679, 0.095492,
    0.099373, 0.103323, 0.107342, 0.111427, 0.115579, 0.119797, 0.124080, 0.128428,
    0.132839, 0.137313, 0.141849, 0.146447, 0.151105, 0.155823, 0.160600, 0.165435,
    0.170327, 0.175276, 0.180280, 0.185340, 0.190453, 0.195619, 0.200838, 0.206107,
    0.211427, 0.216797, 0.222215, 0.227680, 0.233193, 0.238751, 0.244353, 0.250000,
    0.255689, 0.261421, 0.267193, 0.273005, 0.278856, 0.284744, 0.290670, 0.296632,
    0.302628, 0.308658, 0.314721, 0.320816, 0.326941, 0.333097, 0.339280, 0.345492,
    0.351729, 0.357992, 0.364280, 0.370590, 0.376923, 0.383277, 0.389651, 0.396044,
    0.402455, 0.408882, 0.415325, 0.421783, 0.428254, 0.434737, 0.441231, 0.447736,
    0.454249, 0.460770, 0.467298, 0.473832, 0.480370, 0.486912, 0.493455, 0.500000,
    0.506545, 0.513088, 0.519630, 0.526168, 0.532702, 0.539230, 0.545751, 0.552264,
    0.558769, 0.565263, 0.571746, 0.578217, 0.584675, 0.591118, 0.597545, 0.603956,
    0.610349, 0.616723, 0.623077, 0.629410, 0.635720, 0.642008, 0.648271, 0.654508,
    0.660720, 0.666903, 0.673059, 0.679184, 0.685279, 0.691342, 0.697372, 0.703368,
    0.709330, 0.715256, 0.721144, 0.726995, 0.732807, 0.738579, 0.744311, 0.750000,
    0.755647, 0.761249, 0.766807, 0.772320, 0.777785, 0.783203, 0.788573, 0.793893,
    0.799162, 0.804381, 0.809547, 0.814660, 0.819720, 0.824724, 0.829673, 0.834565,
    0.839400, 0.844177, 0.848895, 0.853553, 0.858151, 0.862687, 0.867161, 0.871572,
    0.875920, 0.880203, 0.884421, 0.888573, 0.892658, 0.896677, 0.900627, 0.904508,
    0.908321, 0.912063, 0.915735, 0.919335, 0.922864, 0.926320, 0.929703, 0.933013,
    0.936248, 0.939409, 0.942494, 0.945503, 0.948436, 0.951293, 0.954072, 0.956773,
    0.959396, 0.961940, 0.964405, 0.966790, 0.969096, 0.971321, 0.973465, 0.975528,
    0.977510, 0.979410, 0.981228, 0.982963, 0.984615, 0.986185, 0.987671, 0.989074,
    0.990393, 0.991627, 0.992778, 0.993844, 0.994826, 0.995722, 0.996534, 0.997261,
    0.997902, 0.998459, 0.998929, 0.999315, 0.999615, 0.999829, 0.999957, 1.000000,
};

/// What the analysis says of a frame.
pub const Info = struct {
    /// Whether there is an analysis: none before the first 20 ms.
    valid: bool = false,
    /// 0 to 1: how much of the sound is steady tones.
    tonality: f32 = 0,
    /// Whether the tones lie more in the high bands (above 0) or the low.
    tonality_slope: f32 = 0,
    /// How much of the spectrum is noise, 0 to 1.
    noisiness: f32 = 0,
    /// The noisiness and the loudness against each band's range.
    activity: f32 = 0,
    /// The probability that the sound is music, and the least and most a
    /// switch from speech to music, or from music to speech, has to cross
    /// to be made now.
    music_prob: f32 = 0,
    music_prob_min: f32 = 0,
    music_prob_max: f32 = 0,
    /// The bands up to which there is sound, 0 to 20: 12 or less is
    /// narrowband, 14 mediumband, 16 wideband, 18 superwideband.
    bandwidth: u32 = 0,
    /// The probability that the frame holds sound rather than silence or
    /// noise.
    activity_probability: f32 = 0,
    /// The energy below 3.2 kHz over that above, at most 1: how much of
    /// the sound a pitch can explain.
    max_pitch_ratio: f32 = 0,
    /// Each band's boost against what its neighbours leak, in 64ths of a
    /// step of the band energies.
    leak_boost: [leak_bands]u8 = @splat(0),
};

/// The room a frame is worked in, off the task's stack.
const Scratch = struct {
    fft_in: [480][2]f32 = @splat(.{ 0, 0 }),
    fft_out: [480][2]f32 = @splat(.{ 0, 0 }),
    tonality: [240]f32 = @splat(0),
    noisiness: [240]f32 = @splat(0),
    tonality2: [240]f32 = @splat(0),
    /// A frame's samples at 48 kHz, mixed into one channel.
    mixed: [960]f32 = @splat(0),
};

/// An analysis of a stream at 48 kHz, from its first packet.
pub const Analysis = struct {
    /// Each bin's phase, its step and its second difference squared
    /// twice, in turns, from the last window.
    angle: [240]f32 = @splat(0),
    d_angle: [240]f32 = @splat(0),
    d2_angle: [240]f32 = @splat(0),
    /// The samples at 24 kHz, `mem_fill` of them.
    inmem: [buf_size]f32 = @splat(0),
    mem_fill: usize = 0,
    /// The last frame's tonality of each band, its tonality and its
    /// bandwidth.
    prev_band_tonality: [tbands]f32 = @splat(0),
    prev_tonality: f32 = 0,
    prev_bandwidth: u32 = 0,
    /// The last frames' band energies and their logarithms, a ring.
    energy: [frames_kept][tbands]f32 = @splat(@splat(0)),
    log_energy: [frames_kept][tbands]f32 = @splat(@splat(0)),
    /// Each band's floor and peak, followed slowly.
    low_e: [tbands]f32 = @splat(0),
    high_e: [tbands]f32 = @splat(0),
    /// Each band's energy, decaying 2.2 dB a second, for the bandwidth.
    mean_e: [tbands + 1]f32 = @splat(0),
    /// The cepstra of the last four frames, and their mean.
    mem: [32]f32 = @splat(0),
    cmean: [8]f32 = @splat(0),
    /// The features' mean squares, for their deviations.
    feature_var: [9]f32 = @splat(0),
    /// The loudest frame, decaying, and how often a frame lies 30 dB under it.
    e_tracker: f32 = 0,
    low_e_count: f32 = 0,
    /// Where the next frame's energies go in `energy`.
    e_count: usize = 0,
    /// The frames analysed, up to `count_max`.
    count: u32 = 0,
    /// Where the next packet's analysis starts in it: below 0 by the
    /// sample an odd packet left, 0 for the even ones a stream has.
    analysis_offset: i32 = 0,
    /// Where the next frame's analysis goes, where a packet reads, and the
    /// 2.5 ms steps of that frame it has read.
    write_pos: i32 = 0,
    read_pos: i32 = 0,
    read_subframe: i32 = 0,
    /// The energy above 12 kHz of the samples gathered.
    hp_ener_accum: f32 = 0,
    /// Whether the first samples have come: the FFT's first window starts
    /// on 10 ms of silence.
    initialized: bool = false,
    /// What the network's recurrent layer remembers.
    rnn_state: [max_neurons]f32 = @splat(0),
    /// The all-pass sections' memory.
    downmix_state: [3]f32 = @splat(0),
    /// Each frame's analysis, a ring from `read_pos` to `write_pos`.
    history: [detect_size]Info = @splat(.{}),
    /// The read position before the last `run`.
    read_pos_before: i32 = 0,
    read_subframe_before: i32 = 0,
    /// The room a frame is worked in.
    scratch: Scratch = .{},

    /// Ready for a stream at 48 kHz.
    pub fn init(a: *Analysis) void {
        a.reset();
    }

    /// Everything heard forgotten, as for a stream that starts over:
    /// every field 0, cleared in place.
    pub fn reset(a: *Analysis) void {
        const bytes: [*]u8 = @ptrCast(a);
        @memset(bytes[0..@sizeOf(Analysis)], 0);
    }

    /// The packet's samples (`frame_size` a channel, 48 kHz, `channels`
    /// interleaved, at 16-bit scale) analysed, each 20 ms they complete,
    /// and what the analysis says of the packet's time. `lsb_depth` is
    /// the bits the samples have: what lies under their last is silence.
    pub fn run(a: *Analysis, pcm: [*]const f32, frame_size: u32, channels: u32, lsb_depth: u32) Info {
        a.read_pos_before = a.read_pos;
        a.read_subframe_before = a.read_subframe;
        var analysis_frame_size: i32 = @intCast(frame_size);
        analysis_frame_size -= analysis_frame_size & 1;
        analysis_frame_size = @min((detect_size - 5) * 48000 / 50, analysis_frame_size);
        var pcm_len = analysis_frame_size - a.analysis_offset;
        var offset = a.analysis_offset;
        while (pcm_len > 0) {
            tonalityAnalysis(a, pcm, @min(960, pcm_len), offset, channels, lsb_depth);
            offset += 960;
            pcm_len -= 960;
        }
        a.analysis_offset = analysis_frame_size - @as(i32, @intCast(frame_size));
        return a.info(frame_size);
    }

    /// The read position put back where it was before the last `run`, so
    /// a packet of several frames can ask `info` for each in turn.
    pub fn rewind(a: *Analysis) void {
        a.read_pos = a.read_pos_before;
        a.read_subframe = a.read_subframe_before;
    }

    /// What the analysis says of the next `len` samples a channel at
    /// 48 kHz, and the read position moved past them.
    pub fn info(a: *Analysis, len: u32) Info {
        var pos = a.read_pos;
        var curr_lookahead = a.write_pos - a.read_pos;
        if (curr_lookahead < 0) curr_lookahead += detect_size;

        a.read_subframe += @intCast(len / 120);
        while (a.read_subframe >= 8) {
            a.read_subframe -= 8;
            a.read_pos += 1;
        }
        if (a.read_pos >= detect_size) a.read_pos -= detect_size;

        // A long frame looks at its second analysis rather than its first.
        if (len > 960 and pos != a.write_pos) {
            pos += 1;
            if (pos == detect_size) pos = 0;
        }
        if (pos == a.write_pos) pos -= 1;
        if (pos < 0) pos = detect_size - 1;
        const pos0 = pos;
        var out = a.history[@intCast(pos)];
        if (!out.valid) return out;
        var tonality_max = out.tonality;
        var tonality_avg = out.tonality;
        var tonality_count: i32 = 1;
        // The widest band of the frames around it, to be safe.
        var bandwidth_span: i32 = 6;
        // The tonality of the frames after it, which the detector is late for.
        for (0..3) |_| {
            pos += 1;
            if (pos == detect_size) pos = 0;
            if (pos == a.write_pos) break;
            const next = &a.history[@intCast(pos)];
            tonality_max = @max(tonality_max, next.tonality);
            tonality_avg += next.tonality;
            tonality_count += 1;
            out.bandwidth = @max(out.bandwidth, next.bandwidth);
            bandwidth_span -= 1;
        }
        pos = pos0;
        var looked: i32 = 0;
        while (looked < bandwidth_span) : (looked += 1) {
            pos -= 1;
            if (pos < 0) pos = detect_size - 1;
            if (pos == a.write_pos) break;
            out.bandwidth = @max(out.bandwidth, a.history[@intCast(pos)].bandwidth);
        }
        out.tonality = @max(tonality_avg / @as(f32, @floatFromInt(tonality_count)), tonality_max - 0.2);

        // The music probability's detector is some 5 frames late, the
        // activity's one: with look-ahead enough, frames that much later.
        var mpos = pos0;
        var vpos = pos0;
        if (curr_lookahead > 15) {
            mpos += 5;
            if (mpos >= detect_size) mpos -= detect_size;
            vpos += 1;
            if (vpos >= detect_size) vpos -= detect_size;
        }

        // The threshold for which switching now is the best place: the
        // least over every later switch k of the music probabilities up to
        // k, weighed by their activity, plus the penalty of switching
        // while the sound is active, and the most the other way round.
        var prob_min: f32 = 1;
        var prob_max: f32 = 0;
        const vad_prob = a.history[@intCast(vpos)].activity_probability;
        var prob_count: f32 = @max(0.1, vad_prob);
        var prob_avg: f32 = @max(0.1, vad_prob) * a.history[@intCast(mpos)].music_prob;
        while (true) {
            mpos += 1;
            if (mpos == detect_size) mpos = 0;
            if (mpos == a.write_pos) break;
            vpos += 1;
            if (vpos == detect_size) vpos = 0;
            if (vpos == a.write_pos) break;
            const pos_vad = a.history[@intCast(vpos)].activity_probability;
            prob_min = @min((prob_avg - transition_penalty * (vad_prob - pos_vad)) / prob_count, prob_min);
            prob_max = @max((prob_avg + transition_penalty * (vad_prob - pos_vad)) / prob_count, prob_max);
            prob_count += @max(0.1, pos_vad);
            prob_avg += @max(0.1, pos_vad) * a.history[@intCast(mpos)].music_prob;
        }
        out.music_prob = prob_avg / prob_count;
        prob_min = @min(prob_avg / prob_count, prob_min);
        prob_max = @max(prob_avg / prob_count, prob_max);
        prob_min = @max(prob_min, 0);
        prob_max = @min(prob_max, 1);

        // Little look-ahead: the least and most of the frames before as
        // well, biased against switching on active sound.
        if (curr_lookahead < 10) {
            var pmin = prob_min;
            var pmax = prob_max;
            pos = pos0;
            const back = @min(@as(i32, @intCast(a.count)) - 1, 15);
            var i: i32 = 0;
            while (i < back) : (i += 1) {
                pos -= 1;
                if (pos < 0) pos = detect_size - 1;
                pmin = @min(pmin, a.history[@intCast(pos)].music_prob);
                pmax = @max(pmax, a.history[@intCast(pos)].music_prob);
            }
            pmin = @max(0, pmin - 0.1 * vad_prob);
            pmax = @min(1, pmax + 0.1 * vad_prob);
            const ahead: f32 = @floatFromInt(curr_lookahead);
            prob_min += (1 - 0.1 * ahead) * (pmin - prob_min);
            prob_max += (1 - 0.1 * ahead) * (pmax - prob_max);
        }
        out.music_prob_min = prob_min;
        out.music_prob_max = prob_max;
        return out;
    }
};

/// Two all-pass sections halve the rate of `in` into `out`; the other
/// branch, the band above a quarter of the rate: its energy.
fn downsampleHighpass(state: *[3]f32, out: [*]f32, in: []const f32) f32 {
    var hp_ener: f32 = 0;
    for (0..in.len / 2) |k| {
        var sample = in[2 * k];
        // The even sample's section.
        var delta = sample - state[0];
        var turned = 0.6074371 * delta;
        var low = state[0] + turned;
        state[0] = sample + turned;
        var high = low;
        sample = in[2 * k + 1];
        // The odd sample's, added; and its mirror, subtracted.
        delta = sample - state[1];
        turned = 0.15063 * delta;
        low = low + state[1];
        low = low + turned;
        state[1] = sample + turned;
        delta = -sample - state[2];
        turned = 0.15063 * delta;
        high = high + state[2];
        high = high + turned;
        state[2] = -sample + turned;
        hp_ener += high * high;
        out[k] = 0.5 * low;
    }
    return hp_ener;
}

/// `subframe` samples at 24 kHz from `offset` on (both counted at
/// 24 kHz) out of `pcm`'s channels mixed and scaled to 1.0, into `out`:
/// the energy above 12 kHz of them.
fn downmixAndResample(a: *Analysis, pcm: [*]const f32, out: [*]f32, subframe_24k: usize, offset_24k: usize, channels: u32) f32 {
    if (subframe_24k == 0) return 0;
    const subframe = 2 * subframe_24k;
    const offset = 2 * offset_24k;
    const mixed = a.scratch.mixed[0..subframe];
    for (mixed, 0..) |*sample, j| sample.* = pcm[(j + offset) * channels];
    for (1..channels) |c| {
        for (mixed, 0..) |*sample, j| sample.* += pcm[(j + offset) * channels + c];
    }
    var scale: f32 = 1.0 / 32768.0;
    scale /= @floatFromInt(channels);
    for (mixed) |*sample| sample.* *= scale;
    return downsampleHighpass(&a.downmix_state, out, mixed);
}

/// Whether nothing in `samples` lies above the last of `lsb_depth` bits.
fn isDigitalSilence(samples: []const f32, lsb_depth: u32) bool {
    var maxval: f32 = 0;
    var minval: f32 = 0;
    for (samples) |sample| {
        maxval = @max(maxval, sample);
        minval = @min(minval, sample);
    }
    const sample_max = @max(maxval, -minval);
    return sample_max <= 1.0 / @as(f32, @floatFromInt(@as(u32, 1) << @intCast(lsb_depth)));
}

/// atan2(y, x), to within some 1e-4 radian.
fn fastAtan2(y: f32, x: f32) f32 {
    const ca: f32 = 0.43157974;
    const cb: f32 = 0.67848403;
    const cc: f32 = 0.08595542;
    const quarter: f32 = @as(f32, 3.141592653) / 2;
    const x2 = x * x;
    const y2 = y * y;
    // Too small to matter.
    if (x2 + y2 < 1e-18) return 0;
    if (x2 < y2) {
        const den = (y2 + cb * x2) * (y2 + cc * x2);
        return -x * y * (y2 + ca * x2) / den + (if (y < 0) -quarter else quarter);
    }
    const den = (x2 + cb * y2) * (x2 + cc * y2);
    return x * y * (x2 + ca * y2) / den + (if (y < 0) -quarter else quarter) - (if (x * y < 0) -quarter else quarter);
}

/// `x` rounded to the nearest whole number, halves to the even one.
fn roundEven(x: f32) f32 {
    if (@abs(x - @trunc(x)) == 0.5) return 2 * @round(x * 0.5);
    return @round(x);
}

/// The natural logarithm and log10 of `x`, worked in double precision.
fn logOf(x: f32) f32 {
    return @floatCast(@log(@as(f64, x)));
}

fn log10Of(x: f32) f32 {
    return @floatCast(@log10(@as(f64, x)));
}

/// The energy of bin `i` of a two-window FFT: both windows' parts.
inline fn binEnergy(spectrum: *const [480][2]f32, i: usize) f32 {
    const low = spectrum[i];
    const high = spectrum[480 - i];
    return low[0] * low[0] + high[0] * high[0] + low[1] * low[1] + high[1] * high[1];
}

/// One frame of up to 20 ms (`len` samples a channel at 48 kHz from
/// `offset` in `pcm`) taken in; once 20 ms are there, analysed into the
/// next `history` slot.
fn tonalityAnalysis(a: *Analysis, pcm: [*]const f32, len_48k: i32, offset_48k: i32, channels: u32, lsb_depth: u32) void {
    const fft_size = 480;
    const half = 240;
    const work = &a.scratch;
    if (!a.initialized) {
        a.mem_fill = 240;
        a.initialized = true;
    }
    const alpha = 1.0 / @as(f32, @floatFromInt(@min(10, 1 + a.count)));
    const alpha_e = 1.0 / @as(f32, @floatFromInt(@min(25, 1 + a.count)));
    // The noise floor's decay for the bandwidth: -2.2 dB a second.
    var alpha_e2 = 1.0 / @as(f32, @floatFromInt(@min(100, 1 + a.count)));
    if (a.count <= 1) alpha_e2 = 1;

    // At 24 kHz from here on.
    const len: usize = @intCast(@divTrunc(len_48k, 2));
    const offset: usize = @intCast(@divTrunc(offset_48k, 2));
    a.hp_ener_accum += downmixAndResample(a, pcm, @as([*]f32, &a.inmem) + a.mem_fill, @min(len, buf_size - a.mem_fill), offset, channels);
    if (a.mem_fill + len < buf_size) {
        a.mem_fill += len;
        // Not enough for an analysis yet.
        return;
    }
    const hp_ener = a.hp_ener_accum;
    const info = &a.history[@intCast(a.write_pos)];
    a.write_pos += 1;
    if (a.write_pos >= detect_size) a.write_pos -= detect_size;

    const is_silence = isDigitalSilence(&a.inmem, lsb_depth);

    // The first 20 ms windowed into the real part, the last into the
    // imaginary.
    for (0..half) |i| {
        const weight = analysis_window[i];
        work.fft_in[i] = .{ weight * a.inmem[i], weight * a.inmem[half + i] };
        work.fft_in[fft_size - i - 1] = .{ weight * a.inmem[fft_size - i - 1], weight * a.inmem[fft_size + half - i - 1] };
    }
    for (0..240) |i| a.inmem[i] = a.inmem[buf_size - 240 + i];
    const remaining = len - (buf_size - a.mem_fill);
    a.hp_ener_accum = downmixAndResample(a, pcm, @as([*]f32, &a.inmem) + 240, remaining, offset + buf_size - a.mem_fill, channels);
    a.mem_fill = 240 + remaining;
    if (is_silence) {
        // Silence keeps the analysis of before.
        var prev_pos = a.write_pos - 2;
        if (prev_pos < 0) prev_pos += detect_size;
        info.* = a.history[@intCast(prev_pos)];
        return;
    }
    mdct.fft480(&work.fft_in, &work.fft_out);
    const out = &work.fft_out;
    // Any NaN in makes every output one.
    if (out[0][0] != out[0][0]) {
        info.valid = false;
        return;
    }

    // Each bin's phase in both windows, and how far its second difference
    // lies from a whole turn.
    const angle = &a.angle;
    const d_angle = &a.d_angle;
    const d2_angle = &a.d2_angle;
    const tonality = &work.tonality;
    const noisiness = &work.noisiness;
    const tonality2 = &work.tonality2;
    for (1..half) |i| {
        const x1r = out[i][0] + out[fft_size - i][0];
        const x1i = out[i][1] - out[fft_size - i][1];
        const x2r = out[i][1] + out[fft_size - i][1];
        const x2i = out[fft_size - i][0] - out[i][0];

        const angle1 = turn * fastAtan2(x1i, x1r);
        const step1 = angle1 - angle[i];
        const bend1 = step1 - d_angle[i];

        const angle2 = turn * fastAtan2(x2i, x2r);
        const step2 = angle2 - angle1;
        const bend2 = step2 - step1;

        var mod1 = bend1 - roundEven(bend1);
        noisiness[i] = @abs(mod1);
        mod1 *= mod1;
        mod1 *= mod1;

        var mod2 = bend2 - roundEven(bend2);
        noisiness[i] += @abs(mod2);
        mod2 *= mod2;
        mod2 *= mod2;

        const avg_mod = 0.25 * (d2_angle[i] + mod1 + 2 * mod2);
        // Two frames late, but reliable.
        tonality[i] = 1.0 / (1.0 + 40.0 * 16.0 * pi4 * avg_mod) - 0.015;
        // At once, but less reliable.
        tonality2[i] = 1.0 / (1.0 + 40.0 * 16.0 * pi4 * mod2) - 0.015;

        angle[i] = angle2;
        d_angle[i] = step2;
        d2_angle[i] = mod2;
    }
    for (2..half - 1) |i| {
        const neighbours = @min(tonality2[i], @max(tonality2[i - 1], tonality2[i + 1]));
        tonality[i] = 0.9 * @max(tonality[i], neighbours - 0.1);
    }

    var frame_tonality: f32 = 0;
    var max_frame_tonality: f32 = 0;
    info.activity = 0;
    var frame_noisiness: f32 = 0;
    var frame_stationarity: f32 = 0;
    if (a.count == 0) {
        for (0..tbands) |b| {
            a.low_e[b] = 1e10;
            a.high_e[b] = -1e10;
        }
    }
    var relative_e: f32 = 0;
    var frame_loudness: f32 = 0;
    var band_log2: [tbands + 1]f32 = undefined;
    var log_e: [tbands]f32 = undefined;
    var band_tonality: [tbands]f32 = undefined;
    var slope: f32 = 0;
    // The first band's energy holds the DC, specially.
    {
        const x1r = 2 * out[0][0];
        const x2r = 2 * out[0][1];
        var dc_energy = x1r * x1r + x2r * x2r;
        for (1..4) |i| dc_energy += binEnergy(out, i);
        band_log2[0] = @as(f32, 0.5) * @as(f32, 1.442695) * logOf(dc_energy + 1e-10);
    }
    for (0..tbands) |b| {
        var band_energy: f32 = 0;
        var tonal_e: f32 = 0;
        var noise_e: f32 = 0;
        for (band_edges[b]..band_edges[b + 1]) |i| {
            const bin_e = binEnergy(out, i);
            band_energy += bin_e;
            tonal_e += bin_e * @max(0, tonality[i]);
            noise_e += bin_e * 2.0 * (0.5 - noisiness[i]);
        }
        // Energies that would make NaNs later.
        if (!(band_energy < 1e9) or band_energy != band_energy) {
            info.valid = false;
            return;
        }

        a.energy[a.e_count][b] = band_energy;
        frame_noisiness += noise_e / (1e-15 + band_energy);

        frame_loudness += @sqrt(band_energy + 1e-10);
        log_e[b] = logOf(band_energy + 1e-10);
        band_log2[b + 1] = @as(f32, 0.5) * @as(f32, 1.442695) * logOf(band_energy + 1e-10);
        a.log_energy[a.e_count][b] = log_e[b];
        if (a.count == 0) {
            a.high_e[b] = log_e[b];
            a.low_e[b] = log_e[b];
        }
        if (@as(f64, a.high_e[b]) > @as(f64, a.low_e[b]) + 7.5) {
            if (a.high_e[b] - log_e[b] > log_e[b] - a.low_e[b]) {
                a.high_e[b] -= 0.01;
            } else {
                a.low_e[b] += 0.01;
            }
        }
        if (log_e[b] > a.high_e[b]) {
            a.high_e[b] = log_e[b];
            a.low_e[b] = @max(a.high_e[b] - 15, a.low_e[b]);
        } else if (log_e[b] < a.low_e[b]) {
            a.low_e[b] = log_e[b];
            a.high_e[b] = @min(a.low_e[b] + 15, a.high_e[b]);
        }
        relative_e += (log_e[b] - a.low_e[b]) / (1e-5 + (a.high_e[b] - a.low_e[b]));

        // How steady the band is over the frames kept.
        var sum_amplitude: f32 = 0;
        var sum_energy: f32 = 0;
        for (0..frames_kept) |i| {
            sum_amplitude += @sqrt(a.energy[i][b]);
            sum_energy += a.energy[i][b];
        }
        const spread: f32 = @floatCast(@sqrt(1e-15 + @as(f64, frames_kept * sum_energy)));
        var stationarity = @min(0.99, sum_amplitude / spread);
        stationarity *= stationarity;
        stationarity *= stationarity;
        frame_stationarity += stationarity;
        band_tonality[b] = @max(tonal_e / (1e-15 + band_energy), stationarity * a.prev_band_tonality[b]);
        // The tonality summed over the last bands.
        frame_tonality += band_tonality[b];
        if (b >= tbands - tonal_skip_bands) frame_tonality -= band_tonality[b - (tbands - tonal_skip_bands)];
        const from_top: f32 = @floatFromInt(@as(i32, @intCast(b)) - tbands);
        max_frame_tonality = @max(max_frame_tonality, (1.0 + 0.03 * from_top) * frame_tonality);
        slope += band_tonality[b] * @as(f32, @floatFromInt(@as(i32, @intCast(b)) - 8));
        a.prev_band_tonality[b] = band_tonality[b];
    }

    // What the louder neighbours leak into each band in the analysis, and
    // what its noise would leak into theirs in the synthesis.
    var leakage_from: [tbands + 1]f32 = undefined;
    var leakage_to: [tbands + 1]f32 = undefined;
    leakage_from[0] = band_log2[0];
    leakage_to[0] = band_log2[0] - leakage_offset;
    for (1..tbands + 1) |b| {
        const leak_slope = leakage_slope * @as(f32, @floatFromInt(band_edges[b] - band_edges[b - 1])) / 4;
        leakage_from[b] = @min(leakage_from[b - 1] + leak_slope, band_log2[b]);
        leakage_to[b] = @max(leakage_to[b - 1] - leak_slope, band_log2[b] - leakage_offset);
    }
    var down: usize = tbands - 1;
    while (down > 0) {
        down -= 1;
        const b = down;
        const leak_slope = leakage_slope * @as(f32, @floatFromInt(band_edges[b + 1] - band_edges[b])) / 4;
        leakage_from[b] = @min(leakage_from[b + 1] + leak_slope, leakage_from[b]);
        leakage_to[b] = @max(leakage_to[b + 1] - leak_slope, leakage_to[b]);
    }
    for (0..tbands + 1) |b| {
        const boost = @max(0, leakage_to[b] - band_log2[b]) + @max(0, band_log2[b] - (leakage_from[b] + leakage_offset));
        const steps: i32 = @intFromFloat(@floor(0.5 + @as(f64, 64.0 * boost)));
        info.leak_boost[b] = @intCast(@min(255, steps));
    }

    // How far each kept frame's spectrum lies from its nearest.
    var spec_variability: f32 = 0;
    for (0..frames_kept) |i| {
        var mindist: f32 = 1e15;
        for (0..frames_kept) |j| {
            var dist: f32 = 0;
            for (0..tbands) |k| {
                const diff = a.log_energy[i][k] - a.log_energy[j][k];
                dist += diff * diff;
            }
            if (j != i) mindist = @min(mindist, dist);
        }
        spec_variability += mindist;
    }
    spec_variability = @sqrt(spec_variability / frames_kept / tbands);

    // The bandwidth: the highest band above the noise floor of the samples'
    // depth, within 90 dB of the loudest, and not masked by those below.
    var bandwidth_mask: f32 = 0;
    var bandwidth: u32 = 0;
    var max_e: f32 = 0;
    var noise_floor = 5.7e-4 / @as(f32, @floatFromInt(@as(u32, 1) << @intCast(@max(8, lsb_depth) - 8)));
    noise_floor *= noise_floor;
    var below_max_pitch: f32 = 0;
    var above_max_pitch: f32 = 0;
    var is_masked: [tbands + 1]bool = undefined;
    for (0..tbands) |b| {
        var band_energy: f32 = 0;
        const band_start = band_edges[b];
        const band_end = band_edges[b + 1];
        for (band_start..band_end) |i| band_energy += binEnergy(out, i);
        max_e = @max(max_e, band_energy);
        if (band_start < 64) {
            below_max_pitch += band_energy;
        } else {
            above_max_pitch += band_energy;
        }
        a.mean_e[b] = @max((1 - alpha_e2) * a.mean_e[b], band_energy);
        const held = @max(band_energy, a.mean_e[b]);
        const width: f32 = @floatFromInt(band_end - band_start);
        if (band_energy * 1e9 > max_e and (held > 3 * noise_floor * width or band_energy > noise_floor * width)) bandwidth = @intCast(b + 1);
        const mask_level: f32 = if (a.prev_bandwidth >= b + 1) 0.01 else 0.05;
        is_masked[b] = band_energy < mask_level * bandwidth_mask;
        // A follower falling 13 dB a band: the spreading of masking.
        bandwidth_mask = @max(0.05 * bandwidth_mask, band_energy);
    }
    // The last two bands have no spectrum, only the energy above 12 kHz,
    // to which the high-pass leaks some of the lows: a higher threshold.
    {
        const b = tbands;
        const high_energy = hp_ener * (1.0 / @as(f32, 60 * 60));
        const noise_ratio: f32 = if (a.prev_bandwidth == 20) 10 else 30;
        above_max_pitch += high_energy;
        a.mean_e[b] = @max((1 - alpha_e2) * a.mean_e[b], high_energy);
        const held = @max(high_energy, a.mean_e[b]);
        if (held > 3 * noise_ratio * noise_floor * 160 or high_energy > noise_ratio * noise_floor * 160) bandwidth = 20;
        const mask_level: f32 = if (a.prev_bandwidth == 20) 0.01 else 0.05;
        is_masked[b] = high_energy < mask_level * bandwidth_mask;
    }
    info.max_pitch_ratio = if (above_max_pitch > below_max_pitch) below_max_pitch / above_max_pitch else 1;
    // The aliasing of the resampling can leave a little energy in the
    // first band cut: a masked last band does not count.
    if (bandwidth == 20 and is_masked[tbands]) {
        bandwidth -= 2;
    } else if (bandwidth > 0 and bandwidth <= tbands and is_masked[bandwidth - 1]) {
        bandwidth -= 1;
    }
    if (a.count <= 2) bandwidth = 20;
    frame_loudness = 20 * log10Of(frame_loudness);
    a.e_tracker = @max(a.e_tracker - 0.003, frame_loudness);
    a.low_e_count *= (1 - alpha_e);
    if (frame_loudness < a.e_tracker - 30) a.low_e_count += alpha_e;

    // The cepstrum of the band energies, and of the bands' middles.
    var bfcc: [8]f32 = undefined;
    var mid_e: [8]f32 = undefined;
    for (0..8) |i| {
        var sum: f32 = 0;
        for (0..16) |b| sum += dct_table[i * 16 + b] * log_e[b];
        bfcc[i] = sum;
    }
    for (0..8) |i| {
        var sum: f32 = 0;
        for (0..16) |b| sum += dct_table[i * 16 + b] * 0.5 * (a.high_e[b] + a.low_e[b]);
        mid_e[i] = sum;
    }

    frame_stationarity /= tbands;
    relative_e /= tbands;
    if (a.count < 10) relative_e = 0.5;
    frame_noisiness /= tbands;
    info.activity = frame_noisiness + (1 - frame_noisiness) * relative_e;
    frame_tonality = max_frame_tonality / (tbands - tonal_skip_bands);
    frame_tonality = @max(frame_tonality, a.prev_tonality * 0.8);
    a.prev_tonality = frame_tonality;

    slope /= 8 * 8;
    info.tonality_slope = slope;

    a.e_count = (a.e_count + 1) % frames_kept;
    a.count = @min(a.count + 1, count_max);
    info.tonality = frame_tonality;

    // The features: the cepstrum's change over four frames, its mean
    // taken off, its first and second differences, their deviations.
    var features: [25]f32 = undefined;
    const mem = &a.mem;
    for (0..4) |i| features[i] = -0.12299 * (bfcc[i] + mem[i + 24]) + 0.49195 * (mem[i] + mem[i + 16]) + 0.69693 * mem[i + 8] - 1.4349 * a.cmean[i];
    for (0..4) |i| a.cmean[i] = (1 - alpha) * a.cmean[i] + alpha * bfcc[i];
    for (0..4) |i| features[4 + i] = 0.63246 * (bfcc[i] - mem[i + 24]) + 0.31623 * (mem[i] - mem[i + 16]);
    for (0..3) |i| features[8 + i] = 0.53452 * (bfcc[i] + mem[i + 24]) - 0.26726 * (mem[i] + mem[i + 16]) - 0.53452 * mem[i + 8];
    if (a.count > 5) {
        for (0..9) |i| a.feature_var[i] = (1 - alpha) * a.feature_var[i] + alpha * features[i] * features[i];
    }
    for (0..4) |i| features[i] = bfcc[i] - mid_e[i];
    for (0..8) |i| {
        mem[i + 24] = mem[i + 16];
        mem[i + 16] = mem[i + 8];
        mem[i + 8] = mem[i];
        mem[i] = bfcc[i];
    }
    for (0..9) |i| features[11 + i] = @sqrt(a.feature_var[i]) - std_feature_bias[i];
    // The spectrum's variability takes the place of the last deviation
    // but one.
    features[18] = spec_variability - 0.78;
    features[20] = info.tonality - 0.154723;
    features[21] = info.activity - 0.724643;
    features[22] = frame_stationarity - 0.743717;
    features[23] = info.tonality_slope + 0.069216;
    features[24] = a.low_e_count - 0.067930;

    var layer_out: [max_neurons]f32 = undefined;
    var frame_probs: [2]f32 = undefined;
    dense(&mlp.dense_in, &layer_out, &features);
    gru(&mlp.gru, &a.rnn_state, &layer_out);
    dense(&mlp.dense_out, &frame_probs, &a.rnn_state);

    // The probability of speech or music rather than noise, and of music.
    info.activity_probability = frame_probs[1];
    info.music_prob = frame_probs[0];
    info.bandwidth = bandwidth;
    a.prev_bandwidth = bandwidth;
    info.noisiness = frame_noisiness;
    info.valid = true;
}

// --- the network -----------------------------------------------------------------

/// The weights' scale: a byte's 128 is 1.0.
const weights_scale: f32 = 1.0 / 128.0;

/// tanh(x), to within some 1e-4, by a rational function.
fn tansig(x: f32) f32 {
    const n0: f32 = 952.52801514;
    const n1: f32 = 96.39235687;
    const n2: f32 = 0.60863042;
    const d0: f32 = 952.72399902;
    const d1: f32 = 413.36801147;
    const d2: f32 = 11.88600922;
    const x2 = x * x;
    var num = (n2 * x2 + n1) * x2 + n0;
    const den = (d2 * x2 + d1) * x2 + d0;
    num = num * x / den;
    return @max(-1, @min(1, num));
}

fn sigmoid(x: f32) f32 {
    return 0.5 + 0.5 * tansig(0.5 * x);
}

/// `out[0..rows]` plus the weights times `input[0..cols]`, the weights of
/// an input `col_stride` apart.
fn gemmAccum(out: []f32, weights: []const i8, rows: usize, cols: usize, col_stride: usize, input: []const f32) void {
    for (0..rows) |i| {
        for (0..cols) |j| out[i] += @as(f32, @floatFromInt(weights[j * col_stride + i])) * input[j];
    }
}

/// A dense layer's outputs of `input`.
fn dense(layer: *const mlp.Dense, output: []f32, input: []const f32) void {
    const neurons = layer.neurons;
    for (0..neurons) |i| output[i] = @floatFromInt(layer.bias[i]);
    gemmAccum(output, layer.weights, neurons, layer.inputs, neurons, input);
    for (0..neurons) |i| output[i] *= weights_scale;
    if (layer.sigmoid) {
        for (0..neurons) |i| output[i] = sigmoid(output[i]);
    } else {
        for (0..neurons) |i| output[i] = tansig(output[i]);
    }
}

/// A gated recurrent layer's `state` updated by `input`.
fn gru(layer: *const mlp.Gru, state: []f32, input: []const f32) void {
    const neurons = layer.neurons;
    const inputs = layer.inputs;
    const stride = 3 * neurons;
    var reset_state: [max_neurons]f32 = undefined;
    var update: [max_neurons]f32 = undefined;
    var reset_gate: [max_neurons]f32 = undefined;
    var candidate: [max_neurons]f32 = undefined;
    // The update gate.
    for (0..neurons) |i| update[i] = @floatFromInt(layer.bias[i]);
    gemmAccum(&update, layer.weights, neurons, inputs, stride, input);
    gemmAccum(&update, layer.recurrent, neurons, neurons, stride, state);
    for (0..neurons) |i| update[i] = sigmoid(weights_scale * update[i]);
    // The reset gate.
    for (0..neurons) |i| reset_gate[i] = @floatFromInt(layer.bias[neurons + i]);
    gemmAccum(&reset_gate, layer.weights[neurons..], neurons, inputs, stride, input);
    gemmAccum(&reset_gate, layer.recurrent[neurons..], neurons, neurons, stride, state);
    for (0..neurons) |i| reset_gate[i] = sigmoid(weights_scale * reset_gate[i]);
    // The output.
    for (0..neurons) |i| candidate[i] = @floatFromInt(layer.bias[2 * neurons + i]);
    for (0..neurons) |i| reset_state[i] = state[i] * reset_gate[i];
    gemmAccum(&candidate, layer.weights[2 * neurons ..], neurons, inputs, stride, input);
    gemmAccum(&candidate, layer.recurrent[2 * neurons ..], neurons, neurons, stride, &reset_state);
    for (0..neurons) |i| candidate[i] = update[i] * state[i] + (1 - update[i]) * tansig(weights_scale * candidate[i]);
    for (0..neurons) |i| state[i] = candidate[i];
}
