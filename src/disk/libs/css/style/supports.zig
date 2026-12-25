// SPDX-License-Identifier: MIT
//! `@supports` conditions (CSS Conditional 3 and 4), answered from what
//! the library knows: a declaration it reads, a selector it reads, a
//! font technology or format the system's fonts have.
//!
//! The answer never changes while the library is the same, so a sheet
//! works it out once, as it is read: a block whose condition is false is
//! passed over. A condition that is no condition makes the rule none,
//! and `@import`'s `supports()` the same.

const std = @import("std");
const memory_module = @import("memory.zig");
const Memory = memory_module.Memory;
const List = memory_module.List;
const syntax = @import("syntax.zig");
const grammar = @import("grammar.zig");
const properties = @import("properties.zig");

pub const Error = error{OutOfMemory};

/// What the condition asks the caller: whether a selector is one the
/// library reads (`selector()`), its own list unforgiving.
pub const Hooks = struct {
    context: ?*anyopaque = null,
    selector: *const fn (context: ?*anyopaque, values: *const syntax.Values, range: syntax.Range) Error!bool = noSelectors,
};

fn noSelectors(context: ?*anyopaque, values: *const syntax.Values, range: syntax.Range) Error!bool {
    _ = context;
    _ = values;
    _ = range;
    return false;
}

/// The font technologies the library answers for: what truetype.library
/// and truetypeshaping read; palettes since 1.12, with `font-palette`
/// (truetype.library 1.19). AAT's and Graphite's tables are not read, a
/// font is not fetched in pieces. `@font-face`'s `tech()` keeps a source
/// only where all it names are answered for (`fontrules.zig`).
pub const font_techs = [_]struct { []const u8, bool }{
    .{ "features-opentype", true }, .{ "features-aat", false }, .{ "features-graphite", false },
    .{ "color-colrv0", true },      .{ "color-colrv1", true },  .{ "color-svg", true },
    .{ "color-sbix", true },        .{ "color-cbdt", true },    .{ "variations", true },
    .{ "palettes", true },          .{ "incremental", false },
};

/// The font formats: TrueType and OpenType, alone or in a collection,
/// and since 1.12 WOFF and WOFF2, which diskfont.library 1.19 unpacks.
pub const font_formats = [_]struct { []const u8, bool }{
    .{ "collection", true }, .{ "embedded-opentype", false }, .{ "opentype", true },
    .{ "svg", false },       .{ "truetype", true },           .{ "woff", true },
    .{ "woff2", true },
};

/// The at-rules `at-rule()` answers yes for (1.44): those the library
/// reads, a page's margin rules and `@font-feature-values`' feature
/// rules among them, as Chrome 159 answers - but `@function`, which the
/// library reads not.
pub const at_rules = [_][]const u8{
    "supports",       "media",             "import",          "namespace",           "font-face",
    "keyframes",      "-webkit-keyframes", "layer",           "container",           "scope",
    "starting-style", "property",          "counter-style",   "font-feature-values", "font-palette-values",
    "position-try",   "page",              "view-transition", "swash",               "stylistic",
    "styleset",       "character-variant", "annotation",      "ornaments",           "top-left-corner",
    "top-left",       "top-center",        "top-right",       "top-right-corner",    "bottom-left-corner",
    "bottom-left",    "bottom-center",     "bottom-right",    "bottom-right-corner", "left-top",
    "left-middle",    "left-bottom",       "right-top",       "right-middle",        "right-bottom",
};

/// `at-rule()`'s one at-keyword, any case; anything else in it false.
fn atRuleKnown(values: *const syntax.Values, range: syntax.Range) bool {
    const index = switch (syntax.oneValue(values, range)) {
        .index => |i| i,
        .failure => return false,
    };
    const v = &values.items()[index];
    if (v.kind != .at_keyword) return false;
    const name = values.string(v.value);
    for (at_rules) |one| if (std.ascii.eqlIgnoreCase(one, name)) return true;
    return false;
}

/// A condition's answer: true, false, or not a condition at all.
pub const Answer = enum { yes, no, invalid };

/// The most parentheses a condition is read inside. A condition with a
/// part deeper is none at all - not `<general-enclosed>`, which would be
/// false, and true after a `not` - so its rule is dropped: the stack the
/// reading takes stays in bounds. 32 as Firefox's bug 2019102 proposes
/// for its query conditions.
pub const max_depth = 32;

/// The condition of `@supports`, the whole of `range`.
pub fn evaluate(memory: Memory, values: *const syntax.Values, range: syntax.Range, hooks: Hooks) Error!Answer {
    var walk = Walk{ .memory = memory, .values = values, .hooks = hooks };
    var cursor = syntax.Cursor.of(values, range);
    cursor.skipWhitespace();
    const answer = try walk.condition(&cursor, 0);
    if (walk.too_deep) return .invalid;
    cursor.skipWhitespace();
    if (!cursor.done()) return .invalid;
    return answer;
}

/// `supports()` of `@import`: a condition, or a declaration alone.
pub fn evaluateImport(memory: Memory, values: *const syntax.Values, range: syntax.Range, hooks: Hooks) Error!Answer {
    const answer = try evaluate(memory, values, range, hooks);
    if (answer != .invalid) return answer;
    return if (try declarationSupported(memory, values, range)) .yes else .no;
}

/// A condition being read.
const Walk = struct {
    memory: Memory,
    values: *const syntax.Values,
    hooks: Hooks,
    /// A part lay deeper than `max_depth`: the whole is no condition.
    too_deep: bool = false,

    /// A condition `depth` parentheses in.
    fn condition(w: *Walk, cursor: *syntax.Cursor, depth: u32) Error!Answer {
        if (isWord(w.values, cursor, "not")) {
            cursor.skip();
            if (cursor.kind() != .whitespace) return .invalid;
            cursor.skipWhitespace();
            return switch (try w.inParens(cursor, depth)) {
                .yes => .no,
                .no => .yes,
                .invalid => .invalid,
            };
        }
        var result = try w.inParens(cursor, depth);
        if (result == .invalid) return .invalid;
        var joiner: ?[]const u8 = null;
        while (true) {
            const mark = cursor.at;
            cursor.skipWhitespace();
            const word: []const u8 = if (isWord(w.values, cursor, "and")) "and" else if (isWord(w.values, cursor, "or")) "or" else {
                cursor.at = mark;
                return result;
            };
            // `and` and `or` are not mixed without parentheses.
            if (joiner) |j| if (!std.mem.eql(u8, j, word)) return .invalid;
            joiner = word;
            if (mark == cursor.at) return .invalid; // white space before the word
            cursor.skip();
            if (cursor.kind() != .whitespace) return .invalid;
            cursor.skipWhitespace();
            const next = try w.inParens(cursor, depth);
            if (next == .invalid) return .invalid;
            if (std.mem.eql(u8, word, "and")) {
                if (next == .no) result = .no;
            } else if (next == .yes) result = .yes;
        }
    }

    /// `( condition )`, `( declaration )`, a function, or anything else
    /// in parentheses or a function, which is false; `depth` parentheses
    /// in, so these would be the next.
    fn inParens(w: *Walk, cursor: *syntax.Cursor, depth: u32) Error!Answer {
        const values = w.values;
        const at = cursor.at;
        switch (cursor.kind()) {
            .open_paren, .function => if (depth >= max_depth) {
                w.too_deep = true;
                return .invalid;
            },
            else => return .invalid,
        }
        cursor.skip();
        const inner = syntax.inside(values, at);
        if (values.items()[at].kind == .function) {
            const name = values.string(values.items()[at].value);
            if (std.ascii.eqlIgnoreCase(name, "selector")) return if (try w.hooks.selector(w.hooks.context, values, inner)) .yes else .no;
            if (std.ascii.eqlIgnoreCase(name, "font-tech")) return if (oneOf(values, inner, &font_techs)) .yes else .no;
            if (std.ascii.eqlIgnoreCase(name, "font-format")) return if (oneOf(values, inner, &font_formats)) .yes else .no;
            if (std.ascii.eqlIgnoreCase(name, "at-rule")) return if (atRuleKnown(values, inner)) .yes else .no;
            return .no; // <general-enclosed>
        }
        // A condition in parentheses?
        var inside = syntax.Cursor.of(values, inner);
        inside.skipWhitespace();
        const nested = try w.condition(&inside, depth + 1);
        if (w.too_deep) return .invalid;
        inside.skipWhitespace();
        if (nested != .invalid and inside.done()) return nested;
        // A declaration?
        switch (syntax.oneDeclaration(values, inner)) {
            .item => return if (try declarationSupported(w.memory, values, inner)) .yes else .no,
            .failure => return .no, // <general-enclosed>
        }
    }
};

fn isWord(values: *const syntax.Values, cursor: *const syntax.Cursor, word: []const u8) bool {
    return cursor.kind() == .ident and std.ascii.eqlIgnoreCase(values.string(cursor.value().value), word);
}

/// A single ident that the table says yes to.
fn oneOf(values: *const syntax.Values, range: syntax.Range, table: []const struct { []const u8, bool }) bool {
    const one = syntax.oneValue(values, range);
    const index = switch (one) {
        .index => |i| i,
        .failure => return false,
    };
    const v = &values.items()[index];
    if (v.kind != .ident) return false;
    const word = values.string(v.value);
    for (table) |entry| if (std.ascii.eqlIgnoreCase(entry[0], word)) return entry[1];
    return false;
}

/// Whether a declaration is one the library reads: a property it knows
/// with a value it takes, or a custom property.
pub fn declarationSupported(memory: Memory, values: *const syntax.Values, range: syntax.Range) Error!bool {
    const item = switch (syntax.oneDeclaration(values, range)) {
        .item => |item| item,
        .failure => return false,
    };
    const name = values.string(item.name);
    if (syntax.isCustomName(name)) return true;
    const property = properties.lookup(name) orelse return false;
    var store: grammar.Store = .{};
    defer store.deinit(memory);
    var out: List(properties.Declaration) = .{};
    defer out.deinit(memory);
    if (item.prelude.isEmpty()) return false;
    return properties.parse(memory, values, &store, property, item.prelude, item.important, &out);
}

// --- tests --------------------------------------------------------------------------

const testing = std.testing;
const test_memory = memory_module.test_memory;

fn expectAnswer(text: []const u8, expected: Answer) !void {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    const hooks = Hooks{
        .selector = struct {
            fn f(_: ?*anyopaque, v: *const syntax.Values, range: syntax.Range) Error!bool {
                // The test's selectors: a type selector is read, a made-up
                // pseudo-class not.
                var c = syntax.Cursor.of(v, range);
                c.skipWhitespace();
                return c.kind() == .ident;
            }
        }.f,
    };
    testing.expectEqual(expected, try evaluate(test_memory, &values, values.all(), hooks)) catch |err| {
        std.debug.print("@supports {s}\n", .{text});
        return err;
    };
}

/// `prefix`, `depth` opening parentheses, `inner` and as many closing.
fn nestedIn(buffer: []u8, prefix: []const u8, depth: usize, inner: []const u8) []const u8 {
    var at: usize = 0;
    @memcpy(buffer[at..][0..prefix.len], prefix);
    at += prefix.len;
    @memset(buffer[at..][0..depth], '(');
    at += depth;
    @memcpy(buffer[at..][0..inner.len], inner);
    at += inner.len;
    @memset(buffer[at..][0..depth], ')');
    at += depth;
    return buffer[0..at];
}

test "conditions no deeper than max_depth parentheses, one deeper none at all" {
    var buffer: [2 * (max_depth + 1) + 64]u8 = undefined;
    try expectAnswer(nestedIn(&buffer, "", max_depth, "color: red"), .yes);
    try expectAnswer(nestedIn(&buffer, "not ", max_depth, "color: red"), .no);
    try expectAnswer(nestedIn(&buffer, "", max_depth, "colour: red"), .no);
    try expectAnswer(nestedIn(&buffer, "", max_depth - 1, "selector(p)"), .yes);
    // One deeper: not false, which `not` would make true, but no
    // condition - and in a condition that is one, the same.
    try expectAnswer(nestedIn(&buffer, "", max_depth + 1, "color: red"), .invalid);
    try expectAnswer(nestedIn(&buffer, "not ", max_depth + 1, "color: red"), .invalid);
    try expectAnswer(nestedIn(&buffer, "", max_depth, "selector(p)"), .invalid);
    try expectAnswer(nestedIn(&buffer, "(color: red) or ", max_depth + 1, "color: red"), .invalid);
}

test "conditions" {
    try expectAnswer("(color: red)", .yes);
    try expectAnswer("(color: nonsense)", .no);
    try expectAnswer("(colour: red)", .no);
    try expectAnswer("(--anything: { a b })", .yes);
    try expectAnswer("(display: flex !important)", .yes);
    try expectAnswer("not (color: nonsense)", .yes);
    try expectAnswer("(color: red) and (display: block)", .yes);
    try expectAnswer("(color: red) and (display: nonsense)", .no);
    try expectAnswer("(color: nonsense) or (display: block)", .yes);
    try expectAnswer("(color: red) and (display: block) or (width: 1px)", .invalid);
    try expectAnswer("((color: red) or (x: y)) and (width: 1px)", .yes);
    try expectAnswer("color: red", .invalid);
    try expectAnswer("(color: red) and(width: 1px)", .invalid);
    // `not(` is a function: anything in one is false.
    try expectAnswer("not(color: red)", .no);
    try expectAnswer("selector(div)", .yes);
    try expectAnswer("selector(:made-up)", .no);
    try expectAnswer("font-tech(color-COLRv1)", .yes);
    try expectAnswer("font-tech(incremental)", .no);
    try expectAnswer("font-format(woff2)", .yes);
    try expectAnswer("font-format(embedded-opentype)", .no);
    try expectAnswer("font-tech(palettes)", .yes);
    try expectAnswer("font-format(truetype)", .yes);
    try expectAnswer("at-rule(@supports)", .yes);
    try expectAnswer("at-rule( @MEDIA )", .yes);
    try expectAnswer("at-rule(@support\\73)", .yes);
    try expectAnswer("at-rule(@top-left)", .yes);
    try expectAnswer("at-rule(@doesnotexist)", .no);
    try expectAnswer("at-rule(@function)", .no);
    try expectAnswer("at-rule(@charset)", .no);
    try expectAnswer("at-rule(media)", .no);
    try expectAnswer("at-rule(@media screen)", .no);
    try expectAnswer("not at-rule(@doesnotexist)", .yes);
    try expectAnswer("at-rule(@supports) and (color: red)", .yes);
    try expectAnswer("unknown(foo)", .no);
    try expectAnswer("(foo bar)", .no);
    try expectAnswer("(width: calc(1px + 2px))", .yes);
    try expectAnswer("(width: var(--x))", .yes);
    try expectAnswer("", .invalid);
}
