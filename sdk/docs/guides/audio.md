# Sound

`audio.device` plays sound out of the board: through an ES8311 codec
and the speaker or jack behind it, straight into I2S amplifiers - the
CrowPanel's two speakers - or out of the VisionFive 2's HDMI port to the
monitor's speakers, in stereo at 48000 Hz while the picture is up. It is
in the ROM of every board that has one of these, and of both QEMUs, where
the sound goes into nothing in time. A
program opens a **stream**, says what its samples are, and writes buffers
to it; the device mixes every stream into the output. Unit 1 is the way
the other round: the **recording**, read from the codec's microphone
input or a USB microphone in the form the program asks for; unit 2
reads the **mix** back, what the output is handed.

This guide is a stream first, then writing to it as it plays, what the
board has, the master volume, an output's equalizer, sound decoded from a file,
coded into AAC and converted from one rate to another (audiocodec.library),
the outputs and ways in underneath (rta.library), and recording - from
the way in, and the mix read back.

## A stream

Each OpenDevice of unit 0 is a stream of its own. Up to sixteen play at
once, and nothing is taken from anyone: a program that wants music and a
click at the same time opens the device twice.

What a stream plays is given in the request at the open:

| Field | What |
|---|---|
| `format` | `AUDIO_S8`, `AUDIO_S16` or `AUDIO_S32` - signed, in the machine's byte order; a 24-bit sample is a 32-bit one with its low byte zero |
| `channels` | 1, or 2 interleaved, left first |
| `rate` | frames a second, 1 to 192000 - converted to the output's rate |
| `volume` | `AUDIO_VOLUME_UNITY` is as recorded, up to four times that |
| `pan` | `-AUDIO_PAN_FULL` left only, 0 both alike, `AUDIO_PAN_FULL` right only |

```zig
const audio = sdk.devices.audio;

const port = sys.CreateMsgPort() orelse return;
defer sys.DeleteMsgPort(port);
const io: *audio.IOAudio = @ptrCast(@alignCast(sys.CreateIORequest(port, @sizeOf(audio.IOAudio)) orelse return));
defer sys.DeleteIORequest(&io.std.req);
io.format = audio.AUDIO_S16;
io.channels = 2;
io.rate = 44_100;
if (sys.OpenDevice(audio.AUDIONAME, audio.AUDIO_UNIT_PLAY, &io.std.req, 0) != 0) return;
defer sys.CloseDevice(&io.std.req);
```

A form, a channel count or a rate the device does not take fails the open
with `AUDIOERR_BADFORMAT`; a seventeenth stream with `AUDIOERR_NOSTREAM`.
`AUDIOCMD_SETPARAMS` changes them later: the rate, volume and pan at once,
the form for the writes sent after it - each write keeps the form it was
sent in.

## Writing

`CMD_WRITE` plays a buffer - `std.data`, `std.length` in bytes, whole
frames - `loops` times over (1 by default; 0 plays it until it is flushed
or aborted, which is what a sound repeated for a while is). It is replied
when its last frame has been played, with `std.actual` the bytes played,
and until then the memory is the device's to read.

Writes queue without a limit and follow one another without a gap, so a
program that makes its sound as it goes - music decoded a piece at a
time - keeps two or three buffers going round: it fills one while the
others play, writes it, and fills the next as each comes back.

```zig
var requests: [2]*audio.IOAudio = .{ io, second }; // second: a copy of io
var buffers: [2][4096]i16 = undefined;
for (requests, &buffers) |request, *buffer| {
    const frames = decode(buffer); // stereo frames written into buffer
    request.std.req.command = exec.CMD_WRITE;
    request.std.data = buffer;
    request.std.length = frames * 4;
    request.loops = 1;
    sys.SendIO(&request.std.req);
}
var next: usize = 0;
while (true) {
    _ = sys.WaitIO(&requests[next].std.req); // this buffer has been heard
    const frames = decode(&buffers[next]);
    if (frames == 0) break;
    requests[next].std.length = frames * 4;
    sys.SendIO(&requests[next].std.req);
    next = 1 - next;
}
```

One song after another goes on in the same buffers: the next song's
first frames follow this one's last write. A song of the other channel
count only needs `AUDIOCMD_SETPARAMS` before its first write - each write
keeps its form - but a song at another rate waits until every write has
come back, as the rate changes at once. `CMD_FLUSH` would take back
everything queued; to take back only the next song's writes - the list
changed before it was heard - `AbortIO` each of them and keep the
others.

The rest, on the stream the request was opened on:

- `CMD_STOP` holds the stream where it is; `CMD_START` goes on.
- `CMD_FLUSH` answers every write `IOERR_ABORTED`; `CMD_RESET` does the
  same and starts a stopped stream.
- `AbortIO` takes one write back: one that waits, or the one that plays,
  which stops, the next going on.
- `CloseDevice` answers whatever writes are left with `IOERR_ABORTED`.

## What the board has

`AUDIOCMD_QUERY` writes an `AudioInfo` to `std.data` - when it is not
null, as much of it as `std.length` holds, `std.actual` saying how much,
so a program built when the structure was shorter gets the fields it
knows - and answers the stream's `position`, the frames it has played
since it was opened:

| Field | What |
|---|---|
| `rate` | the rate the output runs at |
| `channels` | 1 for one speaker or a codec with one output, 2 for two speakers |
| `bits` | bits a sample at the output |
| `latency` | frames between a write's first frame being mixed and its being heard |
| `streams`, `max_streams` | streams open now, and how many may be |
| `master` | the master volume |
| `has_input` | 1 when unit 1 records on this board: it has a way in |
| `output` | the output played through: the part the sound comes out of, as the board names it, or `null` |
| `underruns` | buffers the output played again because the next was not mixed in time - each a gap heard - since its driver made it |
| `output_id` | the output's number (below), since 2.3 |
| `triggers`, `max_triggers` | sounds playing by trigger now, and how many may, since 2.6 |
| `input`, `input_id` | the way in recorded from - or that a recording would be - and its number, since 2.7 |
| `input_channels` | the most sides it hears: 1 for one microphone |
| `input_rate` | the rate it runs at while a recording runs, else 0 |
| `overruns` | buffers of it lost - filled before the one before was taken, or heard while no read waited between two reads - each a gap in a recording |

A stereo stream on a board with one output is heard as its two sides
together, so every program is heard whole on every board; the position
and the latency are what a picture is kept in step with sound by.

## The output's rate

An output may run at more than one rate - the codecs and amplifiers
here at 48 kHz and at a CD's 44.1 kHz - and the device runs it at the
rate the open streams play in with the least converting: the mode whose
rate the most of them have. A tie goes to the output's default mode,
then to the mode with more sides, then to the higher rate; a stream at
a rate no mode has counts for none. So a player that opens one stream
at 44.1 kHz on a quiet machine has its samples go out unconverted.

The device chooses when it starts an output and again when a write
would start sound on a device that is quiet - no stream has a write.
While anything plays, the rate stays, so a change never cuts into sound
being heard: a 48 kHz click during a 44.1 kHz song is converted, and
the song goes on unbroken. The query's `rate` says what the output runs
at now.

A stream at another rate is converted by following the line between
its frames, to a 32768th of the way from one to the next, and rounded
to the nearest sample. Its place moves by exactly its rate against the
output's, what the steps leave over carried from frame to frame: a song
at 44.1 kHz on an output at 48 kHz plays an hour of its frames in an
hour, and a recording at another rate than what it hears keeps its
rate the same way. Every sample is worked on at 16 bits: a 32-bit
one is rounded to the nearest 16-bit one, and every gain - a stream's
volume and pan, the master - is rounded the same way, so no stream is
pulled down by a fraction of a step.

## Choosing an output

A machine may have more than one output - a jack and a speaker, a DAC
plugged in - and the device plays through one of them at a time: the
**preferred** one when it is there, else the first on the list, until
a program picks another. One that will not start - an HDMI port with no
monitor at its end - is passed over for the next on the list. Each output has a **number** that stays the
same from one boot to the next, worked out from its driver's name and
its own; it is what a program or a preference keeps to name it by.
These commands read it from the request's `output` - the first three
since 2.3, the fourth since 2.9:

| Command | What |
|---|---|
| `AUDIOCMD_NEXTOUTPUT` | the output after the one `output` names - 0 for the first - its number back in `output` and its `AudioOutputInfo` to `std.data`; `AUDIOERR_NOOUTPUT` past the last |
| `AUDIOCMD_SETOUTPUT` | the device plays through that output from now on, for every program; 0 is the first on the list again |
| `AUDIOCMD_GETOUTPUT` | the output played through: its number in `output`, its `AudioOutputInfo` to `std.data` |
| `AUDIOCMD_PREFEROUTPUT` | that output preferred, there or not (0: none) - played through at once when it is there; the number of the one played through after it in `output`. Preferring the one preferred already changes nothing |

`AudioOutputInfo` holds the number, its flags - `AUDIOOF_DEFAULT` for
the first on the list, `AUDIOOF_CURRENT` for the one played through,
`AUDIOOF_PREFERRED` for the preferred one - the most sides it plays,
the rates it runs at (`rate_count` of `rates`, lowest first), its name
and, since 2.9, its `volume`. As with the query, as much of it is
written as `std.length` holds; `AudioInfo.preferred_id` is the
preferred output's number, whether it is there or not.

```zig
var info: audio.AudioOutputInfo = .{};
io.std.req.command = audio.AUDIOCMD_NEXTOUTPUT;
io.std.data = &info;
io.std.length = @sizeOf(audio.AudioOutputInfo);
io.output = 0;
while (sys.DoIO(&io.std.req) == 0) {
    // info.name, info.id; io.output is info.id, so the next DoIO goes on
}
```

A change of output does not interrupt anything: every stream goes on
from the frame it had got to, on the new output at its own rate, and
`position` goes on counting from where it was. One that will not start
leaves the one before playing and answers `AUDIOERR_NOOUTPUT`.

An output that goes while the device plays through it - a USB speaker
unplugged, a file sink a program deletes - leaves the device playing
through the preferred output, or the first on the list that starts
without it, every stream going on where it was. With none left, writes and
triggers are answered `AUDIOERR_NOOUTPUT` until one comes, and the
next write plays through it; a machine whose only outputs come over
USB starts that way. The writes held when the last went are not
answered: while the device is open it looks for an output every half
second, and plays them on through the first that comes onto the list
and starts - a song goes on where it stopped when its USB speaker is
plugged back in.

The preferred output coming - headphones plugged in, the USB speaker
the machine was told to prefer at boot - takes the sound over within
half a second, whatever plays and whichever output a program picked;
an output picked with `AUDIOCMD_SETOUTPUT` after it plays until the
next one comes or goes. Since a preferred output may be named before it
is there, a prefs file can name a speaker that is plugged in later.

With no output preferred, the device's own choice follows the list: an
output that newly comes onto the list before the one played through -
a monitor's, a moment after its display's driver has the link up -
takes the sound over within half a second, and so does one that was on
the list and would not start, when rtg.library says the boards changed
(a display's driver was loaded from the disk, a monitor came). Each is
tried once on its coming, and only while the output played through is
one the device chose itself: one a program picked with
`AUDIOCMD_SETOUTPUT` stays.

`output` is a field at the end of `IOAudio` that 2.2 had not got.
A request of that size still opens and does everything else; only the
output commands refuse it, with `IOERR_BADLENGTH`.

## The master volume

`AUDIOCMD_MASTER` sets the device's volume from `volume`, over every
stream: `AUDIO_VOLUME_UNITY` leaves them as they are. The streams are
summed and the master goes over the sum; a sum past what the output
holds is clipped, so many loud streams are better turned down here than
left to clip.

Since 2.9 **each output has its own volume** - the headphones
quieter than the speaker - and the master is the volume of the output
played through. With `output` naming an output, `AUDIOCMD_MASTER` sets
that one's volume, kept for it while it is not there and in force
whenever it plays; with `output` 0, or from a request of 2.2, the
one played through. An output no volume was set for plays at the
volume in force when it takes over. The device keeps
`AUDIO_MAX_VOLUMES` (16) of them, forgetting the one set longest ago
past that.

Since 2.10 an output with a **volume of its own** - a USB speaker's
feature unit, a Bluetooth headphone's absolute volume - is set there:
the device hands the master in force to
the sink (`SinkControl` with `AUDIOCTRL_VOLUME`) whenever it changes and
whenever the output starts, and the mix gives that output only what the
part's range leaves over, so its sound leaves at full scale and its
quiet end keeps every bit. Every other output has the master as a gain
in the mix. The query's `master` is the master either way.

## An output's sound off

Since 2.17 **each output's sound can be off**, its volume kept:
`AUDIOCMD_MUTE` with `std.length` 1 switches the sound of the output
`output` names off - 0 the one played through - and with 0 on again;
`std.actual` says 1 when it was off before. While it is off nothing
leaves the output: one with a volume of its own has it set to 0, and
the mix gives nothing whatever its range reaches. `AUDIOCMD_MASTER`
puts it on again at the volume it sets, so a slider or a volume key
moved while the sound is off is heard at once.

```zig
io.std.req.command = audio.AUDIOCMD_MUTE;
io.std.length = 1; // off; 0: on
io.output = 0;
_ = sys.DoIO(&io.std.req);
```

`AudioOutputInfo.flags` has `AUDIOOF_MUTED` for an output whose sound
is off, and the query's `muted` is 1 while the one played through is
off - its `master` still the volume it plays at once on. It is kept in
the table with the volume, for an output that is not playing too, but
not in `audio.prefs`: every boot starts with the sound on, so a machine
is never silent for a reason nothing shows before the desktop is up.

## An output's equalizer

Since 2.12 **each output has its own equalizer**: ten bands an octave
apart, from 31 Hz to 16 kHz (`AUDIO_EQ_FREQUENCIES`), each raised or
lowered by whole dB up to `AUDIO_EQ_RANGE` (12). `AUDIOCMD_EQUALIZER`
takes the bands from `std.data` - `AUDIO_EQ_BANDS` signed bytes, `length`
at least that - for the output `output` names, 0 the one played through:

```zig
var bands: [audio.AUDIO_EQ_BANDS]i8 = .{ 4, 3, 0, 0, 0, 0, 0, 2, 3, 0 };
io.std.req.command = audio.AUDIOCMD_EQUALIZER;
io.std.data = &bands;
io.std.length = bands.len;
io.output = 0;
_ = sys.DoIO(&io.std.req);
```

It is kept like a volume - in force at once on the output played
through, kept for another until it plays, in the same table of
`AUDIO_MAX_VOLUMES` - and `AudioOutputInfo.equalizer` reads it back. An
output none was set for plays flat: a curve is made for one output's
sound - a small speaker's thin bass - and is wrong for the next. A band
past the range is refused with `AUDIOERR_BADFORMAT`, a short `length`
or a request of 2.2 with `IOERR_BADLENGTH`.

Each band is a peak an octave wide around its frequency, worked on the
mix of every stream after the master. While a band is raised the whole
is turned down by as much as the highest band is raised, so a raised
band does not push the loud parts past the top: the band raised most
sounds as loud as it would flat, and everything else quieter. A band at 0 costs nothing, and a flat equalizer leaves
the mix as it is, sample for sample. A band too near half the output's
rate to be worked - 16 kHz at 22050 Hz, 8 and 16 kHz at 16000 Hz - is
left out. An output that plays one side has the bands worked once, on
the sides joined.

**Presets** are curves by name, in `sdk.devices.audiocontrol`'s
`presets`; the Volume window, Prefs and Player offer them in a chooser,
and `Audio EQ` takes them by name:

| Preset | 31 | 62 | 125 | 250 | 500 | 1k | 2k | 4k | 8k | 16k |
|---|---|---|---|---|---|---|---|---|---|---|
| Flat | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| Classical | 4 | 3 | 2 | 1 | -1 | -1 | 0 | 2 | 3 | 4 |
| Jazz | 3 | 2 | 1 | 2 | -1 | -1 | 0 | 1 | 2 | 3 |
| Pop | -1 | 0 | 2 | 4 | 5 | 4 | 2 | 0 | -1 | -1 |
| Rock | 5 | 4 | 3 | 1 | -1 | -1 | 1 | 3 | 4 | 5 |
| Dance | 6 | 5 | 3 | 0 | 0 | -2 | -2 | 0 | 3 | 4 |
| Techno | 7 | 6 | 3 | 0 | -2 | -2 | 0 | 2 | 4 | 5 |
| Hip-Hop | 6 | 5 | 2 | 3 | -1 | -1 | 1 | 0 | 2 | 3 |
| Speech | -6 | -4 | -2 | 1 | 3 | 4 | 4 | 3 | 1 | -2 |
| More bass | 8 | 7 | 5 | 3 | 1 | 0 | 0 | 0 | 0 | 0 |
| More treble | 0 | 0 | 0 | 0 | 0 | 1 | 3 | 5 | 7 | 8 |
| Loudness | 6 | 4 | 2 | 0 | 0 | 0 | 0 | 1 | 3 | 4 |
| Small speaker | -6 | -2 | 4 | 4 | 2 | 0 | 0 | 1 | 2 | 2 |

A preset is a starting point: the device keeps the ten bands, not a
name, and a band moved after it makes the curve Custom. No preset raises
a band more than 8 dB, since the whole is turned down by the highest
raise. Small speaker turns down the two lowest bands, which a small
speaker cannot play and which would only take its room, and raises the
lowest ones it can.

The bands are worked with integers, as the mix is, and cost time on
every sample: on the host ten bands take about twenty times as long as
mixing one stream (`./zig build audio-bench`). How much of a core they
take on a board is `C:test/AudioTest BENCH`'s figure with a curve set.

## Choosing from a program: `sdk.devices.audiocontrol`

A program that only chooses - a shell command, a preferences editor, a
window with a volume slider - opens the device with `AUDIOF_TRIGGER`,
which takes none of its streams. `audiocontrol.Control.open(sys)` does
that on a port of its own, and refuses a device older than 2.9;
its calls are a DoIO each:

```zig
var control = audiocontrol.Control.open(sys) orelse return;
defer control.close();
var outputs: audiocontrol.Outputs = .{};
outputs.read(&control);              // the list, with a chooser's labels
_ = control.play(outputs.infos[1].id);
control.setVolume(0, 60);            // the one played through, at 60%
_ = control.setMuted(0, true);       // its sound off, the 60% kept
_ = control.prefer(0x24B61A00);      // there or not
if (control.hasEqualizer()) {
    const bands: audiocontrol.Bands = .{ 4, 3, 0, 0, 0, 0, 0, 2, 3, 0 };
    _ = control.setEqualizer(0, &bands);
}
```

A volume there is in percent of as recorded, 0 to 100, as a person sets
it; `percentOf` and `volumeOf` turn it into the device's and back.
`hasEqualizer` says whether the device has equalizers (2.12), and
`band_labels` names the bands for a window: `31` to `16k`. `presets` are
the curves by name; `preset_labels` lists their names for a chooser,
Custom after them, `presetOf` finds the preset a set of bands is
(`preset_custom` for none), and `presetNamed` the one of a name, any
case.

A percent is as loud as it sounds, not as large as the wave: up to 100
the device's volume is the percent's cube, so 10% is -60 dB, 50% -18 dB
and 90% -2.7 dB, and every step of a slider is heard as about as much as
the next. Past 100 it grows in proportion, as a boost: 200% is twice as
recorded. Every program that takes a volume in percent - the Volume
window, Player, `C:Audio`, `C:Play`, `C:Record`, the beep's in
`sound.prefs` - turns it with `volumeOf`, so a percent is the same
wherever it is set.

## The settings kept: `audio.prefs`

`ENVARC:Sys/audio.prefs` holds a line per output - its number, its
volume in percent, its equalizer when it is not flat, its name for
reading, and which one is preferred:

```
OUTPUT=24B61A00 VOLUME=80 EQ=4,3,0,0,0,0,0,2,3,0 NAME=es8311
OUTPUT=ECD5FB99 VOLUME=40 NAME="QEMU USB Audio" PREFERRED=YES
```

`EQ=` is the ten bands' dB from 31 Hz up, split by commas, each -12 to
12; a line without it is flat.

S:Startup-Sequence's `C:SetPrefs` hands it to the device at boot,
before the first sound, and `SetPrefs SHOW` lists what the device has
then: every output there is with its volume and, when it is not flat,
its equalizer, and the preferred one - by its number when it is not
there. `sdk.prefs.audio` reads and writes it: `apply` hands
settings to the device, `gather` reads what the device has into them,
keeping the lines of outputs that are not plugged in.

Three places set it:

- `C:Audio` in the shell (below);
- the **Sound** page of `SYS:Programs/Prefs`: the preferred output, a
  volume per output, an equalizer per output, and the beep (what
  `sound.prefs` holds), with a Test button; Use and Save keep them,
  Cancel puts back what was;
- `SYS:Programs/Volume`, from its icon or the desktop's Anvil menu
  (**Volume...**): the output played through, its volume and its
  equalizer, kept when the window closes, and Mute, which switches its
  sound off and on and is not kept.

Player has an Output chooser of its own, beside its volume, which plays
every sound through the output picked, and an EQ chooser of the presets
for that output's equalizer (also Settings > Equalizer): a preset
picked is kept the way Volume keeps it, when the Player ends.

## Sounds for a moment: triggers

A click, a beep, a chime is a trigger: `AUDIOCMD_TRIGGER` plays the
request's samples at once, in the request's own `format`, `channels`,
`rate`, `volume` and pan, `loops` times over, and replies when they
have played. There is no queue and nothing to feed, no process and no
timer: the samples are the program's until the reply, and that is all.

```zig
const click = sys.CreateIORequest(port, @sizeOf(audio.IOAudio)) orelse return;
const io: *audio.IOAudio = @ptrCast(@alignCast(click));
if (sys.OpenDevice(audio.AUDIONAME, audio.AUDIO_UNIT_PLAY, &io.std.req, audio.AUDIOF_TRIGGER) != 0) return;
io.std.req.command = audio.AUDIOCMD_TRIGGER;
io.std.data = @constCast(&samples);
io.std.length = @sizeOf(@TypeOf(samples));
io.format = audio.AUDIO_S16;
io.channels = 1;
io.rate = 48_000;
sys.SendIO(&io.std.req); // replied when it has played
```

Triggers play on `AUDIO_MAX_TRIGGERS` (8) voices of their own, beside
the streams, so a trigger never takes a stream's place and a stream is
never cut for one. When all eight play, a new trigger takes the voice
of the one of lowest priority - the `pri` of the request's message node -
and of those the one that has played longest, so long as that is not
above its own; the one that gives way comes back `IOERR_ABORTED`, and a
trigger no voice gives way to `AUDIOERR_NOVOICE`. The system's beep
plays at 85, above a program's sounds at 0. `AbortIO` takes a trigger
back.

An open with `AUDIOF_TRIGGER` in OpenDevice's flags takes no stream: it
sends triggers, asks the query and the output commands and sets the
master, and a write on it is `IOERR_NOCMD`. A stream's open may send
triggers too. A trigger plays on after its open is closed; the query's
`triggers` says how many play now.

## Decoding: audiocodec.library

`LIBS:audiocodec.library` turns a sound file into the 16-bit samples a
stream plays: WAV (PCM of 8 to 32 bits, or float), MP3 (MPEG-1, 2 and
2.5, Layer III), FLAC (4 to 24 bits), Ogg Vorbis, AAC-LC (ADTS, or in
an MP4), AC-3 and E-AC-3 (bare, or in an MP4), Opus (in Ogg, or in an
MP4), DTS's core (bare, or in an MP4; 1.11), and the sound of a Matroska
file or a WebM in any of them but WAV,
in one channel or two - AC-3's, Opus's and DTS's 5.1 mixed into two. `OpenAudioStream` opens a file by name
(`ACA_Name`), a file the program has open (`ACA_FileHandle`), or bytes a
function of the program's hands over (`ACA_ReadFunc`, `ACA_ReadData`) -
a download, a network stream - and finds the kind by its first bytes.
`DecodeAudio` then fills a buffer with as many frames as asked for,
until the end; the file is decoded as it plays, never whole.

Each kind's code is a module of its own in `LIBS:codecs/` (1.10):
`wav.acodec`, `mp3.acodec`, `flac.acodec`, `vorbis.acodec`, `aac.acodec`,
`ac3.acodec`, `opus.acodec`, `dts.acodec`, each with the calls of `sdk.interface.acodec`
([md](../autodocs/acodec.md)) and the stream they share, `sdk.acodec`. The
codec names the file, and only the module a stream needs is loaded, until
`Avail FLUSH` or low memory takes it again. Finding out what a file is
(`IdentifyAudio`) loads nothing. Without its module on the disk a kind is
refused, `ACERR_UNSUPPORTED`; a new file of that name is taken once the old
one has gone from memory.

```zig
const acb: *sdk.interface.audiocodec.AudioCodecBase = @ptrCast(sys.OpenLibrary(ac.AUDIOCODECNAME, 1) orelse return);
defer sys.CloseLibrary(@ptrCast(acb));
var err: i32 = 0;
const stream = acb.OpenAudioStream(&[_]utility.TagItem{
    .{ .tag = ac.ACA_Name, .data = @intFromPtr("SD0:Music/song.mp3") },
    .{},
}, &err) orelse return;
defer acb.CloseAudioStream(stream);
var info: ac.AudioStreamInfo = .{};
acb.GetAudioStreamInfo(stream, &info);
// open audio.device with format AUDIO_S16, info.channels, info.rate,
// then as above: decode into a buffer, write it, decode the next
const got = acb.DecodeAudio(stream, &buffer, 4096); // frames, 0 at the end
```

`GetAudioStreamInfo` says the kind, rate, channels and length - exact
for an MP3 whose encoder wrote an Info or Xing frame, worked out from the
bit rate otherwise; a FLAC's from its STREAMINFO, an Ogg Vorbis file's
from its last page - and the title, artist and album from ID3 tags, a
WAV's INFO list or Vorbis comments. An MP3 is cut where its encoder says
the music begins and ends, an Ogg Vorbis stream where its pages' granule
positions say, so one song follows another without a gap. `SeekAudio`
moves a file's stream to a frame: a WAV, a FLAC (by its seek table, or a
search halving the file) and an Ogg Vorbis file (by such a search over
its pages) exactly, an MP3 by its encoder's table or its bit rate - and
to its start exactly, where its encoder said the music begins.

A chained Ogg stream - songs one after another, each a link with headers
of its own, as an Ogg station sends them and as files put end to end
are - goes on from link to link. A `DecodeAudio` call ends with a link's
last frame, and the next reads the following link's headers and hands
out its sound: its own rate and channels, which the info gives from then
on, its own tags, and `ACA_Link` one more. A program asks for `ACA_Link`
after each call; when it has risen it reads the info and the tags again
and, for another rate or channel count, sets its output anew before it
writes what that call gave. On a file each link is measured on its own:
the info's length is the link's, and `SeekAudio` moves within the link
being decoded - a file is started over from its first link by opening it
again.

```zig
var link: u32 = 0;
const got = acb.DecodeAudio(stream, &buffer, 4096);
var now: u32 = link;
_ = acb.GetAudioStreamAttrs(stream, &[_]utility.TagItem{
    .{ .tag = ac.ACA_Link, .data = @intFromPtr(&now) },
    .{},
});
if (now != link) {
    link = now;
    acb.GetAudioStreamInfo(stream, &info); // the new song's rate, channels, names
}
```

A stream is used by one task at a time, but not only by the one that
opened it. A player opens the next song on its window's task - reading
its tags and cover, which can take a while from a card - and hands the
stream to the task that decodes, which goes on into it when this song
ends; the reading never holds up the sound.
Decoding an MP3 takes about a tenth of a core at 44.1 kHz in stereo. A
FLAC stream holds a block of samples for each channel, 32 KiB for the
usual 4096 in stereo; an Ogg Vorbis one its codebooks and tables, about
250 KiB. A FLAC frame whose CRC is wrong plays as silence; an Ogg page
whose CRC is wrong is passed over. The pages' CRCs are summed by
compression.library's `Crc32Ogg`, which audiocodec.library opens with
its other libraries (1.22): on a disk without compression.library 1.3
the library works all the same, and an Ogg file is ACERR_UNSUPPORTED.

### AAC and MP4

AAC comes in two wrappings. **ADTS** frames - an `.aac` file, and most
AAC stations - are read like an MP3's: the stream finds the first
header the next one agrees with (behind an ID3v2 tag, whose names it
reads), works the length out from the frames' bytes and the file's
size, and seeks near a frame by the same. **An MP4** - an `.m4a`, a
film - is a container, which `LIBS:media.library` reads: audiocodec
opens it on the stream's file, where the container begins, or on the
program's read function behind the bytes it read ahead - an MP4 whose
index (`moov`) lies after its sound can only be read from a file then,
and is refused with ACERR_UNSUPPORTED. Its first sound track is
decoded, or the one `ACA_MediaTrack` numbers. The track's edit says how
many frames the encoder put before the sound and how long it is, so the
length is exact, the priming is left out, and `SeekAudio` lands on the
very frame: the packet before it is decoded only to fill the overlap.
The tags - iTunes's items - the cover and the chapters come from
media.library and are the stream's like any others. `ACA_Container`,
asked of `GetAudioStreamAttrs` (1.22), says which kind of file the
sound is a track of - `MEDIA_MP4`, `MEDIA_MKV` for Matroska and WebM -
or `MEDIA_UNKNOWN` for sound in frames or pages of its own, so a
program can say AAC in an MP4 apart from ADTS, Opus in Matroska apart
from an Ogg file.

### Matroska

**A Matroska file** - an `.mka`, an `.mkv` film's sound - is a
container too, and opened the same way, by its first bytes (EBML's
header) whatever `ACA_Codec` says; `IdentifyAudio` calls it
ACODEC_UNKNOWN, as its first bytes say nothing of what it holds. Its
sound track - the one it marks to be played, or the one `ACA_MediaTrack`
numbers - may be AAC, MP3, FLAC, Vorbis, AC-3, E-AC-3, Opus or DTS, and
`info.codec` says which; MPEG audio of layer II is refused with
ACERR_UNSUPPORTED, as is a DTS track with no core. A read function reads it front to back, and it cannot
seek. Matroska keeps its times in milliseconds, so: the first packet
says where the sound begins and each after it begins where the one
before ends; the priming its `CodecDelay` gives is left out; the length
is the segment's less the priming, to the millisecond (a FLAC's
STREAMINFO is exact), and so is the file's (mkv.container 1.8); and
a seek lands within a millisecond of the frame - FFmpeg's Vorbis up to
three early, as its times run half a short block late. An MP3 in
Matroska has no Info frame, so its encoder's delay plays, as it does
for FFmpeg.

Only the LC core is decoded, mono or stereo: an HE-AAC stream (SBR, PS)
plays its core, at half the rate, which sounds dull but plays; Main,
SSR and LTP streams, frames of 960 and coupling channels are refused.
Noise a band is sent as (PNS) is drawn from the same generator as
FFmpeg's, so a file decodes to within a step of FFmpeg's samples - but
after a seek the noise is drawn anew: the same noise, not the same
samples, except back at frame 0. An AAC stream takes about 80 KiB of
tables and buffers beside the stream itself.

### AC-3 and E-AC-3

**AC-3** (Dolby Digital) and **E-AC-3** (Dolby Digital Plus) are a
film's sound: bare syncframes in an `.ac3` or `.eac3` file, read like
ADTS - the first header the next one agrees with, the length from the
frames' bytes, a seek to the frame by the same (AC-3's frames are all
one size, so it lands where it means to) - or a track of an MP4 or a
Matroska file. Any channels are mixed into two as FFmpeg mixes them:
the centre and surrounds at the levels the stream gives, the LFE left
out, each side's weights summing to one so a mix never clips; a mono
stream stays mono, dual mono plays one program on each side. The
stream's dynamic range words are applied, as FFmpeg does by default.
E-AC-3 plays its first program's 5.1 - the frames that add channels
past it (7.1, Atmos's core) and other programs are passed over - with
its spectral extension and its other tools; a stream at a reduced rate
or with enhanced coupling, which encoders hardly write, is silent. A
frame whose CRC is wrong plays as silence for its 32 ms. The samples
are within a step of FFmpeg's; the noise the stream asks for in bits it
codes with none (dither) comes from FFmpeg's generator, so after a seek
it is other noise and the samples differ by it, except back at frame 0.
A stream takes about 80 KiB.

### DTS

**DTS** (Coherent Acoustics, ETSI TS 102 114) is a film's sound: bare frames
in a `.dts` file - sixteen bits to a word or fourteen, either end first - or
a track of a Matroska file or an MP4. `dts.acodec` decodes the **core**, up
to 5.1 at up to 48 kHz. A DTS-HD track holds a core and more: its lossless
or high resolution data (XLL, XBR, X96) and its added channels (XCH, XXCH)
are passed over, so DTS-HD Master Audio plays as its core, at the core's
rate; a track with no core - DTS Express - is refused with ACERR_UNSUPPORTED.
Channels past two are mixed into two as AC-3's are: the centre and surrounds
at -3 dB, the LFE left out, each side's weights summing to one; the mix a
stream may carry for the purpose and its dynamic range are not read. The
samples are within a step of FFmpeg's. A bare file's length comes from the
frames read ahead and its size, and a seek lands by the same, a frame early;
in a container both come from its own numbers. A frame that will not decode -
its check words, DSYNC, not where they belong - is silence for its length. A
stream takes about 70 KiB, and 16 KiB more for the 14-bit and little-endian
forms. The module's tables make it large, so it is on the 64-bit machines'
disks alone.

### Opus

**Opus** is a station's, a call's and a WebM film's sound: in Ogg pages -
an `.opus` file, read like Ogg Vorbis - or a track of a Matroska file,
a WebM or an MP4. Its packets are SILK (speech), CELT (music) or both,
changing as the sound does, and always decode at 48 kHz whatever rate
the head says the sound was recorded at. The samples an encoder's start
gives before the sound (the head's pre-skip, in a container the track's
delay) are left out, the head's output gain is applied, and peaks past
full scale are bent below it rather than cut off, as libopus does. One
stream of one or two channels plays as it is; up to eight channels in
Vorbis's order (mapping family 1) - several streams in a packet - are
mixed into two as AC-3 is: the centre and surrounds at -3 dB, the LFE
left out, each side's weights summing to one. Ambisonics (families 2
and 3) and channels with no meaning given (255) are refused. The samples
are within a step of libopus's. An Ogg Opus file's length is exact, by
its last page, and so is a seek, by a search halving the file; decoding
starts 160 ms before the frame asked for, twice what RFC 7845 asks, so
the decoder has settled by it - a voice's long-term prediction can take
longer, and a steady hum differs a while after a seek. A packet that
will not decode is concealed for as long as it plays. A chained Ogg
Opus stream goes on from link to link as Vorbis does. A stream takes
about 120 KiB, and 60 KiB more for each stream a packet of more channels
holds - 370 KiB for 5.1.

A program that has a film open with media.library decodes its sound
with `ACA_Media`: the stream reads that track's packets itself while
another task reads the pictures' - media.library lets one task at a
time at the file - and the file stays the program's, open after
`CloseAudioStream`.

```zig
const mb: *sdk.interface.media.MediaBase = @ptrCast(sys.OpenLibrary(media.MEDIANAME, 1) orelse return);
const film = mb.OpenMedia(&[_]utility.TagItem{
    .{ .tag = media.MDA_Name, .data = @intFromPtr("SD0:Films/trip.mp4") },
    .{},
}, &err) orelse return;
var about: media.MediaInfo = .{};
mb.GetMediaInfo(film, &about); // about.video, about.audio: the tracks
const sound = acb.OpenAudioStream(&[_]utility.TagItem{
    .{ .tag = ac.ACA_Media, .data = @intFromPtr(film) },
    .{ .tag = ac.ACA_MediaTrack, .data = about.audio },
    .{},
}, &err) orelse return;
// this task decodes the sound; another reads the pictures:
var packet: media.MediaPacket = .{};
_ = mb.ReadMediaPacket(film, about.video, &packet); // packet.pts in us
```

media.library hands out each track's packets as they are coded - its
setup (`avcC`, `hvcC`, the AudioSpecificConfig) in `GetMediaTrack`, each
packet's bytes, whether a decoder can start at it, and when it is shown
and decoded in microseconds from the start of what the file presents,
below 0 for priming. `SeekMedia` moves a track to the key packet at or
before a time. Its tags, cover and chapters (Nero's list, or the text
track QuickTime marks them in) come with `GetMediaAttrs`, as
audiocodec's do.

### Tags, covers and chapters

`GetAudioStreamAttrs` gives the rest of what the tags say, each answer
where its tag points: the title, artist and album at full length, the
album's own artist, the composer, the genre (an ID3v1 number is named),
a comment, the year, the track and the album's count of them. An MP3's
ID3v2 tag is read whole, frame by frame, however large; an ID3v1 tag at
the end counts where it says nothing, and a WAV's INFO list says the
same. A FLAC's and an Ogg Vorbis stream's Vorbis comments say it too
(TITLE, ARTIST, ALBUM, ALBUMARTIST, COMPOSER, GENRE, DATE, TRACKNUMBER,
TRACKTOTAL, COMMENT). Texts are UTF-8, whatever the tag is written in:
ID3v2's Latin-1 and UTF-16 are converted, a character past U+FFFF from
its surrogate pair, and a byte-order mark, a zero-width space or joiner
and a variation selector are left out. An ID3v1 tag and a WAV's names,
which do not say what they are written in, are taken as UTF-8 when the
whole text is, else as Latin-1. A text too long is cut where a
character starts.

The picture the tags hold - a cover, the front one where there are
several - is kept only for a stream opened with `ACA_KeepPicture`, so a
program that does not show it does not read it. `ACA_Picture` then
answers the bytes of an image file - a JPEG or PNG - for
datatypes.library to read - an ID3v2 picture, a FLAC's PICTURE block,
or an Ogg stream's METADATA_BLOCK_PICTURE comment. The chapters a mix or
an audiobook is marked in (ID3v2 `CHAP` frames, or the `CHAPTER001` and
`CHAPTER001NAME` comments) come with `ACA_Chapters` and
`ACA_ChapterList`: where each starts and ends, in milliseconds, and its
title.

```zig
const stream = acb.OpenAudioStream(&[_]utility.TagItem{
    .{ .tag = ac.ACA_Name, .data = @intFromPtr("SD0:Music/song.mp3") },
    .{ .tag = ac.ACA_KeepPicture, .data = 1 },
    .{},
}, &err) orelse return;
var year: u32 = 0;
var cover: ?*const ac.AudioPicture = null;
var chapters: u32 = 0;
_ = acb.GetAudioStreamAttrs(stream, &[_]utility.TagItem{
    .{ .tag = ac.ACA_Year, .data = @intFromPtr(&year) },
    .{ .tag = ac.ACA_Picture, .data = @intFromPtr(&cover) },
    .{ .tag = ac.ACA_Chapters, .data = @intFromPtr(&chapters) },
    .{},
});
```

Everything handed out is the stream's, good until it is closed. In a
chain the texts and chapters say the link being decoded, written again
where they are as each begins; a link's picture stays until the link
after next.

A program that only wants a file heard - an alarm, a notification -
leaves all of this to datatypes.library: a sound file is a
`sound.datatype` object that plays itself on a process of its own
(the [datatypes guide](datatypes.md#sounds)).

`C:Play FILE` plays a file this way, with `VOLUME` and `START` (seconds
in), a chained file song after song; Ctrl-C stops it. It first says
what it plays: the names, the codec and the file it is a track of
(`ACA_Container`) - Ogg Opus, or Opus in a Matroska file -, the rate,
the channels, the bit rate and the length. A FILE that is an
`http://` or `https://` address is a station - MP3 or Ogg Vorbis, read
on a process of its own into a ring and decoded from it through
`ACA_ReadFunc`, a few seconds behind - and Play prints its name and each
title its metadata names as it changes (`sdk.http.icy`), or an Ogg
station's songs by their own tags; it ends when the station ends the
stream, or says why the connection was lost. `SYS:Programs/Player` does
it in a window, and is
what the desktop opens a `.mp3`, `.wav`, `.flac`, `.ogg`, `.m4a`,
`.aac`, `.ac3`, `.eac3`, `.dts` or `.mka` file with, and a list - `.m3u`,
`.m3u8`, `.pls` (the `MP3`, `WAV`, `FLAC`, `Ogg`, `M4A`, `AAC`, `AC3`,
`MKA`, `M3U` and `PLS` descriptors in `DEVS:DataTypes`) - with the
song's cover
and tags, the chapter of a mix that is playing, a playlist it saves as
M3U, and internet stations - MP3 or Ogg Vorbis over `http://` or
`https://`, read on a process of their own and decoded through
`ACA_ReadFunc`. Its Radio page keeps stations and finds more in
radio-browser.info's list; a station's picture is its cover, and the
song's while it plays when the station names one beside its title
(`StreamUrl`). An Ogg station's songs, and the songs of a chained Ogg
file, are shown one after another as each is heard, by the tags each
brings. `audiocodec.datatype` plays a chained file's first song. There
is one Player: a file opened while it runs plays in the one that is
open, and it starts again where it was left.

A program asks the Player that runs what it plays at its public port,
`Player`: it sends a `sdk.player.State` with `SafePutToPort`, and the
answer says whether the Player plays, pauses or is stopped, how far
into the song it is and how long the song is (0 for a station), and
the song's title and artist. A `State` that comes back unanswered came
from a Player that was ending. The dock's `player.docklet` asks twice a
second, taking each answer at its next look, so the dock never waits.
A `sdk.player.Key` sent the same way is a media key the Player carries
out as its window's own: `SYS:Commodities/MediaKeys`, which
S:Startup-Sequence starts, sends it play, pause, stop, previous, next,
rewind and fast forward from whatever window is active, and turns the
volume and mute of the output played through itself.

## Encoding: sound into AAC and Opus

audiocodec.library codes sound too (1.18): 16-bit samples in, packets
out, each as media.library's `WriteMediaPacket` takes it - so a program
that records, or converts a file, writes an `.m4a`, an `.opus` file
([below](#into-an-ogg-opus-file)) or a film's sound track with the two
libraries; videocodec.library's writer does the same for the sound of a
film it encodes (`WriteVideoSound`, [Video](video.md#with-sound)). The
kinds are AAC-LC, coded by `aac.acodec` (1.1) beside its decoder, in one
or two channels at any of AAC's rates from 7350 to 96000 Hz - a sound at
another rate converted to the nearest of them (1.4) - and Opus (1.20),
coded by `opus.acodec` (1.3; voice as SILK from 1.4; hybrid, a mode for
each packet and the analysis of the sound from 1.6) in one or two
channels at 48 kHz. Which kinds this machine can code is `ACA_Encoders`,
asked of `GetAudioStreamAttrs` with no stream; a module says in its tag
what it encodes, as it says what it decodes.

```zig
var err: i32 = 0;
const encoder = acb.OpenAudioEncoder(&[_]utility.TagItem{
    .{ .tag = ac.ACA_Codec, .data = ac.ACODEC_AAC },
    .{ .tag = ac.ACA_Rate, .data = 48000 },
    .{ .tag = ac.ACA_Channels, .data = 2 },
    .{ .tag = ac.ACA_BitRate, .data = 128000 }, // 0: the module's choice, 64000 a channel
    .{},
}, &err) orelse return;
defer acb.CloseAudioEncoder(encoder);
var info: ac.AudioEncoderInfo = .{};
acb.GetAudioEncoderInfo(encoder, &info);
// a media.MediaTrack of MCODEC_AAC from info: rate, channels, bitrate,
// max_packet, delay (the priming), config and config_size
var packet: media.MediaPacket = .{};
var at: u32 = 0;
while (at < frames) {
    const took = acb.EncodeAudio(encoder, samples + at * 2, frames - at);
    if (took < 0) break;
    at += @intCast(took);
    while (acb.ReceiveAudioPacket(encoder, &packet) == ac.ACERR_OK)
        _ = mb.WriteMediaPacket(writer, track, &packet);
}
_ = acb.EncodeAudio(encoder, null, 0); // the end
while (acb.ReceiveAudioPacket(encoder, &packet) == ac.ACERR_OK)
    _ = mb.WriteMediaPacket(writer, track, &packet);
```

`EncodeAudio` takes samples as `DecodeAudio` hands them out, until it
holds a packet's frames - AAC's 1024, Opus's 960 at its 20 ms;
`ReceiveAudioPacket` codes them and hands out the packet that is ready,
`ACERR_NEED_DATA` when it wants more and `ACERR_END` after the last.
The end - `EncodeAudio` with null - lets the last frames be coded,
filled up with silence. The packets begin with frames of priming - AAC's
1024, Opus's pre-skip of 312 - which the track's `delay` says and a
decoder makes and leaves out; given the track's `length` as well, an
MP4's edit holds the sound to the sample, and audiocodec.library's own
decoder gives back exactly the frames that went in. Each packet's times
are filled in, the priming's below 0, and the last one's `padding_ns`
says how much of it is the silence it was filled with - which a
Matroska file keeps.

### AAC

The encoder looks at what it codes. Each frame is windowed and
transformed as a decoder undoes it; a frame where an attack comes is
cut into eight short windows, as is one where the sound stops dead, so
the noise of its coding does not spread in front of the attack or
after the stop. A model of hearing says how much noise
each band of the spectrum hides - from the band's energy, how tonal it
is, what spreads onto it from the bands around it, and the threshold of
hearing, and held to more in the low bands, where a bass's or a voice's
few partials mask little - and the bands are quantised to let as much
of it through as the bits allow, the same margin under it in every
band. Each band of a
pair goes as left and right or as middle and side, whichever costs
less. The bit rate is an average: a frame takes more bits where it is
hard and fewer where it is easy, held by a reservoir of the bits the
decoder's buffer holds, and the bits a frame cannot use are padded, so
a file comes out at its bit rate. A packet holds at most 6144 bits a
channel, as every decoder's buffer takes.

A sound at a rate AAC has no tables for is coded at the nearest rate
it has - the higher of two as near, so 192 kHz at 96 and 12345 Hz at
12 kHz - converted to it on its way in by the library's resampler at
`ACRS_GOOD`, as Opus's is to 48 kHz ([Converting
rates](#converting-rates)); what the encoder says - its rate, the
priming, the packets' times - is at the rate it codes.

An encoder takes about 140 KiB; one core of a current desktop machine
codes stereo at 48 kHz about 150 times as fast as it plays. `C:test/AacEnc FROM TO
BITRATE` codes any file the library decodes into an MP4, or a Matroska
file by TO's name (`.mka`, `.mkv`) or `KIND`, and says how fast it went;
`CODEC OPUS` codes it into Opus.

### Opus

An Opus encoder is asked for with `ACODEC_OPUS`. It codes at 48 kHz,
which is the rate it is opened at when `ACA_Rate` is not given; a sound
at another rate is converted to it on its way in (audiocodec.library
1.21), by the library's resampler at `ACRS_GOOD` ([Converting
rates](#converting-rates)), which moves nothing in time: 44100 frames
handed in make 48000, and what the encoder says - the frames a packet
codes, the pre-skip, the packets' times - is at 48 kHz. How it codes
is asked with tags of its own, each with a default:

```zig
const encoder = acb.OpenAudioEncoder(&[_]utility.TagItem{
    .{ .tag = ac.ACA_Codec, .data = ac.ACODEC_OPUS },
    .{ .tag = ac.ACA_Channels, .data = 2 },
    .{ .tag = ac.ACA_BitRate, .data = 96000 }, // 0: 48000 a channel and 60 bits a packet
    .{ .tag = ac.ACA_FrameDuration, .data = 20000 }, // 2500, 5000, 10000, 20000, 40000, 60000 us
    .{ .tag = ac.ACA_RateControl, .data = ac.ACRATE_VBR }, // ACRATE_CVBR, ACRATE_CBR
    .{ .tag = ac.ACA_Complexity, .data = 9 }, // 0 to 10; -1 the module's, 9
    .{ .tag = ac.ACA_Application, .data = ac.ACAPP_AUDIO }, // ACAPP_VOICE, ACAPP_LOWDELAY
    .{ .tag = ac.ACA_Bandwidth, .data = 0 }, // the highest frequency coded, Hz; 0: as the rate allows
    .{},
}, &err) orelse return;
```

Each packet is coded in one of Opus's three modes, chosen afresh for
it (1.6). SILK, the speech mode, models how a voice is made, up to
wideband; CELT, the transform mode, codes what the ear hears of any
sound, up to fullband; hybrid codes a voice's wideband in SILK and the
band above it in CELT, both in one packet. Which one a packet gets
follows the rate and how likely the sound is speech: speech is SILK or
hybrid up to some 64 kbit/s (44 for two channels), music only below
some 10 - and everything between by the odds. The band follows the
rate too: narrowband (4 kHz) below some 9 kbit/s, wideband (8 kHz)
below 11 to 13.5, superwideband (12 kHz) below 12 to 14, fullband
(20 kHz) above, the more speech-like the higher; two channels become one
below 17 to 19 kbit/s. Each choice has a margin, so a rate near it
does not flip back and forth. From complexity 7 the encoder works out
the odds by listening (below); below 7,
`ACAPP_VOICE` counts the sound as speech and `ACAPP_AUDIO` as rather
not. A packet under 10 ms, and every packet of `ACAPP_LOWDELAY`, is
CELT, which alone codes so short a frame and looks so little ahead.
`ACA_Bandwidth` holds the band at or below a frequency - 8000 keeps
every packet at wideband or narrower - and the encoder chooses below
it as it would without; CELT has no mediumband, and codes 6 kHz as
wideband.

CELT, the transform mode: the sound is lifted in the
highs (pre-emphasis), cut into frames of 2.5 to 20 ms on windows that
overlap by 2.5 ms, and transformed; a frame where an attack comes is
coded as short blocks, two to eight, so its noise does not spread in
front of it. Each band's energy is coded first, coarsely - predicted
from the frame before and the band below, or from the band below alone,
whichever is cheaper -
then finer with the bits the band is given, and the bits left over
refine it further. The bits each band gets follow from the frame's size
by a rule the decoder knows; the encoder moves them with a boost where
a band stands out from its neighbours and a trim towards the lows or
the highs, and chooses how finely each band is resolved in time. Each
band's shape is a vector of pulses (PVQ), spread wider for noise than
for tones.
A pitched sound has its period filtered out before it is coded and put
back after it is decoded, so the bits go to what the pitch does not
say; a filter that makes the frame larger, or in stereo helps neither
channel clearly, is not used. A pure tone - a sine, a sweep - is
recognised as one: a whole number of its cycles is the period filtered,
it keeps its resolution in time, the band it is in is given more bits,
and a low one is not taken for an attack. Two channels are coded as
middle and side, as left and right where they have little in common, and above a band the rate decides as one
channel, each side at its own energy. Short blocks that come out silent
are filled with noise at their energy rather than left as holes.

The bit rate is an average. With `ACRATE_VBR` each frame takes the bits
its sound needs - more at an attack and where bands stand out, less
where two channels are much alike - and the average is held to the
rate;
`ACRATE_CVBR` holds a packet to twice the average, less what the
packets before it spent above it; `ACRATE_CBR` gives every packet the
same bytes. At low rates two channels are drawn together before they
become one. 40 and 60 ms packets are two or three 20 ms frames in one
packet, which saves a byte or two of each; at a constant rate the
packet is padded to its size. `ACAPP_VOICE` leaves out what is below
60 Hz - up to 100 Hz while SILK codes a high voice - and keeps the
narrower band and one channel up to higher rates;
`ACAPP_LOWDELAY` looks 2.5 ms ahead in place of 6.5, its pre-skip 120
frames. The complexity trades time for quality: from 1 attacks are
found, from 2 each band's resolution in time is chosen, from 3 its
spreading, from 4 the energies are coded both ways, from 5 the pitch is
searched for and filtered - a pure tone's at any complexity -, from 7
the sound is analysed first, from 8 the bands of
short blocks are measured in a long transform too and the stereo angle
is chosen by trying it.

SILK, the speech mode, models how a voice is made rather than what its
spectrum is. The sound is taken down to SILK's own rate - 8, 12 or
16 kHz - by a resampler of its own and cut into frames of 20 ms (10 in
packets of 10 ms) of 5 ms subframes. A detector of voice activity says
how much each frame is worth. The pitch is searched, coarsely at 4 kHz,
then finer, and its lag and how it moves across the subframes are
coded; the spectral envelope is a linear predictor of order 10 (16 at
wideband) found by Burg's method and coded as its line spectral
frequencies - a vector of a codebook and what each differs from it by -
the first half of a frame interpolated from the frame before where that
is cheaper. A voiced frame's period is predicted from the frame before
by five taps a subframe from a codebook. What is left, the excitation,
is quantised to pulses by a quantiser that shapes its noise under the
voice's spectrum and between its harmonics, and weighs the noise
against the bits it costs, following up to four sequences of choices at
once and keeping the best (delayed decision). The gains are coded a
subframe each; where a frame comes out over the bits it may have it is
coded again, up to six times, with the gains moved. A 40 or 60 ms
packet is one SILK frame of two or three 20 ms frames. In VBR each
frame takes the bits that reach an SNR set by its rate - fewer for
silence and noise between words - and a packet that goes over is made
up for over the next half second; `ACRATE_CVBR` codes as `ACRATE_VBR`
does, and `ACRATE_CBR` pads each packet to its size. SILK's redundant
copies of earlier frames, which serve a decoder that has lost packets,
are not coded. The complexity sets how finely the pitch is searched
(most finely from 8), the orders of the noise shaping (12 to 24) and of
the filter that whitens the voice for the pitch search (6 to 16), how
many codebook vectors are tried for the spectrum (2 to 16), and how
many sequences the quantiser follows: one at 0 and 1, two from 2, three
from 6, four from 8; from 4 the spectrum's halves are interpolated and
the noise is shaped on a frequency scale warped like the ear's.

Hybrid codes a voice at superwideband or fullband: SILK at 16 kHz
codes it up to 8 kHz, CELT its bands from 8 kHz up - the 17th on - in
the same range coder after SILK's part. SILK gets the share of the
packet's bits a table of rates gives it - most of them at the lowest
rates, half of what lies above 64 kbit/s a channel - a little more at a
constant rate and at superwideband, CELT the rest. CELT spends a little
more where SILK coded a voiced frame with a low offset and less where a
high one, codes no pitch filter of its own, and fades its highs in by
its share of the bits, so a hybrid packet that can afford little of
them sounds like a wideband one rather than a hissy one. Two channels
are mid and side in SILK and in CELT; their width follows the rate.

When the mode changes, the packet where it does carries a redundant
CELT frame of 5 ms besides its own, in a coder of its own after the
rest: the last packet before CELT ends in one, which the decoder fades
its last 2.5 ms into, and the first packet after CELT begins with one,
which gives its first 2.5 ms and fades into SILK's over the next. SILK
after CELT starts over from 10 ms of the sound before, faded in, so it
has a history; CELT after SILK starts over from 2.5 ms before, with no
prediction across frames in its first. SILK's rate steps one band at a
time - narrowband to mediumband to wideband and back - in a pause of the
speech, or after 5 s without one, each step carried across by a
redundant frame the same way; its low-pass filter opens over 256 of its
frames after a step up (5.12 s of 20 ms frames) and closes over 128
before a step down, so the band widens and narrows without a jump. A redundant frame is small - 24 to 29 bytes at
20 kbit/s - and CELT, starting over in it, may let a band's energy fall
by 18 dB or so in it: in a pause, what is left is heard as a soft tick
some 56 dB below full scale where the step falls. Two channels that
become one keep two for a packet, the side fading out.

From complexity 7 the encoder listens to the sound before it codes it
(1.6): the channels mixed into one and taken to 24 kHz, 20 ms at a
time through an FFT of two windows 10 ms apart, whose phases say how
tonal each bin is - a steady tone moves its phase by the same step
from window to window, noise does not. From 18 bands - their energies,
tonality, steadiness, how loud against their own floor - and the
cepstrum of the energies, a small network with a memory (a dense layer
and a gated recurrent one) gives the odds that the frame is music, and
that it holds sound at all rather than silence or noise. A packet asks
for the analysis of its own time. The odds of music, averaged over the
frames heard so far and weighed by how much sound each holds, choose
the mode; how far they would have to move to change it decides where
a change falls, at a quiet moment rather than in the middle of a note
or a word. The highest band that rises above the noise and is not
masked by those below it holds the band down where the sound has no
highs. In CELT the analysis gives more bits to a tonal sound and to a
voice whose pitch moves, fewer to a sound with little activity, and
boosts a band a louder one would otherwise drown in leak. A frame of
digital silence keeps what was heard before it. The analysis costs
some 27 KiB and a tenth of the time CELT takes.

The packets' setup is a `dOps` box - the channels, the pre-skip and the
rate - as an MP4 keeps it; media.library's Matroska writer makes the
file's OpusHead of it. ffmpeg decodes what it writes, packet for packet,
and its decoder's samples are within about a fiftieth of a 16-bit step
of the library's own, of SILK's within one step. An encoder takes about
270 KiB - 254 for its state, CELT's 86, SILK's 74 and the analysis's 27
among it, the rest for a packet's samples and the packet - and,
converting 44.1 kHz stereo, the resampler's 99 KiB besides. One core
of a current desktop machine codes music in stereo at 48 kHz some 170
to 230 times as fast as it plays, and one channel of speech in SILK or
hybrid some 250 to 290 times as fast at complexity 5 and 140 to 150
times at 10. `C:test/AacEnc FROM TO BITRATE CODEC OPUS` codes any file
the library decodes into Opus, in an MP4 or a Matroska file.

### Into an Ogg Opus file

media.library writes an `.opus` file of the packets (1.15): `MDA_Kind`
`MEDIA_OGG` - the module `ogg.container` - and one track of
`MCODEC_OPUS`, the encoder's `dOps` as its setup. Its first page holds
the stream's head (OpusHead) made of the setup - the channels, the
pre-skip, the rate the sound came at, the channel mapping - and its
second the tags (OpusTags): who wrote it, "PowerOS media.library", and
the file's tags as `TITLE`, `ARTIST`, `ALBUM`, `ALBUMARTIST`,
`COMPOSER`, `GENRE`, `DESCRIPTION`, `DATE`, `TRACKNUMBER` and
`TRACKTOTAL`. The packets follow, each cut into Ogg's segments of 255
bytes, a page ending where its 255 segments are full or it holds a
second of sound; a packet too long for the page goes on on the next.
Each page says the 48 kHz frames decoded once its last packet is -
the pre-skip counted in - and carries its CRC, summed by
compression.library's `Crc32Ogg`: without compression.library 1.3 on
the disk an Ogg file is not written (MERR_UNSUPPORTED). The stream's
number is made new for each file. The last page ends the stream and says where
the sound ends: its packet's padding (`padding_ns`) left out, so a
reader trims the silence it was filled with. A track's `length`, given,
holds the end to it.

```zig
const writer = mb.OpenMediaWriter(&[_]utility.TagItem{
    .{ .tag = media.MDA_Name, .data = @intFromPtr("RAM:song.opus") },
    .{ .tag = media.MDA_Kind, .data = media.MEDIA_OGG },
    .{ .tag = media.MDA_Title, .data = @intFromPtr("Song") },
    .{},
}, &err) orelse return;
// one track of MCODEC_OPUS from the encoder's info, as above
```

audiocodec.library reads it back to the frame: as many as went in,
from the first. ffmpeg and libopus play it too. `C:Convert FROM
RAM:song.opus` makes one of any sound ([From the shell](#from-the-shell)).

## Converting rates

A resampler (audiocodec.library 1.20) takes frames at one rate and
makes them at another - 44.1 kHz music for an encoder that codes at 48,
a microphone's 48 kHz for one that codes speech at 16 - any rate from
1000 to 768000 Hz into any other, 1 to 8 channels, in 16-bit, 32-bit or
float samples, the form in and the form out each its own. The mixer and
the recording unit draw a line between two frames, which is fine to
listen to but lets what lies above the lower rate's half fold back into
the sound, where an encoder spends bits on it; the resampler filters it
out first. An encoder that codes at a rate of its own - Opus at 48 kHz -
has one put in front of it by `OpenAudioEncoder` (1.21): a program
hands it the sound at the rate it has.

```zig
var err: i32 = 0;
const resampler = acb.OpenResampler(&[_]utility.TagItem{
    .{ .tag = ac.ACA_Rate, .data = 44100 },
    .{ .tag = ac.ACA_ToRate, .data = 48000 },
    .{ .tag = ac.ACA_Channels, .data = 2 },
    // ACA_Form, ACA_ToForm: ACFORM_S16 unless given; ACA_Quality: ACRS_GOOD
    .{},
}, &err) orelse return;
defer acb.CloseResampler(resampler);
var out: [2 * 4096]i16 = undefined;
var at: u32 = 0;
while (at < count) {
    var frames: u32 = count - at; // in: how many; out: how many were taken
    const made = acb.Resample(resampler, &samples[at * 2], &frames, &out, out.len / 2);
    at += frames;
    use(out[0 .. made * 2]);
}
while (true) { // the end: the last frames, weighed against silence after them
    var frames: u32 = 0;
    const made = acb.Resample(resampler, null, &frames, &out, out.len / 2);
    if (made == 0) break;
    use(out[0 .. made * 2]);
}
```

Each frame out is made by a low-pass filter over the frames in around
its moment - a sinc under a Kaiser window, its weights computed when the
resampler is opened - and the filter is as long before the moment as
after it, so nothing moves in time: frame 0 out is frame 0 in, `rate`
frames in make `to_rate` out (rounded up), and an encoder adds nothing
to its priming for the conversion. What it does hold back is its
latency (`GetResamplerInfo`): a frame out is made once the frames after
its moment that it weighs have come, so the frames out lag behind the
frames in by half the filter - 72 frames, 1.6 ms, at 44.1 into 48 kHz.
The end lets those last frames out; after it the resampler starts a new
sound. The frames out are the same to the bit however the sound is
handed in, a frame a call or all of it at once.

The quality (`ACA_Quality`) says how flat the passband is, as a share of
the lower rate's half, and how far down everything is from that half on
- so that going down nothing folds back into the band, and going up no
image of the sound is left above it:

| Quality | Flat to | Within | From the half on | 44.1 into 48 kHz, stereo |
|---|---|---|---|---|
| `ACRS_FAST` | 0.80 | 0.003 dB | 70 dB down | 0.85 ms a second, 20 KiB |
| `ACRS_GOOD` | 0.90 | 0.0001 dB | 100 dB down | 1.07 ms a second, 99 KiB |
| `ACRS_BEST` | 0.95 | 0.0001 dB | 120 dB down | 2.01 ms a second, 220 KiB |

The times are one core of a Ryzen 9 9950X; at `ACRS_GOOD` a full-scale
tone between 22050 and 24000 Hz, in floats, taken from 48 kHz down to
44.1 comes out in 16 bits as silence, and a sweep taken from 44.1 to
48 kHz is the same sweep at 48 kHz to within -123 dB. A tone in 16 bits
brings the noise of its own rounding, spread over the whole band, and
what of it lies in the passband is kept.

## Keeping a picture in step

A program that shows the sound - a level meter, a wave, a spectrum -
shows what is heard, not what it last decoded: by then, a buffer or two
is queued behind what plays. `AUDIOCMD_QUERY` with `std.data` null
answers only the stream's `position`, which is cheap enough to ask for
every picture. The frame being heard is that position less the output's
`latency`, which is in the output's frames and so is scaled by the
stream's rate over the output's:

```zig
io.std.req.command = audio.AUDIOCMD_QUERY;
io.std.data = null;
_ = sys.DoIO(&io.std.req);
const heard = io.position -% info.latency * stream_rate / info.rate;
```

Each frame written is counted from the same start, so a program keeps
what it wrote in a ring indexed by that count and reads the picture's
samples at `heard`. The request asked with is best kept on a reply port
of its own: a `DoIO` that has to wait takes its port's signal, which
would otherwise tell the program that one of its writes came back.

## Outputs and ways in: rta.library

The device plays through an **output** of rta.library, the ROM's list of
the machine's sound outputs and ways in, and the drivers behind them. A driver makes
its outputs - sinks - at its own cold start, one for each part it can
drive: from the parts the board's system list names
(expansion.library's `FindBoardPart`), or, for a part on a bus that says
what is on it, from the bus - `hda` finds its controllers on PCI by their
class and reads each codec for the ways out and in it has. audio.device takes the first sink on the list when it
is first opened and starts it; it reads only the sink's mode - its rate,
whether one side or two is heard, which half of a frame is which - and
its ring of buffers. No name of a part or a chip is in the device.

| Driver | Kind | What it makes |
|---|---|---|
| `i2s` | line | a line on the chip's I2S controller, for a part fed over I2S: a DMA ring each way, an interrupt each, its pads, the buffers it played again and those it lost; clocked for the rate of the mode its sink or source starts in |
| `es8311` | sink, source | the ES8311 codec, set up over i2c.device, on a line of its own; its amplifier's enable pad; where the board wires its data out, its microphone input as a source on the same line |
| `i2samp` | sink | an amplifier that takes I2S itself - the CrowPanel's pair, one part with two sides - on a line of its own |
| `hdmi` | sink | the VisionFive 2's HDMI port: the JH7110's I2STX0 into the HDMI transmitter, a line inside the chip that the sink drives itself, fed by a channel of the DesignWare DMA controller that dma.resource hands out; 48000 Hz stereo, once the display is up - the transmitter's side of the sound is asked of the display's board (rtg.library's `SetBoardAudio`). On the Compute Modules 5 and 4 it is the first HDMI port's: IEC 958 subframes into the HDMI controller's MAI, fed by one of the chip's 40-bit DMA channels, 48000 Hz stereo; the controller's side - the MAI set up for the stream, the audio packets and their infoframe, N and CTS - asked of the display's board the same way, which on the Compute Module 4 measures the pixel clock the firmware set from the frames it counts |
| `hda` | sink, source | a machine's high definition audio controllers, found on PCI by their class: each codec read for its converters, its pins and what is between them, a source for every way in (Recording, below), and a sink for every pin that leaves the chip - named and ordered by what the pin is for, so the speakers come before a jack and a jack before a display link; a jack that can tell whether anything is plugged into it is asked as its sink is made, and one with nothing in it comes after the display links. The stream is the controller's own ring of buffers with an interrupt at the end of each; the volume is the output's own amplifier, as far as its steps reach. A display link is asked what is at the far end of it - the monitor's name, the channels and rates it takes - and told what is coming: its converter switched on as a digital one, which passes nothing until it is, which channel each of the link's slots carries, and the packet a link carries that in. The codec in front of an AMD display engine is asked and told the same through that vendor's own verbs - what the display engine was told of the monitor read a field at a time (its speakers, its uncompressed sound, its name), every slot that carries a channel switched on, one at a time on the codecs that take them so, and the speakers the packet names - and the engine builds the packet itself. A socket with nothing in it says there is no output, so the machine plays through the next one instead. A display link is listed only while something is at its far end: the driver looks at every link every two seconds, takes a link's sink off once nothing is there - a program playing through it is stopped - and makes it again, under the same name, when a monitor comes back. What such a pin answers is not the codec's to say but the display engine's: on a machine running on the picture its firmware lit, nothing has switched that link's audio side on, and the pin rightly answers that there is nothing at the far end. The display driver is what switches it on - `rtg_driver/amdboard/sound.zig` does it each time a board is put in a mode, telling the engine what the monitor's EDID says it plays, on the endpoint of its link's own number where no other board's link carries that one, so that each of the display's monitors is a sink of its own |
| `null` | sink, source | a stream into nothing, kept in time by timer.device's E-clock: the emulators' output, at the bottom of the list; and a source that hears what it played, two buffers late |
| `file` | sink | a WAV file, written in time as a speaker would play it; none until a program makes one (below) |
| `uac` | sink, source | a USB speaker, headset, microphone or sound adapter of the audio class - a sink for each way out, a source for each way in, a webcam's microphone among them - made as it is plugged in and deleted as it goes (`DEVS:usb/uac.device`) |
| `btaudio` | sink | a Bluetooth headphone or speaker, made as its stream opens and deleted as it closes (`DEVS:bluetooth/btaudio.device`) |

A sink for a part on I2S is made over a line (`RTAA_Transport`): the
sink's driver brings its part up and starts the line, and the line runs
the buffers. Sinks are on the list by priority (`RTAA_Priority`), so a
real output always comes before `null`.

A sink's modes are its driver's: each a rate, the bits a sample its part
takes, how many sides are heard and which half of a frame is which.
`NextSinkMode` walks them, `FindSinkMode` finds one by rate and sides,
and `SetSinkMode` picks the one a stopped sink starts in. Whatever the
mode, the buffers a sink runs on are 16-bit stereo: a part that takes
more bits widens them in its driver.

```zig
const rta = sdk.rta;

const rb: *sdk.interface.rta.RtaBase = @ptrCast(sys.OpenLibrary(rta.RTANAME, rta.RTA_VERSION) orelse return);
defer sys.CloseLibrary(@ptrCast(@alignCast(rb)));
var sink = rb.NextSink(null);
while (sink) |each| : (sink = rb.NextSink(each)) {
    const mode = rb.SinkMode(each).?;
    // each.node.name, mode.rate, mode.channels, each.buffer_frames * each.buffers
}
```

A driver of a new part follows the same shape: it opens rta.library at
cold start (after 33), hands in an `RtaDriver` of the sink kind with
`AddRtaDriver`, and calls `CreateSinkTagList` for each part it finds; the
library allocates the sink and its driver's instance beside it, and calls
the driver's `create_sink` to fill in its modes, its ops and its ring.
The calls are in [rta's autodoc](../autodocs/rta.md); the types in
`sdk/libs/rta/`.

A sink deleted while it plays is taken off the list at once and marked
`AUDIOSF_GONE`, and the task playing through it is signalled with the
mask it started it with; it is freed when that task stops it. A driver
whose part goes - a USB speaker pulled out - deletes its sink and waits
for its `destroy`. A source goes the same way (since rta.library 1.6):
deleted while something records from it, it is taken off the list at
once and marked `AUDIOSRCF_GONE`, the task recording from it is
signalled with the mask it started it with, and it is freed when that
task stops it - a USB microphone pulled out mid-recording.

### Into a file

The `file` driver makes a sink that plays into a WAV file
(`sdk/libs/rta/filesink.zig`): `FILEA_Name` the file, 16-bit stereo at
48 or 44.1 kHz, in time, as a real output would. Each start writes the
file anew, from the first buffer that is not silent; a stop fills in the
header's lengths. A program makes one, has the device play through it,
and goes back:

```zig
const tags = [_]utility.TagItem{
    .{ .tag = rta.filesink.FILEA_Name, .data = @intFromPtr(@as([*:0]const u8, "RAM:out.wav")) },
    .{ .tag = rta.tags.RTAA_Priority, .data = @bitCast(@as(isize, -120)) },
    .{},
};
const sink = rb.CreateSinkTagList(rta.filesink.FILE_DRIVER_NAME, &tags) orelse return;
io.std.req.command = audio.AUDIOCMD_SETOUTPUT;
io.output = sink.id;
_ = sys.DoIO(&io.std.req);
// ... play ...
io.output = before; // what AUDIOCMD_GETOUTPUT said
_ = sys.DoIO(&io.std.req); // the file closed as its sink stops
rb.DeleteSink(sink);
```

A low priority keeps it from ever being the default. The file is
written by a process of the sink's own, so the task that plays never
waits on a disk; a buffer the disk is too slow for is lost, and the
count is in the console's log as the file is closed.

### USB speakers, headsets and microphones

`DEVS:usb/uac.device` drives the USB audio class: a streaming interface
with an isochronous OUT endpoint, linear PCM, one or two channels of 16,
24 or 32 bits, at 48 kHz. Each is a sink named as the device names its
product, at the bottom of the board's own outputs. Started, its
interface is put in its setting and its rate set where the endpoint has
the control; then three buffers of ten milliseconds go round as
isochronous transfers. The frames the endpoint went without before a
buffer - the ring ran dry - count in `underruns` in whole buffers, the
rest carried to the next gap: the time the speaker played nothing, as
an output's buffers played again are counted. A packet the controller
could not send took its own buffer's time and counts nothing. It needs
a controller with isochronous transfers -
xhci.device - and declines a device on any other.

Its volume is the feature unit's: `AUDIOCTRL_VOLUME` sets every channel
with a volume, in 1/256 dB within the range the unit gives, mutes it for
none at all, and leaves the mix only what that range does not reach - a
volume above the unit's most, or below its least. A unit without a
volume control is set to 0 dB and takes none; the mix carries it all.
A device on its own clock - an asynchronous endpoint with a feedback
endpoint - has the rate it tells measured while it plays: at the stop
the debug output has its average and how far it is from 48 kHz, in
parts a million. The stream is not paced by it.

A streaming interface with an isochronous IN endpoint of the same PCM is
a **way in**: a headset's microphone beside its speaker, a webcam's, one
on its own. Each is a source named as the device names its product, at
priority 35 - before the board's own ways in and a machine's microphones
and line in (30 and below), so the microphone plugged in is the one
recorded from. Its modes are the rates it offers - each
one its settings list, or of a range the usual rates within it, from 8
to 96 kHz - 48 kHz first and the default, then the others from the
highest down; it runs at the rate it is started in, and the device
converts from that. Started, the interface is put in that mode's
setting, its rate set where the endpoint has the control, its feature
unit unmuted and set to 0 dB within the unit's range, and four
isochronous transfers of ten milliseconds go round. A device's packets
are taken as they come - an asynchronous one sends a frame more or less
now and then, a rate of no whole frames a millisecond 44 and 45 at a
time - and only whole frames of them, each sample's top 16 bits, into
the source's ring of four buffers of 480 frames. A packet the controller
lost is a packet's frames of silence, and the frames the endpoint went
without before a transfer as many again, so the recording keeps its
time; each such transfer counts in `overruns`. An endpoint that sends
more often than every millisecond is not taken. Pulled out while it
records, its source is deleted, and the reads waiting come back
`AUDIOERR_NOINPUT` with what they hold.

### Bluetooth headphones and speakers

`DEVS:bluetooth/btaudio.device` makes a headphone or a speaker bonded
over BR/EDR a sink while its stream is open: from a moment after the
device connects until it goes, is switched off or is out of reach. The
sink is named as the bond names the device and comes at priority -20,
after the board's own outputs and the USB ones, above `null`: the sound
goes to it once it is picked (`Audio OUTPUT`) or preferred (`Audio
PREFER`), and a preferred one takes the sound over each time the device
comes back. Its one mode is 48000 Hz stereo, its buffers 512 frames.
They come due on timer.device's E-clock; a buffer the task playing
through it was late for is handed out as soon as it is asked for, 16 at
the most, so that the sound stays whole, and only older ones count in
`underruns`. The driver sends the sound as SBC, starting the stream
once something other than silence plays and suspending it after five
seconds of silence (the [Bluetooth guide](bluetooth.md#headphones-and-speakers-as-outputs)).
A device that takes an absolute volume has the volume set on it, the
sound leaving at full scale, and a volume changed on the device becomes
the output's volume; any other has the volume in the mix. Its buttons -
play, pause, next, the volume - are media keys, which
`SYS:Commodities/MediaKeys` takes.

A **source** is a way in, on a list of its own: a driver of the source
kind makes them with `CreateSourceTagList`, `NextSource` walks them,
`NextSourceMode` their modes. `StartSource` starts one in a mode - its
default for none - for a task and a signal, which is raised each time a
buffer has been filled; `SourceBuffer` hands out the one filled last,
and a buffer filled before the one before it was taken is counted in the
source's `overruns`. Its buffers are 16-bit stereo, as a sink's; a part
that hears one side (`AUDIOSIDES_MONO`) has it in the first half of each
frame. A source's number is worked out as a sink's, so a codec's way in
and its way out have the same one.

A part that can tell what is plugged into it moves its source as a plug
goes in and comes out (since rta.library 1.7): `SetSourcePri` gives the
source another priority, and with it its place on the list - before the
sources of a lower one, after those of the same - and answers the one
it had; `SetSourcePlugged` says whether anything is in the jack,
`AUDIOSRCF_UNPLUGGED` set when nothing is. A source with nothing plugged
in can still be started, and records silence. Neither tells a task that
records from the source: it goes on recording from it until it stops
it, and the first source on the list is the one the next recording
takes.

A line carries both ways at once - `StartAudioTransportInput` and
`AudioTransportInput` beside the output's calls - at one rate: the way
started second has to be started at the rate the first runs at, or is
refused `RTAERR_BAD_MODE`. A line with no data-in pad has no way in
(`RTAERR_NO_INPUT`).

## Recording

Unit 1 records: what the first way in on rta.library's list hears - a
USB microphone while one is plugged in, the ES8311's microphone input, a
machine's microphone or line in on its high definition audio codec, or
in QEMU the null source, which hears what was played. One program
records at a time; a second open is refused
`AUDIOERR_NOSTREAM`, and on a board with no way in the open fails
`AUDIOERR_NOINPUT`. The request at OpenDevice says what the program
wants, as for a stream: the form, the channels, the rate - the device
converts from the rate the way in runs at, the line between two heard
frames to 32768ths, as the mixer does - and the volume, a gain on what
is heard.

```zig
var rec: audio.IOAudio = .{ .format = audio.AUDIO_S16, .channels = 1, .rate = 48_000 };
rec.std.req.message.reply_port = port;
rec.std.req.message.length = @sizeOf(audio.IOAudio);
if (sys.OpenDevice(audio.AUDIONAME, audio.AUDIO_UNIT_RECORD, &rec.std.req, 0) != 0) return;
defer sys.CloseDevice(&rec.std.req);

var samples: [4800]i16 = undefined; // a tenth of a second
rec.std.req.command = sdk.exec.CMD_READ;
rec.std.data = &samples;
rec.std.length = @sizeOf(@TypeOf(samples));
_ = sys.DoIO(&rec.std.req); // back when it is full
```

`CMD_READ` fills `std.length` bytes, whole frames, and is replied when
they are, `std.actual` the bytes recorded. The way in starts with the
first read and stops at the close. Reads queue and follow each other
without a gap, so a program that records for longer keeps two or three
out and sends each again as it comes back; what is heard while none
waits is lost, and the query counts it in `overruns` once a read comes
after it. `CMD_STOP` and `CMD_START` hold the recording and go on -
nothing heard meanwhile is recorded - `CMD_FLUSH` and `AbortIO` give the
reads back `IOERR_ABORTED` with the bytes each holds, and
`AUDIOCMD_SETPARAMS` changes the rate and the volume at once and the
form for the reads sent after it. The query's `position` is the frames
recorded since the open. A way in that goes while it records - a USB
microphone pulled out - answers the reads waiting `AUDIOERR_NOINPUT`,
each with the bytes it holds (since audio.device 2.19); a read after
them starts the next way in on the list, if there is one.

A way in of the output's own part - the two halves of one codec, on one
line - runs at the rate the output runs at, and while it records, the
output is only started again in a mode at that rate; recording at
another rate is converted. A part with one microphone is recorded on
both channels of a two-channel recording, and two sides into one channel
are their middle.

The CrowPanel's two PDM microphones are not a way in yet: the board's
system list names no pads for them.

### A machine's microphone and line in

`hda` makes a source of every pin its codec has wired as a way in - a
microphone, a line in, an aux input - that an input converter reaches;
a pin the machine's firmware says nothing is wired to is not one, and
the start's log says so (`rta-hda: pin 25 can take sound in, but is not
wired as a way in`). Each is named for what it is and where -
`Mic`, `Front mic`, `Rear mic`, `Internal mic`, `Line in`, `Front line
in`, `Aux in`, a second of a name numbered - and the list puts them in
the order a machine is recorded from: a microphone plugged into a jack
at priority 30, one built into the machine at 25, a line in at 20, an
aux input at 15. A USB microphone comes before them all, at 35
(`uac`, above): one plugged in is one chosen, and is recorded from. A
jack that can tell whether anything is in it is asked as its source is
made: an empty one drops 40, below the ways in that are there and above
`null`. The driver's watch looks at every such jack every two seconds,
with the display links: a plug put in moves its source back up, one
pulled out moves it 40 down, and the log says so (`rta-hda: Mic:
something plugged in, now at priority 30`) - so a headset plugged in
after the start is the microphone the next recording takes, before the
one built into the machine, and pulled out, the built-in one is again.
A recording already running goes on from the source it started on -
audio.device takes the first source on the list as the recording's
first read starts it, and keeps it until the recording is closed - and
a jack pulled out under it records silence. As a recording starts, the
jack is asked again and the log says what it answered.

The way to the converter is the shortest the codec has, through its
selectors and mixers, so that a mixer that also carries what the
machine plays is not recorded through; a mixer on the way lets the pin
through and nothing else. The pin takes sound in with a microphone's
bias - four fifths of the supply where it has it, else half or all of
it; a line in has none - and the first amplifier from the pin that only
raises, on the pin or on the selector behind it, boosts a microphone by
20 dB, as near as its steps come without passing it; every other
amplifier on the way is at no change. What the program records at is
its own volume, on top: a source has no control of its own.

A source records on an input stream of the controller with a tag of its
own, beside the outputs, which play on: 16-bit stereo, at any rate its
converter takes, 48000 Hz first. Its ring is eight buffers of 256
frames, and the one handed on is a buffer behind the controller, so a
recording is about 11 ms later than what was heard. Where two ways in
share a converter, one records at a time and the other's start is
refused; where a machine has two converters, two of its ways in record
at once.
### The mix read back

Unit 2 (`AUDIO_UNIT_MIX`) reads what the device plays: every stream and
every trigger mixed, the master volume and the equalizer over them, as
the output played through is handed it - for a screen recorder, a level
meter, a program that records what another plays. Each open is a reader
of its own, up to four at once (`AUDIO_MAX_MIX_READERS`; the next is
refused `AUDIOERR_NOSTREAM`), and reads it exactly as unit 1 records:
the request at OpenDevice gives the form, the channels, the rate and the
volume; `CMD_READ` fills a buffer, whole frames, and the reads queue
without a gap; `CMD_STOP`, `CMD_START`, `CMD_FLUSH`, `CMD_RESET`,
`AUDIOCMD_SETPARAMS`, `AbortIO` and the query's `position` are as they
are there.

```zig
var mix: audio.IOAudio = .{ .format = audio.AUDIO_S16, .channels = 2, .rate = 48_000 };
mix.std.req.message.reply_port = port;
mix.std.req.message.length = @sizeOf(audio.IOAudio);
if (sys.OpenDevice(audio.AUDIONAME, audio.AUDIO_UNIT_MIX, &mix.std.req, 0) != 0) return;
defer sys.CloseDevice(&mix.std.req);
```

A reader is handed each buffer the moment it is mixed, before the
output plays it, and converted from the rate the output runs at to its
own, the line between two mixed frames as unit 1 follows a way in. What
it gets:

- **Frames by the clock.** While nothing plays, the output still plays
  its buffers, and the reader gets them: silence, at its rate. While
  there is no output at all - the last one unplugged, a machine whose
  only output is a USB speaker not yet there - a clock stands in for
  one: timer.device's E-clock, a buffer of 512 frames at the rate the
  last output ran at, each handed to the readers as silence when its
  time has ended. A buffer the output plays again because the device
  came late with the next - an underrun, a stutter in the room - is
  silence to the reader. So a recording neither stops nor bunches up
  when the sound does, and its length is the time it took. Its frames
  run on the clock of what plays them - an output on a clock of its own, a USB
  speaker's, a few parts in a million off the system's - and at a change
  of output the buffers the old one had been handed but not yet played
  are in the recording, tens of milliseconds at most.
- **The output followed.** A change of output - chosen, preferred, one
  unplugged, a display's link that comes - goes on where the mix was,
  stepped for the new output's rate from its first buffer; the reader
  sees no seam.
- **The master volume.** The mix is read at the master volume of the
  output played through, whichever turns it down: an output with a
  volume of its own - a USB speaker's feature unit, an HDA codec's
  amplifier, a Bluetooth headphone's absolute volume - is handed the mix
  louder and turns it down itself, and the reader gets it turned down
  the same way, so a recording is as loud on every output. The reader's
  own `volume` is a gain over that.
- **The sound off is not.** An output whose sound is off
  (`AUDIOCMD_MUTE`) plays nothing, and the reader gets the mix as if it
  were on: the sound off is for the room, the recording is of what the
  machine plays.
- **One side as heard.** An output that plays one side - one speaker, a
  codec with one output - is read as its one side, the same on both
  channels of a two-channel reader.

What a reader loses while none of its reads waits is lost to it alone,
and the query on its own request counts it, a buffer of the output's at
a time, in `AudioInfo.mix_overruns` once a read comes after it. The mix
never waits on a reader: a slow one loses buffers, the sound is not
held up.

**Flat** (since audio.device 2.21): a reader opened with `AUDIOF_FLAT`
in OpenDevice's flags reads the mix as the programs made it - the
streams and triggers summed at their own volumes and pans - before the
master volume, the equalizer and an output's own volume: a recording
of what was played, however the machine was set to play it, the same
on the quiet headphones as on the loud speaker. Its two channels are
the left side and the right, whatever the output plays - one speaker,
the sides the other way round -; a sum past what a 16-bit sample holds
is cut, not wrapped; its own `volume` is a gain on that sum alone. It
keeps the clock as a reader as played does - the output's buffers, the
stand-in's, silence while nothing plays, the sound off or on - and the
two may read at once. The choice is made at the open; a program that
changes it opens again.

```zig
if (sys.OpenDevice(audio.AUDIONAME, audio.AUDIO_UNIT_MIX, &mix.std.req, audio.AUDIOF_FLAT) != 0) return;
```

## From the shell

`C:Convert FROM TO` codes any sound audiocodec.library decodes - a
song, a recording, a film's sound - into AAC or Opus: into an MP4 by a
TO ending in `.m4a`, a Matroska file by `.mka`, an Ogg Opus file by
`.opus`, or as `KIND` says (`M4A`, `MKA`, `OGG`); a WebM is a film's
and takes no sound alone. An Ogg file's sound is Opus, an MP4's and a
Matroska file's AAC unless `SOUND OPUS` asks;
`RATE` is the bit rate in kbit/s, the encoder's choice without, and
the source's tags go with it. It says how far it is, how many times as
fast as the sound plays, and at the end what it wrote
([Video](video.md#from-the-shell) for films).

```
Convert Music:song.flac RAM:song.opus RATE 128
Convert Music:song.mp3 RAM:song.m4a
Convert Music:song.mp3 RAM:song.mka SOUND OPUS
```

`C:Audio` shows and sets the outputs:

```
Audio                         the output played through, its rate,
                              volume and equalizer; the preferred one;
                              the streams
Audio LIST                    every output: name, number, sides, rates,
                              volume, which are muted, which plays and
                              which is preferred
Audio OUTPUT es8311           play through that one from now on
Audio PREFER ECD5FB99         prefer that one, there or not (NONE: none)
Audio VOLUME 60               the one played through at 60%, its
                              sound on
Audio MUTE                    its sound off, its volume kept; UNMUTE
                              on again
Audio EQ Techno               its equalizer: a preset, any case
Audio EQ 4,3,0,0,0,0,0,2,3,0  or ten bands of dB, 31 Hz to 16 kHz
Audio OUTPUT es8311 VOLUME 80 SAVE
                              and kept in ENV: and ENVARC:audio.prefs
```

An output is named by its name, any case, or by its number as `LIST`
shows it; given anything to do, `Audio` prints nothing unless something
goes wrong, so S:User-Startup can set the sound up.

`C:test/AudioTest` says what the board has and plays a note:

```
C:test/AudioTest              440 Hz for two seconds
C:test/AudioTest HZ 220 SECONDS 5 PAN -100
C:test/AudioTest CHORD        a major chord, three streams at once
C:test/AudioTest BENCH 16     sixteen streams for ten seconds, then the
                              gaps and the device task's share of a core
C:test/AudioTest OUTPUTS      every output: name, number, sides, rates
C:test/AudioTest OUTPUT Headphones
                              play through that one from now on
C:test/AudioTest TRIGGER 10   ten clicks as fast as they can be sent,
                              then what became of each, and the gaps
C:test/AudioTest TOFILE RAM:note.wav
                              the note into a WAV file (a file sink)
```

In Espressif's QEMU the output is `null`: the sound is mixed as on a
board, buffer for buffer at 48 kHz, and goes nowhere, so a program that
plays runs as it would on a board, and `C:test/AudioTest BENCH`
measures the mix; the ESP32s' USB controller carries no isochronous
transfers, so uac.device takes no USB speaker on them. Every step of QEMU's virt machines plugs in QEMU's USB speaker
(`-device usb-audio` on the xHCI controller), which uac.device plays
through - a speaker only: QEMU has no USB microphone to record from - and their system disks' audio.prefs prefers it, so what plays
is heard on the host: through the first of QEMU's audio backends it
has, or the one `-Daudio` names - `pa`, `pipewire`, `alsa`, `sdl`, or
`-Daudio=wav,path=out.wav,out.frequency=48000,out.channels=2,out.format=s16`,
which puts what it was sent in a WAV file on the host, sample for
sample (QEMU 11.1.2). A QEMU with no backend but `none` plays into
nothing; some hosts package the backends apart (`qemu-audio-pa`,
`qemu-audio-pipewire`). A backend runs at 44.1 kHz unless told, and
QEMU resamples the speaker's 48 kHz to it: `-Daudio=pa,out.frequency=48000`
plays it as it is sent. In the monitor the speaker is `speaker`:
`device_del speaker` pulls it out while it plays, and the sound goes on
through `null`; `device_add usb-audio,id=speaker` puts it back, and it
takes over again. QEMU's speaker plays its 0 dB at 240/255 of full scale
and spreads its feature unit's volume over 255 steps: a volume of half,
-6 dB at the unit, is 229/255.

The q35 steps have the machine's own controller instead, with QEMU's
line-out codec behind it. `-Dhda=duplex` puts one with a line in behind
it too, and `-Dhda=micro` one with a microphone: `hda` makes a source of
it, which C:Record records from the `-Daudio` backend's input - with
`-Daudio=pa,in.name=tone.monitor` whatever plays into a null sink named
`tone` on the host (`pactl load-module module-null-sink
sink_name=tone`).

`./zig build audio-bench` times the mixer on the host, for 1, 4, 8 and
16 streams and for one stream through 5 and 10 bands of the equalizer;
the board's own figure is `C:test/AudioTest BENCH`'s. The mixer
is held to a reference mix byte for byte by a host test
(`src/rom/devs/audio/golden.zig`); a change to it that is meant to change
what is heard writes the reference again with `./zig build audio-golden`.
Every sample is worked out with integers, so a mix is the same on every
processor: `C:test/AudioTest CHORD TOFILE` gives the same file on the S3
and on RISC-V 64.

`C:Record FILE` records the way in into a WAV file until Ctrl-C, or for
`SECONDS`, or until the way in goes - a USB microphone pulled out - when
what was heard until then is kept and it ends with a warning; by default
at the output's rate, with as many channels as the way in hears, in 16
bits:

```
Record RAM:take.wav SECONDS 10
Record RAM:voice.wav RATE 16000 CHANNELS 1 VOLUME 200
Run Play SYS:song.mp3
Record RAM:loop.wav SECONDS 5     in QEMU: what Play plays, heard back
Record RAM:mic.wav SECONDS 10 RATE 48000 CHANNELS 1
                                  a USB microphone, at the rate it runs at
```

It says where it records from and, at the end, how long it recorded and
how many buffers were lost; `Play` plays the file back. `MIX` records
the mix instead - what the machine plays, unit 2 - by default at the
rate the output runs at and with as many channels as it plays, silence
included while nothing does:

```
Record RAM:mix.wav MIX SECONDS 60
Record RAM:mix.wav MIX RATE 44100 CHANNELS 2
```

`FLAT` records the mix flat - as the programs played it, before the
master volume and the equalizer - in two channels unless `CHANNELS`
says one; it reads unit 2 whether `MIX` is given or not:

```
Record RAM:played.wav FLAT SECONDS 60
```

`C:test/Sound FILE` plays a file through datatypes.library with no
window, waiting for the object's signal that it has played out:

```
Sound SD0:Music/song.mp3 VOLUME 50
Sound SYS:tone.8svx CYCLES 3
```
