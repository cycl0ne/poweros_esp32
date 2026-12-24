// SPDX-License-Identifier: MIT
//! Values written back as CSSOM writes them: what `getPropertyValue`
//! answers for a declaration's specified value. css.library has no call
//! that writes CSS; the host tests check with this what the module has
//! read against what web-platform-tests expect a browser to answer.
//!
//! A value is written as its grammar matched it: each keyword in lower
//! case, numbers as CSSOM writes them, a math function simplified as
//! far as it goes without the element, a colour as CSS Color 4
//! serializes one, strings quoted and names escaped. A `||` or `&&`
//! group's parts are written in the grammar's order, whichever order
//! they were written in. Some properties are written shorter than read
//! - `display: block flow` is `block` - as their specifications say.

const std = @import("std");
const grid = @import("grid.zig");
const Writer = std.Io.Writer;
const syntax = @import("syntax.zig");
const grammar = @import("grammar.zig");
const calc = @import("calc.zig");
const colour = @import("colour.zig");
const values_module = @import("values.zig");
const properties = @import("properties.zig");
const counter_styles = @import("counter_styles.zig");
const anchors = @import("anchors.zig");
const Match = grammar.Match;
const memory_module = @import("memory.zig");
const Memory = memory_module.Memory;

pub const Error = Writer.Error || error{OutOfMemory};

// --- names and strings ------------------------------------------------------------

/// A name as CSSOM's "serialize an identifier" writes it.
pub fn identifier(out: *Writer, name: []const u8) Error!void {
    if (name.len == 1 and name[0] == '-') return out.writeAll("\\-");
    var i: usize = 0;
    while (i < name.len) : (i += 1) {
        const c = name[i];
        if (c == 0) {
            try out.writeAll("\u{FFFD}");
        } else if ((c >= 0x01 and c <= 0x1F) or c == 0x7F or
            (i == 0 and std.ascii.isDigit(c)) or
            (i == 1 and std.ascii.isDigit(c) and name[0] == '-'))
        {
            try out.print("\\{x} ", .{c});
        } else if (c >= 0x80 or c == '-' or c == '_' or std.ascii.isAlphanumeric(c)) {
            try out.writeByte(c);
        } else {
            try out.writeByte('\\');
            try out.writeByte(c);
        }
    }
}

/// Text as CSSOM's "serialize a string" writes it: in double quotes.
pub fn string(out: *Writer, text: []const u8) Error!void {
    try out.writeByte('"');
    for (text) |c| {
        if (c == 0) {
            try out.writeAll("\u{FFFD}");
        } else if ((c >= 0x01 and c <= 0x1F) or c == 0x7F) {
            try out.print("\\{x} ", .{c});
        } else if (c == '"' or c == '\\') {
            try out.writeByte('\\');
            try out.writeByte(c);
        } else try out.writeByte(c);
    }
    try out.writeByte('"');
}

pub fn url(out: *Writer, text: []const u8) Error!void {
    try out.writeAll("url(");
    try string(out, text);
    try out.writeByte(')');
}

/// Whether a name writes back as it is, without an escape.
fn isPlainIdentifier(name: []const u8) bool {
    if (name.len == 0) return false;
    if (name.len == 1 and name[0] == '-') return false;
    if (std.ascii.isDigit(name[0])) return false;
    if (name.len > 1 and name[0] == '-' and std.ascii.isDigit(name[1])) return false;
    for (name) |c| {
        if (!(c >= 0x80 or c == '-' or c == '_' or std.ascii.isAlphanumeric(c))) return false;
    }
    return true;
}

/// A font family's name: as words where it reads back as the same
/// name, quoted where it would not.
pub fn familyName(out: *Writer, name: []const u8) Error!void {
    var words = std.mem.splitScalar(u8, name, ' ');
    var count: usize = 0;
    var plain = name.len > 0;
    while (words.next()) |word| {
        count += 1;
        if (!isPlainIdentifier(word) or !grammar.isCustomIdent(word, &.{})) plain = false;
    }
    if (plain and count == 1 and !grammar.isCustomIdent(name, &grammar.generic_families)) plain = false;
    if (plain) return out.writeAll(name) else return string(out, name);
}

// --- colours ----------------------------------------------------------------------

fn lowerCase(out: *Writer, word: []const u8) Error!void {
    for (word) |c| try out.writeByte(std.ascii.toLower(c));
}

/// A colour as CSS Color 4 serializes one: sRGB written the legacy way
/// as `rgb()` or `rgba()` from 0 to 255; `hsl()` and `hwb()` with a
/// `none` as themselves; the others as their function or `color()`;
/// `none` kept.
pub fn colourValue(out: *Writer, values: ?*const syntax.Values, c: *const colour.Colour) Error!void {
    const has_alpha = c.alpha != 1 or c.none & colour.Colour.alpha_none != 0;
    if (c.legacy and c.none == 0) {
        // `hsl()` and `hwb()` are kept in their own components.
        const rgb = colour.componentsIn(c, .srgb);
        try out.writeAll(if (has_alpha) "rgba(" else "rgb(");
        for (0..3) |i| {
            if (i > 0) try out.writeAll(", ");
            try values_module.writeColourNumber(out, @round(std.math.clamp(rgb[i], 0, 1) * 255));
        }
        if (has_alpha) {
            try out.writeAll(", ");
            try values_module.writeColourNumber(out, c.alpha);
        }
        return out.writeByte(')');
    }
    switch (c.space) {
        .lab, .lch, .oklab, .oklch, .hsl, .hwb => {
            try out.writeAll(c.space.name());
            try out.writeByte('(');
        },
        .custom => {
            try out.writeAll("color(");
            if (values) |v| try out.writeAll(v.string(c.profile));
            try out.writeByte(' ');
        },
        else => {
            try out.writeAll("color(");
            try out.writeAll(c.space.name());
            try out.writeByte(' ');
        },
    }
    for (0..c.components()) |i| {
        if (i > 0) try out.writeByte(' ');
        if (c.none & (@as(u8, 1) << @intCast(i)) != 0) {
            try out.writeAll("none");
        } else {
            try values_module.writeColourNumber(out, c.c[i]);
            if ((c.space == .hsl or c.space == .hwb) and i > 0) try out.writeByte('%');
        }
    }
    if (has_alpha) {
        try out.writeAll(" / ");
        if (c.none & colour.Colour.alpha_none != 0) try out.writeAll("none") else try values_module.writeColourNumber(out, c.alpha);
    }
    try out.writeByte(')');
}

fn eql(a: []const u8, b: []const u8) bool {
    return std.ascii.eqlIgnoreCase(a, b);
}

/// Whether a function's name begins with `prefix`, in any case.
fn startsWith(name: []const u8, prefix: []const u8) bool {
    return name.len >= prefix.len and std.ascii.eqlIgnoreCase(name[0..prefix.len], prefix);
}

/// A colour's specified value written back as CSSOM has it: what the
/// sheet can work out worked out, and what is made of other colours -
/// a relative colour, `color-mix()`, `light-dark()` - written as made,
/// its colours each written so.
/// The space of a colour function whose specified value keeps its math
/// functions: `.custom` for `color()`, whose space comes first.
fn modernSpace(name: []const u8) ?colour.Space {
    if (eql(name, "lab")) return .lab;
    if (eql(name, "lch")) return .lch;
    if (eql(name, "oklab")) return .oklab;
    if (eql(name, "oklch")) return .oklch;
    if (eql(name, "color")) return .custom;
    return null;
}

/// A colour made from `currentcolor` as Chrome writes its computed value
/// (1.29): the keyword kept, `light-dark()` the branch `context`'s scheme
/// takes, `color-mix()`, a relative colour, `contrast-color()` and
/// `alpha()` written as their specified values are, and each colour in
/// them that is not made from `currentcolor` computed -
/// `color-mix(in srgb, currentcolor, rgb(255, 0, 0))`. A colour not made
/// from it is written computed.
pub fn computedColour(out: *Writer, memory: Memory, values: *const syntax.Values, at: u32, context: *const colour.Context) Error!void {
    var writer = ColourWriter{ .out = out, .memory = memory, .values = values, .context = context };
    return writer.colourAt(at);
}

const ColourWriter = struct {
    out: *Writer,
    memory: Memory,
    values: *const syntax.Values,
    /// The computed value is written, not the specified (`computedColour`).
    context: ?*const colour.Context = null,

    fn colourAt(w: *ColourWriter, at: u32) Error!void {
        const values = w.values;
        const token = values.items()[at];
        if (w.context) |context| switch (colour.currentIn(values, at, context.dark)) {
            .itself => return w.out.writeAll("currentcolor"),
            .none => {
                const parsed = try colour.parse(w.memory, values, at, context) orelse return sourceText(w.out, values, .{ .start = at, .end = token.end });
                switch (parsed) {
                    .colour => |c| return colourValue(w.out, values, &c),
                    .later => return sourceText(w.out, values, .{ .start = at, .end = token.end }),
                }
            },
            .within => if (token.kind == .function and eql(values.string(token.value), "light-dark")) {
                return w.colourAt(colour.branchOf(values, at, context.dark).?);
            },
        };
        if (token.kind == .ident) return lowerCase(w.out, values.string(token.value));
        if (token.kind == .function) {
            const name = values.string(token.value);
            if (eql(name, "light-dark")) return w.list(at, "light-dark");
            if (eql(name, "contrast-color")) return w.list(at, "contrast-color");
            if (eql(name, "alpha")) return w.relative(at);
            if (eql(name, "color-mix")) return w.mix(at);
            var cursor = syntax.Cursor.of(values, syntax.inside(values, at));
            cursor.skipWhitespace();
            if (cursor.kind() == .ident and eql(values.string(cursor.value().value), "from")) return w.relative(at);
            if (modernSpace(name) != null and w.hasMath(at)) {
                // Checked first, written as given after.
                _ = try colour.parse(w.memory, values, at, null) orelse return sourceText(w.out, values, .{ .start = at, .end = token.end });
                return w.modern(at);
            }
        }
        const parsed = try colour.parse(w.memory, values, at, null) orelse return sourceText(w.out, values, .{ .start = at, .end = token.end });
        switch (parsed) {
            .colour => |c| return colourValue(w.out, values, &c),
            .later => return w.partial(at),
        }
    }

    /// Whether a function's arguments hold a math function.
    fn hasMath(w: *ColourWriter, at: u32) bool {
        var cursor = syntax.Cursor.of(w.values, syntax.inside(w.values, at));
        while (true) {
            cursor.skipWhitespace();
            if (cursor.done()) return false;
            const token = cursor.value();
            if (token.kind == .function and calc.isMathFunction(w.values.string(token.value))) return true;
            cursor.skip();
        }
    }

    /// `lab()`, `lch()`, `oklab()`, `oklch()` or `color()` with a math
    /// function in it, as CSS Color 4 writes its specified value: the
    /// math functions simplified but kept, whatever they come to; the
    /// other components as numbers, clamped as they are when read.
    fn modern(w: *ColourWriter, at: u32) Error!void {
        const values = w.values;
        const name = values.string(values.items()[at].value);
        var space = modernSpace(name).?;
        var cursor = syntax.Cursor.of(values, syntax.inside(values, at));
        if (space == .custom) {
            // `color()`: the space named first.
            cursor.skipWhitespace();
            const space_name = values.string(cursor.value().value);
            space = colour.predefined.get(space_name) orelse .custom;
            try w.out.writeAll("color(");
            if (space == .custom) try w.out.writeAll(space_name) else try w.out.writeAll(space.name());
            cursor.skip();
        } else {
            try lowerCase(w.out, name);
            try w.out.writeByte('(');
        }
        const ok = space == .oklab or space == .oklch;
        const polar = space == .lch or space == .oklch;
        const lab_like = space == .lab or space == .oklab or polar;
        var index: usize = 0;
        var first = space != .custom and lab_like;
        var after_slash = false;
        while (true) {
            cursor.skipWhitespace();
            if (cursor.done()) break;
            const token = cursor.value();
            if (token.kind == .delim and values.text[token.from] == '/') {
                after_slash = true;
                cursor.skip();
                continue;
            }
            const math = token.kind == .function and calc.isMathFunction(values.string(token.value));
            if (after_slash) {
                const plain_one = !math and switch (token.kind) {
                    .number => token.number >= 1,
                    .percentage => token.number >= 100,
                    else => false,
                };
                if (!plain_one) {
                    try w.out.writeAll(" / ");
                    if (math) try w.component(cursor.at, &.{}) else switch (token.kind) {
                        .number => try values_module.writeColourNumber(w.out, std.math.clamp(token.number, 0, 1)),
                        .percentage => try values_module.writeColourNumber(w.out, std.math.clamp(token.number / 100, 0, 1)),
                        else => try lowerCase(w.out, values.string(token.value)),
                    }
                }
                cursor.skip();
                continue;
            }
            if (!first) try w.out.writeByte(' ');
            first = false;
            if (math) {
                try w.component(cursor.at, &.{});
            } else if (token.kind == .ident) {
                try lowerCase(w.out, values.string(token.value));
            } else {
                const percent = token.kind == .percentage;
                var number = token.number;
                if (token.kind == .dimension) number = colour.degrees(token.number, values.string(token.value)) orelse token.number;
                if (!lab_like) {
                    if (percent) number /= 100;
                } else switch (index) {
                    0 => {
                        const most: f64 = if (ok) 1 else 100;
                        number = std.math.clamp(if (percent) number / 100 * most else number, 0, most);
                    },
                    1 => {
                        if (percent) number *= if (polar) @as(f64, if (ok) 0.004 else 1.5) else @as(f64, if (ok) 0.004 else 1.25);
                        if (polar) number = @max(number, 0);
                    },
                    else => {
                        if (polar) number = colour.normalizeHue(number) else if (percent) number *= if (ok) 0.004 else 1.25;
                    },
                }
                try values_module.writeColourNumber(w.out, number);
            }
            index += 1;
            cursor.skip();
        }
        try w.out.writeByte(')');
    }

    /// A function of colours separated by commas.
    fn list(w: *ColourWriter, at: u32, name: []const u8) Error!void {
        try w.out.writeAll(name);
        try w.out.writeByte('(');
        var cursor = syntax.Cursor.of(w.values, syntax.inside(w.values, at));
        var first = true;
        while (true) {
            cursor.skipWhitespace();
            if (cursor.done()) break;
            if (cursor.kind() == .comma) {
                cursor.skip();
                continue;
            }
            if (!first) try w.out.writeAll(", ");
            first = false;
            try w.colourAt(cursor.at);
            cursor.skip();
        }
        try w.out.writeByte(')');
    }

    /// The name a colour function is written back with.
    fn functionName(w: *ColourWriter, name: []const u8) Error!void {
        if (eql(name, "rgba")) return w.out.writeAll("rgb");
        if (eql(name, "hsla")) return w.out.writeAll("hsl");
        return lowerCase(w.out, name);
    }

    /// One component as written: a channel's name, a number, a
    /// percentage, an angle, `none`, or a math function simplified.
    fn component(w: *ColourWriter, at: u32, names: []const []const u8) Error!void {
        const values = w.values;
        const token = values.items()[at];
        switch (token.kind) {
            .ident => return lowerCase(w.out, values.string(token.value)),
            .number => return values_module.writeColourNumber(w.out, token.number),
            .percentage => {
                try values_module.writeColourNumber(w.out, token.number);
                return w.out.writeByte('%');
            },
            .dimension => {
                try values_module.writeColourNumber(w.out, token.number);
                return lowerCase(w.out, values.string(token.value));
            },
            .function => {
                var tree: calc.Tree = .{};
                defer tree.deinit(w.memory);
                for ([_]values_module.Want{ .{ .percent = true }, .{ .base = .angle } }) |want| {
                    const parsed = try calc.parse(&tree, w.memory, values, at, .{ .want = want, .channels = names }) orelse continue;
                    return calc.write(w.out, &tree, parsed.root);
                }
                return sourceText(w.out, values, .{ .start = at, .end = token.end });
            },
            else => return sourceText(w.out, values, .{ .start = at, .end = token.end }),
        }
    }

    /// A relative colour, or `alpha()`: `from` its colour, then its
    /// components as written.
    fn relative(w: *ColourWriter, at: u32) Error!void {
        const values = w.values;
        const name = values.string(values.items()[at].value);
        try w.functionName(name);
        try w.out.writeAll("(from ");
        var cursor = syntax.Cursor.of(values, syntax.inside(values, at));
        cursor.skipWhitespace();
        cursor.skip(); // from
        cursor.skipWhitespace();
        if (cursor.done()) return w.out.writeByte(')');
        try w.colourAt(cursor.at);
        cursor.skip();
        const names: []const []const u8 = &.{ "r", "g", "b", "h", "s", "l", "w", "c", "a", "x", "y", "z", "alpha" };
        while (true) {
            cursor.skipWhitespace();
            if (cursor.done()) break;
            const token = cursor.value();
            if (token.kind == .delim and values.text[token.from] == '/') {
                try w.out.writeAll(" /");
            } else {
                try w.out.writeByte(' ');
                try w.component(cursor.at, names);
            }
            cursor.skip();
        }
        try w.out.writeByte(')');
    }

    /// A colour function with math functions the sheet cannot work out:
    /// the modern syntax, each component worked out where it can be.
    fn partial(w: *ColourWriter, at: u32) Error!void {
        const values = w.values;
        const name = values.string(values.items()[at].value);
        const rgb = eql(name, "rgb") or eql(name, "rgba");
        const hsl_like = eql(name, "hsl") or eql(name, "hsla") or eql(name, "hwb");
        try w.functionName(name);
        try w.out.writeByte('(');
        var cursor = syntax.Cursor.of(values, syntax.inside(values, at));
        var index: usize = 0;
        var after_slash = false;
        var alpha_at: ?u32 = null;
        var first = true;
        // The components, then the alpha.
        var items: [5]u32 = undefined;
        var count: usize = 0;
        while (true) {
            cursor.skipWhitespace();
            if (cursor.done()) break;
            const token = cursor.value();
            if (token.kind == .comma) {
                cursor.skip();
                continue;
            }
            if (token.kind == .delim and values.text[token.from] == '/') {
                after_slash = true;
                cursor.skip();
                continue;
            }
            if (after_slash) {
                alpha_at = cursor.at;
            } else if (count < items.len) {
                items[count] = cursor.at;
                count += 1;
            }
            cursor.skip();
        }
        // The legacy syntax's alpha: a fourth component.
        if (alpha_at == null and count == 4 and !eql(name, "color")) {
            alpha_at = items[3];
            count = 3;
        }
        for (items[0..count]) |item| {
            if (!first) try w.out.writeByte(' ');
            first = false;
            const token = values.items()[item];
            if (token.kind == .ident) {
                try lowerCase(w.out, values.string(token.value));
                index += 1;
                continue;
            }
            const known = try w.knownValue(item);
            if (known) |value| {
                var number = value.number;
                if (rgb) {
                    if (value.percent) number *= 2.55;
                    number = std.math.clamp(number, 0, 255);
                }
                if (hsl_like and index == 0 and value.angle) number = colour.normalizeHue(number);
                // hsl()'s saturation is never below 0.
                if (hsl_like and index == 1 and !eql(name, "hwb")) number = @max(number, 0);
                try values_module.writeColourNumber(w.out, number);
            } else try w.component(item, &.{});
            index += 1;
        }
        if (alpha_at) |item| {
            const known = try w.knownValue(item);
            const write_it = if (known) |value| (if (value.percent) value.number / 100 else value.number) != 1 else true;
            if (write_it) {
                try w.out.writeAll(" / ");
                if (known) |value| {
                    try values_module.writeColourNumber(w.out, std.math.clamp(if (value.percent) value.number / 100 else value.number, 0, 1));
                } else try w.component(item, &.{});
            }
        }
        try w.out.writeByte(')');
    }

    const Known = struct { number: f64, percent: bool = false, angle: bool = false };

    /// A component's value if the sheet knows it.
    fn knownValue(w: *ColourWriter, at: u32) Error!?Known {
        const token = w.values.items()[at];
        switch (token.kind) {
            .number => return .{ .number = token.number },
            .percentage => return .{ .number = token.number, .percent = true },
            .dimension => return .{ .number = colour.degrees(token.number, w.values.string(token.value)) orelse token.number, .angle = true },
            .function => {
                var tree: calc.Tree = .{};
                defer tree.deinit(w.memory);
                for ([_]values_module.Want{ .{ .percent = true }, .{ .base = .angle } }) |want| {
                    const parsed = try calc.parse(&tree, w.memory, w.values, at, .{ .want = want }) orelse continue;
                    const value = calc.numeric(&tree, parsed.root) orelse return null;
                    return .{ .number = if (std.math.isNan(value.number)) 0 else value.number, .percent = value.unit == .percent, .angle = value.unit == .deg };
                }
                return null;
            },
            else => return null,
        }
    }

    /// `color-mix()`: its method, then its colours, the shares made
    /// whole as CSS Color 5 serializes them.
    fn mix(w: *ColourWriter, at: u32) Error!void {
        const values = w.values;
        try w.out.writeAll("color-mix(");
        var cursor = syntax.Cursor.of(values, syntax.inside(values, at));
        cursor.skipWhitespace();
        if (cursor.kind() == .ident and eql(values.string(cursor.value().value), "in")) {
            var probe = cursor;
            const method = colour.readMethod(values, &probe) orelse return sourceText(w.out, values, .{ .start = at, .end = values.items()[at].end });
            cursor.skip();
            cursor.skipWhitespace();
            // oklab, which is mixed in when none is named, is not named.
            if (method.space != .oklab) {
                try w.out.writeAll("in ");
                try lowerCase(w.out, values.string(cursor.value().value));
                if (method.hue_given and method.hue != .shorter) {
                    try w.out.writeByte(' ');
                    try w.out.writeAll(@tagName(method.hue));
                    try w.out.writeAll(" hue");
                }
                try w.out.writeAll(", ");
            }
            cursor = probe;
        }
        // The colours and their shares.
        var colours: [16]u32 = undefined;
        var shares: [16]?u32 = undefined;
        var n: usize = 0;
        while (n < colours.len) {
            cursor.skipWhitespace();
            if (cursor.done()) break;
            shares[n] = null;
            colours[n] = 0;
            while (!cursor.done() and cursor.kind() != .comma) {
                const token = cursor.value();
                const is_share = token.kind == .percentage or (token.kind == .function and calc.isMathFunction(values.string(token.value)));
                if (is_share) shares[n] = cursor.at else colours[n] = cursor.at;
                cursor.skip();
                cursor.skipWhitespace();
            }
            n += 1;
            if (!cursor.done()) cursor.skip();
        }
        var plain = true;
        var given: f64 = 0;
        var missing: usize = 0;
        var known_shares: [16]f64 = undefined;
        for (shares[0..n], 0..) |share, i| {
            if (share) |s| {
                const token = values.items()[s];
                if (token.kind != .percentage) plain = false;
                known_shares[i] = token.number;
                given += token.number;
            } else missing += 1;
        }
        const any_given = missing < n;
        var write_shares = any_given;
        if (plain and any_given) {
            const rest = if (missing > 0) @max(100 - given, 0) / @as(f64, @floatFromInt(missing)) else 0;
            for (shares[0..n], 0..) |share, i| {
                if (share == null) known_shares[i] = rest;
            }
            const even = 100 / @as(f64, @floatFromInt(n));
            var all_even = true;
            for (known_shares[0..n]) |p| if (@abs(p - even) > 1e-9) {
                all_even = false;
            };
            write_shares = !all_even;
        }
        for (0..n) |i| {
            if (i > 0) try w.out.writeAll(", ");
            try w.colourAt(colours[i]);
            if (!write_shares) continue;
            if (plain) {
                try w.out.writeByte(' ');
                try values_module.writeColourNumber(w.out, known_shares[i]);
                try w.out.writeByte('%');
            } else if (shares[i]) |s| {
                try w.out.writeByte(' ');
                try w.component(s, &.{});
            }
        }
        try w.out.writeByte(')');
    }
};

/// Component values written as the sheet wrote them, white space at
/// the ends left off.
pub fn sourceText(out: *Writer, values: *const syntax.Values, range: syntax.Range) Error!void {
    var start = range.start;
    var end = range.end;
    const items = values.items();
    while (start < end and items[start].kind == .whitespace) start = items[start].end;
    if (start >= end) return;
    // The last value on the range's level.
    var last = start;
    var i = start;
    while (i < end) {
        if (items[i].kind != .whitespace) last = i;
        i = items[i].end;
    }
    end = last;
    return out.writeAll(values.text[items[start].from..items[end].to]);
}

// --- specified values -------------------------------------------------------------

const Context = struct {
    out: *Writer,
    memory: Memory,
    values: *const syntax.Values,
    store: *const grammar.Store,
    property: []const u8,
    /// A `||` group's parts written as they were written, not in the
    /// grammar's order (`paint-order`).
    keep_order: bool = false,
    /// Every leaf separated by a comma (`stroke-dasharray`).
    commas: bool = false,
    /// A line without names (`[]`) written: a subgrid's lines are
    /// counted by them; a grid's tracks' are left out (1.10).
    empty_names: bool = false,
    /// A percentage written as the number it is (`opacity: 50%` is 0.5).
    percent_as_number: bool = false,
    /// The function the values are in, if they are in one.
    function: []const u8 = "",
    /// A keyword outside functions left out (a basic shape's
    /// `border-box`, the box it is on anyway).
    drop_word: ?[]const u8 = null,
    /// Keywords left out where they are (`border-shape`'s boxes where
    /// they are the default, since 1.43).
    drop_at: [2]?*const Match = .{ null, null },
    /// In a radial gradient's arguments before its first comma, and
    /// whether they give it a size.
    radial_head: bool = false,
    radial_sized: bool = false,
    /// What was last written: nothing, a separator, or a value.
    last: enum { nothing, separator, value } = .nothing,

    fn space(context: *Context) Error!void {
        if (context.last == .value) try context.out.writeByte(' ');
        context.last = .value;
    }

    /// `counter()` and `counters()` as Chrome 159 writes them back (since
    /// 1.41): `counters()` of an empty separator as `counter()`, the
    /// default style `decimal` left out, a predefined style's name in
    /// lower case and a page's as written.
    fn counterFunction(context: *Context, matches: []const Match, i: usize) Error!void {
        const inner = matches[i + 1 ..][0..matches[i].inner];
        var name: ?usize = null;
        var separator: ?[]const u8 = null;
        var style: ?usize = null;
        var k: usize = 0;
        while (k < inner.len) {
            const m = inner[k];
            if (m.role == .function) {
                style = k;
                k += 1 + m.inner;
                continue;
            }
            if (m.role == .leaf) {
                const token = context.values.items()[m.start];
                if (token.kind == .string) {
                    separator = context.values.string(token.value);
                } else if (name == null) name = k else style = k;
            }
            k += 1;
        }
        const several = separator != null and separator.?.len > 0;
        try context.space();
        try context.out.writeAll(if (several) "counters(" else "counter(");
        if (name) |at| try context.leaf(inner[at]);
        if (several) {
            try context.out.writeAll(", ");
            try string(context.out, separator.?);
        }
        if (style) |at| {
            const m = inner[at];
            if (m.role == .function) {
                try context.out.writeAll(", ");
                const outer = context.function;
                context.last = .nothing;
                try context.one(matches, i + 1 + at);
                context.function = outer;
            } else if (m.node.kind == .keyword) {
                try context.out.writeAll(", ");
                try lowerCase(context.out, m.node.text);
            } else {
                const written = context.values.string(context.values.items()[m.start].value);
                if (!std.ascii.eqlIgnoreCase(written, "decimal")) {
                    try context.out.writeAll(", ");
                    try identifier(context.out, counter_styles.canonical(written));
                }
            }
        }
        try context.out.writeByte(')');
        context.last = .value;
    }

    /// The matches from `from` to `to`, each at their level.
    fn range(context: *Context, matches: []const Match, from: usize, to: usize) Error!void {
        var i = from;
        while (i < to) {
            const match = matches[i];
            const inner: usize = switch (match.role) {
                .function, .property, .group, .part => match.inner,
                else => 0,
            };
            try context.one(matches, i);
            i += 1 + inner;
        }
    }

    fn one(context: *Context, matches: []const Match, i: usize) Error!void {
        const match = matches[i];
        switch (match.role) {
            .leaf => {
                // What is the default left out: ray()'s `closest-side`, a
                // radial gradient's `ellipse`, `farthest-corner`, and
                // `circle` with a radius.
                if (eql(context.function, "ray") and isWord(match, "closest-side")) return;
                // symbols()'s `symbolic`, as Chrome 159 leaves it out
                // (since 1.41).
                if (eql(context.function, "symbols") and isWord(match, "symbolic")) return;
                if (context.radial_head and isRadial(context.function)) {
                    if (isWord(match, "ellipse") or isWord(match, "farthest-corner")) return;
                    if (isWord(match, "circle") and context.radial_sized) return;
                }
                if (context.drop_word) |w| {
                    if (context.function.len == 0 and isWord(match, w)) return;
                }
                for (context.drop_at) |at| if (at == &matches[i]) return;
                if (context.commas and context.last == .value) {
                    try context.out.writeAll(", ");
                    context.last = .separator;
                }
                try context.space();
                // An item a shorthand gave no value: the initial one.
                if (match.node == &grammar.initial_item) {
                    const p = properties.get(properties.lookup(context.property) orelse return);
                    return context.out.writeAll(p.initial);
                }
                try context.leaf(match);
            },
            .separator => {
                if (context.commas) return;
                const is_comma = match.node.kind == .repeat or match.node.text[0] == ',';
                if (is_comma and isRadial(context.function)) context.radial_head = false;
                // A function's arguments all left out before it.
                if (context.last == .nothing and context.function.len > 0) return;
                try context.out.writeAll(if (is_comma) ", " else " / ");
                context.last = .separator;
            },
            .function => {
                if (match.node.text[0] == '[') {
                    // A line's names.
                    if (match.inner == 0 and !context.empty_names) return;
                    try context.space();
                    try context.out.writeByte('[');
                    context.last = .nothing;
                    try context.range(matches, i + 1, i + 1 + match.inner);
                    try context.out.writeByte(']');
                    context.last = .value;
                    return;
                }
                if (eql(match.node.text, "counter") or eql(match.node.text, "counters")) return context.counterFunction(matches, i);
                // As the grammar writes it: `translateX` as CSS Transforms
                // names it, the rest in lower case.
                try context.space();
                try context.out.writeAll(match.node.text);
                try context.out.writeByte('(');
                context.last = .nothing;
                const outer = context.function;
                const outer_head = context.radial_head;
                const outer_sized = context.radial_sized;
                context.function = match.node.text;
                context.radial_head = isRadial(match.node.text);
                if (context.radial_head) context.radial_sized = radialSized(matches[i + 1 ..][0..match.inner]);
                if (isShapeFunction(match.node.text)) {
                    try context.shapeArguments(matches, i + 1, i + 1 + match.inner, match.node.text);
                } else if (isRoundedBox(match.node.text)) {
                    try context.roundedBoxArguments(matches, i + 1, i + 1 + match.inner);
                } else if (eql(match.node.text, "shape")) {
                    try context.shapeCommandArguments(matches, i + 1, i + 1 + match.inner);
                } else try context.range(matches, i + 1, i + 1 + match.inner);
                context.function = outer;
                context.radial_head = outer_head;
                context.radial_sized = outer_sized;
                try context.out.writeByte(')');
                context.last = .value;
            },
            .property, .part => try context.range(matches, i + 1, i + 1 + match.inner),
            .group => {
                // The parts, in the grammar's order unless kept as written.
                var parts: [32]usize = undefined;
                var n: usize = 0;
                var j = i + 1;
                const end = i + 1 + match.inner;
                while (j < end) {
                    if (n < parts.len) {
                        parts[n] = j;
                        n += 1;
                    }
                    j += 1 + matches[j].inner;
                }
                if (!context.keep_order) {
                    // Parts alike keep the order they were written in.
                    context.memory.sort(usize, parts[0..n], matches, struct {
                        fn less(list: []const Match, a: usize, b: usize) bool {
                            return list[a].payload < list[b].payload or (list[a].payload == list[b].payload and a < b);
                        }
                    }.less);
                }
                for (parts[0..n]) |part| try context.one(matches, part);
            },
        }
    }

    /// The arguments of `circle()`, `ellipse()`, `polygon()` or `path()`
    /// as CSS Shapes writes them: what is the default left out
    /// (`closest-side`, `nonzero`, `round 0`), a position of one value
    /// with `center` as its other, its horizontal part first.
    fn shapeArguments(context: *Context, matches: []const Match, from: usize, to: usize, function: []const u8) Error!void {
        // The leaves and separators, at any depth.
        var items: [64]usize = undefined;
        var n: usize = 0;
        for (from..to) |i| {
            if (matches[i].role != .leaf and matches[i].role != .separator) continue;
            if (n == items.len) return context.range(matches, from, to);
            items[n] = i;
            n += 1;
        }
        const list = items[0..n];
        var k: usize = 0;
        if (eql(function, "circle") or eql(function, "ellipse")) {
            var radii: usize = 0;
            var all_closest = true;
            while (k + radii < list.len and !isWord(matches[list[k + radii]], "at")) : (radii += 1) {
                if (!isWord(matches[list[k + radii]], "closest-side")) all_closest = false;
            }
            if (!all_closest) for (list[k..][0..radii]) |i| try context.one(matches, i);
            k += radii;
            if (k < list.len) {
                try context.one(matches, list[k]);
                k += 1;
                try context.position(matches, list[k..]);
            }
            return;
        }
        // polygon() and path(): the fill rule and polygon()'s round.
        var wrote = false;
        if (k < list.len and (isWord(matches[list[k]], "nonzero") or isWord(matches[list[k]], "evenodd"))) {
            if (isWord(matches[list[k]], "evenodd")) {
                try context.one(matches, list[k]);
                wrote = true;
            }
            k += 1;
        }
        if (k + 1 < list.len and isWord(matches[list[k]], "round")) {
            const radius = matches[list[k + 1]];
            const zero = !radius.is_calc and context.values.items()[radius.start].number == 0;
            if (!zero) {
                try context.one(matches, list[k]);
                try context.one(matches, list[k + 1]);
                wrote = true;
            }
            k += 2;
        }
        if (k < list.len and matches[list[k]].role == .separator and k > 0) {
            if (wrote) try context.one(matches, list[k]);
            k += 1;
        }
        for (list[k..]) |i| try context.one(matches, i);
    }

    /// `shape()`'s arguments as CSS Shapes writes them: `nonzero`,
    /// `small`, `ccw`, `rotate 0deg` and a control point's default
    /// anchor (`origin` after `to`, `start` after `by`) left out, each
    /// position with two values, the horizontal first.
    fn shapeCommandArguments(context: *Context, matches: []const Match, from: usize, to: usize) Error!void {
        var items: [256]usize = undefined;
        var n: usize = 0;
        for (from..to) |i| {
            if (matches[i].role != .leaf and matches[i].role != .separator) continue;
            if (n == items.len) return context.range(matches, from, to);
            items[n] = i;
            n += 1;
        }
        const list = items[0..n];
        var k: usize = 0;
        if (n > 0 and isWord(matches[list[0]], "nonzero")) k = 1;
        var by = false;
        var line = false;
        // After `with`, before the next comma: a `/` is followed by the
        // second control point.
        var with = false;
        while (k < n) {
            const m = matches[list[k]];
            if (m.role == .separator) {
                const slash = m.node.kind != .repeat and m.node.text.len > 0 and m.node.text[0] == '/';
                try context.one(matches, list[k]);
                k += 1;
                if (with and slash) k = try context.point(matches, list, k, by);
                if (!slash) with = false;
                continue;
            }
            if (m.role != .leaf or m.node.kind != .keyword) {
                try context.one(matches, list[k]);
                k += 1;
                continue;
            }
            const next: ?Match = if (k + 1 < n) matches[list[k + 1]] else null;
            if (isWord(m, "of")) {
                // `arc`'s radii, then its sweep, size and rotation in the
                // grammar's order, the defaults left out.
                try context.one(matches, list[k]);
                k += 1;
                var cw: ?usize = null;
                var large: ?usize = null;
                var rotate: ?usize = null;
                while (k < n and matches[list[k]].role != .separator) : (k += 1) {
                    const a = matches[list[k]];
                    if (isWord(a, "cw")) {
                        cw = list[k];
                    } else if (isWord(a, "large")) {
                        large = list[k];
                    } else if (isWord(a, "rotate")) {
                        rotate = k;
                    } else if (a.node.kind != .keyword and rotate == null) try context.one(matches, list[k]);
                }
                if (cw) |i| try context.one(matches, i);
                if (large) |i| try context.one(matches, i);
                if (rotate) |r| if (r + 1 < n) {
                    const angle = matches[list[r + 1]];
                    const zero = !angle.is_calc and context.values.items()[angle.start].number == 0;
                    if (!zero) {
                        try context.one(matches, list[r]);
                        try context.one(matches, list[r + 1]);
                    }
                };
            } else if (isWord(m, "from") and next != null and (isWord(next.?, "start") or isWord(next.?, "end") or isWord(next.?, "origin"))) {
                // A control point's anchor.
                if (!isWord(next.?, if (by) "start" else "origin")) {
                    try context.one(matches, list[k]);
                    try context.one(matches, list[k + 1]);
                }
                k += 2;
            } else if (isWord(m, "by")) {
                by = true;
                try context.one(matches, list[k]);
                k += 1;
            } else if (isWord(m, "from") or isWord(m, "to") or isWord(m, "with")) {
                if (isWord(m, "to")) by = false;
                if (isWord(m, "with")) with = true;
                try context.one(matches, list[k]);
                k += 1;
                // The position after it, unless an `hline` or `vline`'s
                // one coordinate or a `by` command's pair.
                k = try context.point(matches, list, k, line or (by and !isWord(m, "from")));
            } else {
                for ([_][]const u8{ "move", "line", "hline", "vline", "curve", "smooth", "arc", "close" }) |verb| {
                    if (isWord(m, verb)) {
                        by = false;
                        line = isWord(m, "hline") or isWord(m, "vline");
                    }
                }
                try context.one(matches, list[k]);
                k += 1;
            }
        }
    }

    /// The leaves of a point in `shape()` from `list[k]`: a position
    /// written with two values, or - `as_written` - as they are; the
    /// index after them.
    fn point(context: *Context, matches: []const Match, list: []const usize, k: usize, as_written: bool) Error!usize {
        var end = k;
        while (end < list.len and matches[list[end]].role == .leaf and
            (matches[list[end]].node.kind != .keyword or isPositionWord(matches[list[end]]))) end += 1;
        if (as_written) {
            for (list[k..end]) |i| try context.one(matches, i);
        } else if (end > k) try context.position(matches, list[k..end]);
        return end;
    }

    /// The arguments of `inset()`, `rect()` or `xywh()`: `round` with
    /// corners of 0 left out.
    fn roundedBoxArguments(context: *Context, matches: []const Match, from: usize, to: usize) Error!void {
        var round: ?usize = null;
        var zero = true;
        for (from..to) |i| {
            const m = matches[i];
            if (round == null) {
                if (isWord(m, "round")) round = i;
                continue;
            }
            if (m.role == .separator) zero = false;
            if (m.role != .leaf) continue;
            if (m.is_calc or m.node.kind == .keyword or context.values.items()[m.start].number != 0) zero = false;
        }
        const r = round orelse return context.range(matches, from, to);
        if (!zero) return context.range(matches, from, to);
        // The values before `round`, each at its level.
        var i = from;
        while (i < r) {
            const m = matches[i];
            switch (m.role) {
                .leaf, .separator, .function => {
                    try context.one(matches, i);
                    i += 1 + innerOf(m);
                },
                else => i += 1,
            }
        }
    }

    /// A `<position>`'s leaves, horizontal first, a single one with
    /// `center` (CSS Values 4 §8.3's serialization).
    fn position(context: *Context, matches: []const Match, list: []const usize) Error!void {
        const vertical = struct {
            fn is(m: Match) bool {
                return isWord(m, "top") or isWord(m, "bottom");
            }
            fn horizontal(m: Match) bool {
                return isWord(m, "left") or isWord(m, "right");
            }
        };
        switch (list.len) {
            1 => {
                const m = matches[list[0]];
                if (vertical.is(m)) {
                    try context.word("center");
                    try context.one(matches, list[0]);
                } else {
                    try context.one(matches, list[0]);
                    try context.word("center");
                }
            },
            2 => {
                const a = matches[list[0]];
                const b = matches[list[1]];
                const both_words = a.node.kind == .keyword and b.node.kind == .keyword;
                if (both_words and (vertical.is(a) or vertical.horizontal(b))) {
                    try context.one(matches, list[1]);
                    try context.one(matches, list[0]);
                } else for (list) |i| try context.one(matches, i);
            },
            4 => if (vertical.is(matches[list[0]])) {
                for ([_]usize{ 2, 3, 0, 1 }) |j| try context.one(matches, list[j]);
            } else for (list) |i| try context.one(matches, i),
            else => for (list) |i| try context.one(matches, i),
        }
    }

    fn word(context: *Context, text: []const u8) Error!void {
        try context.space();
        try context.out.writeAll(text);
    }

    fn leaf(context: *Context, match: Match) Error!void {
        const out = context.out;
        const values = context.values;
        const node = match.node;
        if (node.kind == .keyword) return lowerCase(out, node.text);
        if (match.is_calc) return calc.writeWith(out, &context.store.tree, match.payload, values);
        const token = values.items()[match.start];
        // Filter Effects' amounts above 100% are 100%; a hue turned by 0
        // is turned by 0deg.
        const amount = context.function.len > 0 and (eql(context.function, "grayscale") or eql(context.function, "invert") or
            eql(context.function, "opacity") or eql(context.function, "sepia"));
        // A transform's angle of 0 is 0deg, and a scale's percentage a
        // number (CSS Transforms 2).
        const zero_angle = node.low == 0 and node.high == 0 and (startsWith(context.function, "rotate") or startsWith(context.function, "skew"));
        const scale = startsWith(context.function, "scale");
        switch (node.basic) {
            .number, .integer => {
                if (amount) return values_module.writeNumber(out, @min(token.number, 1));
                // An integer past an i32's range is its end, as Blink keeps
                // it (`z-index: 2147483648` is 2147483647; 1.26).
                if (node.basic == .integer) return values_module.writeInteger(out, token.number);
                if (eql(context.function, "hue-rotate") or zero_angle) {
                    try values_module.writeNumber(out, token.number);
                    return out.writeAll("deg");
                }
                return values_module.writeNumber(out, token.number);
            },
            .percentage => {
                if (context.percent_as_number or scale) return values_module.writeNumber(out, token.number / 100);
                try values_module.writeNumber(out, if (amount) @min(token.number, 100) else token.number);
                return out.writeByte('%');
            },
            .length, .length_percentage, .angle, .angle_percentage, .time, .frequency, .resolution, .flex => {
                if (token.kind == .percentage) {
                    try values_module.writeNumber(out, token.number);
                    return out.writeByte('%');
                }
                if (token.kind == .number) {
                    try values_module.writeNumber(out, token.number);
                    return out.writeAll("px");
                }
                const unit = values_module.unitOf(values.string(token.value)) orelse return sourceText(out, values, .{ .start = match.start, .end = match.end });
                return values_module.writeDimension(out, token.number, unit);
            },
            .colour => {
                var writer = ColourWriter{ .out = out, .memory = context.memory, .values = values };
                return writer.colourAt(match.start);
            },
            .string, .opentype_tag => {
                if (isAreas(context.property)) return areaString(out, values.string(token.value));
                // A picture of `cursor`'s `image-set()` named by a string
                // is written as its address (CSS UI 4).
                if (eql(context.property, "cursor")) return url(out, values.string(token.value));
                return string(out, values.string(token.value));
            },
            .url => return url(out, grammar.urlText(values, match.start)),
            .custom_ident, .dashed_ident, .ident => {
                // A predefined counter style's name in lower case, as
                // Chrome 159 writes it (since 1.41).
                if (node.basic == .custom_ident and (eql(context.property, "list-style-type") or eql(context.property, "list-style")))
                    return identifier(out, counter_styles.canonical(values.string(token.value)));
                return identifier(out, values.string(token.value));
            },
            .family_name => {
                if (token.kind == .string) return familyName(out, values.string(token.value));
                // Words: each as a name, one space between.
                var cursor = syntax.Cursor.of(values, .{ .start = match.start, .end = match.end });
                var first = true;
                while (true) {
                    cursor.skipWhitespace();
                    if (cursor.done()) break;
                    if (!first) try out.writeByte(' ');
                    first = false;
                    try identifier(out, values.string(cursor.value().value));
                    cursor.skip();
                }
            },
        }
    }
};

/// The keywords of a value, in order (for the properties whose values
/// are written in a form of their own).
fn keywords(matches: []const Match, list: *[8][]const u8) usize {
    var n: usize = 0;
    for (matches) |match| {
        if (match.role != .leaf or match.node.kind != .keyword) continue;
        if (n < list.len) {
            list[n] = match.node.text;
            n += 1;
        }
    }
    return n;
}

fn has(list: []const []const u8, word: []const u8) bool {
    for (list) |item| if (std.ascii.eqlIgnoreCase(item, word)) return true;
    return false;
}

/// `display` as CSS Display 3 writes it: the shortest form that means
/// the same.
fn display(out: *Writer, matches: []const Match) Error!bool {
    var list: [8][]const u8 = undefined;
    const words = list[0..keywords(matches, &list)];
    if (words.len == 0) return false;
    const outsides = [_][]const u8{ "block", "inline", "run-in" };
    const insides = [_][]const u8{ "flow", "flow-root", "table", "flex", "grid", "ruby", "math" };
    var outside: ?[]const u8 = null;
    var inside: ?[]const u8 = null;
    var list_item = false;
    for (words) |word| {
        if (has(&outsides, word)) {
            outside = word;
        } else if (has(&insides, word)) {
            inside = word;
        } else if (std.ascii.eqlIgnoreCase(word, "list-item")) {
            list_item = true;
        } else return false;
    }
    const in = inside orelse "flow";
    const is_ruby_or_math = std.ascii.eqlIgnoreCase(in, "ruby") or std.ascii.eqlIgnoreCase(in, "math");
    const outer = outside orelse if (is_ruby_or_math) "inline" else "block";
    const block = std.ascii.eqlIgnoreCase(outer, "block");
    const inline_ = std.ascii.eqlIgnoreCase(outer, "inline");
    const flow = std.ascii.eqlIgnoreCase(in, "flow");
    if (list_item) {
        if (!block) {
            try lowerCase(out, outer);
            try out.writeByte(' ');
        }
        if (!flow) {
            try lowerCase(out, in);
            try out.writeByte(' ');
        }
        try out.writeAll("list-item");
        return true;
    }
    if (flow) {
        try lowerCase(out, outer);
        return true;
    }
    if (inline_) {
        if (std.ascii.eqlIgnoreCase(in, "flow-root")) {
            try out.writeAll("inline-block");
        } else if (is_ruby_or_math) {
            try lowerCase(out, in);
        } else {
            try out.writeAll("inline-");
            try lowerCase(out, in);
        }
        return true;
    }
    if (block and !is_ruby_or_math) {
        try lowerCase(out, in);
        return true;
    }
    try lowerCase(out, outer);
    try out.writeByte(' ');
    try lowerCase(out, in);
    return true;
}

/// `flex-wrap` with `balance` (1.43) as Chrome 159 writes it back:
/// `wrap-reverse` first, `wrap`, which `balance` says anyway, not.
fn flexWrap(out: *Writer, matches: []const Match) Error!bool {
    var list: [8][]const u8 = undefined;
    const words = list[0..keywords(matches, &list)];
    if (!has(words, "balance")) return false;
    try out.writeAll(if (has(words, "wrap-reverse")) "wrap-reverse balance" else "balance");
    return true;
}

/// `paint-order`: the fewest of its words that say the order, the rest
/// following in their usual order.
fn paintOrder(out: *Writer, matches: []const Match) Error!bool {
    var list: [8][]const u8 = undefined;
    const words = list[0..keywords(matches, &list)];
    if (words.len == 0 or std.ascii.eqlIgnoreCase(words[0], "normal")) return false;
    const usual = [_][]const u8{ "fill", "stroke", "markers" };
    var order: [3][]const u8 = undefined;
    var n: usize = 0;
    for (words) |word| {
        order[n] = word;
        n += 1;
    }
    for (usual) |word| {
        if (!has(order[0..n], word)) {
            order[n] = word;
            n += 1;
        }
    }
    // The shortest start after which the rest is in the usual order.
    var keep: usize = 1;
    while (keep < 3) : (keep += 1) {
        var in_order = true;
        var last: usize = 0;
        for (order[keep..3]) |word| {
            const at = for (usual, 0..) |u, i| {
                if (std.ascii.eqlIgnoreCase(u, word)) break i;
            } else 0;
            if (at < last) in_order = false;
            last = at;
        }
        if (in_order) break;
    }
    for (order[0..keep], 0..) |word, i| {
        if (i > 0) try out.writeByte(' ');
        try lowerCase(out, word);
    }
    return true;
}

/// The properties that take an opacity: a number, or a percentage that
/// is written as one.
fn isOpacity(name: []const u8) bool {
    for ([_][]const u8{ "opacity", "fill-opacity", "stroke-opacity", "flood-opacity", "stop-opacity", "shape-image-threshold" }) |known| {
        if (std.mem.eql(u8, name, known)) return true;
    }
    return false;
}

/// `counter-reset`, `counter-set` and `counter-increment`: each counter
/// with its integer, `default` where none is given (a `reversed()`
/// counter is left without one, to count down from its items).
fn counterList(out: *Writer, memory: Memory, values: *const syntax.Values, store: *const grammar.Store, name: []const u8, matches: []const Match, default: i32) Error!void {
    var context = Context{ .out = out, .memory = memory, .values = values, .store = store, .property = name };
    var i: usize = 0;
    var pending_default = false;
    while (i < matches.len) {
        const match = matches[i];
        switch (match.role) {
            .function => {
                if (pending_default) try writeDefault(&context, default);
                pending_default = false;
                try context.one(matches, i);
                i += 1 + match.inner;
                continue;
            },
            .leaf => {
                const is_integer = match.node.kind == .basic and match.node.basic == .integer;
                if (!is_integer and pending_default) try writeDefault(&context, default);
                pending_default = match.node.kind == .basic and match.node.basic == .custom_ident;
                try context.one(matches, i);
            },
            else => {},
        }
        i += 1;
    }
    if (pending_default) try writeDefault(&context, default);
}

fn writeDefault(context: *Context, default: i32) Error!void {
    try context.space();
    try context.out.print("{d}", .{default});
}

/// `transform-origin` of one value: the other written as `center`.
fn transformOrigin(out: *Writer, memory: Memory, values: *const syntax.Values, store: *const grammar.Store, name: []const u8, matches: []const Match) Error!bool {
    var leaves: usize = 0;
    var only: usize = 0;
    for (matches, 0..) |match, i| {
        if (match.role == .leaf) {
            leaves += 1;
            only = i;
        }
    }
    if (leaves != 1) return false;
    const match = matches[only];
    const vertical = match.node.kind == .keyword and (eql(match.node.text, "top") or eql(match.node.text, "bottom"));
    var context = Context{ .out = out, .memory = memory, .values = values, .store = store, .property = name };
    if (vertical) try out.writeAll("center ");
    try context.leaf(match);
    if (!vertical) try out.writeAll(" center");
    return true;
}

/// `background-size` and `background-repeat`, each item in its shortest
/// form as browsers write it: one size is `auto` down, two `auto`s are
/// one; two repeats alike are one, `repeat no-repeat` is `repeat-x` and
/// `no-repeat repeat` `repeat-y`.
fn backgroundItems(out: *Writer, memory: Memory, values: *const syntax.Values, store: *const grammar.Store, name: []const u8, matches: []const Match) Error!void {
    const size = std.mem.endsWith(u8, name, "-size");
    var context = Context{ .out = out, .memory = memory, .values = values, .store = store, .property = name };
    var from: usize = 0;
    var i: usize = 0;
    while (true) : (i += 1) {
        const end = i == matches.len;
        if (!end and matches[i].role != .separator) continue;
        const item = matches[from..i];
        if (from > 0) try out.writeAll(", ");
        context.last = .nothing;
        if (item.len == 1 and size and item[0].node.kind != .keyword) {
            try context.one(item, 0);
            try out.writeAll(" auto");
        } else if (item.len == 2 and item[0].node.kind == .keyword and item[1].node.kind == .keyword) {
            const a = item[0].node.text;
            const b = item[1].node.text;
            if (std.ascii.eqlIgnoreCase(a, b)) {
                try lowerCase(out, a);
            } else if (!size and eql(a, "repeat") and eql(b, "no-repeat")) {
                try out.writeAll("repeat-x");
            } else if (!size and eql(a, "no-repeat") and eql(b, "repeat")) {
                try out.writeAll("repeat-y");
            } else try context.range(item, 0, item.len);
        } else try context.range(item, 0, item.len);
        if (end) break;
        from = i + 1;
    }
}

fn isRadial(name: []const u8) bool {
    return eql(name, "radial-gradient") or eql(name, "repeating-radial-gradient");
}

/// Whether a radial gradient's arguments give its size: a length before
/// `at` and the first comma.
fn radialSized(inner: []const Match) bool {
    for (inner) |m| {
        if (m.role == .separator or isWord(m, "at")) return false;
        if (m.role == .leaf and m.node.kind != .keyword) return true;
    }
    return false;
}

fn isPositionWord(m: Match) bool {
    for ([_][]const u8{ "left", "right", "top", "bottom", "center" }) |w| {
        if (isWord(m, w)) return true;
    }
    return false;
}

fn isRoundedBox(name: []const u8) bool {
    for ([_][]const u8{ "inset", "rect", "xywh" }) |known| {
        if (std.ascii.eqlIgnoreCase(name, known)) return true;
    }
    return false;
}

fn innerOf(m: Match) usize {
    return switch (m.role) {
        .function, .property, .group, .part => m.inner,
        else => 0,
    };
}

fn isShapeFunction(name: []const u8) bool {
    for ([_][]const u8{ "circle", "ellipse", "polygon", "path" }) |known| {
        if (std.ascii.eqlIgnoreCase(name, known)) return true;
    }
    return false;
}

fn isWord(m: Match, text: []const u8) bool {
    return m.role == .leaf and m.node.kind == .keyword and std.ascii.eqlIgnoreCase(m.node.text, text);
}

/// `overflow-clip-margin`: the box unless it is `padding-box`, then the
/// length - left out where it is a written 0 after another box, written
/// 0px where nothing else is.
fn overflowClipMargin(out: *Writer, memory: Memory, values: *const syntax.Values, store: *const grammar.Store, name: []const u8, matches: []const Match) Error!bool {
    var box: ?usize = null;
    var length: ?usize = null;
    for (matches, 0..) |m, i| {
        if (m.role != .leaf) continue;
        if (m.node.kind == .keyword) box = i else length = i;
    }
    var context = Context{ .out = out, .memory = memory, .values = values, .store = store, .property = name };
    const padding = if (box) |b| isWord(matches[b], "padding-box") else true;
    if (!padding) try context.range(matches, box.?, box.? + 1);
    if (length) |l| {
        const zero = !matches[l].is_calc and values.items()[matches[l].start].number == 0;
        if (padding or !zero) try context.range(matches, l, l + 1);
    } else if (padding) try out.writeAll("0px");
    return true;
}

/// `aspect-ratio`: `auto` first, and a ratio of one number as that
/// number over 1, as CSS Sizing 4 writes it; false for `auto` alone.
fn aspectRatio(out: *Writer, memory: Memory, values: *const syntax.Values, store: *const grammar.Store, name: []const u8, matches: []const Match) Error!bool {
    var auto = false;
    var numbers: [2]usize = undefined;
    var count: usize = 0;
    for (matches, 0..) |m, i| {
        if (m.node.kind == .keyword and std.ascii.eqlIgnoreCase(m.node.text, "auto")) {
            auto = true;
        } else if (m.node.kind == .basic and m.node.basic == .number) {
            if (count == numbers.len) return false;
            numbers[count] = i;
            count += 1;
        }
    }
    if (count == 0) return false;
    var context = Context{ .out = out, .memory = memory, .values = values, .store = store, .property = name };
    if (auto) try out.writeAll("auto ");
    try context.range(matches, numbers[0], numbers[0] + 1);
    // The context puts a space before what it writes after its first.
    try out.writeAll(" /");
    if (count == 2) try context.range(matches, numbers[1], numbers[1] + 1) else try out.writeAll(" 1");
    return true;
}

/// `mask-position`, `object-position`, `offset-position`,
/// `offset-anchor` and `perspective-origin`: each position as CSS Values
/// 4 writes it - one value with `center` as its other, the horizontal
/// first.
fn positionItems(out: *Writer, memory: Memory, values: *const syntax.Values, store: *const grammar.Store, name: []const u8, matches: []const Match) Error!void {
    var context = Context{ .out = out, .memory = memory, .values = values, .store = store, .property = name };
    var from: usize = 0;
    var i: usize = 0;
    while (true) : (i += 1) {
        const end = i == matches.len;
        if (!end and matches[i].role != .separator) continue;
        if (from > 0) {
            try out.writeAll(", ");
            context.last = .nothing;
        }
        var leaves: [4]usize = undefined;
        var n: usize = 0;
        var plain = true;
        for (matches[from..i], from..) |m, j| {
            if (m.role != .leaf) continue;
            if (m.node == &grammar.initial_item or isWord(m, "normal") or isWord(m, "auto") or n == leaves.len) {
                plain = false;
                continue;
            }
            leaves[n] = j;
            n += 1;
        }
        if (plain and n > 0) try context.position(matches, leaves[0..n]) else try context.range(matches, from, i);
        if (end) break;
        from = i + 1;
    }
}

/// `rotate`: an axis along x, y or z by its letter - z left out -, the
/// angle turned the other way for an axis pointing back (CSS Transforms
/// 2 §5); false for what is written as it is.
fn rotateValue(out: *Writer, values: *const syntax.Values, matches: []const Match) Error!bool {
    var numbers: [3]f64 = undefined;
    var n: usize = 0;
    var axis: ?[]const u8 = null;
    var angle: ?Match = null;
    for (matches) |m| {
        if (m.role != .leaf) continue;
        if (m.node.kind == .keyword) {
            if (isWord(m, "none")) return false;
            axis = m.node.text;
        } else if (m.node.basic == .number) {
            if (m.is_calc or n == numbers.len) return false;
            numbers[n] = values.items()[m.start].number;
            n += 1;
        } else angle = m;
    }
    const a = angle orelse return false;
    if (a.is_calc) return false;
    var letter: ?[]const u8 = null;
    var back = false;
    if (n == 3) {
        const x = numbers[0];
        const y = numbers[1];
        const z = numbers[2];
        if (y == 0 and z == 0 and x != 0) {
            letter = "x";
            back = x < 0;
        } else if (x == 0 and z == 0 and y != 0) {
            letter = "y";
            back = y < 0;
        } else if (x == 0 and y == 0 and z != 0) {
            back = z < 0;
        } else return false;
    } else if (axis) |w| {
        if (!std.ascii.eqlIgnoreCase(w, "z")) letter = w;
    }
    const token = values.items()[a.start];
    const unit = if (token.kind == .dimension) values_module.unitOf(values.string(token.value)) orelse return false else return false;
    if (letter) |l| {
        try lowerCase(out, l);
        try out.writeByte(' ');
    }
    try values_module.writeDimension(out, if (back) -token.number else token.number, unit);
    return true;
}

/// `scale`: percentages as numbers, a z of 1 left out, a y the same as
/// x too.
fn scaleValue(out: *Writer, values: *const syntax.Values, matches: []const Match) Error!bool {
    var list: [3]f64 = undefined;
    var n: usize = 0;
    for (matches) |m| {
        if (m.role != .leaf) continue;
        if (m.node.kind == .keyword or m.is_calc or n == list.len) return false;
        const token = values.items()[m.start];
        list[n] = if (token.kind == .percentage) token.number / 100 else token.number;
        n += 1;
    }
    if (n == 0) return false;
    if (n == 3 and list[2] == 1) n = 2;
    if (n == 2 and list[1] == list[0]) n = 1;
    for (list[0..n], 0..) |v, i| {
        if (i > 0) try out.writeByte(' ');
        try values_module.writeNumber(out, v);
    }
    return true;
}

/// `hyphenate-limit-chars`: a third value the same as the second left
/// out, as a missing third is the second; then a second `auto`, as a
/// missing second is (1.24).
fn limitChars(out: *Writer, memory: Memory, values: *const syntax.Values, store: *const grammar.Store, name: []const u8, matches: []const Match) Error!bool {
    var leaves: [3]usize = undefined;
    var n: usize = 0;
    for (matches, 0..) |m, i| {
        if (m.role != .leaf) continue;
        if (n == leaves.len) return false;
        leaves[n] = i;
        n += 1;
    }
    const same = struct {
        fn of(v: *const syntax.Values, a: Match, b: Match) bool {
            if (a.node.kind == .keyword or b.node.kind == .keyword) return a.node.kind == .keyword and b.node.kind == .keyword;
            if (a.is_calc or b.is_calc) return false;
            return v.items()[a.start].number == v.items()[b.start].number;
        }
    };
    if (n == 3 and same.of(values, matches[leaves[1]], matches[leaves[2]])) n = 2;
    if (n == 2 and matches[leaves[1]].node.kind == .keyword) n = 1;
    var context = Context{ .out = out, .memory = memory, .values = values, .store = store, .property = name };
    for (leaves[0..n]) |i| try context.one(matches, i);
    return true;
}

/// `translate`: a z of 0 left out, then a y of 0.
fn translateValue(out: *Writer, memory: Memory, values: *const syntax.Values, store: *const grammar.Store, name: []const u8, matches: []const Match) Error!bool {
    var leaves: [3]usize = undefined;
    var n: usize = 0;
    for (matches, 0..) |m, i| {
        if (m.role != .leaf) continue;
        if (m.node.kind == .keyword or n == leaves.len) return false;
        leaves[n] = i;
        n += 1;
    }
    const zero = struct {
        fn length(v: *const syntax.Values, m: Match) bool {
            if (m.is_calc) return false;
            const token = v.items()[m.start];
            return token.number == 0 and token.kind != .percentage;
        }
    };
    if (n == 3 and zero.length(values, matches[leaves[2]])) n = 2;
    if (n == 2 and zero.length(values, matches[leaves[1]])) n = 1;
    var context = Context{ .out = out, .memory = memory, .values = values, .store = store, .property = name };
    for (leaves[0..n]) |i| try context.one(matches, i);
    return true;
}

/// Whether a value has a function in it (a basic shape).
fn hasFunction(matches: []const Match) bool {
    for (matches) |m| if (m.role == .function) return true;
    return false;
}

/// The box alignment properties that take a `<baseline-position>`.
fn isBoxAlignment(name: []const u8) bool {
    for ([_][]const u8{ "align-content", "align-items", "align-self", "justify-items", "justify-self" }) |known| {
        if (std.mem.eql(u8, name, known)) return true;
    }
    return false;
}

/// `border-shape`'s boxes that are the default where they are, as Chrome
/// 159 leaves them out (since 1.43): one shape's `half-border-box`; of
/// two, the first's `border-box` and the second's `padding-box`.
fn borderShapeDefaults(matches: []const Match) [2]?*const Match {
    var functions: usize = 0;
    var k: usize = 0;
    while (k < matches.len) : (k += 1) {
        if (matches[k].role != .function) continue;
        functions += 1;
        k += matches[k].inner;
    }
    var out = [2]?*const Match{ null, null };
    var n: usize = 0;
    var i: usize = 0;
    while (i < matches.len) : (i += 1) {
        const m = matches[i];
        if (m.role == .function) {
            n += 1;
            i += m.inner;
            continue;
        }
        if (m.role != .leaf or m.node.kind != .keyword or n == 0 or n > 2) continue;
        const default = if (functions == 1) "half-border-box" else if (n == 1) "border-box" else "padding-box";
        if (isWord(m, default)) out[n - 1] = &matches[i];
    }
    return out;
}

/// A keyword a value is written without where it says nothing: a basic
/// shape's `border-box`, the box it is on anyway; (1.21) emphasis
/// marks' `right`, the side they are on unless `left` is given, and
/// `filled` beside a shape, which is filled unless it is `open`; and
/// (1.27) a box alignment's `first`, `first baseline` being `baseline`.
fn droppedWord(name: []const u8, matches: []const Match) ?[]const u8 {
    if ((std.mem.eql(u8, name, "clip-path") or std.mem.eql(u8, name, "offset-path")) and hasFunction(matches)) return "border-box";
    if (std.mem.eql(u8, name, "text-emphasis-position")) return "right";
    // `first baseline` is `baseline` (since 1.27, as Chrome 158 writes
    // it).
    if (isBoxAlignment(name)) return "first";
    if (std.mem.eql(u8, name, "text-emphasis-style")) {
        var list: [8][]const u8 = undefined;
        if (keywords(matches, &list) == 2) return "filled";
    }
    return null;
}

/// A longhand's specified value written back.
/// `position-try-fallbacks`' options as Chrome 159 writes them back
/// (1.42): a name before its tactics, the tactics as written, an area as
/// `position-area`'s; false for `none`.
fn tryFallbacks(out: *Writer, values: *const syntax.Values, matches: []const Match) Error!bool {
    var first = true;
    var i: usize = 0;
    while (i < matches.len) {
        var end = i;
        while (end < matches.len and matches[end].role != .separator) end += 1;
        const option = matches[i..end];
        var name: ?[]const u8 = null;
        var tactics: usize = 0;
        for (option) |m| {
            if (m.role != .leaf) continue;
            if (m.node.kind == .keyword) {
                if (std.ascii.eqlIgnoreCase(m.node.text, "none")) return false;
                if (anchors.tacticOf(m.node.text) != 0) tactics += 1;
            } else if (m.node.kind == .basic) name = values.string(values.items()[m.start].value);
        }
        if (!first) try out.writeAll(", ");
        first = false;
        const area = anchors.areaOf(option);
        if (area.first != .none and tactics == 0 and name == null) {
            try anchors.writeArea(out, anchors.specifiedOf(area.first, area.second));
        } else {
            var any = false;
            if (name) |n| {
                try identifier(out, n);
                any = true;
            }
            for (option) |m| {
                if (m.role != .leaf or m.node.kind != .keyword or anchors.tacticOf(m.node.text) == 0) continue;
                if (any) try out.writeByte(' ');
                try lowerCase(out, m.node.text);
                any = true;
            }
        }
        i = end + 1;
    }
    return !first;
}

pub fn specified(out: *Writer, memory: Memory, values: *const syntax.Values, store: *const grammar.Store, property: properties.Id, value: properties.Specified) Error!void {
    const p = properties.get(property);
    switch (value) {
        .wide => |wide| return out.writeAll(grammar.wide_keywords[@intFromEnum(wide)]),
        .initial => return out.writeAll(p.initial),
        .pending => |pending| return sourceText(out, values, .{ .start = pending.start, .end = pending.end }),
        .matches => |run| {
            const matches = store.matches.items()[run.start..][0..run.count];
            const name = p.name;
            if (std.mem.eql(u8, name, "display")) {
                if (try display(out, matches)) return;
            } else if (std.mem.eql(u8, name, "paint-order")) {
                if (try paintOrder(out, matches)) return;
            } else if (std.mem.eql(u8, name, "flex-wrap")) {
                if (try flexWrap(out, matches)) return;
            } else if (std.mem.eql(u8, name, "position-area")) {
                // Its keywords as Chrome 159 writes them back (1.42).
                const area = anchors.areaOf(matches);
                if (area.first != .none) return anchors.writeArea(out, anchors.specifiedOf(area.first, area.second));
            } else if (std.mem.eql(u8, name, "position-try-fallbacks")) {
                if (try tryFallbacks(out, values, matches)) return;
            } else if (std.mem.eql(u8, name, "margin-trim")) {
                // Both block ends are `block`, as Chrome 159 writes them
                // back (1.43).
                var words: usize = 0;
                for (matches) |m| {
                    if (m.role == .leaf) words += 1;
                }
                if (words == 2) return out.writeAll("block");
            } else if (std.mem.eql(u8, name, "font-style")) {
                // `oblique 0deg` is `normal`.
                if (matches.len == 2 and matches[1].node.kind == .basic and !matches[1].is_calc and values.items()[matches[1].start].number == 0)
                    return out.writeAll("normal");
            } else if (std.mem.eql(u8, name, "font-size-adjust")) {
                // `ex-height` is the metric a value alone is of.
                if (matches.len >= 2 and matches[0].node.kind == .keyword and std.ascii.eqlIgnoreCase(matches[0].node.text, "ex-height")) {
                    var context = Context{ .out = out, .memory = memory, .values = values, .store = store, .property = name };
                    return context.range(matches, 1, matches.len);
                }
            } else if (std.mem.eql(u8, name, "counter-reset") or std.mem.eql(u8, name, "counter-set")) {
                return counterList(out, memory, values, store, name, matches, 0);
            } else if (std.mem.eql(u8, name, "counter-increment")) {
                return counterList(out, memory, values, store, name, matches, 1);
            } else if (std.mem.eql(u8, name, "transform-origin")) {
                if (try transformOrigin(out, memory, values, store, name, matches)) return;
            } else if (std.mem.eql(u8, name, "background-size") or std.mem.eql(u8, name, "background-repeat") or
                std.mem.eql(u8, name, "mask-size") or std.mem.eql(u8, name, "mask-repeat") or std.mem.eql(u8, name, "border-image-repeat"))
            {
                return backgroundItems(out, memory, values, store, name, matches);
            } else if (std.mem.eql(u8, name, "mask-position") or std.mem.eql(u8, name, "object-position") or
                std.mem.eql(u8, name, "offset-position") or std.mem.eql(u8, name, "offset-anchor") or
                std.mem.eql(u8, name, "perspective-origin"))
            {
                return positionItems(out, memory, values, store, name, matches);
            } else if (std.mem.eql(u8, name, "rotate")) {
                if (try rotateValue(out, values, matches)) return;
            } else if (std.mem.eql(u8, name, "scale")) {
                if (try scaleValue(out, values, matches)) return;
            } else if (std.mem.eql(u8, name, "translate")) {
                if (try translateValue(out, memory, values, store, name, matches)) return;
            } else if (std.mem.eql(u8, name, "text-decoration-inset")) {
                // Two ends alike are one, as Chrome 159 writes them (1.43).
                if (try samePair(out, memory, values, store, name, matches)) return;
            } else if (std.mem.eql(u8, name, "text-box-edge")) {
                // `text text` is `text`, as Chrome 159 writes it (1.41).
                var list: [8][]const u8 = undefined;
                if (keywords(matches, &list) == 2 and eql(list[0], "text") and eql(list[1], "text")) return out.writeAll("text");
            } else if (std.mem.eql(u8, name, "object-fit")) {
                // `contain scale-down` is `scale-down`.
                var down = false;
                for (matches) |m| down = down or isWord(m, "scale-down");
                if (down) for (matches) |m| if (isWord(m, "contain")) return out.writeAll("scale-down");
            } else if (std.mem.eql(u8, name, "offset-rotate")) {
                // An angle of 0 after `auto` or `reverse` is left out.
                var word: ?[]const u8 = null;
                var zero = false;
                for (matches) |m| {
                    if (m.role != .leaf) continue;
                    if (m.node.kind == .keyword) word = m.node.text else zero = !m.is_calc and values.items()[m.start].number == 0;
                }
                if (word != null and zero) return lowerCase(out, word.?);
            } else if (isGridLine(name)) {
                // `span 1 name` is `span name`.
                var span = false;
                var one = false;
                var ident: ?Match = null;
                for (matches) |m| {
                    if (m.role != .leaf) continue;
                    if (isWord(m, "span")) span = true;
                    if (m.node.kind == .basic and m.node.basic == .integer and !m.is_calc) one = values.items()[m.start].number == 1;
                    if (m.node.kind == .basic and m.node.basic == .custom_ident) ident = m;
                }
                if (span and one) if (ident) |m| {
                    try out.writeAll("span ");
                    return identifier(out, values.string(values.items()[m.start].value));
                };
            } else if (std.mem.eql(u8, name, "grid-auto-flow")) {
                // `row` is left out beside `dense`.
                var column = false;
                var dense = false;
                for (matches) |m| {
                    column = column or isWord(m, "column");
                    dense = dense or isWord(m, "dense");
                }
                return out.writeAll(if (column and dense) "column dense" else if (dense) "dense" else if (column) "column" else "row");
            } else if (std.mem.eql(u8, name, "scroll-snap-type")) {
                // `proximity` is left out, as it is the axis's own.
                var list: [8][]const u8 = undefined;
                const n = keywords(matches, &list);
                try lowerCase(out, list[0]);
                if (n > 1 and eql(list[1], "mandatory")) try out.writeAll(" mandatory");
                return;
            } else if (std.mem.eql(u8, name, "scroll-snap-align")) {
                // Two of one are one.
                var list: [8][]const u8 = undefined;
                const n = keywords(matches, &list);
                try lowerCase(out, list[0]);
                if (n > 1 and !eql(list[0], list[1])) {
                    try out.writeByte(' ');
                    try lowerCase(out, list[1]);
                }
                return;
            } else if (std.mem.eql(u8, name, "hyphenate-limit-chars")) {
                if (try limitChars(out, memory, values, store, name, matches)) return;
            } else if (std.mem.eql(u8, name, "font-feature-settings")) {
                if (try featureSettings(out, memory, values, store, name, matches)) return;
            } else if (std.mem.eql(u8, name, "font-language-override")) {
                // The spaces that pad a tag to four are left out.
                for (matches) |m| if (m.role == .leaf and m.node.kind == .basic) {
                    return string(out, std.mem.trimEnd(u8, values.string(values.items()[m.start].value), " "));
                };
            } else if (std.mem.eql(u8, name, "aspect-ratio")) {
                if (try aspectRatio(out, memory, values, store, name, matches)) return;
            } else if (std.mem.eql(u8, name, "overflow-clip-margin")) {
                if (try overflowClipMargin(out, memory, values, store, name, matches)) return;
            } else if (isAnimationList(name)) {
                return animationItems(out, memory, values, store, name, matches);
            }
            const drop_at = if (std.mem.eql(u8, name, "border-shape")) borderShapeDefaults(matches) else [2]?*const Match{ null, null };
            var context = Context{
                .out = out,
                .memory = memory,
                .values = values,
                .store = store,
                .property = name,
                .keep_order = std.mem.eql(u8, name, "paint-order"),
                // `clip`'s edges by commas, as Chrome 159 writes them (1.42).
                .commas = std.mem.eql(u8, name, "stroke-dasharray") or std.mem.eql(u8, name, "clip"),
                .percent_as_number = isOpacity(name),
                .empty_names = matches.len > 0 and isWord(matches[0], "subgrid"),
                .drop_word = droppedWord(name, matches),
                .drop_at = drop_at,
            };
            try context.range(matches, 0, matches.len);
        },
    }
}

// --- animations and transitions (1.17) -----------------------------------------------

fn isAnimationList(name: []const u8) bool {
    for ([_][]const u8{ "animation-name", "animation-timing-function", "transition-timing-function", "animation-timeline", "animation-range-start", "animation-range-end", "view-timeline-inset" }) |known| {
        if (std.mem.eql(u8, name, known)) return true;
    }
    return false;
}

/// Row 15's lists, each item as browsers write it: `step-start` as
/// `steps(1, start)`, `steps()`'s `end` left out, a keyframes' name
/// written as a name where it can be one, `scroll()`'s and `view()`'s
/// defaults left out, an inset given twice once, a range's name without
/// its own 0% (at the start) or 100% (at the end).
fn animationItems(out: *Writer, memory: Memory, values: *const syntax.Values, store: *const grammar.Store, name: []const u8, matches: []const Match) Error!void {
    var context = Context{ .out = out, .memory = memory, .values = values, .store = store, .property = name };
    var from: usize = 0;
    var i: usize = 0;
    while (true) {
        const end = i >= matches.len;
        if (!end and !(matches[i].role == .separator and (matches[i].node.kind == .repeat or matches[i].node.text[0] == ','))) {
            i += 1 + innerOf(matches[i]);
            continue;
        }
        if (from > 0) try out.writeAll(", ");
        context.last = .nothing;
        try animationItem(&context, name, matches[from..i]);
        if (end) break;
        i += 1;
        from = i;
    }
}

fn animationItem(context: *Context, name: []const u8, item: []const Match) Error!void {
    const out = context.out;
    if (item.len == 0) return;
    const first = item[0];
    if (std.mem.endsWith(u8, name, "timing-function")) {
        if (isWord(first, "step-start")) return out.writeAll("steps(1, start)");
        if (isWord(first, "step-end")) return out.writeAll("steps(1)");
        if (first.role == .function and eql(first.node.text, "steps")) {
            const args = item[1..][0..first.inner];
            var position: ?Match = null;
            for (args) |m| if (m.role == .leaf and m.node.kind == .keyword) {
                position = m;
            };
            if (position == null or isWord(position.?, "end") or isWord(position.?, "jump-end")) {
                try out.writeAll("steps(");
                context.last = .nothing;
                for (args, 0..) |m, k| if (m.role == .leaf and m.node.kind != .keyword) try context.one(args, k);
                return out.writeAll(")");
            }
        }
    } else if (std.mem.eql(u8, name, "animation-name")) {
        if (first.role == .leaf and first.node.kind == .basic and first.node.basic == .string) {
            const text = context.values.string(context.values.items()[first.start].value);
            if (text.len > 0 and !reservedName(text)) return identifier(out, text);
        }
    } else if (std.mem.eql(u8, name, "animation-timeline")) {
        if (first.role == .function) return timelineFunction(context, item[1..][0..first.inner], eql(first.node.text, "view"));
    } else if (std.mem.eql(u8, name, "view-timeline-inset")) {
        return insets(context, item);
    } else if (std.mem.startsWith(u8, name, "animation-range-")) {
        // A name and its own edge: the name.
        if (item.len == 2 and first.role == .leaf and first.node.kind == .keyword and item[1].role == .leaf and !item[1].is_calc) {
            const t = context.values.items()[item[1].start];
            const edge: f64 = if (std.mem.endsWith(u8, name, "-end")) 100 else 0;
            if (t.kind == .percentage and t.number == edge) return lowerCase(out, first.node.text);
        }
    }
    try context.range(item, 0, item.len);
}

/// A name `animation-name` takes as a string only.
fn reservedName(text: []const u8) bool {
    for ([_][]const u8{ "none", "initial", "inherit", "unset", "revert", "revert-layer", "revert-rule", "default" }) |word| {
        if (std.ascii.eqlIgnoreCase(text, word)) return true;
    }
    return false;
}

/// `scroll()` and `view()`: the scroller, the axis, then the insets -
/// `nearest`, `block` and `auto auto` left out.
fn timelineFunction(context: *Context, args: []const Match, view: bool) Error!void {
    const out = context.out;
    try out.writeAll(if (view) "view(" else "scroll(");
    context.last = .nothing;
    var leaves: [4]Match = undefined;
    var n: usize = 0;
    for (args) |m| if (m.role == .leaf and n < leaves.len) {
        leaves[n] = m;
        n += 1;
    };
    for (leaves[0..n], 0..) |m, k| {
        if (isWord(m, "root") or isWord(m, "self")) try context.one(leaves[0..n], k);
    }
    for (leaves[0..n], 0..) |m, k| {
        if (isWord(m, "inline") or isWord(m, "x") or isWord(m, "y")) try context.one(leaves[0..n], k);
    }
    var kept: [2]Match = undefined;
    var k: usize = 0;
    for (leaves[0..n]) |m| {
        if (m.node.kind == .keyword and !isWord(m, "auto")) continue;
        if (k < 2) {
            kept[k] = m;
            k += 1;
        }
    }
    if (k > 0) try insets(context, kept[0..k]);
    try out.writeAll(")");
}

/// One inset or two: two the same once, `auto auto` nothing in `view()`
/// and `auto` alone in `view-timeline-inset`.
fn insets(context: *Context, item: []const Match) Error!void {
    var leaves: [2]Match = undefined;
    var n: usize = 0;
    for (item) |m| if (m.role == .leaf and n < 2) {
        leaves[n] = m;
        n += 1;
    };
    if (n == 0) return;
    var a: [64]u8 = undefined;
    var b: [64]u8 = undefined;
    const same = n == 2 and std.mem.eql(u8, try leafWritten(context, leaves[0], &a), try leafWritten(context, leaves[1], &b));
    const view = context.property.len == 0 or !std.mem.eql(u8, context.property, "view-timeline-inset");
    if (view and isWord(leaves[0], "auto") and (n == 1 or (same))) return;
    try context.one(leaves[0..n], 0);
    if (n == 2 and !same) try context.one(leaves[0..n], 1);
}

fn leafWritten(context: *const Context, m: Match, buffer: []u8) Error![]const u8 {
    var w = Writer.fixed(buffer);
    var c = context.*;
    c.out = &w;
    c.last = .nothing;
    const one = [_]Match{m};
    c.one(&one, 0) catch |err| switch (err) {
        error.WriteFailed => return "",
        else => |e| return e,
    };
    return w.buffered();
}

/// `font-feature-settings` (1.12): a feature's `1` and `on` left out,
/// `off` written as 0; false for `normal`.
fn featureSettings(out: *Writer, memory: Memory, values: *const syntax.Values, store: *const grammar.Store, name: []const u8, matches: []const Match) Error!bool {
    var first = true;
    for (matches, 0..) |m, i| {
        if (m.role != .leaf) continue;
        if (m.node.kind == .keyword) {
            if (isWord(m, "normal")) return false;
            if (isWord(m, "off")) try out.writeAll(" 0");
        } else if (m.node.kind == .basic and m.node.basic == .opentype_tag) {
            if (!first) try out.writeAll(", ");
            first = false;
            try string(out, values.string(values.items()[m.start].value));
        } else if (m.node.kind == .basic and m.node.basic == .integer) {
            if (!m.is_calc and values.items()[m.start].number == 1) continue;
            try out.writeByte(' ');
            var context = Context{ .out = out, .memory = memory, .values = values, .store = store, .property = name };
            try context.range(matches, i, i + 1);
        }
    }
    return true;
}

fn isGridLine(name: []const u8) bool {
    return std.mem.startsWith(u8, name, "grid-row-") or std.mem.startsWith(u8, name, "grid-column-");
}

/// Whether a property's strings are a grid's rows of areas.
fn isAreas(name: []const u8) bool {
    return std.mem.eql(u8, name, "grid-template-areas") or std.mem.eql(u8, name, "grid-template") or std.mem.eql(u8, name, "grid");
}

/// A row of `grid-template-areas` as CSSOM writes it: its cells' names
/// one space apart, a run of full stops one `.`.
fn areaString(out: *Writer, text: []const u8) Error!void {
    var cells = grid.Cells{ .text = text };
    try out.writeByte('"');
    var first = true;
    while (cells.next()) |cell| {
        if (!first) try out.writeByte(' ');
        first = false;
        try out.writeAll(if (cell.kind == .empty) "." else cell.text);
    }
    try out.writeByte('"');
}

// --- tests ---------------------------------------------------------------------

const testing = std.testing;
const test_memory = memory_module.test_memory;

/// A value of two items written alike written once (`text-decoration-
/// inset: 1px 1px` is `1px`); false, nothing written, otherwise.
fn samePair(out: *Writer, memory: Memory, values: *const syntax.Values, store: *const grammar.Store, name: []const u8, matches: []const Match) Error!bool {
    var at: [3]usize = undefined;
    var n: usize = 0;
    var i: usize = 0;
    while (i < matches.len) {
        const match = matches[i];
        const inner: usize = switch (match.role) {
            .function, .property, .group, .part => match.inner,
            else => 0,
        };
        if (n == at.len) return false;
        at[n] = i;
        n += 1;
        i += 1 + inner;
    }
    if (n != 2) return false;
    var rooms: [2][128]u8 = undefined;
    var texts: [2][]const u8 = undefined;
    for (0..2) |k| {
        var w = Writer.fixed(&rooms[k]);
        var context = Context{ .out = &w, .memory = memory, .values = values, .store = store, .property = name };
        context.range(matches, at[k], if (k == 0) at[1] else matches.len) catch return false;
        texts[k] = std.mem.trim(u8, w.buffered(), " ");
    }
    if (!std.mem.eql(u8, texts[0], texts[1])) return false;
    try out.writeAll(texts[0]);
    return true;
}

fn expectSpecified(name: []const u8, text: []const u8, expected: []const u8) !void {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    var store: grammar.Store = .{};
    defer store.deinit(test_memory);
    var out: memory_module.List(properties.Declaration) = .{};
    defer out.deinit(test_memory);
    const property = properties.lookup(name).?;
    try testing.expect(try properties.parse(test_memory, &values, &store, property, values.all(), false, &out));
    var buffer: [512]u8 = undefined;
    var writer = Writer.fixed(&buffer);
    const declaration = out.items()[0];
    try specified(&writer, test_memory, &values, &store, declaration.property, declaration.value);
    try testing.expectEqualStrings(expected, writer.buffered());
}

test "specified values written back" {
    try expectSpecified("margin-top", "0", "0px");
    try expectSpecified("margin-top", "1E1PX", "10px");
    try expectSpecified("display", "inline flow-root", "inline-block");
    try expectSpecified("display", "list-item block flow-root", "flow-root list-item");
    try expectSpecified("paint-order", "fill markers stroke", "fill markers");
    try expectSpecified("text-decoration-line", "overline underline", "underline overline");
    try expectSpecified("text-decoration-inset", "0px 0px", "0px");
    try expectSpecified("text-decoration-inset", "1px 2px", "1px 2px");
    try expectSpecified("aspect-ratio", "16", "16 / 1");
    try expectSpecified("aspect-ratio", "16 auto", "auto 16 / 1");
    try expectSpecified("aspect-ratio", "auto 4 / 3", "auto 4 / 3");
    try expectSpecified("font-family", "\"New Century Schoolbook\", serif", "New Century Schoolbook, serif");
    try expectSpecified("font-family", "'21st Century', \"Serif\"", "\"21st Century\", \"Serif\"");
    try expectSpecified("stroke-dasharray", "10pt 20% 30pc 40in", "10pt, 20%, 30pc, 40in");
    try expectSpecified("color", "#FEDCBA", "rgb(254, 220, 186)");
    try expectSpecified("color", "RED", "red");
    try expectSpecified("font-style", "oblique 0deg", "normal");
    try expectSpecified("quotes", "'a' \"b\"", "\"a\" \"b\"");
    try expectSpecified("clip-path", "url(#a)", "url(\"#a\")");
    // Emphasis marks (1.21): `right` and `filled` beside a shape left
    // out, over or under first.
    try expectSpecified("text-emphasis-position", "right under", "under");
    try expectSpecified("text-emphasis-position", "left OVER", "over left");
    try expectSpecified("text-emphasis-style", "sesame filled", "sesame");
    try expectSpecified("text-emphasis-style", "sesame open", "open sesame");
    try expectSpecified("text-emphasis-style", "filled", "filled");
    try expectSpecified("text-emphasis-style", "'\\25B2'", "\"\u{25B2}\"");
    try expectSpecified("text-orientation", "sideways-right", "sideways-right");
    // MathML Core's (1.26), as Chrome 158 writes them back: a sign and
    // the case dropped, an integer past an i32's range its end.
    try expectSpecified("math-depth", "Auto-Add", "auto-add");
    try expectSpecified("math-depth", "ADD( +1 )", "add(1)");
    try expectSpecified("math-depth", "+3", "3");
    try expectSpecified("math-depth", "add(calc(3*4 - 5))", "add(calc(7))");
    try expectSpecified("math-depth", "calc(1.5)", "calc(1.5)");
    try expectSpecified("math-depth", "2147483648", "2147483647");
    try expectSpecified("math-depth", "-9223372036854775808", "-2147483648");
    try expectSpecified("z-index", "2147483648", "2147483647");
    try expectSpecified("math-style", "Compact", "compact");
    try expectSpecified("math-shift", "COMPACT", "compact");
    try expectSpecified("font-size", "MATH", "math");
    try expectSpecified("display", "math inline", "math");
    try expectSpecified("display", "math block", "block math");
}

/// A value read as `name` written back as its longhands' specified
/// values, `longhand=value` one after the other; null where it is not
/// read.
fn expectLonghands(name: []const u8, text: []const u8, expected: ?[]const u8) !void {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    var store: grammar.Store = .{};
    defer store.deinit(test_memory);
    var out: memory_module.List(properties.Declaration) = .{};
    defer out.deinit(test_memory);
    const read = try properties.parse(test_memory, &values, &store, properties.lookup(name).?, values.all(), false, &out);
    const want = expected orelse {
        testing.expect(!read) catch |err| {
            std.debug.print("{s}: {s} read\n", .{ name, text });
            return err;
        };
        return;
    };
    try testing.expect(read);
    var buffer: [512]u8 = undefined;
    var writer = Writer.fixed(&buffer);
    for (out.items(), 0..) |declaration, i| {
        if (i > 0) try writer.writeByte(' ');
        try writer.print("{s}=", .{properties.get(declaration.property).name});
        try specified(&writer, test_memory, &values, &store, declaration.property, declaration.value);
    }
    testing.expectEqualStrings(want, writer.buffered()) catch |err| {
        std.debug.print("{s}: {s}\n", .{ name, text });
        return err;
    };
}

test "box alignment written back as Chrome 158 writes it (1.27): flow-start and flow-end as they are, flex-start too, first baseline as baseline, no last baseline in align-content, place-content's baseline alone with start" {
    try expectLonghands("justify-content", "flex-start", "justify-content=flex-start");
    try expectLonghands("justify-content", "flow-start", "justify-content=flow-start");
    try expectLonghands("justify-content", "FLOW-END", "justify-content=flow-end");
    try expectLonghands("justify-content", "safe flow-end", "justify-content=safe flow-end");
    try expectLonghands("justify-content", "flow-start safe", null);
    try expectLonghands("align-content", "unsafe flow-start", "align-content=unsafe flow-start");
    try expectLonghands("align-content", "first baseline", "align-content=baseline");
    try expectLonghands("align-content", "last baseline", null);
    try expectLonghands("align-items", "Flow-End", "align-items=flow-end");
    try expectLonghands("align-items", "first baseline", "align-items=baseline");
    try expectLonghands("align-items", "last baseline", "align-items=last baseline");
    try expectLonghands("align-self", "safe flex-end", "align-self=safe flex-end");
    try expectLonghands("justify-items", "flow-start", "justify-items=flow-start");
    try expectLonghands("justify-items", "legacy flow-start", null);
    try expectLonghands("justify-items", "flow-start legacy", null);
    try expectLonghands("justify-items", "left legacy", "justify-items=legacy left");
    try expectLonghands("justify-self", "first baseline", "justify-self=baseline");
    try expectLonghands("justify-self", "unsafe flow-end", "justify-self=unsafe flow-end");
    try expectLonghands("place-content", "flex-start", "align-content=flex-start justify-content=flex-start");
    try expectLonghands("place-content", "flow-start flex-end", "align-content=flow-start justify-content=flex-end");
    try expectLonghands("place-content", "safe flow-start unsafe flow-end", "align-content=safe flow-start justify-content=unsafe flow-end");
    try expectLonghands("place-content", "baseline", "align-content=baseline justify-content=start");
    try expectLonghands("place-content", "first baseline", "align-content=baseline justify-content=start");
    try expectLonghands("place-content", "baseline flow-start", "align-content=baseline justify-content=flow-start");
    try expectLonghands("place-content", "last baseline flow-end", null);
    try expectLonghands("place-content", "flow-start baseline", null);
    try expectLonghands("place-items", "flow-start legacy", "align-items=flow-start justify-items=legacy");
    try expectLonghands("place-items", "first baseline", "align-items=baseline justify-items=baseline");
    try expectLonghands("place-items", "last baseline flow-end", "align-items=last baseline justify-items=flow-end");
    try expectLonghands("place-self", "flow-end", "align-self=flow-end justify-self=flow-end");
    try expectLonghands("place-self", "last baseline first baseline", "align-self=last baseline justify-self=baseline");
    try expectLonghands("place-self", "flow-start left", "align-self=flow-start justify-self=left");
}

test "the legacy flex box's properties written back as Chrome 158 writes them (1.28): keywords in lower case, a flex of any sign and a calculation, an ordinal group from 1, past an i32's range its end; -webkit-box-lines and -webkit-box-flex-group not read" {
    try expectLonghands("-webkit-box-direction", "normal", "-webkit-box-direction=normal");
    try expectLonghands("-webkit-box-direction", "reverse", "-webkit-box-direction=reverse");
    try expectLonghands("-webkit-box-direction", "REVERSE", "-webkit-box-direction=reverse");
    try expectLonghands("-webkit-box-direction", "Reverse", "-webkit-box-direction=reverse");
    try expectLonghands("-webkit-box-direction", "row", null);
    try expectLonghands("-webkit-box-direction", "row-reverse", null);
    try expectLonghands("-webkit-box-direction", "reverse reverse", null);
    try expectLonghands("-webkit-box-direction", "none", null);
    try expectLonghands("-webkit-box-pack", "start", "-webkit-box-pack=start");
    try expectLonghands("-webkit-box-pack", "end", "-webkit-box-pack=end");
    try expectLonghands("-webkit-box-pack", "center", "-webkit-box-pack=center");
    try expectLonghands("-webkit-box-pack", "justify", "-webkit-box-pack=justify");
    try expectLonghands("-webkit-box-pack", "CENTER", "-webkit-box-pack=center");
    try expectLonghands("-webkit-box-pack", "flex-start", null);
    try expectLonghands("-webkit-box-pack", "flex-end", null);
    try expectLonghands("-webkit-box-pack", "space-between", null);
    try expectLonghands("-webkit-box-pack", "left", null);
    try expectLonghands("-webkit-box-pack", "right", null);
    try expectLonghands("-webkit-box-pack", "stretch", null);
    try expectLonghands("-webkit-box-pack", "baseline", null);
    try expectLonghands("-webkit-box-pack", "normal", null);
    try expectLonghands("-webkit-box-pack", "justify center", null);
    try expectLonghands("-webkit-box-align", "stretch", "-webkit-box-align=stretch");
    try expectLonghands("-webkit-box-align", "start", "-webkit-box-align=start");
    try expectLonghands("-webkit-box-align", "end", "-webkit-box-align=end");
    try expectLonghands("-webkit-box-align", "center", "-webkit-box-align=center");
    try expectLonghands("-webkit-box-align", "baseline", "-webkit-box-align=baseline");
    try expectLonghands("-webkit-box-align", "BASELINE", "-webkit-box-align=baseline");
    try expectLonghands("-webkit-box-align", "flex-start", null);
    try expectLonghands("-webkit-box-align", "flex-end", null);
    try expectLonghands("-webkit-box-align", "normal", null);
    try expectLonghands("-webkit-box-align", "auto", null);
    try expectLonghands("-webkit-box-align", "left", null);
    try expectLonghands("-webkit-box-align", "top", null);
    try expectLonghands("-webkit-box-align", "last baseline", null);
    try expectLonghands("-webkit-box-align", "first baseline", null);
    try expectLonghands("-webkit-box-align", "justify", null);
    try expectLonghands("-webkit-box-flex", "0", "-webkit-box-flex=0");
    try expectLonghands("-webkit-box-flex", "1", "-webkit-box-flex=1");
    try expectLonghands("-webkit-box-flex", "2", "-webkit-box-flex=2");
    try expectLonghands("-webkit-box-flex", "1000000000", "-webkit-box-flex=1e+09");
    try expectLonghands("-webkit-box-flex", "0.5", "-webkit-box-flex=0.5");
    try expectLonghands("-webkit-box-flex", "1.5", "-webkit-box-flex=1.5");
    try expectLonghands("-webkit-box-flex", ".25", "-webkit-box-flex=0.25");
    try expectLonghands("-webkit-box-flex", "-1", "-webkit-box-flex=-1");
    try expectLonghands("-webkit-box-flex", "-0.5", "-webkit-box-flex=-0.5");
    try expectLonghands("-webkit-box-flex", "1e3", "-webkit-box-flex=1000");
    try expectLonghands("-webkit-box-flex", "1E2", "-webkit-box-flex=100");
    try expectLonghands("-webkit-box-flex", "1px", null);
    try expectLonghands("-webkit-box-flex", "1%", null);
    try expectLonghands("-webkit-box-flex", "auto", null);
    try expectLonghands("-webkit-box-flex", "none", null);
    try expectLonghands("-webkit-box-flex", "calc(1 + 1)", "-webkit-box-flex=calc(2)");
    try expectLonghands("-webkit-box-flex", "calc(-2)", "-webkit-box-flex=calc(-2)");
    try expectLonghands("-webkit-box-flex", "calc(1/3)", "-webkit-box-flex=calc(0.333333)");
    try expectLonghands("-webkit-box-flex", "1 1", null);
    try expectLonghands("-webkit-box-flex", "+2", "-webkit-box-flex=2");
    try expectLonghands("-webkit-box-flex", "3.4e38", "-webkit-box-flex=3.4e+38");
    try expectLonghands("-webkit-box-flex", "1e39", "-webkit-box-flex=3.40282e+38");
    try expectLonghands("-webkit-box-flex", "infinity", null);
    try expectLonghands("-webkit-box-flex", "calc(infinity)", "-webkit-box-flex=calc(infinity)");
    try expectLonghands("-webkit-box-flex", "calc(1 * infinity)", "-webkit-box-flex=calc(infinity)");
    try expectLonghands("-webkit-box-ordinal-group", "0", null);
    try expectLonghands("-webkit-box-ordinal-group", "1", "-webkit-box-ordinal-group=1");
    try expectLonghands("-webkit-box-ordinal-group", "2", "-webkit-box-ordinal-group=2");
    try expectLonghands("-webkit-box-ordinal-group", "100", "-webkit-box-ordinal-group=100");
    try expectLonghands("-webkit-box-ordinal-group", "2147483647", "-webkit-box-ordinal-group=2147483647");
    try expectLonghands("-webkit-box-ordinal-group", "2147483648", "-webkit-box-ordinal-group=2147483647");
    try expectLonghands("-webkit-box-ordinal-group", "-1", null);
    try expectLonghands("-webkit-box-ordinal-group", "1.5", null);
    try expectLonghands("-webkit-box-ordinal-group", "2.0", null);
    try expectLonghands("-webkit-box-ordinal-group", "4294967295", "-webkit-box-ordinal-group=2147483647");
    try expectLonghands("-webkit-box-ordinal-group", "4294967296", "-webkit-box-ordinal-group=2147483647");
    try expectLonghands("-webkit-box-ordinal-group", "99999999999", "-webkit-box-ordinal-group=2147483647");
    try expectLonghands("-webkit-box-ordinal-group", "1e3", null);
    try expectLonghands("-webkit-box-ordinal-group", "calc(2)", "-webkit-box-ordinal-group=calc(2)");
    try expectLonghands("-webkit-box-ordinal-group", "calc(1 + 1)", "-webkit-box-ordinal-group=calc(2)");
    try expectLonghands("-webkit-box-ordinal-group", "calc(0)", "-webkit-box-ordinal-group=calc(0)");
    try expectLonghands("-webkit-box-ordinal-group", "calc(-3)", "-webkit-box-ordinal-group=calc(-3)");
    try expectLonghands("-webkit-box-ordinal-group", "calc(1.5)", "-webkit-box-ordinal-group=calc(1.5)");
    try expectLonghands("-webkit-box-ordinal-group", "calc(2.5)", "-webkit-box-ordinal-group=calc(2.5)");
    try expectLonghands("-webkit-box-ordinal-group", "auto", null);
    try expectLonghands("-webkit-box-ordinal-group", "+3", "-webkit-box-ordinal-group=3");
    try expectLonghands("-webkit-box-ordinal-group", "1px", null);
    try expectLonghands("-webkit-box-orient", "horizontal", "-webkit-box-orient=horizontal");
    try expectLonghands("-webkit-box-orient", "vertical", "-webkit-box-orient=vertical");
    try expectLonghands("-webkit-box-orient", "inline-axis", "-webkit-box-orient=inline-axis");
    try expectLonghands("-webkit-box-orient", "block-axis", "-webkit-box-orient=block-axis");
    try expectLonghands("-webkit-box-orient", "VERTICAL", "-webkit-box-orient=vertical");
    try expectLonghands("-webkit-box-orient", "row", null);
    try expectLonghands("-webkit-box-orient", "column", null);
    try testing.expectEqual(null, properties.lookup("-webkit-box-lines"));
    try testing.expectEqual(null, properties.lookup("-webkit-box-flex-group"));
}
