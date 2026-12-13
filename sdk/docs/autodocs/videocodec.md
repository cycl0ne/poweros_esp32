# videocodec.library

videocodec.library's functions: a film opened, its pictures handed out
as frames in the order they are shown and its sound as 16-bit samples,
each by a task of its own if need be; and a film written, its frames
encoded (SINCE 1.15) and its sound beside them (SINCE 1.16). Open it
with OpenLibrary("videocodec.library", 1); the structures are in
sdk.videocodec.

Generated from the source by `./zig build autodoc`.

## Index

- [CloseVideoStream](#closevideostream) - Closes a stream.
- [CloseVideoWriter](#closevideowriter) - Writes what the encoders held back, finishes and closes the film's file, and frees the writer.
- [DecodeVideoFrame](#decodevideoframe) - Hands out the next frame in the order frames are shown.
- [DecodeVideoSound](#decodevideosound) - Hands out the film's sound as 16-bit samples, as DecodeAudio does.
- [GetVideoDecoder](#getvideodecoder) - Says which codec module decodes a film's pictures: the machine's video decoder or the processor, and the module by name and version.
- [GetVideoStreamAttrs](#getvideostreamattrs) - Answers media.library's tags for a film: its names, its cover, its chapters.
- [GetVideoStreamInfo](#getvideostreaminfo) - Says what a film is: its pictures, its length, its sound, its title.
- [GetVideoSubtitle](#getvideosubtitle) - Says what the chosen subtitles show at a time: lines of text, or a picture.
- [GetVideoTrack](#getvideotrack) - Says what one of a film's tracks is, whether something here decodes it, and whether it is the one being played or shown.
- [GetVideoWriterInfo](#getvideowriterinfo) - Says which codec module encodes a film being written, and what has been written of it.
- [IdentifyVideo](#identifyvideo) - Says what codec the pictures of a film are in, by the first bytes of its file.
- [OpenVideoStream](#openvideostream) - Opens a film and finds a decoder for its pictures and one for its sound - and reads its subtitles.
- [OpenVideoWriter](#openvideowriter) - Opens a film to be written, and finds an encoder for its pictures.
- [ReleaseVideoFrame](#releasevideoframe) - Gives a frame DecodeVideoFrame handed out back to the decoder.
- [SeekVideo](#seekvideo) - Moves a film's pictures to the key frame at or before a time, and its sound to that frame's time.
- [SelectVideoTrack](#selectvideotrack) - Chooses another of a film's sound tracks, or its subtitles - or none.
- [VideoErrorText](#videoerrortext) - Says what an error code means, in words.
- [VideoLevelName](#videolevelname) - Says a stream's level as its codec names it, from the number the stream carries.
- [WriteVideoFrame](#writevideoframe) - Encodes a frame and writes it into the film.
- [WriteVideoPicture](#writevideopicture) - Converts a picture of red, green and blue to the film's pictures, encodes it and writes it into the film.
- [WriteVideoSound](#writevideosound) - Codes samples into the sound track of a film being written, or ends the sound.

## CloseVideoStream

Closes a stream.

**SYNOPSIS**

```zig
fn CloseVideoStream(base: *VideoCodecBase, stream: ?*vc.VideoStream) void
```

**SINCE**

1.0. LVO -24.

**INPUTS**

- `stream`: what OpenVideoStream made, or null.

**RESULT**

None.

**BEHAVIOR**

The process decoding the pictures ahead (SINCE 1.14) and the
subtitles' (SINCE 1.3) are told to end and waited for, the sound's
stream is closed, the decoder of the pictures with every
frame still lent, the film - and the file, when the stream opened it
(VCA_Name) - and the libraries the stream opened.

**CONTEXT**

- Waits: yes, on the file and the chip.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a process when it closes a file it opened.

**OWNERSHIP**

The stream is gone after the call, and every frame it lent with it:
none may be shown after. Neither half may be being decoded while it
closes. A handle the program gave (VCA_FileHandle) is still the
program's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`OpenVideoStream`

**EXAMPLES**

```zig
vcb.CloseVideoStream(film);
```

## CloseVideoWriter

Writes what the encoders held back, finishes and closes the film's file, and frees the writer.

**SYNOPSIS**

```zig
fn CloseVideoWriter(base: *VideoCodecBase, writer: ?*vc.VideoWriter) i32
```

**SINCE**

1.15. LVO -92.

**INPUTS**

- `writer`: what OpenVideoWriter made, or null.

**RESULT**

VCERR_OK, or the first error that broke the film - an encoder's, or
VCERR_WRITE, VCERR_NOMEMORY from its file - which is what the file
lacks. VCERR_OK for null.

**BEHAVIOR**

The pictures' encoder is told the film ended, and the sound's that
the sound did, where `WriteVideoSound` did not say so; the packets
they held back, and those that waited for the other track, are
written in the order they are decoded. The encoders are closed, and
the pictures' module with it, to be expunged once nothing has it open.
The file is finished as media.library's CloseMediaWriter finishes one
- an MP4's last fragment, the index of its fragments and its sound's
length, a Matroska file's cues - and closed where the writer made it
(VCA_Name). A film that broke on the way is finished as well, with
what it got.

**CONTEXT**

- Waits: yes, on the file.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a process for a file; a task will do with MDA_WriteFunc.

**OWNERSHIP**

Everything the writer had is freed. A file handle given with
VCA_FileHandle is the program's again, still open.

**NOTES**

A film without a frame is a file of its head alone: a track of
pictures that has none.

**BUGS**

None known.

**SEE ALSO**

`OpenVideoWriter`, `WriteVideoFrame`, `GetVideoWriterInfo`

**EXAMPLES**

```zig
const done = vcb.CloseVideoWriter(copy);
if (done != vc.VCERR_OK) _ = Printf(dl, "%s\n", .{vcb.VideoErrorText(done)});
```

## DecodeVideoFrame

Hands out the next frame in the order frames are shown.

**SYNOPSIS**

```zig
fn DecodeVideoFrame(base: *VideoCodecBase, stream: *vc.VideoStream, frame: *vc.VideoFrame) i32
```

**SINCE**

1.0. LVO -32.

**INPUTS**

- `stream`: what OpenVideoStream made.
- `frame`: where the frame goes.

**RESULT**

VCERR_OK and the frame in `frame`; VCERR_END when every frame has been
handed out; VCERR_BUSY with VIDEO_HELD_FRAMES frames held; VCERR_CORRUPT
for a picture the decoder stopped on - called again, it goes on with
the next; VCERR_UNSUPPORTED, VCERR_READ, VCERR_NOMEMORY.

**BEHAVIOR**

The picture track's packets are decoded until the next frame comes
out: the codec module's decoder is sent them a packet at a time while
it wants more, and hands out its frames in the order they are shown -
the chip's fed a picture at a time, a Motion JPEG picture unpacked into
its planes. A frame due before what the film presents, or before the
key frame a seek landed on, is passed over. At the end of the track the
decoder hands out the frames it still holds back, and then VCERR_END.
A decoder that refuses the stream before its first frame - the chip
and 10-bit H.264 - gives way to the next module that decodes the codec,
which starts at the key frame again (SINCE 1.4, and since 1.10 also
when it refuses a packet sent; not for a film read through a
function). The frame's `time` is when it is due, and `number`
counts the frames handed out since the stream was opened or moved.

Where the container crops the pictures (SINCE 1.22: a Matroska
file's PixelCrop, an MP4's clean aperture, media.library's
`MediaTrack.crop_left` ...), the frame is the part shown - its width
and height that much less, its planes starting at the part's top
left, at the left and the top by whole pairs of pixels -, as a film
whose stream is coded larger than its pictures is shown at its own
size: AV1 from an AMD graphics device's encoder, coded 64 columns at
a time.

A stream opened with VCA_DecodeAhead (SINCE 1.14) has its pictures
decoded by a process of the library's into a queue: the frame is
taken from its front, and the call waits only while it is empty - for
the frame being decoded. The process decodes the next as soon as there
is room. What the decoder said instead of a frame - the end, an error -
comes through the queue in its place; after the end, or an error the
decoder does not go past, the call says it again until a seek.

**CONTEXT**

- Waits: yes, on the file and the chip - decoded ahead, for the next
  frame while none is ready.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a process for a file; a task will do with VCA_Memory (SINCE
  1.18) and VCA_ReadFunc, or when the pictures are decoded ahead.

**OWNERSHIP**

The frame's planes are the decoder's, lent until ReleaseVideoFrame
gives them back; they do not change while lent. The pictures are
asked for by one task at a time, which may be another than the one
that decodes the sound.

**NOTES**

The chip decodes 1080p H.264 at about 150 frames a second. Motion JPEG
is decoded on the calling task, about a second for a 1080p picture on
the VisionFive 2: for small pictures. A frame decoded ahead costs the
decoder a frame's memory for each place in the queue.

**BUGS**

None known.

**SEE ALSO**

`ReleaseVideoFrame`, `SeekVideo`, graphics' `WriteYUVPixelArray`

**EXAMPLES**

```zig
var frame: vc.VideoFrame = .{};
while (vcb.DecodeVideoFrame(film, &frame) == vc.VCERR_OK) {
    waitUntil(frame.time);
    _ = gfx.WriteYUVPixelArray(rp, &frame.picture, 0, 0, &.{ .x = 0, .y = 0, .w = frame.width, .h = frame.height });
    vcb.ReleaseVideoFrame(film, &frame);
}
```

## DecodeVideoSound

Hands out the film's sound as 16-bit samples, as DecodeAudio does.

**SYNOPSIS**

```zig
fn DecodeVideoSound(base: *VideoCodecBase, stream: *vc.VideoStream, buffer: [*]i16, frames: u32) i32
```

**SINCE**

1.0. LVO -40.

**INPUTS**

- `stream`: what OpenVideoStream made.
- `buffer`: room for `frames` frames: `frames` times the channels the
  info gives, 16-bit samples, the channels interleaved.
- `frames`: how many frames are wanted.

**RESULT**

How many frames it put there - as many as asked until the end - 0 at
the end of the sound, or below 0: VCERR_NOSOUND for a film without
sound, VCERR_CORRUPT, VCERR_READ, VCERR_NOMEMORY.

**BEHAVIOR**

audiocodec.library's stream on the film's sound track decodes it: the
samples are those DecodeAudio hands out, at the rate and in the
channels GetVideoStreamInfo says, the encoder's priming left out, so
the first frame is the one at the start of what the film presents.

**CONTEXT**

- Waits: yes, on the file.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a process: the file is read.

**OWNERSHIP**

`buffer` is the caller's. The sound is decoded by one task at a time,
which may be another than the one that decodes the pictures, at the
same time.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`DecodeVideoFrame`, `SeekVideo`, audiocodec's `DecodeAudio`

**EXAMPLES**

```zig
var samples: [2048 * 2]i16 = undefined;
const got = vcb.DecodeVideoSound(film, &samples, 2048);
```

## GetVideoDecoder

Says which codec module decodes a film's pictures: the machine's video decoder or the processor, and the module by name and version.

**SYNOPSIS**

```zig
fn GetVideoDecoder(base: *VideoCodecBase, stream: *vc.VideoStream, info: *vc.VideoDecoderInfo) void
```

**SINCE**

1.13. LVO -72.

**INPUTS**

- `stream`: what OpenVideoStream made.
- `info`: where it goes.

**RESULT**

None; `info` is filled in.

**BEHAVIOR**

`kind` is what the module's tag says it is: `VCMOD_CHIP`, a chip's
decoder - chip.vcodec, through video.resource - or
`VCMOD_SOFTWARE`, one that decodes on the processor. `version` and
`revision` are the module's as it is loaded, and `name` its file in
LIBS:codecs/, cut at 31 characters. It is the module decoding now: a
chip's that refuses the stream as its first frame is asked for hands
it on to the next module, and from then on that one is named. A
stream opened without its pictures' decoder has none: `info` is
cleared, `kind` 0.

**CONTEXT**

- Waits: only while a frame is decoded ahead (VCA_DecodeAhead), for it
  to be done: the module may be changed under it.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

`info` is the caller's.

**NOTES**

Asked before the first frame, the answer is the module that took the
stream when it was opened; one that refuses it later is not known
yet.

**BUGS**

None known.

**SEE ALSO**

`GetVideoStreamInfo`, `DecodeVideoFrame`

**EXAMPLES**

```zig
var decoder: vc.VideoDecoderInfo = .{};
vcb.GetVideoDecoder(film, &decoder);
const by_chip = decoder.kind == sdk.vcodec.VCMOD_CHIP;
```

## GetVideoStreamAttrs

Answers media.library's tags for a film: its names, its cover, its chapters.

**SYNOPSIS**

```zig
fn GetVideoStreamAttrs(base: *VideoCodecBase, stream: *vc.VideoStream, tags: ?[*]const utility.TagItem) u32
```

**SINCE**

1.0. LVO -56.

**INPUTS**

- `stream`: what OpenVideoStream made.
- `tags`: media.library's `MDA_*` tags, each with where its answer
  goes.

**RESULT**

How many of the tags were answered.

**BEHAVIOR**

They are media.library's GetMediaAttrs on the film, as it is: the
title, the artist and the rest at full length, the year, the chapters.
A cover is not kept: `MDA_Picture` answers null.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

Texts and the chapters are the film's, good until the stream is
closed.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`GetVideoStreamInfo`, media.library's `GetMediaAttrs`

**EXAMPLES**

```zig
var chapters: u32 = 0;
_ = vcb.GetVideoStreamAttrs(film, &[_]utility.TagItem{
    .{ .tag = media.MDA_Chapters, .data = @intFromPtr(&chapters) },
    .{},
});
```

## GetVideoStreamInfo

Says what a film is: its pictures, its length, its sound, its title.

**SYNOPSIS**

```zig
fn GetVideoStreamInfo(base: *VideoCodecBase, stream: *vc.VideoStream, info: *vc.VideoStreamInfo) void
```

**SINCE**

1.0. LVO -28.

**INPUTS**

- `stream`: what OpenVideoStream made.
- `info`: where it goes.

**RESULT**

None; `info` is filled in.

**BEHAVIOR**

The pictures' codec and size and the number of them come from the
film's index; their rate from it too - the frames a second on average,
to a thousandth - or else from the stream, once the decoder has read
it. Where the decoder has read the stream, its size as shown - cropped -
is the one given, less what the container crops off it as well (SINCE
1.22: a Matroska file's PixelCrop, an MP4's clean aperture), as the
frames are. The length is the picture track's,
or the film's. The sound is audiocodec's stream on the film's sound
track: its codec, rate and channels, as DecodeVideoSound hands it out.

**CONTEXT**

- Waits: only while a frame is decoded ahead (VCA_DecodeAhead), for it
  to be done, since the decoder is asked.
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

`OpenVideoStream`, `GetVideoStreamAttrs`

**EXAMPLES**

```zig
var info: vc.VideoStreamInfo = .{};
vcb.GetVideoStreamInfo(film, &info);
```

## GetVideoSubtitle

Says what the chosen subtitles show at a time: lines of text, or a picture.

**SYNOPSIS**

```zig
fn GetVideoSubtitle(base: *VideoCodecBase, stream: *vc.VideoStream, time: i64, subtitle: *vc.VideoSubtitle) i32
```

**SINCE**

1.3. LVO -68.

**INPUTS**

- `stream`: what OpenVideoStream made.
- `time`: the time of the frame being shown, in microseconds.
- `subtitle`: where what shows goes.

**RESULT**

VCERR_OK, `subtitle` filled in; or VCERR_END when nothing shows - no
subtitles chosen, none at this time - and `subtitle` is cleared.

**BEHAVIOR**

The subtitles are read ahead of the film by a process of the
library's, so the call does not wait on the file: a subtitle not yet
read - just after a seek, on a slow disk - is not shown; after a seek
they are read from five seconds before, for the lines still showing.
Text is
UTF-8, its lines apart by `\n`: SubRip's tags and SubStation Alpha's
codes are taken out, and of SubStation Alpha only the dialogue is kept -
signs placed on the picture and drawings are left out. Lines that
show at once come one under another, in the order they began;
VSUB_ITALIC says that all of it is in italics. A Blu-ray's picture
(PGS) comes as `pixels`, fitted to the film's size where the disc's
is another, and shows until the next; a picture is handed out before
text. `start` and `end` say from when up to when it shows the same:
a program draws it again only when they change. `end` is
`std.math.maxInt(i64)` while the track has not said.

**CONTEXT**

- Waits: no - but a stream whose subtitles could not get a process of
  their own reads the file here.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a task will do.

**OWNERSHIP**

`subtitle` is the caller's; the text and the pixels are the library's,
good until the call is made again, SeekVideo or SelectVideoTrack moves
the film, or it is closed. Called by the task that decodes the
pictures.

**NOTES**

Asked about each frame shown, as a player does, it reads ahead
ten seconds at most.

**BUGS**

A subtitle that began more than five seconds before the place a seek
lands on is missed there.

**SEE ALSO**

`SelectVideoTrack`, `GetVideoTrack`, `VCA_Subtitles`

**EXAMPLES**

```zig
var shown: vc.VideoSubtitle = .{};
if (vcb.GetVideoSubtitle(film, frame.time, &shown) == vc.VCERR_OK and
    (shown.start != last.start or shown.end != last.end)) drawSubtitle(&shown);
```

## GetVideoTrack

Says what one of a film's tracks is, whether something here decodes it, and whether it is the one being played or shown.

**SYNOPSIS**

```zig
fn GetVideoTrack(base: *VideoCodecBase, stream: *vc.VideoStream, number: u32, track: *media.MediaTrack) i32
```

**SINCE**

1.3. LVO -60.

**INPUTS**

- `stream`: what OpenVideoStream made.
- `number`: the track, from 0, as media.library's GetMediaTrack
  numbers them.
- `track`: where what it is goes.

**RESULT**

0 or more, its flags: `VTRK_DECODED` - the chip or the library
decodes its pictures, audiocodec.library its sound, the library its
subtitles - and `VTRK_CHOSEN` - its pictures are being decoded, its
sound is DecodeVideoSound's, its subtitles GetVideoSubtitle's; or
VCERR_END past the last track.

**BEHAVIOR**

`track` is filled in as GetMediaTrack fills it: its kind, codec,
language and name. Of the pictures only the track being decoded is
VTRK_DECODED. A sound track is when the stream has audiocodec.library -
it was opened with sound, from a file - and the library's version
decodes its codec: since audiocodec.library 1.12 that is what the
library itself says of this disk (its `ACA_Codecs`, asked as the film
was opened), so a kind whose module is not on this board's disk is
not VTRK_DECODED however new the library is; of an older library the
version is taken instead - AAC since 1.6, MP3, FLAC and Vorbis since
1.7, AC-3 and E-AC-3 since 1.8, Opus since 1.9, DTS since 1.11. Subtitles are when they are SubRip's,
SubStation Alpha's, timed text or a Blu-ray's pictures (PGS), and the
stream was opened from a file.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

`track` is the caller's; the setup and name it points to are the
film's, good until the stream is closed.

**NOTES**

A program lists the tracks from 0 until VCERR_END - for a menu of the
sound and the subtitles, by language and name.

**BUGS**

None known.

**SEE ALSO**

`SelectVideoTrack`, `GetVideoSubtitle`, media.library's `GetMediaTrack`

**EXAMPLES**

```zig
var number: u32 = 0;
var track: media.MediaTrack = .{};
while (true) : (number += 1) {
    const flags = vcb.GetVideoTrack(film, number, &track);
    if (flags < 0) break;
    if (track.kind == media.MTRACK_AUDIO and flags & vc.VTRK_DECODED != 0) addSoundItem(number, &track);
}
```

## GetVideoWriterInfo

Says which codec module encodes a film being written, and what has been written of it.

**SYNOPSIS**

```zig
fn GetVideoWriterInfo(base: *VideoCodecBase, writer: *vc.VideoWriter, info: *vc.VideoWriterInfo) void
```

**SINCE**

1.15. LVO -88.

**INPUTS**

- `writer`: what OpenVideoWriter made.
- `info`: where it goes.

**RESULT**

None; `info` is filled in.

**BEHAVIOR**

The module as GetVideoDecoder names a film's decoder: its kind, as its
tag says - `VCMOD_CHIP` or `VCMOD_SOFTWARE` - its version and
revision as it is loaded, and its file in LIBS:codecs/, cut at 31
characters. The stream's codec, and its profile and level as the
encoder says them (h264.vcodec: the profile it codes in - 100, High,
unless `VCA_Profile` asks for another - and the level the size and
rate need). The frames handed in so far, the
packets written into the file, the key pictures among them and their
bytes - what the pictures take of the file, its own boxes or elements
apart. The sound, where the film has it (SINCE 1.16): its codec,
channels and bit rate as its encoder says them, its rate as it is
handed in (`VCA_SoundRate`, SINCE 1.19), its frames handed in, and its
packets written and their bytes. The pictures of red, green and blue
the encoder took as they were (SINCE 1.21).

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

`info` is the caller's.

**NOTES**

An encoder that holds frames back has written fewer packets than it
was handed frames until the writer is closed; so has a track whose
packets wait for the other's.

**BUGS**

None known.

**SEE ALSO**

`OpenVideoWriter`, `WriteVideoFrame`, `GetVideoDecoder`

**EXAMPLES**

```zig
var written: vc.VideoWriterInfo = .{};
vcb.GetVideoWriterInfo(copy, &written);
const module: [*:0]const u8 = @ptrCast(&written.name);
_ = Printf(dl, "%u frames, %lu bytes, by %s\n", .{ written.frames, written.bytes, module });
```

## IdentifyVideo

Says what codec the pictures of a film are in, by the first bytes of its file.

**SYNOPSIS**

```zig
fn IdentifyVideo(base: *VideoCodecBase, bytes: [*]const u8, length: u32) u32
```

**SINCE**

1.0. LVO -48.

**INPUTS**

- `bytes`, `length`: the file's first bytes - VIDEO_IDENTIFY_BYTES
  are best.

**RESULT**

The codec of its first track of pictures, VCODEC_*; VCODEC_UNKNOWN when
the bytes do not show it.

**BEHAVIOR**

The bytes are read as an MP4 - media.library's kind - box by box, to
its index (`moov`) and in it the first track of pictures, whose first
sample entry names the codec, `vp08`, `vp09` and `av01` among them
(SINCE 1.6). An MP4 whose index lies behind the bytes
given - at its end, as a film written in one go has it - shows
nothing: VCODEC_UNKNOWN, though OpenVideoStream reads its index
wherever it is. A Matroska file (SINCE 1.2) is read element by element
to its tracks, which muxers put near the front, and the first track of
pictures names the codec by its ID, VP8, VP9 and AV1 among them
(SINCE 1.5). media.library's IdentifyMedia says whether the bytes
begin a film at all.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

The bytes are the caller's, only read.

**NOTES**

A codec it names may still be one nothing here decodes: VCODEC_MPEG4V,
for which there is no module; another where no module in LIBS:codecs/
decodes it - a disk without the software module, on a board without
the chip.

**BUGS**

None known.

**SEE ALSO**

`OpenVideoStream`, media.library's `IdentifyMedia`

**EXAMPLES**

```zig
const got = dl.Read(fh, &head, head.len);
if (got > 0 and vcb.IdentifyVideo(&head, @intCast(got)) == vc.VCODEC_H264) {
    // a film for the chip
}
```

## OpenVideoStream

Opens a film and finds a decoder for its pictures and one for its sound - and reads its subtitles.

**SYNOPSIS**

```zig
fn OpenVideoStream(base: *VideoCodecBase, tags: ?[*]const utility.TagItem, err: ?*i32) ?*vc.VideoStream
```

**SINCE**

1.0. LVO -20.

**INPUTS**

- `tags`: where the bytes come from - one of `VCA_Name` (a file to
  open), `VCA_FileHandle` (a file the program has open, the film
  beginning where it is), `VCA_Memory` with `VCA_MemorySize` (bytes the
  program holds, SINCE 1.18) or `VCA_ReadFunc` with `VCA_ReadData` (a
  function of the program's) - and `VCA_Sound` FALSE for the pictures
  alone; `VCA_SoundTrack` and `VCA_Subtitles` choose the tracks
  (SINCE 1.3); `VCA_DecodeAhead` has that many frames decoded ahead
  (SINCE 1.14).
- `err`: where why it failed goes (VCERR_*), or null.

**RESULT**

The stream, or null - and `err` says why: VCERR_OPEN without a source,
when the file would not open or media.library could not be;
VCERR_UNKNOWN for bytes that are not a container media.library knows,
or a film with no pictures; VCERR_NOCODEC when no codec module
decodes its pictures here; VCERR_BUSY when the chip's decoders are all
in use and no other module takes them;
VCERR_UNSUPPORTED, VCERR_READ, VCERR_CORRUPT, VCERR_NOMEMORY.

**BEHAVIOR**

The film is opened with media.library, which finds out what it is and
reads its index - an MP4's, a Matroska file's header (SINCE 1.2);
bytes in memory are handed to it as they are (`MDA_Memory`, media.library
1.14), and the film is then read as a file is (SINCE 1.18). Its
first track of pictures - of a Matroska file the first it marks to be
played - is taken, and a decoder for it found among the codec modules
in LIBS:codecs/ whose tags name its codec (SINCE 1.4): a chip's before
software, the higher priority first; the first that opens a decoder
for the track decodes it - chip.vcodec H.264 and H.265 on the chip
(video.resource), reading the track's parameter sets; h264.vcodec,
hevc.vcodec, vp8.vcodec, vp9.vcodec, av1.vcodec and mjpeg.vcodec in
software. Its first track of sound - in a Matroska file the
marked one, or `VCA_SoundTrack`'s - is opened with audiocodec.library
1.6 or later, on the same file (`ACA_Media`) - AAC, with 1.7 MP3, FLAC
and Vorbis, with 1.8 AC-3 and E-AC-3 - unless `VCA_Sound` is FALSE or
the film is read through a function. A sound track nothing decodes
leaves the film without sound - `sound_codec` 0 in the info - rather
than unopened. The subtitles the film marks to be shown - in a
Matroska file the track marked forced and default, else default
(media.library 1.3's `MDA_Subtitles`) - or `VCA_Subtitles`' are read
from the start by a process of the library's, for GetVideoSubtitle
(SINCE 1.3); none from a film read through a function. The first frame
and the first samples are those at the start of what the film
presents.

With `VCA_DecodeAhead` (SINCE 1.14) - at most VIDEO_MOST_AHEAD frames,
and not for a film read through a function - the decoder is asked to
lend that many frames more than VIDEO_HELD_FRAMES, and a process of
the library's ("videocodec pictures"), a priority below the caller's,
starts decoding the pictures into a queue that long, for
DecodeVideoFrame. Where no process can be made, the pictures are
decoded on the task that asks for them, as without the tag.

**CONTEXT**

- Waits: yes, on the file, LIBS:codecs/ and the chip.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a process: the file and the modules' tags are read, a
  module is loaded, and the chip's decoder reads its firmware's file.

**OWNERSHIP**

The stream is the caller's, given back with `CloseVideoStream`. A file
opened with VCA_Name is closed with it; a handle given with
VCA_FileHandle stays the program's, and must stay open until then.
Bytes given with VCA_Memory stay the program's, not copied: they must
stay where they are, unchanged, until then.

**NOTES**

It takes the film's index in memory (media.library's), the chip's
stream buffer of 2 MiB or four of the largest packets - 8 MiB for a
Matroska file, which says not its largest - and audiocodec's stream;
Motion JPEG takes a frame's planes for each frame lent. A module's tag
is read again only when its file changed; a module newer on the disk
than in memory is loaded anew once no film has the old one. media.library
reads a Matroska file's tracks ahead, 256 KiB at a time each.
Subtitles take about 12 KiB, a process with a stack of 32 KiB, and
what they read ahead: up to ten seconds of lines, or a picture.
Decoding ahead takes a process with a stack of 64 KiB (32 KiB on the
32-bit chips), and a decoded frame for each place in the queue: about
3 MiB at 1080p, 12 MiB at 4K, twice that at 10 bits.

**BUGS**

None known.

**SEE ALSO**

`CloseVideoStream`, `GetVideoStreamInfo`, `DecodeVideoFrame`,
`DecodeVideoSound`, `IdentifyVideo`, `GetVideoTrack`

**EXAMPLES**

```zig
var err: i32 = 0;
const film = vcb.OpenVideoStream(&[_]utility.TagItem{
    .{ .tag = vc.VCA_Name, .data = @intFromPtr("SD0:Films/trip.mp4") },
    .{},
}, &err) orelse {
    _ = Printf(dl, "%s\n", .{vcb.VideoErrorText(err)});
    return;
};
defer vcb.CloseVideoStream(film);
```

## OpenVideoWriter

Opens a film to be written, and finds an encoder for its pictures.

**SYNOPSIS**

```zig
fn OpenVideoWriter(base: *VideoCodecBase, tags: ?[*]const utility.TagItem, err: ?*i32) ?*vc.VideoWriter
```

**SINCE**

1.15. LVO -76.

**INPUTS**

- `tags`: where the film goes - `VCA_Name` (a file made), or
  `VCA_FileHandle` (a file the program has open, written from where it
  is), or media.library's `MDA_WriteFunc` with `MDA_WriteData` - and
  the pictures: `VCA_Width` and `VCA_Height` (both needed, each even),
  `VCA_Codec` (VCODEC_H264 by default), `VCA_RateNum` and `VCA_RateDen`
  (25 / 1 by default); how fine - `VCA_BitRate` with `VCA_BufferBits`,
  else `VCA_Quality`, else `VCA_QP`, in that order, QP 23 with
  none -; `VCA_KeyInterval`, `VCA_Preset`, `VCA_Profile`,
  `VCA_Level`, `VCA_Cores`; `VCA_FrameTimes`; the format of the
  pictures WriteVideoPicture will be given (`VCA_PictureFormat`, SINCE
  1.21); what the numbers mean
  (`VCA_Matrix`, `VCA_Range`, `VCA_Primaries`, `VCA_Transfer`, as
  `rtg.RtgYuv` numbers them); the sound (SINCE 1.16), where the film
  has it: `VCA_SoundRate` - given, the film has sound - with
  `VCA_SoundChannels` (2 by default), `VCA_SoundCodec` (audiocodec's
  `ACODEC_AAC` by default, `ACODEC_OPUS` in a WebM - SINCE 1.20) and
  `VCA_SoundBitRate` (the encoder's choice by default). media.library's
  `MDA_Kind` - MEDIA_MP4 by default, MEDIA_MKV, or MEDIA_WEBM
  (media.library 1.15), which takes AV1 pictures and Opus sound alone -
  and its tags of the file, `MDA_Title` to `MDA_Tracks`, are handed on
  to `OpenMediaWriter` as they are.
- `err`: where why it failed goes (VCERR_*), or null.

**RESULT**

The writer, or null - and `err` says why: VCERR_OPEN without a place
to write to, when the file would not be made, or media.library 1.13 -
or for sound audiocodec.library 1.18 - could not be opened;
VCERR_UNSUPPORTED without a size, for a size or setting no encoder
takes, a container that cannot carry the codec, or a sound no module
encodes - a codec other than AAC and Opus, a rate or channels its
encoder does not take; VCERR_NOCODEC when no codec module encodes the codec here;
VCERR_BUSY when the chip's encoders are all in use and no other module
takes the film; VCERR_WRITE, VCERR_NOMEMORY.

**BEHAVIOR**

The codec modules in LIBS:codecs/ whose tag says they encode the
codec are tried as a film's decoders are: a chip's before software,
the higher priority first; the first whose encoder takes the size,
the rate and the settings encodes the film - chip.vcodec H.264 on the
chip's encoder where video.resource has one, h264.vcodec H.264 and
hevc.vcodec H.265 in software. Then the file is made with
media.library, with one track of pictures: the encoder's record of
its stream (an avcC, an hvcC), the size, the
rate, and what the numbers mean - BT.709 at 720 rows and more, BT.601
below, video's range, unless the tags say - which the stream says as
well, so a player shows the colours right. A track counts its times
in the rate's numerator made at least 10000 by a whole factor (10000
a second at 25 frames), so a frame at the rate is a whole number of
ticks.

Without `VCA_FrameTimes` frame n is shown at n pictures of the rate,
whatever time it carries; with it each frame's own time is taken,
counted from the first frame's, and must rise - and the encoder is
told the frames come at times of their own (SINCE 1.21): a bit rate
spent by the time between them, a key picture once the key interval's
time has passed, the stream saying no fixed rate. With
`VCA_PictureFormat` an encoder that converts such pictures itself -
chip.vcodec on the AMD chip, `bgra32` or `rgba32` for a film of
BT.709 - is asked to take them as they are.

With `VCA_SoundRate` the sound's encoder is opened as well, before the
file, by audiocodec.library: AAC-LC by aac.acodec or Opus by
opus.acodec - Opus unless the tags say otherwise in a WebM, which
carries no AAC - one or two channels at any rate from 1000 to 768000,
the encoder's bit rate unless the tags say. A rate the kind does not
code at is converted on the way in, to the nearest of AAC's or to
Opus's 48000. The file gets a second track after the pictures': the
encoder's setup (AAC's AudioSpecificConfig, Opus's dOps), the rate it
codes at as the track's timescale, its priming as the track's delay.
`WriteVideoSound` takes the samples at the rate handed in.

**CONTEXT**

- Waits: yes, on the file and LIBS:codecs/.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a process: the file is made, the modules' tags are read
  and a module is loaded.

**OWNERSHIP**

The writer is the caller's, finished with `CloseVideoWriter`, which
closes a file made with VCA_Name; a handle given with VCA_FileHandle
stays the program's and must stay open until then. The tags are the
caller's again when the call returns.

**NOTES**

h264.vcodec takes, for a 1080p film, some 28 MiB on one core and
1.2 MiB more for each other core it codes on: two pictures and the
source, the reference's half-sample planes, what it keeps of each
macroblock, and the buffer a slice is coded into, as large as the
worst a slice can be; hevc.vcodec some 36 MiB for a 1080p film, on
one core; an AAC encoder some 140 KiB. An MP4 is written in fragments, one at each key picture:
a key picture every ten seconds by default (at most 250 pictures),
which `VCA_KeyInterval` makes more often for a film to be cut or
sought in.

**BUGS**

None known.

**SEE ALSO**

`WriteVideoFrame`, `WriteVideoPicture`, `CloseVideoWriter`,
`GetVideoWriterInfo`, `OpenVideoStream`

**EXAMPLES**

```zig
var err: i32 = 0;
const film = vcb.OpenVideoWriter(&[_]utility.TagItem{
    .{ .tag = vc.VCA_Name, .data = @intFromPtr("RAM:clip.mp4") },
    .{ .tag = vc.VCA_Width, .data = 1280 },
    .{ .tag = vc.VCA_Height, .data = 720 },
    .{ .tag = vc.VCA_RateNum, .data = 30 },
    .{ .tag = vc.VCA_BitRate, .data = 4_000_000 },
    .{ .tag = vc.VCA_SoundRate, .data = 48000 },
    .{ .tag = vc.VCA_SoundChannels, .data = 2 },
    .{ .tag = media.MDA_Title, .data = @intFromPtr("Clip") },
    .{},
}, &err) orelse {
    _ = Printf(dl, "%s\n", .{vcb.VideoErrorText(err)});
    return;
};
```

## ReleaseVideoFrame

Gives a frame DecodeVideoFrame handed out back to the decoder.

**SYNOPSIS**

```zig
fn ReleaseVideoFrame(base: *VideoCodecBase, stream: *vc.VideoStream, frame: *vc.VideoFrame) void
```

**SINCE**

1.0. LVO -36.

**INPUTS**

- `stream`: what OpenVideoStream made.
- `frame`: a frame it handed out and not yet taken back.

**RESULT**

None.

**BEHAVIOR**

The frame's buffer goes back to the decoder, which decodes into it
again, and `frame` is cleared. A frame that is not one the stream has
lent - given back already, or cleared - is passed by. Decoded ahead
(SINCE 1.14), the process hands the buffer to the decoder before it
decodes its next frame.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

The planes are the decoder's again after the call; the frame may not
be shown after. Frames may be given back in any order, by the task
that decodes the pictures.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`DecodeVideoFrame`

**EXAMPLES**

```zig
vcb.ReleaseVideoFrame(film, &frame);
```

## SeekVideo

Moves a film's pictures to the key frame at or before a time, and its sound to that frame's time.

**SYNOPSIS**

```zig
fn SeekVideo(base: *VideoCodecBase, stream: *vc.VideoStream, time: i64) i64
```

**SINCE**

1.0. LVO -44.

**INPUTS**

- `stream`: what OpenVideoStream made.
- `time`: where to, in microseconds from the start of what the film
  presents.

**RESULT**

The time of the key frame it moved to, 0 or more; below 0 a VCERR_*:
VCERR_NOSEEK for a film read through VCA_ReadFunc, VCERR_READ,
VCERR_CORRUPT.

**BEHAVIOR**

The picture track is moved to the key frame at or before `time` - the
first, before the first - where a decoder can start; the decoder
drops what it was sent and not yet shown. The next frame
DecodeVideoFrame hands out is that key frame, `number` 0: frames due
before it are passed over. The sound is moved to the key frame's time,
so the next samples DecodeVideoSound hands out go with it, and the
subtitles are read from there (SINCE 1.3). Decoded ahead (SINCE 1.14),
the frame being decoded is waited for, the frames in the queue go back
to the decoder, and the process decodes on from the key frame.

**CONTEXT**

- Waits: yes, on the file - and for a piece of sound being decoded by
  another task to be done, and for a frame being decoded ahead.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a process: the file is read.

**OWNERSHIP**

Called by the task that decodes the pictures. The frames lent stay
lent, and are given back as before.

**NOTES**

A film's key frames are often seconds apart. This is the fast move -
a scrub bar's, Movie's - which shows where a decoder can start. A
program that moves to a time exactly, as a browser does, decodes on
from the key frame to the last frame due at or before the time, giving
back the ones before it unshown, and drops the sound up to the time
with DecodeVideoSound: videocodec.datatype does both (SINCE its 1.3).

**BUGS**

None known.

**SEE ALSO**

`DecodeVideoFrame`, `DecodeVideoSound`

**EXAMPLES**

```zig
const landed = vcb.SeekVideo(film, 60 * 1_000_000);
if (landed >= 0) clock.restartAt(landed);
```

## SelectVideoTrack

Chooses another of a film's sound tracks, or its subtitles - or none.

**SYNOPSIS**

```zig
fn SelectVideoTrack(base: *VideoCodecBase, stream: *vc.VideoStream, track: u32, time: i64) i32
```

**SINCE**

1.3. LVO -64.

**INPUTS**

- `stream`: what OpenVideoStream made.
- `track`: a sound or a text track, numbered as GetVideoTrack numbers
  them - or `VIDEO_NO_TRACK`, the subtitles off.
- `time`: where the film is, in microseconds: the sound starts there,
  and the subtitles are read from there.

**RESULT**

VCERR_OK; or VCERR_NOCODEC for a track nothing here decodes,
VCERR_UNSUPPORTED for a track of pictures, VCERR_NOSOUND for sound on
a stream opened without it, VCERR_NOSEEK for a film read through
VCA_ReadFunc, VCERR_END for a track past the last, VCERR_NOMEMORY -
and what was chosen stays.

**BEHAVIOR**

A sound track is opened with audiocodec.library on the film, moved to
`time`, and takes the place of the one DecodeVideoSound decoded, which
is closed: the next samples are the new track's, at its rate and in
its channels, which GetVideoStreamInfo then says. A text track is read
from `time` by the subtitles' process - started now if none was
chosen - and what GetVideoSubtitle hands out is from it. The track
already chosen is left as it is.

**CONTEXT**

- Waits: yes, on the file - and for a piece of sound being decoded by
  another task to be done.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a process: the file is read.

**OWNERSHIP**

Called by the task that decodes the pictures. A program that plays the
sound on a task of its own stops it first - the rate and the channels
may change - and starts it again after.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`GetVideoTrack`, `GetVideoSubtitle`, `DecodeVideoSound`, `VCA_SoundTrack`,
`VCA_Subtitles`

**EXAMPLES**

```zig
sound.stop();
if (vcb.SelectVideoTrack(film, chosen, clock.now()) == vc.VCERR_OK) {
    vcb.GetVideoStreamInfo(film, &info);
}
sound.restart(&info);
```

## VideoErrorText

Says what an error code means, in words.

**SYNOPSIS**

```zig
fn VideoErrorText(base: *VideoCodecBase, code: i32) [*:0]const u8
```

**SINCE**

1.0. LVO -52.

**INPUTS**

- `code`: a VCERR_* code.

**RESULT**

A sentence fragment, lower case, no full stop: "no module here
decodes or encodes it".

**BEHAVIOR**

A code it does not know is "unknown error".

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

`OpenVideoStream`, `DecodeVideoFrame`

**EXAMPLES**

```zig
_ = Printf(dl, "%s\n", .{vcb.VideoErrorText(err)});
```

## VideoLevelName

Says a stream's level as its codec names it, from the number the stream carries.

**SYNOPSIS**

```zig
fn VideoLevelName(base: *VideoCodecBase, codec: u32, level: u32) [*:0]const u8
```

**SINCE**

1.17. LVO -100.

**INPUTS**

- `codec`: the stream's codec, VCODEC_*.
- `level`: its level as the stream numbers it - H.264's and VP9's
  level_idc (ten to a level, 9 for 1b), H.265's general_level_idc
  (thirty to a level), AV1's seq_level_idx (four to a major level
  from 2.0) - as `VideoWriterInfo`, `VEncInfo` and the stream's
  information give it.

**RESULT**

The level's name: "4.1", "1b", "5.2"; "any" for AV1's index 31, which
sets no limits; "unknown" for a number the codec has no level for, 0
among them where the codec counts from 1, and for a codec without
levels.

**BEHAVIOR**

A table of the levels the standards define: H.264's 1 to 6.2 with
1b, H.265's 1 to 6.2, VP9's 1 to 6.2, AV1's 2.0 to 7.3.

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

`GetVideoWriterInfo`, `GetVideoStreamInfo`

**EXAMPLES**

```zig
_ = Printf(dl, "level %s\n", .{vcb.VideoLevelName(info.codec, info.level)});
```

## WriteVideoFrame

Encodes a frame and writes it into the film.

**SYNOPSIS**

```zig
fn WriteVideoFrame(base: *VideoCodecBase, writer: *vc.VideoWriter, frame: *const vc.VideoFrame) i32
```

**SINCE**

1.15. LVO -80.

**INPUTS**

- `writer`: what OpenVideoWriter made.
- `frame`: the frame, as DecodeVideoFrame hands one out: its `picture`
  NV12 or I420 in 8 bits, its numbers meaning what the writer was
  opened with; `width` and `height` the film's; `time` when it is
  shown, in microseconds, read where the writer takes the frames'
  times (`VCA_FrameTimes`). `number` and `private` are not read.

**RESULT**

VCERR_OK. A frame refused, the film as it was: VCERR_UNSUPPORTED for
one of another size, layout or depth; VCERR_CORRUPT for a time not
after the frame before's. What broke the film, answered by every call
after it: VCERR_WRITE when the file could not be written,
VCERR_NOMEMORY, or the encoder's error.

**BEHAVIOR**

The frame is encoded, and every packet the encoder has ready is
written into the file, in the order they are decoded. An encoder that
holds frames back writes their packets later; CloseVideoWriter writes
the last of them.

**CONTEXT**

- Waits: yes, on the file.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a process for a file; a task will do with MDA_WriteFunc.

**OWNERSHIP**

The frame is the caller's again when the call returns: a frame
DecodeVideoFrame lent is given back with ReleaseVideoFrame after it.

**NOTES**

A frame of software decoders is I420, a chip's NV12: either is taken
as it is. h264.vcodec codes a frame in the call - on the caller's core
and a worker task on each other core `VCA_Cores` allows - and writes
its packet before it returns.

**BUGS**

None known.

**SEE ALSO**

`OpenVideoWriter`, `WriteVideoPicture`, `CloseVideoWriter`,
`DecodeVideoFrame`

**EXAMPLES**

```zig
var frame: vc.VideoFrame = .{};
while (vcb.DecodeVideoFrame(film, &frame) == vc.VCERR_OK) {
    const written = vcb.WriteVideoFrame(copy, &frame);
    vcb.ReleaseVideoFrame(film, &frame);
    if (written != vc.VCERR_OK) break;
}
```

## WriteVideoPicture

Converts a picture of red, green and blue to the film's pictures, encodes it and writes it into the film.

**SYNOPSIS**

```zig
fn WriteVideoPicture(base: *VideoCodecBase, writer: *vc.VideoWriter, picture: *const rtg.Surface, time: i64) i32
```

**SINCE**

1.15. LVO -84.

**INPUTS**

- `writer`: what OpenVideoWriter made.
- `picture`: the pixels, their pitch and format, and the size - the
  film's, or smaller (SINCE 1.21). The formats: `rgba32`, `bgra32`,
  `rgb24`, `bgr24`, `rgb565`, `argb1555` and `gray8`, as a buffer of
  that format holds its pixels; the coverage of `rgba32`, `bgra32` and
  `argb1555` is not read. Where the encoder takes the pictures as they
  are (`VCA_PictureFormat`), the format named there alone.
- `time`: when it is shown, in microseconds, read where the writer
  takes the frames' times (`VCA_FrameTimes`).

**RESULT**

VCERR_OK; VCERR_UNSUPPORTED for a format it does not convert - or
another than the encoder takes as it is -, a picture larger than the
film or empty, or no pixels; VCERR_NOMEMORY without memory for the
picture converted - and what WriteVideoFrame answers.

**BEHAVIOR**

The picture is converted to NV12 into planes the writer keeps, by the
matrix and range it was opened with (`VCA_Matrix`, `VCA_Range`; by
default BT.709 at 720 rows and more, BT.601 below, video's range),
then written as WriteVideoFrame writes a frame. The brightness is each
pixel's; the colour is each two by two pixels', at the place H.264
gives it without a word in the stream: beside the left pixel of a
pair, between its two rows. A picture of 64K pixels or more is
converted on every core.

A picture smaller than the film (SINCE 1.21) - a window of an odd
size in a film of an even one - fills the film's top left, its last
column repeated to the right edge and its last row to the bottom.

Where the film was opened with `VCA_PictureFormat` and its encoder
converts such pictures itself (SINCE 1.21), the picture is handed to
it as it is - one smaller than the film copied into a picture of the
film's size first, its edges repeated so - and the processor converts
nothing: the chip converts by the film's matrix and range.

**CONTEXT**

- Waits: yes, on the file - and for the cores converting the bands.
- Interrupts: no.
- Locks: no spinlock may be held, nor a semaphore a band would need.
- Process: a process for a file; a task will do with MDA_WriteFunc.

**OWNERSHIP**

The picture is the caller's again when the call returns. The planes it
is converted into are the writer's, made at the first picture - a
picture and a half of bytes - and freed with it; so is the copy a
picture smaller than the film is made into for an encoder that takes
it as it is - four bytes a pixel of the film's.

**NOTES**

A buffer's head is a surface: an `rtg.RtgBitMap` - a screen's - is
handed over as it is.

**BUGS**

None known.

**SEE ALSO**

`WriteVideoFrame`, `OpenVideoWriter`

**EXAMPLES**

```zig
// A bitmap of the film's size, drawn into for each frame.
const picture = gfx.AllocBitMapTagList(&[_]utility.TagItem{
    .{ .tag = graphics.BMTAG_Width, .data = 1280 },
    .{ .tag = graphics.BMTAG_Height, .data = 720 },
    .{},
}) orelse return;
defer gfx.FreeBitMap(picture);
// ... drawn ...
const wrote = vcb.WriteVideoPicture(copy, picture, 0);
```

## WriteVideoSound

Codes samples into the sound track of a film being written, or ends the sound.

**SYNOPSIS**

```zig
fn WriteVideoSound(base: *VideoCodecBase, writer: *vc.VideoWriter, samples: ?[*]const i16, frames: u32) i32
```

**SINCE**

1.16. LVO -96.

**INPUTS**

- `writer`: what OpenVideoWriter made with `VCA_SoundRate`.
- `samples`: 16-bit samples, the channels interleaved, at the rate and
  in the channels the writer was opened with - as `DecodeVideoSound`
  hands them out - or null for the end of the sound.
- `frames`: how many frames `samples` holds; any number, 0 too.

**RESULT**

VCERR_OK. VCERR_NOSOUND for a writer opened without sound, VCERR_END
for samples after the end - the film as it was. What broke the film,
answered by every call after it: VCERR_WRITE when the file could not
be written, VCERR_NOMEMORY, or the encoder's error (VCERR_CORRUPT).

**BEHAVIOR**

The sound is one stream from the film's start: its first frame is
heard when the first picture is shown, and each frame after it
1 / rate of a second later - whatever times the pictures carry, so a
program converting a film whose pictures begin late leaves out the
sound before them. The samples are coded by audiocodec.library's
encoder - AAC: a packet every 1024 frames, the first after 1024 frames
of priming, which the track's edit leaves out - and each packet is
written beside the pictures, the two tracks' packets in the order they
are decoded. A track's packets wait for the other's while that one
may still bring an earlier packet, up to a second of their own; past
that they are written all the same, and the file stays right.

The end (null) codes the last frames, filled up with silence to a
whole packet that says how much of it is played, and writes what the
encoder held back; the pictures after it go to the file as they come.
`CloseVideoWriter` ends a sound that was not ended.

**CONTEXT**

- Waits: yes, on the file.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a process for a file; a task will do with MDA_WriteFunc.

**OWNERSHIP**

The samples are the caller's again when the call returns. A packet
waiting for the other track is a copy, the writer's, freed when it is
written or with the writer.

**NOTES**

A program decoding a film hands the sound up to each frame's end after
the frame - `DecodeVideoSound` for `rate * frame duration` frames -
so neither track waits long for the other. The sound's own length is
kept to the frame: an MP4's edit says how much of its last packet is
played where the file can go back, a Matroska file's last block says
it with its padding.

**BUGS**

None known.

**SEE ALSO**

`OpenVideoWriter`, `WriteVideoFrame`, `CloseVideoWriter`,
`DecodeVideoSound`

**EXAMPLES**

```zig
var samples: [1024 * 2]i16 = undefined;
const got = vcb.DecodeVideoSound(film, &samples, 1024);
if (got > 0) {
    const wrote = vcb.WriteVideoSound(copy, &samples, @intCast(got));
    if (wrote != vc.VCERR_OK) return wrote;
} else {
    _ = vcb.WriteVideoSound(copy, null, 0);
}
```
