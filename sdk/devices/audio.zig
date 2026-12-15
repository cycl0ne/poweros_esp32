//! audio.device: sound out of the board, as streams mixed together.
//!
//! **A stream per open.** Each OpenDevice of unit 0 (`AUDIO_UNIT_PLAY`)
//! is a stream of its own, and up to `AUDIO_MAX_STREAMS` play at once, mixed by the device:
//! a program that wants a tune and a click at the same time opens twice.
//! Nothing is allocated or taken away from anyone.
//!
//! **A stream has a format**, given in the request at OpenDevice and
//! changed with `AUDIOCMD_SETPARAMS`: signed 8-, 16- or 32-bit samples
//! (`AUDIO_S8`, `AUDIO_S16`, `AUDIO_S32`, in the machine's own byte
//! order), one channel or two interleaved (left first), at any rate from
//! 1 Hz to `AUDIO_MAX_RATE` frames a second - the device converts it to
//! the rate the output runs at - with a volume (`AUDIO_VOLUME_UNITY` is
//! as recorded, up to four times that) and a pan from
//! `-AUDIO_PAN_FULL` (left only) to `AUDIO_PAN_FULL` (right only).
//!
//! **CMD_WRITE plays a buffer**: `std.data` and `std.length` in bytes,
//! whole frames, played `loops` times over (0 until it is flushed or
//! aborted). Writes queue without a limit and follow each other without a
//! gap; each is replied when its last frame has been played, with
//! `std.actual` the bytes it played. A program streams sound - music
//! decoded as it goes - with two or three buffers, writing each again as
//! it comes back. The memory is the program's until the write is replied.
//!
//! The other commands, on the stream the request was opened on:
//!
//!   CMD_STOP, CMD_START   hold the stream where it is, and go on
//!   CMD_FLUSH             every write answered IOERR_ABORTED, silence
//!   CMD_RESET             as CMD_FLUSH, and the stream started again
//!   AUDIOCMD_SETPARAMS    the format, rate, volume and pan of the request
//!                         from now on: the rate, volume and pan at once,
//!                         the format for the writes sent after it - each
//!                         write keeps the format it was sent in
//!   AUDIOCMD_QUERY        an `AudioInfo` written to `std.data` (when it
//!                         is not null) - as much of it as `std.length`
//!                         holds, `std.actual` saying how much - and
//!                         `position`: the frames this stream has played
//!                         since it was opened
//!   AUDIOCMD_MASTER       how loud everything is, from `volume`: the
//!                         device's, over every stream, as the output
//!                         played through has it - or, with `output`
//!                         another's number, as that output has it
//!                         whenever it plays; an output whose sound was
//!                         off (AUDIOCMD_MUTE) has it on again
//!   AUDIOCMD_NEXTOUTPUT   the output after the one `output` names (0:
//!                         the first), its number in `output` and its
//!                         `AudioOutputInfo` to `std.data`, as much as
//!                         `std.length` holds; AUDIOERR_NOOUTPUT past
//!                         the last
//!   AUDIOCMD_SETOUTPUT    the device plays through the output `output`
//!                         names from now on (0: the first on the list);
//!                         every stream goes on where it was
//!   AUDIOCMD_GETOUTPUT    the output played through: its number in
//!                         `output`, its `AudioOutputInfo` to `std.data`
//!   AUDIOCMD_PREFEROUTPUT the output `output` names (0: none) played
//!                         through whenever it is there - at once, if it
//!                         is; the number of the one played through in
//!                         `output`. The one preferred already changes
//!                         nothing
//!   AUDIOCMD_TRIGGER      a sound played at once, on a voice of its own:
//!                         `std.data` and `std.length` in the request's
//!                         own format, channels, rate, volume and pan,
//!                         `loops` times over; replied when it has played
//!   AUDIOCMD_EQUALIZER    an output's equalizer, from `std.data`:
//!                         `AUDIO_EQ_BANDS` signed bytes, each band raised
//!                         or lowered that many dB, up to
//!                         `AUDIO_EQ_RANGE`; `output` names the output,
//!                         0 the one played through
//!   AUDIOCMD_MUTE         an output's sound off - `std.length` 1 - or on
//!                         again - 0; `output` names the output, 0 the one
//!                         played through; `std.actual` says 1 when it
//!                         was off before. Its volume stays as set and is
//!                         what it plays at once its sound is on
//!
//! AbortIO takes a write back: one that waits, or the one that plays,
//! which stops, the next going on. It takes a trigger back the same way.
//!
//! **A sound for a moment** - a click, a beep - is a trigger: no stream is
//! fed for it and nothing waits on a timer for it. It plays on one of
//! `AUDIO_MAX_TRIGGERS` voices of its own, beside the streams, so it never
//! takes a stream's place and a stream is never cut for it. When every
//! one is playing, a new trigger takes the voice of the one of lowest
//! priority - the `pri` of the request's message node - and of those the
//! one that has played longest, so long as that priority is not above its
//! own; the one that gives way is answered IOERR_ABORTED, and a trigger no
//! voice gives way to AUDIOERR_NOVOICE. The samples are the program's
//! until the trigger is replied. An open with `AUDIOF_TRIGGER` in its
//! flags is for triggers alone and takes no stream: of the commands it
//! takes AUDIOCMD_TRIGGER, the query, and the output, master and
//! equalizer commands.
//! A trigger plays on when the open it was sent on is closed.
//!
//! **What the board has** is the query's answer: the rate the output runs
//! at, whether it is one speaker or a codec that plays one side
//! (`channels` 1) or two speakers (2) - a stereo stream on one speaker is
//! heard as its two sides together - and how many frames lie between a
//! write and its being heard; whether the board has a way in, and which.
//!
//! **Unit 1 records** (`AUDIO_UNIT_RECORD`): the board's way in - a
//! codec's microphone input, a USB microphone - heard as one recording
//! stream, one open at
//! a time (a second is refused AUDIOERR_NOSTREAM, and an open on a board
//! with no way in AUDIOERR_NOINPUT). The request at OpenDevice gives its
//! form and rate, as a playing stream's, and its volume, a gain on what
//! is heard; the device converts from the rate the way in runs at. A way
//! in of the same part as the output - the two halves of one codec - runs
//! at the output's rate.
//!
//! **CMD_READ records into a buffer**: `std.data` and `std.length` in
//! bytes, whole frames. Reads queue without a limit and follow each other
//! without a gap; each is replied when it is full, `std.actual` the bytes
//! recorded. What is heard while no read waits is lost - a program keeps
//! two or three reads out, sending each again as it comes back - and once
//! a read comes after it, the query counts it in `overruns`. The way in starts with the first read
//! and stops at the close. A way in that goes while it records - a USB
//! microphone pulled out - answers the reads waiting AUDIOERR_NOINPUT,
//! each with the bytes it holds (since 2.19); a read after them starts
//! the next way in, if there is one. So does one that fills nothing for a
//! second or two - a codec's input that never starts - which the device
//! stops and says so in the log (since 2.22): a recording does not wait
//! on it for ever. The memory is the program's again once the
//! read is replied. On the recording:
//!
//!   CMD_STOP, CMD_START   hold the recording - what is heard meanwhile
//!                         is not recorded - and go on
//!   CMD_FLUSH             every read answered IOERR_ABORTED, with the
//!                         bytes it holds in `std.actual`
//!   CMD_RESET             as CMD_FLUSH, and the recording started again
//!   AUDIOCMD_SETPARAMS    the form for the reads sent after it, the rate
//!                         and volume at once
//!   AUDIOCMD_QUERY        the `AudioInfo`, and `position`: the frames
//!                         recorded since the open
//!
//! AbortIO takes a read back with the bytes it holds. The output and
//! master commands and AUDIOCMD_TRIGGER work on the recording's request
//! as on a stream's.
//!
//! **Unit 2 reads the mix** (`AUDIO_UNIT_MIX`, since 2.20): what the
//! device hands the output played through - every stream and trigger
//! mixed, the master and the equalizer over them - as a recording, read
//! with CMD_READ in the form, channels, rate and volume of the request
//! at OpenDevice, with the commands, the conversion and the rules of
//! unit 1. Up to `AUDIO_MAX_MIX_READERS` read at once, each with its own
//! form and reads; another open is refused AUDIOERR_NOSTREAM. It is
//! read as the output plays it: a buffer at a time, at the rate the
//! output runs at - converted to the reader's, and followed when the
//! output changes - silence while nothing plays and for each buffer the
//! output plays again because the mix came late, and while there is no
//! output at all, silence by the system's clock at the last output's
//! rate, so a reader's frames keep coming at its rate whatever plays.
//! What is read is the mix at the master volume of the output played
//! through, whether the mix or the output's own part turns it down: an
//! output with a volume of its own - a USB speaker's - is handed the mix
//! louder and turns it down itself, and the reader gets it as turned
//! down. An output whose sound is off (AUDIOCMD_MUTE) is read as if it
//! were on: the sound off is for the room. An output that plays one
//! side is read as it hears it, the same on both channels. What a reader
//! loses while none of its reads waits is counted in the query's
//! `mix_overruns`, on its own request.
//!
//! A reader opened with `AUDIOF_FLAT` in OpenDevice's flags reads the mix
//! **flat** (since 2.21): the streams and triggers summed at their own
//! volumes and pans, before the master, the equalizer and an output's own
//! volume - what the programs played, however the machine was set to play
//! it. Its two channels are the left side and the right whatever the
//! output's halves carry, a sum past what a 16-bit sample holds is cut,
//! not wrapped, and its volume is a gain on that sum alone. It keeps the
//! output's clock as one read as played does, the sound off or on. A
//! flat reader and one as played may read at once; to change from one to
//! the other a program opens again.
//!
//! **A machine may have several outputs** - a jack and a speaker, a DAC
//! plugged in - and the device plays through one at a time: the preferred
//! one (AUDIOCMD_PREFEROUTPUT) when it is there, else the first on the
//! list, until it is told another (AUDIOCMD_SETOUTPUT); one that will not
//! start - nothing at the end of an HDMI link - is passed over for the
//! next. One that goes - a DAC unplugged - leaves the device playing
//! through the preferred one or the first on the list that starts, every
//! stream going on; when it was the last,
//! writes and triggers are answered AUDIOERR_NOOUTPUT until one comes - as
//! they are on a machine that starts with none, whose outputs USB brings.
//! The writes held when the last went are not answered: while it is open,
//! the device looks for an output every half second and plays them on
//! through the first that comes and starts - a song goes on where it
//! stopped when its USB speaker is plugged back in (since 2.20).
//! The preferred one coming - the headphones plugged in - takes the sound
//! over within half a second, whatever plays; one told with SETOUTPUT
//! stays until then. Each has a number that stays the same from one boot
//! to the next, which is how a program or a preference names it: the
//! preferred one may be named before it is there, at boot.
//!
//! **Each output has its own volume**, the master while it plays: the
//! headphones quieter than the speaker. AUDIOCMD_MASTER with `output`
//! naming one sets its volume, kept for it while it is not there; with
//! `output` 0, or from a request of 2.2, the one played through.
//! An output no volume was set for plays at the volume of the one before
//! it. S:Startup-Sequence's C:SetPrefs hands the volumes and the preferred
//! output to the device from ENV:Sys/audio.prefs (`sdk.prefs.audio`).
//! Since 2.10 an output with a volume of its own - a USB speaker's - is
//! set there, and the mix gives it only what its range does not reach;
//! the master reads the same.
//!
//! **Each output's sound can be off** (since 2.17), its volume kept:
//! AUDIOCMD_MUTE, said by AUDIOOF_MUTED. Setting its volume puts it on
//! again. It is not kept in the settings file: a machine starts with its
//! sound on.
//!
//! **Each output has its own equalizer** (since 2.12): ten bands an
//! octave apart, from 31 Hz to 16 kHz (`AUDIO_EQ_FREQUENCIES`), each
//! raised or lowered by whole dB, up to `AUDIO_EQ_RANGE`. AUDIOCMD_EQUALIZER
//! sets an output's, in force at once on the one played through and kept
//! for another until it plays, in the same table as the volumes;
//! `AudioOutputInfo.equalizer` reads it back. An output no equalizer was
//! set for plays flat: a curve is made for one output's sound - a small
//! speaker's thin bass - and is wrong for the next. The bands work on
//! the mix of every stream, and while one is raised the whole is turned
//! down by as much as the highest band is raised, so a raised band does
//! not push the loud parts past the top.
//!
//! The output commands read `output`, a field an IOAudio of 2.2 had not
//! got: a request smaller than the whole is refused them with
//! IOERR_BADLENGTH, and opens as before. So is AUDIOCMD_EQUALIZER.

const exec = @import("../libs/exec/exec.zig");
const IOStdReq = exec.IOStdReq;

/// The device's name, for OpenDevice.
pub const AUDIONAME = "audio.device";

/// The units: what is played, what is recorded (since 2.7), and the mix
/// read back (since 2.20).
pub const AUDIO_UNIT_PLAY: u32 = 0;
pub const AUDIO_UNIT_RECORD: u32 = 1;
pub const AUDIO_UNIT_MIX: u32 = 2;

/// How many read the mix at once. Since 2.20.
pub const AUDIO_MAX_MIX_READERS: u32 = 4;

/// How many streams play at once.
pub const AUDIO_MAX_STREAMS: u32 = 16;

/// The highest rate a stream may have, in frames a second.
pub const AUDIO_MAX_RATE: u32 = 192_000;

/// A sample's form in memory: signed, in the machine's own byte order. A
/// 24-bit sample is a 32-bit one with its low byte zero.
pub const AUDIO_S8: u8 = 1;
pub const AUDIO_S16: u8 = 2;
pub const AUDIO_S32: u8 = 3;

/// A stream's volume as recorded; it goes up to four times that.
pub const AUDIO_VOLUME_UNITY: u32 = 0x10000;
pub const AUDIO_VOLUME_MAX: u32 = 4 * AUDIO_VOLUME_UNITY;

/// The pan's ends: all to the left, all to the right; 0 is the middle.
pub const AUDIO_PAN_FULL: i32 = 0x10000;

// --- commands ---------------------------------------------------------------------

pub const AUDIOCMD_SETPARAMS: u16 = exec.CMD_NONSTD + 0;
pub const AUDIOCMD_QUERY: u16 = exec.CMD_NONSTD + 1;
pub const AUDIOCMD_MASTER: u16 = exec.CMD_NONSTD + 2;
/// Since 2.3.
pub const AUDIOCMD_NEXTOUTPUT: u16 = exec.CMD_NONSTD + 3;
pub const AUDIOCMD_SETOUTPUT: u16 = exec.CMD_NONSTD + 4;
pub const AUDIOCMD_GETOUTPUT: u16 = exec.CMD_NONSTD + 5;
/// Since 2.6.
pub const AUDIOCMD_TRIGGER: u16 = exec.CMD_NONSTD + 6;
/// Since 2.9.
pub const AUDIOCMD_PREFEROUTPUT: u16 = exec.CMD_NONSTD + 7;
/// Since 2.12.
pub const AUDIOCMD_EQUALIZER: u16 = exec.CMD_NONSTD + 8;
/// Since 2.17.
pub const AUDIOCMD_MUTE: u16 = exec.CMD_NONSTD + 9;

/// OpenDevice's flags: an open for triggers alone, which takes no stream.
/// Since 2.6.
pub const AUDIOF_TRIGGER: u32 = 1 << 0;
/// A reader of the mix (`AUDIO_UNIT_MIX`) that reads it flat: the streams'
/// sum before the master, the equalizer and an output's own volume. Other
/// units leave it be. Since 2.21.
pub const AUDIOF_FLAT: u32 = 1 << 1;

/// How many sounds play by trigger at once, beside the streams.
pub const AUDIO_MAX_TRIGGERS: u32 = 8;

/// How many outputs' volumes the device keeps: past that, the one set
/// longest ago is forgotten. Since 2.9; since 2.12 their equalizers too.
pub const AUDIO_MAX_VOLUMES: u32 = 16;

/// The equalizer's bands: how many, the frequency in the middle of each
/// in Hz, an octave apart, and how many dB a band is raised or lowered
/// at most. Since 2.12.
pub const AUDIO_EQ_BANDS = 10;
pub const AUDIO_EQ_FREQUENCIES = [AUDIO_EQ_BANDS]u32{ 31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000 };
pub const AUDIO_EQ_RANGE: i8 = 12;

// --- errors -----------------------------------------------------------------------

/// A format, a channel count or a rate the device does not take; a
/// volume past `AUDIO_VOLUME_MAX`, a band past `AUDIO_EQ_RANGE`.
pub const AUDIOERR_BADFORMAT: i8 = -10;
/// Every stream is playing already, the recording is someone's, or
/// every reader of the mix is.
pub const AUDIOERR_NOSTREAM: i8 = -11;
/// There is no way in on this board, or it would not start, or it went
/// while it recorded (since 2.19), or it filled nothing for a second or
/// two (since 2.22).
pub const AUDIOERR_NOINPUT: i8 = -12;
/// No output of that number, none after it, or one that would not start;
/// for a write or a trigger, none at all: the last went (since 5.1).
pub const AUDIOERR_NOOUTPUT: i8 = -13;
/// Every trigger voice plays a sound of a higher priority.
pub const AUDIOERR_NOVOICE: i8 = -14;

/// What a command to audio.device is written in. The first fields are an
/// IOStdReq, so it is one.
pub const IOAudio = extern struct {
    /// io_Data, io_Length (bytes, whole frames) and io_Actual (bytes
    /// played, or recorded).
    std: IOStdReq = .{},
    /// The stream's samples: AUDIO_S8, AUDIO_S16 or AUDIO_S32, and one
    /// channel or two. Read at OpenDevice and by AUDIOCMD_SETPARAMS.
    format: u8 = AUDIO_S16,
    channels: u8 = 2,
    pad: u16 = 0,
    /// Frames a second, 1 to AUDIO_MAX_RATE.
    rate: u32 = 48_000,
    /// How loud: AUDIO_VOLUME_UNITY as recorded, up to AUDIO_VOLUME_MAX.
    /// AUDIOCMD_MASTER reads the device's from here.
    volume: u32 = AUDIO_VOLUME_UNITY,
    /// Where between the speakers: -AUDIO_PAN_FULL left only, 0 both
    /// alike, AUDIO_PAN_FULL right only. On a stereo stream it weighs the
    /// two sides against each other.
    pan: i32 = 0,
    /// CMD_WRITE and AUDIOCMD_TRIGGER: how many times the samples play; 0
    /// until stopped.
    loops: u32 = 1,
    /// AUDIOCMD_QUERY: the frames this stream has played - the recording,
    /// or a reader of the mix, recorded - since it was opened, counted
    /// round at 2^32.
    position: u32 = 0,
    /// The output commands: an output's number (`AudioOutputInfo.id`);
    /// 0 for the first. Since 2.3. AUDIOCMD_MASTER: the output whose
    /// volume is set, 0 for the one played through. Since 2.9.
    output: u32 = 0,
};

/// The fewest bytes a request given to OpenDevice may have: an IOAudio up
/// to `output`, as 2.2 knew it.
pub const AUDIO_MIN_REQUEST: usize = @offsetOf(IOAudio, "output");

/// What AUDIOCMD_QUERY writes about the device and the board.
pub const AudioInfo = extern struct {
    /// The output: the rate it runs at, how many sides it plays (1 for one
    /// speaker or a codec with one output, 2 for two speakers), and bits a
    /// sample.
    rate: u32 = 0,
    channels: u32 = 0,
    bits: u32 = 0,
    /// Frames between a write's first frame being mixed and its being
    /// heard: the buffers the output runs through.
    latency: u32 = 0,
    /// Streams open now, and how many may be.
    streams: u32 = 0,
    max_streams: u32 = AUDIO_MAX_STREAMS,
    /// The device's volume (AUDIOCMD_MASTER).
    master: u32 = AUDIO_VOLUME_UNITY,
    /// Whether unit 1 records on this board: 1 when it has a way in.
    has_input: u32 = 0,
    /// The part the sound comes out of, as the board names it.
    output: ?[*:0]const u8 = null,
    /// Buffers the output played again because the device had not mixed
    /// the next in time - each one a gap heard - since its driver made it.
    underruns: u32 = 0,
    /// The output's number (`AudioOutputInfo.id`), 0 for none. Since
    /// 2.3.
    output_id: u32 = 0,
    /// Sounds playing by trigger now, and how many may. Since 2.6.
    triggers: u32 = 0,
    max_triggers: u32 = AUDIO_MAX_TRIGGERS,
    /// The way in recorded from - or that a recording would be - as the
    /// board names the part, and its number; null and 0 for none. Since
    /// 2.7.
    input: ?[*:0]const u8 = null,
    input_id: u32 = 0,
    /// The most sides any of its modes hears: 1 for one microphone, 2 for
    /// two.
    input_channels: u32 = 0,
    /// The rate it runs at while a recording runs, else 0.
    input_rate: u32 = 0,
    /// Buffers of it lost - filled while the one before had not been
    /// taken, or heard while no read waited between two reads: each a gap
    /// in a recording - since its driver made it.
    overruns: u32 = 0,
    /// The preferred output's number (AUDIOCMD_PREFEROUTPUT), there or
    /// not; 0 for none. Since 2.9.
    preferred_id: u32 = 0,
    /// 1 while the sound of the output played through is off
    /// (AUDIOCMD_MUTE), `master` its volume all the same. Since 2.17.
    muted: u32 = 0,
    /// Asked on a reader of the mix (unit 2): the buffers of the mix it
    /// lost - handed to the output while none of its reads waited, between
    /// two that did: each a gap in what it read - since it was opened; 0
    /// on any other request. Since 2.20.
    mix_overruns: u32 = 0,
};

/// How many of an output's rates `AudioOutputInfo` holds.
pub const AUDIO_MAX_RATES = 8;
/// How long an output's name may be, its NUL included.
pub const AUDIO_NAME_LEN = 32;

/// What AUDIOCMD_NEXTOUTPUT and AUDIOCMD_GETOUTPUT write about an output.
pub const AudioOutputInfo = extern struct {
    /// Its number: the same from one boot to the next, never 0.
    id: u32 = 0,
    /// AUDIOOF_*
    flags: u32 = 0,
    /// The most sides any of its modes plays: 1 or 2.
    channels: u32 = 0,
    /// The rates it runs at, `rate_count` of them, lowest first.
    rate_count: u32 = 0,
    rates: [AUDIO_MAX_RATES]u32 = @splat(0),
    /// Its name, as the board names the part, NUL-terminated.
    name: [AUDIO_NAME_LEN]u8 = @splat(0),
    /// Its volume: the master while it plays (AUDIOCMD_MASTER). Since
    /// 2.9.
    volume: u32 = 0,
    /// Its equalizer: each band raised or lowered that many dB, all 0 for
    /// flat (AUDIOCMD_EQUALIZER). Since 2.12.
    equalizer: [AUDIO_EQ_BANDS]i8 = @splat(0),
    pad: [2]u8 = @splat(0),
};

/// AudioOutputInfo.flags
/// The first on the list: what the device plays through until it is told
/// another, when no preferred one is there.
pub const AUDIOOF_DEFAULT: u32 = 1 << 0;
/// The one the device plays through now.
pub const AUDIOOF_CURRENT: u32 = 1 << 1;
/// The preferred one (AUDIOCMD_PREFEROUTPUT). Since 2.9.
pub const AUDIOOF_PREFERRED: u32 = 1 << 2;
/// Its sound is off (AUDIOCMD_MUTE). Since 2.17.
pub const AUDIOOF_MUTED: u32 = 1 << 3;

/// Bytes a frame takes in `format` with `channels` channels; 0 for a
/// format the device does not know.
pub fn frameBytes(format: u8, channels: u8) u32 {
    const sample: u32 = switch (format) {
        AUDIO_S8 => 1,
        AUDIO_S16 => 2,
        AUDIO_S32 => 4,
        else => return 0,
    };
    return if (channels == 1 or channels == 2) sample * channels else 0;
}
