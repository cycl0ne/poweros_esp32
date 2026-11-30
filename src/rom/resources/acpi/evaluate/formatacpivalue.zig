// SPDX-License-Identifier: MPL-2.0
//! FormatAcpiValue: a value as text - what EvaluateAcpi answered, an
//! element of it, or one a program made - written the same way by every
//! program that shows one, in no language's words.

const sdk = @import("sdk");
const acpi = sdk.resources.acpi;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const _namespace = @import("../namespace/_namespace.zig");
const Node = _namespace.Node;
const object = @import("../object/_object.zig");

/// How deep packages inside a package are written: one deeper is "...".
const depth_most = 8;

/// A value as text.
///
/// SYNOPSIS:
/// ```zig
/// fn FormatAcpiValue(ab: *AcpiBase, value: ?*const acpi.AcpiValue, flags: u32, buffer: [*]u8, size: u32) u32
/// ```
///
/// SINCE: 1.17. LVO -72.
///
/// INPUTS:
/// - `value` - what EvaluateAcpi answered, a value inside it, or one the
///   caller made; null writes no text.
/// - `flags` - ACPI_FORMATF_*: an integer in hexadecimal, in decimal or
///   in both, a string in quotes, an integer read as an identity.
/// - `buffer` - where the text goes.
/// - `size` - how many bytes `buffer` has, the NUL among them; 0 writes
///   nothing.
///
/// RESULT:
/// The length of the text written, without its NUL.
///
/// BEHAVIOR:
/// - An integer in hexadecimal, "0x1F"; in decimal, "31", where `flags`
///   has ACPI_FORMATF_DECIMAL and not ACPI_FORMATF_HEX; in both, "0x1F
///   (31)", where it has both. With ACPI_FORMATF_IDENTITY an integer
///   that is a compressed EISA identity, as `_HID` and `_CID` give one,
///   is the seven characters it stands for instead: "PNP0A08".
/// - A string as it is, in double quotes where `flags` has
///   ACPI_FORMATF_QUOTED.
/// - A buffer's bytes in hexadecimal, two digits each, a space between
///   them: "8A 2B 00".
/// - A package's values, each written as above, a space between them -
///   the identities a `_CID` lists, "PNP0A08 PNP0A03"; a package inside
///   it in braces, "{0x1 0x2}", one eight deep as "{...}"; a value nothing
///   was put in as "-", so that each keeps its place.
/// - A name a value refers to, or one that holds no data - a device, a
///   method -, by its path: "\_SB.LNKA".
/// - A value that is none, given on its own: no text.
///
/// A byte of a string that is no printable character is written as "?",
/// so that the text is plain ASCII whatever the firmware put in it. A
/// text longer than `buffer` is cut, and still ends with its NUL.
///
/// CONTEXT:
/// - Waits: for the namespace, for the path of a name, while a method
///   changes it.
/// - Interrupts: no.
/// - Locks: takes the namespace, shared with other readers, for each
///   path.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// `value` and `buffer` are the caller's; nothing is kept.
///
/// NOTES:
/// The text is the same in every language: numbers, the firmware's own
/// strings and names. What a value is - "a package of 3", "a device" -
/// is the caller's to say, in its own words.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `EvaluateAcpi`, `GetAcpiPath`
///
/// EXAMPLES:
/// ```zig
/// var text: [64]u8 = undefined;
/// if (ab.EvaluateAcpi(device, "_HID", null, 0, null)) |identity| {
///     defer ab.FreeAcpiValue(identity);
///     _ = ab.FormatAcpiValue(identity, acpi.ACPI_FORMATF_IDENTITY, &text, text.len);
/// }
/// ```
pub fn FormatAcpiValue(ab: *AcpiBase, value: ?*const acpi.AcpiValue, flags: u32, buffer: [*]u8, size: u32) u32 {
    if (size == 0) return 0;
    var out: Out = .{ .room = buffer[0 .. size - 1] };
    if (value) |given| write(ab, &out, given, flags, 0);
    buffer[out.used] = 0;
    return @intCast(out.used);
}

fn write(ab: *AcpiBase, out: *Out, value: *const acpi.AcpiValue, flags: u32, depth: u32) void {
    switch (value.kind) {
        acpi.ACPI_VALUE_INTEGER => integer(out, value.integer, flags),
        acpi.ACPI_VALUE_STRING => {
            const quoted = flags & acpi.ACPI_FORMATF_QUOTED != 0;
            if (quoted) out.char('"');
            for (value.to.text[0..value.count]) |char| {
                if (out.full()) return;
                out.char(if (char >= 0x20 and char < 0x7F) char else '?');
            }
            if (quoted) out.char('"');
        },
        acpi.ACPI_VALUE_BUFFER => for (value.to.bytes[0..value.count], 0..) |byte, index| {
            if (out.full()) return;
            if (index > 0) out.char(' ');
            out.char(digits[byte >> 4]);
            out.char(digits[byte & 0x0F]);
        },
        acpi.ACPI_VALUE_PACKAGE => {
            if (depth > 0) out.char('{');
            if (depth == depth_most) {
                out.put("...");
            } else {
                for (value.to.elements[0..value.count], 0..) |*element, index| {
                    if (out.full()) return;
                    if (index > 0) out.char(' ');
                    if (element.kind == acpi.ACPI_VALUE_NONE) {
                        out.char('-');
                    } else {
                        write(ab, out, element, flags, depth + 1);
                    }
                }
            }
            if (depth > 0) out.char('}');
        },
        acpi.ACPI_VALUE_REFERENCE, acpi.ACPI_VALUE_OTHER => {
            const node: *const Node = @ptrCast(@alignCast(value.to.node));
            ab.machine.lock(ab, true);
            defer ab.machine.unlock(ab);
            // The path's NUL goes where the text's own will.
            out.used += _namespace.pathOf(node, out.room.ptr[out.used .. out.room.len + 1]);
        },
        else => {},
    }
}

/// An integer as `flags` asks: an identity's seven characters, or its
/// hexadecimal, its decimal, or both.
fn integer(out: *Out, value: u64, flags: u32) void {
    if (flags & acpi.ACPI_FORMATF_IDENTITY != 0) {
        var text: [8]u8 = undefined;
        if (object.eisaText(value, &text)) return out.put(text[0..7]);
    }
    const decimal = flags & acpi.ACPI_FORMATF_DECIMAL != 0;
    const hex = flags & acpi.ACPI_FORMATF_HEX != 0 or !decimal;
    if (hex) {
        out.put("0x");
        out.number(value, 16);
    }
    if (hex and decimal) out.put(" (");
    if (decimal) out.number(value, 10);
    if (hex and decimal) out.char(')');
}

/// Hexadecimal digits in capitals, as RawDoFmt writes them: a value
/// reads the same as the numbers a program writes around it.
const digits = "0123456789ABCDEF";

/// The text written so far into the room the buffer has before its NUL.
const Out = struct {
    room: []u8,
    used: usize = 0,

    fn full(out: *const Out) bool {
        return out.used == out.room.len;
    }

    fn char(out: *Out, byte: u8) void {
        if (out.full()) return;
        out.room[out.used] = byte;
        out.used += 1;
    }

    fn put(out: *Out, text: []const u8) void {
        for (text) |byte| out.char(byte);
    }

    /// `value` in `base`, without leading zeros: "0" for none.
    fn number(out: *Out, value: u64, base: u64) void {
        var text: [20]u8 = undefined;
        var at: usize = text.len;
        var rest = value;
        while (true) {
            at -= 1;
            text[at] = digits[@intCast(rest % base)];
            rest /= base;
            if (rest == 0) break;
        }
        out.put(text[at..]);
    }
};
