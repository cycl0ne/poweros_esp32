// SPDX-License-Identifier: MIT
//! Host tests of captions.prefs' form (`sdk.prefs.captions`): its line
//! read, checked and written back.

const std = @import("std");
const testing = std.testing;
const sdk = @import("sdk");
const prefs = sdk.prefs;
const captions = prefs.captions;
const UtilityBase = sdk.interface.utility.UtilityBase;
const kexec = @import("host_rom").exec;
const utility_library = @import("host_rom").utility;

test "captions.prefs: a line read, its family quoted, written back; SIZE=100 the page's own" {
    const ub: *UtilityBase = @ptrCast(try utility_library.setUp());
    defer kexec.deinit();
    var settings: captions.Settings = .{};
    try testing.expect(captions.parse(ub, "SIZE=150 FONT=\"Liberation Mono\" TEXT=#ffff00 TEXTOPACITY=50 BACKGROUND=#FF0000 BACKGROUNDOPACITY=0 EDGE=dropshadow", &settings) == null);
    try testing.expectEqual(@as(u32, 150), settings.size);
    try testing.expectEqualStrings("Liberation Mono", settings.fontName());
    try testing.expectEqual(@as(?u32, 0xFFFF00), settings.text);
    try testing.expectEqual(@as(u32, 50), settings.text_opacity);
    try testing.expectEqual(@as(?u32, 0xFF0000), settings.background);
    try testing.expectEqual(@as(u32, 0), settings.background_opacity);
    try testing.expectEqual(@as(?u32, null), settings.window);
    try testing.expectEqual(captions.Edge.drop_shadow, settings.edge);
    var out: [captions.max_line]u8 = undefined;
    const line = out[0..captions.write(&settings, &out)];
    try testing.expectEqualStrings("SIZE=150 FONT=\"Liberation Mono\" TEXT=#FFFF00 TEXTOPACITY=50 BACKGROUND=#FF0000 BACKGROUNDOPACITY=0 EDGE=DROPSHADOW", line);
    var again: captions.Settings = .{};
    try testing.expect(captions.parse(ub, line, &again) == null);
    try testing.expectEqualDeep(settings, again);

    // Nothing set: an empty line, which reads as nothing set.
    const none: captions.Settings = .{};
    try testing.expectEqual(@as(usize, 0), captions.write(&none, &out));
    var empty: captions.Settings = .{};
    try testing.expect(captions.parse(ub, "", &empty) == null);
    try testing.expectEqualDeep(none, empty);
    // SIZE=100 is the page's own, as Chrome's Medium is; EDGE=NONE too.
    try testing.expect(captions.parse(ub, "SIZE=100 EDGE=NONE WINDOW=#000000 WINDOWOPACITY=25", &empty) == null);
    try testing.expectEqual(@as(u32, 0), empty.size);
    try testing.expectEqualStrings("WINDOW=#000000 WINDOWOPACITY=25", out[0..captions.write(&empty, &out)]);

    // The longest line fits.
    var most: captions.Settings = .{ .size = 400, .text = 0xFFFFFF, .background = 0xFFFFFF, .window = 0xFFFFFF, .edge = .drop_shadow };
    @memset(most.font[0..captions.font_len], 'M');
    try testing.expect(captions.write(&most, &out) <= captions.max_line);

    // What it does not take is said.
    var bad: captions.Settings = .{};
    try testing.expect(captions.parse(ub, "SIZE=20", &bad) != null);
    try testing.expect(captions.parse(ub, "SIZE=401", &bad) != null);
    try testing.expect(captions.parse(ub, "TEXT=#80FFFF00", &bad) != null);
    try testing.expect(captions.parse(ub, "TEXT=yellow", &bad) != null);
    try testing.expect(captions.parse(ub, "TEXTOPACITY=101", &bad) != null);
    try testing.expect(captions.parse(ub, "EDGE=OUTLINE", &bad) != null);
    try testing.expect(captions.parse(ub, "COLOUR=#FFFFFF", &bad) != null);
    try testing.expectEqualStrings(prefs.Pairs.quote_not_closed, std.mem.span(captions.parse(ub, "FONT=\"Liberation", &bad).?));
    try utility_library.tearDown(@ptrCast(@alignCast(ub)));
}

test "captions.prefs: the explanation ends its last line, so the line written after it is read" {
    try testing.expect(std.mem.endsWith(u8, captions.header, "\n"));
    const settings: captions.Settings = .{ .size = 200, .edge = .uniform };
    var text: [captions.header.len + captions.max_line + 1]u8 = undefined;
    @memcpy(text[0..captions.header.len], captions.header);
    var length = captions.header.len;
    length += captions.write(&settings, text[length..]);
    text[length] = '\n';
    length += 1;
    try testing.expectEqualStrings("SIZE=200 EDGE=UNIFORM", prefs.firstLine(text[0..length]).?);
}
