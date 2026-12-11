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
//! length before it, as `flags` says (VPNAL_*). A parameter set's RBSP
//! is made in the caller's memory too, so that nothing here takes room
//! on the stack: a picture's buffer, or the scratch `config` is given.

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
pub const most_set_bytes = 512;

/// The three parameter sets as units in Annex B at most: each RBSP's
/// emulation prevention, its start code and its header.
pub const most_sets_bytes = 3 * (most_set_bytes * 3 / 2 + 8);

/// The scratch `config` takes: a set's RBSP, and the three as units.
pub const config_scratch = most_set_bytes + most_sets_bytes;

/// The video, sequence and picture parameter sets as NAL units into
/// `out`, each preceded as `flags` says; each set's RBSP made in
/// `scratch`, `most_set_bytes` of it, which may not overlap `out`.
pub fn parameterSets(vpb: *VideoParseBase, enc: *const Encoder, scratch: []u8, out: *vp.VideoBits, flags: u32) Error!void {
    if (scratch.len < most_set_bytes) return error.NoRoom;
    const kinds = [3]u32{ hevc.HEVC_NAL_VPS, hevc.HEVC_NAL_SPS, hevc.HEVC_NAL_PPS };
    for (kinds) |kind| {
        var bits: vp.VideoBits = .{ .buffer = scratch.ptr, .size = most_set_bytes };
        const result = switch (kind) {
            hevc.HEVC_NAL_VPS => vpb.WriteHevcVps(&bits, &enc.vps),
            hevc.HEVC_NAL_SPS => vpb.WriteHevcSps(&bits, &enc.sps),
            else => vpb.WriteHevcPps(&bits, &enc.pps),
        };
        if (result != vp.VPERR_OK) return error.Header;
        if (vpb.WriteNalUnit(out, vp.VPCODEC_HEVC, kind, 0, scratch.ptr, bits.bit_pos / 8, flags) != vp.VPERR_OK) return error.Header;
    }
}

/// The picture `enc` took last (`Encoder.begin`) coded and made a NAL
/// unit into `out`; an IDR picture's parameter sets before it when
/// `sets`, made in `rbsp` first. `rbsp` is room for the slice segment,
/// `Encoder.mostBytes` of it.
pub fn picture(vpb: *VideoParseBase, enc: *Encoder, rbsp: []u8, out: *vp.VideoBits, flags: u32, sets: bool) Error!encoder.Coded {
    const plan = enc.plan orelse return error.NoPicture;
    if (sets and plan.kind == .idr) try parameterSets(vpb, enc, rbsp, out, flags);
    var bits: vp.VideoBits = .{ .buffer = rbsp.ptr, .size = @intCast(rbsp.len) };
    if (vpb.WriteHevcSlice(&bits, &enc.slice, &enc.sps, &enc.pps, null) != vp.VPERR_OK) return error.Header;
    const kind: u32 = enc.slice.nal_type;
    const coded = try enc.encode(rbsp, bits.bit_pos);
    if (vpb.WriteNalUnit(out, vp.VPCODEC_HEVC, kind, 0, rbsp.ptr, @intCast(coded.bytes), flags) != vp.VPERR_OK) return error.Header;
    return coded;
}

/// The hvcC record of `enc`'s parameter sets into `out`, which takes
/// `most_sets_bytes` and some 30 bytes more at most; made through
/// `scratch`, `config_scratch` of it, which may not overlap `out`.
pub fn config(vpb: *VideoParseBase, enc: *const Encoder, scratch: []u8, out: *vp.VideoBits) Error!void {
    if (scratch.len < config_scratch) return error.NoRoom;
    const units: []u8 = scratch[most_set_bytes..config_scratch];
    var sets: vp.VideoBits = .{ .buffer = units.ptr, .size = @intCast(units.len) };
    try parameterSets(vpb, enc, scratch[0..most_set_bytes], &sets, vp.VPNAL_START_CODE);
    if (vpb.WriteVideoConfig(out, vp.VPCODEC_HEVC, units.ptr, sets.bit_pos / 8) != vp.VPERR_OK) return error.Header;
}
