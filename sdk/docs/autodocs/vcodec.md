# vcodec

A codec module's functions (SINCE videocodec 1.4): what
videocodec.library calls a decoder of pictures in LIBS:codecs/ with,
after a module's tag in its file said it decodes the track's codec -
and, SINCE videocodec 1.15, an encoder, after its tag said it encodes
a film's codec. Every module has them (sdk/libs/videocodec/vcodec.zig);
the base is the module's, opened with OpenLibrary("codecs/<file>").
One task calls a decoder or an encoder at a time - the one that
decodes the film's pictures, or writes them.

Generated from the source by `./zig build autodoc`.

## Index

- [CloseVCodec](#closevcodec) - The decoder closed, its memory freed - and the frames it still has lent, which may not be shown after.
- [CloseVEncoder](#closevencoder) - The encoder closed, its memory freed with the packet it still had lent, and what it held back forgotten.
- [FlushVCodec](#flushvcodec) - Everything sent and not yet handed out forgotten, for a seek: the next packet is a key packet, and the frames lent stay lent.
- [GetVCodecInfo](#getvcodecinfo) - What the decoder read from the stream, into `info`: 0, or VCERR_NEED_DATA while it has read nothing to say it from.
- [GetVEncoderInfo](#getvencoderinfo) - What the stream the encoder makes says of itself, into `info` - the record a container keeps for the track among it: 0, or VCERR_NEED_DATA while it cannot say it before a frame is in.
- [OpenVCodec](#openvcodec) - A decoder for a track, or null and why in `err`: VCERR_NOCODEC when this module cannot decode it here - the board has not its chip, or the codec is not one of its own - VCERR_BUSY when its chip runs no more, VCERR_UNSUPPORTED, VCERR_CORRUPT for a setup it cannot read, VCERR_NOMEMORY.
- [OpenVEncoder](#openvencoder) - An encoder for a film of `params` (SINCE videocodec 1.15), or null and why in `err`: VCERR_NOCODEC when this module does not encode the codec here - it encodes nothing, the board has not its chip - VCERR_BUSY when its chip runs no more, VCERR_UNSUPPORTED for a size, a rate or a setting it does not take, VCERR_NOMEMORY.
- [ReceiveVCodecFrame](#receivevcodecframe) - The next frame in the order frames are shown, into `frame`: 0; VCERR_NEED_DATA when the decoder wants a packet first; VCERR_END after the last frame, once the end was sent; VCERR_UNSUPPORTED for a stream it turns out it cannot decode - before its first frame, the next module is given the track; VCERR_CORRUPT for a picture it stopped on, which it is called again after; VCERR_BUSY with `held` frames lent; VCERR_NOMEMORY.
- [ReceiveVEncoderPacket](#receivevencoderpacket) - The next packet in the order packets are decoded, into `packet`: 0; VCERR_NEED_DATA when the encoder wants a frame first; VCERR_END after the last, once the end was sent.
- [ReleaseVCodecFrame](#releasevcodecframe) - A frame the decoder lent given back, as ReceiveVCodecFrame filled it in; frames come back in any order.
- [SendVCodecPacket](#sendvcodecpacket) - A packet of the track in, or its end (VCPKT_END): 0, or VCERR_FULL when it has no room for it yet - a frame is to be taken (ReceiveVCodecFrame) and the packet sent again - or VCERR_NOMEMORY, VCERR_CORRUPT.
- [SendVEncoderFrame](#sendvencoderframe) - A frame in - NV12 or I420 in 8 bits, the encoder's size, `time` when it is shown, in microseconds, rising - or the end of the film (null), after which the frames held back come out: 0; VCERR_FULL while a packet waits to be taken (ReceiveVEncoderPacket), and the frame is to be sent again; VCERR_UNSUPPORTED for a frame of another size, layout or depth; VCERR_NOMEMORY; VCERR_END after the end.
- [SendVEncoderPicture](#sendvencoderpicture) - A picture in as a surface (SINCE videocodec 1.21), of the pixel format VEncParams said with VENCF_PICTURES and the encoder's size, `time` when it is shown, in microseconds, rising: 0; VCERR_UNSUPPORTED where the module does not take pictures so - VEncInfo.pictures 0: it was opened without VENCF_PICTURES or converts no pictures itself; or the surface is of another format or size -, its caller then converting the pictures and sending frames (SendVEncoderFrame); VCERR_FULL, VCERR_NOMEMORY and VCERR_END as SendVEncoderFrame.

## CloseVCodec

The decoder closed, its memory freed - and the frames it still has lent, which may not be shown after.

**SYNOPSIS**

```zig
void CloseVCodec(?*vcodec.VCodecDecoder decoder)
```

## CloseVEncoder

The encoder closed, its memory freed with the packet it still had lent, and what it held back forgotten.

**SYNOPSIS**

```zig
void CloseVEncoder(?*vcodec.VCodecEncoder encoder)
```

## FlushVCodec

Everything sent and not yet handed out forgotten, for a seek: the next packet is a key packet, and the frames lent stay lent.

**SYNOPSIS**

```zig
void FlushVCodec(*vcodec.VCodecDecoder decoder)
```

## GetVCodecInfo

What the decoder read from the stream, into `info`: 0, or VCERR_NEED_DATA while it has read nothing to say it from.

**SYNOPSIS**

```zig
i32 GetVCodecInfo(*vcodec.VCodecDecoder decoder, *vcodec.VCodecInfo info)
```

**BEHAVIOR**

The size is the pictures' as they are shown, cropped; the rate 0 / 0
when the stream does not say it. A task will do; it does not wait.

## GetVEncoderInfo

What the stream the encoder makes says of itself, into `info` - the record a container keeps for the track among it: 0, or VCERR_NEED_DATA while it cannot say it before a frame is in.

**SYNOPSIS**

```zig
i32 GetVEncoderInfo(*vcodec.VCodecEncoder encoder, *vcodec.VEncInfo info)
```

**BEHAVIOR**

A task will do; it does not wait.

## OpenVCodec

A decoder for a track, or null and why in `err`: VCERR_NOCODEC when this module cannot decode it here - the board has not its chip, or the codec is not one of its own - VCERR_BUSY when its chip runs no more, VCERR_UNSUPPORTED, VCERR_CORRUPT for a setup it cannot read, VCERR_NOMEMORY.

**SYNOPSIS**

```zig
?*vcodec.VCodecDecoder OpenVCodec(*const vcodec.VCodecParams params, ?*i32 err)
```

**BEHAVIOR**

`params` and what it points at are the caller's for the call alone. On a
process: a chip's decoder may load its firmware.

## OpenVEncoder

An encoder for a film of `params` (SINCE videocodec 1.15), or null and why in `err`: VCERR_NOCODEC when this module does not encode the codec here - it encodes nothing, the board has not its chip - VCERR_BUSY when its chip runs no more, VCERR_UNSUPPORTED for a size, a rate or a setting it does not take, VCERR_NOMEMORY.

**SYNOPSIS**

```zig
?*vcodec.VCodecEncoder OpenVEncoder(*const vcodec.VEncParams params, ?*i32 err)
```

**BEHAVIOR**

`params` is the caller's for the call alone. On a process: a chip's
encoder may load its firmware.

## ReceiveVCodecFrame

The next frame in the order frames are shown, into `frame`: 0; VCERR_NEED_DATA when the decoder wants a packet first; VCERR_END after the last frame, once the end was sent; VCERR_UNSUPPORTED for a stream it turns out it cannot decode - before its first frame, the next module is given the track; VCERR_CORRUPT for a picture it stopped on, which it is called again after; VCERR_BUSY with `held` frames lent; VCERR_NOMEMORY.

**SYNOPSIS**

```zig
i32 ReceiveVCodecFrame(*vcodec.VCodecDecoder decoder, *videocodec.VideoFrame frame)
```

**BEHAVIOR**

The frame's planes are the decoder's, lent until ReleaseVCodecFrame, its
`time` the packet's that made it, its `private` the decoder's.

## ReceiveVEncoderPacket

The next packet in the order packets are decoded, into `packet`: 0; VCERR_NEED_DATA when the encoder wants a frame first; VCERR_END after the last, once the end was sent.

**SYNOPSIS**

```zig
i32 ReceiveVEncoderPacket(*vcodec.VCodecEncoder encoder, *media.MediaPacket packet)
```

**BEHAVIOR**

Its bytes are the encoder's, lent until the next call on the encoder;
its `pts` and `dts` in microseconds from the frames' times, MPKT_KEY on
a picture a decoder can start at, `duration` a frame's at the rate;
`index` counts from 0.

## ReleaseVCodecFrame

A frame the decoder lent given back, as ReceiveVCodecFrame filled it in; frames come back in any order.

**SYNOPSIS**

```zig
void ReleaseVCodecFrame(*vcodec.VCodecDecoder decoder, *videocodec.VideoFrame frame)
```

## SendVCodecPacket

A packet of the track in, or its end (VCPKT_END): 0, or VCERR_FULL when it has no room for it yet - a frame is to be taken (ReceiveVCodecFrame) and the packet sent again - or VCERR_NOMEMORY, VCERR_CORRUPT.

**SYNOPSIS**

```zig
i32 SendVCodecPacket(*vcodec.VCodecDecoder decoder, *const vcodec.VCodecPacket packet)
```

**BEHAVIOR**

The bytes are the caller's for the call alone: the decoder copies what
it keeps. A packet marked VCPKT_DROP is due before what is shown, and
may be decoded only as far as later pictures need it.

## SendVEncoderFrame

A frame in - NV12 or I420 in 8 bits, the encoder's size, `time` when it is shown, in microseconds, rising - or the end of the film (null), after which the frames held back come out: 0; VCERR_FULL while a packet waits to be taken (ReceiveVEncoderPacket), and the frame is to be sent again; VCERR_UNSUPPORTED for a frame of another size, layout or depth; VCERR_NOMEMORY; VCERR_END after the end.

**SYNOPSIS**

```zig
i32 SendVEncoderFrame(*vcodec.VCodecEncoder encoder, ?*const videocodec.VideoFrame frame)
```

**BEHAVIOR**

The frame is the caller's for the call alone: the encoder copies what it
keeps.

## SendVEncoderPicture

A picture in as a surface (SINCE videocodec 1.21), of the pixel format VEncParams said with VENCF_PICTURES and the encoder's size, `time` when it is shown, in microseconds, rising: 0; VCERR_UNSUPPORTED where the module does not take pictures so - VEncInfo.pictures 0: it was opened without VENCF_PICTURES or converts no pictures itself; or the surface is of another format or size -, its caller then converting the pictures and sending frames (SendVEncoderFrame); VCERR_FULL, VCERR_NOMEMORY and VCERR_END as SendVEncoderFrame.

**SYNOPSIS**

```zig
i32 SendVEncoderPicture(*vcodec.VCodecEncoder encoder, *const rtg.Surface picture, i64 time)
```

**BEHAVIOR**

The module converts the picture to the stream's colours as the matrix
and range VEncParams and VEncInfo say. The surface is the caller's for
the call alone.
