// SPDX-License-Identifier: MIT
//! WriteObu: a payload made an AV1 OBU - its header, its extension where
//! asked for, and its size.

const sdk = @import("sdk");
const vp = sdk.videoparse;
const VideoParseBase = @import("../videoparse_base.zig").VideoParseBase;

/// Makes an AV1 OBU of a payload, and writes it into a byte buffer.
///
/// SYNOPSIS:
/// ```zig
/// fn WriteObu(base: *VideoParseBase, out: *vp.VideoBits, obu_type: u32, temporal_id: u32, spatial_id: u32,
///     payload: ?[*]const u8, bytes: u32, flags: u32) i32
/// ```
///
/// SINCE: 1.5. LVO -84.
///
/// INPUTS:
/// - `out`: the buffer, `bit_pos` on a byte: where the OBU goes.
/// - `obu_type`: OBU_SEQUENCE_HEADER, OBU_FRAME and the other OBU_*.
/// - `temporal_id`, `spatial_id`: the layer, 0 to 7 and 0 to 3; written
///   only with VPOBU_EXTENSION.
/// - `payload`, `bytes`: what the OBU holds - a sequence header as
///   `WriteAv1Sequence` writes it, a frame header with its trailing bits,
///   a frame's header and tile group. It may not overlap `out`'s buffer;
///   it may be null where `bytes` is 0.
/// - `flags`: VPOBU_EXTENSION for an OBU with obu_extension_header( ).
///
/// RESULT:
/// VPERR_OK, `out.bit_pos` past the OBU. VPERR_CORRUPT for a type past
/// 15, a layer past its bits, an unknown flag, a buffer not on a byte, a
/// payload that overlaps it; VPERR_OVERFLOW when the buffer is too
/// small, and `out.overflow` set. On any of them `out` is as it was.
///
/// BEHAVIOR:
/// open_bitstream_unit( ) (5.3.1): obu_header( ) with
/// obu_has_size_field set - and obu_extension_header( ) where asked
/// for -, obu_size in leb128( ) of the fewest bytes, then the payload as
/// it is.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated. The payload and the buffer stay the caller's.
///
/// NOTES:
/// The OBU is at most `bytes + 7` bytes long.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `WriteAv1Sequence`, `WriteAv1Frame`, `WriteVideoDelimiter`
///
/// EXAMPLES:
/// ```zig
/// _ = vpb.WriteObu(&out, vp.av1.OBU_SEQUENCE_HEADER, 0, 0, &payload, bits.bit_pos / 8, 0);
/// ```
pub fn WriteObu(_: *VideoParseBase, out: *vp.VideoBits, obu_type: u32, temporal_id: u32, spatial_id: u32, payload: ?[*]const u8, bytes: u32, flags: u32) i32 {
    if (obu_type > 15 or flags & ~vp.VPOBU_EXTENSION != 0) return vp.VPERR_CORRUPT;
    const extension = flags & vp.VPOBU_EXTENSION != 0;
    if (extension and (temporal_id > 7 or spatial_id > 3)) return vp.VPERR_CORRUPT;
    if (out.bit_pos & 7 != 0) return vp.VPERR_CORRUPT;
    if (bytes != 0 and payload == null) return vp.VPERR_CORRUPT;
    var size: [5]u8 = undefined;
    var size_len: u32 = 0;
    var rest = bytes;
    while (true) {
        size[size_len] = @truncate(rest & 0x7F);
        rest >>= 7;
        if (rest == 0) {
            size_len += 1;
            break;
        }
        size[size_len] |= 0x80;
        size_len += 1;
    }
    const head: u32 = if (extension) 2 else 1;
    const total: u64 = @as(u64, head) + size_len + bytes;
    const at: u64 = out.bit_pos >> 3;
    const buffer = out.buffer orelse {
        out.overflow = true;
        return vp.VPERR_OVERFLOW;
    };
    if (bytes != 0) {
        const first = @intFromPtr(payload.?);
        const out_first = @intFromPtr(buffer);
        if (first < out_first + out.size and out_first < first + bytes) return vp.VPERR_CORRUPT;
    }
    if (at + total > out.size or (at + total) * 8 > 0xFFFF_FFFF) {
        out.overflow = true;
        return vp.VPERR_OVERFLOW;
    }
    var pos: u32 = @intCast(at);
    buffer[pos] = @intCast(obu_type << 3 | @as(u32, if (extension) 4 else 0) | 2);
    pos += 1;
    if (extension) {
        buffer[pos] = @intCast(temporal_id << 5 | spatial_id << 3);
        pos += 1;
    }
    for (size[0..size_len]) |byte| {
        buffer[pos] = byte;
        pos += 1;
    }
    if (bytes != 0) {
        for (payload.?[0..bytes]) |byte| {
            buffer[pos] = byte;
            pos += 1;
        }
    }
    out.bit_pos = pos * 8;
    return vp.VPERR_OK;
}
