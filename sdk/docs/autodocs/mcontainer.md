# mcontainer

A container module's functions (SINCE media 1.5): what media.library
calls a kind of container's code in LIBS:codecs/ with
(sdk/libs/media/mcontainer.zig); the base is the module's, opened with
OpenLibrary("codecs/<kind>.container"). Two tasks may each read a track
of their own at once; `file.lock` lets one at a time at the source. A
module answers MERR_UNSUPPORTED to a file whose layout is not its own.

Generated from the source by `./zig build autodoc`.

## Index

- [AddContainerTrack](#addcontainertrack) - Track `track` of the writer, as the library filled it in, taken before the first packet: 0, or MERR_UNSUPPORTED for a codec the kind cannot carry or a setup it lacks.
- [CloseContainer](#closecontainer) - What the module holds of the file given back, if it made anything: after a failed open too.
- [CloseContainerWriter](#closecontainerwriter) - The file finished - what is held written, then its index - and what the module keeps of it given back: 0, or MERR_*.
- [OpenContainer](#opencontainer) - The file's index read, its tracks and tags made out of it, and every track at its first packet: 0, or MERR_*.
- [OpenContainerWriter](#opencontainerwriter) - A file to be written taken (SINCE media 1.13): what the module keeps of it made, nothing written yet.
- [ReadContainerPacket](#readcontainerpacket) - The track's next packet into `packet`: 0, MERR_END, or MERR_*.
- [SeekContainer](#seekcontainer) - The track moved to the key packet at or before `time`, in microseconds: 0, or MERR_*.
- [WriteContainerPacket](#writecontainerpacket) - A packet of track `track` written, or held to be written with the others of its fragment or cluster: 0, or MERR_*.

## AddContainerTrack

Track `track` of the writer, as the library filled it in, taken before the first packet: 0, or MERR_UNSUPPORTED for a codec the kind cannot carry or a setup it lacks.

**SYNOPSIS**

```zig
i32 AddContainerTrack(*mcontainer.MediaContainerWriter writer, u32 track)
```

## CloseContainer

What the module holds of the file given back, if it made anything: after a failed open too.

**SYNOPSIS**

```zig
void CloseContainer(*mcontainer.MediaContainerFile file)
```

**BEHAVIOR**

The file and its tracks' buffers stay the library's.

## CloseContainerWriter

The file finished - what is held written, then its index - and what the module keeps of it given back: 0, or MERR_*.

**SYNOPSIS**

```zig
i32 CloseContainerWriter(*mcontainer.MediaContainerWriter writer)
```

**BEHAVIOR**

The library hands on what is still in its buffer after it.

## OpenContainer

The file's index read, its tracks and tags made out of it, and every track at its first packet: 0, or MERR_*.

**SYNOPSIS**

```zig
i32 OpenContainer(*mcontainer.MediaContainerFile file, bool check)
```

**BEHAVIOR**

With `check`, MERR_UNKNOWN when the bytes are not its kind's. On what
opened the file, which it reads.

## OpenContainerWriter

A file to be written taken (SINCE media 1.13): what the module keeps of it made, nothing written yet.

**SYNOPSIS**

```zig
i32 OpenContainerWriter(*mcontainer.MediaContainerWriter writer)
```

**BEHAVIOR**

0, or MERR_* with nothing kept; MERR_UNSUPPORTED from a module that does
not write `writer.kind`.

## ReadContainerPacket

The track's next packet into `packet`: 0, MERR_END, or MERR_*.

**SYNOPSIS**

```zig
i32 ReadContainerPacket(*mcontainer.MediaContainerFile file, u32 track, *media.MediaPacket packet)
```

**BEHAVIOR**

Its bytes are in the track's buffer, good until the track's next read or
seek.

## SeekContainer

The track moved to the key packet at or before `time`, in microseconds: 0, or MERR_*.

**SYNOPSIS**

```zig
i32 SeekContainer(*mcontainer.MediaContainerFile file, u32 track, i64 time)
```

**BEHAVIOR**

The file can seek; `track` is one it has.

## WriteContainerPacket

A packet of track `track` written, or held to be written with the others of its fragment or cluster: 0, or MERR_*.

**SYNOPSIS**

```zig
i32 WriteContainerPacket(*mcontainer.MediaContainerWriter writer, u32 track, *const media.MediaPacket packet)
```

**BEHAVIOR**

The packet's bytes are the caller's again when it returns.
