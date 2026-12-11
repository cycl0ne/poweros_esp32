# videoparse.library

videoparse.library's functions: an H.264, HEVC, VP9 or AV1 stream read
for a decoder - its parameter sets and slice headers or frame headers,
its pictures' order counts and references, the lists each slice
decodes from and the order the pictures are shown in - event by event
(sdk/libs/videoparse/); and from 1.5 the headers of an H.264, HEVC or
AV1 stream written for an encoder, from the same structures, with the
NAL units, OBUs and configuration records around them. Open it with
OpenLibrary("videoparse.library", 1); VP9 needs 1.1, writing 1.5.

Generated from the source by `./zig build autodoc`.

## Index

- [CloseVideoParser](#closevideoparser) - Closes a parser.
- [NextVideoEvent](#nextvideoevent) - Reads the stream on to its next event.
- [OpenVideoParser](#openvideoparser) - Makes a parser for a video stream, and reads its track's setup.
- [ParseVideoPacket](#parsevideopacket) - Hands a parser the stream's next packet.
- [ReleaseVideoSlot](#releasevideoslot) - Gives a slot back to the parser once the caller is done with it.
- [ResetVideoParser](#resetvideoparser) - Drops what a parser holds of the stream, for a seek.
- [WriteAv1Frame](#writeav1frame) - Writes an AV1 frame's uncompressed header into a bit buffer, and says where the parts a chip's encoder writes itself went.
- [WriteAv1Sequence](#writeav1sequence) - Writes an AV1 sequence header OBU's payload into a bit buffer.
- [WriteH264Pps](#writeh264pps) - Writes an H.264 picture parameter set's RBSP into a bit buffer.
- [WriteH264Slice](#writeh264slice) - Writes an H.264 slice header into a bit buffer, and says where two of its fields went.
- [WriteH264Sps](#writeh264sps) - Writes an H.264 sequence parameter set's RBSP into a bit buffer.
- [WriteHevcPps](#writehevcpps) - Writes an HEVC picture parameter set's RBSP into a bit buffer.
- [WriteHevcSlice](#writehevcslice) - Writes an HEVC slice segment header into a bit buffer, and says where the fields a chip's encoder fills in went.
- [WriteHevcSps](#writehevcsps) - Writes an HEVC sequence parameter set's RBSP into a bit buffer.
- [WriteHevcVps](#writehevcvps) - Writes an HEVC video parameter set's RBSP into a bit buffer.
- [WriteNalUnit](#writenalunit) - Makes a NAL unit of an RBSP, and writes it into a byte buffer.
- [WriteObu](#writeobu) - Makes an AV1 OBU of a payload, and writes it into a byte buffer.
- [WriteVideoConfig](#writevideoconfig) - Writes the configuration record of a track whose headers are given into a byte buffer.
- [WriteVideoDelimiter](#writevideodelimiter) - Writes the delimiter that starts an access unit or a temporal unit into a byte buffer.

## CloseVideoParser

Closes a parser.

**SYNOPSIS**

```zig
fn CloseVideoParser(base: *VideoParseBase, parser: ?*vp.VideoParser) void
```

**SINCE**

1.0. LVO -24.

**INPUTS**

- `parser`: what OpenVideoParser made, or null.

**RESULT**

None.

**BEHAVIOR**

Its parameter sets, its pictures' bookkeeping and its buffers are
freed, whatever it was doing: events not asked for are dropped, and
the slots are gone with it, those the caller has not given back too.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a task will do.

**OWNERSHIP**

The parser is gone after the call, and everything its events pointed
at. The packet's bytes are still the caller's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`OpenVideoParser`

**EXAMPLES**

```zig
vpb.CloseVideoParser(parser);
```

## NextVideoEvent

Reads the stream on to its next event.

**SYNOPSIS**

```zig
fn NextVideoEvent(base: *VideoParseBase, parser: *vp.VideoParser, event: *vp.VideoEvent) i32
```

**SINCE**

1.0. LVO -32.

**INPUTS**

- `parser`: what OpenVideoParser made.
- `event`: where the event goes.

**RESULT**

- VPERR_OK: `event` holds the next event.
- VPERR_NEED_DATA: the packet is read through; the next is to be
  handed over with `ParseVideoPacket`.
- VPERR_END: after VPPKT_END, every event said.
- VPERR_FULL: a picture needs a slot and none is free; one is to be
  given back with `ReleaseVideoSlot` before the next call.
- VPERR_CORRUPT: a unit that is not right was passed over - or the
  rest of the packet, where a unit's length went past its end; an AV1
  frame whose temporal unit ended before its last tile.
- VPERR_UNSUPPORTED: a unit the library does not read was passed over
  (a picture larger than VPA_MaxWidth or VPA_MaxHeight).
- VPERR_NOMEMORY: a unit was passed over for want of memory.

After an error the next call goes on with the next unit.

**BEHAVIOR**

The events of a picture come in this order: VPEV_SEQUENCE when it
begins a sequence that is new or says something else than the last
one did (the pictures of the last one shown first where its pictures'
size or kind changes); VPEV_MISSING for each frame a gap in H.264's
frame numbers skipped; VPEV_PICTURE; a VPEV_SLICE for each slice;
VPEV_DECODE once its slices are all given - when the next picture
begins, its access unit or the stream ends. After VPEV_DECODE come the
pictures the marking and the buffer let go of: VPEV_SHOW for each
picture due, in the order shown, VPEV_FREE for each slot the stream
needs no more.

VPEV_SEQUENCE's `sequence` is what the active sequence parameter set
says. VPEV_PICTURE's `picture` holds the picture's slot - the second
field of a pair in its first field's - its order counts, its parameter
sets and the reference pictures the stream holds before the picture is
marked, the first field of its own frame among them. VPEV_SLICE's
`slice` holds the unit as it came, its payload unescaped and the bit
its data starts at, the parsed header and its two lists, each entry
with its picture's slot, number and order counts. VPEV_MISSING's
`picture` holds the missing frame's slot, number and order counts: the
caller fills it - with grey, or a copy of the last reference - and it
is referred to as if it were there; it is never shown. VPEV_SHOW's
`slot` and `time` say which picture is due and when, VPEV_FREE's
`slot` which the stream let go of.

A slice whose parameter sets were never given, a picture that names
another picture parameter set than its first slice did, a redundant
picture's slices are passed over.

Of a VP9 stream (SINCE 1.1) each frame is VPEV_SEQUENCE before the
first and before one of another size, depth or colour; VPEV_PICTURE,
its `picture` holding the frame's header (`vp9`) and as `refs` the
pictures in the eight reference slots, in their order, VP_NO_SLOT
where one is empty; one VPEV_SLICE, the frame's bytes whole, its
compressed header at `data_bit`; VPEV_DECODE; VPEV_SHOW when it is
shown; then VPEV_FREE for each picture no reference slot holds any
more, the frame's own where it went into none. A frame that only shows
a reference is a VPEV_SHOW of that reference's slot, alone. A frame
that is not a key frame or an intra-only one is passed over
(VPERR_CORRUPT) at the start, after a reset and after a frame that was
not right, and so is one whose references are empty or of another
depth or sampling.

Of an AV1 stream (SINCE 1.2) each frame is VPEV_SEQUENCE before the
first and before one of another size, depth or colour, or after a
sequence header with another largest frame; VPEV_PICTURE, its
`picture` holding the frame's header (`av1`), the sequence header
(`av1_sequence`) and as `refs` the pictures in the eight reference
slots, in their order, VP_NO_SLOT where one is empty; a VPEV_SLICE
for each tile, its bytes as `unit` and `rbsp` and its number as
`tile`; VPEV_DECODE after the last; then VPEV_FREE for each picture
nothing holds any more. The frame a temporal unit shows - the last it
shows, of a stream in layers - is VPEV_SHOW once the unit has ended:
at the end of a packet marked VPPKT_ACCESS_UNIT, or else at the next
temporal delimiter. Its `picture` holds the header it is shown with:
the frame's own, or for a frame shown again (show_existing_frame) the
one that shows it, which says the frame's type and the film grain it
was stored with. A frame that is not a key frame or an intra-only one
is passed over (VPERR_CORRUPT) at the start, after a reset, after a
sequence header of another format and after a frame that was not
right; so is one whose references are empty, of another format or a
size it cannot be predicted from (more than twice its own, or less
than a sixteenth), and a frame shown again that is not a key frame
while one is waited for. The OBUs of other operating points than 0
are passed by.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a task will do.

**OWNERSHIP**

What an event points at - the sequence, the picture, the slice, the
parameter sets and the header, and the slice's units and payload - is
the parser's, and good until the next call on it. A slot an event
hands out is the caller's until it gives it back (`ReleaseVideoSlot`).

**NOTES**

The pictures are numbered too (`uid`), the missing ones with them, and
a number is never given twice: a list entry and a reference name their
picture by it as well as by its slot, which a later picture reuses.
No VPEV_SHOW comes between an AV1 frame's VPEV_PICTURE and its
VPEV_DECODE.

**BUGS**

None known.

**SEE ALSO**

`ParseVideoPacket`, `ReleaseVideoSlot`, `ResetVideoParser`

**EXAMPLES**

```zig
var event: vp.VideoEvent = .{};
while (true) {
    switch (vpb.NextVideoEvent(parser, &event)) {
        vp.VPERR_OK => {},
        vp.VPERR_NEED_DATA, vp.VPERR_END => break,
        vp.VPERR_FULL => return, // a shown picture is to be given back first
        else => continue, // a unit passed over
    }
    switch (event.kind) {
        vp.VPEV_SLICE => decodeSlice(event.slice.?),
        vp.VPEV_SHOW => show(event.slot, event.time),
        vp.VPEV_FREE => vpb.ReleaseVideoSlot(parser, event.slot),
        else => {},
    }
}
```

## OpenVideoParser

Makes a parser for a video stream, and reads its track's setup.

**SYNOPSIS**

```zig
fn OpenVideoParser(base: *VideoParseBase, codec: u32, setup: ?[*]const u8, bytes: u32, tags: ?[*]const utility.TagItem, err: ?*i32) ?*vp.VideoParser
```

**SINCE**

1.0. LVO -20.

**INPUTS**

- `codec`: what the stream is: VPCODEC_H264, VPCODEC_HEVC,
  VPCODEC_VP9 (SINCE 1.1) or VPCODEC_AV1 (SINCE 1.2).
- `setup`, `bytes`: the track's setup as its container holds it - an
  MP4's `avcC`, `hvcC` or `av1C`, a Matroska track's CodecPrivate - or
  null (or 0 bytes) for a stream in Annex B form, its parameter sets
  among its units. A VP9 track's is not read: its frames say
  everything.
- `tags`: `VPA_Slots`, the slots the caller keeps beyond the stream's
  own (pictures it has lent out, or reads on cores of its own after
  the stream let go of them; at most 32, default 0); `VPA_MaxWidth`
  and `VPA_MaxHeight`, the largest picture taken, in samples (default
  8192 each).
- `err`: where why it failed goes (VPERR_*), or null.

**RESULT**

The parser, or null - and `err` says why: VPERR_UNSUPPORTED for a
codec the library does not read or more than 32 slots of the caller's,
VPERR_CORRUPT for a setup that is not right, VPERR_NOMEMORY.

**BEHAVIOR**

An `avcC` or `hvcC` says how many bytes each unit's length takes in
the packets, and its parameter sets are read now; without one, each
packet's units follow start codes. The parameter sets are kept by
their ids, as many as the stream has (H.264's 32 sequence and 256
picture parameter sets, HEVC's 16 and 64), and a later one with the
same id takes the earlier one's place. An `av1C`'s sequence header is
read now, and one that is not right passed by: the packets of the key
frames carry it again; the packets are OBUs, each with its size.

The slots go from 0 to 17 plus `VPA_Slots`: sixteen frames the stream
may hold, the picture being decoded, and a first field waiting for its
second (H.264) - HEVC's sixteen pictures hold the one being decoded,
and two more stand for references the stream names and lacks. VP9's
go from 0 to 8 plus `VPA_Slots`: the eight reference slots' pictures
and the frame being decoded; AV1's from 0 to 9 plus `VPA_Slots`, one
more for the frame shown last, held until its temporal unit ends.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a task will do.

**OWNERSHIP**

The parser is the caller's, given back with `CloseVideoParser`. The
setup's bytes are read during the call and are not kept.

**NOTES**

An H.264 parser takes some 265 KiB, most of it the 256 picture
parameter sets; an HEVC parser some 330 KiB, most of it the sixteen
sequence parameter sets with their reference picture sets and the 64
picture parameter sets. Each takes as much again as the largest unit
for its unescaped copy. A VP9 parser takes some 26 KiB, an AV1
parser some 11 KiB, and nothing for their frames, which they read
where they are.

**BUGS**

None known.

**SEE ALSO**

`CloseVideoParser`, `ParseVideoPacket`, `NextVideoEvent`

**EXAMPLES**

```zig
var err: i32 = 0;
const parser = vpb.OpenVideoParser(vp.VPCODEC_H264, track.setup, track.setup_bytes, &[_]utility.TagItem{
    .{ .tag = vp.VPA_Slots, .data = 4 },
    .{},
}, &err) orelse return err;
defer vpb.CloseVideoParser(parser);
```

## ParseVideoPacket

Hands a parser the stream's next packet.

**SYNOPSIS**

```zig
fn ParseVideoPacket(base: *VideoParseBase, parser: *vp.VideoParser, packet: *const vp.VideoPacket) i32
```

**SINCE**

1.0. LVO -28.

**INPUTS**

- `parser`: what OpenVideoParser made.
- `packet`: its bytes (`data`, `bytes`) - units after start codes, or
  each after its length where the setup said so; a VP9 frame or
  superframe, as a WebM or Matroska block holds it - when its picture is
  shown (`time`, in the caller's units), and `flags`:
  `VPPKT_ACCESS_UNIT` where the packet is one access unit, as an MP4's
  or a Matroska track's is, so its picture ends with it;
  `VPPKT_END` at the stream's end, with or without bytes: every
  picture held is shown, and every slot let go of (VPEV_FREE).

**RESULT**

VPERR_OK; VPERR_FULL while the packet before still has events to ask
for - the packet is not taken.

**BEHAVIOR**

Nothing is read yet: `NextVideoEvent` reads the packet a unit at a
time, and answers VPERR_NEED_DATA once it is read through, which is
when the next is to be handed over. A picture whose packet did not say
VPPKT_ACCESS_UNIT ends when the next picture's first slice comes, or
a unit that comes only between pictures (a parameter set, an access
unit delimiter, SEI).

A VP9 packet's frames are read one after the other, by the index at
its end where it is a superframe; `VPPKT_ACCESS_UNIT` says nothing
more of it.

A picture takes the time of the packet its first slice came in. Where
pictures come out in another order than they came in, each is shown
at the earliest time of those waiting: the same where the container
gave each packet the time its picture is shown, and still rising
where it gave the time it is decoded.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a task will do.

**OWNERSHIP**

The bytes stay the caller's, and must stay as they are until
`NextVideoEvent` answers VPERR_NEED_DATA or VPERR_END, the parser is
reset or closed. The packet structure itself is copied.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`NextVideoEvent`, `ResetVideoParser`

**EXAMPLES**

```zig
const packet: vp.VideoPacket = .{ .data = got.data, .bytes = got.bytes, .flags = vp.VPPKT_ACCESS_UNIT, .time = got.time };
_ = vpb.ParseVideoPacket(parser, &packet);
```

## ReleaseVideoSlot

Gives a slot back to the parser once the caller is done with it.

**SYNOPSIS**

```zig
fn ReleaseVideoSlot(base: *VideoParseBase, parser: *vp.VideoParser, slot: u32) void
```

**SINCE**

1.0. LVO -36.

**INPUTS**

- `parser`: what OpenVideoParser made.
- `slot`: a slot VPEV_PICTURE or VPEV_MISSING handed out.

**RESULT**

None.

**BEHAVIOR**

A slot is the caller's from the event that handed it out until it
gives it back, and the stream's until it said VPEV_FREE of it; it is
handed out again only when it is neither. The caller gives each slot
back once, when the stream let go of it and its own use of it is
over: at once for a decoder that is done with a picture when the
stream is, later for one whose cores still read the picture or that
has lent it out. A slot given back before VPEV_FREE is free once the
stream lets go of it.

After `ResetVideoParser` no VPEV_FREE comes for the slots the caller
holds: it gives each back when its own use of it is over.

A slot past the last one is passed over.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a task will do; not while another task calls the parser.

**OWNERSHIP**

What the caller keeps by the slot - samples, a chip's surface - is
still its own; the slot's next picture is a new one.

**NOTES**

A picture waiting for a slot (VPERR_FULL) takes the slot given back
when `NextVideoEvent` is called next.

**BUGS**

None known.

**SEE ALSO**

`NextVideoEvent`

**EXAMPLES**

```zig
if (event.kind == vp.VPEV_FREE) vpb.ReleaseVideoSlot(parser, event.slot);
```

## ResetVideoParser

Drops what a parser holds of the stream, for a seek.

**SYNOPSIS**

```zig
fn ResetVideoParser(base: *VideoParseBase, parser: *vp.VideoParser) void
```

**SINCE**

1.0. LVO -40.

**INPUTS**

- `parser`: what OpenVideoParser made.

**RESULT**

None.

**BEHAVIOR**

The packet being read is let go of, the events not asked for are
dropped, and the pictures the stream held - references, pictures
waiting to be shown, the one being read - are forgotten without a
VPEV_SHOW or VPEV_FREE. The parameter sets stay: the next packet is
read as a stream's first - VPEV_SEQUENCE comes again with its first
picture - and pictures before its first IDR picture that refer to
others are read with the references they lack.

The slots the caller holds stay its own: it gives each back with
`ReleaseVideoSlot` when its own use of it is over. A slot handed out
by an event that was dropped is free at once.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a task will do.

**OWNERSHIP**

The last packet's bytes are the caller's again.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`ParseVideoPacket`, `ReleaseVideoSlot`

**EXAMPLES**

```zig
_ = mb.SeekMedia(film, track, time);
vpb.ResetVideoParser(parser);
```

## WriteAv1Frame

Writes an AV1 frame's uncompressed header into a bit buffer, and says where the parts a chip's encoder writes itself went.

**SYNOPSIS**

```zig
fn WriteAv1Frame(base: *VideoParseBase, bits: *vp.VideoBits, header: *const av1.Av1FrameHeader,
    seq: *const av1.Av1Sequence, primary: ?*const av1.Av1FrameHeader, marks: ?*av1.Av1FrameMarks) i32
```

**SINCE**

1.5. LVO -76.

**INPUTS**

- `bits`: the buffer, and where in it the header starts - after the
  OBU's header and size.
- `header`: the frame as the parser hands it out (`Av1FrameHeader`).
  Besides the fields the syntax codes, these are read: `ref_order_hint`
  for an error resilient frame that names its references' order hints;
  `order_hints` (each reference's order hint, from LAST_FRAME on) for
  skip_mode_present; `upscaled_width`, `frame_height` and the render
  size; `mi_col_starts`, `mi_row_starts`, `tile_cols` and `tile_rows`
  for the tiles.
- `seq`: the sequence header the frame belongs to.
- `primary`: the header of the frame `primary_ref_frame` names - what
  the loop filter deltas and the global motion are said against -, or
  null where `primary_ref_frame` is PRIMARY_REF_NONE.
- `marks`: where the parts went, or null.

**RESULT**

VPERR_OK, `bits.bit_pos` past the header's last field - not on a
byte. VPERR_CORRUPT for a value the syntax cannot hold (a size past
the sequence's bits or a size of a frame that does not override the
sequence's, a layout of tiles the syntax cannot say, a quantiser
delta past -64 to 63, chroma deltas that differ without
`separate_uv_delta_q`, a global motion parameter off its precision, a
primary reference frame without `primary`, a reference's
`delta_frame_id` of 0); VPERR_UNSUPPORTED for what the writer leaves
out: the presentation times of a decoder model; VPERR_OVERFLOW when
the buffer is too small, and `bits.overflow` set. On any of them
`bits` is as it was and `marks` is not written.

**BEHAVIOR**

uncompressed_header( ) (5.9.2), without the trailing bits of a frame
header OBU or the byte alignment before a frame OBU's tile group,
which are the caller's. What is derived is written from the fields:
`frame_is_intra` from `frame_type`; a frame's lossless segments from
its quantisers; render_and_frame_size_different where the render
size is not the frame's; diff_uv_delta where V's deltas are not U's;
loop_filter_delta_update where `loop_filter_delta_update` is set or a
delta differs from the primary frame's (the defaults without one),
each delta's update flag where it differs; the global motion types.

An inter frame names its seven references by `ref_frame_idx`, never
by frame_refs_short_signaling, and says its size itself, never as a
reference's (found_ref 0). The tiles are written as uniform where
`mi_col_starts` and `mi_row_starts` are the uniform layout of
`tile_cols_log2` and `tile_rows_log2`, and each tile's size
otherwise. Where the sequence has frame ids, `current_frame_id`,
`display_frame_id` of a frame shown again and each reference's
`delta_frame_id` are written. A decoder model's
buffer_removal_time_present_flag is written as 0, and an intra
frame's force_integer_mv, which is 1 whatever it says, as 0. The film
grain is said whole where it is applied, never loaded from a
reference frame (update_grain 1).

`marks` are each part's first bit, counted as `bits.bit_pos` counts
them, and its length: allow_high_precision_mv, the interpolation
filter (is_filter_switchable and interpolation_filter),
tile_info( ), quantization_params( ), delta_q_params( ),
delta_lf_params( ), loop_filter_params( ), cdef_params( ) and
read_tx_mode( ). A part the frame does not have is marked where it
would have been, its length 0.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated. The buffer and `marks` stay the caller's.

**NOTES**

A header read from a stream is written again with the same fields;
the bits differ where the stream named its references by short
signaling, took its size or its film grain from a reference, or coded
a flag the fields cannot tell from its default - diff_uv_delta with
equal deltas, a delta update of no change.

**BUGS**

None known.

**SEE ALSO**

`WriteAv1Sequence`, `WriteObu`, `NextVideoEvent`

**EXAMPLES**

```zig
var frame: vp.av1.Av1FrameHeader = .{ .frame_type = vp.av1.KEY_FRAME, .show_frame = true,
    .refresh_frame_flags = 0xFF, .base_q_idx = 120 };
var marks: vp.av1.Av1FrameMarks = .{};
if (vpb.WriteAv1Frame(&bits, &frame, &seq, null, &marks) != vp.VPERR_OK) return error.Header;
```

## WriteAv1Sequence

Writes an AV1 sequence header OBU's payload into a bit buffer.

**SYNOPSIS**

```zig
fn WriteAv1Sequence(base: *VideoParseBase, bits: *vp.VideoBits, seq: *const av1.Av1Sequence) i32
```

**SINCE**

1.5. LVO -72.

**INPUTS**

- `bits`: the buffer, and where in it the payload starts.
- `seq`: the sequence as the parser hands it out (`Av1Sequence`):
  its first `operating_points` operating points, the fields the
  syntax codes. `chosen_operating_point_idc` is not read.

**RESULT**

VPERR_OK, `bits.bit_pos` past the payload's trailing bits - on a
byte. VPERR_CORRUPT for a value the syntax cannot hold (a profile
past 2, more than 32 operating points, a bit depth the profile has
not, a size wider than its bits, a colour format the profile has
not); VPERR_OVERFLOW when the buffer is too small, and
`bits.overflow` set. On either, `bits` is as it was.

**BEHAVIOR**

sequence_header_obu( ) (5.5) with trailing_bits( ): the timing and
decoder model information, the operating points, the sizes, the
tools, color_config( ). seq_choose_screen_content_tools and
seq_choose_integer_mv are set where the field holds the SELECT
value. The colour description is written where
`color_description_present_flag` is set or a description is not 2,
unspecified. A reduced still picture header is written where
`reduced_still_picture_header` is set: then only its first operating
point's level.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated. The buffer stays the caller's.

**NOTES**

A sequence header read from a stream is written again as it came,
bit for bit.

**BUGS**

None known.

**SEE ALSO**

`WriteAv1Frame`, `WriteObu`, `WriteVideoConfig`

**EXAMPLES**

```zig
var seq: vp.av1.Av1Sequence = .{ .frame_width_bits = 11, .frame_height_bits = 11,
    .max_frame_width = 1920, .max_frame_height = 1080, .enable_order_hint = true, .order_hint_bits = 7,
    .enable_cdef = true };
seq.seq_level_idx[0] = 8; // level 4.0
if (vpb.WriteAv1Sequence(&bits, &seq) != vp.VPERR_OK) return error.Header;
```

## WriteH264Pps

Writes an H.264 picture parameter set's RBSP into a bit buffer.

**SYNOPSIS**

```zig
fn WriteH264Pps(base: *VideoParseBase, bits: *vp.VideoBits, pps: *const h264.H264Pps, sps: *const h264.H264Sps) i32
```

**SINCE**

1.5. LVO -48.

**INPUTS**

- `bits`: the buffer, and where in it the RBSP starts.
- `pps`: the picture parameter set as the parser hands it out
  (`H264Pps`). `valid` is not read; `group_ids`, of a slice group map
  of type 6, holds one id for each of the sequence's map units.
- `sps`: the sequence parameter set it names: its scaling lists are
  what a picture's fall back to, its chroma format says how many 8x8
  lists there are, its size how many map units.

**RESULT**

VPERR_OK, `bits.bit_pos` past the RBSP's trailing bits. VPERR_CORRUPT
for a value the syntax cannot hold (an id past 255, more than eight
slice groups, more than 32 references, a weighted_bipred_idc of 3, a
type 6 map without its ids); VPERR_OVERFLOW when the buffer is too
small, and `bits.overflow` set. On either, `bits` is as it was.

**BEHAVIOR**

pic_parameter_set_rbsp( ) (7.3.2.2) with rbsp_trailing_bits( ). The
slice groups are written for each map type. `deblocking_control` is
written as the structure holds it. The fields after
redundant_pic_cnt_present_flag - the 8x8 transform, the picture's
scaling lists, the second chroma QP offset - are written where one of
them says something: the 8x8 transform on, scaling lists of the
picture's own, or a second offset other than the first. A list is
said only where it differs from what the fall-back rule gives (Table
7-2: the sequence's lists where it has its own, the defaults
otherwise).

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated. The buffer stays the caller's.

**NOTES**

A picture parameter set read from a stream is written again as it
came, bit for bit, unless it said its last three fields with nothing
in them.

**BUGS**

None known.

**SEE ALSO**

`WriteH264Sps`, `WriteH264Slice`, `WriteNalUnit`

**EXAMPLES**

```zig
var pps: vp.h264.H264Pps = .{ .deblocking_control = true };
if (vpb.WriteH264Pps(&bits, &pps, &sps) != vp.VPERR_OK) return error.Header;
```

## WriteH264Slice

Writes an H.264 slice header into a bit buffer, and says where two of its fields went.

**SYNOPSIS**

```zig
fn WriteH264Slice(base: *VideoParseBase, bits: *vp.VideoBits, header: *const h264.H264SliceHeader,
    sps: *const h264.H264Sps, pps: *const h264.H264Pps, marks: ?*h264.H264SliceMarks) i32
```

**SINCE**

1.5. LVO -52.

**INPUTS**

- `bits`: the buffer, and where in it the header starts - the
  start of the slice's RBSP.
- `header`: the slice as the parser hands it out (`H264SliceHeader`).
  `idr` says whether it is of an IDR picture and `nal_ref_idc`
  whether it is a reference: they decide which fields there are,
  and the NAL unit `WriteNalUnit` makes of the slice is to say the
  same. `nal_kind` is not read. `qp` and `qs` are the slice's
  quantisers, `num_ref_idx` the references it uses of each list.
- `sps`, `pps`: the parameter sets the slice names (`header.pps_id`).
- `marks`: where the positions of first_mb_in_slice and
  slice_qp_delta go, or null.

**RESULT**

VPERR_OK, `bits.bit_pos` past slice_group_change_cycle, the header's
last field - not on a byte. VPERR_CORRUPT for a value the syntax
cannot hold (a first macroblock outside the picture, an IDR slice
that is not I or SI, more references than the slice may use, a
quantiser outside 0 to 51, an odd filter offset);
VPERR_UNSUPPORTED for a list change of the multiview extension
(`idc` 4 or 5); VPERR_OVERFLOW when the buffer is too small, and
`bits.overflow` set. On any of them `bits` is as it was and `marks`
is not written.

**BEHAVIOR**

slice_header( ) (7.3.3) with ref_pic_list_modification( ),
pred_weight_table( ) and dec_ref_pic_marking( ). slice_type is
written as `kind`, plus 5 where `all_same` is set.
num_ref_idx_active_override_flag is set where the slice's counts
differ from the picture parameter set's defaults (or a frame's
default is more than 16). A list's modification flag is set where
it has changes (`list_op_count`), and the end code follows them.
The weight table is written where the picture parameter set says
the slice has one - `weighted_pred` for P and SP slices,
`weighted_bipred_idc` 1 for B slices - each index with its own
weights where `luma_flag` and `chroma_flag` say so. The marking is
written for a reference slice: `no_output_of_prior_pics` and
`long_term_reference` of an IDR one, the operations of `mmco` where
`adaptive_marking` is set.

`marks.first_mb_in_slice` and `marks.slice_qp_delta` are the fields'
first bits, counted as `bits.bit_pos` counts them, and their lengths.
A chip's encoder that writes a slice of its own from this header as a
template finds them there.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated. The buffer and `marks` stay the caller's.

**NOTES**

What follows the header is the caller's: for CABAC slices
cabac_alignment_one_bit up to the byte, then the slice data and its
rbsp_slice_trailing_bits( ).

**BUGS**

None known.

**SEE ALSO**

`WriteH264Sps`, `WriteH264Pps`, `WriteNalUnit`, `NextVideoEvent`

**EXAMPLES**

```zig
var header: vp.h264.H264SliceHeader = .{ .idr = true, .nal_ref_idc = 3, .kind = .i, .all_same = true, .qp = 30 };
var marks: vp.h264.H264SliceMarks = .{};
if (vpb.WriteH264Slice(&bits, &header, &sps, &pps, &marks) != vp.VPERR_OK) return error.Header;
```

## WriteH264Sps

Writes an H.264 sequence parameter set's RBSP into a bit buffer.

**SYNOPSIS**

```zig
fn WriteH264Sps(base: *VideoParseBase, bits: *vp.VideoBits, sps: *const h264.H264Sps) i32
```

**SINCE**

1.5. LVO -44.

**INPUTS**

- `bits`: the buffer, and where in it the RBSP starts - most often
  at 0 of a buffer of its own; `WriteNalUnit` makes the unit of it.
- `sps`: the sequence as the parser hands it out (`H264Sps`): the
  fields the syntax codes, `sps_id` to the VUI's. `valid` is not
  read.

**RESULT**

VPERR_OK, `bits.bit_pos` past the RBSP's trailing bits - on a byte.
VPERR_CORRUPT for a value the syntax cannot hold (an id past 31, a
size of 0, a frame number of more than 16 bits); VPERR_OVERFLOW
when the buffer is too small, and `bits.overflow` set. On either,
`bits` is as it was.

**BEHAVIOR**

seq_parameter_set_rbsp( ) (7.3.2.1.1) with rbsp_trailing_bits( ). The
chroma format, the bit depths and the scaling lists are written for
the profiles that have them (High and those after it). A scaling
list is said only where it differs from what the fall-back rule
gives (Table 7-2), as the default list where it is that one, and
with its last repeated values left out where that is shorter.
The cropping is written where one of its four offsets is not 0.

The VUI (annex E) is written where `vui_present` is set or anything
it holds differs from its default: the aspect ratio, the overscan,
the video signal type - with the colour description where
`colour_description_present` is set or a description is not 2,
unspecified -, the chroma location, the timing, `pic_struct_present`
and the bitstream restriction. No HRD parameters are written.

What `WriteH264Sps` writes, the parser reads back into the same
fields.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated. The buffer stays the caller's.

**NOTES**

A sequence read from a stream is written again as it came, bit for
bit, unless the stream had HRD parameters - left out - or a cropping
flag set with four offsets of 0.

**BUGS**

None known.

**SEE ALSO**

`WriteH264Pps`, `WriteH264Slice`, `WriteNalUnit`, `WriteVideoConfig`

**EXAMPLES**

```zig
var rbsp: [256]u8 = undefined;
var bits: vp.VideoBits = .{ .buffer = &rbsp, .size = rbsp.len };
var sps: vp.h264.H264Sps = .{ .profile_idc = 66, .constraint_flags = 0xC0, .level_idc = 31,
    .width_mbs = 80, .height_map_units = 45, .poc_type = 2, .max_num_ref_frames = 1 };
if (vpb.WriteH264Sps(&bits, &sps) != vp.VPERR_OK) return error.Header;
```

## WriteHevcPps

Writes an HEVC picture parameter set's RBSP into a bit buffer.

**SYNOPSIS**

```zig
fn WriteHevcPps(base: *VideoParseBase, bits: *vp.VideoBits, pps: *const hevc.HevcPps) i32
```

**SINCE**

1.5. LVO -64.

**INPUTS**

- `bits`: the buffer, and where in it the RBSP starts.
- `pps`: the picture parameter set as the parser hands it out
  (`HevcPps`): `column_width` and `row_height` each tile's but the
  last where `tiles` is set and `uniform_spacing` is not, `scaling`
  its lists where `scaling_present` is set. `valid` is not read.

**RESULT**

VPERR_OK, `bits.bit_pos` past the RBSP's trailing bits. VPERR_CORRUPT
for a value the syntax cannot hold (an id past 63, a sequence id past
15, no references, more than 15, a tile of no width, an odd filter
offset); VPERR_OVERFLOW when the buffer is too small, and
`bits.overflow` set. On either, `bits` is as it was.

**BEHAVIOR**

pic_parameter_set_rbsp( ) (7.3.2.3) with rbsp_trailing_bits( ).
deblocking_filter_control_present_flag is set where the deblocking
says anything but the defaults - the override enabled, the filter
off, an offset. The scaling lists are each said once - as the
default, a copy of an earlier list, or their coefficients. The range
extension is written where one of its fields is not its default: a
largest transform skip size other than 4x4, cross-component
prediction, chroma QP offset lists, SAO offset scales.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated. The buffer stays the caller's.

**NOTES**

The range extension is read only for a sequence of a profile that has
it (`HevcSps.profile_idc` 4 or more): a picture parameter set with
one belongs with such a sequence.

**BUGS**

None known.

**SEE ALSO**

`WriteHevcSps`, `WriteHevcSlice`, `WriteNalUnit`

**EXAMPLES**

```zig
var pps: vp.hevc.HevcPps = .{ .loop_filter_across_slices = true, .cu_qp_delta_enabled = true };
if (vpb.WriteHevcPps(&bits, &pps) != vp.VPERR_OK) return error.Header;
```

## WriteHevcSlice

Writes an HEVC slice segment header into a bit buffer, and says where the fields a chip's encoder fills in went.

**SYNOPSIS**

```zig
fn WriteHevcSlice(base: *VideoParseBase, bits: *vp.VideoBits, header: *const hevc.HevcSliceHeader,
    sps: *const hevc.HevcSps, pps: *const hevc.HevcPps, marks: ?*hevc.HevcSliceMarks) i32
```

**SINCE**

1.5. LVO -68.

**INPUTS**

- `bits`: the buffer, and where in it the header starts - the start
  of the segment's RBSP.
- `header`: the segment as the parser hands it out
  (`HevcSliceHeader`). `nal_type` is the type of the unit it goes in,
  which decides fields of the header; `WriteNalUnit` is to make the
  unit of that type. `qp` is the slice's quantiser, `num_ref_idx`
  the references it uses of each list, `st_rps` its own short-term
  set where `st_rps_sps` is not set, `lt_poc_lsb`, `lt_used`,
  `lt_msb_present` and `lt_msb_cycle` its `num_lt` long-term
  pictures, `entry_points` its `num_entry_points` substreams' sizes.
  `slice_addr`, `st_rps_bits` and `data_offset` are not read.
- `sps`, `pps`: the parameter sets the segment names.
- `marks`: where the fields a chip's encoder fills in went, or null.

**RESULT**

VPERR_OK, `bits.bit_pos` past the header's byte_alignment( ) - on a
byte, where the segment's data starts. VPERR_CORRUPT for a value the
syntax cannot hold (an address outside the picture, a set index past
the sequence's sets, more references than 15, a list entry past the
pictures the slice may use, a quantiser outside its range, an odd
filter offset, entry points without their sizes, long-term pictures
whose most significant bits go backwards); VPERR_OVERFLOW when the
buffer is too small, and `bits.overflow` set. On any of them `bits`
is as it was and `marks` is not written.

**BEHAVIOR**

slice_segment_header( ) (7.3.6.1) with pred_weight_table( ) and
byte_alignment( ). A dependent segment (`dependent`) is its address
and entry points; an independent one is all the rest. The slice's
own short-term set is coded on its own, not predicted from the
sequence's; its long-term pictures are each said in the header
(num_long_term_sps 0). num_ref_idx_active_override_flag is set where
the counts differ from the picture parameter set's defaults, a
list's modification flag where `list_modified` says so. The weight
table is written where the picture parameter set says the slice has
one, each index's flag set where its weight or offset is not the
default. deblocking_filter_override_flag is set where the slice's
deblocking differs from the picture parameter set's. The extra
header bits are written as 0, the entry points' offsets each in as
many bits as the largest size takes, the header extension as empty.

The marks are each field's first bit, counted as `bits.bit_pos`
counts them, and its length; a field the header does not have is
marked where it would have been, its length 0.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated. The buffer and `marks` stay the caller's.

**NOTES**

A header read from a stream is written again with the same fields,
but where the stream predicted the slice's short-term set or named
the sequence's long-term pictures, the bits differ.

**BUGS**

None known.

**SEE ALSO**

`WriteHevcSps`, `WriteHevcPps`, `WriteNalUnit`, `NextVideoEvent`

**EXAMPLES**

```zig
var header: vp.hevc.HevcSliceHeader = .{ .nal_type = vp.hevc.HEVC_NAL_IDR_W_RADL, .first_slice_in_pic = true, .qp = 30 };
var marks: vp.hevc.HevcSliceMarks = .{};
if (vpb.WriteHevcSlice(&bits, &header, &sps, &pps, &marks) != vp.VPERR_OK) return error.Header;
```

## WriteHevcSps

Writes an HEVC sequence parameter set's RBSP into a bit buffer.

**SYNOPSIS**

```zig
fn WriteHevcSps(base: *VideoParseBase, bits: *vp.VideoBits, sps: *const hevc.HevcSps) i32
```

**SINCE**

1.5. LVO -60.

**INPUTS**

- `bits`: the buffer, and where in it the RBSP starts.
- `sps`: the sequence as the parser hands it out (`HevcSps`): the
  fields the syntax codes, `st_rps` its first `num_st_rps` short-term
  sets, `lt_poc_lsb_sps` its first `num_lt_sps` long-term pictures,
  `scaling` its lists where `scaling_data_present` is set. `valid` is
  not read.

**RESULT**

VPERR_OK, `bits.bit_pos` past the RBSP's trailing bits. VPERR_CORRUPT
for a value the syntax cannot hold (an id past 15, a size of 0, a
short-term set whose pictures are not in order, a latency below the
reordering); VPERR_OVERFLOW when the buffer is too small, and
`bits.overflow` set. On either, `bits` is as it was.

**BEHAVIOR**

seq_parameter_set_rbsp( ) (7.3.2.2) with rbsp_trailing_bits( ):
profile_tier_level( ) with the general fields alone; the conformance
window where one of its offsets is not 0; the buffering of each
sub-layer where `sub_layer_ordering_present` is set, each the same -
sps_max_latency_increase_plus1 from `max_latency`; the scaling lists
each said once - as the default, a copy of an earlier list, or its
coefficients; every short-term set coded on its own, none predicted
from another.

The VUI (annex E) is written where `vui_present` is set or anything
it holds differs from its default, the colour description where
`colour_description_present` is set or a description is not 2; the
timing without HRD parameters. The range extension is written where
one of its flags is set.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated. The buffer stays the caller's.

**NOTES**

A sequence read from a stream is written again as it came, bit for
bit, unless the stream had HRD parameters - left out -, short-term
sets predicted from one another, sub-layers with buffering of their
own, or a list said where it was the default.

**BUGS**

None known.

**SEE ALSO**

`WriteHevcVps`, `WriteHevcPps`, `WriteHevcSlice`, `WriteNalUnit`

**EXAMPLES**

```zig
var sps: vp.hevc.HevcSps = .{ .profile_idc = 1, .profile_compat = 0x6, .level_idc = 93,
    .width = 1920, .height = 1080, .log2_ctb = 5, .log2_max_tb = 5, .conf_bottom = 4 };
if (vpb.WriteHevcSps(&bits, &sps) != vp.VPERR_OK) return error.Header;
```

## WriteHevcVps

Writes an HEVC video parameter set's RBSP into a bit buffer.

**SYNOPSIS**

```zig
fn WriteHevcVps(base: *VideoParseBase, bits: *vp.VideoBits, vps: *const hevc.HevcVps) i32
```

**SINCE**

1.5. LVO -56.

**INPUTS**

- `bits`: the buffer, and where in it the RBSP starts.
- `vps`: the video parameter set (`HevcVps`): its id, the layers and
  sub-layers, the general profile, tier and level, the highest
  sub-layer's buffering, the timing. `valid` is not read.

**RESULT**

VPERR_OK, `bits.bit_pos` past the RBSP's trailing bits. VPERR_CORRUPT
for a value the syntax cannot hold (an id past 15, more than 7
sub-layers, a buffer of no pictures or of fewer than it reorders);
VPERR_OVERFLOW when the buffer is too small, and `bits.overflow`
set. On either, `bits` is as it was.

**BEHAVIOR**

video_parameter_set_rbsp( ) (7.3.2.1) with rbsp_trailing_bits( ):
profile_tier_level( ) with the general fields alone, no sub-layer
saying a profile or level of its own; the buffering of each
sub-layer where `sub_layer_ordering_present` is set, each the same;
one layer set (vps_num_layer_sets_minus1 0); the timing without HRD
parameters; no extension.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated. The buffer stays the caller's.

**NOTES**

The decoder of the base layer reads nothing of it, but a stream
needs it before its first sequence parameter set.

**BUGS**

None known.

**SEE ALSO**

`WriteHevcSps`, `WriteNalUnit`, `WriteVideoConfig`

**EXAMPLES**

```zig
var vps: vp.hevc.HevcVps = .{ .profile_idc = 1, .profile_compat = 0x6, .level_idc = 93 };
if (vpb.WriteHevcVps(&bits, &vps) != vp.VPERR_OK) return error.Header;
```

## WriteNalUnit

Makes a NAL unit of an RBSP, and writes it into a byte buffer.

**SYNOPSIS**

```zig
fn WriteNalUnit(base: *VideoParseBase, out: *vp.VideoBits, codec: u32, nal_type: u32, level: u32,
    rbsp: ?[*]const u8, bytes: u32, flags: u32) i32
```

**SINCE**

1.5. LVO -80.

**INPUTS**

- `out`: the buffer, `bit_pos` on a byte: where the unit goes.
- `codec`: VPCODEC_H264 or VPCODEC_HEVC.
- `nal_type`: nal_unit_type (H264_NAL_*, HEVC_NAL_*).
- `level`: H.264's nal_ref_idc, 0 to 3; HEVC's TemporalId, 0 to 6.
- `rbsp`, `bytes`: the payload - an RBSP as the write calls make it,
  or a slice's whole RBSP, its data and trailing bits after its
  header. It may not overlap `out`'s buffer.
- `flags`: what goes before the unit: VPNAL_START_CODE (00 00 00 01),
  VPNAL_SHORT_START_CODE (00 00 01) or VPNAL_LENGTH (the unit's
  length in four bytes, the most significant first); none of them
  for the unit alone.

**RESULT**

VPERR_OK, `out.bit_pos` past the unit. VPERR_CORRUPT for a value the
header cannot hold, more than one of the flags, a buffer not on a
byte, a payload that overlaps it, a payload whose unit would end in
a single zero byte; VPERR_UNSUPPORTED for another
codec; VPERR_OVERFLOW when the buffer is too small, and
`out.overflow` set. On any of them `out` is as it was.

**BEHAVIOR**

nal_unit( ) (7.3.1 of either standard): the header - H.264's byte of
forbidden_zero_bit, nal_ref_idc and nal_unit_type, HEVC's two of
forbidden_zero_bit, nal_unit_type, nuh_layer_id 0 and
nuh_temporal_id_plus1 - then the payload with an
emulation_prevention_three_byte put after each two zero bytes that a
byte of 0 to 3 follows, and after two zero bytes that end it. Each
byte of the buffer from `out.bit_pos` on is written whole.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated. The payload and the buffer stay the caller's.

**NOTES**

The unit is at most `bytes * 3 / 2 + 7` bytes long, a start code or
a length included: a buffer of that size is never too small.

An RBSP ends in the byte of its stop bit, or in cabac_zero_words,
zero bytes in pairs; a unit's last byte is never 0. A payload ending
in a zero byte that no other one precedes - or one an escape cut off
from the zeros before it - has no unit a reader takes back the same,
and is refused.

**BUGS**

None known.

**SEE ALSO**

`WriteH264Sps`, `WriteHevcSps`, `WriteVideoDelimiter`, `WriteObu`

**EXAMPLES**

```zig
var stream: [512]u8 = undefined;
var out: vp.VideoBits = .{ .buffer = &stream, .size = stream.len };
_ = vpb.WriteNalUnit(&out, vp.VPCODEC_H264, vp.h264.H264_NAL_SPS, 3, &rbsp, bits.bit_pos / 8, vp.VPNAL_START_CODE);
```

## WriteObu

Makes an AV1 OBU of a payload, and writes it into a byte buffer.

**SYNOPSIS**

```zig
fn WriteObu(base: *VideoParseBase, out: *vp.VideoBits, obu_type: u32, temporal_id: u32, spatial_id: u32,
    payload: ?[*]const u8, bytes: u32, flags: u32) i32
```

**SINCE**

1.5. LVO -84.

**INPUTS**

- `out`: the buffer, `bit_pos` on a byte: where the OBU goes.
- `obu_type`: OBU_SEQUENCE_HEADER, OBU_FRAME and the other OBU_*.
- `temporal_id`, `spatial_id`: the layer, 0 to 7 and 0 to 3; written
  only with VPOBU_EXTENSION.
- `payload`, `bytes`: what the OBU holds - a sequence header as
  `WriteAv1Sequence` writes it, a frame header with its trailing bits,
  a frame's header and tile group. It may not overlap `out`'s buffer;
  it may be null where `bytes` is 0.
- `flags`: VPOBU_EXTENSION for an OBU with obu_extension_header( ).

**RESULT**

VPERR_OK, `out.bit_pos` past the OBU. VPERR_CORRUPT for a type past
15, a layer past its bits, an unknown flag, a buffer not on a byte, a
payload that overlaps it; VPERR_OVERFLOW when the buffer is too
small, and `out.overflow` set. On any of them `out` is as it was.

**BEHAVIOR**

open_bitstream_unit( ) (5.3.1): obu_header( ) with
obu_has_size_field set - and obu_extension_header( ) where asked
for -, obu_size in leb128( ) of the fewest bytes, then the payload as
it is.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated. The payload and the buffer stay the caller's.

**NOTES**

The OBU is at most `bytes + 7` bytes long.

**BUGS**

None known.

**SEE ALSO**

`WriteAv1Sequence`, `WriteAv1Frame`, `WriteVideoDelimiter`

**EXAMPLES**

```zig
_ = vpb.WriteObu(&out, vp.av1.OBU_SEQUENCE_HEADER, 0, 0, &payload, bits.bit_pos / 8, 0);
```

## WriteVideoConfig

Writes the configuration record of a track whose headers are given into a byte buffer.

**SYNOPSIS**

```zig
fn WriteVideoConfig(base: *VideoParseBase, out: *vp.VideoBits, codec: u32, headers: ?[*]const u8, bytes: u32) i32
```

**SINCE**

1.5. LVO -92.

**INPUTS**

- `out`: the buffer, `bit_pos` on a byte: where the record goes.
- `codec`: VPCODEC_H264, VPCODEC_HEVC or VPCODEC_AV1.
- `headers`, `bytes`: the track's headers. For H.264 and HEVC NAL
  units in Annex B, each after a start code: the parameter sets, as
  `WriteNalUnit` makes them or an encoder hands them out, SEI units
  for HEVC; units of other types are left out. For AV1 OBUs, each
  with its size but the last: the sequence header, metadata OBUs;
  others are left out.

**RESULT**

VPERR_OK, `out.bit_pos` past the record. VPERR_CORRUPT for headers
without a sequence parameter set or sequence header, one that does
not read, a unit too long for the record, more units than it counts,
a buffer not on a byte; VPERR_UNSUPPORTED for another codec, or a
sequence the parser does not read; VPERR_NOMEMORY; VPERR_OVERFLOW
when the buffer is too small, and `out.overflow` set. On any of them
`out.bit_pos` is as it was.

**BEHAVIOR**

The record a track's sample entry holds, without its box header -
what a container keeps as the track's setup and `OpenVideoParser`
reads:

- `avcC` (ISO 14496-15 5.3.3.1): the profile, its compatibility byte
  and the level of the first SPS, four-byte lengths, the SPSs and the
  PPSs in the order given, and for the High profiles (100, 110, 122,
  144) the chroma format, the bit depths and the SPS extensions.
- `hvcC` (8.3.3.1): the general profile, tier, compatibility,
  constraints and level of the first SPS; its min_spatial_segmentation_idc;
  the parallelism the first PPS allows - 0 where the segmentation is
  0 -; its chroma format and bit depths; no frame rate; the most
  sub-layers the VPS or the SPS has; the SPS's temporal id nesting;
  four-byte lengths; then an array each of the VPSs, SPSs, PPSs -
  complete -, the prefix and the suffix SEI units - not complete -,
  each in the order given.
- `av1C` (AV1 in ISO BMFF 2.3.3): the profile, the first operating
  point's level and tier, the bit depth, the colour format of the
  sequence header, its first operating point's initial display delay
  where it says one, then the sequence header and metadata OBUs as
  they came.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

What it allocates to read an HEVC sequence it frees. The headers and
the buffer stay the caller's.

**NOTES**

The record is at most `bytes + 32` bytes long for H.264 and HEVC,
`bytes + 4` for AV1.

**BUGS**

None known.

**SEE ALSO**

`WriteNalUnit`, `WriteObu`, `OpenVideoParser`

**EXAMPLES**

```zig
var record: [256]u8 = undefined;
var out: vp.VideoBits = .{ .buffer = &record, .size = record.len };
if (vpb.WriteVideoConfig(&out, vp.VPCODEC_H264, &headers, headers_len) == vp.VPERR_OK)
    track.config_bytes = out.bit_pos / 8;
```

## WriteVideoDelimiter

Writes the delimiter that starts an access unit or a temporal unit into a byte buffer.

**SYNOPSIS**

```zig
fn WriteVideoDelimiter(base: *VideoParseBase, out: *vp.VideoBits, codec: u32, pic_type: u32, flags: u32) i32
```

**SINCE**

1.5. LVO -88.

**INPUTS**

- `out`: the buffer, `bit_pos` on a byte: where the delimiter goes.
- `codec`: VPCODEC_H264, VPCODEC_HEVC or VPCODEC_AV1.
- `pic_type`: the slice types the access unit's picture has - H.264's
  primary_pic_type, 0 to 7 (0 I, 1 I and P, 2 I, P and B, ...);
  HEVC's pic_type, 0 to 2. Not read for AV1.
- `flags`: for H.264 and HEVC what goes before the unit, as
  `WriteNalUnit` takes it (VPNAL_*); for AV1 VPOBU_EXTENSION or 0.

**RESULT**

VPERR_OK, `out.bit_pos` past the delimiter. VPERR_CORRUPT for a
picture type past the codec's, a flag `WriteNalUnit` or `WriteObu`
refuses, a buffer not on a byte; VPERR_UNSUPPORTED for another codec;
VPERR_OVERFLOW when the buffer is too small, and `out.overflow` set.
On any of them `out` is as it was.

**BEHAVIOR**

H.264: access_unit_delimiter_rbsp( ) (7.3.2.4) in a NAL unit of type
9, nal_ref_idc 0. HEVC: access_unit_delimiter_rbsp( ) (7.3.2.5) in a
unit of type 35, TemporalId 0. AV1: a temporal delimiter OBU (5.6),
of size 0 - its layer 0 where VPOBU_EXTENSION asks for the
extension. Each is made by `WriteNalUnit` or `WriteObu`.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated. The buffer stays the caller's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`WriteNalUnit`, `WriteObu`

**EXAMPLES**

```zig
_ = vpb.WriteVideoDelimiter(&out, vp.VPCODEC_H264, 0, vp.VPNAL_LENGTH);
```
