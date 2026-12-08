// SPDX-License-Identifier: MPL-2.0
//! GetCharSet: the characters a property has, as ranges.

const sdk = @import("sdk");
const unicode = sdk.unicode;
const unicode_base = @import("../unicode_base.zig");
const UnicodeBase = unicode_base.UnicodeBase;
const sets = @import("_sets.zig");

/// The characters a property has, or that have a property's value, as
/// ranges.
///
/// SYNOPSIS:
/// ```zig
/// fn GetCharSet(ub: *UnicodeBase, name: [*:0]const u8, value: ?[*:0]const u8, flags: u32, into: ?[*][2]u32, capacity: u32) u32
/// ```
///
/// SINCE: 1.2. LVO -104.
///
/// INPUTS:
/// - `name`: with a `value`, the property: `General_Category` (`gc`),
///   `Script` (`sc`) or `Script_Extensions` (`scx`). Without one, a
///   general category or a group of them (`Lu`, `Uppercase_Letter`, `L`,
///   `LC`, `P`, ...), a binary property (`Alphabetic`, `Alpha`,
///   `White_Space`, `Emoji`, ... - the 50 a regular expression may name,
///   and `Any`, `ASCII`, `Assigned`), or a property of strings
///   (`RGI_Emoji`, `Basic_Emoji`, ...), whose single characters it
///   answers.
/// - `value`: the category or the script (`Greek`, `Grek`), or null.
/// - `flags`: `CHARSET_LOOSE` to compare names as Unicode's loose
///   matching does; 0 to take them as they are written.
/// - `into`: where the ranges go, `{ first, last }` each, both in; null
///   to count them.
/// - `capacity`: how many ranges `into` holds.
///
/// RESULT:
/// How many ranges the set is, all of them written when `capacity` is
/// that many or more, the first `capacity` of them when it is fewer;
/// `CHARSET_UNKNOWN` for a name or value there is none of,
/// `CHARSET_ABSENT` where the ROM has no sets.
///
/// BEHAVIOR:
/// The ranges are sorted, and none overlaps or touches another. A
/// general category is UnicodeData.txt's, `Cn` for every code point it
/// leaves out; a script is Scripts.txt's, `Zzzz` (`Unknown`) for the
/// rest; a script's extensions hold a character whose
/// ScriptExtensions.txt list names it, and one with no list whose script
/// it is. `Assigned` is every code point but `Cn`'s. The names are
/// PropertyAliases.txt's and PropertyValueAliases.txt's, long, short and
/// alias.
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
/// Asked once with `into` null for the count, then with an array that
/// size. The largest sets - `Assigned`, `L`, `Alphabetic` - are 700 to
/// 800 ranges. The sets are in the ROM of the 64-bit machines only.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `GetCharStrings`, `FoldCharSet`, `CharClass`
///
/// EXAMPLES:
/// ```zig
/// const count = ub.GetCharSet("Script_Extensions", "Greek", 0, null, 0);
/// if (count >= sdk.unicode.CHARSET_NOMEMORY) return error.NoSet;
/// const ranges: [*][2]u32 = @ptrCast(@alignCast(sys.AllocVec(count * 8, sdk.exec.MEMF_ANY) orelse return error.NoMemory));
/// _ = ub.GetCharSet("Script_Extensions", "Greek", 0, ranges, count);
/// ```
pub fn GetCharSet(_: *UnicodeBase, name: [*:0]const u8, value: ?[*:0]const u8, flags: u32, into: ?[*][2]u32, capacity: u32) u32 {
    if (!unicode_base.property_tables) return unicode.CHARSET_ABSENT;
    const loose = flags & unicode.CHARSET_LOOSE != 0;
    var ranges: sets.Ranges = .{ .into = into, .capacity = capacity };
    if (value) |asked| {
        const property = sets.find(name, loose, &.{.property}) orelse return unicode.CHARSET_UNKNOWN;
        switch (property.number) {
            sets.general_category => {
                const category = sets.find(asked, loose, &.{.category}) orelse return unicode.CHARSET_UNKNOWN;
                sets.addCategories(&ranges, sets.categoryMask(category.number));
            },
            sets.script => {
                const found = sets.find(asked, loose, &.{.script}) orelse return unicode.CHARSET_UNKNOWN;
                sets.addScript(&ranges, found.number);
            },
            else => {
                const found = sets.find(asked, loose, &.{.script}) orelse return unicode.CHARSET_UNKNOWN;
                sets.addExtensions(&ranges, found.number);
            },
        }
        return ranges.end();
    }
    const found = sets.find(name, loose, &.{ .category, .binary, .strings }) orelse return unicode.CHARSET_UNKNOWN;
    switch (found.kind) {
        .category => sets.addCategories(&ranges, sets.categoryMask(found.number)),
        .binary => sets.addBinary(&ranges, found.number),
        else => sets.addSingleStrings(&ranges, found.number),
    }
    return ranges.end();
}
