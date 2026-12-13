# media.library

media.library's functions: container files - MP4, Matroska - opened,
their tracks listed, and each track's packets handed out as they are
coded, for a decoder; and written, a track and its packets at a time.
Open it with OpenLibrary("media.library", 1); the
structures are in sdk.media.

Generated from the source by `./zig build autodoc`.

## Index

- [AddMediaTrack](#addmediatrack) - Adds a track to a file being written, before its first packet.
- [CloseMedia](#closemedia) - Closes a container file.
- [CloseMediaWriter](#closemediawriter) - Finishes a file being written, closes it and frees the writer.
- [GetMediaAttrs](#getmediaattrs) - Says what a container file's tags say, each answer where its tag points.
- [GetMediaInfo](#getmediainfo) - Says what a container file is.
- [GetMediaTrack](#getmediatrack) - Says what a track of a container file is.
- [IdentifyMedia](#identifymedia) - Says what kind of container a file is, by its first bytes.
- [MediaErrorText](#mediaerrortext) - Says what an error code means, in words.
- [OpenMedia](#openmedia) - Opens a container file - MP4, Matroska - and reads its index.
- [OpenMediaWriter](#openmediawriter) - Opens a container file to be written - an MP4, a Matroska file, a WebM or an Ogg Opus file - with the tags it is to carry.
- [ReadMediaPacket](#readmediapacket) - Hands out a track's next packet, as it is coded.
- [SeekMedia](#seekmedia) - Moves a track to the packet a decoder can start at, at or before a time.
- [WriteMediaPacket](#writemediapacket) - Writes a packet of a track into a file being written.

## AddMediaTrack

Adds a track to a file being written, before its first packet.

**SYNOPSIS**

```zig
fn AddMediaTrack(base: *MediaBase, writer: *media.MediaWriter, track: *const media.MediaTrack) i32
```

**SINCE**

1.13. LVO -60.

**INPUTS**

- `writer`: what OpenMediaWriter made.
- `track`: the track, as GetMediaTrack describes one: `kind` and
  `codec`, `config` and `config_size` - the setup in the form
  GetMediaTrack hands it out for the codec (the avcC, hvcC or av1C
  record, the AudioSpecificConfig, Opus's dOps, FLAC's metadata blocks)
  - `timescale`, a picture's `width`, `height` - the size shown -,
  `frame_rate` and crop (`crop_left` ...), a
  sound's `rate`, `channels` and `bits`, the ticks of priming before
  what is presented (`delay`) and how many are presented (`length`, 0
  for all of it), `bitrate`, `max_packet`, the colours, `language` and
  `name`. `id`, `packets` and `duration` are not looked at.

**RESULT**

The track's number, from 0, which WriteMediaPacket is given; or
MERR_UNSUPPORTED for a codec the kind cannot carry, a codec without
the setup it must have, a 17th track, or a track added after the
first packet; MERR_NOMEMORY; or the error the writing met before.

**BEHAVIOR**

An MP4 carries H.264, H.265, AV1 and Motion JPEG pictures, and AAC,
MP3, Opus, FLAC and ALAC sound. A Matroska file carries them all and
VP8, VP9, MPEG-4 Part 2, Vorbis, AC-3, E-AC-3, DTS and the subtitles
SubRip, SubStation Alpha and PGS; text tracks of an MP4's own form
are not written. A WebM carries VP8, VP9 and AV1 pictures and Opus and
Vorbis sound alone; an Ogg Opus file one track of Opus, whose setup is
its dOps (SINCE 1.15).

A timescale of 0 is made the sound's rate, or 90000 for pictures; an
MP4's track counts in it, so a track copied from an MP4 keeps its
ticks. A Matroska file counts in milliseconds, its sound's priming as
the track's CodecDelay.

A picture's crop is written as the kind says one (SINCE 1.16): a
Matroska file's PixelCrop with the size coded, an MP4's clean
aperture (`clap`) with the size coded in the sample entry and the
track's header and its pixels said square (`pasp`) - square to a
reader that sets a size against the whole picture.
A track of AV1 whose av1C's sequence header says its frames are
larger than the track's size with its crop - by less than 64 each
way, an encoder's padding to whole blocks, as an AMD graphics
device's encoder codes 64 columns at a time - is given the rest as
its crop at the right and the bottom, so a player that crops as the
container says shows the film at its size whatever it makes of the
stream's render size.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

The setup is copied: `track` and what it points to are the caller's
again when the call returns.

**NOTES**

A track copied from a file a reader opened, as GetMediaTrack filled
it in, is written as it was: its packets read back from the copy have
the bytes, the key flags and the times they had - to the millisecond
in a Matroska file, which counts in them.

**BUGS**

None known.

**SEE ALSO**

`OpenMediaWriter`, `WriteMediaPacket`, `GetMediaTrack`

**EXAMPLES**

```zig
var track: media.MediaTrack = .{};
_ = mb.GetMediaTrack(film, info.video, &track);
const into = mb.AddMediaTrack(copy, &track);
if (into < 0) return into;
```

## CloseMedia

Closes a container file.

**SYNOPSIS**

```zig
fn CloseMedia(base: *MediaBase, file: ?*media.MediaFile) void
```

**SINCE**

1.0. LVO -24.

**INPUTS**

- `file`: what OpenMedia made, or null.

**RESULT**

None.

**BEHAVIOR**

A file it opened (MDA_Name) is closed; its index, its tracks' buffers
and its chapters are freed with it.

**CONTEXT**

- Waits: yes, on the file it closes.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a task will do; a process when it closes a file it opened.

**OWNERSHIP**

The file is gone after the call, and every packet, setup, text and
picture it handed out with it. No track may be read while it closes. A
handle the program gave (MDA_FileHandle) is still the program's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`OpenMedia`

**EXAMPLES**

```zig
mb.CloseMedia(film);
```

## CloseMediaWriter

Finishes a file being written, closes it and frees the writer.

**SYNOPSIS**

```zig
fn CloseMediaWriter(base: *MediaBase, writer: ?*media.MediaWriter) i32
```

**SINCE**

1.13. LVO -68.

**INPUTS**

- `writer`: what OpenMediaWriter made, or null.

**RESULT**

MERR_OK when the whole file was written; else the first error the
writing met - MERR_WRITE, MERR_NOMEMORY - or MERR_WRITE when the file
made would not close.

**BEHAVIOR**

What is held is written - an MP4's last fragment, a Matroska file's
last cluster - then the file's index at its end: an MP4's `mfra`, a
Matroska file's cues. Where the file can go back, what was known only
at the end is put in its place: an MP4's length, a Matroska file's
length and the sizes of its segment and its last cluster. A writer
with no packet written still writes the file's head: a file of
tracks without packets.

After an error nothing more is written: what was written before stays
- an MP4's fragments up to the failure can be read.

**CONTEXT**

- Waits: yes, on the file.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a process for a file; a task will do with MDA_WriteFunc.

**OWNERSHIP**

The writer is gone after the call, whatever it answers. A file made
with MDA_Name is closed; a handle the program gave (MDA_FileHandle)
is still the program's, its place past the container's end.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`OpenMediaWriter`, `WriteMediaPacket`

**EXAMPLES**

```zig
const done = mb.CloseMediaWriter(copy);
if (done != media.MERR_OK) _ = Printf(dl, "%s\n", .{mb.MediaErrorText(done)});
```

## GetMediaAttrs

Says what a container file's tags say, each answer where its tag points.

**SYNOPSIS**

```zig
fn GetMediaAttrs(base: *MediaBase, file: *media.MediaFile, tags: ?[*]const utility.TagItem) u32
```

**SINCE**

1.0. LVO -52.

**INPUTS**

- `file`: an open file.
- `tags`: what is asked, each tag's data the address its answer goes
  to: `MDA_Title`, `MDA_Artist`, `MDA_Album`, `MDA_AlbumArtist`,
  `MDA_Composer`, `MDA_Genre` and `MDA_Comment` a `*[*:0]const u8`;
  `MDA_Year`, `MDA_Track`, `MDA_Tracks`, `MDA_Chapters` and
  `MDA_Subtitles` (SINCE 1.3) a `*u32`;
  `MDA_Picture` a `*?*const media.MediaPicture`; `MDA_ChapterList` a
  `*?[*]const media.MediaChapter`.

**RESULT**

How many of the tags it answered; one it does not know is left as it
is and not counted.

**BEHAVIOR**

The answers are an MP4's iTunes items: `©nam`, `©ART`, `©alb`, `aART`,
`©wrt`, `©gen` - or `gnre`, ID3's number, named - `©cmt`, the year of
`©day`, `trkn`. A text the tags do not hold is empty, a number 0; the
names are whole up to 127 characters, a comment up to 255.
`MDA_Picture` is null unless the file was opened with
`MDA_KeepPicture` and holds a cover (`covr`): then it is the first,
a JPEG or a PNG. The chapters are Nero's list (`chpl`), else the text
track a track names for them - read from a file only - each ending
where the next begins, up to 1000. `MDA_Subtitles` is the text track,
as `GetMediaTrack` numbers them, a Matroska file marks to be shown:
the first marked forced and to be played (FlagForced, FlagDefault),
else the first marked to be played; ~0 when none is - always for an
MP4, which marks none.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

Every text, the picture and the chapters are the file's, good until
`CloseMedia`.

**NOTES**

Texts are UTF-8; one too long is cut where a character starts.

**BUGS**

None known.

**SEE ALSO**

`OpenMedia`, `GetMediaInfo`

**EXAMPLES**

```zig
var year: u32 = 0;
var cover: ?*const media.MediaPicture = null;
_ = mb.GetMediaAttrs(song, &[_]utility.TagItem{
    .{ .tag = media.MDA_Year, .data = @intFromPtr(&year) },
    .{ .tag = media.MDA_Picture, .data = @intFromPtr(&cover) },
    .{},
});
```

## GetMediaInfo

Says what a container file is.

**SYNOPSIS**

```zig
fn GetMediaInfo(base: *MediaBase, file: *media.MediaFile, info: *media.MediaInfo) void
```

**SINCE**

1.0. LVO -28.

**INPUTS**

- `file`: an open file.
- `info`: where it goes.

**RESULT**

None: `info` is filled in.

**BEHAVIOR**

Its kind (MEDIA_MP4), how many tracks it has, how long it lasts - the
longest track, or what the file says, in microseconds - whether its
tracks can seek, the first track of pictures and of sound, and the
title, the artist and the album its tags name, cut at 63 characters.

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

`GetMediaTrack`, `GetMediaAttrs`

**EXAMPLES**

```zig
var info: media.MediaInfo = .{};
mb.GetMediaInfo(film, &info);
if (info.video == ~@as(u32, 0)) return; // no pictures
```

## GetMediaTrack

Says what a track of a container file is.

**SYNOPSIS**

```zig
fn GetMediaTrack(base: *MediaBase, file: *media.MediaFile, track: u32, info: *media.MediaTrack) i32
```

**SINCE**

1.0. LVO -32.

**INPUTS**

- `file`: an open file.
- `track`: which, from 0 to the info's `tracks` less one.
- `info`: where it goes.

**RESULT**

MERR_OK, or MERR_NOTRACK - and `info` is left as it is - for a number
past the last.

**BEHAVIOR**

Its kind and codec (MTRACK_*, MCODEC_*) - a codec the library does not
know is MCODEC_UNKNOWN, its packets handed out all the same - its
number in the file, how many packets it has, its timescale, the
priming before what it presents and how much it presents in that
timescale (its first edit, or iTunes's note for sound without one),
how long it lasts in microseconds; a picture's size and its frames a
second times 1000; a sound's rate, channels and coded bits; the bits a
second it averages, its largest packet; the setup its codec wants -
the avcC or hvcC record, the AudioSpecificConfig - its language and
its handler's name.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

`info` is the caller's; the setup it points to is the file's, good
until it is closed.

**NOTES**

For sound counted in its rate - nearly every file - `delay` and
`length` are frames of samples: an AAC encoder's priming is 1024 or
2112, which a decoder decodes and does not play.

**BUGS**

None known.

**SEE ALSO**

`GetMediaInfo`, `ReadMediaPacket`

**EXAMPLES**

```zig
var track: media.MediaTrack = .{};
if (mb.GetMediaTrack(film, info.audio, &track) != media.MERR_OK) return;
if (track.codec != media.MCODEC_AAC) return;
```

## IdentifyMedia

Says what kind of container a file is, by its first bytes.

**SYNOPSIS**

```zig
fn IdentifyMedia(base: *MediaBase, bytes: [*]const u8, length: u32) u32
```

**SINCE**

1.0. LVO -44.

**INPUTS**

- `bytes`: the first bytes of the file.
- `length`: how many; `MEDIA_IDENTIFY_BYTES` are enough.

**RESULT**

MEDIA_MP4, MEDIA_MKV (SINCE 1.2), or MEDIA_UNKNOWN.

**BEHAVIOR**

An MP4 begins with a box: its size - 8 at least, or 1 for a size of 64
bits after it - and a kind one begins with: ISO's `ftyp`, or
QuickTime's `moov`, `mdat`, `wide`, `free`, `skip`, `pnot`. A Matroska
file begins with EBML's header, whose DocType - where the bytes reach
it - is "matroska" or "webm". What OpenMedia then reads may still turn
out to be no such file.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

None.

**NOTES**

The patterns are the library's own, not the modules': what a file is,
is answered out of the bytes here with nothing loaded, so a kind whose
module is not on this disk is named all the same. Which module reads a
kind does come from the modules' own tags (SINCE 1.7) - a container is
added to a board by dropping its file into LIBS:codecs/ - but what the
kinds are does not, and was left here when the modules began to
declare themselves: a kind is recognised by code, an EBML header or an
MP4 box, which a tag cannot carry. A module for a kind the library
does not know here is reached by `MDA_Kind` given to `OpenMedia`.

**BUGS**

None known.

**SEE ALSO**

`OpenMedia`

**EXAMPLES**

```zig
if (mb.IdentifyMedia(&first, got) == media.MEDIA_MP4) playFilm(name);
```

## MediaErrorText

Says what an error code means, in words.

**SYNOPSIS**

```zig
fn MediaErrorText(base: *MediaBase, code: i32) [*:0]const u8
```

**SINCE**

1.0. LVO -48.

**INPUTS**

- `code`: an MERR_* code.

**RESULT**

A sentence fragment, lower case, no full stop: "the track has no more
packets".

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

`OpenMedia`, `ReadMediaPacket`

**EXAMPLES**

```zig
_ = Printf(dl, "%s\n", .{mb.MediaErrorText(err)});
```

## OpenMedia

Opens a container file - MP4, Matroska - and reads its index.

**SYNOPSIS**

```zig
fn OpenMedia(base: *MediaBase, tags: ?[*]const utility.TagItem, err: ?*i32) ?*media.MediaFile
```

**SINCE**

1.0. LVO -20.

**INPUTS**

- `tags`: where the bytes come from - one of `MDA_Name` (a file to
  open), `MDA_FileHandle` (a file the program has open, the container
  beginning where it is), `MDA_Memory` with `MDA_MemorySize` (bytes
  the program holds, SINCE 1.14) or `MDA_ReadFunc` with `MDA_ReadData`
  (a function of the program's) - and `MDA_Kind` to say what it is
  rather than have it found out, `MDA_KeepPicture` to have the cover
  kept.
- `err`: where why it failed goes (MERR_*), or null.

**RESULT**

The file, or null - and `err` says why: MERR_OPEN without a source or
when the file would not open, MERR_UNKNOWN for bytes that are not a
container the library knows, MERR_UNSUPPORTED for an MP4 in fragments
or one whose index lies behind its packets, read through a function,
MERR_READ, MERR_CORRUPT, MERR_NOMEMORY. MERR_UNSUPPORTED too when the
disk has no module for the kind (SINCE 1.5).

**BEHAVIOR**

The kind's code is a module of its own in LIBS:codecs/, opened until
CloseMedia (SINCE 1.5): mp4.container, mkv.container.

Which module reads a kind comes from the modules' own ROM tags, read
out of their files without loading them, and not from their names
(SINCE 1.7): a container is added to a board by dropping its module in
LIBS:codecs/. Where a kind has several modules each is tried, the
higher priority first; one that opens and then refuses the file is let
go and the next reads the bytes again - which a file read through a
function cannot, so the refusal of the module that read it stands.

Bytes in memory (SINCE 1.14) are read as a file is, where they lie:
the index wherever it is, every track can seek, and the tracks are
read side by side - a film's sound with its pictures - none of which a
read function allows. Each read copies the bytes a track wants into
its buffer, as a file's read does.

The kind is found by the first bytes: a Matroska file begins with
EBML's header, an MP4 with a box of the kinds one begins with -
`ftyp`, or QuickTime's `moov`, `mdat`, `wide`, `free`.

An MP4's index, the `moov` box, is read whole into memory, wherever it
lies in a file; through a read function the boxes before it are
passed, and the packets must come after it. Each track is made out of
it - its kind, its codec and the codec's setup, its sample tables, its
edits - and every track's cursor is at its first packet. The tags, the
chapters - Nero's list, or the text track a track names for them,
read from a file - and iTunes's note of the priming are read with it.
An MP4 in fragments - `mvex` in its index - has every fragment's index
(`moof`) read once (SINCE 1.13), for each track's packets and length
and the list a seek looks in; a fragment the file does not hold to the
end - a recording cut off - gives the packets it holds.

A Matroska file's segment is read up to its first cluster, and what
its seek heads say lies behind the clusters is read from there: its
info, its tracks - whole, into memory - its cues, its tags and its
chapters (SINCE 1.2). Through a read function only what comes before
the clusters is read. Each track walks the clusters from the first.

Up to 16 tracks are read; past them, tracks are passed over.

**CONTEXT**

- Waits: yes, on the file.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a process for a file (MDA_Name, MDA_FileHandle); a task will
  do with MDA_Memory and MDA_ReadFunc.

**OWNERSHIP**

The file is the caller's, given back with `CloseMedia`. A file opened
with MDA_Name is closed with it; a handle given with MDA_FileHandle
stays the program's, and must stay open until then. Bytes given with
MDA_Memory stay the program's, not copied: they must stay where they
are, unchanged, until then.

**NOTES**

It takes the index's size in memory - a few megabytes for a film of
hours - and 64 KiB or its largest packet for each track read; a
Matroska file its tracks and its cues, and 256 KiB or its largest
block for each track read.

**BUGS**

None known.

**SEE ALSO**

`CloseMedia`, `GetMediaInfo`, `GetMediaTrack`, `ReadMediaPacket`,
`IdentifyMedia`

**EXAMPLES**

```zig
var err: i32 = 0;
const film = mb.OpenMedia(&[_]utility.TagItem{
    .{ .tag = media.MDA_Name, .data = @intFromPtr("SD0:Films/trip.mp4") },
    .{},
}, &err) orelse return;
defer mb.CloseMedia(film);
```

## OpenMediaWriter

Opens a container file to be written - an MP4, a Matroska file, a WebM or an Ogg Opus file - with the tags it is to carry.

**SYNOPSIS**

```zig
fn OpenMediaWriter(base: *MediaBase, tags: ?[*]const utility.TagItem, err: ?*i32) ?*media.MediaWriter
```

**SINCE**

1.13. LVO -56.

**INPUTS**

- `tags`: where the bytes go - one of `MDA_Name` (a file to make, or
  to write over), `MDA_FileHandle` (a file the program has open, the
  container beginning where it is) or `MDA_WriteFunc` with
  `MDA_WriteData` (a function of the program's) - and `MDA_Kind`,
  `MEDIA_MP4` (the default), `MEDIA_MKV`, or (SINCE 1.15) `MEDIA_WEBM`
  or `MEDIA_OGG`. The texts `MDA_Title`,
  `MDA_Artist`, `MDA_Album`, `MDA_AlbumArtist`, `MDA_Composer`,
  `MDA_Genre` and `MDA_Comment` (each a `[*:0]const u8`, UTF-8) and the
  numbers `MDA_Year`, `MDA_Track` and `MDA_Tracks` are the file's tags.
- `err`: where why it failed goes (MERR_*), or null.

**RESULT**

The writer, or null - and `err` says why: MERR_OPEN without a place
for the bytes or when the file could not be made, MERR_UNKNOWN for a
kind of `MEDIA_UNKNOWN`, MERR_UNSUPPORTED when no module on this disk
writes the kind, MERR_NOMEMORY.

**BEHAVIOR**

The kind's code is a module of its own in LIBS:codecs/, as for
reading: the first that says in its tag that it writes the kind, the
higher priority first - mp4.container writes MP4, mkv.container
Matroska and WebM, ogg.container Ogg Opus. Nothing is written yet: the
file's head is written once its tracks are known, with the first
packet or at `CloseMediaWriter`.

An MP4 is written in fragments - a fragment at each key picture, or
every two seconds of a file of sound - each its own index (`moof`)
and its packets (`mdat`), so a file cut off keeps every fragment
written before; the fragments' index for seeking (`mfra`) goes at its
end. A Matroska file's clusters start at each key picture too; its
cues and its length are written at the end, and where it can go back,
the sizes of its segment and its clusters and where the cues lie
(`MDA_WriteFunc` cannot: they are left not known, which a reader of a
recording takes). Matroska's DocType is "webm" for a file of VP8, VP9
or AV1 with Opus or Vorbis. A WebM is such a Matroska file, which
takes those codecs alone: `AddMediaTrack` refuses any other.

An Ogg Opus file (`.opus`, RFC 7845) holds one track of Opus - its
setup the dOps - in Ogg's pages: the OpusHead and the OpusTags,
which carry the file's tags, each on a page of its own, then the
packets, a page ending once it holds a second of them. Its pages'
granule positions count the sound's samples at 48 kHz, the pre-skip
among them, and the last page's leaves out what the last packet was
filled up with (its `padding_ns`) - or what lies past the track's
`length` - so the sound is held to the sample. audiocodec.library
reads it.

**CONTEXT**

- Waits: yes, on the file.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a process for a file (MDA_Name, MDA_FileHandle); a task will
  do with MDA_WriteFunc.

**OWNERSHIP**

The writer is the caller's, finished and freed with
`CloseMediaWriter`. A file made with MDA_Name is closed with it; a
handle given with MDA_FileHandle stays the program's, and must stay
open until then. The tags' texts are copied.

**NOTES**

A file made for a writer that could not be opened is deleted again. A
writer takes 64 KiB for its buffer, and an MP4 writer holds a
fragment's packets - a key picture's interval of the film - until the
fragment is written.

**BUGS**

None known.

**SEE ALSO**

`AddMediaTrack`, `WriteMediaPacket`, `CloseMediaWriter`, `OpenMedia`

**EXAMPLES**

```zig
var err: i32 = 0;
const copy = mb.OpenMediaWriter(&[_]utility.TagItem{
    .{ .tag = media.MDA_Name, .data = @intFromPtr("RAM:trip.mkv") },
    .{ .tag = media.MDA_Kind, .data = media.MEDIA_MKV },
    .{ .tag = media.MDA_Title, .data = @intFromPtr("Trip") },
    .{},
}, &err) orelse return;
```

## ReadMediaPacket

Hands out a track's next packet, as it is coded.

**SYNOPSIS**

```zig
fn ReadMediaPacket(base: *MediaBase, file: *media.MediaFile, track: u32, packet: *media.MediaPacket) i32
```

**SINCE**

1.0. LVO -36.

**INPUTS**

- `file`: an open file.
- `track`: which track, as GetMediaTrack numbers them.
- `packet`: where it goes.

**RESULT**

MERR_OK; MERR_END after the track's last packet; MERR_NOTRACK,
MERR_READ, MERR_NOMEMORY, MERR_CORRUPT, MERR_NOSEEK for a packet
behind what a read function has read, or MERR_UNSUPPORTED for a
Matroska track packed in a way the library does not unpack, or
encrypted. Only with MERR_OK is `packet` filled in.

**BEHAVIOR**

The packet the track's cursor is at - its first after OpenMedia, the
one a seek found after SeekMedia - and the cursor on to the next, in
the order they are decoded. Its bytes, its size, whether a decoder can
start at it (MPKT_KEY), when it is due and when it is decoded in
microseconds from the start of what the file presents - below 0 for
priming - how long it lasts, its number in the track, its decode
time in the track's own ticks, and what of its sound is not
presented. The bytes are read with the rest of
their chunk, as far as the track's buffer holds them, so the packets
after it come out of the buffer.

A Matroska track walks the clusters from where it is to its next
block, past the other tracks', reading the file in runs into its
buffer; the frames of a block laced are handed out one at a time, the
time of each after the first from how long the track says a frame
lasts (SINCE 1.2).

What of a packet's sound is not presented is said in `padding_ns`
(SINCE 1.9): a Matroska block's DiscardPadding, positive for the tail
of a last frame an encoder filled up and negative for padding at the
front, which is what makes a Matroska file's sound end exactly where
it stops - the file's own length being only to the millisecond. Where
several frames are laced into one block it is the last frame's. An
MP4 says nothing of it, and so is always 0.

A track whose frames are packed has them handed out unpacked (SINCE
1.8): the bytes each frame begins with put back where the track is
stripped of them (ContentCompAlgo 3), and the frame unpacked by
compression.library where it is packed with zlib (ContentCompAlgo 0,
which mkvmerge has written subtitle tracks with for years, and which
a board without compression.library on its disk answers
MERR_UNSUPPORTED for). A track packed any other way, or encrypted,
answers MERR_UNSUPPORTED before its first packet.

**CONTEXT**

- Waits: yes, on the file, and while another task reads another track
  of it.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a process for a file; a task will do with MDA_ReadFunc.

**OWNERSHIP**

The bytes are the library's, good until the next ReadMediaPacket or
SeekMedia on the same track, or CloseMedia.

**NOTES**

Two tasks may each read a track of their own at once - the sound and
the picture of a film; the file is read by one of them at a time. One
track is read by one task at a time.

**BUGS**

None known.

**SEE ALSO**

`SeekMedia`, `GetMediaTrack`

**EXAMPLES**

```zig
var packet: media.MediaPacket = .{};
while (mb.ReadMediaPacket(film, info.video, &packet) == media.MERR_OK) {
    decode(packet.data.?[0..packet.size], packet.pts);
}
```

## SeekMedia

Moves a track to the packet a decoder can start at, at or before a time.

**SYNOPSIS**

```zig
fn SeekMedia(base: *MediaBase, file: *media.MediaFile, track: u32, time: i64) i32
```

**SINCE**

1.0. LVO -40.

**INPUTS**

- `file`: an open file.
- `track`: which track.
- `time`: microseconds from the start of what the file presents.

**RESULT**

MERR_OK; MERR_NOTRACK; MERR_NOSEEK for a file read through
MDA_ReadFunc.

**BEHAVIOR**

The packet decoded last at or before `time` is found in the track's
times - the first when `time` is before them all, the last when it is
past them - and from it the last one a decoder can start at (MPKT_KEY):
for pictures the key frame before it, for sound that packet itself.
The next ReadMediaPacket on the track hands that packet out; its `pts`
says where the track landed. The other tracks stay where they are.

A Matroska track starts at the last cue point at or before the time -
of its own where it has any, else of any track. A track of pictures
with cues of its own lands on the block it names; sound, and a track
without cues of its own, walks on from there to its last block at or
before the time (SINCE 1.2). A file without cues is walked from its
first cluster.

**CONTEXT**

- Waits: no for an MP4; on the file for a Matroska file, which it
  reads.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: the one that reads the track: a task will do for an MP4, a
  Matroska file wants a process.

**OWNERSHIP**

The last packet handed out of the track is gone.

**NOTES**

A film is moved by moving its pictures first, then its sound to the
time the picture's key frame landed on. A sound decoder that overlaps
its packets - AAC - wants the packet before the one it plays from, to
begin.

**BUGS**

None known.

**SEE ALSO**

`ReadMediaPacket`

**EXAMPLES**

```zig
_ = mb.SeekMedia(film, info.video, 90 * 1_000_000); // a minute and a half in
```

## WriteMediaPacket

Writes a packet of a track into a file being written.

**SYNOPSIS**

```zig
fn WriteMediaPacket(base: *MediaBase, writer: *media.MediaWriter, track: u32, packet: *const media.MediaPacket) i32
```

**SINCE**

1.13. LVO -64.

**INPUTS**

- `writer`: what OpenMediaWriter made.
- `track`: the track, as AddMediaTrack numbered it.
- `packet`: the packet, as ReadMediaPacket describes one: its bytes,
  coded, `MPKT_KEY` on one a decoder can start at, when it is shown
  (`pts`) and decoded (`dts`) in microseconds - below 0 for priming -
  and how long it lasts (`duration`); and `padding_ns`, which a
  Matroska file keeps with the block, and an MP4 - a track's last
  packet's, where its length is not given - as its edit's length,
  where the file can go back (mp4.container 1.6). `index` and `ticks`
  are not looked at.

**RESULT**

MERR_OK; MERR_NOTRACK for a track not added; MERR_WRITE when the
bytes could not be written, MERR_NOMEMORY - each kept, and answered by
every call after it.

**BEHAVIOR**

Each track's packets are handed in the order they are decoded; the
tracks side by side, by when they are decoded, as a reader hands them
out. The first packet fixes the tracks and writes the file's head.

An MP4's packets are held until their fragment is written: when a key
picture of the first track of pictures begins the next - for a file of
sound alone, after two seconds - or when the fragment has 8 MiB. Its
times are counted in the track's ticks: a time made of ticks by a
reader is turned back into the very ticks. A track whose decode times
go back - a Matroska file's pictures, which keep only when each is
shown - is given decode times of its own from when its pictures are
shown, and an edit that starts it at its first.

A Matroska file's packets are written as they come, a block each, in
clusters that begin at the first track of pictures' key pictures - or
every two seconds - each block at its time to the millisecond.

**CONTEXT**

- Waits: yes, on the file.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a process for a file; a task will do with MDA_WriteFunc.

**OWNERSHIP**

The bytes are copied or written: the packet is the caller's again when
the call returns.

**NOTES**

A packet a reader handed out can be written as it is, before the
track's next is read.

**BUGS**

None known.

**SEE ALSO**

`AddMediaTrack`, `CloseMediaWriter`, `ReadMediaPacket`

**EXAMPLES**

```zig
var packet: media.MediaPacket = .{};
while (mb.ReadMediaPacket(film, info.video, &packet) == media.MERR_OK) {
    const wrote = mb.WriteMediaPacket(copy, picture_track, &packet);
    if (wrote != media.MERR_OK) break;
}
```
