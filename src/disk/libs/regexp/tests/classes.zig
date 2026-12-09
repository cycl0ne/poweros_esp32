// SPDX-License-Identifier: MIT
//! Host tests of regexp.library's character classes on the ROM's exec
//! and unicode.library: run lists joined, intersected, subtracted and
//! inverted; strings filed, combined and mapped; the class escapes, with
//! `\s` held against Unicode's space separators; properties by name and
//! value, of strings with `v` only; and the case mapping by
//! unicode.library's sets held against the one character at a time it
//! falls back to - both rules, over every character. Each test gives
//! back all it took.

const std = @import("std");
const sdk = @import("sdk");
const unicode = sdk.unicode;
const host_rom = @import("host_rom");
const kexec = host_rom.exec;
const ExecBase = sdk.interface.exec.ExecBase;
const UnicodeBase = sdk.interface.unicode.UnicodeBase;
const _ranges = @import("../classes/_ranges.zig");
const _class = @import("../classes/_class.zig");
const _case = @import("../classes/_case.zig");
const _escapes = @import("../classes/_escapes.zig");
const _properties = @import("../classes/_properties.zig");

const testing = std.testing;
const Ranges = _ranges.Ranges;
const Class = _class.Class;

/// exec with unicode.library, and the memory free once both are made.
const Rig = struct {
    sys: *ExecBase,
    ub: *UnicodeBase,
    free: usize,

    fn init() !Rig {
        const ub = try host_rom.unicode.setUpForTests();
        const sys = kexec.SysBase.iface();
        return .{ .sys = sys, .ub = ub, .free = sys.AvailMem(sdk.exec.MEMF_ANY) };
    }

    /// Nothing left behind; exec gone.
    fn deinit(rig: *Rig) !void {
        defer kexec.deinit();
        try testing.expectEqual(rig.free, rig.sys.AvailMem(sdk.exec.MEMF_ANY));
    }
};

/// A list of the runs `{ first, last }`.
fn listOf(sys: *ExecBase, runs: []const [2]u32) !Ranges {
    var ranges: Ranges = .{};
    for (runs) |run| try ranges.joinRun(sys, run[0], run[1]);
    return ranges;
}

fn expectPoints(expected: []const u32, ranges: *const Ranges) !void {
    try testing.expectEqualSlices(u32, expected, ranges.slice());
}

test "runs join, meet, part and turn over, and stay merged" {
    var rig = try Rig.init();
    const sys = rig.sys;
    {
        var letters = try listOf(sys, &.{ .{ 'a', 'f' }, .{ 'x', 'z' } });
        defer letters.free(sys);
        try expectPoints(&.{ 'a', 'g', 'x', '{' }, &letters);
        // A run that touches one is merged with it, one inside is taken in.
        try letters.joinRun(sys, 'g', 'k');
        try letters.joinRun(sys, 'b', 'c');
        try expectPoints(&.{ 'a', 'l', 'x', '{' }, &letters);
        try testing.expect(letters.contains('a') and letters.contains('k') and letters.contains('z'));
        try testing.expect(!letters.contains('l') and !letters.contains('w') and !letters.contains('{') and !letters.contains(0));

        var middle = try listOf(sys, &.{.{ 'e', 'y' }});
        defer middle.free(sys);
        var both = try letters.copy(sys);
        defer both.free(sys);
        try both.apply(sys, middle.slice(), .intersect);
        try expectPoints(&.{ 'e', 'l', 'x', 'z' }, &both);
        var rest = try letters.copy(sys);
        defer rest.free(sys);
        try rest.apply(sys, middle.slice(), .subtract);
        try expectPoints(&.{ 'a', 'e', 'z', '{' }, &rest);
        var all = try letters.copy(sys);
        defer all.free(sys);
        try all.apply(sys, middle.slice(), .join);
        try expectPoints(&.{ 'a', '{' }, &all);

        // Inverted: a point at 0 and one past every character.
        try letters.invert(sys);
        try expectPoints(&.{ 0, 'a', 'l', 'x', '{', _ranges.past_last }, &letters);
        try letters.invert(sys);
        try expectPoints(&.{ 'a', 'l', 'x', '{' }, &letters);

        // Everything and nothing turn into each other.
        var nothing: Ranges = .{};
        defer nothing.free(sys);
        try nothing.invert(sys);
        try expectPoints(&.{ 0, _ranges.past_last }, &nothing);
        try nothing.invert(sys);
        try expectPoints(&.{}, &nothing);
        var empty_copy = try nothing.copy(sys);
        defer empty_copy.free(sys);
        try testing.expectEqual(@as(u32, 0), empty_copy.len);

        // Pairs out and in again.
        var pairs: [2][2]u32 = undefined;
        letters.toPairs(&pairs);
        try testing.expectEqual([2]u32{ 'a', 'k' }, pairs[0]);
        try testing.expectEqual([2]u32{ 'x', 'z' }, pairs[1]);
        var again: Ranges = .{};
        defer again.free(sys);
        try again.addPairs(sys, &pairs);
        try expectPoints(letters.slice(), &again);
    }
    try rig.deinit();
}

test "a class's strings are filed once, combined and walked" {
    var rig = try Rig.init();
    const sys = rig.sys;
    {
        var class: Class = .{};
        defer class.free(sys);
        const ab = [_]u32{ 'a', 'b' };
        const abc = [_]u32{ 'a', 'b', 'c' };
        try class.add(sys, &ab);
        try class.add(sys, &abc);
        try class.add(sys, &ab);
        try class.add(sys, &.{});
        // One character is a run, not a string.
        try class.add(sys, &.{'x'});
        try testing.expectEqual(@as(u32, 3), class.strings);
        try testing.expect(class.hasString(&ab) and class.hasString(&abc) and class.hasString(&.{}));
        try testing.expect(!class.hasString(&.{ 'a', 'c' }));
        try testing.expect(class.ranges.contains('x'));

        // More strings than the first table holds.
        var number: u32 = 0;
        while (number < 100) : (number += 1) try class.add(sys, &.{ '0' + number / 10, '0' + number % 10 });
        try testing.expectEqual(@as(u32, 103), class.strings);
        var walked: u32 = 0;
        var entry = class.nextString(null);
        while (entry) |one| : (entry = class.nextString(one)) walked += 1;
        try testing.expectEqual(class.strings, walked);

        var other: Class = .{};
        defer other.free(sys);
        try other.add(sys, &ab);
        try other.add(sys, &.{ 'z', 'z' });
        try other.add(sys, &.{'x'});

        var both: Class = .{};
        defer both.free(sys);
        try both.apply(sys, &class, .join);
        try both.apply(sys, &other, .intersect);
        try testing.expectEqual(@as(u32, 1), both.strings);
        try testing.expect(both.hasString(&ab) and both.ranges.contains('x'));

        try class.apply(sys, &other, .subtract);
        try testing.expectEqual(@as(u32, 102), class.strings);
        try testing.expect(!class.hasString(&ab) and class.hasString(&abc) and !class.ranges.contains('x'));
        try class.apply(sys, &other, .join);
        try testing.expectEqual(@as(u32, 104), class.strings);
        try testing.expect(class.hasString(&.{ 'z', 'z' }) and class.ranges.contains('x'));
    }
    try rig.deinit();
}

test "a class's strings take the case one character at a time" {
    var rig = try Rig.init();
    const sys = rig.sys;
    {
        var class: Class = .{};
        defer class.free(sys);
        try class.add(sys, &.{ 'A', 'B' });
        try class.add(sys, &.{ 'a', 'b' });
        try class.add(sys, &.{ 0x212A, 'S' });
        try class.add(sys, &.{'Q'});
        try class.mapCase(sys, rig.ub, true);
        // AB and ab are one now; the Kelvin sign folds to k.
        try testing.expectEqual(@as(u32, 2), class.strings);
        try testing.expect(class.hasString(&.{ 'a', 'b' }) and class.hasString(&.{ 'k', 's' }));
        try testing.expect(class.ranges.contains('q') and !class.ranges.contains('Q'));
    }
    try rig.deinit();
}

test "the class escapes, and \\s's spaces are Unicode's" {
    var rig = try Rig.init();
    const sys = rig.sys;
    {
        var digit: Class = .{};
        defer digit.free(sys);
        try _escapes.escapeClass(&digit, sys, .digit, false);
        try expectPoints(&.{ '0', '9' + 1 }, &digit.ranges);
        var not_word: Class = .{};
        defer not_word.free(sys);
        try _escapes.escapeClass(&not_word, sys, .word, true);
        try testing.expect(!not_word.ranges.contains('_') and !not_word.ranges.contains('q') and not_word.ranges.contains('-'));
        try testing.expect(not_word.ranges.contains(0x17F) and not_word.ranges.contains(0x10FFFF));

        var space: Class = .{};
        defer space.free(sys);
        try _escapes.escapeClass(&space, sys, .space, false);
        var expected: Class = .{};
        defer expected.free(sys);
        try _properties.property(&expected, sys, rig.ub, "Zs", null, .{});
        for ([_]u32{ 0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0xFEFF, 0x2028, 0x2029 }) |char| try expected.ranges.joinRun(sys, char, char);
        try expectPoints(expected.ranges.slice(), &space.ranges);
    }
    try rig.deinit();
}

test "properties by name and by value, and the names that are none" {
    var rig = try Rig.init();
    const sys = rig.sys;
    const ub = rig.ub;
    {
        var upper: Class = .{};
        defer upper.free(sys);
        try _properties.property(&upper, sys, ub, "Lu", null, .{});
        try testing.expect(upper.ranges.contains('A') and upper.ranges.contains(0x391) and !upper.ranges.contains('a'));

        var greek: Class = .{};
        defer greek.free(sys);
        try _properties.property(&greek, sys, ub, "Script", "Greek", .{});
        try testing.expect(greek.ranges.contains(0x3B1) and !greek.ranges.contains('a'));
        var greek_too: Class = .{};
        defer greek_too.free(sys);
        try _properties.property(&greek_too, sys, ub, "sc", "Grek", .{});
        try expectPoints(greek.ranges.slice(), &greek_too.ranges);

        var not_upper: Class = .{};
        defer not_upper.free(sys);
        try _properties.property(&not_upper, sys, ub, "General_Category", "Lu", .{ .inverted = true });
        try testing.expect(!not_upper.ranges.contains('A') and not_upper.ranges.contains('a'));

        var refused: Class = .{};
        defer refused.free(sys);
        try testing.expectError(error.UnknownName, _properties.property(&refused, sys, ub, "Greek", null, .{}));
        try testing.expectError(error.UnknownName, _properties.property(&refused, sys, ub, "Block", "Basic_Latin", .{}));
        try testing.expectError(error.UnknownValue, _properties.property(&refused, sys, ub, "Script", "Klingon", .{}));
        // Names are taken as they are written.
        try testing.expectError(error.UnknownName, _properties.property(&refused, sys, ub, "lu", null, .{}));
        // Properties of strings with `v` only, and never inverted.
        try testing.expectError(error.UnknownName, _properties.property(&refused, sys, ub, "RGI_Emoji", null, .{}));
        try testing.expectError(error.InvertedStrings, _properties.property(&refused, sys, ub, "RGI_Emoji", null, .{ .sets = true, .inverted = true }));
        try testing.expectEqual(@as(u32, 0), refused.ranges.len);
    }
    try rig.deinit();
}

test "a property of strings with v: characters as runs, sequences as strings" {
    var rig = try Rig.init();
    const sys = rig.sys;
    const ub = rig.ub;
    {
        // The smaller properties: the host's exec has 128 KiB, and
        // RGI_Emoji's thousands of sequences would take more.
        var basic: Class = .{};
        defer basic.free(sys);
        try _properties.property(&basic, sys, ub, "Basic_Emoji", null, .{ .sets = true });
        try testing.expect(basic.ranges.contains(0x1F600) and !basic.ranges.contains('a'));
        // A watch is one character; the copyright sign is one with its
        // emoji selector.
        try testing.expect(basic.ranges.contains(0x231A) and basic.hasString(&.{ 0xA9, 0xFE0F }));
        try testing.expect(basic.strings > 100);
        var flags: Class = .{};
        defer flags.free(sys);
        try _properties.property(&flags, sys, ub, "RGI_Emoji_Flag_Sequence", null, .{ .sets = true });
        try testing.expect(flags.hasString(&.{ 0x1F1E9, 0x1F1EA }) and !flags.hasString(&.{ 0x1F1E9, 0x1F1E9 }));
        try testing.expectEqual(@as(u32, 0), flags.ranges.len);
        var keycaps: Class = .{};
        defer keycaps.free(sys);
        try _properties.property(&keycaps, sys, ub, "Emoji_Keycap_Sequence", null, .{ .sets = true });
        try testing.expectEqual(@as(u32, 12), keycaps.strings);
        try testing.expect(keycaps.hasString(&.{ '#', 0xFE0F, 0x20E3 }));
    }
    try rig.deinit();
}

test "every sequence of RGI_Emoji fits the room it is decoded into" {
    var rig = try Rig.init();
    {
        const size = rig.ub.GetCharStrings("RGI_Emoji", 0, null, 0);
        try testing.expect(size < unicode.CHARSET_NOMEMORY);
        const bytes = try testing.allocator.alloc(u8, size);
        defer testing.allocator.free(bytes);
        try testing.expectEqual(size, rig.ub.GetCharStrings("RGI_Emoji", 0, bytes.ptr, size));
        // Characters are counted by the bytes that start one.
        var longest: usize = 0;
        var strings: usize = 0;
        var chars: usize = 0;
        for (bytes[0 .. bytes.len - 1]) |byte| {
            if (byte == 0) {
                longest = @max(longest, chars);
                chars = 0;
                strings += 1;
            } else if (byte & 0xC0 != 0x80) chars += 1;
        }
        try testing.expect(strings > 1000);
        try testing.expect(longest >= 10 and longest * 2 <= _properties.max_sequence);
    }
    try rig.deinit();
}

test "a property without care for case: mapped, before or after it is inverted" {
    var rig = try Rig.init();
    const sys = rig.sys;
    const ub = rig.ub;
    {
        // \p{Lu} with i holds what capitals fold to.
        var upper: Class = .{};
        defer upper.free(sys);
        try _properties.property(&upper, sys, ub, "Lu", null, .{ .ignore_case = true });
        try testing.expect(upper.ranges.contains('a') and !upper.ranges.contains('A'));
        // \P{Lu} with u: everything but capitals, then folded - `a` is in.
        var not_upper: Class = .{};
        defer not_upper.free(sys);
        try _properties.property(&not_upper, sys, ub, "Lu", null, .{ .ignore_case = true, .inverted = true });
        try testing.expect(not_upper.ranges.contains('a'));
        // With v: capitals folded, then inverted - `a` is out.
        var not_upper_v: Class = .{};
        defer not_upper_v.free(sys);
        try _properties.property(&not_upper_v, sys, ub, "Lu", null, .{ .ignore_case = true, .inverted = true, .sets = true });
        try testing.expect(!not_upper_v.ranges.contains('a') and not_upper_v.ranges.contains('1'));
    }
    try rig.deinit();
}

/// The same set mapped both ways: through unicode.library's sets and a
/// character at a time.
fn expectSameMapping(rig: *Rig, runs: []const [2]u32, unicode_rule: bool) !void {
    const sys = rig.sys;
    var by_set = try listOf(sys, runs);
    defer by_set.free(sys);
    var by_char = try by_set.copy(sys);
    defer by_char.free(sys);
    try _case.mapRanges(&by_set, sys, rig.ub, unicode_rule);
    try _case.mapByCharacter(&by_char, sys, rig.ub, unicode_rule);
    try expectPoints(by_set.slice(), &by_char);
}

test "the case mapping by sets and by characters agree, both rules, every character" {
    var rig = try Rig.init();
    {
        const sets = [_][]const [2]u32{
            &.{.{ 'A', 'Z' }},
            &.{.{ 'a', 'z' }},
            &.{ .{ 0x80, 0x24F }, .{ 0x370, 0x3FF } },
            &.{.{ 0, 0x10FFFF }},
            &.{.{ 0, _ranges.past_last - 1 }},
            &.{ .{ 0x10400, 0x1044F }, .{ 0x1E900, 0x1E95F } },
            &.{.{ 0x17F, 0x17F }},
            &.{.{ 0x212A, 0x212B }},
        };
        for (sets) |runs| {
            try expectSameMapping(&rig, runs, true);
            try expectSameMapping(&rig, runs, false);
        }
        // What upper-casing does and does not do.
        try testing.expectEqual(@as(u32, 'A'), _case.canonical(rig.ub, 'a', false));
        try testing.expectEqual(@as(u32, 0x17F), _case.canonical(rig.ub, 0x17F, false));
        try testing.expectEqual(@as(u32, 0xDF), _case.canonical(rig.ub, 0xDF, false));
        try testing.expectEqual(@as(u32, 's'), _case.canonical(rig.ub, 0x17F, true));
        try testing.expectEqual(@as(u32, 'k'), _case.canonical(rig.ub, 0x212A, true));
    }
    try rig.deinit();
}

test "no character above the last one the per-character mapping looks at moves" {
    var rig = try Rig.init();
    var highest: u32 = 0;
    var char: u32 = 0;
    while (char <= 0x10FFFF) : (char += 1) {
        if (_case.canonical(rig.ub, char, true) != char or _case.canonical(rig.ub, char, false) != char) highest = char;
    }
    try testing.expectEqual(_case.last_moved, highest);
    try rig.deinit();
}
