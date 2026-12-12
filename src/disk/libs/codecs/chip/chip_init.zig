// SPDX-License-Identifier: MIT
//! chip.vcodec's ROM tag: a library's, with what it decodes - H.264,
//! H.265, VP9 and AV1, on the chip - and encodes - H.264, H.265 and AV1 -
//! read from its file by videocodec.library without loading it; and the
//! calls of its jump table, the decoder's (_chip.zig) and the encoder's
//! (_encode.zig).

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const vc = sdk.videocodec;
const vcodec = sdk.vcodec;
const module = @import("../module.zig");
const decoding = @import("_chip.zig");
const encoding = @import("_encode.zig");

pub const LIBRARY_NAME = "chip.vcodec";
pub const LIBRARY_VERSION = 1;
pub const LIBRARY_REVISION = 13;
const BUILD_DATE = "12.12.2026";
pub const LIBRARY_VERSION_STRING =
    "\x00$VER: " ++ LIBRARY_NAME ++ " " ++
    std.fmt.comptimePrint("{d}.{d}", .{ LIBRARY_VERSION, LIBRARY_REVISION }) ++
    " (" ++ BUILD_DATE ++ ")\r\n";

/// The calls of the jump table: the decoder's, and the encoder's.
const calls = struct {
    pub const GetVCodecInfo = decoding.GetVCodecInfo;
    pub const OpenVCodec = decoding.OpenVCodec;
    pub const CloseVCodec = decoding.CloseVCodec;
    pub const SendVCodecPacket = decoding.SendVCodecPacket;
    pub const ReceiveVCodecFrame = decoding.ReceiveVCodecFrame;
    pub const ReleaseVCodecFrame = decoding.ReleaseVCodecFrame;
    pub const FlushVCodec = decoding.FlushVCodec;
    pub const OpenVEncoder = encoding.OpenVEncoder;
    pub const CloseVEncoder = encoding.CloseVEncoder;
    pub const GetVEncoderInfo = encoding.GetVEncoderInfo;
    pub const SendVEncoderFrame = encoding.SendVEncoderFrame;
    pub const ReceiveVEncoderPacket = encoding.ReceiveVEncoderPacket;
    pub const SendVEncoderPicture = encoding.SendVEncoderPicture;
};

pub const Module = module.Module(LIBRARY_REVISION, calls);

/// AUTOINIT: on the disk in LIBS:codecs/, made when videocodec.library
/// opens it - ramlib loads the file and hands this tag to InitResident. In
/// `.resident`, which program.ld KEEPs.
pub export const chip_vcodec_tag: vcodec.ResidentVCodec linksection(".resident") = .{
    .resident = .{
        .match_tag = @ptrCast(&chip_vcodec_tag),
        .flags = exec.RTF_AUTOINIT,
        .version = LIBRARY_VERSION,
        .type = .library,
        .pri = 0,
        .name = LIBRARY_NAME,
        .id_string = LIBRARY_VERSION_STRING[1..], // past the NUL: a C string
        .init = &Module.init_table,
    },
    .codecs = vcodec.codecBit(vc.VCODEC_H264) | vcodec.codecBit(vc.VCODEC_H265) | vcodec.codecBit(vc.VCODEC_VP9) | vcodec.codecBit(vc.VCODEC_AV1),
    .kind = vcodec.VCMOD_CHIP,
    // What the tag says is what a chip may encode: whether this machine's
    // does is the open's to say (VCERR_NOCODEC where it does not).
    .encodes = vcodec.codecBit(vc.VCODEC_H264) | vcodec.codecBit(vc.VCODEC_H265) | vcodec.codecBit(vc.VCODEC_AV1),
};
