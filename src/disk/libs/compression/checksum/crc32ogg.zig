// SPDX-License-Identifier: MIT
//! Crc32Ogg: the CRC-32 an Ogg page carries, carried on over more bytes.

const CompressionBase = @import("../compression_base.zig").CompressionBase;
const _checksum = @import("_checksum.zig");

/// Carries the CRC-32 an Ogg page carries on over more bytes.
///
/// SYNOPSIS:
/// ```zig
/// fn Crc32Ogg(cb: *CompressionBase, crc: u32, data: ?*const anyopaque, length: u32) u32
/// ```
///
/// SINCE: 1.3. LVO -64.
///
/// INPUTS:
/// - `crc`: the CRC of the bytes before, 0 for none.
/// - `data`, `length`: the bytes; null with 0 for none.
///
/// RESULT:
/// The CRC of the bytes before and these: the polynomial 0x04C11DB7,
/// each byte taken from its most significant bit, begun at 0 and
/// handed back as it stands, nothing inverted at either end.
///
/// BEHAVIOR:
/// The result may be handed in again for the bytes after:
/// `Crc32Ogg(Crc32Ogg(0, a), b)` is `Crc32Ogg(0, a ++ b)`. An Ogg page's
/// CRC is that of the whole page with its own four bytes (22 to 25)
/// taken as zeros: the bytes before them, four zero bytes, and the
/// bytes after. It goes through a table, a byte a step, on every chip.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: may be called from an interrupt.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing is kept.
///
/// NOTES:
/// It is not Crc32's CRC: that one is gzip's and zlib's, its bits
/// taken the other way round and inverted at both ends. The CRC of
/// "123456789" is 0x89A1897F here, 0xCBF43926 by Crc32.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `Crc32`
///
/// EXAMPLES:
/// ```zig
/// // A page's CRC, its own field taken as zeros.
/// const zeros = [4]u8{ 0, 0, 0, 0 };
/// var crc = cb.Crc32Ogg(0, page.ptr, 22);
/// crc = cb.Crc32Ogg(crc, &zeros, 4);
/// crc = cb.Crc32Ogg(crc, page.ptr + 26, @intCast(page.len - 26));
/// ```
pub fn Crc32Ogg(_: *CompressionBase, crc: u32, data: ?*const anyopaque, length: u32) u32 {
    const bytes: [*]const u8 = @ptrCast(data orelse return crc);
    return _checksum.crc32Ogg(crc, bytes[0..length]);
}
