# audiocodec.library

audiocodec.library's functions: sound decoded from what it is coded
in - WAV, MP3, FLAC, Ogg Vorbis - into 16-bit samples, a piece at a
time; 16-bit samples coded into packets - AAC (SINCE 1.18); and
sound converted from one rate to another (SINCE 1.20). Open it with
OpenLibrary("audiocodec.library", 1); the structures are in
sdk.audiocodec.

Generated from the source by `./zig build autodoc`.

## Index

- [AudioErrorText](#audioerrortext) - Says what an error code means.
- [CloseAudioEncoder](#closeaudioencoder) - Closes an encoder.
- [CloseAudioStream](#closeaudiostream) - Closes a stream.
- [CloseResampler](#closeresampler) - Closes a resampler.
- [DecodeAudio](#decodeaudio) - Decodes the next frames of a stream.
- [EncodeAudio](#encodeaudio) - Hands samples to an encoder, or the end of them.
- [GetAudioEncoderInfo](#getaudioencoderinfo) - Says what an encoder makes.
- [GetAudioStreamAttrs](#getaudiostreamattrs) - Says what a stream's tags say, each answer where its tag points.
- [GetAudioStreamInfo](#getaudiostreaminfo) - Says what a stream is.
- [GetResamplerInfo](#getresamplerinfo) - Says what a resampler converts and how.
- [IdentifyAudio](#identifyaudio) - Says what some sound is.
- [OpenAudioEncoder](#openaudioencoder) - Opens an encoder of sound.
- [OpenAudioStream](#openaudiostream) - Opens a stream on sound.
- [OpenResampler](#openresampler) - Opens a converter of sound from one rate to another.
- [ReceiveAudioPacket](#receiveaudiopacket) - Hands out the next packet an encoder coded.
- [Resample](#resample) - Converts frames from one rate to the other, a block at a time.
- [SeekAudio](#seekaudio) - Moves a stream to a frame.

## AudioErrorText

Says what an error code means.

**SYNOPSIS**

```zig
fn AudioErrorText(base: *AudioCodecBase, code: i32) [*:0]const u8
```

**SINCE**

1.0. LVO -44.

**INPUTS**

- `code`: an ACERR_*.

**RESULT**

A sentence for a person, never null: "unknown error" for a code the
library does not have. ACERR_NEED_DATA and ACERR_END have theirs
SINCE 1.18.

**BEHAVIOR**

None beyond the result.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

The text is the library's, and does not change.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`OpenAudioStream`, `DecodeAudio`, `SeekAudio`, `OpenAudioEncoder`,
`ReceiveAudioPacket`

**EXAMPLES**

```zig
_ = Printf(dl, "%s\n", .{acb.AudioErrorText(err)});
```

## CloseAudioEncoder

Closes an encoder.

**SYNOPSIS**

```zig
fn CloseAudioEncoder(base: *AudioCodecBase, encoder: ?*ac.AudioEncoder) void
```

**SINCE**

1.18. LVO -56.

**INPUTS**

- `encoder`: what OpenAudioEncoder made, or null.

**RESULT**

None.

**BEHAVIOR**

What the module made is given back, the module closed and the encoder
freed - whether the end was handed in or not: samples not yet coded
are dropped.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a task will do: the one that has the encoder.

**OWNERSHIP**

The encoder is gone after the call, and with it the last packet's
bytes and the config `GetAudioEncoderInfo` pointed to.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`OpenAudioEncoder`

**EXAMPLES**

```zig
acb.CloseAudioEncoder(encoder);
```

## CloseAudioStream

Closes a stream.

**SYNOPSIS**

```zig
fn CloseAudioStream(base: *AudioCodecBase, stream: ?*ac.AudioStream) void
```

**SINCE**

1.0. LVO -24.

**INPUTS**

- `stream`: what OpenAudioStream made, or null.

**RESULT**

None.

**BEHAVIOR**

A file the stream opened (ACA_Name) is closed; the stream is freed.

**CONTEXT**

- Waits: yes, on the file it closes.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a task will do: the one that has the stream - the one that
  opened it, or one it was handed to (SINCE 1.3) - never two at once.

**OWNERSHIP**

The stream is gone after the call. A handle the program gave
(ACA_FileHandle) is still the program's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`OpenAudioStream`

**EXAMPLES**

```zig
acb.CloseAudioStream(stream);
```

## CloseResampler

Closes a resampler.

**SYNOPSIS**

```zig
fn CloseResampler(base: *AudioCodecBase, resampler: ?*ac.Resampler) void
```

**SINCE**

1.20. LVO -76.

**INPUTS**

- `resampler`: what OpenResampler made, or null.

**RESULT**

None.

**BEHAVIOR**

The resampler's memory is freed - its weights and the frames it held,
whether the end was handed in or not: frames taken and not yet made
into frames out are dropped.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a task will do: the one that has the resampler.

**OWNERSHIP**

The resampler is gone after the call.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`OpenResampler`

**EXAMPLES**

```zig
acb.CloseResampler(resampler);
```

## DecodeAudio

Decodes the next frames of a stream.

**SYNOPSIS**

```zig
fn DecodeAudio(base: *AudioCodecBase, stream: *ac.AudioStream, buffer: [*]i16, frames: u32) i32
```

**SINCE**

1.0. LVO -32.

**INPUTS**

- `stream`: an open stream.
- `buffer`: room for `frames` frames: a sample a channel, the channels
  interleaved, left first.
- `frames`: how many frames are wanted.

**RESULT**

How many frames went into `buffer`: `frames` until the end comes, then
fewer, then 0 - or fewer at the end of a link of a chain (SINCE 1.5),
and the next link's after it. Below 0 an ACERR_* - the source would
not be read, or the next link cannot be decoded.

**BEHAVIOR**

The samples are signed 16-bit, at the rate and channels
GetAudioStreamInfo gives, whatever the file holds: a WAV's samples
brought to 16 bits, an MP3's frames, a FLAC's blocks, an Ogg Vorbis
stream's packets decoded one at a time and handed out across calls. An
MP3 is cut where its encoder said the music begins and ends, an Ogg
Vorbis stream where its pages' positions say, so a song played after
another follows it without a gap. A FLAC frame that is damaged - its
CRC wrong - is handed out as silence. A chained Ogg stream (SINCE 1.5)
goes on from link to link: a call ends with a link's last frame, and
the next reads the following link's headers and hands out its sound -
at its own rate and channels, which the info then gives, its tags with
it, `ACA_Link` one more. A link of another kind ends the stream, and
one that cannot be decoded ends it with why. A read function is asked for the
bytes of the frames handed out and `AUDIO_READ_AHEAD` more at most
(SINCE 1.4 said). A container's sound that begins after the file's
start - a Matroska film's after its first picture - begins with
silence up to there (SINCE 1.7), and a hole in its times is filled
with silence: its frames are the film's time. What a container says
of a packet is not presented is left out of it (SINCE 1.15): a
Matroska block's DiscardPadding, the tail of a last frame an encoder
filled up or the overlap where two streams were cut together, so the
sound of such a file ends exactly where it stops rather than within a
millisecond of it.

**CONTEXT**

- Waits: yes, on the source when the read-ahead runs low.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a task will do: the one that has the stream - the one that
  opened it, or one it was handed to (SINCE 1.3) - never two at once.

**OWNERSHIP**

`buffer` is the caller's.

**NOTES**

An MP3 frame is 1152 frames of samples at 32 kHz and up, 576 below; a
buffer of a few thousand frames costs the fewest calls. Decoding an
MP3 takes about a tenth of a core at 44.1 kHz in stereo. A FLAC block
is mostly 4096 frames, a Vorbis packet up to 1024. A stream read
through a function (ACA_ReadFunc) calls it on the task that decodes.

**BUGS**

None known.

**SEE ALSO**

`OpenAudioStream`, `SeekAudio`, `GetAudioStreamInfo`

**EXAMPLES**

```zig
var samples: [4096 * 2]i16 = undefined;
const got = acb.DecodeAudio(stream, &samples, 4096);
if (got <= 0) return; // the end, or an error
```

## EncodeAudio

Hands samples to an encoder, or the end of them.

**SYNOPSIS**

```zig
fn EncodeAudio(base: *AudioCodecBase, encoder: *ac.AudioEncoder, samples: ?[*]const i16, frames: u32) i32
```

**SINCE**

1.18. LVO -64.

**INPUTS**

- `encoder`: an open encoder.
- `samples`: 16-bit samples, the channels interleaved - as
  `DecodeAudio` hands them out - or null for the end of the sound.
- `frames`: how many frames `samples` holds.

**RESULT**

How many frames it took: all of them, or fewer - 0 too - when it holds
a packet's frames that `ReceiveAudioPacket` has not coded yet; the
rest are handed in again after it. 0 for the end, and for samples
after it.

**BEHAVIOR**

The samples are gathered until they make a packet's frames
(`AudioEncoderInfo.frame_size`), which are coded when the next packet
is asked for. The end lets the last frames be coded, filled up with
silence to a whole packet, and the packets the module held back to
look ahead: `ReceiveAudioPacket` hands them out until ACERR_END.

For a kind coded at a rate of its own (`AudioEncoderInfo.rate`, Opus's
48000) the samples are converted to it on their way in (SINCE 1.21),
by the library's resampler at ACRS_GOOD: a packet's frames are frames
at that rate, so the frames taken make more or fewer of them - 44100
make 48000 - and the end lets the resampler's last frames out too.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do: the one that has the encoder.

**OWNERSHIP**

The samples are copied: they are the caller's again when the call
returns.

**NOTES**

Any number of frames at a time will do; a packet's worth is the most
taken before the packets are received.

**BUGS**

None known.

**SEE ALSO**

`ReceiveAudioPacket`, `OpenAudioEncoder`, `DecodeAudio`, `Resample`

**EXAMPLES**

```zig
var at: u32 = 0;
while (at < frames) {
    const took = acb.EncodeAudio(encoder, samples + at * channels, frames - at);
    if (took < 0) break;
    at += @intCast(took);
    var packet: media.MediaPacket = .{};
    while (acb.ReceiveAudioPacket(encoder, &packet) == ac.ACERR_OK) {
        _ = mb.WriteMediaPacket(writer, track, &packet);
    }
}
```

## GetAudioEncoderInfo

Says what an encoder makes.

**SYNOPSIS**

```zig
fn GetAudioEncoderInfo(base: *AudioCodecBase, encoder: *ac.AudioEncoder, info: *ac.AudioEncoderInfo) void
```

**SINCE**

1.18. LVO -60.

**INPUTS**

- `encoder`: an open encoder.
- `info`: where it goes.

**RESULT**

None; `info` is filled in.

**BEHAVIOR**

The kind; the rate it is coded at - the samples', or for a kind with a
rate of its own, Opus's 48000, the one they are converted to (SINCE
1.21), at which the frames, the priming and the packets' times are
counted -; the channels, the bit rate the module codes at - the
one asked for, held to what it can do, or its own choice - the frames
each packet codes, the frames of priming the packets begin with, the
largest packet, and the setup a decoder of the kind wants before the
first packet: AAC's AudioSpecificConfig, two bytes; Opus's `dOps`
box, 11 bytes, its pre-skip the priming (SINCE 1.21). It is what a
container's track of the packets is described with: `delay` is the
track's priming, `config` its decoder's setup.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

`config` points into the encoder, good until `CloseAudioEncoder`.

**NOTES**

It does not change while the encoder is open: it is known before the
first sample is handed in.

**BUGS**

None known.

**SEE ALSO**

`OpenAudioEncoder`, `ReceiveAudioPacket`

**EXAMPLES**

```zig
var info: ac.AudioEncoderInfo = .{};
acb.GetAudioEncoderInfo(encoder, &info);
var track: media.MediaTrack = .{
    .kind = media.MTRACK_AUDIO,
    .codec = media.MCODEC_AAC,
    .timescale = info.rate,
    .rate = info.rate,
    .channels = info.channels,
    .bitrate = info.bitrate,
    .max_packet = info.max_packet,
    .delay = info.delay,
    .config = info.config,
    .config_size = info.config_size,
};
```

## GetAudioStreamAttrs

Says what a stream's tags say, each answer where its tag points.

**SYNOPSIS**

```zig
fn GetAudioStreamAttrs(base: *AudioCodecBase, stream: ?*ac.AudioStream, tags: ?[*]const utility.TagItem) u32
```

**SINCE**

1.1. LVO -48.

**INPUTS**

- `stream`: an open stream, or null to ask only what is the library's
  own (`ACA_Codecs`, SINCE 1.12; `ACA_Encoders`, SINCE 1.18).
- `tags`: what is asked, each tag's data the address its answer goes
  to: `ACA_Title`, `ACA_Artist`, `ACA_Album`, `ACA_AlbumArtist`,
  `ACA_Composer`, `ACA_Genre` and `ACA_Comment` a `*[*:0]const u8`;
  `ACA_Year`, `ACA_Track`, `ACA_Tracks`, `ACA_Chapters`, `ACA_Link`,
  `ACA_Container`, `ACA_Codecs` and `ACA_Encoders` a `*u32`;
  `ACA_Picture` a
  `*?*const ac.AudioPicture`; `ACA_ChapterList` a
  `*?[*]const ac.AudioChapter`.

**RESULT**

How many of the tags it answered; one it does not know is left as it
is and not counted, and so is a stream's tag asked with no stream.

**BEHAVIOR**

The answers are what the stream's tags said when it was opened: an
MP3's ID3v2 tag, over an ID3v1 tag at its end, a WAV's INFO list, or
the Vorbis comments of a FLAC or an Ogg Vorbis stream (SINCE 1.2).
A text the tags do not hold is empty, a number 0. The names are whole,
up to 127 characters - the info's are cut at 63 - and a comment up to
255. A genre an MP3 gives by ID3v1's number is named. `ACA_Picture` is
null unless the stream was opened with `ACA_KeepPicture` and its tags
hold a picture: then it is that picture, the front cover where there
are several - an ID3v2 tag's, a FLAC's PICTURE block, an Ogg stream's
METADATA_BLOCK_PICTURE comment. The chapters are an ID3v2 tag's CHAP
frames, each with the title of its own TIT2, or the CHAPTERnnn and
CHAPTERnnnNAME comments, each ending where the next begins - up to 256
of them. In a chained Ogg stream (SINCE 1.5) they are the link's being
decoded - its own comments, nothing of the link before - and
`ACA_Link` is which link that is, 0 for the first: a program that asks
for it after each `DecodeAudio` call knows when they changed.

`ACA_Container` (SINCE 1.22) is the kind of file the sound is a track
of, as media.library's GetMediaInfo says it: `media.MEDIA_MP4`,
`MEDIA_MKV` - a WebM's too - or `MEDIA_UNKNOWN` where the sound is in
frames or pages of its own, as a WAV, an MP3, a FLAC, an Ogg stream
and ADTS are. What a program names the sound by: Opus in an Ogg file
or in a Matroska file, AAC in ADTS or in an MP4.

`ACA_Codecs` is not a stream's: it says which kinds of sound this
machine decodes, a bit per `ACODEC_*`. A kind is in it when a module
on this disk says it decodes it, which is not the same question as the
library's version - the large decoders are on the 64-bit disks alone,
so audiocodec.library 1.12 on an ESP32-P4 answers without
`ACODEC_DTS` although the library knows DTS. It is what a program
asks before it offers a track to be picked. It is answered from the
modules' own tags, read out of their files with nothing loaded, so it
costs the directory being looked through and, for a module whose file
changed, its tag read again. A kind two modules decode is in it once;
AC-3 and E-AC-3 are one module and come together because that
module's tag names both.

`ACA_Encoders` (SINCE 1.18) is the same for encoding: the kinds a
module on this disk says it encodes - `ACODEC_AAC` where aac.acodec 1.1
or later is there - which `OpenAudioEncoder` can be asked for.

**CONTEXT**

- Waits: with `ACA_Codecs` and `ACA_Encoders`, while `LIBS:codecs/` is
  looked through; otherwise no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

Every text, the picture and the chapters are the stream's: read them,
and keep a copy of what is needed after `CloseAudioStream`. In a chain
the texts and the chapters are written again where they are as a link
begins, and a link's picture stays until the link after next begins:
read them again when `ACA_Link` rises.

**NOTES**

Texts are UTF-8, as the tags have them whatever they are written in;
one too long is cut where a character starts.

**BUGS**

None known.

**SEE ALSO**

`OpenAudioStream`, `GetAudioStreamInfo`, `OpenAudioEncoder`

**EXAMPLES**

```zig
var kinds: u32 = 0;
_ = acb.GetAudioStreamAttrs(null, &[_]utility.TagItem{
    .{ .tag = ac.ACA_Codecs, .data = @intFromPtr(&kinds) },
    .{},
});
const dts_here = kinds & (@as(u32, 1) << @intCast(ac.ACODEC_DTS)) != 0;

var genre: [*:0]const u8 = "";
var year: u32 = 0;
var cover: ?*const ac.AudioPicture = null;
_ = acb.GetAudioStreamAttrs(stream, &[_]utility.TagItem{
    .{ .tag = ac.ACA_Genre, .data = @intFromPtr(&genre) },
    .{ .tag = ac.ACA_Year, .data = @intFromPtr(&year) },
    .{ .tag = ac.ACA_Picture, .data = @intFromPtr(&cover) },
    .{},
});
```

## GetAudioStreamInfo

Says what a stream is.

**SYNOPSIS**

```zig
fn GetAudioStreamInfo(base: *AudioCodecBase, stream: *ac.AudioStream, info: *ac.AudioStreamInfo) void
```

**SINCE**

1.0. LVO -28.

**INPUTS**

- `stream`: an open stream.
- `info`: filled in.

**RESULT**

None.

**BEHAVIOR**

The kind, the rate and channels of the samples DecodeAudio hands out,
the bits a sample has in the file, the bit rate, whether the stream can
seek, the length in frames, and the title, artist and album its tags
name. An MP3's length is exact when its encoder wrote it down (a Xing
or Info frame), worked out from its bit rate and the file's size
otherwise, and 0 for a stream read through a function without that
frame. A FLAC's is its STREAMINFO's. An Ogg Vorbis file's is its last
page's position, exact; read through a function it is 0. The bit rate
of a FLAC is the average its size and length give, of a Vorbis the
one its header names. In a chained Ogg stream (SINCE 1.5) all of it
is the link's being decoded: it changes once DecodeAudio has handed
out a frame of the next, and a file's length is the link's own.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

`info` is the caller's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`OpenAudioStream`, `DecodeAudio`

**EXAMPLES**

```zig
var info: ac.AudioStreamInfo = .{};
acb.GetAudioStreamInfo(stream, &info);
// a stream of AUDIO_S16 for audio.device at info.rate, info.channels
```

## GetResamplerInfo

Says what a resampler converts and how.

**SYNOPSIS**

```zig
fn GetResamplerInfo(base: *AudioCodecBase, resampler: *ac.Resampler, info: *ac.ResamplerInfo) void
```

**SINCE**

1.20. LVO -84.

**INPUTS**

- `resampler`: an open resampler.
- `info`: where to put it.

**RESULT**

None: `info` is filled in.

**BEHAVIOR**

The rates, channels, forms and quality it was opened with; its band -
flat to `passband` Hz, `attenuation` dB down from `stopband` Hz on,
the lower rate's half; the frames in each frame out is made from
(`taps`); its `latency`, the frames in a frame out waits for after
its moment; its memory; and the frames taken and made since it was
opened, or since the last end was let out. Equal rates are a copy:
no band, no taps, no latency.

What the sound is made of does not move: frame 0 out is frame 0 in,
and `latency` is how far behind the frames handed in the frames out
come, which a program that plays or records as it goes waits for -
not a delay in the sound.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a task will do: the one that has the resampler.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

44.1 kHz into 48 kHz at ACRS_GOOD: flat to 19845 Hz, 100 dB down from
22050 Hz, 144 taps, a latency of 72 frames in (1.6 ms).

**BUGS**

None known.

**SEE ALSO**

`OpenResampler`, `Resample`

**EXAMPLES**

```zig
var info: ac.ResamplerInfo = .{};
acb.GetResamplerInfo(resampler, &info);
```

## IdentifyAudio

Says what some sound is.

**SYNOPSIS**

```zig
fn IdentifyAudio(base: *AudioCodecBase, bytes: [*]const u8, length: u32) u32
```

**SINCE**

1.0. LVO -40.

**INPUTS**

- `bytes`, `length`: the first bytes of it - `AUDIO_IDENTIFY_BYTES` are
  enough.

**RESULT**

ACODEC_WAV, ACODEC_MP3, ACODEC_FLAC, ACODEC_VORBIS, ACODEC_AAC (SINCE
1.6), ACODEC_AC3 or ACODEC_EAC3 (SINCE 1.8), ACODEC_OPUS (SINCE 1.9),
ACODEC_DTS (SINCE 1.11), or ACODEC_UNKNOWN.

**BEHAVIOR**

A RIFF header naming WAVE is a WAV. "fLaC" is a FLAC, alone or behind
an ID3v2 tag that ends among the bytes given. An Ogg page whose first
packet is Vorbis's header is ACODEC_VORBIS, Opus's ACODEC_OPUS (SINCE
1.9; unknown before), FLAC's is ACODEC_FLAC (and refused when it is
opened); another is unknown. An MP4 -
its first box an `ftyp` - is ACODEC_AAC, as is an ADTS header the
next one agrees with, alone or behind an ID3v2 tag; an MP4 whose sound
is not AAC is refused when it is opened - since 1.7 it is decoded when
it is MP3, FLAC or Vorbis. A Matroska file's first bytes say nothing
of what it holds: it is ACODEC_UNKNOWN, and opened all the same (SINCE
1.7). An AC-3 or E-AC-3 syncframe's header, the next frame's agreeing
with it, is ACODEC_AC3 or ACODEC_EAC3 (SINCE 1.8). A DTS core frame's
header, in any of its four forms, the next frame's agreeing with it, is
ACODEC_DTS (SINCE 1.11). Any other ID3v2 tag
is an MP3, and so are
MPEG audio frames: a header that can be, followed by others at the
distances it gives - one header-like run of bytes alone is not enough.
An MP3 of layer I or II is identified as one, and refused when it is
opened.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

None.

**NOTES**

The patterns are the library's own, not the modules': what some sound
is, is answered out of the bytes here with nothing loaded, so the kind
of a file whose decoder is not on this disk is named all the same.
Which module decodes a kind does come from the modules' own tags
(SINCE 1.13) - a decoder is added to a board by dropping its file into
LIBS:codecs/ - but what the kinds are does not, and was left here when
the modules began to declare themselves: dispatch needs a name, which
a tag carries, while this needs code - an Ogg page's first packet, an
ADTS or DTS frame walked to the next that agrees with it - which a tag
cannot. A module for a kind the library does not know here is reached
by a container naming its codec, or by `ACA_Codec` given to
`OpenAudioStream`, and not by a bare file's first bytes.

**BUGS**

None known.

**SEE ALSO**

`OpenAudioStream`

**EXAMPLES**

```zig
if (acb.IdentifyAudio(&head, got) == ac.ACODEC_UNKNOWN) return;
```

## OpenAudioEncoder

Opens an encoder of sound.

**SYNOPSIS**

```zig
fn OpenAudioEncoder(base: *AudioCodecBase, tags: ?[*]const utility.TagItem, err: ?*i32) ?*ac.AudioEncoder
```

**SINCE**

1.18 (Opus and the tags of how it is coded 1.21, ACA_Bandwidth
1.23). LVO -52.

**INPUTS**

- `tags`: `ACA_Codec`, the kind to code into - `ACODEC_AAC` or
  `ACODEC_OPUS`; `ACA_Rate` and `ACA_Channels`, what the samples
  handed in are - 2 channels when not given, and 48000 frames a second
  for Opus, 44100 for the rest; `ACA_BitRate`, the bits a second it is
  coded in on average, 0 or not given for the module's choice. Where
  the kind has a choice: `ACA_RateControl` (`ACRATE_VBR`, the
  default, `ACRATE_CVBR`, `ACRATE_CBR`), `ACA_FrameDuration` (the
  microseconds a packet codes, 0 for the module's),
  `ACA_Complexity` (0 to 10, -1 for the module's),
  `ACA_Application` (`ACAPP_AUDIO`, the default, `ACAPP_VOICE`,
  `ACAPP_LOWDELAY`) and `ACA_Bandwidth` (the highest frequency coded,
  1000 to 384000 Hz, 0 for no limit).
- `err`: where to say why it failed (ACERR_*), or null.

**RESULT**

The encoder, ready for samples; or null, with `err` set:
ACERR_UNSUPPORTED when no module on the disk encodes the kind, or none
codes that rate - or, for a kind coded at a rate of its own, none the
resampler converts from, 1000 to 768000 -, that many channels or that
duration of a packet, or a tag's value is none of those it may be;
ACERR_NOMEMORY.

**BEHAVIOR**

A kind's encoder is in its module in LIBS:codecs/, beside its decoder:
the module is the one whose ROM tag says it encodes the kind, read out
of its file with nothing loaded, as a decoder's is found
(`ACA_Encoders`). Where several do, each is tried in the order the
decoders are, until one opens; the error answered is the first that
was not plain ACERR_UNSUPPORTED.

AAC is coded as AAC-LC by aac.acodec: one or two channels at 8000,
11025, 12000, 16000, 22050, 24000, 32000, 44100, 48000, 64000,
88200 or 96000 frames a second - 7350 as well. Samples at another
rate are converted on their way in to the nearest of those, the
higher of two as near (aac.acodec 1.4): 192000 to 96000, 12345 to
12000; what the encoder says is at that rate. A bit rate is held to
8000 bits a second a channel at the least, and at the most to what a
packet may hold, 6144 bits a channel; the module's choice is 64000 a
channel. Each packet codes 1024 frames and the packets begin with
1024 of priming. It has no choices: the bits follow the sound from a
reservoir, and the other tags are passed over.

Opus is coded by opus.acodec: one or two channels at 48000 frames a
second, the rate Opus codes at. Samples at another rate are converted
to it on their way in (SINCE 1.21), by the library's resampler at
ACRS_GOOD (`OpenResampler`), which shifts nothing in time: what the
encoder says - a packet's frames, the pre-skip, the packets' times -
is at 48000. A packet codes 2.5, 5, 10 or 20 ms (20 when not given),
or 40 or 60 as frames gathered into one packet. The bit rate is held
to 6000 bits a second at the least - 32 bits a packet at 2.5 ms and
5 ms - and to what a packet holds, 1275 bytes a frame; the module's
choice is 60 bits a packet and 48000 bits a second a channel.

Each packet is coded in one of Opus's three modes (SINCE 1.23; up to
1.22 a stream kept the mode of its first packet, and there was no
hybrid): SILK, the speech mode, at narrowband and wideband; hybrid -
SILK's wideband below 8 kHz and the transform above it in one packet -
at superwideband and fullband; CELT, the transform mode, for music
and every other sound. The mode, the band and the channels follow the
rate, weighed by how likely the sound is speech: SILK or hybrid below
some 10 kbit/s for music and some 64 for speech (44 for two
channels), CELT above; narrowband below some 9 kbit/s, wideband below
11 to 13.5, superwideband below 12 to 14, fullband above; one channel
below 17 to 19 kbit/s - each with a margin, so a rate near one does
not flip back and forth. From complexity 7 the encoder listens to the
sound first - how tonal it is, how likely music, how wide its band,
whether it holds sound at all - and decides by that, changing the
mode where the sound is quiet rather than in its middle; below 7,
`ACAPP_VOICE` says speech, `ACAPP_AUDIO` rather not. A packet under
10 ms, and every packet of `ACAPP_LOWDELAY`, is CELT. Where the mode
changes, or SILK's rate steps from one band to the next - a step at a
time, in a pause, its low-pass opening over 5 s after a step up and
closing over half that before a step down - a redundant CELT frame of
5 ms in the packet carries the sound across. `ACA_Bandwidth`
(SINCE 1.23) holds the band at or below a frequency. No frame is
coded a second time for a decoder that loses packets, and silence is
coded, not left out.

`ACRATE_CVBR` holds a packet to twice the average, less what the
packets before it spent above the average; `ACRATE_CBR` makes every
packet the same size, the gathered ones padded to it. The complexity
is 9 when not given: from 1 attacks are found and coded in short
blocks, from 2 each band's resolution in time is chosen, from 3 how
widely its pulses are spread, from 4 the energies are coded two ways
and the cheaper kept, from 5 the pitch is searched for and filtered -
a pure tone's at any complexity -, from 7 the sound is analysed, from
8 the bands of a frame of short blocks are measured in a long
transform too and the stereo angle is chosen by trying it;
SILK searches the pitch more finely and follows more choices of its
quantiser as it rises. `ACAPP_VOICE` leaves out what is below 60 Hz
- up to 100 Hz while SILK codes a high voice - and keeps the narrower
band and one channel up to higher rates; `ACAPP_LOWDELAY` looks 2.5
ms ahead in place of 6.5. The packets begin with that look-ahead,
Opus's pre-skip: 312 frames, 120 for `ACAPP_LOWDELAY`.

What is said of the sound is in `GetAudioEncoderInfo`.

**CONTEXT**

- Waits: yes: `LIBS:codecs/` is looked through, and the module loaded.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a task will do.

**OWNERSHIP**

The encoder is the caller's, given back with `CloseAudioEncoder`. It
may be handed to another task; two never use it at once.

**NOTES**

An AAC encoder takes about 140 KiB: the tables of its transforms and
model, three packets' samples of each channel, what each band costs in
each codebook, and a packet. An Opus encoder takes about 270 KiB: 254
for its state - CELT's 86 (the samples kept for the look-ahead and the
pitch filter, the room its transform, pitch search and band coding
work in), SILK's 74, the analysis's 27, the samples the modes share -
and up to 15 for a 60 ms packet's samples and the packet. Either,
from a rate it does not code, takes the resampler's as well: 99 KiB
for 44.1 kHz into 48 in stereo.

**BUGS**

None known.

**SEE ALSO**

`CloseAudioEncoder`, `EncodeAudio`, `ReceiveAudioPacket`,
`GetAudioEncoderInfo`, `GetAudioStreamAttrs`, `OpenResampler`

**EXAMPLES**

```zig
var err: i32 = 0;
const encoder = acb.OpenAudioEncoder(&[_]utility.TagItem{
    .{ .tag = ac.ACA_Codec, .data = ac.ACODEC_AAC },
    .{ .tag = ac.ACA_Rate, .data = 48000 },
    .{ .tag = ac.ACA_Channels, .data = 2 },
    .{ .tag = ac.ACA_BitRate, .data = 128000 },
    .{},
}, &err) orelse return;
defer acb.CloseAudioEncoder(encoder);
```

## OpenAudioStream

Opens a stream on sound.

**SYNOPSIS**

```zig
fn OpenAudioStream(base: *AudioCodecBase, tags: ?[*]const utility.TagItem, err: ?*i32) ?*ac.AudioStream
```

**SINCE**

1.0. LVO -20.

**INPUTS**

- `tags`: where the bytes come from - one of `ACA_Name` (a file to
  open), `ACA_FileHandle` (a file the program has open, read from where
  it is), `ACA_Memory` with `ACA_MemorySize` (bytes the program holds,
  SINCE 1.19), `ACA_ReadFunc` with `ACA_ReadData` (the program's own
  function) or `ACA_Media` (a file media.library has open, SINCE 1.6) -
  and `ACA_Codec`, the kind, when the program knows it;
  `ACA_KeepPicture` keeps the picture the tags hold (SINCE 1.1);
  `ACA_MediaTrack` picks a container's track (SINCE 1.6).
- `err`: where to say why it failed (ACERR_*), or null.

**RESULT**

The stream, at its first sample; or null, with `err` set:
ACERR_UNSUPPORTED too when the disk has no module for the kind
(SINCE 1.10).

**BEHAVIOR**

A kind's code is a module of its own in LIBS:codecs/, opened until
CloseAudioStream (SINCE 1.10): wav.acodec, mp3.acodec, flac.acodec,
vorbis.acodec, aac.acodec, ac3.acodec, opus.acodec, dts.acodec (SINCE
1.11).

Which module decodes a kind comes from the modules' own ROM tags, read
out of their files without loading them, and not from their names
(SINCE 1.13): a codec is added to a board by dropping its module in
LIBS:codecs/. Where a kind has several modules each is tried - a
board's own decoder before software, the higher priority first - and
one that opens and then refuses the sound is let go and the next is
read it from its first byte again (SINCE 1.14); sound read through a
function cannot be read again, and keeps the refusal of the module
that read it.

The stream reads ahead of the decoder into a buffer of its own, and
finds the kind by the first bytes (as `IdentifyAudio`) unless
`ACA_Codec` says - an Ogg stream by its first page all the same, Vorbis
or Opus (SINCE 1.9). Then the kind's header is read: a WAV's chunks up to
its data, an MP3's tags in front of the sound and its first frame -
with what its encoder wrote about the rest, when it did - a FLAC's
metadata blocks, an Ogg Vorbis stream's three header packets, an AAC
stream's first ADTS frame, an AC-3 or E-AC-3 stream's first syncframe
(SINCE 1.8), an Ogg Opus stream's head and comments (SINCE 1.9) - or a
container's, an MP4's index or a Matroska file's header, read by
media.library (SINCE 1.6; Matroska SINCE 1.7), which the stream then
reads its track's packets from: AAC, SINCE 1.7 MP3, FLAC and Vorbis,
SINCE 1.8 AC-3 and E-AC-3, SINCE 1.9 Opus. A container is known by
its first bytes whatever `ACA_Codec` says. Then the stream's info is
filled in.
A read function is asked for the header's
bytes and `AUDIO_READ_AHEAD` more at most. An Ogg file's last page is
looked for at its end, for its length. A file's end is looked
at first: tags there (ID3v1, APE) are not read as sound, and an ID3v1
tag's names count where the front says nothing. An ID3v2 tag is read whole, frame by
frame, however large; its picture is read into memory of its own only
with `ACA_KeepPicture` - the front cover, where there are several - and
passed over otherwise. A file can seek; a read function cannot.

Bytes in memory (SINCE 1.19) are read as a file is: their end is looked
at for tags first, the stream can seek, and a container in them is
handed to media.library as it is (`MDA_Memory`, 1.14) - with an older
media.library it is read front to back, as through a read function.

**CONTEXT**

- Waits: yes, on the file.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a process for a file (ACA_Name, ACA_FileHandle); a task will
  do with ACA_Memory and ACA_ReadFunc.

**OWNERSHIP**

The stream is the caller's, given back with `CloseAudioStream`. It may
be handed to another task, which then decodes, moves and closes it
(SINCE 1.3): a program opens the next song - its tags and its cover
read - while the task that decodes plays this one. Two tasks never use
one stream at once. A file opened with ACA_Name is closed with it; a handle given with
ACA_FileHandle stays the program's, and must stay open until then.
Bytes given with ACA_Memory stay the program's, not copied: they must
stay where they are, unchanged, until then.

**NOTES**

A stream takes about 44 KiB: the read-ahead, the samples of a frame,
an MP3 decoder's state and the tags; a kept picture is as large as it
is. A FLAC adds a block of samples for each channel - 32 KiB for the
usual 4096 in stereo - and an Ogg Vorbis its setup, tables and
buffers: about 250 KiB at 44.1 kHz; AC-3 about 80 KiB; Opus about
120 KiB, and 60 KiB more for each stream a packet of more channels
holds - 370 KiB for 5.1. A container
adds what media.library holds of it: an MP4's index, a Matroska
track's 256 KiB read ahead.

FLAC (SINCE 1.2) is decoded at 4 to 24 bits a sample; an Ogg Vorbis
stream (SINCE 1.2) of floor type 1, as every encoder writes. One or
two channels; more are refused, as is FLAC carried in Ogg. A chained
Ogg file - streams one after another - is played link by link. An Ogg
page's CRC is checked by compression.library's Crc32Ogg: without
compression.library 1.3 on the disk an Ogg file is ACERR_UNSUPPORTED
(SINCE 1.22).

Opus (SINCE 1.9) is decoded at 48 kHz, whatever rate its head says it
was recorded at, its output gain applied: one stream of one or two
channels, or up to eight channels in Vorbis's order (mapping family 1)
mixed into stereo - the centre and surrounds at -3 dB, the LFE left
out, scaled never to be louder than the loudest channel - and the
peaks bent below full scale. Its length and seeks are exact; a seek
decodes from 160 ms before the frame asked for, and the samples after
it are near those decoding straight through gave. A packet that will not
decode is concealed for as long as it plays.

AC-3 and E-AC-3 (SINCE 1.8) of any channels are mixed into stereo as
FFmpeg mixes them - the stream's centre and surround levels, the LFE
left out, never clipping - and its dynamic range words applied; a
mono stream stays one channel, dual mono plays both. E-AC-3 plays its
first program's 5.1: the frames that add channels past it, and other
programs, are passed over; a stream at a reduced rate (24 kHz and
below) or with enhanced coupling is silent. A frame whose CRC is wrong
is silence for its length. A file's length is worked out from the
frames' bytes, and a seek in one lands on its frame; a seek's first
samples differ from those decoding through gave by the noise the
stream asks for in bits it codes with none.

**BUGS**

None known.

**SEE ALSO**

`CloseAudioStream`, `DecodeAudio`, `GetAudioStreamInfo`,
`GetAudioStreamAttrs`, `IdentifyAudio`

**EXAMPLES**

```zig
var err: i32 = 0;
const stream = acb.OpenAudioStream(&[_]utility.TagItem{
    .{ .tag = ac.ACA_Name, .data = @intFromPtr("SD0:Music/song.mp3") },
    .{},
}, &err) orelse return;
defer acb.CloseAudioStream(stream);
```

## OpenResampler

Opens a converter of sound from one rate to another.

**SYNOPSIS**

```zig
fn OpenResampler(base: *AudioCodecBase, tags: ?[*]const utility.TagItem, err: ?*i32) ?*ac.Resampler
```

**SINCE**

1.20. LVO -72.

**INPUTS**

- `tags`: `ACA_Rate` and `ACA_ToRate`, the frames a second in and
  out, each from 1000 to 768000 - neither has a default;
  `ACA_Channels`, 1 to 8, 2 when not given; `ACA_Form` and
  `ACA_ToForm`, the forms in and out (ACFORM_S16, ACFORM_S32,
  ACFORM_F32), 16 bits in when not given and out as in;
  `ACA_Quality`, ACRS_FAST, ACRS_GOOD or ACRS_BEST, ACRS_GOOD when not
  given.
- `err`: where to say why it failed (ACERR_*), or null.

**RESULT**

The resampler, ready for the sound's first frames; or null, with `err`
set: ACERR_UNSUPPORTED for a rate or a channel count out of range, a
form or quality it does not know, a rate missing; ACERR_NOMEMORY.

**BEHAVIOR**

A frame out is made from the frames in around its moment by a
low-pass filter - a sinc under a Kaiser window, as long before the
moment as after it - so the sound is not shifted: frame 0 out is
frame 0 in (`Resample`). The quality says how flat the passband is
kept, as a share of the lower rate's half, and how far down
everything is from that half on, so that nothing folds back into the
sound going down and no image of it is left above going up:

| Quality    | Flat to | Within    | From the half on |
|------------|---------|-----------|------------------|
| ACRS_FAST  | 0.80    | 0.003 dB  | 70 dB down       |
| ACRS_GOOD  | 0.90    | 0.0001 dB | 100 dB down      |
| ACRS_BEST  | 0.95    | 0.0001 dB | 120 dB down      |

44.1 kHz into 48 kHz at ACRS_GOOD is flat to 19845 Hz and 100 dB down
from 22050 Hz on. The filter weighs as many frames in as its band
needs at the lower rate - 144 at ACRS_GOOD going up, more going down,
where the frames come faster: 160 for 48 kHz into 44.1, 416 for 48
into 16. Its weights are computed here, once: a row for each moment
between two frames in that a frame out falls on - `to_rate` / the
rates' greatest common divisor of them, 160 for 44.1 into 48 - and
where that is more than the quality keeps (64, 256, 1024), that many
rows and a frame between two of them made from both. Equal rates are
a copy from one form into the other.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

The resampler is the caller's, given back with `CloseResampler`. It
may be handed to another task; two never use it at once.

**NOTES**

What it takes for 44.1 kHz into 48 kHz in stereo: 20 KiB at
ACRS_FAST, 99 KiB at ACRS_GOOD, 220 KiB at ACRS_BEST, and as long as
0.11, 0.78 and 1.88 ms to compute its weights on one core of a
Ryzen 9 9950X (built ReleaseSafe for x86-64-v2). A ratio of more rows
than the quality keeps takes the most: 44.1 into 47.999 kHz 153 KiB
at ACRS_GOOD, 1.3 MiB at ACRS_BEST. The weights are computed in
double precision, which the 32-bit chips work in software: not
measured there.

**BUGS**

None known.

**SEE ALSO**

`Resample`, `GetResamplerInfo`, `CloseResampler`, `OpenAudioEncoder`

**EXAMPLES**

```zig
var err: i32 = 0;
const resampler = acb.OpenResampler(&[_]utility.TagItem{
    .{ .tag = ac.ACA_Rate, .data = 44100 },
    .{ .tag = ac.ACA_ToRate, .data = 48000 },
    .{ .tag = ac.ACA_Channels, .data = 2 },
    .{},
}, &err) orelse return;
defer acb.CloseResampler(resampler);
```

## ReceiveAudioPacket

Hands out the next packet an encoder coded.

**SYNOPSIS**

```zig
fn ReceiveAudioPacket(base: *AudioCodecBase, encoder: *ac.AudioEncoder, packet: *media.MediaPacket) i32
```

**SINCE**

1.18. LVO -68.

**INPUTS**

- `encoder`: an open encoder.
- `packet`: where the packet goes.

**RESULT**

ACERR_OK with `packet` filled in; ACERR_NEED_DATA when it wants more
samples first; ACERR_END when the end was handed in and every packet
handed out; ACERR_NOMEMORY or another ACERR_* from the module.

**BEHAVIOR**

The frames gathered are coded when a packet is asked for. A module
may hold samples back to look ahead - aac.acodec codes a packet once
the next packet's frames are in, for the attacks there - so the first
packets come some samples late and the end brings the rest.

The packet is as `WriteMediaPacket` takes it: its bytes and size,
`MPKT_KEY` - every packet of sound is one a decoder can start at -
`pts` and `dts` in microseconds from the first sample, below 0 for
the priming, `duration`, `index` counted from 0, `ticks` - the frame
it begins at, counted from the first packet's - and on the last
packet `padding_ns`, the silence at its end it was filled up with.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do: the one that has the encoder.

**OWNERSHIP**

The bytes are the encoder's, good until the next `ReceiveAudioPacket`
or `CloseAudioEncoder`.

**NOTES**

Coding takes the time: a packet of AAC in stereo at 48 kHz, 21 ms of
sound, takes about 0.15 ms of a current desktop machine's core; one
of Opus, 20 ms, about 0.1 ms.

**BUGS**

None known.

**SEE ALSO**

`EncodeAudio`, `GetAudioEncoderInfo`, `WriteMediaPacket`

**EXAMPLES**

```zig
_ = acb.EncodeAudio(encoder, null, 0);
var packet: media.MediaPacket = .{};
while (acb.ReceiveAudioPacket(encoder, &packet) == ac.ACERR_OK) {
    _ = mb.WriteMediaPacket(writer, track, &packet);
}
```

## Resample

Converts frames from one rate to the other, a block at a time.

**SYNOPSIS**

```zig
fn Resample(base: *AudioCodecBase, resampler: *ac.Resampler, samples: ?*const anyopaque, frames: *u32, out: *anyopaque, room: u32) u32
```

**SINCE**

1.20. LVO -80.

**INPUTS**

- `resampler`: an open resampler.
- `samples`: frames in, the channels interleaved, in the form
  `ACA_Form` said; or null for the end of the sound.
- `frames`: going in, how many frames `samples` holds; coming out, how
  many of them were taken. 0 coming out for the end.
- `out`: where the frames out go, the channels interleaved, in the
  form `ACA_ToForm` said.
- `room`: how many frames `out` holds.

**RESULT**

How many frames were made into `out`: 0 to `room`.

**BEHAVIOR**

Frame n out is the sound at the moment n * rate / to_rate frames in -
frame 0 out is frame 0 in - so the sound comes out where it went in,
and an encoder adds nothing to its priming for it. A frame out is
made once the frames in after its moment that it weighs are in - its
`latency` (`GetResamplerInfo`), half the filter - so the frames out
lag behind the frames handed in by that many, and the first call
makes fewer than the frames it takes would.

Frames in are taken until a frame out is ready that `room` has no
space for: a call that takes `frames` frames makes at most
`frames * to_rate / rate + 1` of them, rounded down before the 1 is
added, so with that much room every frame is taken - unless an
earlier call ran out of room, whose frames come out first. A call
short of room takes fewer, and the rest are handed in again.

The end (`samples` null) lets the last frames out, the sound weighed
against silence after it: at most `latency * to_rate / rate + 1`
frames, over as many calls with null as the room takes, until a call
makes none. `rate` frames in make `to_rate` frames out in all, rounded
up. Once the last is out, the resampler starts a new sound with the
next frames handed in; frames handed in while the end is still coming
out are not taken.

The frames out do not depend on how the sound was handed in: one
frame a call or all at once, they are the same to the bit.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a task will do: the one that has the resampler.

**OWNERSHIP**

The samples are copied: they are the caller's again when the call
returns.

**NOTES**

44.1 kHz into 48 kHz in 16-bit stereo takes 0.85 ms a second of
sound at ACRS_FAST, 1.07 ms at ACRS_GOOD, 2.01 ms at ACRS_BEST - and
48 into 44.1 kHz 1.03 ms at ACRS_GOOD, 22.05 into 48 kHz 1.68 ms,
whose frames out fall between rows of weights - on one core of a
Ryzen 9 9950X, built ReleaseSafe for x86-64-v2: about 930 times as
fast as the sound plays at ACRS_GOOD.

A sample out in a signed form is rounded to the nearest and held to
what the form holds: a sound at full scale may overshoot it by the
filter's ripple. Floats are handed out as they are, without dither.

**BUGS**

None known.

**SEE ALSO**

`OpenResampler`, `GetResamplerInfo`, `EncodeAudio`

**EXAMPLES**

```zig
var at: u32 = 0;
while (at < count) {
    var frames: u32 = count - at;
    const made = acb.Resample(resampler, &samples[at * 2], &frames, &out, out.len / 2);
    at += frames;
    use(out[0 .. made * 2]);
}
while (true) {
    var frames: u32 = 0;
    const made = acb.Resample(resampler, null, &frames, &out, out.len / 2);
    if (made == 0) break;
    use(out[0 .. made * 2]);
}
```

## SeekAudio

Moves a stream to a frame.

**SYNOPSIS**

```zig
fn SeekAudio(base: *AudioCodecBase, stream: *ac.AudioStream, frame: u32) i32
```

**SINCE**

1.0. LVO -36.

**INPUTS**

- `stream`: an open stream on a file.
- `frame`: the frame to go on from, counted from 0.

**RESULT**

0, or an ACERR_*: ACERR_NOSEEK for a stream read through a function.

**BEHAVIOR**

A WAV, a FLAC and an Ogg Vorbis file go to the frame exactly: a FLAC
from its seek table's point before it, or a frame a search halving the
file finds, an Ogg Vorbis from the page a like search finds, decoding
on to the frame. An MP3 goes to the frame its encoder's
table of contents points to, or the bit rate when it has none - exact
for a constant rate, near for a variable one - and the frame or two
after it may be left out, until the reservoir of bits they reach back
into is filled again. An AAC stream of ADTS frames goes near the
frame, by the bytes a frame (SINCE 1.6). A container's track goes to
the frame exactly in an MP4 (SINCE 1.6) and within a millisecond in a
Matroska file, whose times are milliseconds (SINCE 1.7) - Vorbis that
FFmpeg muxed up to three early. Frame 0 is exact for every kind: an
MP3 starts again where its encoder said the music begins (SINCE 1.3),
a container's track at its first packet. In a
chained Ogg file (SINCE 1.5) the frame is the link's being decoded,
counted from its start: the seek moves within that link. To start the
file over from its first link, open it again.

**CONTEXT**

- Waits: yes, on the file.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a task will do: the one that has the stream - the one that
  opened it, or one it was handed to (SINCE 1.3) - never two at once.

**OWNERSHIP**

None.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`DecodeAudio`, `GetAudioStreamInfo`

**EXAMPLES**

```zig
_ = acb.SeekAudio(stream, info.rate * 30); // half a minute in
```
