// SPDX-License-Identifier: MIT
//! The encoder's stream: its parameter sets and each picture's slice
//! segment made NAL units, and the hvcC record of the parameter sets,
//! all written by videoparse.library - WriteHevcVps, WriteHevcSps,
//! WriteHevcPps and WriteHevcSlice for the RBSPs' headers, WriteNalUnit
//! for the units, WriteVideoConfig for the record. The library is the
//! caller's, opened and handed in.
//!
//! A picture's slice segment header is written into a buffer of the
//! encoder's `mostBytes`, the encoder writes the slice data behind it,
//! and the whole RBSP becomes a NAL unit - with a start code or its
//! length before it, as `flags` says (VPNAL_*).

const sdk = @import("sdk");
const vp = sdk.videoparse;
const hevc = vp.hevc;
const VideoParseBase = sdk.interface.videoparse.VideoParseBase;
const encoder = @import("encoder.zig");
const Encoder = encoder.Encoder;

pub const Error = encoder.Error || error{
    /// videoparse.library refused a header, or the output did not fit.
    Header,
};

/// The bytes a parameter set's RBSP takes at most here.
const most_set_bytes = 512;

/// The video, sequence and picture parameter sets as NAL units into
/// `out`, each preceded as `flags` says.
pub fn parameterSets(vpb: *VideoParseBase, enc: *const Encoder, out: *vp.VideoBits, flags: u32) Error!void {
    var rbsp: [most_set_bytes]u8 = undefined;
    const kinds = [3]u32{ hevc.HEVC_NAL_VPS, hevc.HEVC_NAL_SPS, hevc.HEVC_NAL_PPS };
    for (kinds) |kind| {
        var bits: vp.VideoBits = .{ .buffer = &rbsp, .size = rbsp.len };
        const result = switch (kind) {
            hevc.HEVC_NAL_VPS => vpb.WriteHevcVps(&bits, &enc.vps),
            hevc.HEVC_NAL_SPS => vpb.WriteHevcSps(&bits, &enc.sps),
            else => vpb.WriteHevcPps(&bits, &enc.pps),
        };
        if (result != vp.VPERR_OK) return error.Header;
        if (vpb.WriteNalUnit(out, vp.VPCODEC_HEVC, kind, 0, &rbsp, bits.bit_pos / 8, flags) != vp.VPERR_OK) return error.Header;
    }
}

/// The picture `enc` took last (`Encoder.begin`) coded and made a NAL
/// unit into `out`; an IDR picture's parameter sets before it when
/// `sets`. `rbsp` is room for the slice segment, `Encoder.mostBytes` of
/// it.
pub fn picture(vpb: *VideoParseBase, enc: *Encoder, rbsp: []u8, out: *vp.VideoBits, flags: u32, sets: bool) Error!encoder.Coded {
    const plan = enc.plan orelse return error.NoPicture;
    if (sets and plan.kind == .idr) try parameterSets(vpb, enc, out, flags);
    var bits: vp.VideoBits = .{ .buffer = rbsp.ptr, .size = @intCast(rbsp.len) };
    if (vpb.WriteHevcSlice(&bits, &enc.slice, &enc.sps, &enc.pps, null) != vp.VPERR_OK) return error.Header;
    const kind: u32 = enc.slice.nal_type;
    const coded = try enc.encode(rbsp, bits.bit_pos);
    if (vpb.WriteNalUnit(out, vp.VPCODEC_HEVC, kind, 0, rbsp.ptr, @intCast(coded.bytes), flags) != vp.VPERR_OK) return error.Header;
    return coded;
}

/// The hvcC record of `enc`'s parameter sets into `out`.
pub fn config(vpb: *VideoParseBase, enc: *const Encoder, out: *vp.VideoBits) Error!void {
    var units: [3 * (most_set_bytes * 3 / 2 + 8)]u8 = undefined;
    var sets: vp.VideoBits = .{ .buffer = &units, .size = units.len };
    try parameterSets(vpb, enc, &sets, vp.VPNAL_START_CODE);
    if (vpb.WriteVideoConfig(out, vp.VPCODEC_HEVC, &units, sets.bit_pos / 8) != vp.VPERR_OK) return error.Header;
}
