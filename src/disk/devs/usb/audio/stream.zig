// SPDX-License-Identifier: MIT
//! What uac.device reads in a USB audio function's descriptors, how it
//! puts a buffer of frames into packets, and how it takes the frames a
//! microphone's packets bring out of them: pure code, no bus.
//!
//! **A setting to play through** is an alternate setting of a streaming
//! interface with an isochronous OUT endpoint, linear PCM of type I, one
//! or two channels of 16, 24 or 32 bits, and the rate asked for among
//! its rates; of those an interface offers, two channels come before
//! one, then the narrowest samples (`findSetting`).
//!
//! **A setting to record from** is one with an isochronous IN endpoint
//! that carries the sound - not one that tells a rate back, which has a
//! refresh period - and no OUT endpoint for it, of the same PCM. A way
//! in has a mode for each rate its settings offer between 8 and 96 kHz:
//! each one a list names, or of a range the usual rates within it. Of
//! the settings that offer a rate the same order picks; 48 kHz comes
//! first, then the others from the highest down (`findInputModes`).
//!
//! **The function's control interface** is the one whose header names
//! the streaming interface, or else the first. **A stream's feature
//! unit** - mute and volume - is found on the way from the terminal the
//! setting is linked to: for a way out, from the terminal the stream
//! comes in by to the units fed by it, one after the other, through a
//! mixer or a selector, to the first feature unit (`findFeature`); for a
//! way in, from the terminal it goes out by back along each unit's first
//! source (`findInputFeature`).
//!
//! **A packet** is a millisecond's frames, or the interval's when the
//! endpoint asks less often: at a rate of whole frames a millisecond,
//! every packet is as long as the next.
//!
//! **An asynchronous endpoint** runs on the device's own clock and names
//! the IN endpoint of its setting that tells that clock's rate back
//! (bSynchAddress): samples a frame, 10.14 in three bytes, 16.16 in four
//! (`feedbackRate`).
//!
//! **A volume** is a gain - 0x10000 as played - and the feature unit's is
//! in 1/256 dB: the gain's level put within the unit's range, and the
//! gain left over for the mix where the range does not reach it
//! (`levelFor`). The log and the power of two are worked out in fixed
//! point, to a 65536th.
//!
//! **A microphone's packets** come as the device sends them, each as
//! long as its clock had frames ready: an asynchronous device's run fast
//! or slow by a frame now and then, a rate that is no whole number of
//! frames a millisecond - 44.1 kHz - comes 44 and 45 at a time, and the
//! frames are counted as they come. Each sample's top 16 bits are kept,
//! a one-channel device's on both sides of the frame. They go into a
//! source's ring (`Ring`), a buffer after the other; a transfer is
//! gathered (`gather`) until it is used up, or until the next frame
//! would fill a second buffer while the first is still not handed out -
//! where it stops, and goes on next time (`Cursor`). A packet the
//! controller lost is as many frames of silence as one brings, and the
//! frames the stream went without before a transfer as many again, so a
//! recording keeps its time.

const sdk = @import("sdk");
const d = sdk.usb.descriptors;
const usbhc = sdk.devices.usbhc;

/// A setting a stream can be played through, and what its endpoint and
/// format are.
pub const Setting = struct {
    interface: u8 = 0,
    alternate: u8 = 0,
    endpoint: u8 = 0,
    max_packet: u32 = 0,
    /// bInterval: 2^(n-1) frames.
    interval: u8 = 1,
    channels: u8 = 0,
    /// Bytes a sample takes, and how many bits of them are heard.
    bytes: u8 = 0,
    bits: u8 = 0,
    /// The endpoint takes its rate set (SET_CUR of UAC_EP_SAMPLING_FREQ).
    rate_control: bool = false,
    /// The terminal the interface is linked to.
    terminal: u8 = 0,
    /// The endpoint's synchronisation (USB_ENDPOINT_SYNC_*).
    sync: u8 = 0,
    /// An asynchronous endpoint's feedback endpoint, and the bytes of its
    /// packets; 0 for none.
    feedback: u8 = 0,
    feedback_packet: u32 = 0,

    /// Milliseconds between packets.
    pub fn intervalMs(setting: Setting) u32 {
        const exponent: u5 = @intCast(@min(@max(setting.interval, 1), 16) - 1);
        return @as(u32, 1) << exponent;
    }

    /// Bytes a frame takes.
    pub fn frameBytes(setting: Setting) u32 {
        return @as(u32, setting.channels) * setting.bytes;
    }
};

/// The feature unit a setting's stream goes through: its control
/// interface, its ID, and which channels (0 the master) have mute and
/// volume - a bit each.
pub const Feature = struct {
    interface: u8 = 0,
    unit: u8 = 0,
    mutes: u32 = 0,
    volumes: u32 = 0,
};

/// One alternate setting as the walk finds it, before it is judged.
const Candidate = struct {
    setting: Setting = .{},
    pcm: bool = false,
    type_i: bool = false,
    has_rate: bool = false,
    out_iso: bool = false,
    /// The OUT endpoint's bSynchAddress, the setting's isochronous IN
    /// endpoint and its packet size, and whether the endpoint seen last
    /// was the OUT one.
    synch_address: u8 = 0,
    in_endpoint: u8 = 0,
    in_packet: u32 = 0,
    last_out: bool = false,
    /// The IN endpoint that carries sound - its packet size, bInterval
    /// and synchronisation - whether its endpoint control takes a rate,
    /// and whether the endpoint seen last was it.
    in_data: bool = false,
    in_max_packet: u32 = 0,
    in_interval: u8 = 1,
    in_sync: u8 = 0,
    in_rate_control: bool = false,
    last_in: bool = false,
    /// The format type descriptor, for the rates it offers.
    format: []const u8 = &.{},
};

/// A candidate's setting, with its feedback endpoint when it is
/// asynchronous and names one the setting has.
fn settled(candidate: Candidate) Setting {
    var setting = candidate.setting;
    const named = candidate.synch_address;
    if (setting.sync == d.USB_ENDPOINT_SYNC_ASYNC and named & d.USB_DIR_IN != 0 and named == candidate.in_endpoint) {
        setting.feedback = named;
        setting.feedback_packet = candidate.in_packet;
    }
    return setting;
}

fn word(bytes: []const u8, at: usize) u16 {
    return @as(u16, bytes[at]) | @as(u16, bytes[at + 1]) << 8;
}

/// Whether an endpoint descriptor is one that carries sound: a refresh
/// period (bRefresh, in an audio endpoint's nine bytes) is a
/// synchronisation endpoint's.
fn carriesSound(endpoint: []const u8) bool {
    return endpoint.len < 9 or endpoint[7] == 0;
}

fn rateAt(bytes: []const u8, at: usize) u32 {
    return @as(u32, bytes[at]) | @as(u32, bytes[at + 1]) << 8 | @as(u32, bytes[at + 2]) << 16;
}

/// Whether a format type descriptor lists `rate`: between its two rates
/// when it gives a range (bSamFreqType 0), among them when it lists them.
fn listsRate(format: []const u8, rate: u32) bool {
    if (format.len < 8) return false;
    const count = format[7];
    if (count == 0) return format.len >= 14 and rateAt(format, 8) <= rate and rate <= rateAt(format, 11);
    var n: usize = 0;
    while (n < count and 8 + 3 * n + 3 <= format.len) : (n += 1) {
        if (rateAt(format, 8 + 3 * n) == rate) return true;
    }
    return false;
}

/// Whether a candidate plays at `rate`: everything there, and a packet
/// of the interval's frames fits the endpoint.
fn playable(candidate: Candidate, rate: u32) bool {
    const setting = candidate.setting;
    if (!candidate.pcm or !candidate.type_i or !candidate.has_rate or !candidate.out_iso) return false;
    if (setting.channels < 1 or setting.channels > 2) return false;
    if (setting.bytes < 2 or setting.bytes > 4) return false;
    if (rate % 1000 != 0) return false;
    return packetBytes(setting, rate) <= setting.max_packet;
}

/// Whether `a` is to be played through before `b`: two channels first,
/// then the fewer bytes.
fn better(a: Setting, b: Setting) bool {
    if (a.channels != b.channels) return a.channels > b.channels;
    return a.bytes < b.bytes;
}

/// The best setting of streaming interface `interface` in `config` (a
/// configuration descriptor and what follows it) that plays at `rate`,
/// or null.
pub fn findSetting(config: []const u8, interface: u8, rate: u32) ?Setting {
    var best: ?Setting = null;
    var current: ?Candidate = null;
    var at: usize = 0;
    while (at + 2 <= config.len) {
        const length = config[at];
        if (length < 2 or at + length > config.len) break;
        const here = config[at..][0..length];
        switch (here[1]) {
            d.USB_DT_INTERFACE => if (length >= 9) {
                if (current) |done| {
                    if (playable(done, rate) and (best == null or better(done.setting, best.?))) best = settled(done);
                }
                current = null;
                if (here[2] == interface and here[5] == d.USB_CLASS_AUDIO and here[6] == d.AUDIO_SUBCLASS_STREAMING) {
                    current = .{ .setting = .{ .interface = interface, .alternate = here[3] } };
                }
            },
            d.USB_DT_CS_INTERFACE, d.USB_DT_ENDPOINT, d.USB_DT_CS_ENDPOINT => if (current) |*candidate| note(candidate, here, rate),
            else => {},
        }
        at += length;
    }
    if (current) |done| {
        if (playable(done, rate) and (best == null or better(done.setting, best.?))) best = settled(done);
    }
    return best;
}

/// What a streaming interface's descriptor `here` says of the setting
/// being walked: its terminal and format, its endpoints, its endpoint
/// controls. `rate` is the one looked for, 0 for none.
fn note(candidate: *Candidate, here: []const u8, rate: u32) void {
    const length = here.len;
    switch (here[1]) {
        d.USB_DT_CS_INTERFACE => {
            if (length >= 7 and here[2] == d.UAC_AS_GENERAL) {
                candidate.setting.terminal = here[3];
                candidate.pcm = word(here, 5) == d.UAC_FORMAT_PCM;
            } else if (length >= 8 and here[2] == d.UAC_FORMAT_TYPE) {
                candidate.type_i = here[3] == d.UAC_FORMAT_TYPE_I;
                candidate.setting.channels = here[4];
                candidate.setting.bytes = here[5];
                candidate.setting.bits = here[6];
                candidate.has_rate = rate != 0 and listsRate(here, rate);
                candidate.format = here;
            }
        },
        d.USB_DT_ENDPOINT => {
            candidate.last_out = false;
            candidate.last_in = false;
            if (length < 7 or here[3] & d.USB_ENDPOINT_XFERTYPE_MASK != d.USB_ENDPOINT_XFER_ISOC) return;
            if (here[2] & d.USB_DIR_IN == 0) {
                if (!carriesSound(here)) return;
                candidate.out_iso = true;
                candidate.last_out = true;
                candidate.setting.endpoint = here[2];
                candidate.setting.max_packet = word(here, 4) & 0x7FF;
                candidate.setting.interval = here[6];
                candidate.setting.sync = here[3] & d.USB_ENDPOINT_SYNCTYPE_MASK;
                // An audio endpoint's descriptor is nine bytes.
                candidate.synch_address = if (length >= 9) here[8] else 0;
                return;
            }
            candidate.in_endpoint = here[2];
            candidate.in_packet = word(here, 4) & 0x7FF;
            if (candidate.in_data or !carriesSound(here)) return;
            candidate.in_data = true;
            candidate.last_in = true;
            candidate.in_max_packet = candidate.in_packet;
            candidate.in_interval = here[6];
            candidate.in_sync = here[3] & d.USB_ENDPOINT_SYNCTYPE_MASK;
        },
        d.USB_DT_CS_ENDPOINT => {
            if (length < 4 or here[2] != d.UAC_EP_GENERAL) return;
            const takes_rate = here[3] & d.UAC_EP_SAMPLING_FREQ != 0;
            if (candidate.last_out) candidate.setting.rate_control = takes_rate;
            if (candidate.last_in) candidate.in_rate_control = takes_rate;
        },
        else => {},
    }
}

/// A rate a way in runs at, and the setting that gives it.
pub const InputMode = struct {
    rate: u32 = 0,
    setting: Setting = .{},
};

/// The most modes a way in has.
pub const max_input_modes = 8;

/// The rates looked for in a range a setting offers, and the bounds of
/// those taken from a list.
const usual_rates = [_]u32{ 48_000, 44_100, 32_000, 24_000, 22_050, 16_000, 11_025, 8_000 };
const lowest_rate: u32 = 8_000;
const highest_rate: u32 = 96_000;

/// Whether a candidate is a setting to record from: PCM of type I, one
/// or two channels of 16 to 32 bits, an IN endpoint that carries sound
/// and no OUT one that does.
fn recordable(candidate: Candidate) bool {
    const setting = candidate.setting;
    if (!candidate.pcm or !candidate.type_i or !candidate.in_data or candidate.out_iso) return false;
    if (setting.channels < 1 or setting.channels > 2) return false;
    return setting.bytes >= 2 and setting.bytes <= 4;
}

/// A candidate's mode at `rate` taken into `modes` (`count.*` of them):
/// a rate not there yet added while there is room, one there given the
/// better setting. A rate outside 8 to 96 kHz, or whose millisecond of
/// whole frames does not fit the endpoint's packet, is passed over.
fn offer(modes: *[max_input_modes]InputMode, count: *u32, candidate: Candidate, rate: u32) void {
    if (rate < lowest_rate or rate > highest_rate) return;
    var setting = candidate.setting;
    setting.endpoint = candidate.in_endpoint;
    setting.max_packet = candidate.in_max_packet;
    setting.interval = candidate.in_interval;
    setting.sync = candidate.in_sync;
    setting.rate_control = candidate.in_rate_control;
    if (rate / 1000 * setting.frameBytes() > setting.max_packet) return;
    for (modes[0..count.*]) |*mode| {
        if (mode.rate != rate) continue;
        if (better(setting, mode.setting)) mode.setting = setting;
        return;
    }
    if (count.* == max_input_modes) return;
    modes[count.*] = .{ .rate = rate, .setting = setting };
    count.* += 1;
}

/// Every rate a candidate's format offers, into `modes`.
fn offerRates(modes: *[max_input_modes]InputMode, count: *u32, candidate: Candidate) void {
    if (!recordable(candidate)) return;
    const format = candidate.format;
    if (format.len < 8) return;
    const listed = format[7];
    if (listed == 0) {
        if (format.len < 14) return;
        const low = rateAt(format, 8);
        const high = rateAt(format, 11);
        for (usual_rates) |rate| {
            if (low <= rate and rate <= high) offer(modes, count, candidate, rate);
        }
        return;
    }
    var n: usize = 0;
    while (n < listed and 8 + 3 * n + 3 <= format.len) : (n += 1) offer(modes, count, candidate, rateAt(format, 8 + 3 * n));
}

/// Whether mode `a` comes before `b`: 48 kHz first, then the higher rate.
fn before(a: InputMode, b: InputMode) bool {
    if (a.rate == 48_000) return b.rate != 48_000;
    if (b.rate == 48_000) return false;
    return a.rate > b.rate;
}

/// The modes streaming interface `interface` in `config` records in, the
/// one most wanted first: how many were put in `modes`, 0 for an
/// interface with no setting to record from.
pub fn findInputModes(config: []const u8, interface: u8, modes: *[max_input_modes]InputMode) u32 {
    var count: u32 = 0;
    var current: ?Candidate = null;
    var at: usize = 0;
    while (at + 2 <= config.len) {
        const length = config[at];
        if (length < 2 or at + length > config.len) break;
        const here = config[at..][0..length];
        switch (here[1]) {
            d.USB_DT_INTERFACE => if (length >= 9) {
                if (current) |done| offerRates(modes, &count, done);
                current = null;
                if (here[2] == interface and here[5] == d.USB_CLASS_AUDIO and here[6] == d.AUDIO_SUBCLASS_STREAMING) {
                    current = .{ .setting = .{ .interface = interface, .alternate = here[3] } };
                }
            },
            d.USB_DT_CS_INTERFACE, d.USB_DT_ENDPOINT, d.USB_DT_CS_ENDPOINT => if (current) |*candidate| note(candidate, here, 0),
            else => {},
        }
        at += length;
    }
    if (current) |done| offerRates(modes, &count, done);
    // In order, by insertion: the list is short.
    var sorted: u32 = 1;
    while (sorted < count) : (sorted += 1) {
        const mode = modes[sorted];
        var place = sorted;
        while (place > 0 and before(mode, modes[place - 1])) : (place -= 1) modes[place] = modes[place - 1];
        modes[place] = mode;
    }
    return count;
}

/// A function's control interface: its number, and its descriptors -
/// those after it, up to the next interface.
const Control = struct {
    interface: u8,
    descriptors: []const u8,
};

/// The descriptor at `at` in `bytes`, or null at their end or where one
/// does not fit.
fn descriptorAt(bytes: []const u8, at: usize) ?[]const u8 {
    if (at + 2 > bytes.len) return null;
    const length = bytes[at];
    if (length < 2 or at + length > bytes.len) return null;
    return bytes[at..][0..length];
}

/// Whether a control interface's descriptors name streaming interface
/// `interface` in their header.
fn names(control: []const u8, interface: u8) bool {
    var at: usize = 0;
    while (descriptorAt(control, at)) |here| : (at += here.len) {
        if (here[1] != d.USB_DT_CS_INTERFACE or here.len < 8 or here[2] != d.UAC_HEADER) continue;
        const count = here[7];
        for (0..count) |n| {
            if (8 + n < here.len and here[8 + n] == interface) return true;
        }
        return false;
    }
    return false;
}

/// The control interface of the function streaming interface `interface`
/// belongs to: the one whose header names it, else the first; null for a
/// configuration with none.
fn controlOf(config: []const u8, interface: u8) ?Control {
    var first: ?Control = null;
    var at: usize = 0;
    while (descriptorAt(config, at)) |here| : (at += here.len) {
        if (here[1] != d.USB_DT_INTERFACE or here.len < 9) continue;
        if (here[5] != d.USB_CLASS_AUDIO or here[6] != d.AUDIO_SUBCLASS_CONTROL) continue;
        const from = at + here.len;
        var to = from;
        while (descriptorAt(config, to)) |next| : (to += next.len) {
            if (next[1] == d.USB_DT_INTERFACE) break;
        }
        const control = Control{ .interface = here[2], .descriptors = config[from..to] };
        if (names(control.descriptors, interface)) return control;
        if (first == null) first = control;
    }
    return first;
}

/// A terminal's or a unit's ID, or null for any other descriptor.
fn entityId(here: []const u8) ?u8 {
    if (here[1] != d.USB_DT_CS_INTERFACE or here.len < 4) return null;
    return switch (here[2]) {
        d.UAC_INPUT_TERMINAL, d.UAC_OUTPUT_TERMINAL, d.UAC_MIXER_UNIT, d.UAC_SELECTOR_UNIT, d.UAC_FEATURE_UNIT, d.UAC_PROCESSING_UNIT, d.UAC_EXTENSION_UNIT => here[3],
        else => null,
    };
}

/// The IDs a terminal or a unit takes its stream from: an output
/// terminal's and a feature unit's one, a mixer's, a selector's, a
/// processing or an extension unit's pins; none for an input terminal.
fn sourcesOf(here: []const u8) []const u8 {
    // Where the pins' count is, where they start; a single one at 0.
    const pins_at: usize, const from: usize = switch (here[2]) {
        d.UAC_OUTPUT_TERMINAL => .{ 0, 7 },
        d.UAC_FEATURE_UNIT => .{ 0, 4 },
        d.UAC_MIXER_UNIT, d.UAC_SELECTOR_UNIT => .{ 4, 5 },
        d.UAC_PROCESSING_UNIT, d.UAC_EXTENSION_UNIT => .{ 6, 7 },
        else => return &.{},
    };
    const count: usize = if (pins_at == 0) 1 else if (pins_at < here.len) here[pins_at] else 0;
    if (from + count > here.len) return &.{};
    return here[from..][0..count];
}

/// The terminal or unit with ID `id` among a control interface's
/// descriptors, or null.
fn entityOf(control: Control, id: u8) ?[]const u8 {
    var at: usize = 0;
    while (descriptorAt(control.descriptors, at)) |here| : (at += here.len) {
        if (entityId(here) == id) return here;
    }
    return null;
}

/// The first terminal or unit that takes its stream from `id`, or null.
fn fedBy(control: Control, id: u8) ?[]const u8 {
    var at: usize = 0;
    while (descriptorAt(control.descriptors, at)) |here| : (at += here.len) {
        if (entityId(here) == null) continue;
        for (sourcesOf(here)) |source| {
            if (source == id) return here;
        }
    }
    return null;
}

/// A feature unit's descriptor read: which channels have mute and
/// volume.
fn featureOf(control: Control, here: []const u8) Feature {
    var feature = Feature{ .interface = control.interface, .unit = here[3] };
    if (here.len < 7) return feature;
    const size = here[5];
    if (size == 0) return feature;
    var channel: u5 = 0;
    var offset: usize = 6;
    while (offset + size <= here.len - 1 and channel < 31) : ({
        offset += size;
        channel += 1;
    }) {
        const controls = here[offset];
        if (controls & 1 != 0) feature.mutes |= @as(u32, 1) << channel;
        if (controls & 2 != 0) feature.volumes |= @as(u32, 1) << channel;
    }
    return feature;
}

/// The longest way through a function's units that is followed.
const most_steps = 8;

/// The feature unit a way out's stream goes through: from terminal
/// `terminal` - the one streaming interface `interface` is linked to -
/// to the unit fed by it, and on, to the first feature unit before an
/// output terminal. Null for none.
pub fn findFeature(config: []const u8, interface: u8, terminal: u8) ?Feature {
    const control = controlOf(config, interface) orelse return null;
    var id = terminal;
    for (0..most_steps) |_| {
        const next = fedBy(control, id) orelse return null;
        switch (next[2]) {
            d.UAC_FEATURE_UNIT => return featureOf(control, next),
            d.UAC_OUTPUT_TERMINAL => return null,
            else => id = next[3],
        }
    }
    return null;
}

/// The feature unit a way in's stream comes through: from terminal
/// `terminal` - the output terminal streaming interface `interface` is
/// linked to - back along each unit's first source, to the first
/// feature unit after an input terminal. Null for none.
pub fn findInputFeature(config: []const u8, interface: u8, terminal: u8) ?Feature {
    const control = controlOf(config, interface) orelse return null;
    var id = terminal;
    for (0..most_steps) |_| {
        const here = entityOf(control, id) orelse return null;
        if (here[2] == d.UAC_FEATURE_UNIT) return featureOf(control, here);
        const sources = sourcesOf(here);
        if (sources.len == 0) return null;
        id = sources[0];
    }
    return null;
}

/// Bytes of one packet at `rate`: the interval's frames.
pub fn packetBytes(setting: Setting, rate: u32) u32 {
    return rate / 1000 * setting.intervalMs() * setting.frameBytes();
}

/// Frames of one packet at `rate`.
pub fn packetFrames(setting: Setting, rate: u32) u32 {
    return rate / 1000 * setting.intervalMs();
}

/// `count` 16-bit stereo frames written as the setting's samples into
/// `into`: both sides for two channels, the first half - the mixer puts
/// both sides there for a mono output - for one; each sample's top bits
/// the 16, the bits below them zero. The bytes written.
pub fn convert(setting: Setting, frames: [*]const i16, count: u32, into: [*]u8) u32 {
    var at: usize = 0;
    var n: usize = 0;
    while (n < count) : (n += 1) {
        var side: usize = 0;
        while (side < setting.channels) : (side += 1) {
            const sample: u16 = @bitCast(frames[n * 2 + side]);
            var pad: usize = 2;
            while (pad < setting.bytes) : (pad += 1) {
                into[at] = 0;
                at += 1;
            }
            into[at] = @truncate(sample);
            into[at + 1] = @truncate(sample >> 8);
            at += 2;
        }
    }
    return @intCast(at);
}

/// A sample's top 16 bits: the last two of the `size` bytes at `at`,
/// little-endian.
fn sampleAt(bytes: []const u8, at: usize, size: u8) i16 {
    const top = at + size - 2;
    return @bitCast(@as(u16, bytes[top]) | @as(u16, bytes[top + 1]) << 8);
}

/// A source's buffers as a microphone's frames fill them: `buffers` of
/// `frames` stereo frames of 16-bit samples in `samples`, one after the
/// other.
pub const Ring = struct {
    samples: [*]i16,
    frames: u32,
    buffers: u32,
    /// The buffer being filled, and its frames so far.
    filling: u32 = 0,
    at: u32 = 0,
    /// The buffer filled last, while it is not handed out.
    full: ?u32 = null,

    /// Buffer `n`'s first sample.
    pub fn buffer(ring: *const Ring, n: u32) [*]i16 {
        return ring.samples + @as(usize, n) * ring.frames * 2;
    }

    /// The buffer filled last handed out, or null for none since the
    /// last.
    pub fn take(ring: *Ring) ?[*]i16 {
        const n = ring.full orelse return null;
        ring.full = null;
        return ring.buffer(n);
    }

    /// Empty again, its first buffer next.
    pub fn restart(ring: *Ring) void {
        ring.filling = 0;
        ring.at = 0;
        ring.full = null;
    }

    /// Whether one more frame may go in: not one that would fill a
    /// buffer while the one filled before is still not handed out.
    fn room(ring: *const Ring) bool {
        return ring.full == null or ring.at + 1 < ring.frames;
    }

    /// A frame put in; at its buffer's end, the buffer is the one filled.
    fn put(ring: *Ring, left: i16, right: i16) void {
        const where = (@as(usize, ring.filling) * ring.frames + ring.at) * 2;
        ring.samples[where] = left;
        ring.samples[where + 1] = right;
        ring.at += 1;
        if (ring.at < ring.frames) return;
        ring.full = ring.filling;
        ring.filling = (ring.filling + 1) % ring.buffers;
        ring.at = 0;
    }
};

/// How far a transfer that came back has been gathered: whether it has
/// been begun, the frames of silence still to go before its packets,
/// the packet next and the frames of it in already.
pub const Cursor = struct {
    begun: bool = false,
    silence: u32 = 0,
    packet: u32 = 0,
    frame: u32 = 0,
};

/// What a transfer brought: the controller's word on each packet, and
/// the data, each packet `room` bytes after the one before.
pub const Transfer = struct {
    packets: []const usbhc.UsbIsoPacket,
    data: []const u8,
    room: u32,
};

/// Milliseconds between an isochronous endpoint's packets: bInterval is
/// 2^(n-1) frames at full speed, as many microframes at high speed and
/// above. Null for one that sends more often than every millisecond.
pub fn packetMs(setting: Setting, high_speed: bool) ?u32 {
    const exponent: u5 = @intCast(@min(@max(setting.interval, 1), 16) - 1);
    const units = @as(u32, 1) << exponent;
    if (!high_speed) return units;
    if (units < 8) return null;
    return units / 8;
}

/// A mode's name - "48000 Hz stereo", "16000 Hz mono" - into `into`,
/// NUL-terminated; cut short where it does not fit.
pub fn modeName(into: []u8, rate: u32, channels: u32) void {
    var digits: [10]u8 = undefined;
    var count: usize = 0;
    var left = rate;
    while (true) {
        digits[count] = '0' + @as(u8, @intCast(left % 10));
        count += 1;
        left /= 10;
        if (left == 0) break;
    }
    var at: usize = 0;
    while (count > 0 and at + 1 < into.len) : (at += 1) {
        count -= 1;
        into[at] = digits[count];
    }
    const rest: []const u8 = if (channels == 1) " Hz mono" else " Hz stereo";
    for (rest) |char| {
        if (at + 1 >= into.len) break;
        into[at] = char;
        at += 1;
    }
    if (into.len != 0) into[at] = 0;
}

/// The frames one packet brings at `rate` every `interval_ms`, rounded:
/// the silence a lost one stands for.
pub fn lostFrames(rate: u32, interval_ms: u32) u32 {
    return (rate * interval_ms + 500) / 1000;
}

/// A transfer begun: the silence for the `gap` frames (milliseconds) the
/// stream went without before it, at `rate` - none for the first after a
/// start, which is only the stream starting - at most a second's.
pub fn begin(cursor: *Cursor, rate: u32, gap: u32, first: bool) void {
    const wanted: u64 = if (first) 0 else @as(u64, gap) * rate / 1000;
    cursor.* = .{ .begun = true, .silence = @intCast(@min(wanted, rate)) };
}

/// A transfer's frames from `cursor` on into `ring`: its silence, then
/// each packet's whole frames as `setting` lays them out, one the
/// controller lost as `lost` frames of silence. True once the transfer
/// is used up; false where the next frame would fill a second buffer
/// while the first is not handed out, the cursor kept there.
pub fn gather(setting: Setting, transfer: Transfer, lost: u32, cursor: *Cursor, ring: *Ring) bool {
    while (cursor.silence > 0) : (cursor.silence -= 1) {
        if (!ring.room()) return false;
        ring.put(0, 0);
    }
    const frame_bytes: usize = setting.frameBytes();
    if (frame_bytes == 0) return true;
    while (cursor.packet < transfer.packets.len) : ({
        cursor.packet += 1;
        cursor.frame = 0;
    }) {
        const packet = transfer.packets[cursor.packet];
        const heard = packet.status == 0;
        const from = @as(usize, cursor.packet) * transfer.room;
        const held: usize = if (from < transfer.data.len) @min(@min(packet.actual, transfer.room), transfer.data.len - from) else 0;
        const count: usize = if (heard) held / frame_bytes else lost;
        while (cursor.frame < count) : (cursor.frame += 1) {
            if (!ring.room()) return false;
            if (!heard) {
                ring.put(0, 0);
                continue;
            }
            const at = from + @as(usize, cursor.frame) * frame_bytes;
            const left = sampleAt(transfer.data, at, setting.bytes);
            const right = if (setting.channels == 2) sampleAt(transfer.data, at + setting.bytes, setting.bytes) else left;
            ring.put(left, right);
        }
    }
    return true;
}

/// The rate a feedback packet tells, in thousandths of a hertz: three
/// bytes are 10.14 samples a frame; four are 16.16 samples a frame, or a
/// microframe at high speed. Null for a packet too short, or for zero.
pub fn feedbackRate(packet: []const u8, high_speed: bool) ?u64 {
    if (packet.len < 3) return null;
    var value: u64 = @as(u64, packet[0]) | @as(u64, packet[1]) << 8 | @as(u64, packet[2]) << 16;
    if (packet.len == 3) {
        if (value == 0) return null;
        return value * 1_000_000 >> 14;
    }
    value |= @as(u64, packet[3]) << 24;
    if (value == 0) return null;
    const per_second: u64 = if (high_speed) 8000 else 1000;
    return value * per_second * 1000 >> 16;
}

/// How far a rate in thousandths of a hertz is from `rate`, in parts a
/// million.
pub fn driftPpm(rate_mhz: u64, rate: u32) i32 {
    const nominal = @as(i64, rate) * 1000;
    const told: i64 = @intCast(@min(rate_mhz, 1 << 40));
    const ppm = @divTrunc((told - nominal) * 1_000_000, nominal);
    return @intCast(@max(@min(ppm, 0x7FFF_FFFF), -0x7FFF_FFFF));
}

/// A gain as played: 0x10000.
pub const unity: u32 = 0x10000;
/// The most gain the mix is left: four times as played.
const most_rest: u32 = 4 * unity;
/// 20 * log10(2) in 1/256 dB, a thousandth of it a step: the level of a
/// doubling.
const doubling_db: i64 = 1_541_274;

/// log2 of `gain` (not 0), both 16.16.
fn log2Of(gain: u32) i32 {
    const top: u5 = @intCast(31 - @clz(gain));
    // The gain as a number from 1 to 2, 1.31, squared a bit at a time.
    var z: u64 = @as(u64, gain) << (31 - @as(u6, top));
    var fraction: i32 = 0;
    var bit: i32 = 1 << 15;
    while (bit != 0) : (bit >>= 1) {
        z = (z * z) >> 31;
        if (z >= 1 << 32) {
            z >>= 1;
            fraction |= bit;
        }
    }
    return (@as(i32, top) - 16) * 65536 + fraction;
}

/// 2 to the power `x`, both 16.16, at most `most_rest`.
fn exp2Of(x: i32) u32 {
    const whole = x >> 16;
    const f: u64 = @intCast(x & 0xFFFF);
    // 2^f from 0 to 1: 1 + 0.69583 f + 0.22606 f^2 + 0.07807 f^3.
    const power: u64 = 65536 + ((f * (45602 + ((f * (14815 + ((f * 5116) >> 16))) >> 16))) >> 16);
    if (whole >= 2) return most_rest;
    if (whole >= 0) return @intCast(@min(power << @intCast(whole), most_rest));
    if (whole < -31) return 0;
    return @intCast(power >> @intCast(-whole));
}

/// A gain's level, in 1/256 dB.
pub fn dbOf(gain: u32) i32 {
    return @intCast(@divTrunc(@as(i64, log2Of(gain)) * doubling_db, 65_536_000));
}

/// The gain of a level in 1/256 dB.
pub fn gainOf(db: i32) u32 {
    return exp2Of(@intCast(@divTrunc(@as(i64, db) * 65_536_000, doubling_db)));
}

/// What a feature unit is set to for a gain, and what the mix is left.
pub const Level = struct {
    /// The unit's volume, 1/256 dB.
    value: i16,
    /// The gain the mix still gives: `unity` when the unit took it all.
    rest: u32,
};

/// The level of `gain` within a unit's range, `min` to `max`, and the
/// gain left for the mix: what is above the range, or below it. None at
/// all is the range's bottom and nothing left.
pub fn levelFor(gain: u32, min: i16, max: i16) Level {
    if (gain == 0) return .{ .value = min, .rest = 0 };
    const wanted = dbOf(gain);
    const value = @max(@min(wanted, @as(i32, max)), @as(i32, min));
    if (value == wanted) return .{ .value = @intCast(value), .rest = unity };
    return .{ .value = @intCast(value), .rest = gainOf(wanted - value) };
}

// --- tests ------------------------------------------------------------------------

const std = @import("std");
const testing = std.testing;

/// A speaker as QEMU's is described: a control interface with a USB
/// streaming input terminal (1), a feature unit (2) with mute on the
/// master and volume on both channels, an output terminal (3); a
/// streaming interface with its empty setting and one of 16-bit stereo
/// at 48 kHz, and a third of 24-bit mono at 44.1 and 48 kHz.
const speaker = [_]u8{ 9, d.USB_DT_CONFIG, 0, 0, 2, 1, 0, 0x80, 50 } ++
    [_]u8{ 9, d.USB_DT_INTERFACE, 0, 0, 0, d.USB_CLASS_AUDIO, d.AUDIO_SUBCLASS_CONTROL, 0, 0 } ++
    [_]u8{ 9, d.USB_DT_CS_INTERFACE, d.UAC_HEADER, 0, 1, 0, 0, 1, 1 } ++
    [_]u8{ 12, d.USB_DT_CS_INTERFACE, d.UAC_INPUT_TERMINAL, 1, 0x01, 0x01, 0, 2, 3, 0, 0, 0 } ++
    [_]u8{ 10, d.USB_DT_CS_INTERFACE, d.UAC_FEATURE_UNIT, 2, 1, 1, 0x01, 0x02, 0x02, 0 } ++
    [_]u8{ 9, d.USB_DT_CS_INTERFACE, d.UAC_OUTPUT_TERMINAL, 3, 0x01, 0x03, 0, 2, 0 } ++
    [_]u8{ 9, d.USB_DT_INTERFACE, 1, 0, 0, d.USB_CLASS_AUDIO, d.AUDIO_SUBCLASS_STREAMING, 0, 0 } ++
    // Setting 1: 16-bit stereo at 48 kHz, 192-byte packets every frame;
    // its packet size at offset 98.
    [_]u8{ 9, d.USB_DT_INTERFACE, 1, 1, 1, d.USB_CLASS_AUDIO, d.AUDIO_SUBCLASS_STREAMING, 0, 0 } ++
    [_]u8{ 7, d.USB_DT_CS_INTERFACE, d.UAC_AS_GENERAL, 1, 1, 0x01, 0x00 } ++
    [_]u8{ 11, d.USB_DT_CS_INTERFACE, d.UAC_FORMAT_TYPE, d.UAC_FORMAT_TYPE_I, 2, 2, 16, 1, 0x80, 0xBB, 0x00 } ++
    [_]u8{ 9, d.USB_DT_ENDPOINT, 0x01, 0x09, 0xC0, 0x00, 1, 0, 0 } ++
    [_]u8{ 7, d.USB_DT_CS_ENDPOINT, d.UAC_EP_GENERAL, 0, 0, 0, 0 } ++
    // Setting 2: 24-bit mono at 44.1 and 48 kHz, its rate set by request.
    [_]u8{ 9, d.USB_DT_INTERFACE, 1, 2, 1, d.USB_CLASS_AUDIO, d.AUDIO_SUBCLASS_STREAMING, 0, 0 } ++
    [_]u8{ 7, d.USB_DT_CS_INTERFACE, d.UAC_AS_GENERAL, 1, 1, 0x01, 0x00 } ++
    [_]u8{ 14, d.USB_DT_CS_INTERFACE, d.UAC_FORMAT_TYPE, d.UAC_FORMAT_TYPE_I, 1, 3, 24, 2, 0x44, 0xAC, 0x00, 0x80, 0xBB, 0x00 } ++
    [_]u8{ 9, d.USB_DT_ENDPOINT, 0x01, 0x09, 0x90, 0x00, 1, 0, 0 } ++
    [_]u8{ 7, d.USB_DT_CS_ENDPOINT, d.UAC_EP_GENERAL, 1, 0, 0, 0 };

test "the setting played through: two channels before one, at a rate it lists" {
    const setting = findSetting(&speaker, 1, 48_000).?;
    try testing.expectEqual(@as(u8, 1), setting.alternate);
    try testing.expectEqual(@as(u8, 2), setting.channels);
    try testing.expectEqual(@as(u8, 2), setting.bytes);
    try testing.expectEqual(@as(u8, 0x01), setting.endpoint);
    try testing.expectEqual(@as(u32, 192), setting.max_packet);
    try testing.expectEqual(@as(u32, 1), setting.intervalMs());
    try testing.expectEqual(@as(u8, 1), setting.terminal);
    try testing.expect(!setting.rate_control);
    try testing.expectEqual(@as(u32, 192), packetBytes(setting, 48_000));
    // 44.1 kHz is not a whole number of frames a millisecond.
    try testing.expect(findSetting(&speaker, 1, 44_100) == null);
    // No streaming interface 2; the control interface streams nothing.
    try testing.expect(findSetting(&speaker, 2, 48_000) == null);
    try testing.expect(findSetting(&speaker, 0, 48_000) == null);
}

test "a mono setting is taken when it is the one that fits" {
    var narrow = speaker;
    // The stereo setting's packet made too small for a millisecond.
    narrow[98] = 100;
    const setting = findSetting(&narrow, 1, 48_000).?;
    try testing.expectEqual(@as(u8, 2), setting.alternate);
    try testing.expectEqual(@as(u8, 1), setting.channels);
    try testing.expectEqual(@as(u8, 3), setting.bytes);
    try testing.expect(setting.rate_control);
}

test "the feature unit the stream's terminal feeds, and its controls" {
    const feature = findFeature(&speaker, 1, 1).?;
    try testing.expectEqual(@as(u8, 0), feature.interface);
    try testing.expectEqual(@as(u8, 2), feature.unit);
    try testing.expectEqual(@as(u32, 0b001), feature.mutes);
    try testing.expectEqual(@as(u32, 0b110), feature.volumes);
    try testing.expect(findFeature(&speaker, 1, 7) == null);
}

test "frames into samples: both sides, one, and wider" {
    const frames = [_]i16{ 0x1234, -2, 0x0102, 0x7FFF };
    var into: [16]u8 = @splat(0xAA);
    const stereo = Setting{ .channels = 2, .bytes = 2 };
    try testing.expectEqual(@as(u32, 8), convert(stereo, &frames, 2, &into));
    try testing.expectEqualSlices(u8, &.{ 0x34, 0x12, 0xFE, 0xFF, 0x02, 0x01, 0xFF, 0x7F }, into[0..8]);
    const mono = Setting{ .channels = 1, .bytes = 3 };
    try testing.expectEqual(@as(u32, 6), convert(mono, &frames, 2, &into));
    try testing.expectEqualSlices(u8, &.{ 0, 0x34, 0x12, 0, 0x02, 0x01 }, into[0..6]);
}

/// A sound adapter on its own clock: setting 1 plays 16-bit stereo at
/// 48 kHz on OUT endpoint 1, asynchronous, its rate told back on IN
/// endpoint 2 in three-byte packets.
const adapter = [_]u8{ 9, d.USB_DT_CONFIG, 0, 0, 1, 1, 0, 0x80, 50 } ++
    [_]u8{ 9, d.USB_DT_INTERFACE, 1, 0, 0, d.USB_CLASS_AUDIO, d.AUDIO_SUBCLASS_STREAMING, 0, 0 } ++
    [_]u8{ 9, d.USB_DT_INTERFACE, 1, 1, 2, d.USB_CLASS_AUDIO, d.AUDIO_SUBCLASS_STREAMING, 0, 0 } ++
    [_]u8{ 7, d.USB_DT_CS_INTERFACE, d.UAC_AS_GENERAL, 1, 1, 0x01, 0x00 } ++
    [_]u8{ 11, d.USB_DT_CS_INTERFACE, d.UAC_FORMAT_TYPE, d.UAC_FORMAT_TYPE_I, 2, 2, 16, 1, 0x80, 0xBB, 0x00 } ++
    [_]u8{ 9, d.USB_DT_ENDPOINT, 0x01, 0x05, 0xC4, 0x00, 1, 0, 0x82 } ++
    [_]u8{ 7, d.USB_DT_CS_ENDPOINT, d.UAC_EP_GENERAL, 1, 0, 0, 0 } ++
    [_]u8{ 9, d.USB_DT_ENDPOINT, 0x82, 0x01, 0x03, 0x00, 1, 5, 0 };

test "an asynchronous setting names its feedback endpoint; one that follows the stream has none" {
    const setting = findSetting(&adapter, 1, 48_000).?;
    try testing.expectEqual(d.USB_ENDPOINT_SYNC_ASYNC, setting.sync);
    try testing.expectEqual(@as(u8, 0x82), setting.feedback);
    try testing.expectEqual(@as(u32, 3), setting.feedback_packet);
    try testing.expectEqual(@as(u8, 0x01), setting.endpoint);
    try testing.expect(setting.rate_control);
    // Named, but not there: no feedback. bSynchAddress is the OUT
    // endpoint's last byte, before the class endpoint and the IN one.
    var elsewhere = adapter;
    elsewhere[adapter.len - 9 - 7 - 1] = 0x83;
    try testing.expectEqual(@as(u8, 0), findSetting(&elsewhere, 1, 48_000).?.feedback);
    const adaptive = findSetting(&speaker, 1, 48_000).?;
    try testing.expectEqual(d.USB_ENDPOINT_SYNC_ADAPTIVE, adaptive.sync);
    try testing.expectEqual(@as(u8, 0), adaptive.feedback);
}

test "a feedback packet's rate, and how far it is off" {
    // 48 samples a frame, 10.14; a little fast; 16.16 at high speed.
    try testing.expectEqual(@as(?u64, 48_000_000), feedbackRate(&.{ 0x00, 0x00, 0x0C }, false));
    try testing.expectEqual(@as(?u64, 48_000_976), feedbackRate(&.{ 0x10, 0x00, 0x0C }, false));
    try testing.expectEqual(@as(?u64, 48_000_000), feedbackRate(&.{ 0x00, 0x00, 0x06, 0x00 }, true));
    try testing.expectEqual(@as(?u64, 48_000_000), feedbackRate(&.{ 0x00, 0x00, 0x30, 0x00 }, false));
    try testing.expectEqual(@as(?u64, null), feedbackRate(&.{ 0x00, 0x0C }, false));
    try testing.expectEqual(@as(?u64, null), feedbackRate(&.{ 0, 0, 0 }, false));
    try testing.expectEqual(@as(i32, 20), driftPpm(48_000_976, 48_000));
    try testing.expectEqual(@as(i32, -1000), driftPpm(47_952_000, 48_000));
    try testing.expectEqual(@as(i32, 0x7FFF_FFFF), driftPpm(1 << 50, 48_000));
}

fn near(expected: u32, got: u32, per_mille: u32) !void {
    const off = if (got > expected) got - expected else expected - got;
    if (@as(u64, off) * 1000 > @as(u64, expected) * per_mille) {
        std.debug.print("expected {d}, got {d}\n", .{ expected, got });
        return error.TestExpectedApproxEq;
    }
}

test "a gain's level and back" {
    try testing.expectEqual(@as(i32, 0), dbOf(unity));
    // Half is 6.02 dB down, twice 6.02 up; a tenth 20 dB down.
    try testing.expectEqual(@as(i32, -1541), dbOf(unity / 2));
    try testing.expectEqual(@as(i32, 1541), dbOf(2 * unity));
    try testing.expectEqual(@as(i32, -5119), dbOf(unity / 10 + 1));
    try testing.expectEqual(unity, gainOf(0));
    try near(unity / 2, gainOf(-1541), 1);
    try near(unity / 10, gainOf(-5120), 1);
    try near(2 * unity, gainOf(1541), 1);
    try testing.expectEqual(most_rest, gainOf(12 * 256 + 512));
    try testing.expectEqual(@as(u32, 0), gainOf(-200 * 256));
}

test "a gain at a feature unit: within its range, above it, below it, none" {
    const min: i16 = -60 * 256;
    const within = levelFor(unity / 2, min, 0);
    try testing.expectEqual(@as(i16, -1541), within.value);
    try testing.expectEqual(unity, within.rest);
    // Above the unit's most: the rest in the mix.
    const above = levelFor(2 * unity, min, 0);
    try testing.expectEqual(@as(i16, 0), above.value);
    try near(2 * unity, above.rest, 2);
    // Below its least: the unit at its bottom, the mix the rest of the way.
    const below = levelFor(7, min, 0);
    try testing.expectEqual(min, below.value);
    try near(7000, below.rest, 10);
    const none = levelFor(0, min, 0);
    try testing.expectEqual(min, none.value);
    try testing.expectEqual(@as(u32, 0), none.rest);
}

/// Two devices' descriptors as they come.
const headset = @import("tests/dumps.zig").headset;
const webcam = @import("tests/dumps.zig").webcam;

test "a headset: its speaker plays through interface 1, its microphone records through interface 2" {
    try testing.expectEqual(@as(usize, 253), headset.len);
    const out = findSetting(&headset, 1, 48_000).?;
    try testing.expectEqual(@as(u8, 1), out.alternate);
    try testing.expectEqual(@as(u8, 0x01), out.endpoint);
    try testing.expectEqual(@as(u8, 2), out.channels);
    try testing.expectEqual(@as(u32, 200), out.max_packet);
    try testing.expectEqual(d.USB_ENDPOINT_SYNC_ADAPTIVE, out.sync);
    try testing.expect(out.rate_control);
    // The microphone's interface plays nothing, the speaker's records
    // nothing.
    try testing.expect(findSetting(&headset, 2, 48_000) == null);
    var modes: [max_input_modes]InputMode = undefined;
    try testing.expectEqual(@as(u32, 0), findInputModes(&headset, 1, &modes));
    try testing.expectEqual(@as(u32, 0), findInputModes(&headset, 3, &modes));

    try testing.expectEqual(@as(u32, 2), findInputModes(&headset, 2, &modes));
    try testing.expectEqual(@as(u32, 48_000), modes[0].rate);
    try testing.expectEqual(@as(u32, 44_100), modes[1].rate);
    const in = modes[0].setting;
    try testing.expectEqual(@as(u8, 2), in.interface);
    try testing.expectEqual(@as(u8, 1), in.alternate);
    try testing.expectEqual(@as(u8, 0x82), in.endpoint);
    try testing.expectEqual(@as(u8, 1), in.channels);
    try testing.expectEqual(@as(u8, 2), in.bytes);
    try testing.expectEqual(@as(u8, 16), in.bits);
    try testing.expectEqual(@as(u32, 100), in.max_packet);
    try testing.expectEqual(@as(u32, 1), in.intervalMs());
    try testing.expectEqual(d.USB_ENDPOINT_SYNC_ASYNC, in.sync);
    try testing.expectEqual(@as(u8, 7), in.terminal);
    try testing.expect(in.rate_control);
    try testing.expectEqual(@as(u8, 0), in.feedback);
}

test "a headset's feature units: the speaker's past the mixer, the microphone's behind the selector" {
    // From the streaming input terminal (1) through mixer 15 to unit 9.
    const speaker_unit = findFeature(&headset, 1, 1).?;
    try testing.expectEqual(@as(u8, 0), speaker_unit.interface);
    try testing.expectEqual(@as(u8, 9), speaker_unit.unit);
    try testing.expectEqual(@as(u32, 0b001), speaker_unit.mutes);
    try testing.expectEqual(@as(u32, 0b110), speaker_unit.volumes);
    // From the streaming output terminal (7) back through selector 8 to
    // unit 10, the microphone's - not 13, its monitor in the headphones.
    const microphone_unit = findInputFeature(&headset, 2, 7).?;
    try testing.expectEqual(@as(u8, 0), microphone_unit.interface);
    try testing.expectEqual(@as(u8, 10), microphone_unit.unit);
    try testing.expectEqual(@as(u32, 0b1), microphone_unit.mutes);
    try testing.expectEqual(@as(u32, 0b1), microphone_unit.volumes);
    // A terminal that is not there, and one with nothing before it.
    try testing.expect(findInputFeature(&headset, 2, 99) == null);
    try testing.expect(findInputFeature(&headset, 2, 2) == null);
}

test "a microphone that offers a range has the usual rates within it, 48 kHz first" {
    var ranged = headset;
    // The microphone's rates: from 8 to 48 kHz, any.
    ranged[198 + 7] = 0;
    ranged[198 + 8 ..][0..6].* = .{ 0x40, 0x1F, 0x00, 0x80, 0xBB, 0x00 };
    var modes: [max_input_modes]InputMode = undefined;
    try testing.expectEqual(@as(u32, 8), findInputModes(&ranged, 2, &modes));
    const expected = [_]u32{ 48_000, 44_100, 32_000, 24_000, 22_050, 16_000, 11_025, 8_000 };
    for (expected, modes) |rate, mode| try testing.expectEqual(rate, mode.rate);
    // A packet too small for a millisecond of 48 kHz: the rates that fit.
    ranged[198 + 14 + 4] = 90;
    try testing.expectEqual(@as(u32, 7), findInputModes(&ranged, 2, &modes));
    try testing.expectEqual(@as(u32, 44_100), modes[0].rate);
}

test "a webcam's microphone: a mode a setting, the highest rate first, its feature unit past the camera's interfaces" {
    var modes: [max_input_modes]InputMode = undefined;
    // The camera's own isochronous IN endpoint is no microphone's.
    try testing.expectEqual(@as(u32, 0), findInputModes(&webcam, 1, &modes));
    try testing.expectEqual(@as(u32, 3), findInputModes(&webcam, 3, &modes));
    const rates = [_]u32{ 32_000, 24_000, 16_000 };
    const alternates = [_]u8{ 3, 2, 1 };
    const packets = [_]u32{ 132, 100, 68 };
    for (modes[0..3], rates, alternates, packets) |mode, rate, alternate, packet| {
        try testing.expectEqual(rate, mode.rate);
        try testing.expectEqual(alternate, mode.setting.alternate);
        try testing.expectEqual(packet, mode.setting.max_packet);
        try testing.expectEqual(@as(u8, 0x82), mode.setting.endpoint);
        try testing.expectEqual(@as(u8, 2), mode.setting.channels);
        try testing.expectEqual(@as(u8, 4), mode.setting.interval);
        try testing.expectEqual(@as(u8, 3), mode.setting.terminal);
        try testing.expect(mode.setting.rate_control);
    }
    // Its control interface is the one whose header names interface 3.
    const unit = findInputFeature(&webcam, 3, 3).?;
    try testing.expectEqual(@as(u8, 2), unit.interface);
    try testing.expectEqual(@as(u8, 5), unit.unit);
    try testing.expectEqual(@as(u32, 1), unit.mutes);
    try testing.expectEqual(@as(u32, 1), unit.volumes);
}

/// A packet's list entry: `actual` bytes came, or it was lost.
fn came(actual: u16) usbhc.UsbIsoPacket {
    return .{ .length = 100, .actual = actual };
}
const missed = usbhc.UsbIsoPacket{ .length = 100, .status = usbhc.UHIOERR_MISSED };

test "a packet's milliseconds at full speed and at high speed, where under one is none" {
    try testing.expectEqual(@as(?u32, 1), packetMs(.{ .interval = 1 }, false));
    try testing.expectEqual(@as(?u32, 4), packetMs(.{ .interval = 3 }, false));
    try testing.expectEqual(@as(?u32, 1), packetMs(.{ .interval = 4 }, true));
    try testing.expectEqual(@as(?u32, 2), packetMs(.{ .interval = 5 }, true));
    try testing.expectEqual(@as(?u32, null), packetMs(.{ .interval = 1 }, true));
}

test "a mode's name" {
    var name: [24]u8 = undefined;
    modeName(&name, 48_000, 2);
    try testing.expectEqualStrings("48000 Hz stereo", name[0..15]);
    try testing.expectEqual(@as(u8, 0), name[15]);
    modeName(&name, 8_000, 1);
    try testing.expectEqualStrings("8000 Hz mono", name[0..12]);
    try testing.expectEqual(@as(u8, 0), name[12]);
    var short: [8]u8 = undefined;
    modeName(&short, 44_100, 2);
    try testing.expectEqualStrings("44100 H", short[0..7]);
    try testing.expectEqual(@as(u8, 0), short[7]);
}

test "a microphone's packets into a buffer: mono on both sides, a frame's top 16 bits" {
    // Two packets of 48 frames, 16-bit mono, 100 bytes of room each.
    var data: [200]u8 = @splat(0);
    for (0..96) |k| {
        const at = (k / 48) * 100 + (k % 48) * 2;
        const sample: u16 = @intCast(k * 3);
        data[at] = @truncate(sample);
        data[at + 1] = @truncate(sample >> 8);
    }
    const list = [_]usbhc.UsbIsoPacket{ came(96), came(96) };
    var samples: [2 * 96 * 2]i16 = @splat(-1);
    var ring = Ring{ .samples = &samples, .frames = 96, .buffers = 2 };
    var cursor = Cursor{};
    const mono = Setting{ .channels = 1, .bytes = 2 };
    try testing.expect(gather(mono, .{ .packets = &list, .data = &data, .room = 100 }, 48, &cursor, &ring));
    const got = ring.take().?;
    try testing.expectEqual(&samples[0], &got[0]);
    for (0..96) |k| {
        try testing.expectEqual(@as(i16, @intCast(k * 3)), got[k * 2]);
        try testing.expectEqual(@as(i16, @intCast(k * 3)), got[k * 2 + 1]);
    }
    try testing.expect(ring.take() == null);

    // 24 bits in two channels: the top two bytes of each.
    const wide = Setting{ .channels = 2, .bytes = 3 };
    const frame = [_]u8{ 0xAA, 0x34, 0x12, 0x55, 0xFE, 0xFF } ++ @as([94]u8, @splat(0));
    const one = [_]usbhc.UsbIsoPacket{came(6)};
    var small: [2 * 2 * 2]i16 = @splat(0);
    var two = Ring{ .samples = &small, .frames = 1, .buffers = 2 };
    var at_start = Cursor{};
    try testing.expect(gather(wide, .{ .packets = &one, .data = &frame, .room = 100 }, 48, &at_start, &two));
    try testing.expectEqualSlices(i16, &.{ 0x1234, -2 }, two.take().?[0..2]);
}

test "packets as an asynchronous device sends them, one lost: frames counted as they come, the lost one silence" {
    // 47, 49 and a lost packet - 48 frames of silence in its place - then
    // a short last frame that is no whole frame.
    var data: [400]u8 = @splat(0);
    var value: u16 = 1;
    for ([_]usize{ 0, 100 }, [_]usize{ 47, 49 }) |from, count| {
        for (0..count) |k| {
            data[from + k * 2] = @truncate(value);
            data[from + k * 2 + 1] = @truncate(value >> 8);
            value += 1;
        }
    }
    data[300] = 0x7F;
    const list = [_]usbhc.UsbIsoPacket{ came(94), came(98), missed, came(1) };
    var samples: [4 * 200 * 2]i16 = @splat(-1);
    var ring = Ring{ .samples = &samples, .frames = 200, .buffers = 4 };
    var cursor = Cursor{};
    const mono = Setting{ .channels = 1, .bytes = 2 };
    try testing.expect(gather(mono, .{ .packets = &list, .data = &data, .room = 100 }, lostFrames(48_000, 1), &cursor, &ring));
    // 47 + 49 + 48 frames in, no buffer full yet.
    try testing.expectEqual(@as(u32, 144), ring.at);
    try testing.expect(ring.take() == null);
    try testing.expectEqual(@as(i16, 96), samples[95 * 2]);
    try testing.expectEqual(@as(i16, 0), samples[96 * 2]);
    try testing.expectEqual(@as(i16, 0), samples[143 * 2]);
    try testing.expectEqual(@as(i16, -1), samples[144 * 2]);
    // 44.1 kHz loses 44 frames a packet, rounded.
    try testing.expectEqual(@as(u32, 44), lostFrames(44_100, 1));
    try testing.expectEqual(@as(u32, 16), lostFrames(16_000, 1));
}

test "a transfer that would fill a second buffer stops, and goes on where it stopped" {
    // Three packets of 8 frames into buffers of 8.
    var data: [3 * 16]u8 = @splat(0);
    for (0..24) |k| data[k * 2] = @intCast(k + 1);
    const list = [_]usbhc.UsbIsoPacket{ .{ .length = 16, .actual = 16 }, .{ .length = 16, .actual = 16 }, .{ .length = 16, .actual = 16 } };
    const transfer = Transfer{ .packets = &list, .data = &data, .room = 16 };
    var samples: [4 * 8 * 2]i16 = @splat(0);
    var ring = Ring{ .samples = &samples, .frames = 8, .buffers = 4 };
    var cursor = Cursor{};
    const mono = Setting{ .channels = 1, .bytes = 2 };
    // The first buffer filled, seven frames of the second: the eighth
    // waits for the first to be handed out.
    try testing.expect(!gather(mono, transfer, 8, &cursor, &ring));
    try testing.expectEqual(@as(u32, 1), cursor.packet);
    try testing.expectEqual(@as(u32, 7), cursor.frame);
    try testing.expectEqual(@as(i16, 1), ring.take().?[0]);
    try testing.expect(!gather(mono, transfer, 8, &cursor, &ring));
    try testing.expectEqual(@as(i16, 9), ring.take().?[0]);
    try testing.expect(gather(mono, transfer, 8, &cursor, &ring));
    const third = ring.take().?;
    try testing.expectEqual(@as(i16, 17), third[0]);
    try testing.expectEqual(@as(i16, 24), third[14]);
    // Round the ring: the fourth buffer next, then the first again.
    try testing.expectEqual(@as(u32, 3), ring.filling);
}

test "a transfer begun after frames the stream went without: as much silence, none after a start, a second at most" {
    var cursor = Cursor{};
    begin(&cursor, 48_000, 3, false);
    try testing.expect(cursor.begun);
    try testing.expectEqual(@as(u32, 144), cursor.silence);
    begin(&cursor, 48_000, 3, true);
    try testing.expectEqual(@as(u32, 0), cursor.silence);
    begin(&cursor, 44_100, 5000, false);
    try testing.expectEqual(@as(u32, 44_100), cursor.silence);
    // The silence goes in first.
    var samples: [2 * 4 * 2]i16 = @splat(-1);
    var ring = Ring{ .samples = &samples, .frames = 4, .buffers = 2 };
    var gap = Cursor{ .begun = true, .silence = 3 };
    var data: [16]u8 = @splat(0);
    data[0] = 5;
    const list = [_]usbhc.UsbIsoPacket{.{ .length = 16, .actual = 2 }};
    const mono = Setting{ .channels = 1, .bytes = 2 };
    try testing.expect(gather(mono, .{ .packets = &list, .data = &data, .room = 16 }, 1, &gap, &ring));
    try testing.expectEqualSlices(i16, &.{ 0, 0, 0, 0, 0, 0, 5, 5 }, ring.take().?[0..8]);
}
