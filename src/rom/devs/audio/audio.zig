// SPDX-License-Identifier: MPL-2.0
//! audio.device: streams of sound, mixed into the machine's output.
//!
//! Each open is a stream (`sdk/devices/audio.zig`): its own sample form,
//! rate, volume and pan, and a queue of writes. Up to sixteen play at
//! once; a task mixes them into one stereo stream (`mixer.zig`) at the rate
//! the output runs at.
//!
//! The output is a sink of rta.library's: the preferred one when it is on
//! the list (AUDIOCMD_PREFEROUTPUT), else the first, the one its drivers
//! made most wanted - a codec behind a speaker, an amplifier that takes
//! I2S, a stream that plays into nothing on a machine without a sound
//! part - until a program picks another (AUDIOCMD_SETOUTPUT). One that
//! will not start - its driver sees nothing at its end, an HDMI port with
//! no monitor on it - is passed over for the next on the list. The
//! device knows none of them by name; what it reads of a sink is its
//! number, its mode - the rate, how many sides are heard, what the halves
//! of a frame carry - and the ring of buffers it runs on. A change of
//! output is the task's to make, since a sink's driver brings its part
//! up on the task that starts it: the old sink stopped, every stream
//! stepped for the new one's rate where it stood, the new one started.
//!
//! An output its driver deletes while the device plays through it - a
//! DAC unplugged, a file a program is done with - leaves rta.library's
//! list at once and is marked gone, and the task is woken. It stops it,
//! which gives it back, and plays through the preferred output or the
//! first on the list that starts from then on, every stream going on
//! where it was. With none left, a write is answered AUDIOERR_NOOUTPUT,
//! until an output comes: the next write plays through it. A machine
//! whose only outputs come and go - a USB speaker - starts the same way,
//! with none; and so does one none of whose outputs will start yet, which
//! the next write tries again. While there is none and the device is
//! open, the task looks for one by the stand-in's clock (`Standin`), every
//! `look_every` of its buffers - half a second -, and takes one that has
//! come onto the list since it last found none that starts: the writes
//! held when the last went - a song half played - go on through it.
//!
//! rta.library says nothing when a sink comes, so the task looks for the
//! preferred output itself: every `look_every` buffers it plays, while the
//! preferred one is not what it plays through, and every `look_every` of
//! the stand-in's while it plays through none. When it finds it newly on
//! the list it moves to it - once, on its coming, so an output a program
//! chose since stays chosen while the preferred one stays plugged in.
//!
//! An output over a display's link starts only once the display's
//! driver has the link up, and that driver may come after this device's
//! first choice - loaded from the disk. So the first choice is made
//! again (`firstChoiceAgain`) - an output that stands before the one
//! played through and starts now is played through from then on - at two
//! moments: when rtg.library, where the machine has it, tells the task
//! that the boards changed, for an output that was on the list and would
//! not start; and at the task's look, when an output has newly come onto
//! the list before the one played through, as a codec's does a moment
//! after its link is up. Once on its coming, and only while the output
//! played through is the device's own choice: one a program chose stays
//! chosen.
//!
//! The master is the output's: a table of numbers and volumes, the one
//! played through's in force. Starting another output takes its volume
//! from the table, or keeps the one in force when it has none there; a
//! volume set for the output played through, or none, goes into the table
//! too, and the table forgets the one set longest ago when it is full.
//! The master in force is handed to the output's part first
//! (AUDIOCTRL_VOLUME): one with a volume of its own - a USB speaker's
//! control - is set there, and the mix gives it only what the part's
//! range does not reach, so its sound leaves at full scale; for any other
//! the master is a gain in the mix.
//!
//! The table keeps whether each output's sound is off too (AUDIOCMD_MUTE):
//! one that is off is handed none - its part a volume of 0, the mix no
//! gain - while its volume stays in the table for when it is on again,
//! which AUDIOCMD_MASTER puts it.
//!
//! The table keeps each output's equalizer too (AUDIOCMD_EQUALIZER): its
//! bands, in dB. Starting an output tunes the mixer's bands
//! (`mixer.Equalizer`) to its curve at the rate it runs in, flat for one
//! the table has none for; a curve set for the output played through is
//! tuned at once, between two buffers, since the command holds the lock
//! the mix does.
//!
//! A sink may run at more than one rate. The device runs it in the mode
//! that the most open streams play in unconverted: the mode whose rate
//! the most of them have; a tie goes to the sink's default mode, then to
//! the mode with more sides, then to the higher rate. It chooses when it
//! starts a sink, and again when a write would start sound on a device
//! that is quiet - no stream has one - so a change of rate never cuts
//! into sound being heard. That write, too, is the task's to carry out:
//! it stops the sink, starts it in the new mode, and queues the write.
//!
//! A trigger (AUDIOCMD_TRIGGER) is a sound for a moment, on one of the
//! voices that come after the streams' in the mixer: it holds no queue
//! and is handed nothing more, so it is the request itself in a slot,
//! begun at once and replied when the mixer says it has ended. When every
//! slot is taken the one of lowest priority gives way, the oldest of
//! those - a count the device keeps of triggers begun says which. An open
//! for triggers alone points its requests at a unit of the device's that
//! is no stream.
//!
//! Unit 1 is the recording, one open at a time: what the first way in on
//! rta.library's list of sources hears - a codec's microphone input, a
//! USB microphone, or the null source, which hears what the null sink
//! played. Its reads
//! (CMD_READ) wait in the order they came. The task starts the way in
//! when the first comes - its driver brings the part up on the task that
//! starts it - and every buffer it fills is converted (`recorder.zig`)
//! into the read at the front: from the rate the way in runs at to the
//! recording's, from its sides to the recording's channels, at the
//! recording's volume. A read is replied when it is full. What is heard
//! while no read waits is lost, and counted a buffer at a time. Once the
//! recording is closed the task stops the way in. A way in that goes while
//! it records - a USB microphone pulled out - is stopped, which gives it
//! back, and the reads waiting are answered AUDIOERR_NOINPUT with what
//! they hold; the next read starts the next way in on the list. So is one
//! that fills nothing for a second or two (`Watch`) - a codec's input
//! that never starts, a link whose interrupts stopped coming -, said in
//! the log: a recording from it ends rather than waits for ever. An
//! output that plays nothing for as long while something waits to play
//! is started again, up to `watch_restarts` times in a row.
//!
//! A way in and an output of one part - on one line, or of one driver -
//! run at one rate: the way in is started at the rate the output runs at,
//! and while it records, the output is started again only in a mode at
//! its rate.
//!
//! Unit 2 reads the mix back: each open is a reader, a recording as unit
//! 1's is - its reads, its form and rate, its conversion - whose way in is
//! the buffer the task has just mixed for the output, handed to every
//! reader before the output is (`readMix`). So a reader hears what the
//! output is handed, a buffer at a time on the output's clock - silence
//! while nothing plays, and for each buffer the output played again
//! because the task came late (`underruns_seen`) - at the rate the output
//! runs at, which starting
//! another output recomputes every reader's step for. What it gets is the
//! mix at the master in force, whether the mix or the output's part
//! carries it: the mix for an output with a volume of its own is made at
//! what the part's range leaves over, and a reader takes the rest off
//! (`heardGain`). While the output's sound is off the mix is made all the
//! same, at the master, read, and the output handed silence: the sound off
//! is for the room, not for a recording. A reader opened with AUDIOF_FLAT
//! reads the mix flat instead: the voices' sum as the streams make it, at
//! their own volumes and pans, before the master, the equalizer and the
//! output's part, its two sides left then right whatever the output's
//! halves carry - kept by the mixer beside the output's buffer
//! (`mixer.fillKeepingSum`), `keep_frames` at a time, while one reads it. While there is no output and the
//! mix is read, a clock stands in for one (`Standin`): timer.device's
//! E-clock wakes the task at the end of each buffer an output at the last
//! one's rate would have played, counted from its start, and the readers
//! are handed that buffer silent - so a reader's frames keep coming at its
//! rate. The readers are under the device's lock with the rest; the mix
//! hands them what it made and replies their reads, and never waits on
//! one.
//!
//! Nothing is touched until the first OpenDevice. That starts the task,
//! which starts the sink - its driver brings the part up - and from then
//! on the sink raises the task's signal every time a buffer has been
//! played, and the task mixes every buffer the sink hands it, the oldest
//! first - more than one where the task came late, until the sink has
//! none - so the output is fed ahead of itself and nothing waits on a bus
//! at the moment a sample is due. A way in's buffers are taken so too.
//!
//! One with no source has no way in: an open of unit 1 fails. Only the
//! ROM tags of a board that has sound - its own part, an output USB
//! brings, or an emulator's null sink - link the device.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const audio = sdk.devices.audio;
const rta = sdk.rta;
const ExecBase = sdk.interface.exec.ExecBase;
const RtaBase = sdk.interface.rta.RtaBase;
const IOAudio = audio.IOAudio;
const timer = sdk.devices.timer;
const TimerBase = sdk.interface.timer.TimerBase;

const mixer = @import("mixer.zig");
const recorder = @import("recorder.zig");

pub const DEVICE_NAME = audio.AUDIONAME;
const DEVICE_VERSION = 2;
const DEVICE_REVISION = 22;
const BUILD_DATE = "15.12.2026";
const DEVICE_VERSION_STRING =
    "\x00$VER: " ++ DEVICE_NAME ++ " " ++
    std.fmt.comptimePrint("{d}.{d}", .{ DEVICE_VERSION, DEVICE_REVISION }) ++
    " (" ++ BUILD_DATE ++ ")\r\n";

const vec = exec.libraries.vec;

/// Above every task that makes or moves what is shown - rtg.library's
/// frames task, which shares the making of a picture out over every core
/// at 19, and intuition's input and pointer tasks - for a buffer not
/// mixed in time is a gap everyone hears, where a picture a moment late
/// is not seen; and the mix takes a sliver of a core.
const task_pri = 22;
/// The task's stack: 16 KiB on the 32-bit chips, 32 KiB on the 64-bit
/// ones, as input.device's. The task takes some 3.3 KiB of it with a null,
/// a USB or an HDA output - the mix, rta.library's and the sink's calls -,
/// and an interrupt taken while it runs is served on the same stack: its
/// saved registers and its handlers, up to 1.3 KiB more on the 64-bit
/// chips and 0.8 KiB on the ESP32-S3. The rest is for sinks that go
/// deeper: a codec's, a display link's, a Bluetooth link's.
const stack_size = 4096 * @sizeOf(usize);

/// How many streams there are, and sounds played by trigger: a voice of
/// the mixer each, the streams' first.
const max_streams: usize = audio.AUDIO_MAX_STREAMS;
const max_triggers: usize = audio.AUDIO_MAX_TRIGGERS;
comptime {
    std.debug.assert(max_streams + max_triggers == mixer.max_voices);
    std.debug.assert(mixer.eq_bands == audio.AUDIO_EQ_BANDS);
    std.debug.assert(mixer.eq_range == audio.AUDIO_EQ_RANGE);
    for (mixer.eq_frequencies, audio.AUDIO_EQ_FREQUENCIES) |own, sdk_frequency| std.debug.assert(own == sdk_frequency);
}

/// An equalizer's bands, each raised or lowered that many dB.
const Bands = [audio.AUDIO_EQ_BANDS]i8;

/// The rate a stream is stepped for until an output is there: what every
/// output so far runs at. Attaching one steps every stream for its own.
const usual_rate: u32 = 48_000;

/// Buffers played between two looks for the preferred output: half a
/// second of 512 frames at 48 kHz.
const look_every: u32 = 47;

/// How many read the mix at once.
const max_mix_readers: usize = audio.AUDIO_MAX_MIX_READERS;

/// The buffer of the clock that stands in for an output: 512 frames, ten
/// and two thirds milliseconds at 48 kHz - a wake for each, which an
/// output's buffers make as often - and the silence it hands the readers.
const standin_frames: u32 = 512;
const standin_silence: [standin_frames * 2]i16 = @splat(0);

/// The frames of the voices' sum kept at a time for the readers of the mix
/// flat: while one reads, a buffer is mixed in parts of this many.
const keep_frames: u32 = 512;

/// What the table keeps of an output: its number (0 for an empty place),
/// its volume when one was set, its equalizer's bands, and when it was
/// last set, by the count of settings made.
const Kept = extern struct {
    id: u32 = 0,
    volume: u32 = audio.AUDIO_VOLUME_UNITY,
    set: u32 = 0,
    /// Whether `volume` was set: an output with none plays at the volume
    /// in force.
    has_volume: u8 = 0,
    bands: Bands = @splat(0),
    /// Whether its sound is off (AUDIOCMD_MUTE).
    muted: u8 = 0,
};

/// One stream: what an open made, and what every request on it points at
/// (`io_Unit`).
const Stream = extern struct {
    unit: exec.Unit = .{},
    /// Every write on the stream, in the order they play. The first is the
    /// one playing - or the one a stopped stream holds. `handed` says how
    /// many from the front the mixer has been given: none, the one it
    /// plays, or that one and the one it holds behind it (and, for a
    /// moment inside a mix, those it went on to).
    writes: exec.List = .{},
    handed: u32 = 0,
    /// The stream is someone's.
    in_use: u8 = 0,
    /// The form the next write is in.
    format: u8 = audio.AUDIO_S16,
    channels: u8 = 2,
    pad: u8 = 0,
    rate: u32 = 0,
    volume: u32 = audio.AUDIO_VOLUME_UNITY,
    pan: i32 = 0,
};

/// A recording: what the open of unit 1 made - or an open of unit 2, a
/// reader of the mix - and what every request on it points at.
const Recording = extern struct {
    unit: exec.Unit = .{},
    /// The reads, in the order they came; the first is the one filling.
    reads: exec.List = .{},
    /// The recording is someone's.
    in_use: u8 = 0,
    /// Held: what is heard is let go by (CMD_STOP).
    stopped: u8 = 0,
    /// The form the next read is in.
    format: u8 = audio.AUDIO_S16,
    channels: u8 = 2,
    rate: u32 = 0,
    volume: u32 = audio.AUDIO_VOLUME_UNITY,
    /// Frames recorded since the open, counted round at 2^32.
    position: u32 = 0,
    /// Buffers heard since the last read was full with none waiting: a
    /// gap, once a read comes after them.
    starved: u32 = 0,
    /// Buffers heard while no read waited, between two that did: each one
    /// a gap in the recording.
    lost: u32 = 0,
    /// A reader of the mix that reads it flat (AUDIOF_FLAT): the voices'
    /// sum, before the master, the equalizer and the output's part.
    flat: u8 = 0,
    pad: [3]u8 = .{ 0, 0, 0 },
    /// Where the conversion stands in what the way in hears.
    recorder: recorder.Recorder = .{},
};

/// The clock that stands in for an output while there is none and the
/// device is open (`followStandin`): timer.device's E-clock, asked to
/// wake the task at the end of its buffers, `standin_frames` frames at
/// the rate the last output ran at - each deadline counted from the
/// start, so it does not drift. Every buffer ended by then is handed to
/// the readers of the mix as silence and counts towards the look for an
/// output (`lookForPreferred`), as an output's buffers do. It wakes the
/// task every buffer while the mix is read, every `look_every` while it
/// is not.
const Standin = extern struct {
    /// The port the request comes back to, raising the task's own signal,
    /// and the request.
    port: exec.MsgPort = .{},
    timer_io: timer.TimeRequest = .{},
    /// timer.device is open and the request with it.
    running: u8 = 0,
    /// It wakes the task every buffer, for the readers of the mix.
    reading: u8 = 0,
    pad: [2]u8 = .{ 0, 0 },
    /// The rate its buffers are at, the E-clock at its start and the
    /// E-clock's rate, and the buffers it has handed out since.
    rate: u32 = usual_rate,
    start_ticks: u64 = 0,
    eclock_hz: u64 = 0,
    handed: u64 = 0,
};

/// The most buffers the task takes from a sink or a way in at one wake:
/// more than any ring holds, so that a driver that always hands one
/// cannot keep the task from the rest of its work.
const most_a_wake: u32 = 16;

/// How often the watch wakes the task, how many of its wakes in a row a
/// way in or an output may hand nothing before it is taken as stuck -
/// between one and two seconds -, and how many times in a row an output
/// is started again.
const watch_us: u64 = 1_000_000;
const watch_quiet: u32 = 2;
const watch_restarts: u32 = 3;

/// The watch over the way in and the output (`followWatch`): timer.device
/// asked to wake the task every `watch_us` while a way in records or an
/// output is played through. A way in that has filled nothing over
/// `watch_quiet` of its wakes is stopped and its reads answered
/// AUDIOERR_NOINPUT; an output that has played nothing while something
/// waits to play is started again. Without timer.device it does not run.
const Watch = extern struct {
    /// The port the request comes back to, raising the task's own signal,
    /// and the request.
    port: exec.MsgPort = .{},
    timer_io: timer.TimeRequest = .{},
    /// timer.device is open and the request with it.
    running: u8 = 0,
    pad: [3]u8 = .{ 0, 0, 0 },
    /// The buffers the way in filled and the output played, counted as
    /// the task takes them, and as the last wake saw them.
    heard: u32 = 0,
    played: u32 = 0,
    heard_seen: u32 = 0,
    played_seen: u32 = 0,
    /// The wakes in a row each has handed nothing at, and the times in a
    /// row the output was started again.
    heard_quiet: u32 = 0,
    played_quiet: u32 = 0,
    restarts: u32 = 0,
};

const AudioBase = extern struct {
    dev: exec.Device,
    sys_base: *ExecBase,
    /// rta.library, opened by the init and kept: the outputs are its.
    rta_base: *RtaBase,
    /// The streams and their voices, shared by the task's mixer and every
    /// caller's BeginIO: a semaphore, since the mixer holds it for a whole
    /// buffer.
    lock: exec.SignalSemaphore = .{},
    streams: [max_streams]Stream = @splat(.{}),
    voices: [mixer.max_voices]mixer.Voice = @splat(.{}),
    /// The triggers playing, a slot each with the voice `max_streams` on
    /// from it, and the count of triggers begun when each was: the one
    /// that has played longest is the furthest behind the count.
    triggers: [max_triggers]?*IOAudio = @splat(null),
    trigger_began: [max_triggers]u32 = @splat(0),
    triggered: u32 = 0,
    /// What an open for triggers alone points its requests at.
    trigger_unit: exec.Unit = .{},
    /// The device's volume, over every stream (AUDIOCMD_MASTER): the
    /// output's that plays, from `kept`.
    master: u32 = audio.AUDIO_VOLUME_UNITY,
    /// What the mix gives of it: all of it, or what the output's own
    /// volume leaves over; none while the output's sound is off.
    gain: u32 = audio.AUDIO_VOLUME_UNITY,
    /// Whether the sound of the output played through is off
    /// (AUDIOCMD_MUTE): from `kept`, as the master is.
    muted: u32 = 0,
    /// What was set for each output - its volume, its equalizer - and the
    /// count of settings made.
    kept: [audio.AUDIO_MAX_VOLUMES]Kept = @splat(.{}),
    kept_set: u32 = 0,
    /// The equalizer of the output played through: its bands, and the
    /// mixer's filters tuned to them at the rate it runs in.
    bands: Bands = @splat(0),
    pad3: [2]u8 = .{ 0, 0 },
    equalizer: mixer.Equalizer = .{},
    /// The preferred output's number (0: none), whether it was on the list
    /// when the task last looked, and the buffers played since.
    preferred: u32 = 0,
    preferred_here: u32 = 0,
    since_look: u32 = 0,
    task: exec.Task = .{},
    stack: ?*anyopaque = null,
    /// The task is running and its output started.
    ready: u8 = 0,
    started: u8 = 0,
    start_signal: i8 = -1,
    pad: u8 = 0,
    starter: ?*exec.Task = null,
    /// The task a played buffer wakes and the signal it raises, and the
    /// task's signal to end, for an expunge.
    feed_task: ?*exec.Task = null,
    feed_mask: u32 = 0,
    quit_mask: u32 = 0,
    /// The requests the task carries out itself - a change of output, a
    /// write that changes the output's mode - in the order they came, and
    /// the signal that tells it there are some. Under the lock.
    handoff: exec.List = .{},
    command_mask: u32 = 0,
    /// The output played through, once it is started, and what its mode
    /// says: the rate every stream is stepped for, and what the halves of
    /// a frame carry.
    sink: ?*rta.AudioSink = null,
    rate: u32 = usual_rate,
    sides: mixer.Sides = .left_first,
    pad2: [3]u8 = .{ 0, 0, 0 },
    /// The recording, unit 1's.
    record: Recording = .{},
    /// The way in recorded from, once the task has started it, and the
    /// signal a filled buffer of it raises on the task.
    source: ?*rta.AudioSource = null,
    record_mask: u32 = 0,
    /// rtg.library, where the machine has it; what it gave for asking to
    /// be told when the boards change, and the signal it tells the task
    /// with.
    rtg_base: ?*sdk.interface.rtg.RtgBase = null,
    boards_notify: ?*sdk.rtg.RtgNotify = null,
    boards_mask: u32 = 0,
    /// Whether the output played through is the device's own choice: a
    /// program's choice (AUDIOCMD_SETOUTPUT) is left where it is when
    /// the boards change.
    own_choice: u8 = 1,
    /// How many outputs stood on the list before the one played through
    /// at the last look: one more than that is one that came.
    sinks_before: u32 = 0,
    /// The readers of the mix, unit 2's opens.
    mix_readers: [max_mix_readers]Recording = @splat(.{}),
    /// The clock that stands in for an output while there is none, and
    /// the task's signal its request raises.
    standin: Standin = .{},
    standin_mask: u32 = 0,
    /// The watch over the way in and the output, and the task's signal
    /// its request raises.
    watch: Watch = .{},
    watch_mask: u32 = 0,
    /// The output's count of buffers played again (`underruns`) at the
    /// last mix: the ones since are the readers' silence.
    underruns_seen: u32 = 0,
    /// The outputs on the list when the last choice found none that
    /// starts (`outputsOnList`): the look tries again once it changes.
    outputs_tried: u32 = 0,
    /// The voices' sum of the part of a buffer mixed last, for the readers
    /// of the mix flat.
    flat_mix: [keep_frames * 2]i16 = @splat(0),
};

fn audioBase(dev: *exec.Device) *AudioBase {
    return @alignCast(@fieldParentPtr("dev", dev));
}

fn baseOf(io: *exec.IORequest) *AudioBase {
    return audioBase(io.device.?);
}

fn ioAudio(io: *exec.IORequest) *IOAudio {
    const std_req: *exec.IOStdReq = @alignCast(@fieldParentPtr("req", io));
    return @alignCast(@fieldParentPtr("std", std_req));
}

// --- the output -----------------------------------------------------------

/// What the halves of a frame carry, as a mode says it.
fn sidesOf(mode: *const rta.AudioMode) mixer.Sides {
    return switch (mode.sides) {
        rta.AUDIOSIDES_RIGHT_FIRST => .right_first,
        rta.AUDIOSIDES_MONO => .mono,
        else => .left_first,
    };
}

/// The sink started for the feeding task, which its signal wakes every
/// time a buffer has been played, and made the output: every stream open
/// is stepped for its rate. False if it would not start.
fn attachSink(ab: *AudioBase, sink: *rta.AudioSink) bool {
    const sys = ab.sys_base;
    const rb = ab.rta_base;
    // The mode the open streams want, or - if the part will not run in
    // it - its default.
    const chosen = chooseMode(ab, sink);
    _ = rb.SetSinkMode(sink, chosen);
    var code = rb.StartSink(sink, ab.feed_task.?, ab.feed_mask);
    if (code != rta.errors.RTAERR_OK and chosen != rb.FindSinkMode(sink, 0, 0)) {
        _ = rb.SetSinkMode(sink, null);
        code = rb.StartSink(sink, ab.feed_task.?, ab.feed_mask);
    }
    if (code != rta.errors.RTAERR_OK) {
        exec.kprintf(sys, "%s: %s: %s\n", .{ DEVICE_NAME, sink.node.name orelse "?", rb.RtaErrorText(code) });
        return false;
    }
    const mode = rb.SinkMode(sink).?;
    ab.sink = sink;
    ab.underruns_seen = sink.underruns;
    ab.sinks_before = sinksBefore(ab, sink);
    ab.rate = mode.rate;
    ab.sides = sidesOf(mode);
    if (volumeOf(ab, sink.id)) |volume| ab.master = volume;
    ab.muted = @intFromBool(mutedOf(ab, sink.id));
    applyMaster(ab);
    ab.bands = bandsOf(ab, sink.id);
    ab.equalizer.tune(&ab.bands, ab.rate);
    for (0..max_streams) |n| {
        if (ab.streams[n].in_use != 0) ab.voices[n].step = mixer.stepFor(ab.streams[n].rate, ab.rate);
    }
    for (ab.triggers, 0..) |held, slot| {
        if (held) |ioa| ab.voices[max_streams + slot].step = mixer.stepFor(ioa.rate, ab.rate);
    }
    // The readers of the mix read it at this rate, as this output's halves
    // carry it.
    for (&ab.mix_readers) |*reader| {
        if (reader.in_use == 0) continue;
        reader.recorder.step = mixer.stepFor(ab.rate, reader.rate);
        reader.recorder.heard = if (reader.flat != 0) .left_first else ab.sides;
    }
    exec.kprintf(sys, "%s: %s, %d Hz %s, up to %d streams mixed\n", .{
        DEVICE_NAME,
        sink.node.name orelse "?",
        mode.rate,
        @as([*:0]const u8, if (mode.channels == 1) "mono" else "stereo"),
        @as(u32, max_streams),
    });
    return true;
}

/// The output stopped and given back: everything its driver took.
fn detachSink(ab: *AudioBase) void {
    const sink = ab.sink orelse return;
    ab.rta_base.StopSink(sink);
    ab.sink = null;
}

/// The mode of the sink the open streams play in with the least
/// converting: the rule in the header. While a way in of its part
/// records, only a mode at the rate that runs at; null when it has none.
fn chooseMode(ab: *AudioBase, sink: *rta.AudioSink) ?*rta.AudioMode {
    const rb = ab.rta_base;
    const held = heldRate(ab, sink);
    var best: ?*rta.AudioMode = null;
    var best_score: u32 = 0;
    var mode = rb.NextSinkMode(sink, null);
    while (mode) |m| : (mode = rb.NextSinkMode(sink, m)) {
        if (held) |rate| {
            if (m.rate != rate) continue;
        }
        var score: u32 = 0;
        for (&ab.streams) |*stream| {
            if (stream.in_use != 0 and stream.rate == m.rate) score += 1;
        }
        const better = if (best) |b|
            score > best_score or (score == best_score and preferred(m, b))
        else
            true;
        if (better) {
            best = m;
            best_score = score;
        }
    }
    return best;
}

/// Between two modes as many streams want: the default, then the one with
/// more sides, then the higher rate.
fn preferred(mode: *const rta.AudioMode, over: *const rta.AudioMode) bool {
    const default = rta.sinks.AUDIOMF_DEFAULT;
    if ((mode.flags & default != 0) != (over.flags & default != 0)) return mode.flags & default != 0;
    if (mode.channels != over.channels) return mode.channels > over.channels;
    return mode.rate > over.rate;
}

/// Whether the streams open would have the output in another mode than
/// the one it runs in.
fn wantsOtherMode(ab: *AudioBase) bool {
    const sink = ab.sink orelse return false;
    const chosen = chooseMode(ab, sink) orelse return false;
    return chosen != ab.rta_base.SinkMode(sink);
}

/// Nothing plays: no stream has a write, and no trigger plays.
fn quiet(ab: *AudioBase) bool {
    for (&ab.streams) |*stream| {
        if (stream.writes.first() != null) return false;
    }
    return triggersPlaying(ab) == 0;
}

/// The sink of that number, or for 0 the first on the list: the default.
fn sinkOf(ab: *AudioBase, id: u32) ?*rta.AudioSink {
    const rb = ab.rta_base;
    var sink = rb.NextSink(null);
    if (id == 0) return sink;
    while (sink) |each| : (sink = rb.NextSink(each)) {
        if (each.id == id) return each;
    }
    return null;
}

/// What the device plays through when it has to choose, started: the
/// preferred output when it is on the list and starts, else the first on
/// the list that starts - one its driver says has nothing to play into,
/// a socket with nothing in it or a display link with no monitor at its
/// end, is passed over for the next. False if none starts.
fn attachFirstChoice(ab: *AudioBase) bool {
    ab.own_choice = 1;
    const wanted = if (ab.preferred != 0) sinkOf(ab, ab.preferred) else null;
    if (wanted) |sink| {
        if (attachSink(ab, sink)) return true;
    }
    const rb = ab.rta_base;
    var sink = rb.NextSink(null);
    while (sink) |each| : (sink = rb.NextSink(each)) {
        if (each == wanted) continue;
        if (attachSink(ab, each)) return true;
    }
    ab.outputs_tried = outputsOnList(ab);
    return false;
}

/// A mark of the outputs on the list - which, in which order - that
/// changes when one comes or goes.
fn outputsOnList(ab: *AudioBase) u32 {
    const rb = ab.rta_base;
    var mark: u32 = 1;
    var sink = rb.NextSink(null);
    while (sink) |each| : (sink = rb.NextSink(each)) mark = mark *% 31 +% each.id;
    return mark;
}

/// The first choice made again, when the boards changed: a display's
/// link may carry sound now that did not when the output was chosen. The
/// outputs that stand before the one played through - the preferred one,
/// then the list as far as it - are tried in that order, and the first
/// that starts is played through, every stream going on where it was.
/// One that will not start leaves the one before playing. Nothing where
/// a program chose the output, and where the first choice plays. Under
/// the device's lock.
fn firstChoiceAgain(ab: *AudioBase) void {
    if (ab.own_choice == 0) return;
    const playing = ab.sink orelse {
        _ = attachFirstChoice(ab);
        return;
    };
    const wanted = if (ab.preferred != 0) sinkOf(ab, ab.preferred) else null;
    if (wanted) |sink| {
        if (sink == playing) return;
        if (setOutput(ab, sink.id) == 0) return;
    }
    const rb = ab.rta_base;
    var sink = rb.NextSink(null);
    while (sink) |each| : (sink = rb.NextSink(each)) {
        if (each == playing) return;
        if (each == wanted) continue;
        if (setOutput(ab, each.id) == 0) return;
    }
}

/// The volume set for the output of that number, or null for none.
fn volumeOf(ab: *const AudioBase, id: u32) ?u32 {
    if (id == 0) return null;
    for (&ab.kept) |*kept| {
        if (kept.id == id and kept.has_volume != 0) return kept.volume;
    }
    return null;
}

/// Whether the sound of the output of that number is off.
fn mutedOf(ab: *const AudioBase, id: u32) bool {
    if (id == 0) return false;
    for (&ab.kept) |*kept| {
        if (kept.id == id) return kept.muted != 0;
    }
    return false;
}

/// The equalizer set for the output of that number: flat for none.
fn bandsOf(ab: *const AudioBase, id: u32) Bands {
    if (id != 0) {
        for (&ab.kept) |*kept| {
            if (kept.id == id) return kept.bands;
        }
    }
    return @splat(0);
}

/// The table's place for the output of that number, counted as set now:
/// its own, else an empty one, else - made its, emptied - the place of the
/// one set longest ago.
fn keptFor(ab: *AudioBase, id: u32) *Kept {
    var place: usize = 0;
    var found = false;
    for (&ab.kept, 0..) |*kept, at| {
        if (kept.id == id) {
            place = at;
            found = true;
            break;
        }
    }
    if (!found) {
        for (&ab.kept, 0..) |*kept, at| {
            if (kept.id == 0) {
                place = at;
                break;
            }
            if (ab.kept_set -% kept.set > ab.kept_set -% ab.kept[place].set) place = at;
        }
        ab.kept[place] = .{ .id = id };
    }
    ab.kept_set +%= 1;
    ab.kept[place].set = ab.kept_set;
    return &ab.kept[place];
}

/// The output of that number's volume kept, and its sound on.
fn keepVolume(ab: *AudioBase, id: u32, volume: u32) void {
    if (id == 0) return;
    const kept = keptFor(ab, id);
    kept.volume = volume;
    kept.has_volume = 1;
    kept.muted = 0;
}

/// The output of that number's equalizer kept.
fn keepBands(ab: *AudioBase, id: u32, bands: *const Bands) void {
    if (id == 0) return;
    keptFor(ab, id).bands = bands.*;
}

/// AUDIOCMD_MASTER: the volume of the output `output` names, or of the one
/// played through for 0 - in force at once when it is that one - and its
/// sound on again where it was off.
fn setMaster(ab: *AudioBase, output: u32, volume: u32) void {
    const playing: u32 = if (ab.sink) |sink| sink.id else 0;
    const id = if (output != 0) output else playing;
    keepVolume(ab, id, volume);
    if (id != playing) return;
    ab.master = volume;
    ab.muted = 0;
    applyMaster(ab);
}

/// AUDIOCMD_MUTE: the sound of the output `output` names, or of the one
/// played through for 0, off or on again - at once when it is that one;
/// whether it was off before. Under the device's lock.
fn setMuted(ab: *AudioBase, output: u32, off: bool) bool {
    const playing: u32 = if (ab.sink) |sink| sink.id else 0;
    const id = if (output != 0) output else playing;
    if (id == 0) return false;
    const kept = keptFor(ab, id);
    const was = kept.muted != 0;
    kept.muted = @intFromBool(off);
    if (id != playing) return was;
    ab.muted = @intFromBool(off);
    applyMaster(ab);
    return was;
}

/// AUDIOCMD_EQUALIZER: the bands of the output `output` names, or of the
/// one played through for 0 - tuned at once when it is that one. Under
/// the device's lock.
fn setEqualizer(ab: *AudioBase, output: u32, bands: *const Bands) void {
    const playing: u32 = if (ab.sink) |sink| sink.id else 0;
    const id = if (output != 0) output else playing;
    keepBands(ab, id, bands);
    if (id != playing) return;
    ab.bands = bands.*;
    ab.equalizer.tune(&ab.bands, ab.rate);
}

/// Whether every band is in the range a band may be raised or lowered.
fn bandsValid(bands: *const Bands) bool {
    for (bands) |band| {
        if (band > audio.AUDIO_EQ_RANGE or band < -audio.AUDIO_EQ_RANGE) return false;
    }
    return true;
}

/// The master in force handed to the output played through: set at its
/// part when it has a volume of its own, the mix giving what is left;
/// all of it a gain in the mix otherwise. While its sound is off the part
/// is set to 0 and the mix gives nothing, whatever the part's range
/// reaches. Under the device's lock.
fn applyMaster(ab: *AudioBase) void {
    const level: u32 = if (ab.muted != 0) 0 else ab.master;
    ab.gain = level;
    const sink = ab.sink orelse return;
    const rest = ab.rta_base.SinkControl(sink, rta.sinks.AUDIOCTRL_VOLUME, @intCast(level));
    if (rest >= 0 and ab.muted == 0) ab.gain = @intCast(@min(rest, @as(isize, audio.AUDIO_VOLUME_MAX)));
}

/// AUDIOCMD_PREFEROUTPUT, on the task: the output of that number
/// preferred from now on, played through at once when it is on the list.
/// The one preferred already changes nothing - settings handed over again
/// leave an output chosen since where it is. Under the device's lock.
fn preferOutput(ab: *AudioBase, id: u32) void {
    if (id == ab.preferred) return;
    ab.preferred = id;
    ab.preferred_here = 0;
    ab.since_look = 0;
    if (id == 0) return;
    if (sinkOf(ab, id) == null) return;
    ab.preferred_here = 1;
    _ = setOutput(ab, id);
}

/// How many outputs stand on the list before `playing`.
fn sinksBefore(ab: *AudioBase, playing: *rta.AudioSink) u32 {
    const rb = ab.rta_base;
    var before: u32 = 0;
    var sink = rb.NextSink(null);
    while (sink) |each| : (sink = rb.NextSink(each)) {
        if (each == playing) break;
        before += 1;
    }
    return before;
}

/// A look for an output, every `look_every` buffers the output plays or
/// the stand-in counts. With none, the first choice made again once the
/// list has changed since it last found none that starts: an output
/// plugged in is played through, every stream going on where it was.
/// With one, the preferred output moved to once on its coming onto the
/// list; and for an output that came onto the list before the one played
/// through, while that is the device's own choice, the first choice made
/// again, once on its coming. Under the device's lock.
fn lookForPreferred(ab: *AudioBase) void {
    ab.since_look += 1;
    if (ab.since_look < look_every) return;
    ab.since_look = 0;
    const sink = ab.sink orelse {
        if (outputsOnList(ab) != ab.outputs_tried) _ = attachFirstChoice(ab);
        return;
    };
    if (ab.preferred != 0) {
        if (sink.id == ab.preferred) return;
        const here = sinkOf(ab, ab.preferred) != null;
        const came = here and ab.preferred_here == 0;
        ab.preferred_here = @intFromBool(here);
        if (came) {
            _ = setOutput(ab, ab.preferred);
            return;
        }
    }
    const before = sinksBefore(ab, sink);
    const came = before > ab.sinks_before;
    ab.sinks_before = before;
    if (came and ab.own_choice != 0) firstChoiceAgain(ab);
}

/// AUDIOCMD_SETOUTPUT, on the task: the output of that number played
/// through from now on. The streams go on where they were, stepped for
/// its rate; one that will not start leaves the one before playing.
/// Under the device's lock.
fn setOutput(ab: *AudioBase, id: u32) i8 {
    const wanted = sinkOf(ab, id) orelse return audio.AUDIOERR_NOOUTPUT;
    const before = ab.sink;
    if (before == wanted) return 0;
    detachSink(ab);
    if (attachSink(ab, wanted)) return 0;
    if (before) |sink| _ = attachSink(ab, sink);
    return audio.AUDIOERR_NOOUTPUT;
}

/// What a program is told of an output: its number, whether it is the
/// default, the one played through and the preferred one, the most sides
/// any of its modes plays, their rates, its name, its volume - the one in
/// force for one that has none of its own - and its equalizer.
fn outputInfoOf(ab: *AudioBase, sink: *rta.AudioSink) audio.AudioOutputInfo {
    var info: audio.AudioOutputInfo = .{ .id = sink.id };
    if (sink == ab.rta_base.NextSink(null)) info.flags |= audio.AUDIOOF_DEFAULT;
    if (sink == ab.sink) info.flags |= audio.AUDIOOF_CURRENT;
    if (sink.id == ab.preferred) info.flags |= audio.AUDIOOF_PREFERRED;
    if (if (sink == ab.sink) ab.muted != 0 else mutedOf(ab, sink.id)) info.flags |= audio.AUDIOOF_MUTED;
    info.volume = if (sink == ab.sink) ab.master else volumeOf(ab, sink.id) orelse ab.master;
    info.equalizer = if (sink == ab.sink) ab.bands else bandsOf(ab, sink.id);
    var it = sink.modes.iterator();
    while (it.next()) |node| {
        const mode: *rta.AudioMode = @fieldParentPtr("node", node);
        info.channels = @max(info.channels, mode.channels);
        addRate(&info, mode.rate);
    }
    const name = sink.node.name orelse "";
    var at: usize = 0;
    while (name[at] != 0 and at < info.name.len - 1) : (at += 1) info.name[at] = name[at];
    return info;
}

/// A rate put among the info's, in order, once; past the room it has, the
/// rest are left out.
fn addRate(info: *audio.AudioOutputInfo, rate: u32) void {
    const count = info.rate_count;
    var at: u32 = 0;
    while (at < count and info.rates[at] < rate) at += 1;
    if (at < count and info.rates[at] == rate) return;
    if (count == info.rates.len) return;
    var move = count;
    while (move > at) : (move -= 1) info.rates[move] = info.rates[move - 1];
    info.rates[at] = rate;
    info.rate_count = count + 1;
}

/// A request handed to the task: on the list, and the task told.
fn handOff(ab: *AudioBase, io: *exec.IORequest) void {
    const sys = ab.sys_base;
    io.flags &= ~exec.IOF_QUICK;
    sys.AddTail(&ab.handoff, &io.message.node);
    sys.Signal(ab.feed_task.?, ab.command_mask);
}

/// Whether a write waits for the task: one sent after it waits too, so
/// the writes play in the order they were sent.
fn writeHandedOff(ab: *AudioBase) bool {
    var it = ab.handoff.iterator();
    while (it.next()) |node| {
        if (ioOf(node).std.req.command == exec.CMD_WRITE) return true;
    }
    return false;
}

/// The requests handed to the task, in order: a change of output, or of
/// the preferred one, replied when made; a write queued once there is an
/// output - the preferred one or the first on the list that starts, when
/// there was none - in the mode the streams want, if nothing else plays, and
/// replied when it has played, or answered AUDIOERR_NOOUTPUT while there
/// is none. Then the way in started or stopped as the recording now
/// needs.
fn serveCommands(ab: *AudioBase) void {
    const sys = ab.sys_base;
    sys.ObtainSemaphore(&ab.lock);
    defer sys.ReleaseSemaphore(&ab.lock);
    while (sys.RemHead(&ab.handoff)) |node| {
        const ioa = ioOf(node);
        const io = &ioa.std.req;
        if (io.command == exec.CMD_WRITE) {
            const n = streamOf(ab, ioa) orelse {
                io.err = exec.IOERR_OPENFAIL;
                sys.ReplyIO(io);
                continue;
            };
            if (ab.sink == null) _ = attachFirstChoice(ab);
            if (ab.sink == null) {
                io.err = audio.AUDIOERR_NOOUTPUT;
                ioa.std.actual = 0;
                sys.ReplyIO(io);
                continue;
            }
            if (quiet(ab) and wantsOtherMode(ab)) remode(ab);
            queueWrite(ab, n, ioa);
            continue;
        }
        if (io.command == audio.AUDIOCMD_PREFEROUTPUT) {
            preferOutput(ab, ioa.output);
        } else {
            io.err = setOutput(ab, ioa.output);
            // A program's choice, which a change of the boards leaves.
            if (io.err == 0) ab.own_choice = 0;
        }
        ioa.output = if (ab.sink) |sink| sink.id else 0;
        sys.ReplyIO(io);
    }
    followRecording(ab);
    followStandin(ab);
}

/// The output played through deleted by its driver: stopped, which gives
/// it back, and the preferred one or the first on the list that starts
/// played through instead - none, if none does.
fn lostSink(ab: *AudioBase) void {
    if (ab.sink) |sink| {
        if (sink.id == ab.preferred) ab.preferred_here = 0;
    }
    detachSink(ab);
    _ = attachFirstChoice(ab);
}

/// The output started again in the mode the streams want; the same sink,
/// so a gap of a buffer at most, and only while nothing plays.
fn remode(ab: *AudioBase) void {
    const sink = ab.sink orelse return;
    detachSink(ab);
    _ = attachSink(ab, sink);
}

// --- the mix --------------------------------------------------------------

/// Every buffer the output has played and hands back mixed again, the
/// oldest first, until it hands none (SinkBuffer) - one for each that
/// ended since the last wake, so a task that came late fills them all
/// rather than leave them to be played again - and whatever that
/// finished replied. A wake with no buffer played - the output's signal
/// raised for something else - mixes nothing; one for an output deleted
/// under the device moves it to the next. The buffers the output played
/// again because the task came later still are the readers of the mix's
/// silence, before the buffer mixed after them, so a recording keeps the
/// output's clock. Now and then, a look for the preferred output; one
/// that moves to another output ends the round. Under the device's lock.
fn mixBuffer(ab: *AudioBase) void {
    const sink = ab.sink orelse return;
    if (sink.flags & rta.sinks.AUDIOSF_GONE != 0) return lostSink(ab);
    const rb = ab.rta_base;
    var taken: u32 = 0;
    while (taken < most_a_wake and ab.sink == sink) : (taken += 1) {
        const frames = rb.SinkBuffer(sink) orelse return;
        ab.watch.played +%= 1;
        const missed = sink.underruns -% ab.underruns_seen;
        ab.underruns_seen = sink.underruns;
        if (missed != 0) readSilence(ab, @as(u64, missed) * sink.buffer_frames);
        mixInto(ab, frames[0 .. sink.buffer_frames * 2]);
        _ = rb.PlaySinkBuffer(sink, frames);
        lookForPreferred(ab);
    }
}

/// `out` mixed from the streams, handed to the readers of the mix, and the
/// writes that played out replied. While a reader reads the mix flat, it
/// is made `keep_frames` at a time, the voices' sum of each part kept for
/// it. While the output's sound is off the mix is made all the same, at
/// the master, for the readers, and `out` is silence. Under the device's
/// lock.
fn mixInto(ab: *AudioBase, out: []i16) void {
    const level = if (ab.muted != 0) ab.master else ab.gain;
    const keeping = flatReaders(ab) != 0;
    var at: usize = 0;
    while (at < out.len) {
        const part = out[at..][0..if (keeping) @min(out.len - at, ab.flat_mix.len) else out.len];
        const sum: ?[]i16 = if (keeping) ab.flat_mix[0..part.len] else null;
        const done = mixer.fillKeepingSum(&ab.voices, part, sum, ab.sides, mixer.masterGain(level), .{ .context = ab, .next = handNext }, &ab.equalizer);
        readMix(ab, part, level, sum);
        replyPlayed(ab, done);
        at += part.len;
    }
    if (ab.muted != 0) @memset(out, 0);
}

/// The writes and the triggers a fill played to their end replied.
fn replyPlayed(ab: *AudioBase, done: mixer.Done) void {
    for (0..max_streams) |n| {
        for (0..done.ended[n]) |_| playedOut(ab, n);
    }
    for (0..max_triggers) |slot| {
        if (done.ended[max_streams + slot] == 0) continue;
        const ioa = ab.triggers[slot] orelse continue;
        ab.triggers[slot] = null;
        ioa.std.actual = ioa.std.length * @max(ioa.loops, 1);
        ab.sys_base.ReplyIO(&ioa.std.req);
    }
}

/// The mixer has taken over the write it held and asks for the one after
/// it: the first write it has not been given yet.
fn handNext(context: *anyopaque, n: usize) ?mixer.Queued {
    const ab: *AudioBase = @ptrCast(@alignCast(context));
    // A trigger is handed nothing after it.
    if (n >= max_streams) return null;
    const stream = &ab.streams[n];
    const io = writeAt(stream, stream.handed) orelse return null;
    stream.handed += 1;
    return queuedOf(io);
}

/// The write at the front played out by the mixer: replied, with the
/// bytes it played, and the one after it - which the mixer went on with -
/// the front.
fn playedOut(ab: *AudioBase, n: usize) void {
    const stream = &ab.streams[n];
    const front = firstWrite(stream) orelse return;
    _ = ab.sys_base.RemHead(&stream.writes);
    stream.handed -|= 1;
    front.std.actual = front.std.length * @max(front.loops, 1);
    ab.sys_base.ReplyIO(&front.std.req);
}

/// What the mixer is handed of a write: its frames, how often, and the
/// form the stream had when it was sent.
fn queuedOf(io: *IOAudio) mixer.Queued {
    const frame = audio.frameBytes(io.format, io.channels);
    return .{
        .data = @ptrCast(io.std.data),
        .frames = @intCast(io.std.length / frame),
        .loops = io.loops,
        .format = io.format,
        .channels = io.channels,
    };
}

/// The stream's voice given the front write anew, and the one after it to
/// hold - after the front has changed outside a mix. The rate, the gains
/// and whether it is stopped stay the stream's.
fn startFront(ab: *AudioBase, n: usize) void {
    const stream = &ab.streams[n];
    const voice = &ab.voices[n];
    silence(ab, n);
    stream.handed = 0;
    const front = firstWrite(stream) orelse return;
    const first = queuedOf(front);
    voice.data = first.data;
    voice.frames = first.frames;
    voice.format = first.format;
    voice.channels = first.channels;
    voice.loops = first.loops;
    voice.endless = if (first.loops == 0) 1 else 0;
    stream.handed = 1;
    if (writeAt(stream, 1)) |second| {
        voice.queued = queuedOf(second);
        stream.handed = 2;
    }
}

/// A stream's voice with nothing to play. Its step, gains, count of frames
/// played and whether it is stopped stay.
fn silence(ab: *AudioBase, n: usize) void {
    const voice = &ab.voices[n];
    voice.* = .{
        .step = voice.step,
        .gain_left = voice.gain_left,
        .gain_right = voice.gain_right,
        .played = voice.played,
        .stopped = voice.stopped,
    };
}

/// The write at the front taken off: `err` its answer, and the next one
/// started in its place.
fn endFront(ab: *AudioBase, n: usize, err: i8) void {
    const stream = &ab.streams[n];
    const front = firstWrite(stream) orelse return;
    _ = ab.sys_base.RemHead(&stream.writes);
    front.std.req.err = err;
    front.std.actual = 0;
    ab.sys_base.ReplyIO(&front.std.req);
    startFront(ab, n);
}

/// Every write on a stream answered with `err`, and its voice silent -
/// CMD_FLUSH.
fn flushStream(ab: *AudioBase, n: usize, err: i8) void {
    const stream = &ab.streams[n];
    // The stream's writes still with the task go first: they were sent
    // after the ones it holds.
    var node = ab.handoff.first();
    while (node) |each| {
        node = each.next();
        const io = ioOf(each);
        if (io.std.req.command != exec.CMD_WRITE or io.std.req.unit != &stream.unit) continue;
        ab.sys_base.Remove(each);
        io.std.req.err = err;
        io.std.actual = 0;
        ab.sys_base.ReplyIO(&io.std.req);
    }
    while (ab.sys_base.RemHead(&stream.writes)) |queued| {
        const io = ioOf(queued);
        io.std.req.err = err;
        io.std.actual = 0;
        ab.sys_base.ReplyIO(&io.std.req);
    }
    silence(ab, n);
    stream.handed = 0;
}

// --- the triggers ---------------------------------------------------------

/// AUDIOCMD_TRIGGER: the request's sound begun on a trigger voice - a free
/// one, or the one that gives way to it. Null when it plays, to be replied
/// when it has; else what is wrong with it.
fn startTrigger(ab: *AudioBase, ioa: *IOAudio) ?i8 {
    if (!paramsValid(ioa)) return audio.AUDIOERR_BADFORMAT;
    if (ab.sink == null) return audio.AUDIOERR_NOOUTPUT;
    const frame = audio.frameBytes(ioa.format, ioa.channels);
    if (ioa.std.data == null or ioa.std.length == 0 or ioa.std.length % frame != 0 or ioa.std.length / frame > std.math.maxInt(u32)) return exec.IOERR_BADLENGTH;
    const slot = triggerVoice(ab, ioa.std.req.message.node.pri) orelse return audio.AUDIOERR_NOVOICE;
    endTrigger(ab, slot, exec.IOERR_ABORTED);
    ioa.std.req.flags &= ~exec.IOF_QUICK;
    ioa.std.actual = 0;
    ab.triggers[slot] = ioa;
    ab.trigger_began[slot] = ab.triggered;
    ab.triggered +%= 1;
    const g = mixer.gains(ioa.volume, ioa.pan);
    ab.voices[max_streams + slot] = .{
        .data = @ptrCast(ioa.std.data),
        .frames = @intCast(ioa.std.length / frame),
        .format = ioa.format,
        .channels = ioa.channels,
        .loops = ioa.loops,
        .endless = if (ioa.loops == 0) 1 else 0,
        .step = mixer.stepFor(ioa.rate, ab.rate),
        .gain_left = g.left,
        .gain_right = g.right,
    };
    return null;
}

/// The slot a new trigger of priority `pri` plays in: a free one, else
/// the one whose sound has the lowest priority - of those, the one that
/// has played longest - if that is not above `pri`. Null when every
/// sound playing is above it.
fn triggerVoice(ab: *AudioBase, pri: i8) ?usize {
    var chosen: ?usize = null;
    for (ab.triggers, 0..) |held, slot| {
        const ioa = held orelse return slot;
        const its = ioa.std.req.message.node.pri;
        if (its > pri) continue;
        if (chosen) |best| {
            const best_pri = ab.triggers[best].?.std.req.message.node.pri;
            if (its > best_pri) continue;
            if (its == best_pri and ab.triggered -% ab.trigger_began[slot] <= ab.triggered -% ab.trigger_began[best]) continue;
        }
        chosen = slot;
    }
    return chosen;
}

/// The sound in a trigger slot, if there is one, ended before its time:
/// replied with `err`, and its voice silent.
fn endTrigger(ab: *AudioBase, slot: usize, err: i8) void {
    const ioa = ab.triggers[slot] orelse return;
    ab.triggers[slot] = null;
    ab.voices[max_streams + slot] = .{};
    ioa.std.req.err = err;
    ioa.std.actual = 0;
    ab.sys_base.ReplyIO(&ioa.std.req);
}

/// How many triggers play.
fn triggersPlaying(ab: *AudioBase) u32 {
    var count: u32 = 0;
    for (ab.triggers) |held| {
        if (held != null) count += 1;
    }
    return count;
}

// --- the recording --------------------------------------------------------

/// The recording a request was opened on - unit 1's, or a reader of the
/// mix - or null for none.
fn recordingOf(ab: *AudioBase, io: *IOAudio) ?*Recording {
    const unit = io.std.req.unit orelse return null;
    if (unit == &ab.record.unit) return if (ab.record.in_use != 0) &ab.record else null;
    for (&ab.mix_readers) |*reader| {
        if (unit == &reader.unit and reader.in_use != 0) return reader;
    }
    return null;
}

/// Whether a way in and an output are of one part - on one line, or of
/// one driver - and so run at one rate.
fn onePart(source: *rta.AudioSource, sink: *rta.AudioSink) bool {
    if (source.transport) |line| {
        if (sink.transport == line) return true;
    }
    return source.driver == sink.driver;
}

/// The rate a way in recording holds `sink` at: the one it runs at, when
/// it is of the sink's part.
fn heldRate(ab: *AudioBase, sink: *rta.AudioSink) ?u32 {
    const source = ab.source orelse return null;
    if (!onePart(source, sink)) return null;
    return (source.mode orelse return null).rate;
}

/// The mode a way in is started in: the output's rate if it is of the
/// output's part, else the recording's - each if it has a mode at it.
/// Null for its default.
fn sourceMode(ab: *AudioBase, source: *rta.AudioSource) ?*rta.AudioMode {
    const rb = ab.rta_base;
    const wanted = if (ab.sink) |sink| (if (onePart(source, sink)) ab.rate else ab.record.rate) else ab.record.rate;
    var mode = rb.NextSourceMode(source, null);
    while (mode) |m| : (mode = rb.NextSourceMode(source, m)) {
        if (m.rate == wanted) return m;
    }
    return null;
}

/// On the task: the way in started for a recording with a read waiting,
/// and stopped once the recording is closed. Under the device's lock.
fn followRecording(ab: *AudioBase) void {
    const record = &ab.record;
    if (ab.source != null) {
        if (record.in_use == 0) stopRecording(ab);
        return;
    }
    if (record.in_use != 0 and record.reads.first() != null) startRecording(ab);
}

/// The first way in on the list started for the task, its next buffer
/// the first recorded; the reads waiting answered AUDIOERR_NOINPUT if it
/// will not start.
fn startRecording(ab: *AudioBase) void {
    const sys = ab.sys_base;
    const rb = ab.rta_base;
    const source = rb.NextSource(null) orelse {
        endReads(ab, &ab.record, audio.AUDIOERR_NOINPUT);
        return;
    };
    const code = rb.StartSource(source, sourceMode(ab, source), ab.feed_task.?, ab.record_mask);
    if (code != rta.errors.RTAERR_OK) {
        exec.kprintf(sys, "%s: %s: %s\n", .{ DEVICE_NAME, source.node.name orelse "?", rb.RtaErrorText(code) });
        endReads(ab, &ab.record, audio.AUDIOERR_NOINPUT);
        return;
    }
    const mode = source.mode.?;
    ab.source = source;
    // The watch counts from its start: a way in is given its full time
    // to fill its first buffer.
    ab.watch.heard_seen = ab.watch.heard;
    ab.watch.heard_quiet = 0;
    const conversion = &ab.record.recorder;
    conversion.step = mixer.stepFor(mode.rate, ab.record.rate);
    conversion.heard = sidesOf(mode);
    conversion.restart();
    exec.kprintf(sys, "%s: recording from %s, %d Hz %s\n", .{
        DEVICE_NAME,
        source.node.name orelse "?",
        mode.rate,
        @as([*:0]const u8, if (mode.channels == 1) "mono" else "stereo"),
    });
}

/// The way in stopped, and everything its driver took given back.
fn stopRecording(ab: *AudioBase) void {
    const source = ab.source orelse return;
    ab.rta_base.StopSource(source);
    ab.source = null;
}

/// Every buffer the way in has filled and hands out recorded into the
/// recording's reads (`recordHeard`), the oldest first, until it hands
/// none (SourceBuffer) - so a task that came late loses nothing the way
/// in still holds; let go by while the recording is closed. A wake with
/// no buffer filled records nothing. Under the device's lock.
fn recordBuffer(ab: *AudioBase) void {
    const source = ab.source orelse return;
    if (source.flags & rta.sources.AUDIOSRCF_GONE != 0) return lostSource(ab);
    const record = &ab.record;
    var taken: u32 = 0;
    while (taken < most_a_wake) : (taken += 1) {
        const filled = ab.rta_base.SourceBuffer(source) orelse return;
        ab.watch.heard +%= 1;
        const heard = filled[0 .. source.buffer_frames * 2];
        if (record.in_use == 0) {
            recorder.skip(&record.recorder, heard);
        } else {
            recordHeard(ab, record, heard);
        }
    }
}

/// `heard` - a buffer of stereo frames - recorded into `record`'s reads,
/// from the front, each replied once it is full. One heard while the
/// recording is held is let go by; one heard while no read waits is lost
/// - a gap, counted once a read comes after it. Under the device's lock.
fn recordHeard(ab: *AudioBase, record: *Recording, heard: []const i16) void {
    const conversion = &record.recorder;
    if (record.stopped != 0) {
        recorder.skip(conversion, heard);
        return;
    }
    const frames: u32 = @intCast(heard.len / 2);
    while (!recorder.usedUp(conversion, frames)) {
        const front = firstRead(record) orelse {
            record.starved +%= 1;
            recorder.skip(conversion, heard);
            return;
        };
        conversion.format = front.format;
        conversion.channels = front.channels;
        const into: [*]u8 = @ptrCast(front.std.data.?);
        const from: usize = @intCast(front.std.actual);
        const length: usize = @intCast(front.std.length);
        const got = recorder.take(conversion, heard, into[from..length]);
        front.std.actual += got;
        record.position +%= @intCast(got / audio.frameBytes(front.format, front.channels));
        if (front.std.actual == front.std.length) {
            _ = ab.sys_base.RemHead(&record.reads);
            ab.sys_base.ReplyIO(&front.std.req);
        }
    }
    recorder.passed(conversion, heard);
}

/// The way in deleted while it recorded - its part gone: stopped, which
/// gives it back, and the reads waiting answered AUDIOERR_NOINPUT, each
/// with the bytes it holds. Under the device's lock.
fn lostSource(ab: *AudioBase) void {
    const source = ab.source orelse return;
    exec.kprintf(ab.sys_base, "%s: %s has gone\n", .{ DEVICE_NAME, source.node.name orelse "?" });
    stopRecording(ab);
    endReads(ab, &ab.record, audio.AUDIOERR_NOINPUT);
}

fn firstRead(record: *Recording) ?*IOAudio {
    return ioOf(record.reads.first() orelse return null);
}

/// Every read waiting on `record` answered with `err`, each with the bytes
/// it holds.
fn endReads(ab: *AudioBase, record: *Recording, err: i8) void {
    while (ab.sys_base.RemHead(&record.reads)) |node| {
        const io = ioOf(node);
        io.std.req.err = err;
        ab.sys_base.ReplyIO(&io.std.req);
    }
}

/// A command on a recording - unit 1's, or a reader of the mix: true when
/// the device keeps the request - a read queued - to reply it later; else
/// its answer is in `io_Error`. Under the device's lock.
fn recordCommand(ab: *AudioBase, record: *Recording, ioa: *IOAudio) bool {
    const io = &ioa.std.req;
    switch (io.command) {
        exec.CMD_READ => {
            const frame = audio.frameBytes(record.format, record.channels);
            if (ioa.std.data == null or ioa.std.length == 0 or ioa.std.length % frame != 0) {
                io.err = exec.IOERR_BADLENGTH;
                return false;
            }
            // The read keeps the form the recording has now; replied when
            // it is full, not now.
            ioa.format = record.format;
            ioa.channels = record.channels;
            ioa.std.actual = 0;
            io.flags &= ~exec.IOF_QUICK;
            // What was heard while none waited is a gap now: the
            // recording goes on after it.
            record.lost +%= record.starved;
            record.starved = 0;
            ab.sys_base.AddTail(&record.reads, &io.message.node);
            // The way in is the task's to start; the mix is there.
            if (record == &ab.record and ab.source == null) ab.sys_base.Signal(ab.feed_task.?, ab.command_mask);
            return true;
        },
        // A held recording keeps its reads; what is heard meanwhile is not
        // recorded.
        exec.CMD_STOP => record.stopped = 1,
        exec.CMD_START => record.stopped = 0,
        exec.CMD_FLUSH => endReads(ab, record, exec.IOERR_ABORTED),
        exec.CMD_RESET => {
            endReads(ab, record, exec.IOERR_ABORTED);
            record.stopped = 0;
        },
        audio.AUDIOCMD_SETPARAMS => {
            if (paramsValid(ioa)) takeRecordParams(ab, record, ioa) else io.err = audio.AUDIOERR_BADFORMAT;
        },
        else => io.err = exec.IOERR_NOCMD,
    }
    return false;
}

/// The request's form, rate and volume made the recording's: the rate and
/// the volume at once, the form for the reads that follow. A reader of
/// the mix is stepped from the rate the output runs at.
fn takeRecordParams(ab: *AudioBase, record: *Recording, io: *const IOAudio) void {
    record.format = io.format;
    record.channels = io.channels;
    record.rate = io.rate;
    record.volume = io.volume;
    record.recorder.gain = mixer.masterGain(io.volume);
    if (record != &ab.record) {
        record.recorder.step = mixer.stepFor(ab.rate, io.rate);
    } else if (ab.source) |source| {
        record.recorder.step = mixer.stepFor(source.mode.?.rate, io.rate);
    }
}

// --- the mix read back ----------------------------------------------------

/// How many read the mix.
fn mixReaders(ab: *AudioBase) u32 {
    var count: u32 = 0;
    for (&ab.mix_readers) |*reader| count += reader.in_use;
    return count;
}

/// How many read the mix flat.
fn flatReaders(ab: *AudioBase) u32 {
    var count: u32 = 0;
    for (&ab.mix_readers) |*reader| count += reader.in_use & reader.flat;
    return count;
}

/// `heard` - the mix as the output is handed it, made at the volume
/// `mixed_at` - recorded into every reader of the mix, each at its own
/// volume and at the master in force; `sum` - the voices' sum of the same
/// frames - into each that reads it flat, at its own volume alone. Without
/// a sum, `heard` is silence, and silence to every reader. Under the
/// device's lock.
fn readMix(ab: *AudioBase, heard: []const i16, mixed_at: u32, sum: ?[]const i16) void {
    for (&ab.mix_readers) |*reader| {
        if (reader.in_use == 0) continue;
        if (reader.flat != 0) {
            reader.recorder.gain = mixer.masterGain(reader.volume);
            recordHeard(ab, reader, sum orelse heard);
            continue;
        }
        reader.recorder.gain = heardGain(reader.volume, ab.master, mixed_at);
        recordHeard(ab, reader, heard);
    }
}

/// A reader's gain over the mix made at `mixed_at`, in 4096ths: its
/// `volume` - and, where the mix was made at another level than the
/// `master`, what takes it there. An output with a volume of its own is
/// handed the mix at what its part's range leaves over and turns it down
/// to the master itself; the reader does the same. A mix made at nothing
/// is silence at any gain.
fn heardGain(volume: u32, master: u32, mixed_at: u32) i32 {
    if (mixed_at == 0 or mixed_at == master) return mixer.masterGain(volume);
    const scaled = @as(u64, volume) * master / mixed_at;
    return mixer.masterGain(@intCast(@min(scaled, audio.AUDIO_VOLUME_MAX)));
}

/// On the task: the clock that stands in for an output started while
/// there is no output and the device is open - for the readers of the
/// mix, and the look for an output that comes - and stopped once there
/// is one or nothing is open; started again as the first reader of the
/// mix comes or the last goes, to wake the task as often as they need.
/// Under the device's lock.
fn followStandin(ab: *AudioBase) void {
    const standin = &ab.standin;
    const wanted = ab.sink == null and ab.dev.open_cnt != 0;
    const reading = mixReaders(ab) != 0;
    if (standin.running != 0 and (!wanted or reading != (standin.reading != 0))) standinStop(ab);
    if (wanted and standin.running == 0) standinStart(ab);
}

/// The stand-in started on timer.device's E-clock, at the rate the last
/// output ran at, its first wake asked for. Without timer.device it does
/// not run.
fn standinStart(ab: *AudioBase) void {
    const sys = ab.sys_base;
    const standin = &ab.standin;
    standin.timer_io = .{};
    standin.timer_io.node.message.reply_port = &standin.port;
    standin.timer_io.node.message.length = @sizeOf(timer.TimeRequest);
    if (sys.OpenDevice(timer.TIMERNAME, timer.UNIT_WAITECLOCK, &standin.timer_io.node, 0) != 0) return;
    const device: *TimerBase = @ptrCast(standin.timer_io.node.device.?);
    var now: timer.EClockVal = .{};
    standin.eclock_hz = device.ReadEClock(&now);
    standin.start_ticks = now.toTicks();
    standin.rate = ab.rate;
    standin.handed = 0;
    standin.reading = @intFromBool(mixReaders(ab) != 0);
    standin.running = 1;
    standinArm(ab);
}

/// The stand-in's request taken back and timer.device closed. The part of
/// a buffer since its last wake is not handed out: the output that comes
/// goes on from its first.
fn standinStop(ab: *AudioBase) void {
    const sys = ab.sys_base;
    const standin = &ab.standin;
    if (standin.running == 0) return;
    _ = sys.AbortIO(&standin.timer_io.node);
    _ = sys.WaitIO(&standin.timer_io.node);
    sys.CloseDevice(&standin.timer_io.node);
    standin.running = 0;
}

/// When the stand-in's buffer `n` ends, counted from its start, on the
/// E-clock. Worked out wide: a fast E-clock times the frames of a year's
/// buffers is past 64 bits.
fn standinDeadline(standin: *const Standin, n: u64) u64 {
    const since: u128 = @as(u128, n) * standin_frames * standin.eclock_hz / standin.rate;
    return standin.start_ticks +% @as(u64, @truncate(since));
}

/// timer.device asked to wake the task once the stand-in's next buffer
/// has ended - while the mix is read; else its `look_every`th.
fn standinArm(ab: *AudioBase) void {
    const standin = &ab.standin;
    const ahead: u64 = if (standin.reading != 0) 1 else look_every;
    const eclock: *timer.EClockVal = @ptrCast(&standin.timer_io.time);
    eclock.* = timer.EClockVal.fromTicks(standinDeadline(standin, standin.handed + ahead));
    standin.timer_io.node.command = timer.TR_ADDREQUEST;
    ab.sys_base.SendIO(&standin.timer_io.node);
}

/// A wake of the stand-in's: every buffer that has ended by now handed to
/// the readers, and the next wake asked for. A wake for something else
/// does nothing. Under the device's lock.
fn standinTick(ab: *AudioBase) void {
    const standin = &ab.standin;
    if (standin.running == 0) return;
    if (ab.sys_base.GetMsg(&standin.port) == null) return;
    const device: *TimerBase = @ptrCast(standin.timer_io.node.device.?);
    var now: timer.EClockVal = .{};
    _ = device.ReadEClock(&now);
    standinUntil(ab, now.toTicks());
    standinArm(ab);
}

/// Every buffer of the stand-in's that has ended by `now`, an E-clock
/// count, handed to the readers of the mix as silence and counted
/// towards the look for an output, until one is played through. One the
/// task was late for is handed out all the same, so the readers' frames
/// keep up with the clock. Under the device's lock.
fn standinUntil(ab: *AudioBase, now: u64) void {
    const standin = &ab.standin;
    while (ab.sink == null and standinDeadline(standin, standin.handed + 1) <= now) {
        standin.handed += 1;
        readSilence(ab, standin_frames);
        lookForPreferred(ab);
    }
}

/// `frames` frames of silence handed to the readers of the mix, a
/// stand-in's buffer at a time. Under the device's lock.
fn readSilence(ab: *AudioBase, frames: u64) void {
    if (mixReaders(ab) == 0) return;
    var left = frames;
    while (left != 0) {
        const now: usize = @intCast(@min(left, standin_frames));
        readMix(ab, standin_silence[0 .. now * 2], ab.master, null);
        left -= now;
    }
}

// --- the watch ------------------------------------------------------------

/// On the task: the watch started while a way in records or an output
/// is played through, and stopped once neither - a wake a second. Under
/// the device's lock.
fn followWatch(ab: *AudioBase) void {
    const wanted = ab.source != null or ab.sink != null;
    if (wanted and ab.watch.running == 0) watchStart(ab);
    if (!wanted and ab.watch.running != 0) watchStop(ab);
}

/// The watch started on timer.device, counting from now, its first wake
/// asked for.
fn watchStart(ab: *AudioBase) void {
    const watch = &ab.watch;
    watch.timer_io = .{};
    watch.timer_io.node.message.reply_port = &watch.port;
    watch.timer_io.node.message.length = @sizeOf(timer.TimeRequest);
    if (ab.sys_base.OpenDevice(timer.TIMERNAME, timer.UNIT_MICROHZ, &watch.timer_io.node, 0) != 0) return;
    watch.heard_seen = watch.heard;
    watch.played_seen = watch.played;
    watch.heard_quiet = 0;
    watch.played_quiet = 0;
    watch.running = 1;
    watchArm(ab);
}

/// The watch's request taken back and timer.device closed.
fn watchStop(ab: *AudioBase) void {
    const sys = ab.sys_base;
    const watch = &ab.watch;
    if (watch.running == 0) return;
    _ = sys.AbortIO(&watch.timer_io.node);
    _ = sys.WaitIO(&watch.timer_io.node);
    sys.CloseDevice(&watch.timer_io.node);
    watch.running = 0;
}

fn watchArm(ab: *AudioBase) void {
    const watch = &ab.watch;
    watch.timer_io.time = timer.TimeVal.fromMicros(watch_us);
    watch.timer_io.node.command = timer.TR_ADDREQUEST;
    ab.sys_base.SendIO(&watch.timer_io.node);
}

/// The watch's wake: a look (`watchLook`), and the next wake asked for.
/// Under the device's lock.
fn watchTick(ab: *AudioBase) void {
    const watch = &ab.watch;
    if (watch.running == 0) return;
    if (ab.sys_base.GetMsg(&watch.port) == null) return;
    watchLook(ab);
    watchArm(ab);
}

/// What the way in and the output handed since the last look. A way in
/// that has filled nothing over `watch_quiet` looks in a row is stopped,
/// and the reads waiting answered AUDIOERR_NOINPUT with what they hold -
/// a recording from it ends, and says so, rather than wait for ever. An
/// output that has played nothing as long while something waits to play
/// is started again where it is, every stream going on, up to
/// `watch_restarts` times in a row; a buffer played since counts them
/// from nothing again. Under the device's lock.
fn watchLook(ab: *AudioBase) void {
    const sys = ab.sys_base;
    const watch = &ab.watch;
    watch.heard_quiet = if (ab.source != null and watch.heard == watch.heard_seen) watch.heard_quiet + 1 else 0;
    watch.heard_seen = watch.heard;
    if (watch.heard_quiet >= watch_quiet) {
        watch.heard_quiet = 0;
        const source = ab.source.?;
        exec.kprintf(sys, "%s: %s fills nothing - stopped\n", .{ DEVICE_NAME, source.node.name orelse "?" });
        stopRecording(ab);
        endReads(ab, &ab.record, audio.AUDIOERR_NOINPUT);
    }

    if (watch.played != watch.played_seen) watch.restarts = 0;
    watch.played_quiet = if (ab.sink != null and !quiet(ab) and watch.played == watch.played_seen) watch.played_quiet + 1 else 0;
    watch.played_seen = watch.played;
    if (watch.played_quiet >= watch_quiet and watch.restarts < watch_restarts) {
        watch.played_quiet = 0;
        watch.restarts += 1;
        const sink = ab.sink.?;
        exec.kprintf(sys, "%s: %s plays nothing - started again\n", .{ DEVICE_NAME, sink.node.name orelse "?" });
        detachSink(ab);
        if (!attachSink(ab, sink)) _ = attachFirstChoice(ab);
    }
}

fn firstWrite(stream: *Stream) ?*IOAudio {
    return ioOf(stream.writes.first() orelse return null);
}

/// The write `n` places from the front.
fn writeAt(stream: *Stream, n: u32) ?*IOAudio {
    var node = stream.writes.first() orelse return null;
    var left = n;
    while (left > 0) : (left -= 1) node = node.next() orelse return null;
    return ioOf(node);
}

/// The request a node of a stream's writes belongs to.
fn ioOf(node: *exec.Node) *IOAudio {
    const message: *exec.Message = @fieldParentPtr("node", node);
    return ioAudio(@fieldParentPtr("message", message));
}

/// Whether `io` is on `list`, by address.
fn onList(list: *exec.List, io: *IOAudio) bool {
    var it = list.iterator();
    while (it.next()) |node| {
        if (node == &io.std.req.message.node) return true;
    }
    return false;
}

fn audioTask(sys: *ExecBase) callconv(.c) void {
    const ab: *AudioBase = @alignCast(@fieldParentPtr("task", sys.FindTask(null).?));
    const signal = sys.AllocSignal(-1);
    const quit = sys.AllocSignal(-1);
    const carry = sys.AllocSignal(-1);
    const heard = sys.AllocSignal(-1);
    const tick = sys.AllocSignal(-1);
    const watched = sys.AllocSignal(-1);
    const ok = signal >= 0 and quit >= 0 and carry >= 0 and heard >= 0 and tick >= 0 and watched >= 0;
    if (ok) {
        ab.feed_task = &ab.task;
        ab.feed_mask = @as(u32, 1) << @intCast(signal);
        ab.quit_mask = @as(u32, 1) << @intCast(quit);
        ab.command_mask = @as(u32, 1) << @intCast(carry);
        ab.record_mask = @as(u32, 1) << @intCast(heard);
        // The stand-in's request comes back on a port that raises this.
        ab.standin_mask = @as(u32, 1) << @intCast(tick);
        ab.standin.port = .{ .flags = exec.PA_SIGNAL, .sig_bit = @intCast(tick), .sig_task = &ab.task };
        ab.standin.port.msg_list.init(.message);
        // And the watch's on one that raises this.
        ab.watch_mask = @as(u32, 1) << @intCast(watched);
        ab.watch.port = .{ .flags = exec.PA_SIGNAL, .sig_bit = @intCast(watched), .sig_task = &ab.task };
        ab.watch.port.msg_list.init(.message);
        // With no output yet, or one that will not start yet, the first
        // write looks for one. The task runs either way: one that ended
        // here would be started again by the next open on the stack it
        // is still ending on.
        _ = attachFirstChoice(ab);
        followWatch(ab);
        // Told when the boards change: a display's link may carry sound
        // from then on.
        if (ab.rtg_base == null) ab.rtg_base = @ptrCast(sys.OpenLibrary(sdk.rtg.RTGNAME, sdk.rtg.RTG_VERSION));
        if (ab.rtg_base) |rb| {
            const told = sys.AllocSignal(-1);
            if (told >= 0) {
                ab.boards_mask = @as(u32, 1) << @intCast(told);
                ab.boards_notify = rb.AddRtgNotify(&ab.task, ab.boards_mask);
                if (ab.boards_notify == null) ab.boards_mask = 0;
            }
        }
    }
    if (ok) ab.ready = 1;
    if (ab.starter) |starter| {
        ab.starter = null;
        sys.Signal(starter, @as(u32, 1) << @intCast(ab.start_signal));
    }
    if (!ok) return;

    while (true) {
        const got = sys.Wait(ab.feed_mask | ab.quit_mask | ab.command_mask | ab.record_mask | ab.boards_mask | ab.standin_mask | ab.watch_mask);
        if (got & ab.quit_mask != 0) break;
        if (got & ab.boards_mask != 0) {
            sys.ObtainSemaphore(&ab.lock);
            firstChoiceAgain(ab);
            followStandin(ab);
            sys.ReleaseSemaphore(&ab.lock);
        }
        if (got & ab.command_mask != 0) serveCommands(ab);
        if (got & (ab.feed_mask | ab.record_mask | ab.standin_mask | ab.watch_mask) != 0) {
            sys.ObtainSemaphore(&ab.lock);
            if (got & ab.feed_mask != 0) mixBuffer(ab);
            if (got & ab.record_mask != 0) recordBuffer(ab);
            if (got & ab.standin_mask != 0) standinTick(ab);
            if (got & ab.watch_mask != 0) watchTick(ab);
            // An output gone, with none to take its place, or one come.
            followStandin(ab);
            followWatch(ab);
            sys.ReleaseSemaphore(&ab.lock);
        }
    }
    // Expunged: the stand-in, the way in and the output given back, and
    // rtg.library told no more.
    if (ab.rtg_base) |rb| rb.RemRtgNotify(ab.boards_notify);
    ab.boards_notify = null;
    ab.boards_mask = 0;
    standinStop(ab);
    watchStop(ab);
    stopRecording(ab);
    detachSink(ab);
}

/// The task started and waited for, so an open knows whether there is an
/// output. Under the opener's own signal.
fn start(ab: *AudioBase) bool {
    const sys = ab.sys_base;
    if (ab.started != 0) return ab.ready != 0;
    // A task cannot free the stack it is ending on, so a failed bring-up
    // keeps it for the next attempt. The stack is the system's, not the
    // first opener's, which may end long before: the boot shell's SetPrefs.
    const stack = ab.stack orelse blk: {
        const s = sys.AllocMem(stack_size, exec.MEMF_ANY | exec.MEMF_CLEAR | exec.MEMF_SYSTEM) orelse return false;
        ab.stack = s;
        break :blk s;
    };
    const signal = sys.AllocSignal(-1);
    if (signal < 0) return false;
    defer sys.FreeSignal(signal);
    ab.task = .{
        .node = .{ .type = .task, .pri = task_pri, .name = DEVICE_NAME },
        .sp_lower = @intFromPtr(stack),
        .sp_upper = @intFromPtr(stack) + stack_size,
    };
    ab.starter = sys.FindTask(null);
    ab.start_signal = @intCast(signal);
    ab.ready = 0;
    _ = sys.AddTask(&ab.task, &audioTask, null);
    _ = sys.Wait(@as(u32, 1) << @intCast(signal));
    if (ab.ready != 0) ab.started = 1;
    return ab.ready != 0;
}

// --- the streams ----------------------------------------------------------

/// The number of the stream a request was opened on, or null for one that
/// was not opened here.
fn streamOf(ab: *AudioBase, io: *IOAudio) ?usize {
    const unit = io.std.req.unit orelse return null;
    for (&ab.streams, 0..) |*stream, n| {
        if (&stream.unit == unit and stream.in_use != 0) return n;
    }
    return null;
}

/// Whether the request's form, rate, volume and pan are ones the device
/// takes.
fn paramsValid(io: *const IOAudio) bool {
    if (audio.frameBytes(io.format, io.channels) == 0) return false;
    if (io.rate == 0 or io.rate > audio.AUDIO_MAX_RATE) return false;
    if (io.volume > audio.AUDIO_VOLUME_MAX) return false;
    return io.pan >= -audio.AUDIO_PAN_FULL and io.pan <= audio.AUDIO_PAN_FULL;
}

/// The request's form, rate, volume and pan made the stream's: the rate
/// and the gains at once, the form for the writes that follow.
fn takeParams(ab: *AudioBase, n: usize, io: *const IOAudio) void {
    const stream = &ab.streams[n];
    stream.format = io.format;
    stream.channels = io.channels;
    stream.rate = io.rate;
    stream.volume = io.volume;
    stream.pan = io.pan;
    const voice = &ab.voices[n];
    voice.step = mixer.stepFor(io.rate, ab.rate);
    const g = mixer.gains(io.volume, io.pan);
    voice.gain_left = g.left;
    voice.gain_right = g.right;
}

/// How many streams are open.
fn openStreams(ab: *AudioBase) u32 {
    var count: u32 = 0;
    for (&ab.streams) |*stream| count += stream.in_use;
    return count;
}

/// What the device and its output are, for AUDIOCMD_QUERY: the output's
/// mode, the ring it runs through, and its gaps; the way in recorded from
/// - or that a recording would be - and its.
fn infoOf(ab: *AudioBase) audio.AudioInfo {
    const rb = ab.rta_base;
    var info: audio.AudioInfo = .{
        .streams = openStreams(ab),
        .master = ab.master,
        .triggers = triggersPlaying(ab),
        .preferred_id = ab.preferred,
    };
    if (ab.source orelse rb.NextSource(null)) |source| {
        info.has_input = 1;
        info.input = source.node.name;
        info.input_id = source.id;
        info.overruns = source.overruns +% ab.record.lost;
        if (ab.source != null) info.input_rate = source.mode.?.rate;
        var it = source.modes.iterator();
        while (it.next()) |node| {
            const mode: *rta.AudioMode = @fieldParentPtr("node", node);
            info.input_channels = @max(info.input_channels, mode.channels);
        }
    }
    const sink = ab.sink orelse return info;
    const mode = ab.rta_base.SinkMode(sink).?;
    info.muted = ab.muted;
    info.rate = mode.rate;
    info.channels = mode.channels;
    info.bits = mode.bits;
    info.latency = sink.buffer_frames * sink.buffers;
    info.output = sink.node.name;
    info.underruns = sink.underruns;
    info.output_id = sink.id;
    return info;
}

/// As much of an answer as the caller made room for in `std.data`, and
/// how much that was in `std.actual`: one built when the answer was
/// shorter gets the fields it knows. Nothing for a null `std.data`.
fn answer(ioa: *IOAudio, bytes: []const u8) void {
    const into = ioa.std.data orelse return;
    const room: usize = @intCast(@min(ioa.std.length, bytes.len));
    const to: [*]u8 = @ptrCast(into);
    for (0..room) |at| to[at] = bytes[at];
    ioa.std.actual = room;
}

// --- the commands ---------------------------------------------------------

/// BeginIO: every command under the device's lock, which the mixer holds
/// for each buffer, so a command lands between two buffers. A command acts
/// on the stream the request was opened on, or the recording - unit 1's,
/// or a reader of the mix; an open for triggers alone has neither, and
/// takes only the commands that need none.
fn beginIO(dev: *exec.Device, io: *exec.IORequest) callconv(.c) void {
    const ab = audioBase(dev);
    const ioa = ioAudio(io);
    const sys = ab.sys_base;
    io.err = 0;
    io.message.node.type = .message;

    sys.ObtainSemaphore(&ab.lock);
    defer sys.ReleaseSemaphore(&ab.lock);

    const n = streamOf(ab, ioa);
    const recording = recordingOf(ab, ioa);
    if (n == null and recording == null and io.unit != &ab.trigger_unit) {
        io.err = exec.IOERR_OPENFAIL;
        sys.ReplyIO(io);
        return;
    }
    switch (io.command) {
        audio.AUDIOCMD_TRIGGER => {
            // Replied when it has played, not now.
            io.err = startTrigger(ab, ioa) orelse return;
        },
        audio.AUDIOCMD_QUERY => {
            ioa.position = if (n) |own| ab.voices[own].played else if (recording) |record| record.position else 0;
            if (ioa.std.data != null) {
                var info = infoOf(ab);
                // A reader of the mix is told what it lost.
                if (recording) |record| {
                    if (record != &ab.record) info.mix_overruns = record.lost;
                }
                answer(ioa, std.mem.asBytes(&info));
            }
        },
        audio.AUDIOCMD_NEXTOUTPUT, audio.AUDIOCMD_GETOUTPUT, audio.AUDIOCMD_SETOUTPUT, audio.AUDIOCMD_PREFEROUTPUT => {
            // A request from before the output commands has no `output`.
            if (io.message.length < @sizeOf(IOAudio)) {
                io.err = exec.IOERR_BADLENGTH;
            } else if (io.command == audio.AUDIOCMD_SETOUTPUT or io.command == audio.AUDIOCMD_PREFEROUTPUT) {
                // The task's to carry out, replied when it has.
                handOff(ab, io);
                return;
            } else {
                const found = if (io.command == audio.AUDIOCMD_GETOUTPUT) ab.sink else nextOutput(ab, ioa.output);
                if (found) |sink| {
                    ioa.output = sink.id;
                    const info = outputInfoOf(ab, sink);
                    answer(ioa, std.mem.asBytes(&info));
                } else {
                    ioa.output = 0;
                    io.err = audio.AUDIOERR_NOOUTPUT;
                }
            }
        },
        audio.AUDIOCMD_MASTER => {
            // A request from before the output commands sets the volume of
            // the output played through.
            const output = if (io.message.length < @sizeOf(IOAudio)) 0 else ioa.output;
            if (ioa.volume <= audio.AUDIO_VOLUME_MAX) setMaster(ab, output, ioa.volume) else io.err = audio.AUDIOERR_BADFORMAT;
        },
        audio.AUDIOCMD_MUTE => {
            // The output in `output`, which a request from before the
            // output commands has not got.
            if (io.message.length < @sizeOf(IOAudio) or ioa.std.length > 1) {
                io.err = exec.IOERR_BADLENGTH;
            } else {
                ioa.std.actual = @intFromBool(setMuted(ab, ioa.output, ioa.std.length == 1));
            }
        },
        audio.AUDIOCMD_EQUALIZER => {
            // The bands in `std.data`; the output in `output`, which a
            // request from before the output commands has not got.
            if (io.message.length < @sizeOf(IOAudio) or ioa.std.data == null or ioa.std.length < audio.AUDIO_EQ_BANDS) {
                io.err = exec.IOERR_BADLENGTH;
            } else {
                var bands: Bands = undefined;
                @memcpy(&bands, @as([*]const i8, @ptrCast(ioa.std.data.?))[0..audio.AUDIO_EQ_BANDS]);
                if (bandsValid(&bands)) {
                    setEqualizer(ab, ioa.output, &bands);
                    ioa.std.actual = audio.AUDIO_EQ_BANDS;
                } else io.err = audio.AUDIOERR_BADFORMAT;
            }
        },
        // Nothing is cached and nothing is buffered anywhere else.
        exec.CMD_CLEAR, exec.CMD_UPDATE => {},
        else => {
            if (recording) |record| {
                if (recordCommand(ab, record, ioa)) return;
            } else {
                const own = n orelse {
                    io.err = exec.IOERR_NOCMD;
                    sys.ReplyIO(io);
                    return;
                };
                if (streamCommand(ab, own, ioa)) return;
            }
        },
    }
    sys.ReplyIO(io);
}

/// A command on a stream: true when the device keeps the request - a
/// write queued, or handed to the task - to reply it later; else its
/// answer is in `io_Error`. Under the device's lock.
fn streamCommand(ab: *AudioBase, n: usize, ioa: *IOAudio) bool {
    const io = &ioa.std.req;
    const stream = &ab.streams[n];
    switch (io.command) {
        exec.CMD_WRITE => {
            const frame = audio.frameBytes(stream.format, stream.channels);
            if (ioa.std.data == null or ioa.std.length == 0 or ioa.std.length % frame != 0 or ioa.std.length / frame > std.math.maxInt(u32)) {
                io.err = exec.IOERR_BADLENGTH;
            } else {
                // The write keeps the form the stream has now; replied when
                // its frames have been played, not now.
                ioa.format = stream.format;
                ioa.channels = stream.channels;
                ioa.std.actual = 0;
                // One that starts sound on a quiet device, in another mode
                // than the output runs in, waits for the task to change it,
                // as one does while there is no output.
                if (writeHandedOff(ab) or ab.sink == null or (quiet(ab) and wantsOtherMode(ab))) {
                    handOff(ab, io);
                    return true;
                }
                queueWrite(ab, n, ioa);
                return true;
            }
        },
        // A stopped stream holds its write, and those sent to it, until it
        // is started.
        exec.CMD_STOP => ab.voices[n].stopped = 1,
        exec.CMD_START => ab.voices[n].stopped = 0,
        exec.CMD_FLUSH => flushStream(ab, n, exec.IOERR_ABORTED),
        exec.CMD_RESET => {
            flushStream(ab, n, exec.IOERR_ABORTED);
            ab.voices[n].stopped = 0;
        },
        audio.AUDIOCMD_SETPARAMS => {
            if (paramsValid(ioa)) takeParams(ab, n, ioa) else io.err = audio.AUDIOERR_BADFORMAT;
        },
        else => io.err = exec.IOERR_NOCMD,
    }
    return false;
}

/// A write on the stream it was sent on, behind the others: the mixer is
/// handed it at once if it is the front or the one after. Replied when
/// its frames have been played.
fn queueWrite(ab: *AudioBase, n: usize, ioa: *IOAudio) void {
    const stream = &ab.streams[n];
    const io = &ioa.std.req;
    io.flags &= ~exec.IOF_QUICK;
    ab.sys_base.AddTail(&stream.writes, &io.message.node);
    if (stream.handed == 0) {
        startFront(ab, n);
    } else if (stream.handed == 1) {
        ab.voices[n].queued = queuedOf(ioa);
        stream.handed = 2;
    }
}

/// The output after the one of that number, or for 0 the first; null past
/// the last, or for a number no output has.
fn nextOutput(ab: *AudioBase, id: u32) ?*rta.AudioSink {
    const rb = ab.rta_base;
    if (id == 0) return rb.NextSink(null);
    return rb.NextSink(sinkOf(ab, id) orelse return null);
}

/// AbortIO: a write answered IOERR_ABORTED - one waiting taken out, the
/// one playing stopped and the one after it begun - a trigger, stopped,
/// or a read - of the recording or of the mix - with the bytes it holds.
/// -1 for a request the device does not hold.
fn abortIO(dev: *exec.Device, io: *exec.IORequest) callconv(.c) i32 {
    const ab = audioBase(dev);
    const ioa = ioAudio(io);
    const sys = ab.sys_base;
    sys.ObtainSemaphore(&ab.lock);
    defer sys.ReleaseSemaphore(&ab.lock);
    if (io.command == audio.AUDIOCMD_TRIGGER) {
        for (ab.triggers, 0..) |held, slot| {
            if (held != ioa) continue;
            endTrigger(ab, slot, exec.IOERR_ABORTED);
            return 0;
        }
        return -1;
    }
    if (io.command == exec.CMD_READ) {
        const record = recordingOf(ab, ioa) orelse return -1;
        if (!onList(&record.reads, ioa)) return -1;
        sys.Remove(&io.message.node);
        io.err = exec.IOERR_ABORTED;
        sys.ReplyIO(io);
        return 0;
    }
    if (io.command != exec.CMD_WRITE) return -1;
    // One the task has not queued yet is simply taken back.
    if (onList(&ab.handoff, ioa)) {
        sys.Remove(&io.message.node);
        io.err = exec.IOERR_ABORTED;
        ioa.std.actual = 0;
        sys.ReplyIO(io);
        return 0;
    }
    const n = streamOf(ab, ioa) orelse return -1;
    const stream = &ab.streams[n];
    if (!onList(&stream.writes, ioa)) return -1;
    if (firstWrite(stream) == ioa) {
        endFront(ab, n, exec.IOERR_ABORTED);
        return 0;
    }
    const was_held = stream.handed >= 2 and writeAt(stream, 1) == ioa;
    sys.Remove(&io.message.node);
    if (was_held) {
        // The mixer held it behind the playing one: the next write takes
        // its place there.
        const voice = &ab.voices[n];
        if (writeAt(stream, 1)) |next| {
            voice.queued = queuedOf(next);
        } else {
            voice.queued = .{};
            stream.handed = 1;
        }
    }
    io.err = exec.IOERR_ABORTED;
    ioa.std.actual = 0;
    sys.ReplyIO(io);
    return 0;
}

/// OpenDevice: the device's task and hardware the first time, then on
/// unit 0 a stream of the request's form, rate, volume and pan - or, with
/// AUDIOF_TRIGGER, an open for triggers alone - on unit 1 the recording,
/// if the machine has a way in, and on unit 2 a reader of the mix.
fn open(dev: *exec.Device, io: *exec.IORequest, unit_number: u32, flags: u32) callconv(.c) i32 {
    const ab = audioBase(dev);
    if (unit_number != audio.AUDIO_UNIT_PLAY and unit_number != audio.AUDIO_UNIT_RECORD and unit_number != audio.AUDIO_UNIT_MIX) return exec.IOERR_OPENFAIL;
    if (io.message.length < audio.AUDIO_MIN_REQUEST) return exec.IOERR_OPENFAIL;
    // No way in is known before anything is started.
    if (unit_number == audio.AUDIO_UNIT_RECORD and ab.rta_base.NextSource(null) == null) return audio.AUDIOERR_NOINPUT;
    if (!start(ab)) return exec.IOERR_OPENFAIL;
    if (unit_number == audio.AUDIO_UNIT_RECORD) return openRecording(ab, ioAudio(io));
    if (unit_number == audio.AUDIO_UNIT_MIX) return openMix(ab, ioAudio(io), flags);
    if (flags & audio.AUDIOF_TRIGGER != 0) return openForTriggers(ab, ioAudio(io));
    return openStream(ab, ioAudio(io));
}

/// The recording for the request, if its parameters are good and no one
/// records already. Its volume is a gain on what is heard; its pan is
/// not used.
fn openRecording(ab: *AudioBase, io: *IOAudio) i32 {
    const sys = ab.sys_base;
    if (!paramsValid(io)) return audio.AUDIOERR_BADFORMAT;
    sys.ObtainSemaphore(&ab.lock);
    defer sys.ReleaseSemaphore(&ab.lock);
    const record = &ab.record;
    if (record.in_use != 0) return audio.AUDIOERR_NOSTREAM;
    record.in_use = 1;
    record.stopped = 0;
    record.position = 0;
    record.starved = 0;
    takeRecordParams(ab, record, io);
    io.std.req.unit = &record.unit;
    ab.dev.open_cnt += 1;
    ab.dev.flags &= ~exec.LIBF_DELEXP;
    return 0;
}

/// A reader of the mix for the request, if its parameters are good and
/// one is free: it reads from the next buffer mixed - or, with no output,
/// the stand-in's next, which the task is told to start. With AUDIOF_FLAT
/// in `flags` it reads the voices' sum, left then right, before the
/// master, the equalizer and the output's part. Its volume is a gain on
/// what it reads; its pan is not used.
fn openMix(ab: *AudioBase, io: *IOAudio, flags: u32) i32 {
    const sys = ab.sys_base;
    if (!paramsValid(io)) return audio.AUDIOERR_BADFORMAT;
    sys.ObtainSemaphore(&ab.lock);
    defer sys.ReleaseSemaphore(&ab.lock);
    const reader = for (&ab.mix_readers) |*each| {
        if (each.in_use == 0) break each;
    } else return audio.AUDIOERR_NOSTREAM;
    reader.in_use = 1;
    reader.stopped = 0;
    reader.position = 0;
    reader.starved = 0;
    reader.lost = 0;
    reader.flat = @intFromBool(flags & audio.AUDIOF_FLAT != 0);
    reader.recorder = .{ .heard = if (reader.flat != 0) .left_first else ab.sides };
    takeRecordParams(ab, reader, io);
    io.std.req.unit = &reader.unit;
    ab.dev.open_cnt += 1;
    ab.dev.flags &= ~exec.LIBF_DELEXP;
    if (ab.sink == null) sys.Signal(ab.feed_task.?, ab.command_mask);
    return 0;
}

/// An open that takes no stream: its requests point at the device's unit
/// for triggers.
fn openForTriggers(ab: *AudioBase, io: *IOAudio) i32 {
    const sys = ab.sys_base;
    sys.ObtainSemaphore(&ab.lock);
    defer sys.ReleaseSemaphore(&ab.lock);
    io.std.req.unit = &ab.trigger_unit;
    ab.dev.open_cnt += 1;
    ab.dev.flags &= ~exec.LIBF_DELEXP;
    return 0;
}

/// A stream for the request, if its parameters are good and one is free.
fn openStream(ab: *AudioBase, io: *IOAudio) i32 {
    const sys = ab.sys_base;
    if (!paramsValid(io)) return audio.AUDIOERR_BADFORMAT;
    sys.ObtainSemaphore(&ab.lock);
    defer sys.ReleaseSemaphore(&ab.lock);
    const n = for (&ab.streams, 0..) |*stream, n| {
        if (stream.in_use == 0) break n;
    } else return audio.AUDIOERR_NOSTREAM;
    const stream = &ab.streams[n];
    stream.in_use = 1;
    stream.handed = 0;
    ab.voices[n] = .{};
    takeParams(ab, n, io);
    io.std.req.unit = &stream.unit;
    ab.dev.open_cnt += 1;
    ab.dev.flags &= ~exec.LIBF_DELEXP;
    return 0;
}

/// CloseDevice: the stream's writes that are left answered IOERR_ABORTED -
/// a program that forgot them gets them back - and the stream free again;
/// the recording's reads the same, with the bytes each holds, and the task
/// told to stop the way in; a reader of the mix's reads the same, the
/// stand-in waking the task less often from its next wake once none
/// reads, and stopped there once nothing is open. The triggers sent
/// on it play on: their samples are the sender's until each is replied.
fn close(dev: *exec.Device, io: *exec.IORequest) callconv(.c) ?*anyopaque {
    const ab = audioBase(dev);
    const sys = ab.sys_base;
    sys.ObtainSemaphore(&ab.lock);
    if (streamOf(ab, ioAudio(io))) |n| {
        flushStream(ab, n, exec.IOERR_ABORTED);
        ab.voices[n] = .{};
        ab.streams[n].in_use = 0;
    } else if (recordingOf(ab, ioAudio(io))) |record| {
        endReads(ab, record, exec.IOERR_ABORTED);
        record.in_use = 0;
        if (record == &ab.record and ab.source != null) sys.Signal(ab.feed_task.?, ab.command_mask);
    }
    sys.ReleaseSemaphore(&ab.lock);
    io.unit = null;
    dev.open_cnt -= 1;
    return null;
}

/// Expunge: while it is open, or a trigger plays, only marked, to go at
/// the last close. Then the task is told to end - it stops the way in and
/// the output, whose drivers give back everything the parts took - and
/// once it has left its stack, the device goes. exec makes it again from its ROM tag when it is next opened.
fn expunge(dev: *exec.Device) callconv(.c) ?*anyopaque {
    const ab = audioBase(dev);
    const sys = ab.sys_base;
    if (dev.open_cnt != 0 or triggersPlaying(ab) != 0) {
        dev.flags |= exec.LIBF_DELEXP;
        return null;
    }
    if (ab.started != 0) {
        // Without a port to hear the task end on, the device stays.
        const port = sys.CreateMsgPort() orelse {
            dev.flags |= exec.LIBF_DELEXP;
            return null;
        };
        defer sys.DeleteMsgPort(port);
        var ended: exec.Message = .{ .reply_port = port };
        sys.SetTaskEndMsg(&ab.task, &ended);
        sys.Signal(&ab.task, ab.quit_mask);
        while (sys.GetMsg(port) == null) _ = sys.Wait(port.sigMask());
    }
    if (ab.stack) |stack| sys.FreeMem(stack, stack_size);
    sys.CloseLibrary(@ptrCast(@alignCast(ab.rta_base)));
    sys.DetachLibrary(dev);
    const start_of: *anyopaque = @ptrFromInt(@intFromPtr(dev) - dev.neg_size);
    sys.FreeMem(start_of, @as(usize, dev.neg_size) + dev.pos_size);
    return null;
}

fn init(dev: *exec.Device, seg_list: ?*anyopaque, sys_base: *ExecBase) callconv(.c) ?*exec.Device {
    _ = seg_list;
    dev.revision = DEVICE_REVISION;
    const ab = audioBase(dev);
    // Without rta.library there is no output to play through, and no
    // device.
    const library = sys_base.OpenLibrary(rta.RTANAME, rta.RTA_VERSION) orelse return null;
    // The base comes zeroed; what it starts as is its fields' defaults -
    // the master at as recorded - the node exec made kept.
    const made = ab.dev;
    ab.* = .{ .dev = made, .sys_base = sys_base, .rta_base = @ptrCast(library) };
    sys_base.InitSemaphore(&ab.lock);
    ab.handoff.init(.message);
    ab.trigger_unit.msg_port.msg_list.init(.message);
    for (&ab.streams) |*stream| {
        stream.writes.init(.message);
        stream.unit.msg_port.msg_list.init(.message);
    }
    ab.record.reads.init(.message);
    ab.record.unit.msg_port.msg_list.init(.message);
    for (&ab.mix_readers) |*reader| {
        reader.reads.init(.message);
        reader.unit.msg_port.msg_list.init(.message);
    }
    ab.standin.port.msg_list.init(.message);
    return dev;
}

const vectors = [_]*const anyopaque{
    vec(open),
    vec(close),
    vec(expunge),
    vec(exec.libExtFunc),
    vec(beginIO),
    vec(abortIO),
};

const init_table = exec.InitTable{
    .data_size = @sizeOf(AudioBase),
    .vectors = &vectors,
    .vector_count = vectors.len,
    .init = &init,
};

/// What the device speaks, for ObtainDeviceUnits (expansion.library),
/// and where its units come from: its three units, what is played, what
/// is recorded and the mix read back; it is in the ROM of a board with
/// sound, and of an emulator's.
const device_speaks = [_]u32{ sdk.expansion.devices.DEVIF_AUDIO, 0 };
const unit_labels = [_][*:0]const u8{ "Play", "Record", "Mix" };

/// Cold start at 26: after rta.library (33), which it opens, and the
/// sound drivers (31, 32), whose sinks its first open plays through, and
/// before the shell.
export const audio_device_tag: exec.ResidentDevice linksection(".resident") = .{
    .resident = .{
        .match_tag = @ptrCast(&audio_device_tag),
        .flags = exec.RTF_COLDSTART | exec.RTF_AUTOINIT | exec.RTF_DEVICEINFO,
        .version = DEVICE_VERSION,
        .pri = 26,
        .type = .device,
        .name = DEVICE_NAME,
        .id_string = DEVICE_VERSION_STRING[1..], // past the NUL: a C string
        .init = &init_table,
    },
    .speaks = &device_speaks,
    .units = unit_labels.len,
    .unit_labels = &unit_labels,
};

// --- tests (host: ./zig build test) -----------------------------------------
//
// The device made from its ROM tag over rta.library, with the capture
// sink attached as the output - no task. A test that records makes a
// capture source, the machine's way in, and hands it buffers by hand. Opens go straight to the stream
// an open makes, and the mix is driven by hand (`mixInto` stands in for
// the output, or `mixBuffer` through the sink). The sink runs at 48 kHz
// with the sides in order, so a stream at 48 kHz moves a frame an output
// frame and a one-channel stream is heard on both sides.

const testing = std.testing;
const kexec = @import("../../libs/exec/exec.zig");
const rta_lib = @import("../../libs/rta/rta.zig");
const capture = @import("../../libs/rta_driver/capture/capture.zig");

/// What the test's output is called.
const test_output = "Speaker";

fn testDevice() !*AudioBase {
    const rb = try rta_lib.setUpForTests();
    const iface: *RtaBase = @ptrCast(rb);
    const sink_tags = [_]sdk.utility.TagItem{
        .{ .tag = rta.tags.RTAA_Name, .data = @intFromPtr(test_output) },
        .{},
    };
    _ = iface.CreateSinkTagList(capture.DRIVER_NAME, &sink_tags) orelse return error.NoSink;
    const made = kexec.InitResident(kexec.SysBase, &audio_device_tag.resident, null) orelse return error.NoDevice;
    const ab = audioBase(@ptrCast(@alignCast(made)));
    // The test's task stands in for the device's: the sink wakes it, and
    // the commands the task carries out come to it.
    const sys = kexec.SysBase.iface();
    const me = sys.FindTask(null).?;
    const feed = sys.AllocSignal(-1);
    const carry = sys.AllocSignal(-1);
    const heard = sys.AllocSignal(-1);
    ab.feed_task = me;
    ab.feed_mask = @as(u32, 1) << @intCast(feed);
    ab.command_mask = @as(u32, 1) << @intCast(carry);
    ab.record_mask = @as(u32, 1) << @intCast(heard);
    if (!attachSink(ab, iface.NextSink(null).?)) return error.NoOutput;
    return ab;
}

/// The test's ports deleted, the way in and the output stopped and every
/// source and sink deleted, the device expunged - which frees it - and
/// nothing left over.
fn testDeviceGone(ab: *AudioBase, ports: []const *exec.MsgPort) !void {
    for (ports) |port| kexec.SysBase.iface().DeleteMsgPort(port);
    const iface = ab.rta_base;
    stopRecording(ab);
    detachSink(ab);
    while (iface.NextSink(null)) |sink| iface.DeleteSink(sink);
    while (iface.NextSource(null)) |source| iface.DeleteSource(source);
    const sys = kexec.SysBase.iface();
    sys.FreeSignal(@intCast(@ctz(ab.feed_mask)));
    sys.FreeSignal(@intCast(@ctz(ab.command_mask)));
    sys.FreeSignal(@intCast(@ctz(ab.record_mask)));
    _ = kexec.RemDevice(kexec.SysBase, &ab.dev);
    try rta_lib.tearDownForTests(@ptrCast(@alignCast(iface)));
}

/// A request for a 16-bit stream of one channel at the output's rate.
fn requestFor(ab: *AudioBase, port: *exec.MsgPort) IOAudio {
    var io: IOAudio = .{ .channels = 1, .rate = 48_000 };
    io.std.req.message.reply_port = port;
    io.std.req.message.length = @sizeOf(IOAudio);
    io.std.req.device = &ab.dev;
    return io;
}

/// A write of `data` on the stream `from` was opened on, `loops` times.
fn sendWrite(io: *IOAudio, from: *const IOAudio, data: []const u8, loops: u32) void {
    io.std.req.unit = from.std.req.unit;
    io.std.req.command = exec.CMD_WRITE;
    io.std.req.flags = 0;
    io.std.data = @ptrCast(@constCast(data.ptr));
    io.std.length = data.len;
    io.loops = loops;
    kexec.SysBase.iface().SendIO(&io.std.req);
}

/// A command on the stream `from` was opened on, waited for.
fn command(io: *IOAudio, from: *const IOAudio, which: u16) i32 {
    io.std.req.unit = from.std.req.unit;
    io.std.req.command = which;
    io.std.req.flags = 0;
    return kexec.SysBase.iface().DoIO(&io.std.req);
}

fn mix(ab: *AudioBase, comptime frames: usize) [frames * 2]i16 {
    var out: [frames * 2]i16 = undefined;
    mixInto(ab, &out);
    return out;
}

fn replied(port: *exec.MsgPort) ?*exec.Message {
    return kexec.SysBase.iface().GetMsg(port);
}

/// Bytes of 16-bit samples, in the machine's order.
fn pcm16(comptime samples: []const i16) [samples.len * 2]u8 {
    var bytes: [samples.len * 2]u8 = undefined;
    for (samples, 0..) |sample, i| {
        const word: u16 = @bitCast(sample);
        bytes[i * 2] = @truncate(word);
        bytes[i * 2 + 1] = @truncate(word >> 8);
    }
    return bytes;
}

test "an open is a stream of its own, sixteen at most; what it cannot take is refused; a close frees it" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const port = sys.CreateMsgPort().?;

    var requests: [max_streams + 1]IOAudio = undefined;
    for (requests[0..max_streams]) |*io| {
        io.* = requestFor(ab, port);
        try testing.expectEqual(@as(i32, 0), openStream(ab, io));
    }
    try testing.expect(requests[0].std.req.unit != requests[1].std.req.unit);
    try testing.expectEqual(@as(u32, max_streams), openStreams(ab));
    requests[max_streams] = requestFor(ab, port);
    try testing.expectEqual(@as(i32, audio.AUDIOERR_NOSTREAM), openStream(ab, &requests[max_streams]));

    // A form, a channel count, a rate or a pan the device does not take.
    var bad = requestFor(ab, port);
    bad.format = 9;
    try testing.expectEqual(@as(i32, audio.AUDIOERR_BADFORMAT), openStream(ab, &bad));
    bad.format = audio.AUDIO_S16;
    bad.channels = 3;
    try testing.expectEqual(@as(i32, audio.AUDIOERR_BADFORMAT), openStream(ab, &bad));
    bad.channels = 2;
    bad.rate = 0;
    try testing.expectEqual(@as(i32, audio.AUDIOERR_BADFORMAT), openStream(ab, &bad));
    bad.rate = 48_000;
    bad.pan = 2 * audio.AUDIO_PAN_FULL;
    try testing.expectEqual(@as(i32, audio.AUDIOERR_BADFORMAT), openStream(ab, &bad));
    // Unit 1 records: on a machine with no way in it is refused.
    try testing.expectEqual(@as(i32, audio.AUDIOERR_NOINPUT), open(&ab.dev, &bad.std.req, audio.AUDIO_UNIT_RECORD, 0));

    for (requests[0..max_streams]) |*io| _ = close(&ab.dev, &io.std.req);
    try testing.expectEqual(@as(u16, 0), ab.dev.open_cnt);
    try testing.expectEqual(@as(u32, 0), openStreams(ab));
    try testDeviceGone(ab, &.{port});
}

test "writes play one after the other without a gap, and come back with the bytes played" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const port = sys.CreateMsgPort().?;
    var io = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), openStream(ab, &io));

    const a = pcm16(&.{ 100, 200 });
    const b = pcm16(&.{300});
    var first = requestFor(ab, port);
    var second = requestFor(ab, port);
    sendWrite(&first, &io, &a, 1);
    sendWrite(&second, &io, &b, 2);
    try testing.expect(replied(port) == null);
    const out = mix(ab, 6);
    // The one channel on both sides: 100, 200, then 300 twice, then quiet.
    try testing.expectEqualSlices(i16, &.{ 100, 100, 200, 200, 300, 300, 300, 300, 0, 0, 0, 0 }, &out);
    try testing.expect(replied(port) == &first.std.req.message);
    try testing.expect(replied(port) == &second.std.req.message);
    try testing.expectEqual(@as(u64, 4), first.std.actual);
    try testing.expectEqual(@as(u64, 4), second.std.actual);
    try testing.expectEqual(@as(i8, 0), second.std.req.err);

    _ = close(&ab.dev, &io.std.req);
    try testDeviceGone(ab, &.{port});
}

test "each write keeps the form it was sent in; new parameters change the rate and gains at once" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const port = sys.CreateMsgPort().?;
    var io = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), openStream(ab, &io));

    const words = pcm16(&.{1000});
    const bytes = [_]u8{100};
    var first = requestFor(ab, port);
    sendWrite(&first, &io, &words, 1);
    // From here on 8-bit samples, at half the volume.
    var params = requestFor(ab, port);
    params.format = audio.AUDIO_S8;
    params.volume = audio.AUDIO_VOLUME_UNITY / 2;
    try testing.expectEqual(@as(i32, 0), command(&params, &io, audio.AUDIOCMD_SETPARAMS));
    var second = requestFor(ab, port);
    sendWrite(&second, &io, &bytes, 1);
    try testing.expectEqual(audio.AUDIO_S16, first.format);
    try testing.expectEqual(audio.AUDIO_S8, second.format);
    const out = mix(ab, 2);
    try testing.expectEqual(@as(i16, 500), out[0]);
    try testing.expectEqual(@as(i16, 100 * 256 / 2), out[2]);
    _ = replied(port);
    _ = replied(port);

    // Parameters it does not take change nothing.
    params.rate = audio.AUDIO_MAX_RATE + 1;
    try testing.expectEqual(@as(i32, audio.AUDIOERR_BADFORMAT), command(&params, &io, audio.AUDIOCMD_SETPARAMS));
    try testing.expectEqual(audio.AUDIO_S8, ab.streams[0].format);

    _ = close(&ab.dev, &io.std.req);
    try testDeviceGone(ab, &.{port});
}

test "stop holds a stream, start goes on, flush answers its writes aborted" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const port = sys.CreateMsgPort().?;
    var io = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), openStream(ab, &io));

    const note = pcm16(&.{1000});
    var forever = requestFor(ab, port);
    sendWrite(&forever, &io, &note, 0);
    try testing.expectEqual(@as(i16, 1000), mix(ab, 1)[0]);
    var control = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), command(&control, &io, exec.CMD_STOP));
    try testing.expectEqual(@as(i16, 0), mix(ab, 1)[0]);
    try testing.expectEqual(@as(i32, 0), command(&control, &io, exec.CMD_START));
    try testing.expectEqual(@as(i16, 1000), mix(ab, 1)[0]);
    try testing.expect(replied(port) == null);
    try testing.expectEqual(@as(i32, 0), command(&control, &io, exec.CMD_FLUSH));
    try testing.expect(replied(port) == &forever.std.req.message);
    try testing.expectEqual(exec.IOERR_ABORTED, forever.std.req.err);
    try testing.expectEqual(@as(i16, 0), mix(ab, 1)[0]);

    _ = close(&ab.dev, &io.std.req);
    try testDeviceGone(ab, &.{port});
}

test "an abort takes a waiting write out, or ends the one playing and the next goes on" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const port = sys.CreateMsgPort().?;
    var io = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), openStream(ab, &io));

    const a = pcm16(&.{111});
    const b = pcm16(&.{222});
    const c = pcm16(&.{333});
    var first = requestFor(ab, port);
    var held = requestFor(ab, port);
    var third = requestFor(ab, port);
    sendWrite(&first, &io, &a, 0);
    sendWrite(&held, &io, &b, 1);
    sendWrite(&third, &io, &c, 1);
    try testing.expectEqual(@as(i16, 111), mix(ab, 1)[0]);
    // The one the mixer holds behind the playing one, then the playing one.
    try testing.expectEqual(@as(i32, 0), abortIO(&ab.dev, &held.std.req));
    try testing.expectEqual(@as(i32, 0), abortIO(&ab.dev, &first.std.req));
    try testing.expect(replied(port) == &held.std.req.message);
    try testing.expect(replied(port) == &first.std.req.message);
    try testing.expectEqual(exec.IOERR_ABORTED, first.std.req.err);
    try testing.expectEqual(@as(i16, 333), mix(ab, 1)[0]);
    try testing.expectEqual(@as(i16, 0), mix(ab, 1)[0]);
    try testing.expect(replied(port) == &third.std.req.message);
    // A write that is not there any more.
    try testing.expectEqual(@as(i32, -1), abortIO(&ab.dev, &third.std.req));

    _ = close(&ab.dev, &io.std.req);
    try testDeviceGone(ab, &.{port});
}

test "the query says what the output is and how far the stream has got; the master turns everything down" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const port = sys.CreateMsgPort().?;
    var io = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), openStream(ab, &io));

    var info: audio.AudioInfo = .{};
    var ask = requestFor(ab, port);
    ask.std.data = &info;
    ask.std.length = @sizeOf(audio.AudioInfo);
    try testing.expectEqual(@as(i32, 0), command(&ask, &io, audio.AUDIOCMD_QUERY));
    try testing.expectEqual(@as(u32, 48_000), info.rate);
    try testing.expectEqual(@as(u32, 2), info.channels);
    try testing.expectEqual(@as(u32, 16), info.bits);
    try testing.expectEqual(capture.buffer_frames * capture.buffers, info.latency);
    try testing.expectEqualStrings(test_output, std.mem.span(info.output.?));
    try testing.expectEqual(@as(u32, 1), info.streams);
    try testing.expectEqual(@as(u32, max_streams), info.max_streams);
    try testing.expectEqual(@as(u32, 0), info.underruns);
    try testing.expectEqual(@as(u32, 0), ask.position);

    // A caller built when the answer was shorter gets the fields it knows.
    var short: [8]u32 = @splat(0xFFFF_FFFF);
    ask.std.data = &short;
    ask.std.length = 2 * @sizeOf(u32);
    try testing.expectEqual(@as(i32, 0), command(&ask, &io, audio.AUDIOCMD_QUERY));
    try testing.expectEqual(@as(u64, 8), ask.std.actual);
    try testing.expectEqual(@as(u32, 48_000), short[0]);
    try testing.expectEqual(@as(u32, 2), short[1]);
    try testing.expectEqual(@as(u32, 0xFFFF_FFFF), short[2]);

    const note = pcm16(&.{ 1000, 1000, 1000 });
    var write = requestFor(ab, port);
    sendWrite(&write, &io, &note, 0);
    _ = mix(ab, 3);
    ask.std.data = null;
    try testing.expectEqual(@as(i32, 0), command(&ask, &io, audio.AUDIOCMD_QUERY));
    try testing.expectEqual(@as(u32, 3), ask.position);

    var master = requestFor(ab, port);
    master.volume = audio.AUDIO_VOLUME_UNITY / 2;
    try testing.expectEqual(@as(i32, 0), command(&master, &io, audio.AUDIOCMD_MASTER));
    try testing.expectEqual(@as(i16, 500), mix(ab, 1)[0]);
    master.volume = audio.AUDIO_VOLUME_MAX + 1;
    try testing.expectEqual(@as(i32, audio.AUDIOERR_BADFORMAT), command(&master, &io, audio.AUDIOCMD_MASTER));

    _ = close(&ab.dev, &io.std.req);
    try testing.expect(replied(port) == &write.std.req.message);
    try testDeviceGone(ab, &.{port});
}

test "an output with a volume of its own is set there, and the mix gives it what its range leaves" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const rb = ab.rta_base;
    const port = sys.CreateMsgPort().?;
    var io = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), openStream(ab, &io));
    const own_tags = [_]sdk.utility.TagItem{
        .{ .tag = rta.tags.RTAA_Name, .data = @intFromPtr("USB speaker") },
        .{ .tag = rta.tags.RTAA_Priority, .data = @bitCast(@as(isize, -1)) },
        .{ .tag = capture.own_volume, .data = 1 },
        .{},
    };
    const usb_speaker = rb.CreateSinkTagList(capture.DRIVER_NAME, &own_tags).?;
    var ask = requestFor(ab, port);
    try testing.expectEqual(@as(i8, 0), outputCommand(ab, &ask, &io, audio.AUDIOCMD_SETOUTPUT, usb_speaker.id, null));
    try testing.expectEqual(usb_speaker, ab.sink.?);

    const note = pcm16(&.{ 1000, 1000, 1000 });
    var write = requestFor(ab, port);
    sendWrite(&write, &io, &note, 0);
    // Half: all of it at the part, the mix at full scale; the query says
    // the master.
    var master = requestFor(ab, port);
    master.volume = audio.AUDIO_VOLUME_UNITY / 2;
    try testing.expectEqual(@as(i32, 0), command(&master, &io, audio.AUDIOCMD_MASTER));
    try testing.expectEqual(audio.AUDIO_VOLUME_UNITY / 2, capture.instanceOf(usb_speaker).volume);
    try testing.expectEqual(@as(i16, 1000), mix(ab, 1)[0]);
    var info: audio.AudioInfo = .{};
    var query = requestFor(ab, port);
    query.std.data = &info;
    query.std.length = @sizeOf(audio.AudioInfo);
    try testing.expectEqual(@as(i32, 0), command(&query, &io, audio.AUDIOCMD_QUERY));
    try testing.expectEqual(audio.AUDIO_VOLUME_UNITY / 2, info.master);
    // Twice as loud: the part at its most, the rest in the mix.
    master.volume = 2 * audio.AUDIO_VOLUME_UNITY;
    try testing.expectEqual(@as(i32, 0), command(&master, &io, audio.AUDIOCMD_MASTER));
    try testing.expectEqual(audio.AUDIO_VOLUME_UNITY, capture.instanceOf(usb_speaker).volume);
    try testing.expectEqual(@as(i16, 2000), mix(ab, 1)[0]);

    // The speaker has no volume of its own: the mix carries its master,
    // a quarter, and the USB speaker's part keeps what it was set to.
    master.volume = audio.AUDIO_VOLUME_UNITY / 4;
    master.output = ab.rta_base.NextSink(null).?.id;
    try testing.expectEqual(@as(i32, 0), command(&master, &io, audio.AUDIOCMD_MASTER));
    try testing.expectEqual(@as(i8, 0), outputCommand(ab, &ask, &io, audio.AUDIOCMD_SETOUTPUT, master.output, null));
    try testing.expectEqual(@as(i16, 250), mix(ab, 1)[0]);
    try testing.expectEqual(audio.AUDIO_VOLUME_UNITY, capture.instanceOf(usb_speaker).volume);

    _ = close(&ab.dev, &io.std.req);
    try testing.expect(replied(port) == &write.std.req.message);
    try testDeviceGone(ab, &.{port});
}

test "a write is whole frames, or it is refused" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const port = sys.CreateMsgPort().?;
    var io = requestFor(ab, port);
    io.channels = 2;
    try testing.expectEqual(@as(i32, 0), openStream(ab, &io));
    const three = [_]u8{ 1, 2, 3 };
    var write = requestFor(ab, port);
    write.std.data = @ptrCast(@constCast(&three));
    write.std.length = three.len;
    try testing.expectEqual(@as(i32, exec.IOERR_BADLENGTH), command(&write, &io, exec.CMD_WRITE));
    write.std.data = null;
    write.std.length = 4;
    try testing.expectEqual(@as(i32, exec.IOERR_BADLENGTH), command(&write, &io, exec.CMD_WRITE));
    _ = close(&ab.dev, &io.std.req);
    try testDeviceGone(ab, &.{port});
}

test "the output's buffers are mixed as it plays them, and what it misses is counted" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const port = sys.CreateMsgPort().?;
    var io = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), openStream(ab, &io));
    const sink = ab.sink.?;

    var samples: [capture.buffer_frames * 2]i16 = undefined;
    for (&samples, 0..) |*sample, i| sample.* = @intCast(i + 1);
    const data = std.mem.sliceAsBytes(&samples);
    var write = requestFor(ab, port);
    sendWrite(&write, &io, data, 1);
    // Nothing played yet: nothing to mix into.
    mixBuffer(ab);
    try testing.expectEqual(@as(usize, 0), capture.capturedOf(sink).len);
    // Two buffers played: the one played into, and one missed.
    capture.played(sink);
    capture.played(sink);
    mixBuffer(ab);
    const heard = capture.capturedOf(sink);
    try testing.expectEqual(@as(usize, capture.buffer_frames * 2), heard.len);
    for (0..capture.buffer_frames) |frame| {
        try testing.expectEqual(samples[frame], heard[frame * 2]);
        try testing.expectEqual(samples[frame], heard[frame * 2 + 1]);
    }
    try testing.expectEqual(@as(u32, 1), sink.underruns);
    capture.played(sink);
    mixBuffer(ab);
    try testing.expectEqual(@as(usize, capture.buffer_frames * 4), capture.capturedOf(sink).len);
    try testing.expectEqual(samples[capture.buffer_frames], capture.capturedOf(sink)[capture.buffer_frames * 2]);
    // The write played out: replied at the mix that finds it ended, which
    // is quiet.
    capture.played(sink);
    mixBuffer(ab);
    try testing.expect(replied(port) == &write.std.req.message);
    try testing.expectEqual(@as(i16, 0), capture.capturedOf(sink)[capture.buffer_frames * 4]);

    _ = close(&ab.dev, &io.std.req);
    try testDeviceGone(ab, &.{port});
}

/// An output command on the stream `from` was opened on, sent; one the
/// task carries out is served as the task would.
fn outputCommand(ab: *AudioBase, io: *IOAudio, from: *const IOAudio, which: u16, output: u32, info: ?*audio.AudioOutputInfo) i8 {
    const sys = kexec.SysBase.iface();
    io.std.req.unit = from.std.req.unit;
    io.std.req.command = which;
    io.std.req.flags = 0;
    io.std.data = info;
    io.std.length = @sizeOf(audio.AudioOutputInfo);
    io.output = output;
    sys.SendIO(&io.std.req);
    serveCommands(ab);
    return @intCast(sys.WaitIO(&io.std.req));
}

test "the outputs are listed in order and one is chosen; the streams go on where they were" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const rb = ab.rta_base;
    const head_tags = [_]sdk.utility.TagItem{
        .{ .tag = rta.tags.RTAA_Name, .data = @intFromPtr("Headphones") },
        .{ .tag = rta.tags.RTAA_Priority, .data = @bitCast(@as(isize, -1)) },
        .{},
    };
    const headphones = rb.CreateSinkTagList(capture.DRIVER_NAME, &head_tags).?;
    const speaker = ab.sink.?;
    const port = sys.CreateMsgPort().?;
    var io = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), openStream(ab, &io));

    // Speaker first - the default, and played through - then the
    // headphones, then no more.
    var info: audio.AudioOutputInfo = .{};
    var ask = requestFor(ab, port);
    try testing.expectEqual(@as(i8, 0), outputCommand(ab, &ask, &io, audio.AUDIOCMD_NEXTOUTPUT, 0, &info));
    try testing.expectEqual(speaker.id, ask.output);
    try testing.expectEqual(speaker.id, info.id);
    try testing.expectEqual(audio.AUDIOOF_DEFAULT | audio.AUDIOOF_CURRENT, info.flags);
    try testing.expectEqualStrings(test_output, std.mem.sliceTo(&info.name, 0));
    try testing.expectEqual(@as(u32, 2), info.channels);
    // Its two rates, lowest first.
    try testing.expectEqual(@as(u32, 2), info.rate_count);
    try testing.expectEqual(capture.cd_rate, info.rates[0]);
    try testing.expectEqual(capture.rate, info.rates[1]);
    try testing.expectEqual(@as(i8, 0), outputCommand(ab, &ask, &io, audio.AUDIOCMD_NEXTOUTPUT, ask.output, &info));
    try testing.expectEqual(headphones.id, ask.output);
    try testing.expectEqual(@as(u32, 0), info.flags);
    try testing.expectEqualStrings("Headphones", std.mem.sliceTo(&info.name, 0));
    try testing.expectEqual(audio.AUDIOERR_NOOUTPUT, outputCommand(ab, &ask, &io, audio.AUDIOCMD_NEXTOUTPUT, ask.output, &info));
    try testing.expectEqual(@as(u32, 0), ask.output);

    // A tone counting up, a buffer of it played on the speaker.
    var samples: [capture.buffer_frames * 4]i16 = undefined;
    for (&samples, 0..) |*sample, i| sample.* = @intCast(i + 1);
    var write = requestFor(ab, port);
    sendWrite(&write, &io, std.mem.sliceAsBytes(&samples), 1);
    capture.played(speaker);
    mixBuffer(ab);
    try testing.expectEqual(@as(i16, 1), capture.capturedOf(speaker)[0]);

    // Over to the headphones: the speaker stopped, and the tone goes on
    // there from where it was.
    try testing.expectEqual(@as(i8, 0), outputCommand(ab, &ask, &io, audio.AUDIOCMD_SETOUTPUT, headphones.id, null));
    try testing.expectEqual(headphones, ab.sink.?);
    try testing.expect(speaker.flags & rta.sinks.AUDIOSF_RUNNING == 0);
    capture.played(headphones);
    mixBuffer(ab);
    const heard = capture.capturedOf(headphones);
    try testing.expectEqual(@as(i16, capture.buffer_frames + 1), heard[0]);
    var query = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), command(&query, &io, audio.AUDIOCMD_QUERY));
    try testing.expectEqual(@as(u32, 2 * capture.buffer_frames), query.position);
    try testing.expectEqual(@as(i8, 0), outputCommand(ab, &ask, &io, audio.AUDIOCMD_GETOUTPUT, 0, &info));
    try testing.expectEqual(headphones.id, ask.output);
    try testing.expectEqual(audio.AUDIOOF_CURRENT, info.flags);

    // A number no output has changes nothing; 0 is the default again.
    try testing.expectEqual(audio.AUDIOERR_NOOUTPUT, outputCommand(ab, &ask, &io, audio.AUDIOCMD_SETOUTPUT, headphones.id +% 7, null));
    try testing.expectEqual(headphones, ab.sink.?);
    try testing.expectEqual(@as(i8, 0), outputCommand(ab, &ask, &io, audio.AUDIOCMD_SETOUTPUT, 0, null));
    try testing.expectEqual(speaker, ab.sink.?);
    try testing.expectEqual(speaker.id, ask.output);

    // A request from before the output commands is refused them.
    var old = requestFor(ab, port);
    old.std.req.message.length = audio.AUDIO_MIN_REQUEST;
    try testing.expectEqual(@as(i8, exec.IOERR_BADLENGTH), outputCommand(ab, &old, &io, audio.AUDIOCMD_GETOUTPUT, 0, &info));

    _ = close(&ab.dev, &io.std.req);
    _ = replied(port);
    rb.DeleteSink(headphones);
    try testDeviceGone(ab, &.{port});
}

test "an output that will not start is passed over for the next on the list; with none that starts there is none" {
    const ab = try testDevice();
    defer kexec.deinit();
    const rb = ab.rta_base;
    const head_tags = [_]sdk.utility.TagItem{
        .{ .tag = rta.tags.RTAA_Name, .data = @intFromPtr("Headphones") },
        .{ .tag = rta.tags.RTAA_Priority, .data = @bitCast(@as(isize, -1)) },
        .{},
    };
    const headphones = rb.CreateSinkTagList(capture.DRIVER_NAME, &head_tags).?;
    const speaker = ab.sink.?;

    // The first on the list with nothing at its end: the next plays.
    detachSink(ab);
    capture.refuse(speaker, true);
    try testing.expect(attachFirstChoice(ab));
    try testing.expectEqual(headphones, ab.sink.?);

    // A preferred one that will not start: the first on the list that
    // does, which is not the preferred one tried again.
    detachSink(ab);
    ab.preferred = speaker.id;
    try testing.expect(attachFirstChoice(ab));
    try testing.expectEqual(headphones, ab.sink.?);

    // A preferred one that starts, ahead of the first on the list.
    detachSink(ab);
    capture.refuse(speaker, false);
    ab.preferred = headphones.id;
    try testing.expect(attachFirstChoice(ab));
    try testing.expectEqual(headphones, ab.sink.?);

    // None that starts: no output.
    detachSink(ab);
    capture.refuse(speaker, true);
    capture.refuse(headphones, true);
    try testing.expect(!attachFirstChoice(ab));
    try testing.expect(ab.sink == null);

    ab.preferred = 0;
    rb.DeleteSink(headphones);
    try testDeviceGone(ab, &.{});
}

/// Buffers played on the output, as many as between two looks for the
/// preferred one.
fn playLook(ab: *AudioBase) void {
    for (0..look_every) |_| {
        capture.played(ab.sink.?);
        mixBuffer(ab);
    }
}

test "the preferred output takes the sound when it comes, once; each output keeps its own volume" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const rb = ab.rta_base;
    const head_tags = [_]sdk.utility.TagItem{
        .{ .tag = rta.tags.RTAA_Name, .data = @intFromPtr("Headphones") },
        .{ .tag = rta.tags.RTAA_Priority, .data = @bitCast(@as(isize, -1)) },
        .{},
    };
    // The headphones' number, worked out from the names: the same each
    // time they come.
    const made = rb.CreateSinkTagList(capture.DRIVER_NAME, &head_tags).?;
    const head_id = made.id;
    rb.DeleteSink(made);
    const speaker = ab.sink.?;
    const port = sys.CreateMsgPort().?;
    var io = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), openStream(ab, &io));

    // The speaker at half; the headphones, not there, at a quarter. Both
    // are kept, the speaker's in force.
    var master = requestFor(ab, port);
    master.volume = audio.AUDIO_VOLUME_UNITY / 2;
    try testing.expectEqual(@as(i32, 0), command(&master, &io, audio.AUDIOCMD_MASTER));
    master.volume = audio.AUDIO_VOLUME_UNITY / 4;
    master.output = head_id;
    try testing.expectEqual(@as(i32, 0), command(&master, &io, audio.AUDIOCMD_MASTER));
    try testing.expectEqual(audio.AUDIO_VOLUME_UNITY / 2, ab.master);

    // Preferred while not there: nothing changes, and the speaker plays on
    // through a look.
    var ask = requestFor(ab, port);
    try testing.expectEqual(@as(i8, 0), outputCommand(ab, &ask, &io, audio.AUDIOCMD_PREFEROUTPUT, head_id, null));
    try testing.expectEqual(speaker.id, ask.output);
    try testing.expectEqual(speaker, ab.sink.?);
    playLook(ab);
    try testing.expectEqual(speaker, ab.sink.?);

    // Plugged in: the next look moves the sound over, at its volume.
    const headphones = rb.CreateSinkTagList(capture.DRIVER_NAME, &head_tags).?;
    try testing.expectEqual(head_id, headphones.id);
    playLook(ab);
    try testing.expectEqual(headphones, ab.sink.?);
    try testing.expectEqual(audio.AUDIO_VOLUME_UNITY / 4, ab.master);
    var query = requestFor(ab, port);
    var device_info: audio.AudioInfo = .{};
    query.std.data = &device_info;
    query.std.length = @sizeOf(audio.AudioInfo);
    try testing.expectEqual(@as(i32, 0), command(&query, &io, audio.AUDIOCMD_QUERY));
    try testing.expectEqual(head_id, device_info.preferred_id);
    try testing.expectEqual(audio.AUDIO_VOLUME_UNITY / 4, device_info.master);

    // The speaker chosen by hand stays chosen while the headphones stay,
    // at its own volume; the headphones are listed as preferred, at theirs.
    try testing.expectEqual(@as(i8, 0), outputCommand(ab, &ask, &io, audio.AUDIOCMD_SETOUTPUT, speaker.id, null));
    try testing.expectEqual(audio.AUDIO_VOLUME_UNITY / 2, ab.master);
    playLook(ab);
    playLook(ab);
    try testing.expectEqual(speaker, ab.sink.?);
    var info: audio.AudioOutputInfo = .{};
    try testing.expectEqual(@as(i8, 0), outputCommand(ab, &ask, &io, audio.AUDIOCMD_NEXTOUTPUT, speaker.id, &info));
    try testing.expectEqual(head_id, info.id);
    try testing.expectEqual(audio.AUDIOOF_PREFERRED, info.flags);
    try testing.expectEqual(audio.AUDIO_VOLUME_UNITY / 4, info.volume);

    // Back on them, unplugged as they play: the speaker; plugged in again:
    // the headphones.
    try testing.expectEqual(@as(i8, 0), outputCommand(ab, &ask, &io, audio.AUDIOCMD_SETOUTPUT, head_id, null));
    rb.DeleteSink(headphones);
    capture.played(headphones);
    mixBuffer(ab);
    try testing.expectEqual(speaker, ab.sink.?);
    const again = rb.CreateSinkTagList(capture.DRIVER_NAME, &head_tags).?;
    playLook(ab);
    try testing.expectEqual(again, ab.sink.?);

    // Preferred again while another plays: nothing changes.
    try testing.expectEqual(@as(i8, 0), outputCommand(ab, &ask, &io, audio.AUDIOCMD_SETOUTPUT, speaker.id, null));
    try testing.expectEqual(@as(i8, 0), outputCommand(ab, &ask, &io, audio.AUDIOCMD_PREFEROUTPUT, head_id, null));
    try testing.expectEqual(speaker, ab.sink.?);
    try testing.expectEqual(@as(i8, 0), outputCommand(ab, &ask, &io, audio.AUDIOCMD_SETOUTPUT, head_id, null));

    // None preferred: the device stays where it is.
    try testing.expectEqual(@as(i8, 0), outputCommand(ab, &ask, &io, audio.AUDIOCMD_PREFEROUTPUT, 0, null));
    try testing.expectEqual(again.id, ask.output);
    try testing.expectEqual(again, ab.sink.?);
    try testing.expectEqual(@as(i32, 0), command(&query, &io, audio.AUDIOCMD_QUERY));
    try testing.expectEqual(@as(u32, 0), device_info.preferred_id);

    _ = close(&ab.dev, &io.std.req);
    _ = replied(port);
    detachSink(ab);
    rb.DeleteSink(again);
    try testDeviceGone(ab, &.{port});
}

/// AUDIOCMD_EQUALIZER on the stream `from` was opened on: `length` bytes
/// of `bands` for the output `output`, waited for.
fn equalizerCommand(io: *IOAudio, from: *const IOAudio, output: u32, bands: *const Bands, length: usize) i32 {
    io.std.data = @ptrCast(@constCast(bands));
    io.std.length = length;
    io.output = output;
    return command(io, from, audio.AUDIOCMD_EQUALIZER);
}

/// What is heard once the lowest band has settled: the first sample
/// mixed after a third of a second. The sink keeps only the first of
/// what it plays, so the mix is read where it is made.
fn heardSettled(ab: *AudioBase) i16 {
    for (0..8) |_| _ = mix(ab, 2048);
    return mix(ab, 1)[0];
}

test "each output keeps its own equalizer: the one played through is heard through it at once, another when it plays" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const rb = ab.rta_base;
    const head_tags = [_]sdk.utility.TagItem{
        .{ .tag = rta.tags.RTAA_Name, .data = @intFromPtr("Headphones") },
        .{ .tag = rta.tags.RTAA_Priority, .data = @bitCast(@as(isize, -1)) },
        .{},
    };
    const headphones = rb.CreateSinkTagList(capture.DRIVER_NAME, &head_tags).?;
    const speaker = ab.sink.?;
    const port = sys.CreateMsgPort().?;
    var io = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), openStream(ab, &io));

    // A steady level, played for ever: no band peaks at 0 Hz, so what is
    // heard of it is the gain over the sum.
    var level: [capture.buffer_frames * 2]i16 = @splat(8000);
    var write = requestFor(ab, port);
    sendWrite(&write, &io, std.mem.sliceAsBytes(&level), 0);

    // The speaker's curve, for the one played through: 1 kHz raised 12 dB
    // and 31 Hz lowered 6 - in force at once, the whole a quarter as loud.
    var speaker_bands: Bands = @splat(0);
    speaker_bands[5] = 12;
    speaker_bands[0] = -6;
    var eq = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), equalizerCommand(&eq, &io, 0, &speaker_bands, audio.AUDIO_EQ_BANDS));
    try testing.expectEqual(speaker_bands, ab.bands);
    try testing.expectEqual(@as(u32, 1 << 5 | 1 << 0), ab.equalizer.on);
    try testing.expectEqual(@as(i16, 2010), heardSettled(ab));

    // The headphones', by their number while they do not play: kept, the
    // speaker's still in force. Each is listed with its own.
    var head_bands: Bands = @splat(0);
    head_bands[9] = -3;
    try testing.expectEqual(@as(i32, 0), equalizerCommand(&eq, &io, headphones.id, &head_bands, audio.AUDIO_EQ_BANDS));
    try testing.expectEqual(speaker_bands, ab.bands);
    var info: audio.AudioOutputInfo = .{};
    var ask = requestFor(ab, port);
    try testing.expectEqual(@as(i8, 0), outputCommand(ab, &ask, &io, audio.AUDIOCMD_NEXTOUTPUT, 0, &info));
    try testing.expectEqual(speaker_bands, info.equalizer);
    try testing.expectEqual(@as(i8, 0), outputCommand(ab, &ask, &io, audio.AUDIOCMD_NEXTOUTPUT, speaker.id, &info));
    try testing.expectEqual(head_bands, info.equalizer);

    // Over to the headphones: their curve, only lowered, the level whole.
    try testing.expectEqual(@as(i8, 0), outputCommand(ab, &ask, &io, audio.AUDIOCMD_SETOUTPUT, headphones.id, null));
    try testing.expectEqual(head_bands, ab.bands);
    try testing.expectEqual(@as(u32, 1 << 9), ab.equalizer.on);
    try testing.expectEqual(@as(i16, 8000), heardSettled(ab));

    // A band past the range, too few bytes, or a request from before the
    // output commands: refused, nothing changed.
    var wild = head_bands;
    wild[3] = audio.AUDIO_EQ_RANGE + 1;
    try testing.expectEqual(@as(i32, audio.AUDIOERR_BADFORMAT), equalizerCommand(&eq, &io, 0, &wild, audio.AUDIO_EQ_BANDS));
    try testing.expectEqual(@as(i32, exec.IOERR_BADLENGTH), equalizerCommand(&eq, &io, 0, &wild, audio.AUDIO_EQ_BANDS - 1));
    var old = requestFor(ab, port);
    old.std.req.message.length = audio.AUDIO_MIN_REQUEST;
    try testing.expectEqual(@as(i32, exec.IOERR_BADLENGTH), equalizerCommand(&old, &io, 0, &head_bands, audio.AUDIO_EQ_BANDS));
    try testing.expectEqual(head_bands, ab.bands);

    // An output no curve was set for plays flat.
    const line_tags = [_]sdk.utility.TagItem{
        .{ .tag = rta.tags.RTAA_Name, .data = @intFromPtr("Line out") },
        .{ .tag = rta.tags.RTAA_Priority, .data = @bitCast(@as(isize, -2)) },
        .{},
    };
    const line_out = rb.CreateSinkTagList(capture.DRIVER_NAME, &line_tags).?;
    try testing.expectEqual(@as(i8, 0), outputCommand(ab, &ask, &io, audio.AUDIOCMD_SETOUTPUT, line_out.id, null));
    try testing.expectEqual(@as(u32, 0), ab.equalizer.on);
    try testing.expectEqual(mixer.gain_unity, ab.equalizer.preamp);

    _ = close(&ab.dev, &io.std.req);
    _ = replied(port);
    detachSink(ab);
    rb.DeleteSink(line_out);
    rb.DeleteSink(headphones);
    try testDeviceGone(ab, &.{port});
}

test "an output's sound off and on again: its volume kept, its part and the mix given none; a volume set puts it on; each output its own" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const rb = ab.rta_base;
    const port = sys.CreateMsgPort().?;
    var io = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), openStream(ab, &io));
    const own_tags = [_]sdk.utility.TagItem{
        .{ .tag = rta.tags.RTAA_Name, .data = @intFromPtr("USB speaker") },
        .{ .tag = rta.tags.RTAA_Priority, .data = @bitCast(@as(isize, -1)) },
        .{ .tag = capture.own_volume, .data = 1 },
        .{},
    };
    const usb_speaker = rb.CreateSinkTagList(capture.DRIVER_NAME, &own_tags).?;
    const speaker = ab.sink.?;
    const note = pcm16(&.{ 1000, 1000, 1000, 1000, 1000, 1000 });
    var write = requestFor(ab, port);
    sendWrite(&write, &io, &note, 0);

    // The speaker, which has no volume of its own, at half: off is no
    // gain at all, its volume kept and said.
    var master = requestFor(ab, port);
    master.volume = audio.AUDIO_VOLUME_UNITY / 2;
    try testing.expectEqual(@as(i32, 0), command(&master, &io, audio.AUDIOCMD_MASTER));
    var mute = requestFor(ab, port);
    mute.std.length = 1;
    try testing.expectEqual(@as(i32, 0), command(&mute, &io, audio.AUDIOCMD_MUTE));
    try testing.expectEqual(@as(u64, 0), mute.std.actual);
    try testing.expectEqual(@as(i16, 0), mix(ab, 1)[0]);
    try testing.expectEqual(audio.AUDIO_VOLUME_UNITY / 2, ab.master);
    const info = outputInfoOf(ab, speaker);
    try testing.expect(info.flags & audio.AUDIOOF_MUTED != 0);
    try testing.expectEqual(audio.AUDIO_VOLUME_UNITY / 2, info.volume);
    var device_info: audio.AudioInfo = .{};
    var query = requestFor(ab, port);
    query.std.data = &device_info;
    query.std.length = @sizeOf(audio.AudioInfo);
    try testing.expectEqual(@as(i32, 0), command(&query, &io, audio.AUDIOCMD_QUERY));
    try testing.expectEqual(@as(u32, 1), device_info.muted);
    try testing.expectEqual(audio.AUDIO_VOLUME_UNITY / 2, device_info.master);
    // On again: half; it was off.
    mute.std.length = 0;
    try testing.expectEqual(@as(i32, 0), command(&mute, &io, audio.AUDIOCMD_MUTE));
    try testing.expectEqual(@as(u64, 1), mute.std.actual);
    try testing.expectEqual(@as(i16, 500), mix(ab, 1)[0]);
    try testing.expect(outputInfoOf(ab, speaker).flags & audio.AUDIOOF_MUTED == 0);
    // Off, and a volume set puts it on at that volume.
    mute.std.length = 1;
    try testing.expectEqual(@as(i32, 0), command(&mute, &io, audio.AUDIOCMD_MUTE));
    master.volume = audio.AUDIO_VOLUME_UNITY / 4;
    try testing.expectEqual(@as(i32, 0), command(&master, &io, audio.AUDIOCMD_MASTER));
    try testing.expectEqual(@as(i16, 250), mix(ab, 1)[0]);
    // A length that is no answer.
    mute.std.length = 2;
    try testing.expectEqual(@as(i32, exec.IOERR_BADLENGTH), command(&mute, &io, audio.AUDIOCMD_MUTE));

    // The USB speaker's sound off while it does not play: kept for it, and
    // its part given a volume of 0 once it plays; the speaker's sound on.
    mute.std.length = 1;
    mute.output = usb_speaker.id;
    try testing.expectEqual(@as(i32, 0), command(&mute, &io, audio.AUDIOCMD_MUTE));
    try testing.expect(outputInfoOf(ab, usb_speaker).flags & audio.AUDIOOF_MUTED != 0);
    try testing.expect(outputInfoOf(ab, speaker).flags & audio.AUDIOOF_MUTED == 0);
    var ask = requestFor(ab, port);
    try testing.expectEqual(@as(i8, 0), outputCommand(ab, &ask, &io, audio.AUDIOCMD_SETOUTPUT, usb_speaker.id, null));
    try testing.expectEqual(@as(u32, 0), capture.instanceOf(usb_speaker).volume);
    try testing.expectEqual(@as(i16, 0), mix(ab, 1)[0]);
    // Back on the speaker: its sound on, at its quarter.
    try testing.expectEqual(@as(i8, 0), outputCommand(ab, &ask, &io, audio.AUDIOCMD_SETOUTPUT, speaker.id, null));
    try testing.expectEqual(@as(i16, 250), mix(ab, 1)[0]);

    _ = close(&ab.dev, &io.std.req);
    try testing.expect(replied(port) == &write.std.req.message);
    try testDeviceGone(ab, &.{port});
}

test "a volume set for no output plays on the next; the table forgets the oldest when full" {
    const ab = try testDevice();
    defer kexec.deinit();
    for (0..audio.AUDIO_MAX_VOLUMES + 1) |n| keepVolume(ab, @intCast(n + 100), @intCast(n));
    // The first was set longest ago and gave its place to the last.
    try testing.expectEqual(@as(?u32, null), volumeOf(ab, 100));
    try testing.expectEqual(@as(?u32, 1), volumeOf(ab, 101));
    try testing.expectEqual(@as(?u32, audio.AUDIO_MAX_VOLUMES), volumeOf(ab, 100 + audio.AUDIO_MAX_VOLUMES));
    // Set again, a number keeps its place.
    keepVolume(ab, 101, 7);
    try testing.expectEqual(@as(?u32, 7), volumeOf(ab, 101));
    try testing.expectEqual(@as(?u32, 2), volumeOf(ab, 102));
    // An output with none kept starts at the volume in force.
    const sink = ab.sink.?;
    detachSink(ab);
    ab.master = audio.AUDIO_VOLUME_UNITY / 3;
    try testing.expect(attachSink(ab, sink));
    try testing.expectEqual(audio.AUDIO_VOLUME_UNITY / 3, ab.master);
    try testDeviceGone(ab, &.{});
}

test "the output runs at the rate the most open streams have; a tie keeps its default" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sink = ab.sink.?;
    const rb = ab.rta_base;
    // Nothing open: the default.
    try testing.expectEqual(capture.rate, chooseMode(ab, sink).?.rate);
    ab.streams[0].in_use = 1;
    ab.streams[0].rate = capture.cd_rate;
    try testing.expectEqual(capture.cd_rate, chooseMode(ab, sink).?.rate);
    // One each way: the default.
    ab.streams[1].in_use = 1;
    ab.streams[1].rate = capture.rate;
    try testing.expectEqual(capture.rate, chooseMode(ab, sink).?.rate);
    // Two against one.
    ab.streams[2].in_use = 1;
    ab.streams[2].rate = capture.cd_rate;
    try testing.expectEqual(capture.cd_rate, chooseMode(ab, sink).?.rate);
    // A rate no mode has counts for none.
    for (ab.streams[0..3]) |*stream| stream.rate = 22_050;
    try testing.expectEqual(capture.rate, chooseMode(ab, sink).?.rate);
    for (ab.streams[0..3]) |*stream| stream.in_use = 0;
    try testing.expectEqual(capture.rate, rb.SinkMode(sink).?.rate);
    try testDeviceGone(ab, &.{});
}

test "a 44.1 kHz stream that starts on a quiet device is played at 44.1 kHz, unconverted; one that joins it changes nothing" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const rb = ab.rta_base;
    const sink = ab.sink.?;
    const port = sys.CreateMsgPort().?;
    var cd = requestFor(ab, port);
    cd.rate = capture.cd_rate;
    try testing.expectEqual(@as(i32, 0), openStream(ab, &cd));
    // An open alone changes nothing.
    try testing.expectEqual(capture.rate, rb.SinkMode(sink).?.rate);

    var samples: [capture.buffer_frames * 4]i16 = undefined;
    for (&samples, 0..) |*sample, i| sample.* = @intCast(i + 1);
    var write = requestFor(ab, port);
    sendWrite(&write, &cd, std.mem.sliceAsBytes(&samples), 1);
    // The write waits for the task, which starts the output again at
    // 44.1 kHz and queues it.
    try testing.expect(ab.handoff.first() != null);
    serveCommands(ab);
    try testing.expect(ab.handoff.first() == null);
    try testing.expectEqual(capture.cd_rate, rb.SinkMode(sink).?.rate);
    try testing.expectEqual(capture.cd_rate, capture.instanceOf(sink).started_rate);
    try testing.expectEqual(capture.cd_rate, ab.rate);
    capture.played(sink);
    mixBuffer(ab);
    const heard = capture.capturedOf(sink);
    for (0..capture.buffer_frames) |frame| {
        try testing.expectEqual(samples[frame], heard[frame * 2]);
    }

    // A 48 kHz stream joins while it plays: its write is queued at once,
    // and the output stays where it is.
    var dat = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), openStream(ab, &dat));
    const note = pcm16(&.{ 500, 500 });
    var joined = requestFor(ab, port);
    sendWrite(&joined, &dat, &note, 0);
    try testing.expect(ab.handoff.first() == null);
    try testing.expectEqual(capture.cd_rate, rb.SinkMode(sink).?.rate);
    var info: audio.AudioInfo = .{};
    var ask = requestFor(ab, port);
    ask.std.data = &info;
    ask.std.length = @sizeOf(audio.AudioInfo);
    try testing.expectEqual(@as(i32, 0), command(&ask, &cd, audio.AUDIOCMD_QUERY));
    try testing.expectEqual(capture.cd_rate, info.rate);

    // A write still with the task is taken back by AbortIO.
    _ = close(&ab.dev, &dat.std.req);
    try testing.expect(replied(port) == &joined.std.req.message);
    var late = requestFor(ab, port);
    _ = command(&ask, &cd, exec.CMD_FLUSH);
    _ = replied(port);
    // Quiet again, and the 44.1 kHz stream alone: no change wanted, so a
    // write goes straight on.
    sendWrite(&late, &cd, std.mem.sliceAsBytes(&samples), 1);
    try testing.expect(ab.handoff.first() == null);
    try testing.expectEqual(@as(i32, 0), abortIO(&ab.dev, &late.std.req));
    try testing.expect(replied(port) == &late.std.req.message);

    _ = close(&ab.dev, &cd.std.req);
    try testDeviceGone(ab, &.{port});
}

test "a write still with the task is taken back by AbortIO and by a flush" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const port = sys.CreateMsgPort().?;
    var cd = requestFor(ab, port);
    cd.rate = capture.cd_rate;
    try testing.expectEqual(@as(i32, 0), openStream(ab, &cd));
    const note = pcm16(&.{ 100, 200 });
    var first = requestFor(ab, port);
    var second = requestFor(ab, port);
    var third = requestFor(ab, port);
    sendWrite(&first, &cd, &note, 1);
    // Behind one that waits, a write waits too, so they keep their order.
    sendWrite(&second, &cd, &note, 1);
    sendWrite(&third, &cd, &note, 1);
    try testing.expectEqual(@as(i32, 0), abortIO(&ab.dev, &second.std.req));
    try testing.expect(replied(port) == &second.std.req.message);
    try testing.expectEqual(exec.IOERR_ABORTED, second.std.req.err);
    var control = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), command(&control, &cd, exec.CMD_FLUSH));
    try testing.expect(replied(port) == &first.std.req.message);
    try testing.expect(replied(port) == &third.std.req.message);
    try testing.expect(ab.handoff.first() == null);
    _ = close(&ab.dev, &cd.std.req);
    try testDeviceGone(ab, &.{port});
}

/// A trigger of `data` sent on what `from` was opened on, `loops` times,
/// at priority `pri`.
fn sendTrigger(io: *IOAudio, from: *const IOAudio, data: []const u8, loops: u32, pri: i8) void {
    io.std.req.unit = from.std.req.unit;
    io.std.req.command = audio.AUDIOCMD_TRIGGER;
    io.std.req.flags = 0;
    io.std.req.message.node.pri = pri;
    io.std.data = @ptrCast(@constCast(data.ptr));
    io.std.length = data.len;
    io.loops = loops;
    kexec.SysBase.iface().SendIO(&io.std.req);
}

test "a trigger plays at once on a voice of its own, beside a stream, and comes back when it has played" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const port = sys.CreateMsgPort().?;
    var io = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), openStream(ab, &io));
    var clicks = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), openForTriggers(ab, &clicks));
    // An open for triggers takes no stream.
    try testing.expectEqual(@as(u32, 1), openStreams(ab));

    const note = pcm16(&.{1000});
    var forever = requestFor(ab, port);
    sendWrite(&forever, &io, &note, 0);
    const click = pcm16(&.{ 300, 400 });
    var shot = requestFor(ab, port);
    shot.volume = audio.AUDIO_VOLUME_UNITY / 2;
    sendTrigger(&shot, &clicks, &click, 1, 0);
    try testing.expect(replied(port) == null);

    // Asked on the open for triggers: no stream's position, one playing.
    var info: audio.AudioInfo = .{};
    var ask = requestFor(ab, port);
    ask.std.data = &info;
    ask.std.length = @sizeOf(audio.AudioInfo);
    try testing.expectEqual(@as(i32, 0), command(&ask, &clicks, audio.AUDIOCMD_QUERY));
    try testing.expectEqual(@as(u32, 1), info.triggers);
    try testing.expectEqual(@as(u32, max_triggers), info.max_triggers);
    try testing.expectEqual(@as(u32, 0), ask.position);

    // At half its volume over the note, for its two frames, then the note.
    const out = mix(ab, 3);
    try testing.expectEqualSlices(i16, &.{ 1150, 1150, 1200, 1200, 1000, 1000 }, &out);
    try testing.expect(replied(port) == &shot.std.req.message);
    try testing.expectEqual(@as(u64, 4), shot.std.actual);
    try testing.expectEqual(@as(i8, 0), shot.std.req.err);

    // What only a stream does is not taken without one.
    var stray = requestFor(ab, port);
    try testing.expectEqual(@as(i32, exec.IOERR_NOCMD), command(&stray, &clicks, exec.CMD_WRITE));
    try testing.expectEqual(@as(i32, exec.IOERR_NOCMD), command(&stray, &clicks, audio.AUDIOCMD_SETPARAMS));

    // A trigger plays on after its open is closed, and keeps the device
    // from going until it has been taken back.
    sendTrigger(&shot, &clicks, &click, 0, 0);
    _ = close(&ab.dev, &clicks.std.req);
    _ = close(&ab.dev, &io.std.req);
    try testing.expect(replied(port) == &forever.std.req.message);
    try testing.expectEqual(@as(i16, 150), mix(ab, 1)[0]);
    try testing.expect(expunge(&ab.dev) == null);
    try testing.expect(ab.dev.flags & exec.LIBF_DELEXP != 0);
    try testing.expectEqual(@as(i32, 0), abortIO(&ab.dev, &shot.std.req));
    try testing.expect(replied(port) == &shot.std.req.message);
    try testing.expectEqual(exec.IOERR_ABORTED, shot.std.req.err);
    try testing.expectEqual(@as(i16, 0), mix(ab, 1)[0]);
    try testDeviceGone(ab, &.{port});
}

test "with every trigger voice playing, the lowest priority gives way, the oldest of those; one below them all is refused" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const port = sys.CreateMsgPort().?;
    var clicks = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), openForTriggers(ab, &clicks));

    const click = pcm16(&.{100});
    var shots: [max_triggers + 3]IOAudio = undefined;
    // Eight that play until stopped: the first at priority 10, the rest at 0.
    for (shots[0..max_triggers], 0..) |*shot, n| {
        shot.* = requestFor(ab, port);
        sendTrigger(shot, &clicks, &click, 0, if (n == 0) 10 else 0);
    }
    try testing.expect(replied(port) == null);
    // A ninth at 0: the one at 0 that has played longest gives way.
    shots[8] = requestFor(ab, port);
    sendTrigger(&shots[8], &clicks, &click, 0, 0);
    try testing.expect(replied(port) == &shots[1].std.req.message);
    try testing.expectEqual(exec.IOERR_ABORTED, shots[1].std.req.err);
    // One below every sound playing is refused, and nothing gives way.
    shots[9] = requestFor(ab, port);
    sendTrigger(&shots[9], &clicks, &click, 0, -5);
    try testing.expect(replied(port) == &shots[9].std.req.message);
    try testing.expectEqual(audio.AUDIOERR_NOVOICE, shots[9].std.req.err);
    try testing.expect(replied(port) == null);
    // One above them all: the oldest of the lowest, never the one at 10.
    shots[10] = requestFor(ab, port);
    sendTrigger(&shots[10], &clicks, &click, 0, 20);
    try testing.expect(replied(port) == &shots[2].std.req.message);
    // Eight play together.
    try testing.expectEqual(@as(i16, 800), mix(ab, 1)[0]);

    for (&shots) |*shot| _ = abortIO(&ab.dev, &shot.std.req);
    var count: usize = 0;
    while (replied(port)) |_| count += 1;
    try testing.expectEqual(max_triggers, count);
    try testing.expectEqual(@as(u32, 0), triggersPlaying(ab));
    _ = close(&ab.dev, &clicks.std.req);
    try testDeviceGone(ab, &.{port});
}

/// A capture source, the machine's way in: two sides, or with `one_side`
/// one.
fn testSource(ab: *AudioBase, one_side: bool) !*rta.AudioSource {
    const tags = [_]sdk.utility.TagItem{
        .{ .tag = rta.tags.RTAA_Name, .data = @intFromPtr("Microphone") },
        .{ .tag = capture.mono, .data = @intFromBool(one_side) },
        .{},
    };
    return ab.rta_base.CreateSourceTagList(capture.DRIVER_NAME, &tags) orelse error.NoSource;
}

/// A read into `into` on the recording `from` was opened on.
fn sendRead(io: *IOAudio, from: *const IOAudio, into: []u8) void {
    io.std.req.unit = from.std.req.unit;
    io.std.req.command = exec.CMD_READ;
    io.std.req.flags = 0;
    io.std.data = into.ptr;
    io.std.length = into.len;
    kexec.SysBase.iface().SendIO(&io.std.req);
}

/// A buffer of the way in's frames: frame k is `first + k` on the left
/// and its negative on the right.
fn heardFrom(first: i16) [capture.buffer_frames * 2]i16 {
    var frames: [capture.buffer_frames * 2]i16 = undefined;
    for (0..capture.buffer_frames) |k| {
        const value = first + @as(i16, @intCast(k));
        frames[k * 2] = value;
        frames[k * 2 + 1] = -value;
    }
    return frames;
}

/// The 16-bit samples in `bytes`.
fn samples16(comptime count: usize, bytes: []const u8) [count]i16 {
    var out: [count]i16 = undefined;
    for (&out, 0..) |*sample, n| sample.* = @bitCast(@as(u16, bytes[n * 2]) | @as(u16, bytes[n * 2 + 1]) << 8);
    return out;
}

test "the recording is one open, on a machine with a way in; the way in starts with the first read; reads fill in order and come back full" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const port = sys.CreateMsgPort().?;
    const source = try testSource(ab, false);

    var rec = requestFor(ab, port);
    rec.channels = 2;
    try testing.expectEqual(@as(i32, 0), openRecording(ab, &rec));
    var again = requestFor(ab, port);
    try testing.expectEqual(@as(i32, audio.AUDIOERR_NOSTREAM), openRecording(ab, &again));
    // Nothing started until a read comes.
    serveCommands(ab);
    try testing.expect(ab.source == null);

    var a: [12 * 4]u8 = undefined;
    var b: [12 * 4]u8 = undefined;
    var first = requestFor(ab, port);
    var second = requestFor(ab, port);
    sendRead(&first, &rec, &a);
    sendRead(&second, &rec, &b);
    serveCommands(ab);
    try testing.expectEqual(source, ab.source.?);
    // Of the output's driver, so at the output's rate.
    try testing.expectEqual(capture.rate, source.mode.?.rate);

    capture.recorded(source, &heardFrom(1));
    recordBuffer(ab);
    try testing.expect(replied(port) == null);
    capture.recorded(source, &heardFrom(9));
    recordBuffer(ab);
    try testing.expect(replied(port) == &first.std.req.message);
    try testing.expectEqual(@as(u64, a.len), first.std.actual);
    const got = samples16(24, &a);
    for (0..12) |k| {
        try testing.expectEqual(@as(i16, @intCast(k + 1)), got[k * 2]);
        try testing.expectEqual(-@as(i16, @intCast(k + 1)), got[k * 2 + 1]);
    }
    capture.recorded(source, &heardFrom(17));
    recordBuffer(ab);
    try testing.expect(replied(port) == &second.std.req.message);
    try testing.expectEqual(@as(i16, 13), samples16(2, &b)[0]);
    // Heard with no read waiting: lost, and counted once the recording
    // goes on after it.
    capture.recorded(source, &heardFrom(25));
    recordBuffer(ab);
    try testing.expectEqual(@as(u32, 0), ab.record.lost);
    var c: [4]u8 = undefined;
    var third = requestFor(ab, port);
    sendRead(&third, &rec, &c);
    try testing.expectEqual(@as(u32, 1), ab.record.lost);
    capture.recorded(source, &heardFrom(33));
    recordBuffer(ab);
    try testing.expect(replied(port) == &third.std.req.message);
    try testing.expectEqual(@as(i16, 33), samples16(1, &c)[0]);

    var info: audio.AudioInfo = .{};
    var ask = requestFor(ab, port);
    ask.std.data = &info;
    ask.std.length = @sizeOf(audio.AudioInfo);
    try testing.expectEqual(@as(i32, 0), command(&ask, &rec, audio.AUDIOCMD_QUERY));
    try testing.expectEqual(@as(u32, 25), ask.position);
    try testing.expectEqual(@as(u32, 1), info.has_input);
    try testing.expectEqualStrings("Microphone", std.mem.span(info.input.?));
    try testing.expectEqual(source.id, info.input_id);
    try testing.expectEqual(capture.rate, info.input_rate);
    try testing.expectEqual(@as(u32, 2), info.input_channels);
    try testing.expectEqual(@as(u32, 1), info.overruns);

    // A write is not for the recording, and a read is whole frames.
    var wrong = requestFor(ab, port);
    try testing.expectEqual(@as(i32, exec.IOERR_NOCMD), command(&wrong, &rec, exec.CMD_WRITE));
    wrong.std.data = &a;
    wrong.std.length = 3;
    try testing.expectEqual(@as(i32, exec.IOERR_BADLENGTH), command(&wrong, &rec, exec.CMD_READ));

    // Closed: the task stops the way in.
    _ = close(&ab.dev, &rec.std.req);
    try testing.expect(ab.source != null);
    serveCommands(ab);
    try testing.expect(ab.source == null);
    try testing.expectEqual(@as(u32, 0), source.flags & rta.sources.AUDIOSRCF_RUNNING);
    try testDeviceGone(ab, &.{port});
}

test "a recording is converted to its own rate and channels; a one-sided way in is heard on both; the output keeps the line's rate meanwhile" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const port = sys.CreateMsgPort().?;
    const source = try testSource(ab, true);
    const sink = ab.sink.?;

    var rec = requestFor(ab, port);
    rec.channels = 2;
    rec.rate = capture.rate / 2;
    try testing.expectEqual(@as(i32, 0), openRecording(ab, &rec));
    var into: [4 * 4]u8 = undefined;
    var read = requestFor(ab, port);
    sendRead(&read, &rec, &into);
    serveCommands(ab);
    try testing.expectEqual(capture.rate, source.mode.?.rate);
    // Every other frame of the one side, on both channels.
    capture.recorded(source, &heardFrom(100));
    recordBuffer(ab);
    try testing.expect(replied(port) == &read.std.req.message);
    try testing.expectEqualSlices(i16, &.{ 100, 100, 102, 102, 104, 104, 106, 106 }, &samples16(8, &into));

    // A 44.1 kHz stream would have the output at its rate; the way in
    // holds it at its own.
    var cd = requestFor(ab, port);
    cd.rate = capture.cd_rate;
    try testing.expectEqual(@as(i32, 0), openStream(ab, &cd));
    try testing.expectEqual(capture.rate, chooseMode(ab, sink).?.rate);
    try testing.expect(!wantsOtherMode(ab));

    // One channel at the way in's rate, at half the volume, from now on.
    var params = requestFor(ab, port);
    params.channels = 1;
    params.rate = capture.rate;
    params.volume = audio.AUDIO_VOLUME_UNITY / 2;
    try testing.expectEqual(@as(i32, 0), command(&params, &rec, audio.AUDIOCMD_SETPARAMS));
    var mono: [2 * 2]u8 = undefined;
    sendRead(&read, &rec, &mono);
    // Held: what is heard is let go by, and not counted lost.
    var control = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), command(&control, &rec, exec.CMD_STOP));
    capture.recorded(source, &heardFrom(200));
    recordBuffer(ab);
    try testing.expectEqual(@as(u32, 0), ab.record.lost);
    try testing.expectEqual(@as(i32, 0), command(&control, &rec, exec.CMD_START));
    capture.recorded(source, &heardFrom(1000));
    recordBuffer(ab);
    try testing.expect(replied(port) == &read.std.req.message);
    try testing.expectEqualSlices(i16, &.{ 500, 501 }, &samples16(2, &mono));

    // AbortIO and a flush give a read back with what it holds.
    var big: [64]u8 = undefined;
    var other: [64]u8 = undefined;
    var held = requestFor(ab, port);
    var flushed = requestFor(ab, port);
    sendRead(&held, &rec, &big);
    sendRead(&flushed, &rec, &other);
    capture.recorded(source, &heardFrom(10));
    recordBuffer(ab);
    try testing.expectEqual(@as(i32, 0), abortIO(&ab.dev, &held.std.req));
    try testing.expect(replied(port) == &held.std.req.message);
    try testing.expectEqual(exec.IOERR_ABORTED, held.std.req.err);
    try testing.expectEqual(@as(u64, capture.buffer_frames * 2), held.std.actual);
    try testing.expectEqual(@as(i32, 0), command(&control, &rec, exec.CMD_FLUSH));
    try testing.expect(replied(port) == &flushed.std.req.message);
    try testing.expectEqual(@as(u64, 0), flushed.std.actual);
    try testing.expectEqual(@as(i32, -1), abortIO(&ab.dev, &flushed.std.req));

    _ = close(&ab.dev, &cd.std.req);
    _ = close(&ab.dev, &rec.std.req);
    serveCommands(ab);
    try testDeviceGone(ab, &.{port});
}

test "a way in deleted while it records: the reads waiting come back AUDIOERR_NOINPUT with what they hold, it is given back, the next read finds none" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const rb = ab.rta_base;
    const port = sys.CreateMsgPort().?;
    const source = try testSource(ab, false);
    const driver = source.driver.?;
    const handles = driver.open_cnt;

    var rec = requestFor(ab, port);
    rec.channels = 2;
    try testing.expectEqual(@as(i32, 0), openRecording(ab, &rec));
    var a: [12 * 4]u8 = undefined;
    var b: [12 * 4]u8 = undefined;
    var first = requestFor(ab, port);
    var second = requestFor(ab, port);
    sendRead(&first, &rec, &a);
    sendRead(&second, &rec, &b);
    serveCommands(ab);
    try testing.expectEqual(source, ab.source.?);
    capture.recorded(source, &heardFrom(1));
    recordBuffer(ab);
    try testing.expect(replied(port) == null);

    // Its part goes: off the list at once, the task told.
    _ = sys.SetSignal(0, ab.record_mask);
    rb.DeleteSource(source);
    try testing.expect(rb.NextSource(null) == null);
    try testing.expect(sys.SetSignal(0, ab.record_mask) & ab.record_mask != 0);
    try testing.expectEqual(handles, driver.open_cnt);
    recordBuffer(ab);
    try testing.expect(ab.source == null);
    try testing.expect(replied(port) == &first.std.req.message);
    try testing.expectEqual(audio.AUDIOERR_NOINPUT, first.std.req.err);
    try testing.expectEqual(@as(u64, capture.buffer_frames * 4), first.std.actual);
    try testing.expectEqual(@as(i16, 8), samples16(16, &a)[14]);
    try testing.expect(replied(port) == &second.std.req.message);
    try testing.expectEqual(audio.AUDIOERR_NOINPUT, second.std.req.err);
    try testing.expectEqual(@as(u64, 0), second.std.actual);
    // Given back once stopped: its driver one handle less.
    try testing.expectEqual(handles - 1, driver.open_cnt);

    // The next read finds no way in.
    var third = requestFor(ab, port);
    sendRead(&third, &rec, &b);
    serveCommands(ab);
    try testing.expect(replied(port) == &third.std.req.message);
    try testing.expectEqual(audio.AUDIOERR_NOINPUT, third.std.req.err);

    _ = close(&ab.dev, &rec.std.req);
    serveCommands(ab);
    try testDeviceGone(ab, &.{port});
}

test "an output deleted while it plays leaves the device on the next; with none left a write is refused, until one comes" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const rb = ab.rta_base;
    const port = sys.CreateMsgPort().?;
    const head_tags = [_]sdk.utility.TagItem{
        .{ .tag = rta.tags.RTAA_Name, .data = @intFromPtr("Headphones") },
        .{ .tag = rta.tags.RTAA_Priority, .data = @bitCast(@as(isize, -1)) },
        .{},
    };
    const headphones = rb.CreateSinkTagList(capture.DRIVER_NAME, &head_tags).?;
    var io = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), openStream(ab, &io));
    const note = pcm16(&.{ 700, 700 });
    var forever = requestFor(ab, port);
    sendWrite(&forever, &io, &note, 0);

    // The speaker is unplugged: the task is woken, and goes on with the
    // headphones, the stream where it was.
    const speaker = ab.sink.?;
    rb.DeleteSink(speaker);
    try testing.expect(sys.SetSignal(0, ab.feed_mask) & ab.feed_mask != 0);
    mixBuffer(ab);
    try testing.expectEqual(headphones, ab.sink.?);
    capture.played(headphones);
    mixBuffer(ab);
    try testing.expectEqual(@as(i16, 700), capture.capturedOf(headphones)[0]);

    // The last goes too: nothing plays, and a write is refused.
    rb.DeleteSink(headphones);
    mixBuffer(ab);
    try testing.expect(ab.sink == null);
    _ = command(&forever, &io, exec.CMD_FLUSH);
    _ = replied(port);
    var refused = requestFor(ab, port);
    sendWrite(&refused, &io, &note, 1);
    serveCommands(ab);
    try testing.expectEqual(@as(i32, audio.AUDIOERR_NOOUTPUT), sys.WaitIO(&refused.std.req));
    var trigger = requestFor(ab, port);
    trigger.std.data = @ptrCast(@constCast(&note));
    trigger.std.length = note.len;
    try testing.expectEqual(@as(i32, audio.AUDIOERR_NOOUTPUT), command(&trigger, &io, audio.AUDIOCMD_TRIGGER));

    // One plugged in again: the next write plays through it.
    const again = rb.CreateSinkTagList(capture.DRIVER_NAME, &head_tags).?;
    var later = requestFor(ab, port);
    sendWrite(&later, &io, &note, 1);
    serveCommands(ab);
    try testing.expectEqual(again, ab.sink.?);
    capture.played(again);
    mixBuffer(ab);
    try testing.expectEqual(@as(i16, 700), capture.capturedOf(again)[0]);
    capture.played(again);
    mixBuffer(ab);
    try testing.expect(replied(port) == &later.std.req.message);

    _ = close(&ab.dev, &io.std.req);
    try testDeviceGone(ab, &.{port});
}

test "with no output, the stand-in's look takes one plugged in: the writes held when the last went go on through it" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const rb = ab.rta_base;
    const port = sys.CreateMsgPort().?;
    var io = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), openStream(ab, &io));
    const note = pcm16(&.{ 700, 700 });
    var forever = requestFor(ab, port);
    sendWrite(&forever, &io, &note, 0);
    capture.played(ab.sink.?);
    mixBuffer(ab);

    // The only output is unplugged mid-song: none is left, and the write
    // is held, not answered.
    rb.DeleteSink(ab.sink.?);
    mixBuffer(ab);
    try testing.expect(ab.sink == null);
    try testing.expect(replied(port) == null);

    // The stand-in counts its buffers - by hand here, there is no
    // timer.device - and the look every `look_every` of them finds the
    // list as it was: nothing is taken.
    ab.standin.rate = ab.rate;
    ab.standin.eclock_hz = ab.rate;
    ab.standin.start_ticks = 0;
    ab.standin.handed = 0;
    ab.since_look = 0;
    standinUntil(ab, look_every * standin_frames);
    try testing.expectEqual(@as(u64, look_every), ab.standin.handed);
    try testing.expect(ab.sink == null);

    // Plugged in again: taken at the next look, and the held write goes
    // on through it.
    const sink_tags = [_]sdk.utility.TagItem{
        .{ .tag = rta.tags.RTAA_Name, .data = @intFromPtr(test_output) },
        .{},
    };
    const again = rb.CreateSinkTagList(capture.DRIVER_NAME, &sink_tags).?;
    standinUntil(ab, (2 * look_every - 1) * standin_frames);
    try testing.expect(ab.sink == null);
    standinUntil(ab, 3 * look_every * standin_frames);
    try testing.expectEqual(again, ab.sink.?);
    try testing.expectEqual(@as(u64, 2 * look_every), ab.standin.handed);
    capture.played(again);
    mixBuffer(ab);
    try testing.expectEqual(@as(i16, 700), capture.capturedOf(again)[0]);
    try testing.expect(replied(port) == null);

    var flush = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), command(&flush, &io, exec.CMD_FLUSH));
    try testing.expect(replied(port) == &forever.std.req.message);
    _ = close(&ab.dev, &io.std.req);
    try testDeviceGone(ab, &.{port});
}

/// A reader of the mix opened for the request: 16-bit, `channels`
/// channels at `rate`.
fn openReader(ab: *AudioBase, port: *exec.MsgPort, channels: u8, rate: u32) !IOAudio {
    var io = requestFor(ab, port);
    io.channels = channels;
    io.rate = rate;
    try testing.expectEqual(@as(i32, 0), openMix(ab, &io, 0));
    return io;
}

/// The query's answer on the request `from` was opened on: the position
/// and the device's info.
fn queried(ab: *AudioBase, port: *exec.MsgPort, from: *const IOAudio) !struct { position: u32, info: audio.AudioInfo } {
    var info: audio.AudioInfo = .{};
    var ask = requestFor(ab, port);
    ask.std.data = &info;
    ask.std.length = @sizeOf(audio.AudioInfo);
    try testing.expectEqual(@as(i32, 0), command(&ask, from, audio.AUDIOCMD_QUERY));
    return .{ .position = ask.position, .info = info };
}

test "a reader of the mix reads what the output is handed, in its own form, channels and rate; four read at once, each its own" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const port = sys.CreateMsgPort().?;
    const sink = ab.sink.?;
    var io = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), openStream(ab, &io));

    // The output's rate in two channels; half of it in one, at half the
    // volume; two more; a fifth is refused.
    var whole = try openReader(ab, port, 2, capture.rate);
    var half = try openReader(ab, port, 1, capture.rate / 2);
    var params = requestFor(ab, port);
    params.rate = capture.rate / 2;
    params.volume = audio.AUDIO_VOLUME_UNITY / 2;
    try testing.expectEqual(@as(i32, 0), command(&params, &half, audio.AUDIOCMD_SETPARAMS));
    var third = try openReader(ab, port, 2, capture.rate);
    var fourth = try openReader(ab, port, 2, capture.rate);
    var fifth = requestFor(ab, port);
    try testing.expectEqual(@as(i32, audio.AUDIOERR_NOSTREAM), openMix(ab, &fifth, 0));
    try testing.expectEqual(@as(u32, max_mix_readers), mixReaders(ab));

    // Two buffers of a tone counting up by 100.
    var samples: [capture.buffer_frames * 2]i16 = undefined;
    for (&samples, 0..) |*sample, k| sample.* = @intCast((k + 1) * 100);
    var write = requestFor(ab, port);
    sendWrite(&write, &io, std.mem.sliceAsBytes(&samples), 1);
    var a: [capture.buffer_frames * 2 * 4]u8 = undefined;
    var b: [capture.buffer_frames * 2]u8 = undefined;
    var read_a = requestFor(ab, port);
    var read_b = requestFor(ab, port);
    sendRead(&read_a, &whole, &a);
    sendRead(&read_b, &half, &b);
    capture.played(sink);
    mixBuffer(ab);
    try testing.expect(replied(port) == null);
    capture.played(sink);
    mixBuffer(ab);
    try testing.expect(replied(port) == &read_a.std.req.message);
    try testing.expect(replied(port) == &read_b.std.req.message);
    // Frame for frame what the output was handed; every other frame, at
    // half.
    try testing.expectEqualSlices(i16, capture.capturedOf(sink)[0 .. capture.buffer_frames * 4], &samples16(capture.buffer_frames * 4, &a));
    const got = samples16(capture.buffer_frames, &b);
    for (0..capture.buffer_frames) |k| try testing.expectEqual(@as(i16, @intCast((2 * k + 1) * 50)), got[k]);
    try testing.expectEqual(@as(u32, 2 * capture.buffer_frames), (try queried(ab, port, &whole)).position);
    try testing.expectEqual(@as(u32, capture.buffer_frames), (try queried(ab, port, &half)).position);

    // Mixed while none of its reads waited: lost, said once a read comes
    // after it, to that reader alone.
    capture.played(sink);
    mixBuffer(ab);
    try testing.expect(replied(port) == &write.std.req.message);
    var c: [4]u8 = undefined;
    var read_c = requestFor(ab, port);
    sendRead(&read_c, &whole, &c);
    try testing.expectEqual(@as(u32, 1), (try queried(ab, port, &whole)).info.mix_overruns);
    try testing.expectEqual(@as(u32, 0), (try queried(ab, port, &half)).info.mix_overruns);
    try testing.expectEqual(@as(u32, 0), (try queried(ab, port, &io)).info.mix_overruns);

    // Held, a reader lets the mix go by; AbortIO and a flush give its
    // reads back; a write is not for it.
    var control = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), command(&control, &whole, exec.CMD_STOP));
    capture.played(sink);
    mixBuffer(ab);
    try testing.expect(replied(port) == null);
    try testing.expectEqual(@as(i32, 0), command(&control, &whole, exec.CMD_START));
    var d: [4]u8 = undefined;
    var read_d = requestFor(ab, port);
    sendRead(&read_d, &whole, &d);
    try testing.expectEqual(@as(i32, 0), abortIO(&ab.dev, &read_c.std.req));
    try testing.expect(replied(port) == &read_c.std.req.message);
    try testing.expectEqual(exec.IOERR_ABORTED, read_c.std.req.err);
    try testing.expectEqual(@as(i32, 0), command(&control, &whole, exec.CMD_FLUSH));
    try testing.expect(replied(port) == &read_d.std.req.message);
    try testing.expectEqual(@as(i32, exec.IOERR_NOCMD), command(&control, &whole, exec.CMD_WRITE));

    // Closed, each is free again, and its reads come back.
    var e: [64]u8 = undefined;
    var read_e = requestFor(ab, port);
    sendRead(&read_e, &third, &e);
    _ = close(&ab.dev, &third.std.req);
    try testing.expect(replied(port) == &read_e.std.req.message);
    try testing.expectEqual(exec.IOERR_ABORTED, read_e.std.req.err);
    try testing.expectEqual(@as(u32, max_mix_readers - 1), mixReaders(ab));
    for ([_]*IOAudio{ &whole, &half, &fourth, &io }) |each| _ = close(&ab.dev, &each.std.req);
    try testing.expectEqual(@as(u16, 0), ab.dev.open_cnt);
    while (replied(port)) |_| {}
    try testDeviceGone(ab, &.{port});
}

test "a reader hears the mix at the master, whether the mix or the output's own part turns it down, and an output's sound off as if on" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const rb = ab.rta_base;
    const port = sys.CreateMsgPort().?;
    var io = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), openStream(ab, &io));
    var reader = try openReader(ab, port, 1, capture.rate);
    const note = pcm16(&.{ 1000, 1000 });
    var write = requestFor(ab, port);
    sendWrite(&write, &io, &note, 0);
    var heard: [2]u8 = undefined;
    var read = requestFor(ab, port);

    // The speaker at half: the mix carries it, and the reader hears what
    // the speaker plays.
    var master = requestFor(ab, port);
    master.volume = audio.AUDIO_VOLUME_UNITY / 2;
    try testing.expectEqual(@as(i32, 0), command(&master, &io, audio.AUDIOCMD_MASTER));
    sendRead(&read, &reader, &heard);
    try testing.expectEqual(@as(i16, 500), mix(ab, 1)[0]);
    try testing.expect(replied(port) == &read.std.req.message);
    try testing.expectEqual(@as(i16, 500), samples16(1, &heard)[0]);

    // An output with a volume of its own, at half: handed the mix at full
    // scale, its part turns it down - and so does the reader.
    const own_tags = [_]sdk.utility.TagItem{
        .{ .tag = rta.tags.RTAA_Name, .data = @intFromPtr("USB speaker") },
        .{ .tag = rta.tags.RTAA_Priority, .data = @bitCast(@as(isize, -1)) },
        .{ .tag = capture.own_volume, .data = 1 },
        .{},
    };
    const usb_speaker = rb.CreateSinkTagList(capture.DRIVER_NAME, &own_tags).?;
    var ask = requestFor(ab, port);
    try testing.expectEqual(@as(i8, 0), outputCommand(ab, &ask, &io, audio.AUDIOCMD_SETOUTPUT, usb_speaker.id, null));
    try testing.expectEqual(audio.AUDIO_VOLUME_UNITY / 2, capture.instanceOf(usb_speaker).volume);
    sendRead(&read, &reader, &heard);
    try testing.expectEqual(@as(i16, 1000), mix(ab, 1)[0]);
    try testing.expect(replied(port) == &read.std.req.message);
    try testing.expectEqual(@as(i16, 500), samples16(1, &heard)[0]);
    // Twice as loud: the part at its most, the rest in the mix, which the
    // reader reads as it is.
    master.volume = 2 * audio.AUDIO_VOLUME_UNITY;
    try testing.expectEqual(@as(i32, 0), command(&master, &io, audio.AUDIOCMD_MASTER));
    sendRead(&read, &reader, &heard);
    try testing.expectEqual(@as(i16, 2000), mix(ab, 1)[0]);
    try testing.expect(replied(port) == &read.std.req.message);
    try testing.expectEqual(@as(i16, 2000), samples16(1, &heard)[0]);

    // Its sound off: nothing leaves it, and the reader hears the mix at
    // the master all the same; on again, as before.
    var mute = requestFor(ab, port);
    mute.std.length = 1;
    try testing.expectEqual(@as(i32, 0), command(&mute, &io, audio.AUDIOCMD_MUTE));
    sendRead(&read, &reader, &heard);
    try testing.expectEqual(@as(i16, 0), mix(ab, 1)[0]);
    try testing.expect(replied(port) == &read.std.req.message);
    try testing.expectEqual(@as(i16, 2000), samples16(1, &heard)[0]);
    mute.std.length = 0;
    try testing.expectEqual(@as(i32, 0), command(&mute, &io, audio.AUDIOCMD_MUTE));
    sendRead(&read, &reader, &heard);
    try testing.expectEqual(@as(i16, 2000), mix(ab, 1)[0]);
    try testing.expect(replied(port) == &read.std.req.message);
    try testing.expectEqual(@as(i16, 2000), samples16(1, &heard)[0]);

    // The reader's own volume over that.
    var quieter = requestFor(ab, port);
    quieter.volume = audio.AUDIO_VOLUME_UNITY / 4;
    try testing.expectEqual(@as(i32, 0), command(&quieter, &reader, audio.AUDIOCMD_SETPARAMS));
    sendRead(&read, &reader, &heard);
    _ = mix(ab, 1);
    try testing.expect(replied(port) == &read.std.req.message);
    try testing.expectEqual(@as(i16, 500), samples16(1, &heard)[0]);

    _ = close(&ab.dev, &reader.std.req);
    _ = close(&ab.dev, &io.std.req);
    while (replied(port)) |_| {}
    try testDeviceGone(ab, &.{port});
}

/// A tone of 1 kHz at 48 kHz: 48 frames a period, 8000 at its peak.
const tone_1k: [48]i16 = blk: {
    var made: [48]i16 = undefined;
    for (&made, 0..) |*sample, n| sample.* = @intFromFloat(@round(8000.0 * @sin(2.0 * std.math.pi * @as(f64, @floatFromInt(n)) / 48.0)));
    break :blk made;
};

test "a reader of the mix flat gets the streams as written, before the master and the equalizer; one as played gets them through both" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const port = sys.CreateMsgPort().?;
    var io = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), openStream(ab, &io));
    // Two readers in two channels at the output's rate: one flat, one as
    // played.
    var flat = requestFor(ab, port);
    flat.channels = 2;
    try testing.expectEqual(@as(i32, 0), openMix(ab, &flat, audio.AUDIOF_FLAT));
    try testing.expectEqual(@as(u32, 1), flatReaders(ab));
    var played = try openReader(ab, port, 2, capture.rate);

    // The speaker at half, its 4 kHz band raised 6 dB - which turns the
    // whole down by as much, so the tone comes out near a quarter.
    var master = requestFor(ab, port);
    master.volume = audio.AUDIO_VOLUME_UNITY / 2;
    try testing.expectEqual(@as(i32, 0), command(&master, &io, audio.AUDIOCMD_MASTER));
    var bands: Bands = @splat(0);
    bands[7] = 6;
    var eq = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), equalizerCommand(&eq, &io, 0, &bands, audio.AUDIO_EQ_BANDS));

    // The tone for ever, and 1200 frames of it mixed - more than the
    // voices' sum is kept for at a time, so in three parts.
    var write = requestFor(ab, port);
    sendWrite(&write, &io, std.mem.sliceAsBytes(&tone_1k), 0);
    const frames = 1200;
    var flat_heard: [frames * 4]u8 = undefined;
    var played_heard: [frames * 4]u8 = undefined;
    var flat_read = requestFor(ab, port);
    var played_read = requestFor(ab, port);
    sendRead(&flat_read, &flat, &flat_heard);
    sendRead(&played_read, &played, &played_heard);
    const out = mix(ab, frames);
    try testing.expect(replied(port) == &flat_read.std.req.message);
    try testing.expect(replied(port) == &played_read.std.req.message);

    // Flat: the tone as written, on both sides, every frame.
    const flat_samples = samples16(frames * 2, &flat_heard);
    for (0..frames) |n| {
        try testing.expectEqual(tone_1k[n % 48], flat_samples[n * 2]);
        try testing.expectEqual(tone_1k[n % 48], flat_samples[n * 2 + 1]);
    }
    // As played: what the output was handed - at half, through the
    // equalizer, not the tone halved.
    try testing.expectEqualSlices(i16, &out, &samples16(frames * 2, &played_heard));
    var through_band: u32 = 0;
    for (0..frames) |n| {
        const halved = @divTrunc(@as(i32, tone_1k[n % 48]), 2);
        if (@abs(@as(i32, out[n * 2]) - halved) > 2) through_band += 1;
    }
    try testing.expect(through_band > frames / 2);

    // The sound off: the flat reader reads on as before.
    ab.muted = 1;
    var muted_heard: [48 * 4]u8 = undefined;
    sendRead(&flat_read, &flat, &muted_heard);
    const silent = mix(ab, 48);
    for (silent) |sample| try testing.expectEqual(@as(i16, 0), sample);
    try testing.expect(replied(port) == &flat_read.std.req.message);
    const muted_samples = samples16(48 * 2, &muted_heard);
    for (0..48) |n| try testing.expectEqual(tone_1k[n], muted_samples[n * 2]);
    ab.muted = 0;

    _ = close(&ab.dev, &played.std.req);
    _ = close(&ab.dev, &flat.std.req);
    try testing.expectEqual(@as(u32, 0), flatReaders(ab));
    var flush = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), command(&flush, &io, exec.CMD_FLUSH));
    try testing.expect(replied(port) == &write.std.req.message);
    _ = close(&ab.dev, &io.std.req);
    try testDeviceGone(ab, &.{port});
}

test "a reader follows a change of output, and of the rate it runs at, without a seam" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const rb = ab.rta_base;
    const port = sys.CreateMsgPort().?;
    const head_tags = [_]sdk.utility.TagItem{
        .{ .tag = rta.tags.RTAA_Name, .data = @intFromPtr("Headphones") },
        .{ .tag = rta.tags.RTAA_Priority, .data = @bitCast(@as(isize, -1)) },
        .{},
    };
    const headphones = rb.CreateSinkTagList(capture.DRIVER_NAME, &head_tags).?;
    const speaker = ab.sink.?;
    var io = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), openStream(ab, &io));
    const note = pcm16(&.{ 700, 700 });
    var write = requestFor(ab, port);
    sendWrite(&write, &io, &note, 0);
    var reader = try openReader(ab, port, 2, capture.rate);
    var into: [64 * 4]u8 = undefined;
    var read = requestFor(ab, port);
    sendRead(&read, &reader, &into);

    // Two buffers on the speaker at 48 kHz, frame for frame.
    for (0..2) |_| {
        capture.played(speaker);
        mixBuffer(ab);
    }
    try testing.expectEqual(@as(u32, 2 * capture.buffer_frames), (try queried(ab, port, &reader)).position);

    // The stream at 44.1 kHz from now on, and over to the headphones,
    // which run at its rate: the reader is stepped for it.
    var params = requestFor(ab, port);
    params.rate = capture.cd_rate;
    try testing.expectEqual(@as(i32, 0), command(&params, &io, audio.AUDIOCMD_SETPARAMS));
    var ask = requestFor(ab, port);
    try testing.expectEqual(@as(i8, 0), outputCommand(ab, &ask, &io, audio.AUDIOCMD_SETOUTPUT, headphones.id, null));
    try testing.expectEqual(headphones, ab.sink.?);
    try testing.expectEqual(capture.cd_rate, ab.rate);
    try testing.expectEqual(mixer.stepFor(capture.cd_rate, capture.rate), ab.mix_readers[0].recorder.step);
    // 44.1 kHz frames read at 48 kHz: 43 frames from five buffers, and
    // the read's last five in the sixth - every one the tone, across the
    // change.
    for (0..5) |_| {
        capture.played(headphones);
        mixBuffer(ab);
    }
    try testing.expect(replied(port) == null);
    try testing.expectEqual(@as(u32, 2 * capture.buffer_frames + 43), (try queried(ab, port, &reader)).position);
    capture.played(headphones);
    mixBuffer(ab);
    try testing.expect(replied(port) == &read.std.req.message);
    for (samples16(128, &into)) |sample| try testing.expectEqual(@as(i16, 700), sample);

    _ = close(&ab.dev, &reader.std.req);
    _ = close(&ab.dev, &io.std.req);
    while (replied(port)) |_| {}
    try testDeviceGone(ab, &.{port});
}

test "a reader's frames keep coming by the clock: the output's while nothing plays, the stand-in's while there is no output" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const rb = ab.rta_base;
    const port = sys.CreateMsgPort().?;
    const speaker = ab.sink.?;
    // A third of the output's rate, in one channel.
    var reader = try openReader(ab, port, 1, capture.rate / 3);

    // Nothing plays: three of the output's buffers are eight frames of
    // silence.
    var quiet_frames: [capture.buffer_frames * 2]u8 = @splat(0x55);
    var read = requestFor(ab, port);
    sendRead(&read, &reader, &quiet_frames);
    for (0..3) |_| {
        capture.played(speaker);
        mixBuffer(ab);
    }
    try testing.expect(replied(port) == &read.std.req.message);
    for (quiet_frames) |byte| try testing.expectEqual(@as(u8, 0), byte);

    // The output goes, and none is left: the task would start the
    // stand-in, which needs timer.device - there is none here, so it is
    // driven by hand, one E-clock tick a frame at the last output's rate.
    rb.DeleteSink(speaker);
    mixBuffer(ab);
    try testing.expect(ab.sink == null);
    followStandin(ab);
    try testing.expectEqual(@as(u8, 0), ab.standin.running);
    ab.standin.rate = ab.rate;
    ab.standin.eclock_hz = ab.rate;
    ab.standin.start_ticks = 1000;
    ab.standin.handed = 0;
    var stand_in_frames: [standin_frames * 2]u8 = @splat(0x55);
    sendRead(&read, &reader, &stand_in_frames);
    // Two buffers ended, the third not quite: two thirds of the read.
    standinUntil(ab, 1000 + 3 * standin_frames - 1);
    try testing.expectEqual(@as(u64, 2), ab.standin.handed);
    try testing.expect(replied(port) == null);
    // The third: 1536 frames at 48 kHz, 512 at 16 kHz.
    standinUntil(ab, 1000 + 3 * standin_frames);
    try testing.expect(replied(port) == &read.std.req.message);
    for (stand_in_frames) |byte| try testing.expectEqual(@as(u8, 0), byte);
    try testing.expectEqual(@as(u32, capture.buffer_frames + standin_frames), (try queried(ab, port, &reader)).position);
    // A task late by several buffers hands out every one of them: four
    // here, lost to a reader with no read waiting.
    standinUntil(ab, 1000 + 7 * standin_frames + 5);
    try testing.expectEqual(@as(u64, 7), ab.standin.handed);
    sendRead(&read, &reader, &quiet_frames);
    try testing.expectEqual(@as(u32, 4), (try queried(ab, port, &reader)).info.mix_overruns);

    // The deadlines are counted from the start, at the E-clock's rate:
    // none drifts over a day of buffers.
    ab.standin.eclock_hz = 16_000_000;
    ab.standin.start_ticks = 0;
    const day: u64 = @as(u64, 86_400) * ab.standin.rate / standin_frames;
    try testing.expectEqual(@as(u64, 86_400 * 16_000_000), standinDeadline(&ab.standin, day));

    _ = close(&ab.dev, &reader.std.req);
    try testing.expect(replied(port) == &read.std.req.message);
    try testing.expectEqual(@as(u32, 0), mixReaders(ab));
    try testDeviceGone(ab, &.{port});
}

test "a buffer the output played again, the task late, is a reader's silence: its frames keep the output's clock" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const port = sys.CreateMsgPort().?;
    const sink = ab.sink.?;
    var io = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), openStream(ab, &io));
    var reader = try openReader(ab, port, 2, capture.rate);

    // Two buffers of a tone counting up from 1, read in one go with room
    // for three.
    var samples: [capture.buffer_frames * 2]i16 = undefined;
    for (&samples, 0..) |*sample, k| sample.* = @intCast(k + 1);
    var write = requestFor(ab, port);
    sendWrite(&write, &io, std.mem.sliceAsBytes(&samples), 1);
    var heard: [capture.buffer_frames * 4 * 3]u8 = @splat(0x55);
    var read = requestFor(ab, port);
    sendRead(&read, &reader, &heard);
    // The first in time; then the task late by a buffer, which the output
    // played again.
    capture.played(sink);
    mixBuffer(ab);
    capture.played(sink);
    capture.played(sink);
    mixBuffer(ab);
    try testing.expectEqual(@as(u32, 1), sink.underruns);
    try testing.expect(replied(port) == &read.std.req.message);
    // The first buffer, a buffer of silence where the output played the
    // one before again, and the second - no frame of the tone lost or
    // doubled, nothing counted lost.
    const got = samples16(capture.buffer_frames * 6, &heard);
    for (0..capture.buffer_frames) |frame| {
        const value: i16 = @intCast(frame + 1);
        try testing.expectEqual(value, got[frame * 2]);
        try testing.expectEqual(value, got[frame * 2 + 1]);
        try testing.expectEqual(@as(i16, 0), got[(capture.buffer_frames + frame) * 2]);
        try testing.expectEqual(@as(i16, 0), got[(capture.buffer_frames + frame) * 2 + 1]);
        const later: i16 = @intCast(capture.buffer_frames + frame + 1);
        try testing.expectEqual(later, got[(2 * capture.buffer_frames + frame) * 2]);
        try testing.expectEqual(later, got[(2 * capture.buffer_frames + frame) * 2 + 1]);
    }
    const asked = try queried(ab, port, &reader);
    try testing.expectEqual(@as(u32, 3 * capture.buffer_frames), asked.position);
    try testing.expectEqual(@as(u32, 0), asked.info.mix_overruns);

    // Missed with no reader: nothing to hand, and the count kept.
    _ = close(&ab.dev, &reader.std.req);
    capture.played(sink);
    capture.played(sink);
    mixBuffer(ab);
    try testing.expectEqual(@as(u32, 2), sink.underruns);
    try testing.expectEqual(sink.underruns, ab.underruns_seen);

    _ = close(&ab.dev, &io.std.req);
    while (replied(port)) |_| {}
    try testDeviceGone(ab, &.{port});
}

test "a sink that hands its buffers in turn: a task woken late mixes every one, the oldest first, none played again" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const port = sys.CreateMsgPort().?;
    var io = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), openStream(ab, &io));
    const sink = ab.sink.?;
    capture.inTurn(sink, true);

    var samples: [capture.buffer_frames * 3]i16 = undefined;
    for (&samples, 0..) |*sample, i| sample.* = @intCast(i + 1);
    var write = requestFor(ab, port);
    sendWrite(&write, &io, std.mem.sliceAsBytes(&samples), 1);
    // Three buffers played while the task was away: one wake fills all
    // three, the write's frames one after the other.
    capture.played(sink);
    capture.played(sink);
    capture.played(sink);
    mixBuffer(ab);
    const heard = capture.capturedOf(sink);
    try testing.expectEqual(@as(usize, capture.buffer_frames * 2 * 3), heard.len);
    for (0..capture.buffer_frames * 3) |frame| try testing.expectEqual(samples[frame], heard[frame * 2]);
    try testing.expectEqual(@as(u32, 0), sink.underruns);
    try testing.expectEqual(@as(u32, 3), ab.watch.played);

    capture.played(sink);
    mixBuffer(ab);
    try testing.expect(replied(port) == &write.std.req.message);
    _ = close(&ab.dev, &io.std.req);
    try testDeviceGone(ab, &.{port});
}

test "a way in that hands its buffers in turn: a task woken late records every one, in order" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const port = sys.CreateMsgPort().?;
    const source = try testSource(ab, false);
    capture.sourceInTurn(source, true);

    var rec = requestFor(ab, port);
    rec.channels = 2;
    try testing.expectEqual(@as(i32, 0), openRecording(ab, &rec));
    var a: [capture.buffer_frames * 2 * 4]u8 = undefined;
    var read = requestFor(ab, port);
    sendRead(&read, &rec, &a);
    serveCommands(ab);
    try testing.expectEqual(source, ab.source.?);
    // Two filled before the task came: both recorded, the older first.
    capture.recorded(source, &heardFrom(1));
    capture.recorded(source, &heardFrom(1 + capture.buffer_frames));
    recordBuffer(ab);
    try testing.expect(replied(port) == &read.std.req.message);
    const got = samples16(capture.buffer_frames * 4, &a);
    for (0..capture.buffer_frames * 2) |k| try testing.expectEqual(@as(i16, @intCast(k + 1)), got[k * 2]);
    try testing.expectEqual(@as(u32, 0), source.overruns);
    try testing.expectEqual(@as(u32, 2), ab.watch.heard);

    _ = close(&ab.dev, &rec.std.req);
    serveCommands(ab);
    try testDeviceGone(ab, &.{port});
}

test "a way in that fills nothing is stopped at the watch's second look, its reads answered AUDIOERR_NOINPUT; one that fills is left" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const port = sys.CreateMsgPort().?;
    const source = try testSource(ab, false);
    const log = &capture.stateOf(source.driver.?).log;

    var rec = requestFor(ab, port);
    rec.channels = 2;
    try testing.expectEqual(@as(i32, 0), openRecording(ab, &rec));
    var a: [12 * 4]u8 = undefined;
    var read = requestFor(ab, port);
    sendRead(&read, &rec, &a);
    serveCommands(ab);
    try testing.expectEqual(source, ab.source.?);

    // A buffer between two looks: it fills, and is left.
    watchLook(ab);
    capture.recorded(source, &heardFrom(1));
    recordBuffer(ab);
    watchLook(ab);
    watchLook(ab);
    try testing.expectEqual(source, ab.source.?);
    try testing.expect(replied(port) == null);

    // Nothing over two looks: stopped, the read answered with what it
    // holds.
    watchLook(ab);
    try testing.expect(ab.source == null);
    try testing.expectEqual(@as(u32, 1), log.sources_stopped);
    try testing.expect(replied(port) == &read.std.req.message);
    try testing.expectEqual(audio.AUDIOERR_NOINPUT, read.std.req.err);
    try testing.expectEqual(@as(u64, capture.buffer_frames * 4), read.std.actual);

    // The next read starts it again, and gives it its time again.
    sendRead(&read, &rec, &a);
    serveCommands(ab);
    try testing.expectEqual(source, ab.source.?);
    watchLook(ab);
    try testing.expectEqual(source, ab.source.?);

    _ = close(&ab.dev, &rec.std.req);
    serveCommands(ab);
    while (replied(port)) |_| {}
    try testDeviceGone(ab, &.{port});
}

test "an output that plays nothing while a write waits is started again at the watch's second look, three times in a row at most; one quiet is left" {
    const ab = try testDevice();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const port = sys.CreateMsgPort().?;
    const sink = ab.sink.?;
    const log = &capture.stateOf(sink.driver.?).log;

    // Nothing to play: an output that plays nothing is not looked at.
    watchLook(ab);
    watchLook(ab);
    watchLook(ab);
    try testing.expectEqual(@as(u32, 0), log.stopped);

    var io = requestFor(ab, port);
    try testing.expectEqual(@as(i32, 0), openStream(ab, &io));
    var samples: [capture.buffer_frames * 2]i16 = @splat(1);
    var write = requestFor(ab, port);
    sendWrite(&write, &io, std.mem.sliceAsBytes(&samples), 1);
    watchLook(ab);
    try testing.expectEqual(@as(u32, 0), log.stopped);
    watchLook(ab);
    try testing.expectEqual(@as(u32, 1), log.stopped);
    try testing.expectEqual(sink, ab.sink.?);
    watchLook(ab);
    watchLook(ab);
    watchLook(ab);
    watchLook(ab);
    try testing.expectEqual(@as(u32, 3), log.stopped);
    // No more while it stays stuck.
    watchLook(ab);
    watchLook(ab);
    try testing.expectEqual(@as(u32, 3), log.stopped);
    // A buffer played counts from nothing again.
    capture.played(sink);
    mixBuffer(ab);
    watchLook(ab);
    watchLook(ab);
    watchLook(ab);
    try testing.expectEqual(@as(u32, 4), log.stopped);

    _ = close(&ab.dev, &io.std.req);
    while (replied(port)) |_| {}
    try testDeviceGone(ab, &.{port});
}
