// SPDX-License-Identifier: MPL-2.0
//! GetCharStrings: the strings a property of strings has.

const sdk = @import("sdk");
const unicode = sdk.unicode;
const unicode_base = @import("../unicode_base.zig");
const UnicodeBase = unicode_base.UnicodeBase;
const sets = @import("_sets.zig");

/// The strings of two characters or more a property of strings has.
///
/// SYNOPSIS:
/// ```zig
/// fn GetCharStrings(ub: *UnicodeBase, name: [*:0]const u8, flags: u32, into: ?[*]u8, size: u32) u32
/// ```
///
/// SINCE: 1.2. LVO -108.
///
/// INPUTS:
/// - `name`: the property: `Basic_Emoji`, `Emoji_Keycap_Sequence`,
///   `RGI_Emoji_Modifier_Sequence`, `RGI_Emoji_Flag_Sequence`,
///   `RGI_Emoji_Tag_Sequence`, `RGI_Emoji_ZWJ_Sequence`, or
///   `RGI_Emoji`, all six.
/// - `flags`: `CHARSET_LOOSE` to compare the name as Unicode's loose
///   matching does; 0 to take it as it is written.
/// - `into`: where the strings go; null to measure them.
/// - `size`: the bytes `into` holds.
///
/// RESULT:
/// The bytes the strings take: each in UTF-8 ended by a NUL, one after
/// another, and a NUL more after the last. They are written when `size`
/// is that many or more, and nothing is when it is fewer.
/// `CHARSET_UNKNOWN` for a name that is no property of strings,
/// `CHARSET_ABSENT` where the ROM has no sets.
///
/// BEHAVIOR:
/// The strings are emoji-sequences.txt's and emoji-zwj-sequences.txt's,
/// in their order. A member of one character is no string here:
/// `GetCharSet` answers those of the same property.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes - it reads constant tables and writes `into` only.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated; `into` is the caller's.
///
/// NOTES:
/// `RGI_Emoji` takes some 43 KB. The sets are in the ROM of the 64-bit
/// machines only.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `GetCharSet`
///
/// EXAMPLES:
/// ```zig
/// const size = ub.GetCharStrings("RGI_Emoji_Flag_Sequence", 0, null, 0);
/// if (size >= sdk.unicode.CHARSET_NOMEMORY) return error.NoStrings;
/// const strings: [*]u8 = @ptrCast(sys.AllocVec(size, sdk.exec.MEMF_ANY) orelse return error.NoMemory);
/// _ = ub.GetCharStrings("RGI_Emoji_Flag_Sequence", 0, strings, size);
/// ```
pub fn GetCharStrings(_: *UnicodeBase, name: [*:0]const u8, flags: u32, into: ?[*]u8, size: u32) u32 {
    if (!unicode_base.property_tables) return unicode.CHARSET_ABSENT;
    const found = sets.find(name, flags & unicode.CHARSET_LOOSE != 0, &.{.strings}) orelse return unicode.CHARSET_UNKNOWN;
    const first: u8, const last: u8 = if (found.number == sets.rgi_emoji) .{ 0, sets.rgi_emoji - 1 } else .{ found.number, found.number };
    var needed: usize = 1;
    for (first..@as(usize, last) + 1) |number| needed += sets.strings(@intCast(number)).len;
    const buffer = into orelse return @intCast(needed);
    if (size < needed) return @intCast(needed);
    var at: usize = 0;
    for (first..@as(usize, last) + 1) |number| {
        const text = sets.strings(@intCast(number));
        @memcpy(buffer[at..][0..text.len], text);
        at += text.len;
    }
    buffer[at] = 0;
    return @intCast(needed);
}
