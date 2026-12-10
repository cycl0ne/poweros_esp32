// SPDX-License-Identifier: MIT
//! FormatInteger: a whole number of 64 bits written as text in a radix
//! from 2 to 36.

const sdk = @import("sdk");
const numeral = sdk.numeral;
const NumeralBase = @import("../numeral_base.zig").NumeralBase;
const _radix = @import("../radix/_radix.zig");
const _output = @import("_output.zig");
const Output = _output.Output;

/// Writes a whole number of 64 bits, signed or not, as its digits.
///
/// SYNOPSIS:
/// ```zig
/// fn FormatInteger(base: *NumeralBase, value: u64, radix: u32, flags: u32, into: ?[*]u8, size: usize) usize
/// ```
///
/// SINCE: 1.1. LVO -28.
///
/// INPUTS:
/// - `value`: the number; with `NUMERALIF_SIGNED` its bits are read as
///   an `i64` - a signed number is handed over as `@bitCast` of it.
/// - `radix`: 2 to 36.
/// - `flags`: `NUMERALIF_SIGNED`, or 0 for an unsigned number.
/// - `into`: where the text goes; null to ask only its length.
/// - `size`: the room at `into` in bytes, the NUL included.
///
/// RESULT:
/// The length in bytes the whole text takes, the NUL not counted - 1 at
/// the least. It fitted where that is below `size`. 0 for a radix past
/// 2 to 36, `into` then holding an empty text.
///
/// BEHAVIOR:
/// The text is a `-` for a signed number below zero, then the number's
/// digits from the highest, `0`-`9` and then `a`-`z` from 10, with no
/// leading zeros: `0` for zero, `-9223372036854775808` for the smallest
/// signed number. As much as fits in `size - 1` bytes is written into
/// `into`, and a NUL after it.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes - it allocates nothing.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Everything is the caller's; nothing is kept.
///
/// NOTES:
/// The longest text is 64 binary digits and a sign, 66 bytes with the
/// NUL; every number in radix 10 fits 20 bytes, 21 with the NUL. It
/// takes up to 300 bytes of the caller's stack: 180 on the ESP32-P4, 300
/// on the ESP32-S3, its 64-bit division included. A number is cut into
/// pieces that fit 32 bits by at most two 64-bit divisions, so the
/// 32-bit chips do the rest in their own arithmetic.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `FormatDouble`
///
/// EXAMPLES:
/// ```zig
/// var text: [24]u8 = undefined;
/// _ = nb.FormatInteger(@bitCast(@as(i64, -42)), 10, numeral.NUMERALIF_SIGNED, &text, text.len);
/// // "-42"
/// _ = nb.FormatInteger(0xDEADBEEF, 16, 0, &text, text.len);
/// // "deadbeef"
/// _ = nb.FormatInteger(35, 36, 0, &text, text.len);
/// // "z"
/// ```
pub fn FormatInteger(_: *NumeralBase, value: u64, radix: u32, flags: u32, into: ?[*]u8, size: usize) usize {
    var out: Output = .{ .into = into, .size = size };
    if (radix >= 2 and radix <= _radix.max_radix) {
        const negative = flags & numeral.NUMERALIF_SIGNED != 0 and @as(i64, @bitCast(value)) < 0;
        if (negative) out.putByte('-');
        _output.putWhole(&out, if (negative) 0 -% value else value, radix);
    }
    return out.finish();
}
