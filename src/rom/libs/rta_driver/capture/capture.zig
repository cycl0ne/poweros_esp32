// SPDX-License-Identifier: MPL-2.0
//! A sink that exists only for the host tests: it keeps what it is given
//! to play - and a source beside it, which records what a test hands it.
//!
//! It is written the way a real driver is written: nothing is kept in the
//! module's own image. `create` allocates one block holding the driver
//! node and the record of what it was asked, and every entry point finds
//! that block again through the node - an op has the sink, the sink has
//! its driver, and the driver is a field of the block. What belongs to one
//! sink - its mode, its ring and what it captured - is in the instance
//! the library allocates beside each handle.
//!
//! Nothing plays its ring, so a test says when a buffer has been played
//! (`played`), as the end of a buffer's DMA would. Every buffer handed
//! back is copied into `captured`, in order, so a test reads exactly what
//! a speaker would have heard. The source is the same the other way
//! round: a test hands it a buffer's samples (`recorded`), as a
//! microphone's DMA would fill one, and that is the buffer it gives next.
//! Made with `mono` in its tags it records one side, in the first half of
//! each frame. A sink made with `own_volume` in its tags has a volume of
//! its own, as a USB speaker's control is: it takes AUDIOCTRL_VOLUME up to
//! as played, keeps it in `volume`, and leaves what is above that to the
//! buffers.

const sdk = @import("sdk");
const exec = sdk.exec;
const ExecBase = sdk.interface.exec.ExecBase;
const rta = sdk.rta;
const TagItem = sdk.utility.TagItem;
const err = rta.errors;

pub const DRIVER_NAME = "capture";

/// The ring: small, so a test sees buffers come round.
pub const buffer_frames: u32 = 8;
pub const buffers: u32 = 2;
/// The buffers a caller handed them in turn may be behind by: a sink's
/// as a ring of five holds them, all but the one being played - its
/// buffers are copied out as they are handed back, so its own ring of
/// `buffers` is never short -, a source's the ring's every one.
const turn_held: u32 = 4;
const ring_held: u32 = buffers;
/// How many samples of what it played it keeps: what fits, then no more.
pub const captured_samples: usize = 512;
/// The rate of its default mode, and of its other: 44.1 kHz.
pub const rate: u32 = 48_000;
pub const cd_rate: u32 = 44_100;
const rates = [_]u32{ rate, cd_rate };
const mode_names = [_][*:0]const u8{ "48000 Hz stereo", "44100 Hz stereo" };
const mono_names = [_][*:0]const u8{ "48000 Hz mono", "44100 Hz mono" };
/// A source's tag: one that records one side.
pub const mono = sdk.utility.TAG_USER | 0x7E57;
/// A sink's tag: one with a volume of its own.
pub const own_volume = sdk.utility.TAG_USER | 0x7E58;
/// SinkControl's answer to AUDIOCTRL_DRIVER: the value it was given and
/// this, so a test sees the call went through.
pub const control_answer: isize = 0x1234;

/// What the sinks were asked to do.
pub const Log = struct {
    created: u32 = 0,
    destroyed: u32 = 0,
    started: u32 = 0,
    stopped: u32 = 0,
    played: u32 = 0,
    last_task: ?*exec.Task = null,
    last_mask: u32 = 0,
    sources_started: u32 = 0,
    sources_stopped: u32 = 0,
    sources_destroyed: u32 = 0,
};

/// Everything the driver has that changes, allocated once by `create`.
pub const State = struct {
    driver: rta.RtaDriver = .{},
    sys: *ExecBase,
    log: Log = .{},
};

/// The driver's state, found through its node.
///
/// INPUTS:
/// - `driver` - the driver this module registered.
pub fn stateOf(driver: *rta.RtaDriver) *State {
    return @fieldParentPtr("driver", driver);
}

fn sinkState(sink: *rta.AudioSink) *State {
    return stateOf(sink.driver.?);
}

/// One sink's own: its modes, the rate it was started at, its ring, which
/// buffer is next, how many have been played and not yet asked for, and
/// what it captured.
pub const Instance = struct {
    modes: [rates.len]rta.AudioMode = @splat(.{}),
    started_rate: u32 = 0,
    ring: [buffers][buffer_frames * 2]i16 = @splat(@splat(0)),
    next: u32 = 0,
    due: u32 = 0,
    captured: [captured_samples]i16 = @splat(0),
    count: usize = 0,
    /// Made with `own_volume`, and the volume its part was set to.
    has_volume: bool = false,
    volume: u32 = rta.sinks.AUDIOGAIN_UNITY,
    /// Whether a start is refused as one with nothing at its end
    /// (`refuse`).
    refused: bool = false,
    /// Whether a late caller is handed every buffer played, in turn
    /// (`inTurn`), rather than one.
    in_turn: bool = false,
};

/// The sink's instance.
///
/// INPUTS:
/// - `sink` - a sink this driver made.
pub fn instanceOf(sink: *rta.AudioSink) *Instance {
    return @ptrCast(@alignCast(sink.instance.?));
}

/// One buffer of the ring has been played, as its DMA's end would say.
///
/// INPUTS:
/// - `sink` - a sink this driver made.
pub fn played(sink: *rta.AudioSink) void {
    instanceOf(sink).due += 1;
}

/// The sink's starts refused from now on with `RTAERR_NO_OUTPUT`, as a
/// socket with nothing in it or a display link with no monitor refuses
/// them - or, `on` false, taken again.
///
/// INPUTS:
/// - `sink` - a sink this driver made.
/// - `on` - whether its starts are refused.
pub fn refuse(sink: *rta.AudioSink, on: bool) void {
    instanceOf(sink).refused = on;
}

/// What the sink has played so far.
///
/// INPUTS:
/// - `sink` - a sink this driver made.
pub fn capturedOf(sink: *rta.AudioSink) []const i16 {
    const instance = instanceOf(sink);
    return instance.captured[0..instance.count];
}

fn createSink(driver: *rta.RtaDriver, sink: *rta.AudioSink, tag_list: ?[*]const TagItem) callconv(.c) i32 {
    const state = stateOf(driver);
    const instance = instanceOf(sink);
    instance.* = .{ .has_volume = tagSet(tag_list, own_volume) };
    for (&instance.modes, rates, mode_names, 0..) |*mode, mode_rate, name, n| {
        mode.* = .{
            .node = .{ .name = name },
            .id = @intCast(n),
            .rate = mode_rate,
            .bits = 16,
            .channels = 2,
            .sides = rta.AUDIOSIDES_LEFT_FIRST,
            .flags = if (n == 0) rta.sinks.AUDIOMF_DEFAULT else 0,
        };
        state.sys.AddTail(&sink.modes, &mode.node);
    }
    sink.ops = &ops;
    sink.buffer_frames = buffer_frames;
    sink.buffers = buffers;
    state.log.created += 1;
    return err.RTAERR_OK;
}

fn destroy(sink: *rta.AudioSink) callconv(.c) void {
    sinkState(sink).log.destroyed += 1;
}

fn start(sink: *rta.AudioSink, mode: *const rta.AudioMode, task: *exec.Task, signal_mask: u32) callconv(.c) i32 {
    const state = sinkState(sink);
    const instance = instanceOf(sink);
    if (instance.refused) return err.RTAERR_NO_OUTPUT;
    instance.started_rate = mode.rate;
    instance.next = 0;
    instance.due = 0;
    instance.ring = @splat(@splat(0));
    state.log.started += 1;
    state.log.last_task = task;
    state.log.last_mask = signal_mask;
    return err.RTAERR_OK;
}

fn stop(sink: *rta.AudioSink) callconv(.c) void {
    sinkState(sink).log.stopped += 1;
}

/// A late caller handed every buffer played since it last asked, one a
/// call, the oldest first - as a ring of five would, the one being
/// played left out - or, `on` false, one for them all, the rest
/// underruns.
///
/// INPUTS:
/// - `sink` - a sink this driver made.
/// - `on` - whether they are handed in turn.
pub fn inTurn(sink: *rta.AudioSink, on: bool) void {
    instanceOf(sink).in_turn = on;
}

/// The buffer after the last one asked for, once one has been played; a
/// late caller gets one, and the others it missed are underruns - or, in
/// turn (`inTurn`), each of them, as long as the ring holds them.
fn buffer(sink: *rta.AudioSink) callconv(.c) ?[*]i16 {
    const instance = instanceOf(sink);
    if (instance.due == 0) return null;
    if (instance.in_turn) {
        if (instance.due > turn_held) {
            sink.underruns +%= instance.due - turn_held;
            instance.due = turn_held;
        }
        instance.due -= 1;
    } else {
        sink.underruns +%= instance.due - 1;
        instance.due = 0;
    }
    const which = instance.next;
    instance.next = (which + 1) % buffers;
    return &instance.ring[which];
}

fn play(sink: *rta.AudioSink, frames: [*]i16) callconv(.c) i32 {
    const instance = instanceOf(sink);
    for (frames[0 .. buffer_frames * 2]) |sample| {
        if (instance.count == captured_samples) break;
        instance.captured[instance.count] = sample;
        instance.count += 1;
    }
    sinkState(sink).log.played += 1;
    return err.RTAERR_OK;
}

/// AUDIOCTRL_DRIVER answered with the value and `control_answer`;
/// AUDIOCTRL_VOLUME, on a sink with a volume, taken up to as played.
fn control(sink: *rta.AudioSink, what: u32, value: isize) callconv(.c) isize {
    if (what == rta.sinks.AUDIOCTRL_DRIVER) return value + control_answer;
    const instance = instanceOf(sink);
    if (what != rta.sinks.AUDIOCTRL_VOLUME or !instance.has_volume) return err.RTAERR_NOT_SUPPORTED;
    if (value < 0) return err.RTAERR_BAD_ARG;
    const gain: u32 = @intCast(value);
    instance.volume = @min(gain, rta.sinks.AUDIOGAIN_UNITY);
    return @max(gain, rta.sinks.AUDIOGAIN_UNITY);
}

const ops = rta.AudioSinkOps{
    .destroy = &destroy,
    .start = &start,
    .stop = &stop,
    .buffer = &buffer,
    .play = &play,
    .control = &control,
};

/// One source's own: its modes, the rate it was started at, its ring, the
/// buffer filled last and how many have been filled and not yet taken.
pub const SourceInstance = struct {
    modes: [rates.len]rta.AudioMode = @splat(.{}),
    started_rate: u32 = 0,
    ring: [buffers][buffer_frames * 2]i16 = @splat(@splat(0)),
    filled: u32 = buffers - 1,
    due: u32 = 0,
    /// Whether a late caller is handed every buffer filled, in turn
    /// (`sourceInTurn`), rather than the latest.
    in_turn: bool = false,
};

/// The source's instance.
///
/// INPUTS:
/// - `source` - a source this driver made.
pub fn sourceInstanceOf(source: *rta.AudioSource) *SourceInstance {
    return @ptrCast(@alignCast(source.instance.?));
}

/// One buffer of the source's ring filled with `samples` - a buffer's
/// worth, `buffer_frames` stereo frames - as its DMA's end would say.
///
/// INPUTS:
/// - `source` - a source this driver made.
/// - `samples` - what was heard, `buffer_frames * 2` of them.
pub fn recorded(source: *rta.AudioSource, samples: []const i16) void {
    const instance = sourceInstanceOf(source);
    instance.filled = (instance.filled + 1) % buffers;
    @memcpy(&instance.ring[instance.filled], samples[0 .. buffer_frames * 2]);
    instance.due += 1;
}

/// Whether `tag` is in the list with a value other than 0.
fn tagSet(tag_list: ?[*]const TagItem, tag: u32) bool {
    const list = tag_list orelse return false;
    var set = false;
    var at: usize = 0;
    while (list[at].tag != sdk.utility.TAG_DONE) : (at += 1) {
        if (list[at].tag == tag) set = list[at].data != 0;
    }
    return set;
}

fn createSource(driver: *rta.RtaDriver, source: *rta.AudioSource, tag_list: ?[*]const TagItem) callconv(.c) i32 {
    const state = stateOf(driver);
    const instance = sourceInstanceOf(source);
    instance.* = .{};
    const one_side = tagSet(tag_list, mono);
    for (&instance.modes, rates, 0..) |*mode, mode_rate, n| {
        mode.* = .{
            .node = .{ .name = if (one_side) mono_names[n] else mode_names[n] },
            .id = @intCast(n),
            .rate = mode_rate,
            .bits = 16,
            .channels = if (one_side) 1 else 2,
            .sides = if (one_side) rta.AUDIOSIDES_MONO else rta.AUDIOSIDES_LEFT_FIRST,
            .flags = if (n == 0) rta.sinks.AUDIOMF_DEFAULT else 0,
        };
        state.sys.AddTail(&source.modes, &mode.node);
    }
    source.ops = &source_ops;
    source.buffer_frames = buffer_frames;
    source.buffers = buffers;
    return err.RTAERR_OK;
}

fn sourceState(source: *rta.AudioSource) *State {
    return stateOf(source.driver.?);
}

fn startSource(source: *rta.AudioSource, mode: *const rta.AudioMode, _: *exec.Task, _: u32) callconv(.c) i32 {
    const instance = sourceInstanceOf(source);
    instance.started_rate = mode.rate;
    instance.due = 0;
    sourceState(source).log.sources_started += 1;
    return err.RTAERR_OK;
}

fn stopSource(source: *rta.AudioSource) callconv(.c) void {
    sourceState(source).log.sources_stopped += 1;
}

/// A late caller handed every buffer filled since it last asked, one a
/// call, the oldest first, as long as the ring holds them - or, `on`
/// false, the latest, the rest overruns.
///
/// INPUTS:
/// - `source` - a source this driver made.
/// - `on` - whether they are handed in turn.
pub fn sourceInTurn(source: *rta.AudioSource, on: bool) void {
    sourceInstanceOf(source).in_turn = on;
}

/// The buffer filled last, once one has been; a late caller gets the
/// latest, and the ones it missed are overruns - or, in turn
/// (`sourceInTurn`), the oldest it has not had.
fn sourceBuffer(source: *rta.AudioSource) callconv(.c) ?[*]const i16 {
    const instance = sourceInstanceOf(source);
    if (instance.due == 0) return null;
    if (!instance.in_turn) {
        source.overruns +%= instance.due - 1;
        instance.due = 0;
        return &instance.ring[instance.filled];
    }
    if (instance.due > ring_held) {
        source.overruns +%= instance.due - ring_held;
        instance.due = ring_held;
    }
    instance.due -= 1;
    return &instance.ring[(instance.filled + ring_held - instance.due) % ring_held];
}

fn destroySource(source: *rta.AudioSource) callconv(.c) void {
    sourceState(source).log.sources_destroyed += 1;
}

const source_ops = rta.AudioSourceOps{
    .destroy = &destroySource,
    .start = &startSource,
    .stop = &stopSource,
    .buffer = &sourceBuffer,
};

const driver_ops = rta.RtaDriverOps{ .create_sink = &createSink, .create_source = &createSource };

/// The driver's state, for a test to register with AddRtaDriver.
///
/// INPUTS:
/// - `sys` - exec.
///
/// RESULT:
/// The state, or null without the memory.
pub fn create(sys: *ExecBase) ?*State {
    const memory = sys.AllocVec(@sizeOf(State), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return null;
    const state: *State = @ptrCast(@alignCast(memory));
    state.* = .{ .sys = sys };
    state.driver = .{
        .node = .{ .name = DRIVER_NAME },
        .version = 1,
        .type = rta.sinks.RTADT_SINK | rta.sinks.RTADT_SOURCE,
        .ops = &driver_ops,
        .instance_size = @max(@sizeOf(Instance), @sizeOf(SourceInstance)),
    };
    return state;
}

/// The state freed, once the driver is off the list.
///
/// INPUTS:
/// - `state` - what `create` made.
pub fn destroyState(state: *State) void {
    state.sys.FreeVec(state);
}
