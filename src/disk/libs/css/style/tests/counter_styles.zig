// SPDX-License-Identifier: MIT
//! Host tests of counter styles (CSS Counter Styles 3, 1.41) as Chrome
//! 159.0.8154.58 resolves them: a page's `@counter-style` rules by name
//! in the cascade's order - the strongest layer, the last that holds, in
//! `@media` and `@supports` too -, a rule its system cannot do with
//! passed over, `extends` and `fallback` in loops, descriptors that do
//! not read, `symbols()`, and the predefined styles; their texts against
//! the markers Chrome's accessibility tree names (`list-style-type` at a
//! `<li value>`), written by a small writer of the simple systems here.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const sheet_module = @import("../sheet.zig");
const cascade_module = @import("../cascade.zig");
const syntax = @import("../syntax.zig");
const grammar = @import("../grammar.zig");
const properties = @import("../properties.zig");
const serialize = @import("../serialize.zig");
const counter_styles = @import("../counter_styles.zig");
const Cascade = cascade_module.Cascade;

const testing = std.testing;

/// A cascade of one author sheet of `text`.
const Sheets = struct {
    cascade: *Cascade,
    sheet: *sheet_module.Sheet,

    fn init(text: []const u8) !Sheets {
        const cascade = try Cascade.init(test_memory, .{ .width = 1200, .height = 800 });
        errdefer cascade.deinit();
        const sheet = try sheet_module.parse(test_memory, text, .{ .origin = .author });
        errdefer sheet_module.dispose(sheet);
        try cascade.addSheet(sheet);
        return .{ .cascade = cascade, .sheet = sheet };
    }

    fn deinit(s: *Sheets) void {
        s.cascade.deinit();
        sheet_module.dispose(s.sheet);
    }

    fn style(s: *Sheets, name: []const u8) !?*const css.CounterStyle {
        return s.cascade.counterStyle(name);
    }
};

/// `value` in `given` as a marker writes it - prefix, representation,
/// suffix - for the systems a page may name; the fallbacks followed,
/// null being decimal; the prefix and suffix the style's own.
fn marker(given: ?*const css.CounterStyle, value: i32, out: *std.Io.Writer) !void {
    const first = given orelse return out.print("{d}. ", .{value});
    try out.writeAll(std.mem.span(first.prefix));
    var at = given;
    represented: while (at) |cs| : (at = cs.fallback) {
        var room: [256]u8 = undefined;
        var w = std.Io.Writer.fixed(&room);
        if (!try representation(cs, value, &w)) continue;
        const negative = value < 0 and cs.system != .cyclic and cs.system != .fixed;
        var length = try std.unicode.utf8CountCodepoints(w.buffered());
        if (negative) length += try std.unicode.utf8CountCodepoints(std.mem.span(cs.negative_before)) + try std.unicode.utf8CountCodepoints(std.mem.span(cs.negative_after));
        if (negative) try out.writeAll(std.mem.span(cs.negative_before));
        var pad = cs.pad_length -| @as(u32, @intCast(length));
        while (pad > 0) : (pad -= 1) try out.writeAll(std.mem.span(cs.pad_symbol));
        try out.writeAll(w.buffered());
        if (negative) try out.writeAll(std.mem.span(cs.negative_after));
        break :represented;
    } else try out.print("{d}", .{value});
    try out.writeAll(std.mem.span(first.suffix));
}

fn representation(cs: *const css.CounterStyle, value: i32, out: *std.Io.Writer) !bool {
    if (cs.range_count > 0) {
        for (cs.ranges.?[0..cs.range_count]) |r| {
            if (value >= r[0] and value <= r[1]) break;
        } else return false;
    } else switch (cs.system) {
        .alphabetic, .symbolic => if (value < 1) return false,
        .additive => if (value < 0) return false,
        else => {},
    }
    const symbols = if (cs.symbols) |s| s[0..cs.symbol_count] else &[_][*:0]const u8{};
    const v: u32 = @abs(value);
    switch (cs.system) {
        .cyclic => try out.writeAll(std.mem.span(symbols[@intCast(@mod(@as(i64, value) - 1, @as(i64, @intCast(symbols.len))))])),
        .fixed => {
            const i = @as(i64, value) - cs.first_value;
            if (i < 0 or i >= symbols.len) return false;
            try out.writeAll(std.mem.span(symbols[@intCast(i)]));
        },
        .symbolic => {
            const n: u32 = @intCast(symbols.len);
            for (0..(v + n - 1) / n) |_| try out.writeAll(std.mem.span(symbols[(v - 1) % n]));
        },
        .numeric, .alphabetic => {
            const n: u32 = @intCast(symbols.len);
            var digits: [32]u32 = undefined;
            var count: usize = 0;
            var left = v;
            if (cs.system == .numeric) {
                while (true) {
                    digits[count] = left % n;
                    count += 1;
                    left /= n;
                    if (left == 0) break;
                }
            } else while (left > 0) : (count += 1) {
                left -= 1;
                digits[count] = left % n;
                left /= n;
            }
            while (count > 0) {
                count -= 1;
                try out.writeAll(std.mem.span(symbols[digits[count]]));
            }
        },
        .additive => {
            const tuples = cs.additive_symbols.?[0..cs.additive_count];
            if (v == 0) {
                if (tuples[tuples.len - 1].weight != 0) return false;
                try out.writeAll(std.mem.span(tuples[tuples.len - 1].symbol));
                return true;
            }
            var left = v;
            for (tuples) |t| {
                if (t.weight == 0) break;
                while (left >= t.weight) : (left -= t.weight) try out.writeAll(std.mem.span(t.symbol));
            }
            if (left != 0) return false;
        },
        else => return false,
    }
    return true;
}

fn expectMarker(s: *Sheets, name: []const u8, value: i32, expected: []const u8) !void {
    var room: [256]u8 = undefined;
    var w = std.Io.Writer.fixed(&room);
    try marker(try s.style(name), value, &w);
    try testing.expectEqualStrings(expected, w.buffered());
}

test "the predefined styles as Blink defines them, their markers as Chrome 159 writes them (1.41)" {
    var s = try Sheets.init("");
    defer s.deinit();
    const cases = [_]struct { []const u8, i32, []const u8 }{
        .{ "lower-roman", 1234, "mccxxxiv. " },
        .{ "upper-roman", 1000, "M. " },
        .{ "georgian", 1234, "ჩსლდ. " },
        .{ "georgian", 10000, "ჵ. " },
        .{ "lower-greek", 99, "δγ. " },
        .{ "hiragana", 12, "し、" },
        .{ "katakana-iroha", 99, "ロホ、" },
        .{ "japanese-formal", 1234, "壱阡弐百参拾四、" },
        .{ "japanese-informal", -5, "マイナス五、" },
        .{ "ethiopic-halehame", 12, "ነ፦" },
        .{ "ethiopic-halehame-ti-er", 12, "ቸ፦" },
        .{ "hangul", 99, "사가. " },
        .{ "cjk-earthly-branch", 12, "亥、" },
        // Past its symbols, its fallback in its own suffix.
        .{ "cjk-earthly-branch", 99, "九九、" },
        .{ "urdu", 1234, "۱۲۳۴. " },
        .{ "decimal-leading-zero", 7, "07. " },
        .{ "decimal-leading-zero", -5, "-5. " },
        .{ "cjk-decimal", -5, "-5、" },
        .{ "tibetan", 1234, "༡༢༣༤. " },
        .{ "upper-alpha", 99, "CU. " },
        // Blink's square, not the standard's U+25FE.
        .{ "square", 1, "■ " },
        .{ "disclosure-closed", 1, "▸ " },
    };
    for (cases) |c| expectMarker(&s, c[0], c[1], c[2]) catch |err| {
        std.debug.print("{s} at {d}\n", .{ c[0], c[1] });
        return err;
    };
    // The Chinese and Korean longhand styles and Ethiopic numbering by
    // their algorithms; their negative signs and suffixes.
    const korean = (try s.style("korean-hangul-formal")).?;
    try testing.expectEqual(css.CounterSystem.korean_hangul_formal, korean.system);
    try testing.expectEqualStrings("마이너스 ", std.mem.span(korean.negative_before));
    try testing.expectEqualStrings(", ", std.mem.span(korean.suffix));
    try testing.expectEqualStrings("cjk-decimal", std.mem.span(korean.fallback.?.name));
    const ideographic = (try s.style("cjk-ideographic")).?;
    try testing.expectEqual(css.CounterSystem.trad_chinese_informal, ideographic.system);
    try testing.expectEqualStrings("負", std.mem.span(ideographic.negative_before));
    // `hebrew` and the Armenian styles by Blink's algorithms (the
    // representations: html.library's tests).
    for ([_]struct { []const u8, css.CounterSystem }{ .{ "hebrew", .hebrew }, .{ "armenian", .upper_armenian }, .{ "lower-armenian", .lower_armenian } }) |c| {
        const one = (try s.style(c[0])).?;
        try testing.expectEqual(c[1], one.system);
        try testing.expectEqualStrings(". ", std.mem.span(one.suffix));
    }
    const ethiopic = (try s.style("ethiopic-numeric")).?;
    try testing.expectEqual(css.CounterSystem.ethiopic_numeric, ethiopic.system);
    try testing.expectEqualStrings("/ ", std.mem.span(ethiopic.suffix));
    try testing.expectEqual(@as(i32, 1), ethiopic.ranges.?[0][0]);
    // A name nothing defines, and one in another case.
    try testing.expect(try s.style("nothing-here") == null);
    try testing.expect(try s.style("none") == null);
    try testing.expectEqualStrings("lower-roman", std.mem.span((try s.style("LOWER-Roman")).?.name));
    // The library's own systems are not a page's.
    try testing.expectEqualStrings("lower-roman", counter_styles.canonical("Lower-ROMAN"));
    try testing.expectEqualStrings("Mine", counter_styles.canonical("Mine"));
}

test "a page's @counter-style rules by name as Chrome 159 resolves them (1.41): the strongest layer, the last that holds, in @media and @supports; a rule its system cannot do with passed over" {
    var s = try Sheets.init(
        \\@layer a, b;
        \\@layer b { @counter-style L { system: cyclic; symbols: B; } }
        \\@layer a { @counter-style L { system: cyclic; symbols: A; } }
        \\@counter-style L2 { system: cyclic; symbols: U; }
        \\@layer x { @counter-style L2 { system: cyclic; symbols: X; } }
        \\@counter-style V { system: cyclic; symbols: one; }
        \\@counter-style V { system: numeric; symbols: two; }
        \\@supports (display: grid) { @counter-style S { system: cyclic; symbols: yes; } }
        \\@supports (display: nonsense) { @counter-style S2 { system: cyclic; symbols: no; } }
        \\@media (min-width: 1px) { @counter-style M { system: cyclic; symbols: M; } }
        \\@media (max-width: 1px) { @counter-style M2 { system: cyclic; symbols: N; } }
        \\@counter-style lower-roman { system: cyclic; symbols: R; }
        \\@counter-style none { system: cyclic; symbols: N; }
        \\@counter-style disc { system: cyclic; symbols: N; }
        \\@counter-style Square { system: cyclic; symbols: N; }
        \\@counter-style default { system: cyclic; symbols: N; }
        \\@counter-style inherit { system: cyclic; symbols: N; }
        \\@counter-style cyc1 { system: alphabetic; symbols: a; }
        \\div { color: red; @counter-style Nested { system: cyclic; symbols: N; } }
    );
    defer s.deinit();
    try expectMarker(&s, "L", 1, "B. ");
    try expectMarker(&s, "L2", 1, "U. ");
    try expectMarker(&s, "V", 1, "one. ");
    try expectMarker(&s, "S", 1, "yes. ");
    try testing.expect(try s.style("S2") == null);
    try expectMarker(&s, "M", 1, "M. ");
    try testing.expect(try s.style("M2") == null);
    // A predefined style but the six a page may not define again.
    try expectMarker(&s, "lower-roman", 3, "R. ");
    try expectMarker(&s, "disc", 3, "• ");
    try expectMarker(&s, "square", 3, "■ ");
    try testing.expect(try s.style("none") == null);
    try testing.expect(try s.style("default") == null);
    try testing.expect(try s.style("inherit") == null);
    try testing.expect(try s.style("cyc1") == null);
    try testing.expect(try s.style("Nested") == null);
    // Names as written: another case is another style.
    try testing.expect(try s.style("l") == null);
}

test "@counter-style descriptors as Chrome 159 reads them (1.41): one that does not read, or !important, as if not written; calc() integers; extends, fallback" {
    var s = try Sheets.init(
        \\@counter-style I { system: cyclic; symbols: ok; suffix: "!" !important; prefix: "a" "b"; }
        \\@counter-style D { system: additive; additive-symbols: 1 a, 5 b; }
        \\@counter-style D2 { system: additive; additive-symbols: 5 b, 1 a; range: 5 1; }
        \\@counter-style C { system: fixed calc(1 + 1); symbols: x y; pad: calc(2 * 2) "_"; range: calc(1) calc(10); }
        \\@counter-style Ext { system: extends Lower-Alpha; prefix: "<"; }
        \\@counter-style Unk { system: extends nothing-here; }
        \\@counter-style circle2 { system: extends circle; }
        \\@counter-style pad3 { system: numeric; symbols: "0" "1" "2" "3" "4" "5" "6" "7" "8" "9"; pad: 3 "0"; prefix: "("; suffix: ") "; }
        \\@counter-style neg { system: extends decimal; negative: "(" ")"; }
        \\@counter-style rng { system: extends lower-alpha; range: 1 5, 10 12; fallback: upper-roman; }
        \\@counter-style fix { system: fixed 3; symbols: A B C; suffix: ": "; }
        \\@counter-style cyc { system: cyclic; symbols: X Y Z; suffix: " "; }
        \\@counter-style sym { system: symbolic; symbols: "*" "+"; }
        \\@counter-style add { system: additive; additive-symbols: 10 X, 5 V, 1 I; }
        \\@counter-style loopA { system: extends loopB; suffix: "> "; }
        \\@counter-style loopB { system: extends loopA; }
        \\@counter-style fbA { system: fixed; symbols: a; fallback: fbB; }
        \\@counter-style fbB { system: fixed; symbols: b; fallback: fbA; suffix: "] "; }
        \\@counter-style inf { system: numeric; symbols: "0" "1"; range: infinite -1, 3 infinite; }
    );
    defer s.deinit();
    const cases = [_]struct { []const u8, i32, []const u8 }{
        .{ "I", 1, "ok. " },
        .{ "D", 6, "6. " },
        .{ "D2", 6, "ba. " },
        .{ "C", 2, "___x. " },
        .{ "C", 3, "___y. " },
        .{ "C", 4, "4. " },
        .{ "Ext", 3, "<c. " },
        .{ "Unk", 3, "3. " },
        .{ "circle2", 3, "◦ " },
        .{ "pad3", 0, "(000) " },
        .{ "pad3", 1234, "(1234) " },
        .{ "pad3", -5, "(-05) " },
        .{ "neg", -5, "(5). " },
        .{ "rng", 0, "0. " },
        .{ "rng", 1, "a. " },
        .{ "rng", 7, "VII. " },
        .{ "rng", 12, "l. " },
        .{ "rng", 1234, "MCCXXXIV. " },
        .{ "fix", 7, "7: " },
        .{ "cyc", 0, "Z " },
        .{ "cyc", -5, "X " },
        .{ "sym", 7, "****. " },
        .{ "sym", 12, "++++++. " },
        .{ "add", 0, "0. " },
        .{ "add", 99, "XXXXXXXXXVIIII. " },
        .{ "loopA", 7, "7> " },
        .{ "loopB", 7, "7. " },
        .{ "fbA", 1, "a. " },
        .{ "fbA", 7, "7. " },
        .{ "fbB", 7, "7] " },
        .{ "inf", -2, "-10. " },
        .{ "inf", 2, "2. " },
        .{ "inf", 5, "101. " },
    };
    for (cases) |c| expectMarker(&s, c[0], c[1], c[2]) catch |err| {
        std.debug.print("{s} at {d}\n", .{ c[0], c[1] });
        return err;
    };
    // The fallback chains each a copy of their own, ended where a style
    // comes round again - null, decimal.
    const a = (try s.style("fbA")).?;
    try testing.expectEqualStrings("fbB", std.mem.span(a.fallback.?.name));
    try testing.expect(a.fallback.?.fallback == null);
    const b = (try s.style("fbB")).?;
    try testing.expectEqualStrings("fbA", std.mem.span(b.fallback.?.name));
    try testing.expect(b.fallback.?.fallback == null);
    // Extended: its system and symbols, its own descriptors kept.
    const ext = (try s.style("Ext")).?;
    try testing.expectEqual(css.CounterSystem.alphabetic, ext.system);
    try testing.expectEqual(@as(u32, 26), ext.symbol_count);
    try testing.expectEqualStrings("<", std.mem.span(ext.prefix));
    // Answered again from what was kept.
    try testing.expectEqual(ext, (try s.style("Ext")).?);
}

test "symbols() as Chrome 159 reads it (1.41): strings alone, two for numeric and alphabetic, its type kept in the name; an anonymous style of no prefix and a space after" {
    var s = try Sheets.init("");
    defer s.deinit();
    try expectMarker(&s, "symbols(cyclic \"*\" \"+\")", 0, "+ ");
    try expectMarker(&s, "symbols(\"*\")", 7, "******* ");
    try expectMarker(&s, "symbols(numeric \"0\" \"1\")", -5, "-101 ");
    try expectMarker(&s, "symbols(alphabetic \"a\" \"b\")", 12, "bab ");
    try expectMarker(&s, "symbols(alphabetic \"a\" \"b\")", -5, "-5 ");
    try expectMarker(&s, "symbols(fixed \"a\" \"b\")", 7, "7 ");
    try testing.expect(try s.style("symbols(numeric \"0\")") == null);
    const anonymous = (try s.style("symbols(cyclic \"*\")")).?;
    try testing.expectEqualStrings("", std.mem.span(anonymous.prefix));
    try testing.expectEqualStrings(" ", std.mem.span(anonymous.suffix));
    try testing.expect(anonymous.fallback == null);
    // Read as a list-style-type and in counter(), written back as
    // Chrome serializes them; not with an image, an identifier, nor
    // too few symbols.
    try expectSpecified("list-style-type", "symbols(cyclic '*')", "symbols(cyclic \"*\")");
    try expectSpecified("list-style-type", "symbols(\"a\" \"b\")", "symbols(\"a\" \"b\")");
    try expectSpecified("list-style-type", "symbols(numeric \"0\" \"1\")", "symbols(numeric \"0\" \"1\")");
    try expectSpecified("list-style-type", "symbols(numeric \"0\")", null);
    try expectSpecified("list-style-type", "symbols(alphabetic \"a\")", null);
    try expectSpecified("list-style-type", "symbols(additive \"a\")", null);
    try expectSpecified("list-style-type", "symbols(cyclic a)", null);
    try expectSpecified("list-style-type", "symbols()", null);
    try expectSpecified("list-style", "symbols(\"*\") inside", "symbols(\"*\") inside");
    try expectSpecified("list-style", "symbols(numeric \"0\")", null);
    try expectSpecified("content", "counter(x, symbols(\"*\"))", "counter(x, symbols(\"*\"))");
    try expectSpecified("content", "counters(x, \".\", symbols(cyclic \"a\" \"b\"))", "counters(x, \".\", symbols(cyclic \"a\" \"b\"))");
    try expectSpecified("content", "counter(x, symbols(numeric \"0\"))", null);
    try expectSpecified("content", "counter(x, none)", "counter(x, none)");
    try expectSpecified("content", "counters(x, \"-\", none)", "counters(x, \"-\", none)");
    // As Chrome 159 writes them back: `counters()` of an empty separator
    // as `counter()`, `decimal` left out, a predefined name in lower case,
    // `symbolic` left out.
    try expectSpecified("content", "counters(foo, \"\", none)", "counter(foo, none)");
    try expectSpecified("content", "counters(foo, \"\")", "counter(foo)");
    try expectSpecified("content", "counters(foo, \"\", lower-roman)", "counter(foo, lower-roman)");
    try expectSpecified("content", "counter(foo, DECIMAL)", "counter(foo)");
    try expectSpecified("content", "counter(foo, Lower-Roman)", "counter(foo, lower-roman)");
    try expectSpecified("content", "counter(foo, MyStyle)", "counter(foo, MyStyle)");
    try expectSpecified("content", "counter(FOO, Disc)", "counter(FOO, disc)");
    try expectSpecified("content", "counter(foo, NONE)", "counter(foo, none)");
    try expectSpecified("content", "counters(foo, \".\", decimal)", "counters(foo, \".\")");
    try expectSpecified("content", "counters(foo, \"x\", Upper-Alpha)", "counters(foo, \"x\", upper-alpha)");
    try expectSpecified("content", "counters(foo, \"\", symbols(\"*\"))", "counter(foo, symbols(\"*\"))");
    try expectSpecified("content", "counter(foo, symbols(symbolic \"a\"))", "counter(foo, symbols(\"a\"))");
    try expectSpecified("content", "\"z\" counter(foo, none) \"y\"", "\"z\" counter(foo, none) \"y\"");
    try expectSpecified("list-style-type", "symbols(SYMBOLIC \"a\")", "symbols(\"a\")");
    try expectSpecified("list-style-type", "symbols(Cyclic 'a')", "symbols(cyclic \"a\")");
    try expectSpecified("list-style-type", "Upper-ALPHA", "upper-alpha");
    try expectSpecified("list-style-type", "MyStyle", "MyStyle");
    try expectSpecified("list-style", "symbols(\"a\") inside", "inside symbols(\"a\")");
    try expectSpecified("list-style", "Lower-Roman", "lower-roman");
}

test "a computed style keeps symbols() as its name, a predefined style's name in lower case (1.41)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 1200, .height = 800 });
    defer cascade.deinit();
    const own = try sheet_module.parse(test_memory,
        \\html { list-style-type: symbols(cyclic '*' "+") }
        \\.a { list-style-type: Lower-ROMAN }
        \\.b { list-style-type: Mine }
        \\.c::before { content: counter(x, symbols('#')) counters(x, '.', Urdu) }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(own);
    const root = (try cascade.enter(&.{ .name = "html", .flags = .{ .root = true } })).?;
    try testing.expectEqualStrings("symbols(cyclic \"*\" \"+\")", std.mem.span(root.list.list_style_type.name));
    // The anonymous style of the name the cascade answers.
    const anonymous = (try cascade.counterStyle(std.mem.span(root.list.list_style_type.name))).?;
    try testing.expectEqual(@as(u32, 2), anonymous.symbol_count);
    inline for (.{ .{ "a", "lower-roman" }, .{ "b", "Mine" } }) |c| {
        const class = [_][*:0]const u8{c[0]};
        const st = (try cascade.enter(&.{ .name = "div", .classes = &class, .class_count = 1 })).?;
        try testing.expectEqualStrings(c[1], std.mem.span(st.list.list_style_type.name));
        cascade.leave();
    }
    const class = [_][*:0]const u8{"c"};
    _ = (try cascade.enter(&.{ .name = "div", .classes = &class, .class_count = 1 })).?;
    const before = (try cascade.stylePseudo(.before)).?;
    const items = before.generated.content_items.?[0..before.generated.content_count];
    try testing.expectEqualStrings("symbols(\"#\")", std.mem.span(items[0].style));
    try testing.expectEqualStrings("urdu", std.mem.span(items[1].style));
    cascade.leave();
    cascade.leave();
}

/// `text` read as `name`'s value and written back as a specified value.
fn expectSpecified(name: []const u8, text: []const u8, expected: ?[]const u8) !void {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    var store: grammar.Store = .{};
    defer store.deinit(test_memory);
    var out: memory_module.List(properties.Declaration) = .{};
    defer out.deinit(test_memory);
    const property = properties.lookup(name).?;
    const read = try properties.parse(test_memory, &values, &store, property, values.all(), false, &out);
    const want = expected orelse {
        if (read) std.debug.print("{s}: {s} read\n", .{ name, text });
        return testing.expect(!read);
    };
    if (!read) std.debug.print("{s}: {s} not read\n", .{ name, text });
    try testing.expect(read);
    // A shorthand read: its longhands are written back elsewhere.
    if (out.len != 1) return;
    var buffer: [256]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    const declaration = out.items()[0];
    try serialize.specified(&writer, test_memory, &values, &store, declaration.property, declaration.value);
    try testing.expectEqualStrings(want, writer.buffered());
}
