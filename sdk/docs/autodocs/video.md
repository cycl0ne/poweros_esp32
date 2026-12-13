# video.resource

video.resource's functions: the chip's video block - its decoder, a
stream fed a picture at a time and its frames handed out in the order
they are shown, and its encoder, pictures fed and their packets handed
out in the same order (sdk/resources/video.zig). A resource: no Open
or Close, its first function in the first slot. The base comes from
OpenResource("video.resource").

Generated from the source by `./zig build autodoc`.

## Index

- [CloseVideoDecoder](#closevideodecoder) - Closes a decoder OpenVideoDecoder made.
- [CloseVideoEncoder](#closevideoencoder) - Closes an encoder.
- [DecodeVideoFrame](#decodevideoframe) - Hands out a decoder's next frame, decoding as many pictures as that takes.
- [FeedVideoDecoder](#feedvideodecoder) - Feeds a decoder one picture of its stream.
- [FeedVideoEncoder](#feedvideoencoder) - Feeds an encoder one picture.
- [FlushVideoDecoder](#flushvideodecoder) - Drops what a decoder was fed and has not shown yet, for a seek.
- [FlushVideoEncoder](#flushvideoencoder) - Has every picture fed to an encoder come out, for the stream's end.
- [GetVideoDecoderInfo](#getvideodecoderinfo) - Says what a decoder's stream is, once its sequence is read.
- [GetVideoEncoderInfo](#getvideoencoderinfo) - Says what an encoder codes to: what its stream's headers must say.
- [OpenVideoDecoder](#openvideodecoder) - Opens a decoder for one of the chip's codecs.
- [OpenVideoEncoder](#openvideoencoder) - Opens an encoder for a stream of pictures.
- [ReceiveVideoPacket](#receivevideopacket) - Hands out an encoder's next packet.
- [ReleaseVideoFrame](#releasevideoframe) - Gives a frame DecodeVideoFrame handed out back to the decoder.
- [ReleaseVideoPacket](#releasevideopacket) - Gives a packet back to the encoder that handed it out.
- [VideoDecCodecs](#videodeccodecs) - Says which codecs the chip's decoder takes.
- [VideoEncCodecs](#videoenccodecs) - Says which codecs the chip's encoder takes, and what one of them takes.

## CloseVideoDecoder

Closes a decoder OpenVideoDecoder made.

**SYNOPSIS**

```zig
fn CloseVideoDecoder(vb: *VideoBase, decoder: ?*VideoDecoder) void
```

**SINCE**

1.0. LVO -12.

**INPUTS**

- `decoder` - the decoder; null is left alone.

**RESULT**

Nothing.

**BEHAVIOR**

A picture the chip is still decoding for it is waited for, what is
queued dropped, its instance ended on the chip, and its memory freed -
the stream's ring, the work buffer and every frame. The chip itself
keeps running, for the next decoder.

**CONTEXT**

- Waits: yes, for the chip. - Interrupts: no.
- Locks: the resource's, around the chip. - Process: a Task will do.

**OWNERSHIP**

The decoder is gone, and so are the frames it handed out, given back
or not: nothing may read them afterwards.

**NOTES**

When the chip will not end the instance, its memory is kept, as the
chip may still write into it.

**BUGS**

None known.

**SEE ALSO**

`OpenVideoDecoder`

**EXAMPLES**

```zig
defer vb.CloseVideoDecoder(decoder);
```

## CloseVideoEncoder

Closes an encoder.

**SYNOPSIS**

```zig
fn CloseVideoEncoder(vb: *VideoBase, encoder: ?*VideoEncoder) void
```

**SINCE**

1.14. LVO -44.

**INPUTS**

- `encoder` - the encoder, or null.

**RESULT**

None.

**BEHAVIOR**

The chip finishes the pictures it was given, whose packets are
dropped, and the session is ended on it; then the encoder's memory
is given back - its packets too, those handed out and not released
among them. A chip that does not finish, or does not answer the
session's end, keeps the memory it was given, since it may still
write it. A null encoder does nothing.

**CONTEXT**

- Waits: yes, for the chip. - Interrupts: no.
- Locks: the resource's, around the chip. - Process: a Task will do.

**OWNERSHIP**

Every packet of the encoder is gone with it: none is to be read once
the call returns.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`OpenVideoEncoder`, `FlushVideoEncoder`

**EXAMPLES**

```zig
vb.FlushVideoEncoder(enc);
while (vb.ReceiveVideoPacket(enc, &packet) == video.VDERR_OK) {
    write(&packet);
    vb.ReleaseVideoPacket(enc, &packet);
}
vb.CloseVideoEncoder(enc);
```

## DecodeVideoFrame

Hands out a decoder's next frame, decoding as many pictures as that takes.

**SYNOPSIS**

```zig
fn DecodeVideoFrame(vb: *VideoBase, decoder: *VideoDecoder,
    frame: *VideoDecFrame) u32
```

**SINCE**

1.0. LVO -20.

**INPUTS**

- `decoder` - the decoder.
- `frame` - filled in.

**RESULT**

VDERR_OK, and `frame` holds the next frame to be shown (see
VideoDecFrame), lent until ReleaseVideoFrame. Otherwise `frame` is
left as it was, and: VDERR_NEED_DATA when every picture fed is decoded
and none is due yet - feed more; VDERR_END when the stream was ended
and its last frame handed out; VDERR_FULL when every frame buffer is
lent - give some back; VDERR_UNSUPPORTED for a stream the chip does
not take (10-bit H.264, too large, changing its size); VDERR_NO_MEMORY for
its frames; VDERR_CORRUPT when the chip stopped on the stream or did
not answer in half a second, after which the decoder does nothing
more.

**BEHAVIOR**

The first call reads the stream's sequence from what was fed - its
parameter sets and first picture; what comes before them is passed
over - and makes the decoder's frames. Each call then has the chip
decode the next picture fed, until one is due to be shown: with B
frames the chip holds pictures back, so a frame may come out only
after the next ones are fed. After VDFEED_END the ones held back come
out, one a call, then VDERR_END. The caller's task waits for the chip
meanwhile, the CPU free.

The frame's bytes are dropped from the caches before it is handed
out; they are the chip's, written by it - read them, do not write.

On an AMD graphics device the pictures were decoded as they were
fed: each call hands out the next frame due, and reads on in what was
fed where the stream waited for a frame back. Its frames are in the
system's memory, the rows shown alone, read back from the device as
each picture was decoded. A VP9 frame that is shown again - its
stream says so of a reference - is handed out again, the same planes
lent once more: each is released.

**CONTEXT**

- Waits: yes, for the chip. - Interrupts: no.
- Locks: the resource's, around the chip: decoders on other tasks wait
  meanwhile. - Process: a Task will do.

**OWNERSHIP**

The frame's planes are the decoder's, lent to the caller until
ReleaseVideoFrame or CloseVideoDecoder; the decoder does not write
them until then.

**NOTES**

A frame's time is the time of the picture it shows as it was fed: of
the pictures decoded and not yet shown, the earliest. A VP9 frame's
is that of the packet that shows it, its frames shown in the order
they come.

**BUGS**

None known.

**SEE ALSO**

`FeedVideoDecoder`, `ReleaseVideoFrame`, `GetVideoDecoderInfo`

**EXAMPLES**

```zig
var frame: video.VideoDecFrame = .{};
if (vb.DecodeVideoFrame(decoder, &frame) == video.VDERR_OK) {
    defer vb.ReleaseVideoFrame(decoder, &frame);
    show(frame.y.?, frame.cbcr.?, frame.pitch, frame.width, frame.height);
}
```

## FeedVideoDecoder

Feeds a decoder one picture of its stream.

**SYNOPSIS**

```zig
fn FeedVideoDecoder(vb: *VideoBase, decoder: *VideoDecoder,
    data: ?[*]const u8, length: u32, time: u64, flags: u32) u32
```

**SINCE**

1.0. LVO -16.

**INPUTS**

- `decoder` - the decoder.
- `data` - the picture's units in Annex B form, each after a start
  code; the parameter sets in front of the first picture. VP9: a
  packet as the container holds it, a frame or a superframe (SINCE
  1.5).
- `length` - how many bytes; 0 with VDFEED_END alone.
- `time` - when the picture is shown, in the caller's units
  (microseconds, say); handed back with its frame.
- `flags` - VDFEED_END with the stream's last picture, or after it.

**RESULT**

VDERR_OK; VDERR_FULL when the stream's ring has no room for it yet, or
64 pictures wait to be decoded - DecodeVideoFrame makes room, then the
picture is fed again; VDERR_END after the stream was ended, until
FlushVideoDecoder; VDERR_CORRUPT when the decoder stopped on the
stream before, or the chip did not take the data.

**BEHAVIOR**

The bytes are copied into the ring the chip reads, written back out
of the caches, and the chip told where they end. Nothing is decoded
here: DecodeVideoFrame does it.

On an AMD graphics device the bytes are copied and read at once
(videoparse.library): the sequence makes the stream on the device,
and each picture the call completes is decoded there and read back
into a frame of the system's memory, the caller's task waiting for
the device meanwhile. Pictures go on being read until the stream
needs a frame back that is still to be handed out or lent: then the
rest of the call's bytes are read by the next DecodeVideoFrame or
FeedVideoDecoder, and a call that comes while they are not answers
VDERR_FULL. A stream the device does not take answers
VDERR_UNSUPPORTED: H.264 other than 8-bit 4:2:0, the extended
profile, lossless pictures, slice groups, larger than 4096 each way;
H.265 other than Main, Main 10 and Main Still Picture, larger than
8192 x 4352; VP9 other than profile 0 and profile 2's 10 bits in
4:2:0, larger than 8192 x 4352, or a frame predicted from others that
is larger than both 1920 x 1088 and every frame before it. Smaller
frames, and frames predicted from pictures of other sizes, are
decoded.

**CONTEXT**

- Waits: yes, for the chip to take the command. - Interrupts: no.
- Locks: the resource's, around the chip. - Process: a Task will do.

**OWNERSHIP**

`data` is copied: the caller's again when the call returns.

**NOTES**

One picture per call keeps each frame's time right; a call with the
parameter sets alone counts as a picture of its own.

**BUGS**

None known.

**SEE ALSO**

`DecodeVideoFrame`, `FlushVideoDecoder`

**EXAMPLES**

```zig
while (vb.FeedVideoDecoder(decoder, unit.ptr, @intCast(unit.len), pts, 0) == video.VDERR_FULL) {
    if (vb.DecodeVideoFrame(decoder, &frame) == video.VDERR_OK) show(&frame);
}
```

## FeedVideoEncoder

Feeds an encoder one picture.

**SYNOPSIS**

```zig
fn FeedVideoEncoder(vb: *VideoBase, encoder: *VideoEncoder,
    picture: *const VideoEncPicture) u32
```

**SINCE**

1.14. LVO -48.

**INPUTS**

- `encoder` - the encoder.
- `picture` - the picture's planes in the encoder's format, its time
  and kind; where the chip does not write the headers, its slice
  header - or AV1's frame header - as bits with the places of the
  fields the chip fills in, and the units to put in front of it (see
  VideoEncPicture).

**RESULT**

VDERR_OK; VDERR_FULL when every place for a picture holds one the
chip has not finished, or whose packet was not received - a
ReceiveVideoPacket makes room, then the picture is fed again - and on
the VideoCore's firmware also when every packet is lent and the
firmware has more (a ReleaseVideoPacket first), or after
FlushVideoEncoder while packets are still to be received;
VDERR_UNSUPPORTED for a picture the encoder does not take - a plane
missing, a pitch narrower than a row, no slice header where the chip
wants one, a slice kind other than I or P, a slice header longer
than the chip copies, an AV1 frame the chip does not code (see
below), a quantiser past the codec's; VDERR_CORRUPT for a slice
header whose marks do not lie inside it in order, or whose kind is
not the one `kind` asks for, or a picture that refers to the one
before where there is none; or the error the encoder stopped on
before (on the firmware
VDERR_CORRUPT when it reported an error or did not answer in time,
VDERR_NO_ENGINE when its service closed).

**BEHAVIOR**

The picture's planes are copied into memory the chip reads - an I420
picture's two colour planes interleaved on the way, into NV12 - and
the rows past its bottom, up to the size coded, repeat its last row.
The units to go in front of it are copied too. The chip is handed
the picture to encode and the call returns: ReceiveVideoPacket waits
for it.

A picture with a slice header is the kind its header says: an IDR
unit is a key picture, which refers to nothing; otherwise an I or a P
picture, a P picture referring to the last picture that is a
reference (H.264's nal_ref_idc not 0; in H.265 every unit but
TRAIL_N). VEPIC_KEY and VEPIC_NOT_KEY are checked against it. Under
VERC_CQP a picture's `qp` other than 0 codes it at that quantiser,
its slice header's slice_qp_delta written by the chip to match. A
P010 picture's planes are copied as they are, their samples at the
top of their 16 bits.

An AV1 frame (SINCE 1.18) is a frame OBU, shown: a key frame, or an
inter frame referring to the frame before it, which it takes its CDFs
from (primary_ref_frame LAST_FRAME's) unless it is error resilient,
when it starts from the default ones. Every frame is a reference, and
one with disable_cdf_update, an intra-only frame, a frame shown again
or one not shown is VDERR_UNSUPPORTED. The chip writes the OBU's
size, the parts the marks name - from its own quantisers, loop
filter, CDEF and tiles - and the tile group; its `qp` is a qindex.

On the VideoCore's firmware, which writes the headers itself, the
picture's `slice` and `units` are not read and its `qp` neither: the
picture is copied into one of the firmware's input buffers, in its
layout, and handed over, waiting while every buffer is with the
firmware and nothing is to be received first. VEPIC_KEY has the
firmware asked for a key picture first; otherwise its period of key
pictures decides. A picture fed after FlushVideoEncoder's packets
were all received starts the stream again: a key picture.

**CONTEXT**

- Waits: yes, for the chip to take the command; on the VideoCore's
  firmware for an input buffer, 3 seconds at the most.
- Interrupts: no.
- Locks: the resource's, around the chip. - Process: a Task will do.

**OWNERSHIP**

Everything `picture` points at is copied: the caller's again when the
call returns.

**NOTES**

A stream starts with a key picture. The headers a picture's slice
header is written against - its SPS and PPS - must say what
GetVideoEncoderInfo says. AV1's sequence header must say the size,
profile, level and bits it says, 64 x 64 superblocks, CDEF, and none
of filter intra, the intra edge filter, inter-intra, masked or
distance-weighted compound, warped motion, the dual filter, motion
vectors from references, superres or loop restoration; screen
content tools 0.

**BUGS**

None known.

**SEE ALSO**

`ReceiveVideoPacket`, `GetVideoEncoderInfo`, `FlushVideoEncoder`

**EXAMPLES**

```zig
while (vb.FeedVideoEncoder(enc, &picture) == video.VDERR_FULL) {
    if (vb.ReceiveVideoPacket(enc, &packet) == video.VDERR_OK) {
        write(&packet);
        vb.ReleaseVideoPacket(enc, &packet);
    }
}
```

## FlushVideoDecoder

Drops what a decoder was fed and has not shown yet, for a seek.

**SYNOPSIS**

```zig
fn FlushVideoDecoder(vb: *VideoBase, decoder: *VideoDecoder) void
```

**SINCE**

1.0. LVO -32.

**INPUTS**

- `decoder` - the decoder.

**RESULT**

Nothing.

**BEHAVIOR**

A picture the chip is decoding is waited for, then everything queued
for the decoder dropped: the pictures fed and not decoded, the frames
decoded and not shown. The stream is no longer ended (VDFEED_END), so
it can be fed again - from a key frame, as after a seek. The sequence
and the frames stay: a stream fed after it is one of the same size.

**CONTEXT**

- Waits: yes, for the chip. - Interrupts: no.
- Locks: the resource's, around the chip. - Process: a Task will do.

**OWNERSHIP**

The frames handed out stay the caller's, to give back as before.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`FeedVideoDecoder`, `DecodeVideoFrame`

**EXAMPLES**

```zig
vb.FlushVideoDecoder(decoder);
feedFrom(keyFrameBefore(target));
```

## FlushVideoEncoder

Has every picture fed to an encoder come out, for the stream's end.

**SYNOPSIS**

```zig
fn FlushVideoEncoder(vb: *VideoBase, encoder: *VideoEncoder) void
```

**SINCE**

1.14. LVO -64.

**INPUTS**

- `encoder` - the encoder.

**RESULT**

None.

**BEHAVIOR**

From here on ReceiveVideoPacket waits for the chip to finish each
picture fed, rather than answering VDERR_NEED_DATA while it is at
one, until every one has come out - then it answers VDERR_NEED_DATA.
On the AMD device's encoder the next FeedVideoEncoder goes on with
the stream as before: nothing is dropped, and the stream's references
are kept. The VideoCore's firmware is handed the end of the stream:
once its last packet was received, the next picture fed starts the
stream again - a key picture, with the parameter sets in front.

**CONTEXT**

- Waits: no; on the VideoCore's firmware for its answers to what it
  sent meanwhile. - Interrupts: no.
- Locks: the resource's. - Process: a Task will do.

**OWNERSHIP**

Nothing.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`ReceiveVideoPacket`, `CloseVideoEncoder`

**EXAMPLES**

```zig
vb.FlushVideoEncoder(enc);
while (vb.ReceiveVideoPacket(enc, &packet) == video.VDERR_OK) {
    write(&packet);
    vb.ReleaseVideoPacket(enc, &packet);
}
```

## GetVideoDecoderInfo

Says what a decoder's stream is, once its sequence is read.

**SYNOPSIS**

```zig
fn GetVideoDecoderInfo(vb: *VideoBase, decoder: *VideoDecoder,
    info: *VideoDecInfo) u32
```

**SINCE**

1.0. LVO -28.

**INPUTS**

- `decoder` - the decoder.
- `info` - filled in.

**RESULT**

VDERR_OK, and `info` holds the stream's size as shown and as coded,
its bit depth, profile and frame rate (see VideoDecInfo), and how many
frames the decoder made. VDERR_NEED_DATA, and `info` all zero, while
what was fed holds no sequence yet; otherwise what DecodeVideoFrame
would answer for the stream (VDERR_UNSUPPORTED, VDERR_NO_MEMORY,
VDERR_CORRUPT).

**BEHAVIOR**

A decoder whose sequence is not read yet has the chip read it from
what was fed, and makes its frames, as the first DecodeVideoFrame
would; no picture is decoded. On an AMD graphics device the sequence
was read as it was fed: this answers what it said, and `frames` is
how many frames the decoder keeps for it.

**CONTEXT**

- Waits: yes, for the chip. - Interrupts: no.
- Locks: the resource's, around the chip. - Process: a Task will do.

**OWNERSHIP**

Nothing is kept.

**NOTES**

H.264's frame rate is its timing's half rate (fields): `rate_den` is
twice the stream's num_units_in_tick.

**BUGS**

None known.

**SEE ALSO**

`FeedVideoDecoder`, `DecodeVideoFrame`

**EXAMPLES**

```zig
var info: video.VideoDecInfo = .{};
if (vb.GetVideoDecoderInfo(decoder, &info) == video.VDERR_OK) open(info.width, info.height);
```

## GetVideoEncoderInfo

Says what an encoder codes to: what its stream's headers must say.

**SYNOPSIS**

```zig
fn GetVideoEncoderInfo(vb: *VideoBase, encoder: *VideoEncoder,
    info: *VideoEncInfo) u32
```

**SINCE**

1.14. LVO -60.

**INPUTS**

- `encoder` - the encoder.
- `info` - filled in.

**RESULT**

VDERR_OK, with `info` filled in (see VideoEncInfo).

**BEHAVIOR**

Answered from what OpenVideoEncoder set up: the profile and level
the chip codes to, the size it codes at, how many pictures a picture
refers to, the GOP, the largest packet, whether the chip writes the
headers itself (VEINFO_OWN_HEADERS) and whether it codes with CABAC
(VEINFO_CABAC), and what the picture parameter set and the slice
headers say of the quantiser, the deblocking and the CABAC tables.
Where the caller writes the headers, it writes them from these: a
parameter set that says otherwise makes a stream a decoder reads
wrong. The VideoCore's firmware writes its own (VEINFO_OWN_HEADERS):
what a header the caller writes would say is 0 there, and its
parameter sets come with each key picture's packet. For AV1 the
profile and level are seq_profile and seq_level_idx, and the parts
of a frame header that depend on the coding are the chip's: the
rest is 0.

**CONTEXT**

- Waits: no. - Interrupts: no.
- Locks: the resource's. - Process: a Task will do.

**OWNERSHIP**

Nothing.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`OpenVideoEncoder`, `FeedVideoEncoder`

**EXAMPLES**

```zig
var info: video.VideoEncInfo = .{};
_ = vb.GetVideoEncoderInfo(enc, &info);
sps.profile_idc = @intCast(info.profile);
sps.level_idc = @intCast(info.level);
```

## OpenVideoDecoder

Opens a decoder for one of the chip's codecs.

**SYNOPSIS**

```zig
fn OpenVideoDecoder(vb: *VideoBase, codec: u32,
    tags: ?[*]const TagItem, err: ?*u32) ?*VideoDecoder
```

**SINCE**

1.0. LVO -8.

**INPUTS**

- `codec` - one VDCODEC_*, of those VideoDecCodecs answers.
- `tags` - VDA_StreamSize, VDA_HeldFrames; null for neither.
- `err` - VDERR_OK, or why it failed; null if not wanted.

**RESULT**

The decoder, or null and in `err` why not: VDERR_NO_ENGINE when the
board has no decoder, its firmware is not in
DEVS:firmware/wave511_dec_fw.bin, or it would not wake or start - and
on an AMD graphics device where its firmware or the security
processor's table of contents is not in
DEVS:firmware/amdgpu/, or without videoparse.library; VDERR_UNSUPPORTED
for a codec it does not take; VDERR_BUSY when eight decoders are open;
VDERR_NO_MEMORY.

**BEHAVIOR**

The first decoder wakes the chip - its power domain, clocks and
resets - reads the firmware into a buffer below 4 GiB and starts it;
the chip runs from then on. Each decoder is an instance on the chip,
with a work buffer of 1784 KiB and the stream's ring
(VDA_StreamSize, 2 MiB by default, 64 KiB to 64 MiB). Its frames are
made when its first picture is decoded, or its stream asked about
(GetVideoDecoderInfo): as many compressed frames as the stream needs
and one, as many shown frames as that and VDA_HeldFrames (2 by
default, at most 16) - about 3 MiB each at 1080p.

On an AMD graphics device the first decoder has amdgpu.resource
power the decoder up, start
the security processor with its table of contents and load the
decoder's firmware - both files read from DEVS:firmware/amdgpu/,
named for the blocks' versions - then has the security processor
apply the decoder's start, a list of its register writes, and checks
that the firmware reads its ring. Each decoder reads its stream with
videoparse.library (opened here, from LIBS:) and is a stream on the
device, made when its sequence is read: in the device's memory a
context (128 KiB, and for H.264 192 bytes a macroblock for each
reference and the picture decoded, for H.265 about 3 MiB at 1080p,
for VP9 about 10.4 MiB at any size, the default probabilities written
into it, for AV1 34.7 MiB, the four sets of default CDFs written into
it), a surface for each of those, and the surface pictures are
written to - about 26 MiB at 1080p with four H.264 references, 24 MiB
for H.265 with five pictures in its buffer, 188 MiB for 10-bit H.265
at 4K with six, 41 MiB for VP9 at 1080p with its nine, 65 MiB for AV1
at 1080p and 262 MiB for 10-bit AV1 at 4K. An AV1 stream has a piece
of 20 KiB more for its frames' tables.
Its frames are in the system's memory, one for each picture the
stream holds and VDA_HeldFrames and two more; VDA_StreamSize is not
read.

**CONTEXT**

- Waits: yes, for the chip; the first open for the firmware's file.
- Interrupts: no. - Locks: the resource's, around the chip.
- Process: the first open, which reads the firmware with dos.library;
  once the chip runs a Task will do.

**OWNERSHIP**

The decoder is the caller's until CloseVideoDecoder; another task may
use it, one at a time. Its memory is the system's: the chip writes it,
and a task that ends with it open leaves it to the chip.

**NOTES**

The firmware is Chips&Media's, as StarFive ships it for their kernel
driver (scripts/fetch-vpu.sh fetches it into toolchain/, and the
build puts it on the disk); its licence is
DEVS:firmware/wave511.licence.

**BUGS**

None known.

**SEE ALSO**

`VideoDecCodecs`, `CloseVideoDecoder`, `FeedVideoDecoder`,
`DecodeVideoFrame`

**EXAMPLES**

```zig
var err: u32 = 0;
const decoder = vb.OpenVideoDecoder(video.VDCODEC_H264, null, &err) orelse return;
defer vb.CloseVideoDecoder(decoder);
```

## OpenVideoEncoder

Opens an encoder for a stream of pictures.

**SYNOPSIS**

```zig
fn OpenVideoEncoder(vb: *VideoBase, params: *const VideoEncParams,
    err: ?*u32) ?*VideoEncoder
```

**SINCE**

1.14. LVO -40.

**INPUTS**

- `params` - what to encode: the codec, the pictures' size, frame
  rate and format, the way of spending bits, the GOP, the profile and
  level wished for, the preset (see VideoEncParams).
- `err` - where the reason goes when the call fails; may be null.

**RESULT**

The encoder, its packets to come in the order its pictures are fed;
null when it cannot be had, with `err` set to: VDERR_UNSUPPORTED for
a codec the chip does not encode or parameters it does not take - a
size outside VideoEncCodecs' limits or odd, a format it does not
read, a frame rate of 0, VERC_ABR or VERC_CBR without a bit rate (on
the VideoCore's firmware one outside 25 kbit/s to 25 Mbit/s), a
profile or a level the codec's encoder does not code, or a size and
rate the highest level does not hold; VDERR_NO_ENGINE when the chip
would not wake, its firmware is missing or its firmware's encoder
speaks an older interface - on the BCM2711 when vchiq.resource is
missing or the firmware makes no encoder; VDERR_NO_MEMORY; VDERR_BUSY
when the chip runs as many sessions as it can. `err` is VDERR_OK on
success.

**BEHAVIOR**

The parameters are checked against what VideoEncCodecs says of the
codec for their format - on an AMD graphics device the most size its
memory free holds. The first encoder or decoder opened wakes the chip and starts
its firmware, read from the disk as a decoder's first open does. The
encoder's memory on the chip's side - its pictures, its packets, its
reference pictures - is taken here, and the session begun on the
chip, its rate control with it; the call waits for the chip to take
it. On the BCM2711 the VideoCore firmware's encoder is made through
vchiq.resource, its input and output set and its buffers handed over.

Unless `profile` and `level` are given, the encoder chooses them:
H.264's main profile on the AMD device's encoder, high on the
VideoCore's; H.265's Main, or Main 10 for P010 - the one format it
is coded from; AV1's Main, in 10 bits for P010 - and the lowest
level whose limits hold the size and the frame rate - and the bit
rate, where one is kept to. AV1's quantisers are qindexes, and one
below 8 is coded at 8, the finest the AMD device's encoder codes at.
GetVideoEncoderInfo says what was chosen, and what else the stream's
headers must say, or that the chip writes them itself.

**CONTEXT**

- Waits: yes, for the disk and the chip. - Interrupts: no.
- Locks: the resource's, around the chip. - Process: yes, where the
  chip still has to be woken - its firmware is read from the disk.

**OWNERSHIP**

The encoder is the caller's until CloseVideoEncoder; `params` is
copied.

**NOTES**

One task uses an encoder at a time. Several may be open at once, and
decoders beside them: the chip takes their work in turn.

**BUGS**

None known.

**SEE ALSO**

`VideoEncCodecs`, `GetVideoEncoderInfo`, `FeedVideoEncoder`,
`CloseVideoEncoder`

**EXAMPLES**

```zig
const params: video.VideoEncParams = .{ .width = 1920, .height = 1080, .rate_num = 60 };
var err: u32 = 0;
const enc = vb.OpenVideoEncoder(&params, &err) orelse return fail(err);
defer vb.CloseVideoEncoder(enc);
```

## ReceiveVideoPacket

Hands out an encoder's next packet.

**SYNOPSIS**

```zig
fn ReceiveVideoPacket(vb: *VideoBase, encoder: *VideoEncoder,
    packet: *VideoEncPacket) u32
```

**SINCE**

1.14. LVO -52.

**INPUTS**

- `encoder` - the encoder.
- `packet` - filled in.

**RESULT**

VDERR_OK, and `packet` holds the next picture's packet in the order
the pictures were fed (see VideoEncPacket), lent until
ReleaseVideoPacket. Otherwise `packet` is left as it was, and:
VDERR_NEED_DATA when the chip is still at the next picture and more
pictures can be fed meanwhile, or every picture fed has come out;
VDERR_FULL when every packet the encoder keeps is lent - one is to be
released first; VDERR_CORRUPT when the chip did not finish the
picture in time, or wrote no bytes or more than its buffer holds, or
the VideoCore's firmware reported an error - the stream stops there;
VDERR_NO_ENGINE once the chip stopped answering;
VDERR_NO_MEMORY where a packet with its parameter sets in front has
no memory.

**BEHAVIOR**

The next picture's packet is made once the chip has finished it: the
units fed with the picture, then the bytes the chip wrote, as many as
its feedback says, copied into a buffer of the system's memory. While
the chip is at it, the call waits only where nothing more can be fed
- every place for a picture taken - or after FlushVideoEncoder;
otherwise it answers VDERR_NEED_DATA, so that a caller who feeds and
receives in turn keeps the chip busy with the next picture while it
writes out the last.

The VideoCore's firmware writes the stream's parameter sets itself,
before each key picture: they come in that picture's packet, in front
of its units, as the units a picture is fed with do on a chip whose
headers the caller writes - `coded` counts the picture's own bytes.
Its packets are taken from the firmware as they come; the call waits
only after FlushVideoEncoder.

**CONTEXT**

- Waits: yes, for the chip, a second at the most; on the VideoCore's
  firmware after FlushVideoEncoder alone, 3 seconds a packet.
- Interrupts: no.
- Locks: the resource's, around the chip. - Process: a Task will do.

**OWNERSHIP**

The packet's bytes are the encoder's, lent: readable until
ReleaseVideoPacket or CloseVideoEncoder.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`FeedVideoEncoder`, `ReleaseVideoPacket`, `FlushVideoEncoder`

**EXAMPLES**

```zig
var packet: video.VideoEncPacket = .{};
while (vb.ReceiveVideoPacket(enc, &packet) == video.VDERR_OK) {
    _ = dl.Write(file, packet.data.?, packet.length);
    vb.ReleaseVideoPacket(enc, &packet);
}
```

## ReleaseVideoFrame

Gives a frame DecodeVideoFrame handed out back to the decoder.

**SYNOPSIS**

```zig
fn ReleaseVideoFrame(vb: *VideoBase, decoder: *VideoDecoder,
    frame: *VideoDecFrame) void
```

**SINCE**

1.0. LVO -24.

**INPUTS**

- `decoder` - the decoder it came from.
- `frame` - as DecodeVideoFrame filled it in.

**RESULT**

Nothing. `frame` is all zero afterwards.

**BEHAVIOR**

The chip may decode into the frame's buffer again. A frame not handed
out - all zero - or given back already is left alone.

**CONTEXT**

- Waits: yes, for the chip to take the command. - Interrupts: no.
- Locks: the resource's, around the chip. - Process: a Task will do.

**OWNERSHIP**

The planes are the decoder's again: nothing may read them afterwards.

**NOTES**

Frames may be given back in any order.

**BUGS**

None known.

**SEE ALSO**

`DecodeVideoFrame`

**EXAMPLES**

```zig
defer vb.ReleaseVideoFrame(decoder, &frame);
```

## ReleaseVideoPacket

Gives a packet back to the encoder that handed it out.

**SYNOPSIS**

```zig
fn ReleaseVideoPacket(vb: *VideoBase, encoder: *VideoEncoder,
    packet: *VideoEncPacket) void
```

**SINCE**

1.14. LVO -56.

**INPUTS**

- `encoder` - the encoder.
- `packet` - a packet ReceiveVideoPacket filled in.

**RESULT**

None.

**BEHAVIOR**

The packet's buffer is the encoder's again, for a packet to come; its
`data` is cleared. A packet already released, or one this encoder did
not hand out, is passed by.

**CONTEXT**

- Waits: no. - Interrupts: no.
- Locks: the resource's. - Process: a Task will do.

**OWNERSHIP**

The packet's bytes are not to be read once the call returns.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`ReceiveVideoPacket`

**EXAMPLES**

```zig
if (vb.ReceiveVideoPacket(enc, &packet) == video.VDERR_OK) {
    write(&packet);
    vb.ReleaseVideoPacket(enc, &packet);
}
```

## VideoDecCodecs

Says which codecs the chip's decoder takes.

**SYNOPSIS**

```zig
fn VideoDecCodecs(vb: *VideoBase) u32
```

**SINCE**

1.0. LVO -4.

**INPUTS**

None.

**RESULT**

A VDCODEC_* bit for each codec: VDCODEC_H264 | VDCODEC_H265 on the
JH7110, and with VDCODEC_VP9 (SINCE 1.5) and VDCODEC_AV1 (SINCE 1.6)
on x86-64 with an AMD graphics device whose video block is 4.0.2. 0
when the machine has no decoder, or it would not wake or its firmware
would not start.

**BEHAVIOR**

Answered from what the board lists, or the graphics device's table of
blocks; the chip is not woken. Whether the firmware is on the disk
only the first OpenVideoDecoder finds out.

**CONTEXT**

- Waits: no. - Interrupts: yes.
- Locks: none taken. - Process: a Task will do.

**OWNERSHIP**

Nothing.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`OpenVideoDecoder`

**EXAMPLES**

```zig
if (vb.VideoDecCodecs() & video.VDCODEC_H264 != 0) { ... }
```

## VideoEncCodecs

Says which codecs the chip's encoder takes, and what one of them takes.

**SYNOPSIS**

```zig
fn VideoEncCodecs(vb: *VideoBase, codec: u32,
    limits: ?*VideoEncLimits) u32
```

**SINCE**

1.14. LVO -36.

**INPUTS**

- `codec` - a VDCODEC_* bit whose limits are wanted, or 0.
- `limits` - filled in for `codec` where the chip encodes it; may be
  null. Its `formats`, where not 0, names the picture formats the
  most size is wanted for (`1 << VEFMT_*` each); 0 asks for the size
  every format the encoder takes holds.

**RESULT**

A VDCODEC_* bit for each codec the chip encodes; 0 when the machine
has no encoder, or its chip would not wake or its firmware would not
start.

**BEHAVIOR**

Answered from what the chip is, without waking it: whether its
firmware speaks to the encoder is found by the first
OpenVideoEncoder. Where `codec` is one of the bits answered and
`limits` is not null, `limits` says the least and the most size that
codec's encoder takes, the size it rounds a picture up to, and the
picture formats it takes (`1 << VEFMT_*` each); otherwise `limits` is
left as it was.

On the BCM2711 the VideoCore's firmware encodes H.264 where the board
lists its queue - from 32 x 32 to 1920 x 1920, in whole macroblocks,
from NV12 or I420; the BCM2712 has no encoder. On x86-64 an AMD
graphics device's encodes H.264 from 128 x 128 to 4096 x 2304, from
NV12, I420 and 32-bit RGB, and from 1.17 on H.265 from 130 x 128 to
4096 x 2304, 64 columns at a time across, from P010 as well; from
1.18 on AV1 from 128 x 128 to 8192 x 4352, likewise - each as far as
the device's memory holds it. From 1.23 on the most size is the
largest whose session - its pictures, its packets, its reconstructed
pictures - fits the largest piece of the device's memory free
(amdgpu.resource's AvailGPUMemory) in each format asked about: where
the codec's most does not, it is shrunk, width and height in
proportion, to a multiple of the alignment, and both are 0 where not
even the least size fits. AV1 at 8192 x 4352 takes 307 MiB from NV12
and I420, 477 from 32-bit RGB and 511 from P010; of the 384 MiB a
Radeon 780M's 512 have to hand out, P010 holds 7040 x 3728.

**CONTEXT**

- Waits: on an AMD graphics device, for amdgpu.resource's memory
  lock. - Interrupts: no.
- Locks: amdgpu.resource's memory lock, on an AMD graphics device.
- Process: a Task will do.

**OWNERSHIP**

Nothing.

**NOTES**

What the device's memory holds changes as decoders, encoders and
screens take it and give it back: the limits are those of the moment
they are asked for, which an OpenVideoEncoder just after holds to.

**BUGS**

None known.

**SEE ALSO**

`OpenVideoEncoder`, `VideoDecCodecs`

**EXAMPLES**

```zig
var limits: video.VideoEncLimits = .{ .formats = 1 << video.VEFMT_NV12 };
if (vb.VideoEncCodecs(video.VDCODEC_AV1, &limits) & video.VDCODEC_AV1 != 0) {
    // NV12 pictures up to limits.most_width x limits.most_height
}
```
