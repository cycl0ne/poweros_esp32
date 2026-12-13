# Video

A film is two things side by side in one file: pictures, coded in H.264,
H.265, VP8, VP9, AV1 or Motion JPEG, and sound, mostly AAC or AC-3.
**videocodec.library** opens the film and hands out both - the pictures as frames, in the order they
are shown and with the time each is due, the sound as 16-bit samples for
audio.device. Underneath, media.library reads the container (MP4,
QuickTime's MOV and Matroska's MKV) and hands out each track's packets,
a codec module in `LIBS:codecs/` decodes the pictures - chip.vcodec
H.264 and H.265 on the chip's decoder (video.resource: the WAVE511
on the VisionFive 2, and an AMD graphics device's video decoder, which
takes VP9 and AV1 too),
h264.vcodec H.264 in software, hevc.vcodec H.265,
vp8.vcodec VP8, vp9.vcodec VP9 and av1.vcodec AV1 in software,
mjpeg.vcodec Motion JPEG in software - and
audiocodec.library decodes the sound. videoparse.library reads an H.264,
H.265, VP9 or AV1 stream for the decoders that decode its samples, and
writes an encoder's H.264, H.265 and AV1 headers; videoencode.library
holds what the software encoders weigh their choices with. videocodec.library
writes films as well: frames, or pictures of red, green and blue,
encoded by a codec module - chip.vcodec H.264 on the chip's encoder
where video.resource has one (an AMD graphics device's, which codes
H.265 and AV1 too, the VideoCore's firmware on the Raspberry Pi 4B and
the Compute Module 4), h264.vcodec
H.264, hevc.vcodec H.265 and av1.vcodec AV1 in software - and put into
an MP4 or a Matroska file. A display's video layer (rtg's `ShowVideoFrame`)
shows a frame as it comes out; graphics' `WriteYUVPixelArray` and
`ScaleYUVPixelArray` put one into a window where there is none.

This guide is opening a film, its pictures, showing them on a video
layer, its sound, keeping them together, moving in it, its tracks and
subtitles, what decodes what, writing a film's packets, encoding a
film, writing a codec module, reading a stream for a decoder, writing a
stream's headers, what the encoders share, and encoding on the chip.

## Opening a film

```zig
const vcb: *VideoCodecBase = @ptrCast(sys.OpenLibrary(vc.VIDEOCODECNAME, 1) orelse return);
var err: i32 = 0;
const film = vcb.OpenVideoStream(&[_]utility.TagItem{
    .{ .tag = vc.VCA_Name, .data = @intFromPtr("SD0:Films/trip.mp4") },
    .{},
}, &err) orelse {
    _ = Printf(dl, "%s\n", .{vcb.VideoErrorText(err)});
    return;
};
defer vcb.CloseVideoStream(film);
var info: vc.VideoStreamInfo = .{};
vcb.GetVideoStreamInfo(film, &info);
```

The info says what the pictures are - `codec`, `width` and `height` as
shown, the frames a second as `rate_num` / `rate_den` - how long the film
lasts, and its sound: `sound_codec` (audiocodec's `ACODEC_*`, 0 for
none), `sound_rate` and `sound_channels`. A film whose pictures nothing
here decodes does not open: `VCERR_NOCODEC` - H.264 on a machine without
the chip's decoder (no module in `LIBS:codecs/` decodes it there),
MPEG-4 Part 2 anywhere. One whose sound nothing
decodes opens without sound. `VCA_Sound` FALSE leaves the sound closed;
a film read through `VCA_ReadFunc` - a download - has its pictures only,
and cannot move.

## The pictures

```zig
var frame: vc.VideoFrame = .{};
while (vcb.DecodeVideoFrame(film, &frame) == vc.VCERR_OK) {
    waitUntil(frame.time);
    _ = gfx.ScaleYUVPixelArray(rp, &frame.picture, &.{ .x = 0, .y = 0, .w = frame.width, .h = frame.height }, &inside);
    vcb.ReleaseVideoFrame(film, &frame);
}
```

A frame is the decoder's own memory, lent: nothing is copied, and the
planes stay as they are until `ReleaseVideoFrame` gives them back. Up to
`VIDEO_HELD_FRAMES` (three) may be held at once - one shown, one waiting
its turn - and a fourth `DecodeVideoFrame` is `VCERR_BUSY`. `picture` is
an `rtg.RtgYuv` with its layout and colours set, as the stream says them -
NV12 for a chip's frame, I420 for a software decoder's, in JFIF's full
range for Motion JPEG - so graphics takes it as it is. Its `matrix`,
`transfer`, `primaries`, `range`, `depth` and `peak` are the stream's
own: a film of high dynamic range comes out in PQ or HLG, in BT.2020's
red, green and blue, often ten bits a sample, and graphics maps it into
the screen's range as it puts it down. The chip's frames say it too -
the hardware reports none of it, so chip.vcodec reads it: an H.264 or
H.265 track's setup record, a VP9 key frame's header, an AV1 sequence
header in the av1C or the first packets, and the light in the SEI or
metadata that comes with the first pictures. `time` is in
microseconds from the start of what the film presents; `number` counts
the frames handed out. `VCERR_CORRUPT` is one picture the decoder
stopped on: calling again goes on with the next. `VCERR_END` follows the
last.

`width` and `height` are the picture as it is shown: what the stream
crops off its coded size - H.264's and H.265's cropping window - taken
off, and since videocodec.library 1.22 what the container crops as well,
a Matroska file's PixelCrop or an MP4's clean aperture (`clap`, see
[Writing a film](#writing-a-film)), the planes starting where the part
shown does; a crop at the left or the top is taken in whole pairs of
pixels, as far as 4:2:0's colour lets a picture start.
`GetVideoStreamInfo` says the same size.

### Decoded ahead

```zig
const film = vcb.OpenVideoStream(&[_]utility.TagItem{
    .{ .tag = vc.VCA_Name, .data = @intFromPtr(path) },
    .{ .tag = vc.VCA_DecodeAhead, .data = 3 },
    .{},
}, &err) orelse return;
```

How long a frame takes to decode depends on the frame. A key frame
holds a whole picture, and the frames between hold what changed: in a
4K AV1 film an AMD graphics device's decoder takes up to 40 ms for the
large ones and a few for the rest, while at 60 frames a second each
frame has 16.7 ms. Decoded when it is due, every large frame is late.
With `VCA_DecodeAhead` (since 1.14) a process of the library's decodes
that many frames ahead - up to `VIDEO_MOST_AHEAD`, four - into a queue,
and `DecodeVideoFrame` takes the next from it. It waits only when the
queue is empty, so the frames around a large one make up for it. The
calls stay the same: frames are given back with `ReleaseVideoFrame`,
and `SeekVideo` empties the queue and starts again at the key frame.
The program still holds three at most. Each place in the queue is a
frame the decoder lends: about 3 MiB at 1080p, 12 MiB at 4K. A film
read through `VCA_ReadFunc` is decoded on the program's task as before,
since its function is the program's. Movie and videocodec.datatype
decode three frames ahead.

## On a video layer

Where the screen's display has a video layer
([Video layers](rtg.md#video-layers)), the frame is handed to it as it
is, and the processor does nothing more for it:

```zig
var board: usize = 0;
ib.GetScreenAttrs(screen, &[_]utility.TagItem{ .{ .tag = sc.SA_Board, .data = @intFromPtr(&board) }, .{} });
// What the frames will be: a display whose controller cannot make its
// colours out of them hands out no layer at all.
const kind = [_]utility.TagItem{
    .{ .tag = rtg.RTGVA_Matrix, .data = frame.picture.matrix },
    .{ .tag = rtg.RTGVA_Transfer, .data = frame.picture.transfer },
    .{ .tag = rtg.RTGVA_Primaries, .data = frame.picture.primaries },
    .{ .tag = rtg.RTGVA_Range, .data = frame.picture.range },
    .{ .tag = rtg.RTGVA_Depth, .data = frame.picture.depth },
    .{},
};
const layer = rb.OpenVideoLayer(@ptrFromInt(board), &kind);
// The film's box in the window filled with layer.key, the layer moved there.
const all = rtg.RtgRect{ .width = @intCast(frame.width), .height = @intCast(frame.height) };
if (rb.ShowVideoFrame(layer, &frame.picture, &all) == rtg.errors.RTGERR_OK) {
    if (shown) |*old| vcb.ReleaseVideoFrame(film, old);
    shown = frame;
}
```

Every frame videocodec hands out - every codec module's, the chip's and
the Motion JPEG ones - is where a layer reads it, with nothing of it left in the
caches. The frame shown stays lent until the next is shown: the
`VIDEO_HELD_FRAMES` are then one on the layer, one waiting, and one
being decoded. A program follows its window with the layer - on
`IDCMP_CHANGEWINDOW`, windowclass's `WMHI_CHANGEWINDOW` - and closes the
layer before it gives back the last frame. Movie does all of this, and
puts the film through graphics where it gets no layer.

A layer is asked for when the first frame is in hand, since nothing
before it says what the film's colours are, and a film of high dynamic
range or of ten bits gets none: the controller's converter knows one
matrix and no curve, so such a film is put down by graphics, which maps
it into the screen's range (`ScaleYUVPixelArray`). That costs the
processor the frames it would have cost on a board with no layer at all,
and the film looks as it should.

## The sound

`DecodeVideoSound` hands out the sound as audiocodec's `DecodeAudio`
does: 16-bit samples, the channels interleaved, at the info's rate - for
an audio.device stream of `AUDIO_S16` as they are. The pictures and the
sound may be decoded by two tasks at once, and should be: the sound on a
process that keeps audio.device fed, as Player does, the pictures where
they are shown. Each half is one task's at a time.

## Keeping them together

The sound sets the time. The frame to show is the one whose `time` has
come in what is heard: audio.device's position for the stream, less the
output's latency ([Keeping a picture in step](audio.md#keeping-a-picture-in-step)),
turned into microseconds by the sound's rate. A frame whose time is past
by more than a frame is given back unshown; one not yet due waits. A
film without sound keeps time by the timer instead.

## Moving

```zig
const landed = vcb.SeekVideo(film, 60 * 1_000_000);
```

`SeekVideo` moves the pictures to the key frame at or before the time -
a decoder can only start at one, and they are often seconds apart - and
the sound to that frame's time; it answers where it landed, so the
program sets its clock there. The next frame is that key frame. It is
called by the task that decodes the pictures, and waits for a piece of
sound being decoded on the other to be done. In a Matroska file the
pictures land on the key frame the last cue before the time names - a
muxer names every key frame, or the first of each cluster - and the
sound within a millisecond of that frame's time.

## Tracks and subtitles

A film may hold several sound tracks - other languages, a commentary -
and subtitles: SubRip's or SubStation Alpha's text, or a Blu-ray's
pictures (PGS). videocodec.library 1.3 lists them and chooses among
them.

```zig
var track: media.MediaTrack = .{};
var number: u32 = 0;
while (true) : (number += 1) {
    const flags = vcb.GetVideoTrack(film, number, &track);
    if (flags < 0) break; // VCERR_END: no more
    // track.kind, .codec, .language, .name; flags: VTRK_DECODED, VTRK_CHOSEN
}
```

`GetVideoTrack` fills in a track as media.library's `GetMediaTrack`
does and says whether something here decodes it and whether it is the
one playing or shown. A film starts with the tracks it marks - a
Matroska file's default sound track, and its subtitles marked forced and
default, else default (media.library's `MDA_Subtitles`); an MP4 marks no
subtitles - or with `VCA_SoundTrack` and `VCA_Subtitles`
(`VIDEO_NO_TRACK` for none) at OpenVideoStream.

`SelectVideoTrack(film, number, time)` chooses another while the film
plays: a sound track from `time` on - the rate and the channels may be
others, so a program that plays the sound on a process stops it first,
reads the info again and starts it anew - or subtitles, or
`VIDEO_NO_TRACK` for none.

```zig
var shown: vc.VideoSubtitle = .{};
if (vcb.GetVideoSubtitle(film, frame.time, &shown) == vc.VCERR_OK) {
    if (shown.start != last.start or shown.end != last.end) draw(&shown);
}
```

`GetVideoSubtitle` says what shows at a frame's time: `VSUB_TEXT` - lines
of UTF-8 apart by `\n`, `VSUB_ITALIC` when all are in italics, SubRip's
tags and SubStation Alpha's codes taken out, of SubStation Alpha the
dialogue only (signs placed on the picture and drawings are left out) -
or `VSUB_BITMAP`: `width` by `height` pixels, 0xAARRGGBB, laid at `x`,
`y` of the frame, fitted to the film where the disc's canvas is another
size. `start` and `end` say how long the same thing shows: a program
draws it again only when they change. The subtitles are read ahead of
the film by a process of the library's, so the call never waits on the
file; after a seek they are read from five seconds before, for the
lines still showing. Movie draws text in the screen's font at an
eighteenth of the picture's height, white with a black edge, and lays a
picture over the film with graphics' `ScalePixelArray`, its coverage
mixed - over a video layer, where the film is seen through the key
colour, a pixel half covered or more is the subtitle's.

## What decodes what

| Pictures | Decoded by | On the VisionFive 2 |
|---|---|---|
| H.264 (baseline, main, high), 8-bit; H.265 (main, and main 10 shown in 8 bits); on an AMD graphics device VP9 too (profile 0, and profile 2's 10 bits shown in 8) and AV1 (main: 8 bits, and 10 shown in 8, film grain) | chip.vcodec: the chip, video.resource | 1080p about 145 frames a second, 720p about 300; on a Radeon 780M 1080p about 600 (H.264, H.265 and AV1), 720p H.264 about 900, 4K H.265 in 10 bits about 160, 4K AV1 in 10 bits 130 to 165, 1080p VP9 about 550, in 10 bits about 340 |
| H.264, every profile but SVC's and MVC's: up to 4:4:4 and 14 bits, fields, shown in 8 bits; what the chip refuses, and every H.264 where there is no chip | h264.vcodec: software, a worker task on each core, a picture each | 720p High 10 about 32 frames a second, 10 on one core; 1080p High about 20, 720p about 52 |
| H.265: Main, Main 10, Main Still Picture and the range extensions' profiles - grey to 4:4:4, up to 16 bits - shown in 8 bits; the base layer of a stream in layers; what the chip refuses, and every H.265 where there is no chip | hevc.vcodec: software, a worker task on each core, a picture each | 1080p about 25 frames a second, 720p about 55, 1080p 4:2:2 in 10 bits about 17 |
| VP8, every version (WebM, Matroska) | vp8.vcodec: software, a worker task on each core, a frame each | 720p about 84 frames a second, 1080p about 34; 27 and 11 on one core |
| VP9, every profile: 8, 10 and 12 bits, 4:2:0, 4:2:2, 4:4:0, 4:4:4 (WebM, Matroska), shown in 8 bits; what the chip refuses, and every VP9 where there is no chip | vp9.vcodec: software, a worker task on each core, a frame each | 720p about 53 frames a second, 1080p about 30, 720p in 10 bits about 38; 18, 9 and 12 on one core |
| AV1, every profile: 8, 10 and 12 bits, grey, 4:2:0, 4:2:2, 4:4:4, film grain (MP4, WebM, Matroska), shown in 8 bits; what the chip refuses, and every AV1 where there is no chip | av1.vcodec: software, a worker task on each core, a frame each | 1080p about 15 frames a second, 720p about 27, 720p in 10 bits with film grain about 18 |
| Motion JPEG, baseline: grey, 4:2:0, 4:2:2, 4:4:4 | mjpeg.vcodec: software, on the calling task | about a second for a 1080p picture: small pictures only |
| MPEG-4 Part 2 | nothing | - |

The software modules but mjpeg.vcodec are on the 64-bit machines' disks
alone: the ESP32s have neither the room on their flash disks nor the
speed.

The sound is audiocodec.library's: AAC-LC
([AAC and MP4](audio.md#aac-and-mp4)), AC-3 and E-AC-3 mixed into
stereo ([AC-3 and E-AC-3](audio.md#ac-3-and-e-ac-3)), DTS's core
([DTS](audio.md#dts)) on the 64-bit machines, and in a Matroska
file MP3, FLAC and Vorbis too ([Matroska](audio.md#matroska)); another
codec leaves the film without sound. Subtitles (1.3): SubRip,
SubStation Alpha (ASS and SSA), MP4's timed text and PGS, read by the
library.

## Writing a film

```zig
const mb: *MediaBase = @ptrCast(sys.OpenLibrary(media.MEDIANAME, 1) orelse return);
var err: i32 = 0;
const copy = mb.OpenMediaWriter(&[_]TagItem{
    .{ .tag = media.MDA_Name, .data = @intFromPtr("RAM:trip.mkv") },
    .{ .tag = media.MDA_Kind, .data = media.MEDIA_MKV },
    .{ .tag = media.MDA_Title, .data = @intFromPtr("Trip") },
    .{},
}, &err) orelse return;
var track: media.MediaTrack = .{};
_ = mb.GetMediaTrack(film, 0, &track);
const pictures = mb.AddMediaTrack(copy, &track);
var packet: media.MediaPacket = .{};
while (pictures >= 0 and mb.ReadMediaPacket(film, 0, &packet) == media.MERR_OK) {
    if (mb.WriteMediaPacket(copy, @intCast(pictures), &packet) != media.MERR_OK) break;
}
const done = mb.CloseMediaWriter(copy);
```

media.library writes MP4 and Matroska files too (1.13), packets that
are already coded: `OpenMediaWriter` takes where the bytes go - a file
to make (`MDA_Name`), one the program has open (`MDA_FileHandle`) or a
function of its own (`MDA_WriteFunc` with `MDA_WriteData`) - the kind
(`MDA_Kind`, `MEDIA_MP4` without it) and the tags, the same as
`GetMediaAttrs` hands out, the texts and numbers themselves.
`AddMediaTrack` takes a track as `GetMediaTrack` describes one, its
setup in the form it is handed out (the avcC, hvcC or av1C record, the
AudioSpecificConfig, Opus's dOps, FLAC's metadata blocks), and answers
its number in the file; `WriteMediaPacket` takes the packets as
`ReadMediaPacket` hands them out - each track's in the order they are
decoded, the tracks side by side by when they are decoded - and
`CloseMediaWriter` finishes the file. A track copied from a file a
reader opened is written as it was: read back, its packets have the
same bytes, key flags and times.

An **MP4** is written in fragments: a head that describes the tracks
and holds no packet, then a fragment at each key picture of the first
track of pictures - every two seconds in a file of sound alone - each
its own index (`moof`) and its packets (`mdat`), then the fragments'
index (`mfra`). A file cut off keeps every fragment before the cut. An
MP4 carries H.264, H.265, AV1 and Motion JPEG, AAC, MP3, Opus, FLAC and
ALAC; its times are each track's ticks, so a track copied from an MP4
keeps its very ticks and its edit. Pictures from a Matroska file, which
keeps only when each is shown, are given decode times of their own in
the order they are shown, and an edit that starts them as far later as
the deepest waits for its turn. media.library reads MP4s in fragments
as well - its own, and ffmpeg's `-movflags +frag_keyframe+empty_moov` -
walking every fragment when the file is opened for each track's length
and the list a seek looks in; it reads them where they lie, not through
a read function.

A **Matroska** file counts in milliseconds, a sound's priming as its
track's CodecDelay; its clusters begin at the key pictures, which its
cues name at the end, and its DocType is `webm` for a film of VP8, VP9
or AV1 with Opus or Vorbis. Where the file can go back, the sizes of its
segment and its clusters, its length and where its cues lie are put in
at the end; through a write function, which cannot, they are left as
not known, which a reader of a recording takes. The length runs to where
the last packet's sound or picture ends - a sound's padding at the end,
its block's DiscardPadding, is not in it, nor in the block's duration -
and a file read lasts as long as its longest track of pictures or
sound, each less its priming (mkv.container 1.8).

A **WebM** (`MEDIA_WEBM`, 1.15) is a Matroska file that keeps to what a
browser plays: VP8, VP9 or AV1 pictures and Opus or Vorbis sound.
`AddMediaTrack` refuses a track of any other codec - H.264, AAC,
subtitles - with `MERR_UNSUPPORTED`, so a program learns it before it
codes anything, and the file read is a Matroska file, `MEDIA_MKV`. An
**Ogg Opus** file (`MEDIA_OGG`, 1.15) is one track of Opus in Ogg's
pages, an `.opus` file, written by `ogg.container`; audiocodec.library
reads it ([Sound](audio.md#into-an-ogg-opus-file)).

A picture's track can be **cropped** (1.16): `crop_left`, `crop_top`,
`crop_right` and `crop_bottom` are the edges of the stored pictures
not shown, and `width` and `height` the part that is. A Matroska file
writes its pictures' whole size as PixelWidth and PixelHeight and the
edges as PixelCrop, its display size left to the default, the part
shown; an MP4 the whole size in the sample entry and the track's
header, the part shown as its clean aperture (`clap`) and its pixels
as square (`pasp`) - so a player that sets a display size, a track's
size or an AV1 frame's render size against the whole picture finds
them square. Both read it back the same way, and a track copied keeps
it. A track of **AV1** whose av1C's sequence
header codes frames larger than the track's size - by less than 64
each way, an encoder's padding to whole blocks - is given the rest as
its crop at the right and the bottom when it is added: an AV1 frame
says its size for showing as its render size, which some players pass
over, and the container's crop most honour: a film coded at 1280 x
656 for a picture of 1234 x 644 is shown at 1234 x 644 by ffmpeg from
either kind and by mpv from Matroska and WebM. mpv 0.42 takes no clean
aperture from an MP4, and shows the whole frame - the edge continued
where an encoder filled its padding so (below).

## Encoding a film

```zig
var err: i32 = 0;
const copy = vcb.OpenVideoWriter(&[_]TagItem{
    .{ .tag = vc.VCA_Name, .data = @intFromPtr("RAM:clip.mp4") },
    .{ .tag = vc.VCA_Width, .data = 1280 },
    .{ .tag = vc.VCA_Height, .data = 720 },
    .{ .tag = vc.VCA_RateNum, .data = 30 },
    .{ .tag = vc.VCA_BitRate, .data = 4_000_000 },
    .{},
}, &err) orelse return;
var frame: vc.VideoFrame = .{};
while (vcb.DecodeVideoFrame(film, &frame) == vc.VCERR_OK) {
    const written = vcb.WriteVideoFrame(copy, &frame);
    vcb.ReleaseVideoFrame(film, &frame);
    if (written != vc.VCERR_OK) break;
}
const done = vcb.CloseVideoWriter(copy);
```

videocodec.library writes films too (1.15). `OpenVideoWriter` takes
where the film goes - `VCA_Name`, `VCA_FileHandle`, or media.library's
`MDA_WriteFunc` with `MDA_WriteData` - its size (`VCA_Width`,
`VCA_Height`, both needed), its rate (`VCA_RateNum` / `VCA_RateDen`, 25
a second without), the codec (`VCA_Codec`, H.264 without), and how fine:
an average bit rate (`VCA_BitRate`, with `VCA_BufferBits` for the
buffer a player holds, a second's worth without), a quality from 1 to
100 (`VCA_Quality`), or a quantiser kept for every picture (`VCA_QP`, 0
to 51, 23 without any of them) - the first of these the tags have.
`VCA_KeyInterval` puts a key picture at least every so many frames -
every ten seconds without, 250 frames at most -, and h264.vcodec,
hevc.vcodec, av1.vcodec and chip.vcodec put one where the scene changes
too (`SceneCut`, below), counting the interval from it; the key pictures
are where an MP4's fragments and a Matroska file's clusters start.
media.library's `MDA_Kind` - `MEDIA_MKV` for Matroska, `MEDIA_WEBM` for
a WebM of AV1 and Opus - and its tags of the file, `MDA_Title` and the
rest, are handed on to `OpenMediaWriter` as they are.

`WriteVideoFrame` takes a frame as `DecodeVideoFrame` hands one out -
NV12 or I420 in 8 bits, the film's size - and `WriteVideoPicture` a
picture of red, green and blue, an `rtg.Surface` (a buffer's head, so a
bitmap is handed over as it is) in `rgba32`, `bgra32`, `rgb24`,
`bgr24`, `rgb565`, `argb1555` or `gray8`, converted to NV12 by the
library on every core. Frame n is shown at n frames of the rate;
`VCA_FrameTimes` takes each frame's own time instead, counted from the
first one's, and refuses one that does not rise (`VCERR_CORRUPT`) - and
tells the encoder the frames come at times of their own (1.21, below). A
frame refused - another size, a layout the encoder does not take - is
answered at its call and the film goes on; what breaks the film - a
file that cannot be written (`VCERR_WRITE`), an encoder that fails - is
answered by every call after it and by `CloseVideoWriter`, which
finishes the file with what it got. `GetVideoWriterInfo` says which
module encodes, the stream's profile and level, and the frames,
packets, key pictures and bytes written so far; the level is the
number the stream carries, which each codec counts its own way, and
`VideoLevelName(codec, level)` says it as the codec names it ("4.1",
"1b").

The chip's encoder is tried first: chip.vcodec encodes through
video.resource where the chip has an encoder - an AMD graphics device's
video block on x86-64 H.264, H.265 and AV1, the VideoCore's firmware
on the Raspberry Pi 4B and the Compute Module 4 H.264 (see
[Encoding on the chip](#encoding-on-the-chip)). Where it has none - the
VisionFive 2, the Pi 5, QEMU - or the film is one the chip does not
take (larger than it codes, a rate it does not hold, a profile it does
not code - baseline on the VideoCore), chip.vcodec opens no encoder,
and h264.vcodec, hevc.vcodec or av1.vcodec encodes the film
in software; a program that writes films need not know which.
chip.vcodec feeds the chip NV12 - an I420 frame's chroma is woven into
pairs on the way - with a key picture every `VCA_KeyInterval` frames
and one where the scene changes, the interval counted from it, and its
packets are its pictures' units after their lengths, as the file holds
them. A cut is found as hevc.vcodec and av1.vcodec find it, by
videoencode.library's cut measure of each picture's brightness
(`MeasureCut`, below), while the chip codes the picture before. Without
videoencode.library no cut is looked for. On the AMD device it writes the stream's headers
itself with videoparse.library from what the chip says it codes to -
the rate and the colours in the sequence as h264.vcodec, hevc.vcodec
and av1.vcodec write them - and the avcC, the hvcC or the av1C from
them, AV1's packets its OBUs as the chip wrote them, the sequence
header before each key frame; the VideoCore's
firmware writes its own, so chip.vcodec codes one black picture when it
opens and takes the avcC from that picture's parameter sets: the
stream's profile, level and colours are what the firmware's sequence
says. Its packets that repeat the avcC's sets leave them out. The
firmware places the key pictures of its period itself, and is asked
for one where the scene changes (`VEPIC_KEY`).

A film the chip cannot code at its own size - the AMD device codes 64
columns at a time across and 16 rows down, H.264 whole macroblocks -
is coded at the next size it can, the rest filled with the picture's
last column and last row repeated: a player shows the film at its size
by the stream's crop - H.264's and H.265's cropping window - or, for
AV1, by the container's crop media.library writes from the sequence
header (above), and one that ignores every crop shows the edge
continued. A recording of a window of 1234 x 644 in AV1 is coded at
1280 x 656, its frames' render size 1234 x 644, its file cropped by 46
columns and 12 rows. AV1 at a height that is a multiple of 8 and not
of 16 - 1080 rows - is coded two rows taller, which the chip fills
itself, in black, and the container crops.

What the numbers mean is said in the stream and in the container alike,
so a player shows the colours right: BT.709 at 720 rows and more,
BT.601 below, video's range, unless `VCA_Matrix`, `VCA_Range`,
`VCA_Primaries` and `VCA_Transfer` (rtg's `RTGYUV_*` numbers) say
otherwise - a frame's numbers are taken to mean what the writer was
opened with, and a picture of red, green and blue is converted by them,
its colour placed where H.264 places it unless a stream says otherwise:
beside the left pixel of each pair, between its two rows.

h264.vcodec encodes **H.264** in software: I and P pictures, a
reference each, a slice a picture, quarter-sample motion, and nothing
held back, so a frame's packet is written before `WriteVideoFrame`
returns and its times are the frame's. Its stream carries the rate (VUI
timing) and the colours; its SPS and PPS are the track's avcC, in no
packet. The level is the lowest the size, rate and bit rate fit, or
`VCA_Level`'s where that is higher.

`VCA_Profile` is the profile, as H.264 numbers them:

| `VCA_Profile` | Written | Coded with | High's film, for the same picture |
|---|---|---|---|
| 66 (Baseline), 88 (Extended) | Constrained Baseline | CAVLC, 4x4 transforms | some 12% smaller |
| 77 (Main) | Main | CABAC | 1 to 3% smaller, 4 to 6% at `VENC_PRESET_FAST`, under 1% at `VENC_PRESET_FASTEST` |
| 0, 100 (High), 110, 122, 244 | High | CABAC, 8x8 transforms besides 4x4, Intra_8x8 | |

0, the default, is High: its films are the smallest, and every decoder
made to play films takes it. Baseline is for a decoder that takes
nothing more. The profiles whose decoders take High's streams - High 10,
High 4:2:2, High 4:4:4 Predictive - are written as High, Extended as
Constrained Baseline, which it contains; any other number is refused
(`VCERR_UNSUPPORTED`). `GetVideoWriterInfo` says the profile written.

`VCA_Preset` is how much work a picture is worth: how far and how
finely the motion search looks, which of a macroblock's partitions it
tries, and which intra predictions and transforms a P picture weighs.
`VENC_PRESET_FASTEST` is for recording as it happens: its search stops
at the whole sample, which spares the reference's half-sample planes -
on a machine whose memory is slow for its cores, a part of each
picture's time that more cores do not shorten -, and a P picture's
intra macroblocks are Intra_16x16, its inter ones' residual 4x4
transforms. The other presets go to the quarter sample.

| `VCA_Preset` | Searches | Bits against MEDIUM: High (Main) | 720p a second, one core / four | 1080p | 1080p on a Compute Module 5, one core / three |
|---|---|---|---|---|---|
| `VENC_PRESET_FASTEST` | the whole macroblock alone, 8 steps out, whole samples | +22 to 76% (+22 to 71%) | 89 / 317 | 42 / 155 | 12.7 / 27.0 |
| `VENC_PRESET_FAST` | the same, to the quarter sample | +2 to 8% (+4 to 17%) | 69 / 243 | 30 / 111 | 8.2 / 16.9 |
| `VENC_PRESET_MEDIUM`, the default | 8x8 blocks and halves where the whole is predicted poorly, 24 steps | | 44 / 154 | 20 / 75 | 5.4 / 12.4 |
| `VENC_PRESET_SLOWEST` | 8x8 blocks and halves everywhere, 32 steps | -0.1 to 1.1% (-0.5 to 1.3%) | 29 / 103 | 12 / 47 | 3.7 / 9.1 |

The bits are those of five film clips at 720p and 1080p, at QP 22, 28
and 34, for the same picture quality (Bjontegaard rate); the pictures a
second those of a film in High at QP 28 on a Ryzen 9 9950X, the module
built as the system builds it (ReleaseSafe, x86-64-v2), the best of six
runs, and on the Compute Module 5 those of another at 6 Mbit/s,
`C:test/VidEnc` with `MEMORY` timing the encoder alone, the best of
two.

`VCA_Cores` is how many cores it codes on, 0 - the default - for all
the machine runs: a frame is coded in `WriteVideoFrame` on lanes - the
caller's, and a worker task on each other core a step below the
caller's priority - each taking the next row of macroblocks once the row
above is two macroblocks ahead, while whichever lane is free writes the
stream in order behind them and runs the deblocking filter behind the
writing, a row or two after the samples were made, while they are still
in the caches. The film is the same, byte for byte, on any number of
cores; four code it three to four times as fast as one.

It takes some 12 MiB for a 720p film and 26 MiB for 1080p on one core -
9 and 20 MiB at `VENC_PRESET_FASTEST`, which makes no half-sample
planes -, and 0.8 and 1.2 MiB more for each other core: two pictures,
their luma with the margins the motion search reads past its edges, and
the source, the reference's half-sample planes where the search reads
them, what it keeps of each macroblock, and the buffer a slice is coded
into, as large as the worst a slice can be.

hevc.vcodec encodes **H.265** in Main, with `VCA_Codec` set to
`VCODEC_H265`: I and P pictures - a P picture predicted from the one
before it, an IDR picture at each key picture - one slice segment a
picture, CABAC, CTUs of 32 x 32 down to coding units of 8 x 8, the
deblocking filter and SAO, quarter-sample motion, and nothing held
back. Its stream carries the rate (VUI timing) and the colours; its
VPS, SPS and PPS are the track's hvcC, in no packet - `hvc1` in an MP4,
`V_MPEGH/ISO/HEVC` in Matroska. It takes about 36 MiB for a 1080p film,
17 MiB for 720p. Its films are a quarter to a half smaller than
h264.vcodec 1.9's Constrained Baseline at the same PSNR; one core of a
Ryzen 9 9950X codes 3.6 pictures of 720p a second at
`VENC_PRESET_FASTEST` and `VENC_PRESET_FAST`, 2.1 at
`VENC_PRESET_MEDIUM` and 1.0 at `VENC_PRESET_SLOWEST`. The level is
the lowest the size, rate and bit rate fit, or `VCA_Level`'s - as
general_level_idc numbers it, thirty times the level - where that is
higher. `VCA_Preset` says how hard it looks: `VENC_PRESET_FASTEST` and
`VENC_PRESET_FAST` its fast decisions - no unit cut in halves for its
motion -, `VENC_PRESET_MEDIUM` its medium ones (without the tag), and
`VENC_PRESET_SLOWEST` its slow ones - intra coding weighed in every
unit, every quarter-sample position predicted exactly. `VCA_Profile` is
0 or 1, Main; another is refused. It codes on one core, the caller's,
whatever `VCA_Cores` says.

av1.vcodec encodes **AV1** in Main, 4:2:0 in 8 bits: key frames and
inter frames from the frame before, one tile, 64x64 superblocks split
down to 8x8, intra modes with chroma from luma, motion to an eighth of a
sample, the loop filter and CDEF tried on every frame, and nothing held
back. A packet is a temporal unit as MP4 and Matroska keep it - the
sequence header before a key frame, then the frame - and the sequence
header is the track's av1C too; it carries the rate (its timing info)
and the colours. `VCA_QP` is H.264's scale for AV1 as well: the qindex
whose quantiser step is that QP's (22 is qindex 56, 28 is 107), so a QP
asks for the same quality of either codec - in AV1 in 10 to 60 % fewer
bytes, by the films it was measured on. `VCA_Preset` chooses how hard
it searches: on one core of a Ryzen 9 9950X a 720p frame takes about
0.46 s at `VENC_PRESET_FAST` and below, 1.05 s at `VENC_PRESET_MEDIUM`
and 6.3 s at `VENC_PRESET_SLOWEST`. It codes on one
core, and takes about 19 MiB for a 720p film. The level is the lowest
the size, rate and bit rate fit, or `VCA_Level`'s (AV1's
seq_level_idx) where that is higher.

### Without an encoder on the chip

On a machine whose chip encodes nothing, every film is coded in
software, and the speeds are the cores'. A Compute Module 5 - four
Cortex-A76 cores - encodes 1080p in H.264 High at 27.0 pictures a
second on three cores at `VENC_PRESET_FASTEST` and 28.1 on four, at
`VENC_PRESET_MEDIUM` 12.4 and 14.2 - the encoder alone; converting a
film decodes it as well. Its memory moves some 2.4 GB a second however
many cores ask for it, so what only moves samples - the source copied
in, the reference's planes made - takes as long on three cores as on
one: 13 ms of each 1080p picture at `VENC_PRESET_FAST` and slower, 4 at
the fastest preset, which makes no half-sample planes. The deblocking
filter, which reads each picture and writes it back, is bound by it
too once three cores share it: 3.4 ms of a 1080p picture on three, 4.4
on one. H.265 and AV1 at 720p and the fastest preset make about two
pictures a second each.
There a recording is made at `VENC_PRESET_FASTEST`, in H.264 - 1080p at
25 pictures a second takes three of the four cores -; a film is
converted at its full size off line, as a job that runs while nothing
waits for it, and H.265 and AV1 are for files that are kept.

### With sound

```zig
const copy = vcb.OpenVideoWriter(&[_]TagItem{
    .{ .tag = vc.VCA_Name, .data = @intFromPtr("RAM:clip.mp4") },
    .{ .tag = vc.VCA_Width, .data = info.width },
    .{ .tag = vc.VCA_Height, .data = info.height },
    .{ .tag = vc.VCA_RateNum, .data = info.rate_num },
    .{ .tag = vc.VCA_RateDen, .data = info.rate_den },
    .{ .tag = vc.VCA_FrameTimes, .data = 1 },
    .{ .tag = vc.VCA_SoundRate, .data = info.sound_rate },
    .{ .tag = vc.VCA_SoundChannels, .data = info.sound_channels },
    .{},
}, &err) orelse return;
const frame_us: i64 = @intCast(@as(u64, info.rate_den) * 1_000_000 / info.rate_num);
var heard: u64 = 0; // frames of sound handed over
while (vcb.DecodeVideoFrame(film, &frame) == vc.VCERR_OK) {
    const ends: u64 = @intCast(@divFloor((frame.time + frame_us) * info.sound_rate, 1_000_000));
    _ = vcb.WriteVideoFrame(copy, &frame);
    vcb.ReleaseVideoFrame(film, &frame);
    while (heard < ends) { // the sound up to this frame's end
        const got = vcb.DecodeVideoSound(film, samples.ptr, @intCast(@min(ends - heard, 1024)));
        if (got <= 0) break;
        _ = vcb.WriteVideoSound(copy, samples.ptr, @intCast(got));
        heard += @intCast(got);
    }
}
// the rest of the sound, then its end
_ = vcb.WriteVideoSound(copy, null, 0);
const done = vcb.CloseVideoWriter(copy);
```

`VCA_SoundRate` gives the film a sound track (1.16): its channels
(`VCA_SoundChannels`, two without), its codec (`VCA_SoundCodec`,
audiocodec.library's `ACODEC_AAC`, or `ACODEC_OPUS` from
audiocodec.library 1.21 - the ones there are encoders for; another is
`VCERR_UNSUPPORTED`; Opus is coded at 48 kHz and AAC at the nearest of
its rates, the sound converted to it from another; AAC without the
tag, Opus in a WebM, which carries no AAC (1.20)) and its bit rate
(`VCA_SoundBitRate`, the encoder's choice without - 64 kbit/s a channel
for AAC, 48 and 3 more for Opus). The writer opens audiocodec.library's encoder and adds
a second track: the encoder's setup (AAC's AudioSpecificConfig, Opus's
dOps) as its setup, the encoder's priming as its delay, which the
track's edit leaves out. `WriteVideoSound` takes
16-bit samples, the channels interleaved, as `DecodeVideoSound` hands
them out, any number at a time, and null for the end; `CloseVideoWriter`
ends a sound that was not ended. A film opened without sound answers it
`VCERR_NOSOUND`; samples after the end, `VCERR_END`.

The sound is one stream from the film's start: its first frame is heard
when the first picture is shown - so a film whose pictures begin late
leaves the sound before them out. Its packets and the pictures' go into
the file in the order they are decoded: a track's packets wait for the
other's while that one may still bring an earlier one, **up to a second
of their own**, and then go all the same. A second is what a program
feeding both tracks by the clock never comes near - AAC holds back
43 ms at 48000 Hz, a frame of pictures one - and it bounds what waits:
a second of 8 Mbit/s pictures is a megabyte, a copy of each packet in
memory of the writer's own. A program that hands the sound over after
each frame, up to its end, gets a file whose tracks never run apart by
more than a packet. The sound's length is kept to the frame: its last
packet, filled up with silence, says how much of it is played - a
Matroska file's block with its padding, an MP4's edit with its length
where the file can go back (mp4.container 1.6). `GetVideoWriterInfo`
says the sound's codec, its rate as it is handed in (1.19), its
channels and bit rate, and the frames, packets and bytes of it written
so far.

### A live source

```zig
const copy = vcb.OpenVideoWriter(&[_]TagItem{
    .{ .tag = vc.VCA_Name, .data = @intFromPtr("Work:screen.mp4") },
    .{ .tag = vc.VCA_Width, .data = screen.width },
    .{ .tag = vc.VCA_Height, .data = screen.height },
    .{ .tag = vc.VCA_RateNum, .data = 60 }, // at most 60 a second
    .{ .tag = vc.VCA_BitRate, .data = 4_000_000 },
    .{ .tag = vc.VCA_FrameTimes, .data = 1 },
    .{ .tag = vc.VCA_PictureFormat, .data = @intFromEnum(rtg.PixelFormat.bgra32) },
    .{},
}, &err) orelse return;
// ... whenever the screen changed:
_ = vcb.WriteVideoPicture(copy, screen, microseconds_since_start);
```

A screen recorder hands the writer a picture only when something
changed, each with the time it was taken - nothing at all while the
screen stands still, two a second while someone types, the rate's
fill while a window is dragged. `VCA_FrameTimes` makes such a film
(1.21): the rate (`VCA_RateNum` / `VCA_RateDen`) is the most pictures a
second, the times say when each is shown, and the encoder is told the
pictures come at times of their own. Under a bit rate h264.vcodec,
hevc.vcodec and av1.vcodec then spend by the time
(videoencode.library's `VERATEF_TIMES`, 1.4): the time since the
picture before brings its bits into the decoder's buffer, what a
still stretch brings above the buffer is spilled and not owed after
it, and each picture is planned at the rate - up to 3 QP finer after a
pause, so the first picture after a still second takes what the buffer
holds, but the motion after it does not run over the rate. A key
picture comes once `VCA_KeyInterval` pictures' time at the rate has
passed - ten seconds without - however few pictures came, and at the
scene changes as before; the stream's timing says no fixed rate (H.264's
`fixed_frame_rate_flag`, AV1's `equal_picture_interval` 0). In an MP4 a
picture lasts until the next one: a picture before a still stretch is
shown until the next comes, across the fragments too (mp4.container
1.8). In host tests a desktop at 1 Mbit/s - motion, a still second,
motion again, then a picture every half second - spends each second of
motion within 0.95 and 1.15 Mbit, the still one nothing, the sparse
ones under 100 kbit at a QP ten finer, with a key picture at ten
seconds of time.

`VCA_PictureFormat` names the format of every picture
`WriteVideoPicture` will be given - `bgra32`, a screen's, or `rgba32`
(1.21). An encoder that converts such pictures to the stream's colours
itself is then handed them as they are (`SendVEncoderPicture`), and the
processor converts nothing: chip.vcodec on an AMD graphics device,
whose converter takes `VEFMT_BGRA32` and `VEFMT_RGBA32` and makes BT.709
- so a film of BT.709, the default from 720 rows, in video's range or
with `VCA_Range` `RTGYUV_FULL` the whole byte's. A film of another
matrix, the VideoCore (whose encoder takes NV12 and I420 alone), and
the software encoders are fed NV12 converted by the library as before.
`GetVideoWriterInfo`'s `unconverted` counts the pictures handed over
as they were. Where the encoder takes them so, a picture of another
format is refused (`VCERR_UNSUPPORTED`); the chip's encoder opened for
RGB does not look for scene changes, which it would need the
brightness for.

A picture **smaller than the film** - a window of an odd size, recorded
into a film whose size must be even - fills the film's top left, its
last column repeated to the right edge and its last row to the bottom:
converted so, or for an encoder that takes it as it is, copied into a
picture of the film's size first. A larger one is refused.

The chip's own rate control is told the rate and budgets each picture
as one at it: under a bit rate pictures that come less often spend
less than the bit rate, never more, and a still stretch's bits are not
made up after it. A recording on the chip whose quality should hold
however seldom the screen changes is better made with `VCA_Quality`
or `VCA_QP` than with `VCA_BitRate`. chip.vcodec puts the key pictures
by the time as the software encoders do.

`C:test/LiveEnc TO <file>` records a desktop it draws itself - a window
dragged across it, a still stretch, a line typed into it, a page
scrolled - as a recorder would, and says each second's bits, the key
pictures, the pictures the encoder took as they were and the
milliseconds a picture took in the writer; `WIDTH`, `HEIGHT`,
`SECONDS`, `FPS`, `RATE` or `QUALITY`, `KEY` and `CODEC` set it up, and
`CONVERT` leaves `VCA_PictureFormat` out, so the processor converts
every picture. In QEMU (q35) its 1280 x 720 desktop at 1 Mbit/s in
H.264 takes 0.61 to 0.66 Mbit in each second of the drag - its
pictures too plain to need more -, nothing in the two still ones, 15
kbit in each second of typing, 0.92 to 1.0 Mbit in each of scrolling
but the one with a key picture, 1.78, and the one after it, 0.83; the
key pictures come at 0, 8.5 and 16.8 s - the interval without
`VCA_KeyInterval`, 250 pictures at 30 a second, is 8.3 s -, and a
desktop of 641 x 361 makes a film of 642 x 362, its edges repeated.

### Recording the screen

`SYS:Programs/Recorder` puts a live source and the machine's sound
together: what the display shows, a window or a part of the display,
with what the machine plays and the microphone, into an MP4, a
Matroska file or a WebM. Its pictures come from a capture
([rtg](rtg.md#reading-the-display-back)) - `OpenDisplayCapture` on the
board of the front screen, with `RTGCA_Box` for a part and
`RTGCA_BitMap` for a window's own buffer, whole where others lie over
it (layers.library's `LATAG_GetBitMap` on the window's layer; where the
display's windows are not composed, the box of the display it lies
in) -, read at each tick of the pictures a second asked for: a read that
answers nothing changed writes nothing, and one that does hands the
picture, BGRA as the display has it, to the writer with the time it
was read (`VCA_FrameTimes`, `VCA_PictureFormat`, `VCA_Quality`). A
still display costs a picture's worth of bits at the start and next to
nothing after.

Its sound comes from audio.device: unit 2 (`AUDIO_UNIT_MIX`) hands back
what the output is handed - every program's sound, after the volume and
the equalizer as the listener hears it, or with the Recorder's `FLAT`
as it is mixed, before them -, unit 1 (`AUDIO_UNIT_RECORD`) the microphone, each on
its own clock. The film's sound is one stream from the first picture,
its frame `p` heard `p / 48000` seconds after it by the system's clock;
each read's answer says which of its source's frames was heard about
then - the mix's the output's latency (`AUDIOCMD_QUERY`'s `latency`)
later -, and the Recorder keeps each source on that place: the highest
lead of each second is half put right over the next, a frame dropped or
repeated at a time and 48 in a second at most, and a lead past 10 ms -
a source that stalled - goes in one step once the next second says so
too, so that a second of reads answered late moves nothing. A frame a source has not handed
over by the time it is due, 200 ms behind the clock, is silence. The
sound is made on a task of its own, a step above the encoding, and
handed to the writer between pictures; at the end both tracks are made
up to the moment the recording stopped - a last picture then, unless
that comes less than a picture's time after the one before, which
stands for the rest, so no two pictures lie closer than the film's
rate, and the sound for as long as the last picture lasts. At the end
the shell form says
the pictures and key pictures written, their bytes, the sound's frames,
what was dropped and repeated, how much of it was silent where a source
came late, the encoder and how busy the cores were.

`C:test/AVSync` plays a click once a second and flashes its window
white for 100 ms as each is heard - by the output's position less its
latency -, so a recording of it shows how far the pictures and the
sound are apart; `SECONDS` and `SIZE` (the window's inside, 160 pixels
without) set it up, and it says how many it flashed, the clicks that
went by before it could and how long it took. In QEMU (q35, eight
cores, an HDA output at 48000 Hz with 1024 frames of latency, H.264 by
the processor) a recording of the display, 1280 x 720, while a window
was dragged across it and `C:Play` played a song, took 20 s: 137
pictures - 20 to 22 a second while the window moved, one or two
otherwise -, 4 to 6 kbit in each still second and 45 to 63 in each
second of the drag, under a third of the eight cores. Its sound is the
song's, from where the recording began, each half second within 10
frames of it, the drags included, for as long as the emulated output
kept its time; where the host's own load held the emulator back, the
song comes as late in the film as it was played. A part of the display
that stood still for 10 s took two pictures and 174 bytes. A window
recorded while the clock lay over part of it shows each flash white to
its edges, 26 to 30 ms after its click; a recording of the whole
display 2 to 37 ms - the flash is read at the next tick of 30 a
second, 33 ms apart.

## Codec modules

The pictures' decoders are libraries of their own in `LIBS:codecs/`
(1.4), so one is replaced - or a new codec added - by copying its file
there, without videocodec.library. Each has the seven calls of
`sdk.interface.vcodec` ([md](../autodocs/vcodec.md)) and a ROM tag that
says what it decodes, a `ResidentVCodec` (`sdk.vcodec`):

```zig
pub export const h264_vcodec_tag: vcodec.ResidentVCodec linksection(".resident") = .{
    .resident = .{
        .match_tag = @ptrCast(&h264_vcodec_tag),
        .flags = exec.RTF_AUTOINIT,
        .version = 1,
        .type = .library,
        .name = "h264.vcodec",
        .id_string = "h264.vcodec 1.0 (30.10.2026)\r\n",
        .init = &init_table,
    },
    .codecs = vcodec.codecBit(vc.VCODEC_H264),
    .kind = vcodec.VCMOD_SOFTWARE,
    .priority = 0,
};
```

When a film is opened, videocodec reads the tag of each file there -
without loading it, and again only when the file changed - and tries the
modules that name the track's codec: a chip's (`VCMOD_CHIP`) before
software, the higher `priority` first. The file's name is the tag's,
which ramlib loads it by. The first whose `OpenVCodec` gives a decoder
decodes the track; `VCERR_NOCODEC` - the board has not the module's chip -
or another error passes it to the next. A decoder that reads in the
stream that it cannot decode it answers `ReceiveVCodecFrame` with
`VCERR_UNSUPPORTED` before its first frame, and the next module starts
again at the key packet.

Which module decodes a film's pictures `GetVideoDecoder` says (1.13):
its kind - `VCMOD_CHIP`, the machine's video decoder, or
`VCMOD_SOFTWARE`, the processor - its file in `LIBS:codecs/` and its
version. A chip's that refuses the stream has handed it on by its first
frame, so a program that shows the answer asks after that one:

```zig
var decoder: vc.VideoDecoderInfo = .{};
vcb.GetVideoDecoder(film, &decoder);
const by_chip = decoder.kind == sdk.vcodec.VCMOD_CHIP; // "chip.vcodec"
```

A decoder is asked for frames (`ReceiveVCodecFrame`); `VCERR_NEED_DATA`
has videocodec send the next packet (`SendVCodecPacket`), and
`VCERR_FULL` there has it take a frame first and send the packet again.
A packet's bytes are videocodec's for the call alone. Its frames are
`VideoFrame`s as a program gets them - 8-bit 4:2:0, each plane and row
on 16 bytes, where a display's video layer reads them and out of the
caches - its own memory, lent until `ReleaseVCodecFrame`, with
`private` its own. `FlushVCodec` is a seek.

A module that encodes (1.15) says so in its tag's `encodes`, a bit for
each codec, and has five calls more: `OpenVEncoder` takes a
`VEncParams` - the codec, size, rate, how fine, the key interval, the
preset, profile and level, the cores, what the numbers mean in H.273's
numbering - and answers `VCERR_NOCODEC` for a codec it does not encode,
`VCERR_UNSUPPORTED` for a setting it does not take; `GetVEncoderInfo`
gives the record a container keeps (the avcC, the hvcC), the profile,
level, largest packet and the frames held back (`delay`);
`SendVEncoderFrame` takes a frame - null for the end - and answers
`VCERR_FULL` while a packet waits to be taken; `ReceiveVEncoderPacket`
hands the packets out as `media.MediaPacket`s in the order they are
decoded, with their times, `VCERR_NEED_DATA` when it wants a frame and
`VCERR_END` after the end; `CloseVEncoder`. A module that does not
encode answers `VCERR_NOCODEC` to all of them. OpenVideoWriter tries
the modules whose tag says they encode the codec as a film's decoders
are tried: a chip's first, then by priority.

src/disk/libs/codecs/ has
chip.vcodec, h264.vcodec, hevc.vcodec, vp8.vcodec, vp9.vcodec,
av1.vcodec and mjpeg.vcodec, and
module.zig the base, init, Expunge and jump table every module there
shares.

media.library's containers are modules the same way (1.5):
`mp4.container`, `mkv.container` and `ogg.container` in `LIBS:codecs/`,
with the calls of `sdk.interface.mcontainer`
([md](../autodocs/mcontainer.md)) and the file they share,
`sdk.mcontainer`; the kind names the file, and without its module a
file is refused, `MERR_UNSUPPORTED`. A module that writes a kind says so
in its tag's `writes` and has `OpenContainerWriter`,
`AddContainerTrack`, `WriteContainerPacket` and `CloseContainerWriter`
(1.13): the library keeps where the bytes go and a buffer before it, the
module lays out the file. One that only writes - ogg.container, whose
files audiocodec.library reads - names no kind it reads (`kinds` 0),
and its reading calls answer `MERR_UNSUPPORTED` (1.15).
audiocodec.library's kinds are `.acodec` modules there
([Sound](audio.md)).

## Reading a stream

**videoparse.library** (`sdk.interface.videoparse`,
[md](../autodocs/videoparse.md)) reads an H.264, H.265, VP9 or AV1
stream for a decoder: the parameter sets, each picture's slice headers,
its order counts, the reference pictures it holds and the two lists
each slice decodes from, the references the stream lacks, and when each
picture is shown - for VP9 and AV1 each frame's uncompressed header and
its eight reference slots - and the light the film was mastered for, as
its SEI or metadata OBUs said it, with each picture (`peak_nits`). The
decoder decodes the samples - in software, as h264.vcodec, hevc.vcodec,
vp9.vcodec and av1.vcodec do, or on a chip that takes the parsed
slices. Its structures are in
`sdk.videoparse`, every field of the codecs' syntax in
`sdk.videoparse.h264`, `sdk.videoparse.hevc`, `sdk.videoparse.vp9` and
`sdk.videoparse.av1`.

```zig
const vpb: *VideoParseBase = @ptrCast(sys.OpenLibrary(vp.VIDEOPARSENAME, 1) orelse return);
defer sys.CloseLibrary(vpb.lib());
var why: i32 = 0;
// The track's avcC, hvcC or av1C, or null for Annex B; four slots of the
// caller's beyond the stream's, for pictures it still shows.
const parser = vpb.OpenVideoParser(vp.VPCODEC_HEVC, setup, setup_size, &[_]utility.TagItem{
    .{ .tag = vp.VPA_Slots, .data = 4 },
    .{},
}, &why) orelse return;
defer vpb.CloseVideoParser(parser);

var packet: vp.VideoPacket = .{ .data = bytes.ptr, .bytes = @intCast(bytes.len), .time = time, .flags = vp.VPPKT_ACCESS_UNIT };
_ = vpb.ParseVideoPacket(parser, &packet);
var event: vp.VideoEvent = .{};
while (true) {
    switch (vpb.NextVideoEvent(parser, &event)) {
        vp.VPERR_OK => {},
        vp.VPERR_NEED_DATA, vp.VPERR_END => break, // the next packet
        vp.VPERR_FULL => { // no slot free: a picture shown and given back
            showOldest(vpb, parser);
            continue;
        },
        else => continue, // a unit passed over
    }
    switch (event.kind) {
        vp.VPEV_SEQUENCE => makePictures(event.sequence.?),
        vp.VPEV_MISSING => fillGrey(event.picture.?.slot),
        vp.VPEV_PICTURE => beginPicture(event.picture.?),
        vp.VPEV_SLICE => decodeSlice(event.slice.?),
        vp.VPEV_DECODE => endPicture(),
        vp.VPEV_SHOW => queueToShow(event.slot, event.time),
        vp.VPEV_FREE => forget(event.slot), // ReleaseVideoSlot once it is not shown or read
        else => {},
    }
}
```

**A slot** names a picture, 0 up, handed out lowest first by
`VPEV_PICTURE` and `VPEV_MISSING`: a decoder keeps a picture's samples,
or a chip's reference surface, by its slot. A slot is the picture's
until the parser said `VPEV_FREE` of it and the decoder gave it back
with `ReleaseVideoSlot` - a picture may still wait to be shown, or be
read by another core, after the stream let go of it. `VPA_Slots` is
how many the decoder keeps beyond the stream's own: the frames it holds
to be shown and those its other cores still read. Where none is free
the next picture waits, `VPERR_FULL`, until one comes back.

**A packet** is the caller's until `NextVideoEvent` answers
`VPERR_NEED_DATA`: the parser reads a unit at a time as the events are
asked for. `VPPKT_ACCESS_UNIT` says the packet is a whole picture - an
MP4's or a Matroska track's is - so its `VPEV_DECODE` comes at its end
rather than with the next picture's first unit; `VPPKT_END` shows every
picture held and lets go of every slot. `ResetVideoParser` drops the
pictures for a seek and keeps the parameter sets: the next packet is
read as a stream's first, `VPEV_SEQUENCE` and all. An H.264 parser
takes some 265 KiB, an H.265 one some 330 KiB, most of it the parameter
sets.

**A VP9 stream** (`VPCODEC_VP9`, no setup) has no slices, parameter sets
or reordering: a packet is a frame, or a superframe of several - most
often a hidden one, a reference for the frames after it, and one shown.
Each frame is a `VPEV_PICTURE` with its header (`vp9`, the uncompressed
header with what stays from frame to frame applied) and the eight
reference slots as its references, in their order; one `VPEV_SLICE`
with the frame's bytes whole, the compressed header starting at
`data_bit`; `VPEV_DECODE`; and `VPEV_SHOW` when it is shown. A frame
that only shows a reference is a `VPEV_SHOW` of that slot alone, so a
slot can be shown more than once. `VPEV_SEQUENCE` comes before the first
frame and before one of another size or format; a frame may still be
predicted from references of other sizes. The stream takes nine slots
beyond `VPA_Slots`, and a VP9 parser some 26 KiB.

**An AV1 stream** (`VPCODEC_AV1`, the track's av1C as its setup, or
none) is OBUs: a packet is a temporal unit - the frames of one moment,
most often hidden ones and one shown - and is marked
`VPPKT_ACCESS_UNIT`. Each frame is a `VPEV_PICTURE` with its header
(`av1`, with what it takes from its primary reference and its
references applied), the sequence header (`av1_sequence`) and the eight
reference slots as its references, in their order; a `VPEV_SLICE` for
each tile, its bytes and its number (`tile`); and `VPEV_DECODE` after
the last. The frame a temporal unit shows - the last it shows, of a
stream in layers - is a `VPEV_SHOW` at the unit's end, whose `picture`
holds the header it is shown with: the frame's own, or for a frame
shown again that one's, with the film grain the frame was stored with.
`VPEV_SEQUENCE` comes before the first frame and before one of another
size or format. The OBUs of operating point 0 are read. The stream
takes ten slots beyond `VPA_Slots` - one more for the frame shown,
held until its unit ends - and an AV1 parser some 11 KiB.

## Writing a stream's headers

videoparse.library writes what an encoder puts around its pictures'
data, from the structures it reads them into: a header one of its
readers filled in, written and read again, comes back the same.

- `WriteH264Sps`, `WriteH264Pps` and `WriteH264Slice`; `WriteHevcVps`,
  `WriteHevcSps`, `WriteHevcPps` and `WriteHevcSlice`;
  `WriteAv1Sequence` and `WriteAv1Frame` write a header's syntax - a
  parameter set's RBSP, a slice header, an OBU's payload.
- `WriteNalUnit` makes an RBSP an H.264 or HEVC NAL unit - its header,
  its emulation prevention bytes, a start code or its length before it
  - and `WriteObu` a payload an OBU, its size in it.
  `WriteVideoDelimiter` writes an access unit delimiter, or AV1's
  temporal delimiter.
- `WriteVideoConfig` makes the avcC, hvcC or av1C record an MP4 or a
  Matroska track keeps (`MediaTrack.config`) from the stream's headers,
  wherever they came from - these calls, or a chip's encoder.

Each writes into a `vp.VideoBits`: a buffer, its size, and `bit_pos`,
the bit the next one goes to, the most significant of a byte first. A
byte is cleared as it is begun - the bits before `bit_pos` in it stay -
and no byte after it is read, so a header can follow another's last bit
and the data can follow the header in the same buffer. A call writes the
whole header or nothing: `VPERR_OVERFLOW` when the buffer is too small,
`overflow` set; `VPERR_CORRUPT` for a value the syntax cannot hold or a
header its parameter sets contradict; `VPERR_UNSUPPORTED` for what the
writers leave out. `bit_pos` stays where it was on each of them.

```zig
var rbsp: [512]u8 = undefined;
var stream: [4096]u8 = undefined;
var bits: vp.VideoBits = .{ .buffer = &rbsp, .size = rbsp.len };
var out: vp.VideoBits = .{ .buffer = &stream, .size = stream.len };
_ = vpb.WriteVideoDelimiter(&out, vp.VPCODEC_H264, 0, vp.VPNAL_START_CODE);
if (vpb.WriteH264Sps(&bits, &sps) != vp.VPERR_OK) return;
_ = vpb.WriteNalUnit(&out, vp.VPCODEC_H264, vp.h264.H264_NAL_SPS, 3, &rbsp, bits.bit_pos / 8, vp.VPNAL_START_CODE);
bits.bit_pos = 0;
_ = vpb.WriteH264Pps(&bits, &pps, &sps);
_ = vpb.WriteNalUnit(&out, vp.VPCODEC_H264, vp.h264.H264_NAL_PPS, 3, &rbsp, bits.bit_pos / 8, vp.VPNAL_START_CODE);
// The slice: its header, then the encoder's data in the same bits.
bits.bit_pos = 0;
var marks: vp.h264.H264SliceMarks = .{};
_ = vpb.WriteH264Slice(&bits, &header, &sps, &pps, &marks);
encodeMacroblocks(&bits); // up to rbsp_slice_trailing_bits
_ = vpb.WriteNalUnit(&out, vp.VPCODEC_H264, vp.h264.H264_NAL_IDR, 3, &rbsp, bits.bit_pos / 8, vp.VPNAL_START_CODE);
```

**Where a header ends:** a parameter set and an AV1 sequence header end
in their trailing bits, on a byte; an HEVC slice segment header on the
byte its data starts on, its byte_alignment( ) written. An H.264 slice
header and an AV1 frame header end on the bit after their last field:
CABAC's alignment and the slice data, or a frame header OBU's trailing
bits and a frame OBU's tile group, are the encoder's.

**A unit's last byte** is never 0: an RBSP ends in the byte of its stop
bit, or in cabac_zero_words, zero bytes in pairs, after which
`WriteNalUnit` puts the 3 that keeps them. A payload that would end the
unit in a single zero byte is refused.

**Marks** (`vp.VideoMark`, a bit and a length) say where the fields an
encoder settles late went: an H.264 slice's first_mb_in_slice and
slice_qp_delta (`H264SliceMarks`); an HEVC segment's first-segment
flag, its address, its SAO flags, slice_qp_delta and its loop filter
flag (`HevcSliceMarks`); an AV1 frame header's parts - tile info,
quantiser, delta and filter parameters, tx mode (`Av1FrameMarks`). A
field the header leaves out is marked where it would be, its length 0.

**Where the syntax has a choice** the writers hold to one way:

- H.264: the VUI when any of its fields differs from its default,
  without HRD parameters; a scaling list equal to its fall-back by its
  flag alone, one equal to the default as delta -8; the PPS's last
  fields when any of them says something. A slice says its reference
  counts where they differ from the PPS's.
- HEVC: one layer set and no HRD in the VPS; a slice's own short-term
  set said in full, not predicted from the SPS's; its long-term
  pictures said in the slice, not as entries of the SPS's list; the
  entry points' offsets in as many bits as the largest size takes; the
  deblocking override and the weights' flags where the slice's values
  differ from the picture's and the defaults. `nal_type` in the header
  says which kind of unit the segment goes in.
- AV1: the frame size said in full, not taken from a reference
  (frame_refs_short_signaling and found_ref 0); uniform tiles where the
  tiles are; loop filter deltas, segmentation and global motion said
  against `primary`, the header of the frame `primary_ref_frame` names;
  film grain said whole (update_grain 1). A decoder model's times are
  not written (`VPERR_UNSUPPORTED`).

A stream another encoder made reads back the same through them, except
for what the structures do not keep: HRD parameters are dropped, and a
set predicted from another, a field said where it had its default, a
frame size taken from a reference, come back said the writers' way.

## What the encoders share

**videoencode.library** (`sdk.interface.videoencode`,
[md](../autodocs/videoencode.md), its structures and numbers in
`sdk.videoencode`) is what an encoder in software weighs its choices
with, whatever the codec: h264.vcodec, hevc.vcodec and av1.vcodec open
it in `OpenVEncoder`, beside videoparse.library, and close it with the
encoder. Its calls are coarse - a whole search, a whole set of
candidates, a picture's quantiser - so a call is worth what it costs
to make.

- **Distortion.** `BlockDistortion` measures a prediction against the
  block it predicts: the sum of absolute differences (`VEDIST_SAD`), or
  the magnitudes of the 2-D Hadamard transform of the differences in
  4x4 parts (`VEDIST_SATD4`), in 8x8 parts (`VEDIST_SATD8`), or in 8x8
  ones where the block takes them (`VEDIST_SATD`), a part's sum halved
  once more with `VEDISTF_HALVED`. `CandidateDistortions` measures up to
  32 predictions of one block laid out side by side - an intra block's
  modes - in one call, those its mask leaves out ~0; `BlockSse` gives
  the sum of squared differences, in 64 bits.
- **Lambda and the step.** `QpLambda(qp, weight)` is
  `weight * 2^((qp - 12) / 3)`, what a bit costs against the distortion
  at a QP; `QpStep(qp)` the quantiser's step there, `2^((qp - 4) / 6)`.
  `StepIndex` finds the step nearest a wanted one in a table of steps,
  as AV1's quantiser indices are.
- **Rate control.** A `VeRateControl` is the caller's memory, set up by
  `InitRateControl` from a `VeRateSettings`: a quantiser kept for every
  picture, or an average bit rate through a decoder's buffer, its
  quantisers QPs (`VERATE_QP`) or indices into a table of steps
  (`VERATE_TABLE`). `RatePicture` chooses a picture's quantiser from its
  complexity - a model of bits times step over complexity, learned
  picture by picture - and the buffer; `RateRow` moves it from row to
  row (`VERATEF_ROWS`); `RateFits` says whether the buffer holds the
  picture as coded and `RateCoarser` makes it coarser to code it again;
  `RateAgain` says whether a new scene's first inter picture, which took
  more than twice what the model expected, is coded once more at the
  quantiser its own bits call for (hevc.vcodec and av1.vcodec ask it);
  `RateCoded` tells the model what the picture took, `RateRecount` what
  was written beside it later.
- **Scene cuts.** `SceneCut` says whether a picture starts a new scene
  from three sums an encoder measures of it over 16x16 areas by
  `VEDIST_SATD4` - against each area's own mean, against the reference,
  and the less of the two -: a cut is a picture the reference predicts
  hardly better than the means do (the less at least 0.985 of the
  means') and lies further from than noise would (twice the means' or
  more). `PictureCut` measures the sums itself from the picture's and
  the reference's brightness. A cut measure (`VeCutMeasure`, from
  `InitCutMeasure`) keeps each picture's brightness reduced to some 480
  samples across - a sample the mean of a square of 2 to 16 -:
  `MeasureCut` asks PictureCut of a picture and the one kept before it,
  `KeepCutPicture` keeps it for the next. hevc.vcodec, av1.vcodec and
  chip.vcodec measure their cuts so; h264.vcodec takes a cut where the
  cut measure finds one and SceneCut on its own sums agrees - sums
  measured on its lanes against the reference where each macroblock
  lies and where its last motion points. Reduced, a picture that pans
  or shakes fast is seldom taken for a cut: its areas still lie near
  where they were. Of ten minutes of a feature film at 1080p, 111 cuts
  by ffmpeg's scene score, PictureCut on the whole pictures found 107
  and took 109 other pictures for cuts, the cut measure 106 and 8,
  h264.vcodec's sums 107 and 12, those and the cut measure together 106
  and 7; of ten minutes of an animated film, 170 cuts, 165 and 1233,
  158 and 224, 166 and 515, 155 and 173. Of thirty seconds of the
  animated film's fastest action at 720p and 2 Mbit/s, H.265 at
  `VENC_PRESET_FASTEST` coded 138 key pictures where it coded 236
  measuring the whole pictures, in 1.7% fewer bits and 0.21 dB better,
  and AV1 138 where 232, 0.22 dB better; H.264 105 where it coded 143
  on its own sums, 0.7% fewer bits and 0.06 dB better, and at
  `VENC_PRESET_MEDIUM` 88 where 142, 0.19 dB better. Thirty seconds of
  its more usual pictures came out within 0.03 dB. The encoder codes a
  cut as a key picture and gives `RatePicture` `VERATE_CUT`: the inter
  pictures' running
  complexity, and the bound on how far their quantiser moves, start
  afresh with the new scene, and what a complexity costs is kept. A
  busy scene after a still one is so coded at the quantiser its own
  pictures need: held to the still scene's, three QPs a picture, its
  first pictures would empty the buffer and starve those after them.
  What a complexity costs in an inter picture was learned on the still
  scene, though, whose pictures are mostly skipped - in H.265 nine
  tenths of the film's first scene, a thirteenth of what the busy
  scene's inter pictures cost; in H.264 a third, a fourth -: the busy
  scene's first inter picture took 3.8 to 13 times what was expected and
  the pictures after it were starved all the same. hevc.vcodec and
  av1.vcodec code the first inter picture after a cut that takes more
  than twice what was expected, and more than a picture's share of the
  rate, again at the quantiser its own bits call for (`RateAgain`);
  the first inter pictures after the film's next three cuts took 0.1 to
  1.4 times, after its last - a busy scene after a quieter one - 1.9 to
  2.5. On the
  1080p film at 6 Mbit/s the ten pictures after its first cut keep 40.0
  dB and more in H.265 at FASTEST and 40.1 at MEDIUM where they fell to
  33.4 and 34.5, after its last 41.5 and 41.1 where they fell to 32.2
  and 39.1, and AV1's after its last 41.7 and 42.6 where they fell to
  29.2 and 30.0; H.265 and AV1 code the film 0.1 to 0.2 dB better at
  the same rate. h264.vcodec does not ask it: a still scene teaches its
  model a fourth of what a busy one costs, and coded again its pictures
  after the film's cuts gained 0.7 dB at worst and lost 2.7 dB after
  another cut, 5.6 dB after a flash (`RateAgain`'s BUGS).
  Under a constant quantiser a cut costs about what it would as an
  inter picture - its areas are coded intra either way - and gives a
  player a place to start. A flash - a picture or two lit very
  differently - may be taken for a cut, and the picture after it, the
  old scene back, mostly is one: both are coded as key pictures
  (SceneCut's BUGS give the figures). That a picture is a flash and no
  new scene shows only in the pictures after it, which an encoder that
  codes each picture as it comes has not seen; and the picture after a
  flash, predicted from the flash alone, costs as much coded as an
  inter picture. `PictureCut` takes 0.63 ms a 720p picture and 1.4 ms
  a 1080p one on one core of a Ryzen 9 9950X, the cut measure 0.13 to
  0.2 ms either: 0.27 and 0.17% of a picture's encode in H.265 at
  `VENC_PRESET_FASTEST` (233 and 809 ms) and 0.1% in AV1 (650 and 1220
  ms) the one, under a tenth of that the other.
- **The motion search.** `MotionSearch` takes a `VeMotionSearch`: the
  block and the reference's planes, the vectors to start from, stages
  of points weighed round the best so far - a hexagon, a diamond, a
  square, at any scale, a number of rounds or until nothing moves - by
  SAD on whole samples, then fine stages by a metric of the caller's on
  the fractions. Where the fractions are the mean of two planes of the
  reference (`VeLattice`, H.264's quarter samples), the library makes
  them; where the codec's own filter makes them, a `predict` hook does,
  and VEMSF_EXACT, VEMSF_CONFIRM say which positions are weighed that
  way. A vector's bits come from tables (`VeVectorRates`: by magnitude,
  an Exp-Golomb code past them, from the nearer of two predictors) or
  from a `rate_hook`. The vector found and its cost come back in a
  `VeMotionFound`.
- **CABAC.** `CabacBinCosts` fills a table of what a bin costs by
  `context ^ bin` in the caller's units - from the coder's own range
  table (`VECABAC_RANGE`), or from the probabilities the state machine
  was made from (`VECABAC_IDEAL`) - so an estimate of a choice's bits
  is a table lookup a bin.

```zig
const veb: *VideoEncodeBase = @ptrCast(sys.OpenLibrary(ve.VIDEOENCODENAME, 1) orelse return);
defer sys.CloseLibrary(veb.lib());
var results: [9]u32 = undefined;
// Nine 4x4 predictions, 16 bytes apart: each against the block.
veb.CandidateDistortions(ve.VEDIST_SATD4, source, stride, &predictions, 4, 16, 9, allowed, 4, 4, &results);
```

The sums are exact for 8-bit samples - a part's Hadamard coefficients
fit 16 bits, a block of up to 4096 x 2048 samples 32 - and the same on
every machine: the vectors are the machine's own where it has them,
plain arithmetic where not, and a search or a rate control given the
same numbers makes the same choices.

## Encoding on the chip

video.resource drives the chip's encoder as it drives its decoder
(1.14): pictures fed one at a time, their packets handed out in the
same order. `VideoEncCodecs` says which codecs the chip encodes - a
`VDCODEC_*` bit each, none on a machine whose chip has no encoder - and,
for one of them, what its encoder takes (`VideoEncLimits`): the least
and the most size, the size it rounds a picture up to, the picture
formats (`1 << VEFMT_*`). The most size is as far as the chip's memory
holds a session of it, for the formats the limits' `formats` names
when they are given - 0 for all of them: on an AMD graphics device it
is shrunk, width and height in proportion, until the largest piece of
the device's memory free holds the pictures, packets and reconstructed
pictures a session takes (1.23).

```zig
const vb: *video.VideoBase = @ptrCast(sys.OpenResource(video.VIDEONAME) orelse return);
const params: video.VideoEncParams = .{
    .width = 1920, .height = 1080, .rate_num = 30,
    .rate_control = video.VERC_ABR, .bit_rate = 8_000_000,
};
var err: u32 = 0;
const enc = vb.OpenVideoEncoder(&params, &err) orelse return; // err: why
defer vb.CloseVideoEncoder(enc);
var info: video.VideoEncInfo = .{};
_ = vb.GetVideoEncoderInfo(enc, &info);
// ... the SPS and PPS written from `info` into `units`
var packet: video.VideoEncPacket = .{};
for (pictures) |*picture| {
    while (vb.FeedVideoEncoder(enc, picture) == video.VDERR_FULL) take(vb, enc, &packet);
    take(vb, enc, &packet);
}
vb.FlushVideoEncoder(enc);
while (vb.ReceiveVideoPacket(enc, &packet) == video.VDERR_OK) {
    write(packet.data.?[0..packet.length]);
    vb.ReleaseVideoPacket(enc, &packet);
}
```

`OpenVideoEncoder` takes the codec, the size, the frame rate, the
pictures' format (`VEFMT_NV12`, `VEFMT_I420`, `VEFMT_BGRA32`,
`VEFMT_P010`, ...), the
way bits are spent - a quantiser for each kind of picture (`VERC_CQP`),
an average bit rate (`VERC_ABR`) or a constant one (`VERC_CBR`) - the
pictures from one key picture to the next (`gop`, two seconds' worth
without it), the profile and level wished for and the preset, from
speed to quality. Parameters the chip does not take are refused with
`VDERR_UNSUPPORTED`, a chip that would not wake or whose firmware's
encoder is too old with `VDERR_NO_ENGINE`.

`GetVideoEncoderInfo` says what the encoder codes to: the profile and
level, the size coded - a multiple of the chip's block - the samples'
bits, whether the chip writes the headers itself (`VEINFO_OWN_HEADERS`)
and, where it does not, what the headers must say: CABAC or not, the
PPS's initial quantiser and chroma offset, the deblocking; for H.265
the sizes of its coding blocks and transforms, and the tools it codes
with (`VEINFO_SAO`, `VEINFO_AMP`, ...); for AV1 the sequence's profile,
level, frame size and bits. A stream's headers say exactly that, or a
decoder reads it wrong.

**A picture** (`VideoEncPicture`) is its planes and their pitches, its
time - which comes back with its packet - and its kind: a key picture,
not one, or as the GOP falls (`VEPIC_*`). Where the chip does not write
the headers, the caller writes them with videoparse.library: `slice`
holds the slice's NAL unit up to its data - the unit's header, then
`WriteH264Slice`'s or `WriteHevcSlice`'s bits in the same `VideoBits`,
with their marks (`VideoEncMarks`) - and the chip fills in the fields
it settles itself (H.264's first_mb_in_slice and slice_qp_delta),
adds emulation prevention and the start code, and codes the data after
them. `units` are whole NAL units in Annex B form
- the parameter sets for a key picture, an access unit delimiter - put
in front of the picture's slice in its packet. An AV1 frame is fed the
same way: `slice` holds the frame OBU's header byte, then
`WriteAv1Frame`'s bits with their marks, and the chip writes the OBU's
size, the parts the marks name and the tile group; `units` are whole
OBUs - a temporal delimiter, the sequence header. Everything a picture
points at is copied, the AMD device's planes at the size coded: each
row's last pixel repeated out to the coded width and the last row down
to the coded height (video.resource 1.24), so a frame's edge carries on
into the padding where a player shows it. `FeedVideoEncoder` answers
`VDERR_FULL` when the chip holds as many pictures as it takes, and a
packet received makes room.

**A packet** (`VideoEncPacket`) is the picture's units in Annex B form,
ready for a `.h264` file or, through `WriteVideoConfig` and
media.library, an MP4: `coded` of its `length` bytes are the chip's,
`VEPKT_KEY` marks a key picture, `number` counts the pictures fed. It is
lent until `ReleaseVideoPacket`. `ReceiveVideoPacket` answers
`VDERR_NEED_DATA` while the chip is still at the next picture, so that
feeding and receiving in turn keeps the chip busy; after
`FlushVideoEncoder` it waits for every picture instead.

### What encodes what

The VideoCore's firmware on the BCM2711 - the Raspberry Pi 4B and the
Compute Module 4 - encodes H.264 (1.16), where the board's system tags
list its queue (vchiq.resource): main and high - high without a
profile asked for - always with CABAC, at every preset; baseline is
refused (`VDERR_UNSUPPORTED`), and chip.vcodec leaves a baseline film
to h264.vcodec. It codes levels up to 5.1, from 32 x 32 to 1920 x 1920
in whole macroblocks, from NV12 or I420; a quantiser for each kind of
picture, or a bit rate from 25 kbit/s to 25 Mbit/s held on average
(`VERC_ABR`) or picture by picture (`VERC_CBR`), at the most: the
firmware's quantiser stops at 20, so a calm film stays under its rate
(a 1080p one at 8 Mbit/s comes to some 6). A lower floor reaches the
rate and makes the film worse - the calm pictures take the rate and the
hard ones after them go short - so video.resource leaves the floor at
the firmware's (1.25). It writes its own headers (`VEINFO_OWN_HEADERS`): a
picture is fed without `slice` and `units`,
and the sequence and picture parameter sets the firmware writes before
each key picture come in front of that picture's units in its packet -
`coded` is the picture's own bytes. Its packets are taken from the
firmware as they come; `FlushVideoEncoder` hands it the end of the
stream, and a picture fed after that starts the stream again, a key
picture with its sets. The firmware codes in the VideoCore's own memory
(`gpu_mem` in config.txt): two input buffers of a picture each, three
output buffers and the pictures it codes from - under 30 MiB at 1080p,
and its decoder's some 42 MiB beside it while a film decoded on the
chip is encoded on it. The Raspberry Pi 4B's config.txt gives it 128
MiB, which holds both; an encoder the firmware has no room for is
refused (`VDERR_NO_ENGINE`), and h264.vcodec encodes in software.
There `C:Convert` writes a 1080p film again at 41 pictures a second,
its pictures decoded and encoded on the chip at once. The BCM2712 -
the Pi 5, the Compute Module 5 - has no encoder.

An AMD graphics device's video block encodes H.264 (1.15), on the queue
its decoder uses: baseline (CAVLC), main and high (CABAC, without 8x8
transforms), levels up to 5.2, from 128 x 128 to 4096 x 2304 in whole
macroblocks. It takes NV12, I420 - interleaved on the way in - and
32-bit RGB (`VEFMT_BGRA32`, `VEFMT_RGBA32`), which its converter turns
into BT.709 4:2:0, video range unless `VEF_FULL_RANGE` is set - what a
recorder's pictures are handed over as (`VCA_PictureFormat`). It codes
one slice a picture, I and P pictures - a P picture refers to the last
picture that is a reference, an IDR picture starts over - and no B
pictures. Without a level asked for, the lowest one that holds the
size, the frame rate and the rate is chosen; an average rate keeps to a
peak twice it unless `peak_rate` says otherwise, both with a second's
worth of buffer unless `buffer_bits` does. Two pictures are on the
chip at a time: the next is copied in while the last is coded.

It writes no headers. `GetVideoEncoderInfo` says what they must hold:
the profile and level, one reference frame, `pic_init_qp_minus26` 0,
no chroma offset, deblocking on with no offsets, `cabac_init_idc` 0,
`num_ref_idx_l0_default_active_minus1` 0; the SPS crops the coded size
back to the pictures'. The slice header is the caller's but for the two
fields the chip fills in: the unit's header and `slice_type` say what
the picture is - IDR, I or P, a reference or not - which `VEPIC_KEY` and
`VEPIC_NOT_KEY` must agree with (`VDERR_CORRUPT` otherwise), and the
frame number and order count go in as the SPS has them. Its firmware's
encoder must speak interface 1.1 or later: with older firmware
`OpenVideoEncoder` answers `VDERR_NO_ENGINE`, and `VideoEncCodecs` 0
once the video block has been started.

It encodes H.265 too (1.17): Main from NV12, I420 or 32-bit RGB, Main
10 from P010 (`VEFMT_P010`: NV12's planes in 16 bits a sample, each
sample at the top), levels up to 6.1, from 130 x 128 to 4096 x 2304 -
64 columns at a time across, 16 rows down. One slice segment a picture,
I and P pictures as for H.264, coding blocks of 8 x 8 to 64 x 64 in
CTBs of 64 x 64, transforms of 4 x 4 to 32 x 32, the deblocking filter,
and SAO at every preset but `VEPRESET_SPEED`; where a rate is kept to,
each coding unit has a QP of its own (`VEINFO_CU_QP_DELTA`). Its
headers are the caller's as well: the VPS, SPS and PPS as
`GetVideoEncoderInfo` says - the blocks, the transforms and their
depths, AMP, SAO, strong intra smoothing, transform skip and the
QP's step per coding unit as its flags have them, `init_qp_minus26` 0,
one reference active, temporal motion vectors, PCM and scaling lists
off - and each picture's slice segment header, written by
`WriteHevcSlice` with its byte_alignment( ), whose first slice flag,
segment address, SAO flags, slice_qp_delta and filter across slices the
chip fills in. An IDR unit is a key picture; every unit but TRAIL_N is
a reference. On a Radeon 780M it codes a 1080p picture of made colour
bars in 1.4 ms (`VEPRESET_SPEED`) to 1.7 ms (with SAO), H.264's 1.4, and
a 4K one in 4.7 to 6.1 ms, 7.9 from P010 with the pictures made 10-bit
on one core on the way; a film is coded as fast as its pictures are
decoded.

And it encodes AV1 (1.18): Main, 8 bits from NV12, I420 or 32-bit RGB
and 10 bits from P010, levels up to 6.1, from 128 x 128 to 8192 x 4352
- 64 columns at a time across, 16 rows down, but two rows more where
the height is a multiple of 8 alone (1080 is coded as 1082) - in one
tile column up to 4096 across and two past it. One frame OBU a picture:
key frames, and inter frames each referring to the frame before it and
starting from that frame's CDFs (from the default ones where it is
error resilient); 64 x 64 superblocks, CDEF, the deblocking filter;
quantisers are qindexes, from 8 - one below 8 is coded at 8 - to 255.
The sequence header is the caller's: the profile, level, frame size and
bits `GetVideoEncoderInfo` says, CDEF on, the tools the chip does not
code off - filter intra, the intra edge filter, inter-intra, masked and
distance-weighted compound, warped motion, the dual filter, motion
vectors from references, superres, loop restoration, screen content
tools - order hints as the caller likes; and each frame's OBU header
byte and uncompressed header, written by `WriteAv1Frame` with the frame
size coded and the pictures' as its render size, whose parts the marks
name - the precision of motion vectors, the interpolation filter, the
tiles, the quantisers and their deltas, the loop filter, CDEF and the
transform mode - the chip writes, with the OBU's size and the tile
group. A frame with `disable_cdf_update`, an intra-only frame, one not
shown or shown again is refused. On a Radeon 780M it codes a 1080p
picture of made colour bars in 1.2 ms (`VEPRESET_SPEED`) to 4.5 ms
(`VEPRESET_QUALITY`), a 4K one in 3.8 to 17 ms, and a film's 1080p
pictures in 4.6 ms against H.265's 1.8 and H.264's 2.6 (`C:test/VidEnc
... MEMORY`); at 8 Mbit/s that film comes out at PSNR 48.3 against
H.265's 47.5 and H.264's 46.4 on the same chip and settings. At 8192
x 4352 a session takes 307 MiB of the device's memory from NV12 and
511 from P010, of the 384 MiB a Radeon 780M's 512 have to hand out
and less as decoders and screens take theirs: `VideoEncCodecs` says
the size that fits at the time it is asked, for the formats asked
about - 7040 x 3728 for P010 with all 384 MiB free.

## From the shell

`C:Convert FROM TO` writes a film again - any film videocodec.library
opens - its pictures as H.264 and its sound as AAC beside them, into an
MP4, or a Matroska file with `KIND MKV` or a TO whose name ends in
`.mkv`, or a WebM with `KIND WEBM` or a name ending in `.webm`. How
fine: `RATE` an average bit rate in kbit/s, `QUALITY` from 1 to 100, or
`QP` a quantiser (0 to 51) - the first of these given; QP 23 without
any. `CODEC H265` or `AV1` asks for another codec, as far as a module on
the disk encodes it, and `SOUND OPUS` codes the sound as Opus. A WebM's
pictures are AV1 and its sound Opus without either asked for; it takes
no other, and `CODEC H264` or `SOUND AAC` with it is refused before
anything is read. `PRESET` is how much work a picture is
worth - `FASTEST`, `FAST`, `MEDIUM` (the default) or `SLOWEST`, or 0 to
3 -, the slower the smaller the film for its quality (`VCA_Preset`);
`PROFILE` the profile the stream keeps to - `BASELINE`, `MAIN` or `HIGH`
for H.264, `MAIN` for H.265 and AV1 -, the encoder's choice without
(H.264's is High); `CORES` how many of the machine's cores the encoder
works on, all of them without or with 0. `SOUNDRATE` is the sound's bit
rate in kbit/s - 64 a channel for AAC and 48 and 3 more for Opus
without - and `NOSOUND` leaves it out; the
sound keeps its rate and two of its channels, the first two of a film
that has more. `SIZE 640x360` makes the pictures that big, a side given
as 0 worked out from the other: each picture is scaled smooth by
graphics.library (`ScaleYUVPixelArray`) into a picture of red, green and
blue, which the writer converts back - the way a picture of more than 8
bits goes too. `FRAMES` stops after so many pictures, the sound with
them. While it works it says, twice a second, the pictures written, how
far into the film they reach, the pictures a second and the time left,
and at the end what it wrote; `QUIET` says nothing but what goes wrong.
Ctrl-C stops it with a film that plays to where it got.

The sound alone is written where TO's kind holds nothing else - `.m4a`
an MP4 of it, `.mka` a Matroska file, `.opus` (`.ogg`, `.oga`) an Ogg
Opus file, or `KIND M4A`, `MKA` or `OGG` - with `NOPICTURES`, and from a
FROM with no pictures, a song or a recording: decoded by
audiocodec.library, one or two channels as it hands them out, coded as
AAC (Opus in an Ogg file, or with `SOUND OPUS`) at the rate the codec
codes at, with the source's title, artist, album and the rest.
`SOUNDRATE`, or `RATE`, is its bit rate; the file lasts as long as the
sound, to the sample. A WebM is a film's: the sound alone into one -
`NOPICTURES`, or a FROM with no pictures - is refused, and an `.opus`
or an `.mka` file named instead. While it works it says how far into the
sound it is, how many times as fast as it plays and the time left.

```
1.System:> Convert SYS:films/trip.mkv RAM:trip.mp4 RATE=2000 SIZE=1280x0
1.System:> Convert SYS:films/trip.mkv RAM:trip.mp4 PROFILE=BASELINE PRESET=FASTEST
1.System:> Convert SYS:films/trip.mkv RAM:trip.webm SIZE=640x0 PRESET=FASTEST
1.System:> Convert Music:song.flac RAM:song.opus RATE=128
1.System:> Convert Music:song.mp3 RAM:song.m4a
1.System:> Convert SYS:films/trip.mkv RAM:trip.m4a SOUND=OPUS
```

`C:test/Film FILE` decodes a film as fast as it goes, shows nothing and
plays nothing, and says how fast: `FRAME n TO file` writes a frame's
planes to compare with ffmpeg's, `SEEK s` moves to a second at the end
(with `TO` and no `FRAME`, the frame it lands on is written), `TOGETHER` decodes the sound on a process of its own while the pictures
are decoded. `C:test/VideoDec` feeds the chip's decoder an elementary
stream (Annex B) without a container, or VP9 or AV1 in an IVF file.
`C:test/Remux FROM TO KIND` copies a film's packets into an MP4 or a
Matroska file (`KIND MP4` or `MKV`; without it TO's name says), nothing
decoded, with its tags; `C:Convert` writes a WebM, an Ogg Opus file
and the sound alone. `C:test/AacEnc FROM TO BITRATE KIND CODEC`
decodes a sound - a film's included - and codes it into AAC, or Opus
with `CODEC OPUS`, in the same two kinds of file ([Sound](audio.md#encoding-sound-into-aac-and-opus)). `C:test/VidEnc FROM
TO` decodes a film and writes its pictures again as H.264, or as H.265
or AV1 with `CODEC H265` or `AV1` - `RATE` an average bit rate in
kbit/s, or `QP` a quantiser, `KEY` a key picture every so many frames,
`FRAMES` so many and no more, `KIND MP4` or `MKV`, and `PRESET`,
`PROFILE` and `CORES` as `Convert` takes them - and says the frames,
bytes and bit rate written, how long the encoder took, the frames a
second and the milliseconds a frame that is, and the module that
encoded them, with the stream's profile and level. `MEMORY` decodes the
pictures into memory first - `FRAMES` of them, 100 without - and then
encodes them with the machine to itself, so that the time is the
encoder's alone.

`C:test/VideoEnc TO` (x86-64) encodes pictures on the chip into an
H.264 file in Annex B form, or H.265 with `CODEC H265`, or AV1's OBUs
with `CODEC AV1`, each temporal unit after a temporal delimiter (what
`ffmpeg -f obu` reads): colour bars
moving across, or a ramp (`GRADIENT`), `WIDTH` x `HEIGHT` at `RATE` a
second, `FRAMES` of them, laid out as `FORMAT` says (NV12, I420, BGRA,
RGBA, or P010 - their samples moved to the top of 16 bits, which H.265
codes as Main 10 and AV1 in 10 bits) - or a film's pictures as
videocodec.library decodes them (`FROM film`), 10-bit ones as P010.
`QP n` - for AV1 a qindex, 8 to 255 -
codes every picture at one quantiser, `BITRATE kbit/s` at an average
rate (`CBR` a constant one); `GOP`, `PROFILE`, `LEVEL` and `PRESET` go
to `OpenVideoEncoder` as they are. It writes the headers with
videoparse.library from what `GetVideoEncoderInfo` says, and prints
the first packets' sizes, the pictures a second, the bit rate and the
key pictures' and the others' sizes. `WATCHDOG ms` arms the watchdog
around it. On a machine without an encoder it says so and writes
nothing. `ffprobe` and `ffmpeg -xerror -i file -f null -` check the
file on the PC.
