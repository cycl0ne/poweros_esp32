// SPDX-License-Identifier: MIT
//! Host tests of the cascade's shortcuts (1.29, `Cascade.shortcuts`):
//! styles shared (`Shared` in cascade.zig), maps of custom properties
//! over a base, rules and `:has()` passed over by the states and names
//! they ask. Random pages - sheets of every kind of rule and value that
//! may tell two elements apart, or of a few rules many elements match
//! alike; trees of elements with names, classes, ids, attributes,
//! languages, states, style attributes, hints, container sizes,
//! animations' times, starting styles and shadow trees - are styled
//! with the shortcuts and without, again after each change of the tree,
//! every style and pseudo-element's compared. A cascade keeps each style
//! once by its values, so two styles of the same values are one: the
//! walks are held against each other by their styles' addresses.
//!
//! Run with 100,000 pages (`pages`) twice it found no difference; with
//! a part of the key left out - the parent's style, the box's, the
//! root's, the custom properties, the containers' sizes, each of the
//! bits -, a style attribute, hints, animations or `sibling-index()`
//! shared, a rule passed over by what its pseudo-element asks, or a
//! `:has()` by a name's case, it found one within 600 pages.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const sheet_module = @import("../sheet.zig");
const cascade_module = @import("../cascade.zig");
const element = @import("../element.zig");
const Cascade = cascade_module.Cascade;

const testing = std.testing;

/// How many pages the test makes, and how many times each is changed and
/// styled again.
const pages = 600;
const changes = 6;

// --- the tree ------------------------------------------------------------------------

const names = [_][:0]const u8{ "div", "p", "span", "li", "table", "td", "a", "math", "mi", "mo", "svg", "rect" };
const class_names = [_][:0]const u8{ "c0", "c1", "c2", "c3", "c4" };
const ids = [_][:0]const u8{ "i0", "i1", "i2" };
const data_values = [_][:0]const u8{ "1", "x", "X y" };
const langs = [_][:0]const u8{ "en", "de", "en-GB", "ja" };
pub const styles = [_][]const u8{
    "color: green",
    "--a: 9px; margin-left: var(--a)",
    "color: color-mix(in srgb, currentcolor 40%, red) !important",
    "font-size: 2em; --col: blue",
    "display: contents",
};
pub const hints = [_][]const u8{ "color: rgb(1 2 3)", "width: 10px", "math-depth: add(1)", "display: block" };

/// An element of a test's tree, in the order of the tree, each with its
/// depth.
const Node = struct {
    depth: u8,
    name: u8,
    id: ?u8 = null,
    /// Bits of `class_names`.
    classes: u8 = 0,
    data: ?u8 = null,
    title: bool = false,
    lang: ?u8 = null,
    hover: bool = false,
    focus: bool = false,
    checked: bool = false,
    rtl: bool = false,
    container: ?[2]f32 = null,
    style: ?u8 = null,
    hints: ?u8 = null,
    /// A shadow host (`Page.walkNode`).
    host: bool = false,
    /// Styled as it is first: `@starting-style` rules hold.
    starting: bool = false,
    /// Its animations' time (`animation_times`).
    time: u8 = 0,
};

const animation_times = [_]f64{ 0, 0.25, 0.5, 0.75 };

const max_nodes = 40;

pub const Doc = struct {
    nodes: [max_nodes]Node = undefined,
    count: usize = 0,

    pub fn random(r: std.Random) Doc {
        var doc = Doc{};
        const n = r.intRangeAtMost(usize, 1, max_nodes);
        var depth: u8 = 0;
        for (0..n) |k| {
            if (k > 0) depth = r.intRangeAtMost(u8, 1, @min(depth + 1, 6));
            doc.nodes[k] = randomNode(r, depth);
            doc.count += 1;
        }
        return doc;
    }

    /// The end of node `i`'s subtree.
    fn end(doc: *const Doc, i: usize) usize {
        var j = i + 1;
        while (j < doc.count and doc.nodes[j].depth > doc.nodes[i].depth) j += 1;
        return j;
    }

    /// One change: a class, a state, an attribute, a style attribute, a
    /// container's size, an element in or out.
    pub fn change(doc: *Doc, r: std.Random) void {
        // The root often: what every element's `rem` is of.
        const i = if (r.uintLessThan(u8, 4) == 0) 0 else r.uintLessThan(usize, doc.count);
        const node = &doc.nodes[i];
        switch (r.uintLessThan(u8, 12)) {
            0 => node.classes ^= @as(u8, 1) << r.uintLessThan(u3, class_names.len),
            1 => node.hover = !node.hover,
            2 => node.focus = !node.focus,
            3 => node.data = if (node.data == null) r.uintLessThan(u8, data_values.len) else null,
            4 => node.style = if (node.style == null) r.uintLessThan(u8, styles.len) else null,
            5 => node.container = if (node.container == null or r.boolean()) .{ @floatFromInt(r.uintLessThan(u32, 400)), @floatFromInt(r.uintLessThan(u32, 400)) } else null,
            6 => if (doc.count < max_nodes and node.depth < 6) {
                // A child put first in it.
                std.mem.copyBackwards(Node, doc.nodes[i + 2 .. doc.count + 1], doc.nodes[i + 1 .. doc.count]);
                doc.nodes[i + 1] = randomNode(r, node.depth + 1);
                doc.count += 1;
            },
            7 => if (i > 0) {
                // It taken out, with what is in it.
                const e = doc.end(i);
                std.mem.copyForwards(Node, doc.nodes[i .. doc.count - (e - i)], doc.nodes[e..doc.count]);
                doc.count -= e - i;
            },
            8 => node.lang = if (node.lang == null) r.uintLessThan(u8, langs.len) else null,
            9 => node.host = !node.host,
            10 => node.starting = !node.starting,
            else => node.id = if (node.id == null) r.uintLessThan(u8, ids.len) else null,
        }
    }
};

fn randomNode(r: std.Random, depth: u8) Node {
    var node = Node{ .depth = depth, .name = r.uintLessThan(u8, names.len) };
    // A few names are much the more common, so that siblings match alike.
    if (r.boolean()) node.name = r.uintLessThan(u8, 3);
    if (r.uintLessThan(u8, 4) == 0) node.id = r.uintLessThan(u8, ids.len);
    node.classes = r.int(u8) & r.int(u8) & 0x1F;
    if (r.uintLessThan(u8, 4) == 0) node.data = r.uintLessThan(u8, data_values.len);
    node.title = r.uintLessThan(u8, 4) == 0;
    if (r.uintLessThan(u8, 6) == 0) node.lang = r.uintLessThan(u8, langs.len);
    node.hover = r.uintLessThan(u8, 5) == 0;
    node.focus = r.uintLessThan(u8, 8) == 0;
    node.checked = r.uintLessThan(u8, 8) == 0;
    node.rtl = r.uintLessThan(u8, 8) == 0;
    if (r.uintLessThan(u8, 3) == 0) node.container = .{ @floatFromInt(r.uintLessThan(u32, 400)), @floatFromInt(r.uintLessThan(u32, 300)) };
    if (r.uintLessThan(u8, 12) == 0) node.style = r.uintLessThan(u8, styles.len);
    if (r.uintLessThan(u8, 16) == 0) node.hints = r.uintLessThan(u8, hints.len);
    node.host = r.uintLessThan(u8, 8) == 0;
    node.starting = r.uintLessThan(u8, 8) == 0;
    node.time = r.uintLessThan(u8, animation_times.len);
    return node;
}

// --- the sheets ------------------------------------------------------------------------

const pieces = [_][]const u8{
    ".c0",             ".c1",              ".c2",                     ".c3",                ".c4",
    ".C1",             "#i0",              "#i1",                     "#I2",                "[data-a]",
    "[data-a=\"1\"]",  "[DATA-A=x]",       "[data-a=\"x y\" i]",      "[title]",            "[lang|=en]",
    ":hover",          ":focus",           ":checked",                ":first-child",       ":last-child",
    ":only-child",     ":nth-child(2n+1)", ":nth-child(even of .c1)", ":nth-last-child(2)", ":nth-last-child(odd of .c0)",
    ":nth-of-type(2)", ":not(.c2)",        ":is(.c0, #i1)",           ":where(.c3)",        ":has(> .c1)",
    ":has(.c2:hover)", ":has(+ .c3)",      ":has(~ p)",               ":has([data-a])",     ":lang(en)",
    ":lang(de)",       ":dir(rtl)",        ":root",                   ":empty",             ":defined",
    ":not(:hover)",    ":has(> MI)",       ":has(#I1)",               ":has(.C2)",          ":is(:focus, .c4)",
};

/// What a shadow tree's sheet's rules start with.
const shadow_selectors = [_][]const u8{
    ":host",            ":host(.c1)",        ":host(:hover)",  ":host-context(.c0)", "::slotted(*)", "::slotted(.c2)",
    "slot::slotted(p)", ".sd",               "[part]",         "span",               ".sd > slot",   ":host > .sd",
    ":host(div) .sd",   "::slotted(:hover)", ":host:has(.c1)",
};

/// What the page's rules reach into a shadow tree with.
const part_selectors = [_][]const u8{ "::part(label)", "div::part(tail):hover", ".c1::part(label)", "::part(c1)", ":hover::part(label)", "::part(label):hover", ":focus::part(label):not(:hover)" };

const types = [_][]const u8{ "div", "p", "span", "li", "*", "table", "td", "math", "mi", "mo", "svg", "rect", "DIV", "a" };

const combinators = [_][]const u8{ " ", " > ", " + ", " ~ " };

const pseudo_elements = [_][]const u8{ "::before", "::after", "::marker", "::first-line", "::first-letter", "::selection" };

/// Declarations, a property and its values each.
const declarations = [_]struct { []const u8, []const []const u8 }{
    .{ "color", &.{ "red", "rgb(0 0 255)", "currentcolor", "inherit", "light-dark(red, blue)", "light-dark(currentcolor, green)", "color-mix(in srgb, currentcolor 30%, green)", "var(--col)", "unset", "var(--rc)" } },
    .{ "background-color", &.{ "color-mix(in srgb, currentcolor, blue)", "currentcolor", "light-dark(currentcolor, red)", "rgb(from currentcolor b g r)", "inherit", "var(--rc)", "contrast-color(currentcolor)" } },
    .{ "border", &.{ "2px outset color-mix(in srgb, currentcolor 50%, red)", "3px solid", "1px inset", "4px ridge light-dark(currentcolor, red)", "inherit" } },
    .{ "border-top-color", &.{ "inherit", "currentcolor", "color-mix(in oklab, currentcolor, white)" } },
    .{ "fill", &.{ "color-mix(in srgb, currentcolor 50%, red)", "inherit", "currentcolor", "var(--col)" } },
    .{ "text-shadow", &.{ "1px 1px color-mix(in srgb, currentcolor, red)", "2px 2px currentcolor", "inherit" } },
    .{ "filter", &.{ "drop-shadow(1px 1px currentcolor)", "drop-shadow(1px 1px color-mix(in srgb, currentcolor, red))", "blur(1px)" } },
    .{ "font-size", &.{ "12px", "1.5em", "larger", "smaller", "math", "inherit", "2rem", "calc(1em + 2px)", "10cqw", "3ex" } },
    .{ "font-family", &.{ "math", "monospace", "serif", "inherit" } },
    .{ "line-height", &.{ "1.5", "20px", "normal", "inherit", "2lh" } },
    .{ "margin-left", &.{ "1em", "2rem", "3ex", "1ch", "calc(sibling-index() * 1px)", "var(--a)", "var(--r)", "5cqw", "10%", "inherit", "1lh", "1rlh", "2vw", "1cap" } },
    .{ "margin-right", &.{ "inherit", "var(--a, 4px)", "calc(sibling-count() * 2px)", "var(--b)" } },
    .{ "padding-inline-start", &.{ "3px", "1em", "inherit" } },
    .{ "width", &.{ "10cqi", "50%", "20px", "auto", "inherit", "calc(var(--a) * 2)", "fit-content" } },
    .{ "display", &.{ "block", "inline", "flex", "grid", "contents", "none", "math", "block math", "inline-block", "list-item", "-webkit-box" } },
    .{ "position", &.{ "absolute", "relative", "static" } },
    .{ "float", &.{ "left", "none" } },
    .{ "writing-mode", &.{ "vertical-rl", "horizontal-tb", "inherit" } },
    .{ "direction", &.{ "rtl", "ltr", "inherit" } },
    .{ "text-align", &.{ "-webkit-match-parent", "start", "end", "-webkit-center", "center", "inherit", "-webkit-left" } },
    .{ "zoom", &.{ "2", "1.5", "1" } },
    .{ "color-scheme", &.{ "dark", "light", "light dark", "normal" } },
    .{ "--a", &.{ "5px", "var(--b)", "inherit", "initial", "calc(var(--b) + 1px)", "1em" } },
    .{ "--b", &.{ "3px", "var(--a)", "2em", "unset" } },
    .{ "--col", &.{ "currentcolor", "red", "color-mix(in srgb, currentcolor, blue)" } },
    .{ "--r", &.{ "7px", "2em", "inherit", "initial" } },
    .{ "--rc", &.{ "currentcolor", "color-mix(in srgb, currentcolor 20%, red)", "light-dark(red, currentcolor)", "inherit" } },
    .{ "--x", &.{ "1", "2" } },
    .{ "--p3", &.{ "3em", "var(--p4)", "initial", "inherit", "var(--a)" } },
    .{ "--p17", &.{ "red", "var(--p3)" } },
    .{ "--p39", &.{ "1px", "var(--p38, 2px)" } },
    .{ "--q", &.{ "1", "var(--p17)" } },
    .{ "margin-top", &.{ "var(--p3, 1px)", "var(--p38)", "var(--q, 7px)" } },
    .{ "border-bottom-color", &.{ "var(--p17, blue)", "var(--p17)" } },
    .{ "all", &.{ "unset", "revert", "revert-layer", "inherit", "initial" } },
    .{ "content", &.{ "\"x\"", "attr(title)", "counter(c)", "open-quote", "none", "normal", "\"a\" attr(data-a)" } },
    .{ "counter-reset", &.{ "c 2", "none" } },
    .{ "counter-increment", &.{"c"} },
    .{ "quotes", &.{ "\"<\" \">\"", "auto", "none" } },
    .{ "math-depth", &.{ "auto-add", "add(2)", "3", "add(-1)" } },
    .{ "math-style", &.{ "compact", "normal" } },
    .{ "text-transform", &.{ "uppercase", "math-auto" } },
    .{ "visibility", &.{ "hidden", "inherit" } },
    .{ "list-style-type", &.{ "square", "decimal", "inherit" } },
    .{ "transition", &.{"color 1s"} },
    .{ "animation", &.{ "spin 1s", "none" } },
    .{ "container-type", &.{ "inline-size", "size", "normal" } },
    .{ "container-name", &.{"box"} },
    .{ "-webkit-text-fill-color", &.{ "currentcolor", "color-mix(in srgb, currentcolor, red)" } },
    .{ "outline", &.{"1px solid color-mix(in srgb, currentcolor 50%, red)"} },
    .{ "caret-color", &.{ "rgb(from currentcolor b g r)", "auto" } },
    .{ "accent-color", &.{"currentcolor"} },
    .{ "hyphens", &.{"auto"} },
    .{ "-webkit-box-orient", &.{"vertical"} },
    .{ "-webkit-line-clamp", &.{"2"} },
    .{ "justify-items", &.{ "legacy center", "inherit", "start" } },
};

/// A page of few rules and values, so that many elements are styled
/// alike: those that tell apart elements of one parent's style - the
/// box their boxes go into, their containers' sizes, the root's font.
const focused_selectors = [_][]const u8{ "div", "p", "span", ".c0", ".c1", ".c2", ":root", ":root.c3", ".c4 > *", "div > p", "[data-a]", "#i0", "li" };

const focused_declarations = [_][]const u8{
    "container-type: inline-size",  "container-type: size",                                     "display: contents",         "display: flex",
    "display: grid",                "display: inline",                                          "display: block",            "display: -webkit-box",
    "font-size: 12px",              "font-size: 2rem",                                          "font-size: 20px",           "margin-left: 5cqw",
    "width: 10cqi",                 "height: 5cqh",                                             "margin-left: 1rem",         "line-height: 1rlh",
    "justify-items: legacy center", "justify-items: legacy",                                    "float: left",               "position: absolute",
    "--a: 1px",                     "margin-right: var(--a)",                                   "writing-mode: vertical-rl", "color: red",
    "color: currentcolor",          "border: 1px outset color-mix(in srgb, currentcolor, red)", "display: math",             "text-align: -webkit-center",
    "display: list-item",           "padding-left: 2rex",
};

pub fn writeFocusedSheet(w: *Writer, r: std.Random) Writer.Error!void {
    for (0..r.intRangeAtMost(usize, 3, 12)) |_| {
        try w.writeAll(focused_selectors[r.uintLessThan(usize, focused_selectors.len)]);
        try w.writeAll(" { ");
        for (0..r.intRangeAtMost(usize, 1, 3)) |_| {
            try w.writeAll(focused_declarations[r.uintLessThan(usize, focused_declarations.len)]);
            try w.writeAll("; ");
        }
        try w.writeAll("}\n");
    }
}

pub const Writer = std.Io.Writer;

fn writeCompound(w: *Writer, r: std.Random) Writer.Error!void {
    if (r.boolean()) try w.writeAll(types[r.uintLessThan(usize, types.len)]);
    for (0..r.intRangeAtMost(usize, if (r.boolean()) 1 else 0, 2)) |_| try w.writeAll(pieces[r.uintLessThan(usize, pieces.len)]);
}

fn writeSelector(w: *Writer, r: std.Random, nested: bool) Writer.Error!void {
    for (0..r.intRangeAtMost(usize, 1, 2)) |k| {
        if (k > 0) try w.writeAll(", ");
        if (nested and r.boolean()) try w.writeAll(if (r.boolean()) "& " else "&");
        const before = w.end;
        try writeCompound(w, r);
        if (w.end == before) try w.writeAll("*");
        for (0..r.uintLessThan(usize, 3)) |_| {
            try w.writeAll(combinators[r.uintLessThan(usize, combinators.len)]);
            const at = w.end;
            try writeCompound(w, r);
            if (w.end == at) try w.writeAll("*");
        }
        if (r.uintLessThan(u8, 6) == 0) try w.writeAll(pseudo_elements[r.uintLessThan(usize, pseudo_elements.len)]);
    }
}

fn writeDeclarations(w: *Writer, r: std.Random) Writer.Error!void {
    for (0..r.intRangeAtMost(usize, 1, 5)) |_| {
        const d = declarations[r.uintLessThan(usize, declarations.len)];
        try w.print("{s}: {s}", .{ d[0], d[1][r.uintLessThan(usize, d[1].len)] });
        if (r.uintLessThan(u8, 7) == 0) try w.writeAll(" !important");
        try w.writeAll("; ");
    }
}

fn writeRule(w: *Writer, r: std.Random, depth: u8) Writer.Error!void {
    try writeSelector(w, r, depth > 0);
    try w.writeAll(" { ");
    try writeDeclarations(w, r);
    if (depth < 1 and r.uintLessThan(u8, 6) == 0) try writeRule(w, r, depth + 1);
    try w.writeAll("}\n");
}

/// The rules of the hosts' shadow tree (`Page.walkNode`).
pub fn writeShadowSheet(w: *Writer, r: std.Random) Writer.Error!void {
    for (0..r.intRangeAtMost(usize, 2, 10)) |_| {
        try w.writeAll(shadow_selectors[r.uintLessThan(usize, shadow_selectors.len)]);
        if (r.uintLessThan(u8, 4) == 0) try w.writeAll(pseudo_elements[r.uintLessThan(usize, 2)]);
        try w.writeAll(" { ");
        try writeDeclarations(w, r);
        try w.writeAll("}\n");
    }
}

pub fn writeSheet(w: *Writer, r: std.Random) Writer.Error!void {
    try w.writeAll("@layer l1, l2;\n");
    if (r.boolean()) try w.writeAll("@property --r { syntax: \"<length>\"; inherits: false; initial-value: 3px }\n");
    if (r.boolean()) try w.writeAll("@property --rc { syntax: \"<color>\"; inherits: true; initial-value: black }\n");
    try w.writeAll("@keyframes spin { to { color: red } }\n");
    if (r.boolean()) {
        // Many custom properties at the root, or a few.
        try w.writeAll(if (r.boolean()) ":root { " else "div { ");
        for (0..if (r.boolean()) 40 else 6) |k| try w.print("--p{d}: {d}px; ", .{ k, k });
        try w.writeAll("}\n");
    }
    for (0..r.intRangeAtMost(usize, 4, 24)) |_| {
        switch (r.uintLessThan(u8, 16)) {
            0 => {
                try w.print("@layer l{d} {{ ", .{r.intRangeAtMost(u8, 1, 2)});
                try writeRule(w, r, 0);
                try w.writeAll("}\n");
            },
            1 => {
                try w.writeAll(if (r.boolean()) "@scope (.c0) to (.c3) { " else "@scope (div) { :scope > ");
                try writeRule(w, r, 0);
                try w.writeAll("}\n");
            },
            2 => {
                const conditions = [_][]const u8{ "(min-width: 100px)", "box (width > 50px)", "style(--x: 1)", "(height < 200px)", "not style(--x: 2)" };
                try w.print("@container {s} {{ ", .{conditions[r.uintLessThan(usize, conditions.len)]});
                try writeRule(w, r, 0);
                try w.writeAll("}\n");
            },
            3 => {
                try w.writeAll(if (r.boolean()) "@media (min-width: 500px) { " else "@media (prefers-color-scheme: dark) { ");
                try writeRule(w, r, 0);
                try w.writeAll("}\n");
            },
            5 => {
                try w.writeAll(part_selectors[r.uintLessThan(usize, part_selectors.len)]);
                try w.writeAll(" { ");
                try writeDeclarations(w, r);
                try w.writeAll("}\n");
            },
            4 => {
                try w.writeAll("@starting-style { ");
                try writeRule(w, r, 0);
                try w.writeAll("}\n");
            },
            else => try writeRule(w, r, 0),
        }
    }
}

// --- the walks -----------------------------------------------------------------------

/// A font's measures as a font hook gives them: of its size alone, so
/// that a walk answers as another.
fn measures(_: *const css.FontHook, font: *const css.Font, size: f32, metrics: *css.FontMetrics) callconv(.c) bool {
    _ = font;
    metrics.* = .{ .x_height = size * 0.45, .cap_height = size * 0.7, .zero_advance = size * 0.55, .ideograph_advance = size, .script_scale_down = 0.7, .script_script_scale_down = 0.55 };
    return true;
}

pub const hook = css.FontHook{ .function = measures };

/// What a walk does with the elements it enters.
const Mode = enum { mark, mark_gather, gather, style };

pub const Page = struct {
    cascade: *Cascade,
    /// Styled ahead by this many walks (1.30, `Cascade.styleAhead`); 0
    /// for the walk alone.
    ahead: u32 = 0,
    /// The pseudo-elements styled ahead.
    pseudos: u32 = cascade_module.default_pseudos,
    /// How many elements the last walk had styled ahead.
    styled_ahead: u32 = 0,
    /// Styled ahead as StyleAheadTagList styles (`styleAheadAsked`): with
    /// one walk, nothing.
    asked: bool = false,
    /// The nodes, by bit, handed with their subtrees whole and without
    /// `order` in the walk after `styleAhead`, as html hands a `<th>`
    /// whose hints its parent decides: styled in the walk.
    loose: u64 = 0,
    /// The nodes, by bit, with a last child that the walks that look
    /// ahead and gather enter and the walk that styles never does, as
    /// html's inline SVG content.
    extra: u64 = 0,
    /// The nodes, by bit, whose children no walk enters, as a restyle
    /// walks the way down to what changed and the siblings before it.
    pruned: u64 = 0,
    /// How many loose elements are open.
    loose_open: u32 = 0,
    /// What the walk after `styleAhead` hands for an element styled
    /// ahead, by depth: no more than html keeps of it.
    handed: [24]css.Element = undefined,
    blocks: [styles.len + hints.len]*sheet_module.Declarations = undefined,
    marks: [max_nodes * 4 * 16]u32 = undefined,
    words: u32 = 0,
    /// The elements entered so far in this walk, the shadow trees' too:
    /// where each one's marks are.
    order: usize = 0,
    styles: std.ArrayList(?*const css.Style) = .empty,
    /// What each open element was given, by depth, and its first line.
    open: [24]?*const css.Style = @splat(null),
    lines: [24]?*const css.Style = @splat(null),

    /// The tree walked: its marks first where the sheets look ahead,
    /// then styled; every style it is given, and those it asks for of
    /// each element, kept in `styles` in order.
    pub fn walk(page: *Page, doc: *const Doc) !void {
        const c = page.cascade;
        page.styles.clearRetainingCapacity();
        if (page.ahead > 0) return page.walkAhead(doc);
        if (page.words > 0) {
            @memset(&page.marks, 0);
            c.restart();
            c.settings.mark_walk = true;
            page.order = 0;
            try page.walkNode(doc, 0, 0, false, .mark);
        }
        c.restart();
        page.order = 0;
        try page.walkNode(doc, 0, 0, false, .style);
        c.restart();
    }

    /// The tree gathered - in the walk that marks where the sheets look
    /// ahead, on a cascade of several walks -, styled ahead, and walked
    /// again answered from that.
    fn walkAhead(page: *Page, doc: *const Doc) !void {
        const c = page.cascade;
        c.restart();
        page.order = 0;
        if (page.words > 0) {
            @memset(&page.marks, 0);
            try page.walkNode(doc, 0, 0, false, .mark_gather);
        } else try page.walkNode(doc, 0, 0, false, .gather);
        page.styled_ahead = if (page.asked) c.styleAheadAsked(page.pseudos, page.ahead) else c.styleAhead(page.pseudos, page.ahead);
        page.order = 0;
        try page.walkNode(doc, 0, 0, false, .style);
        c.restart();
    }

    /// Node `i` and what is in it: a host's shadow tree - a `div` of
    /// `part="label"` holding a slot that holds the host's children, and
    /// a `span` of `part="tail"` - in place of its children.
    fn walkNode(page: *Page, doc: *const Doc, i: usize, depth: usize, slotted: bool, mode: Mode) !void {
        const c = page.cascade;
        const node = &doc.nodes[i];
        // Its place among its siblings.
        var index: u32 = 1;
        var count: u32 = 0;
        var type_index: u32 = 1;
        var type_count: u32 = 0;
        const parent_end = if (node.depth == 0) doc.count else parentEnd(doc, i);
        var k = if (node.depth == 0) 0 else parentOf(doc, i) + 1;
        while (k < parent_end) : (k = doc.end(k)) {
            count += 1;
            if (k < i) index += 1;
            if (doc.nodes[k].name == node.name) {
                type_count += 1;
                if (k < i) type_index += 1;
            }
        }
        var classes: [class_names.len][*:0]const u8 = undefined;
        var class_count: u32 = 0;
        for (class_names, 0..) |name, bit| if (node.classes & (@as(u8, 1) << @intCast(bit)) != 0) {
            classes[class_count] = name;
            class_count += 1;
        };
        var attributes: [4]css.Attribute = undefined;
        var attribute_count: u32 = 0;
        if (node.data) |d| {
            attributes[attribute_count] = .{ .name = "data-a", .value = data_values[d] };
            attribute_count += 1;
        }
        if (node.title) {
            attributes[attribute_count] = .{ .name = "title", .value = "t" };
            attribute_count += 1;
        }
        if (node.lang) |l| {
            attributes[attribute_count] = .{ .name = "lang", .value = langs[l] };
            attribute_count += 1;
        }
        const name = names[node.name];
        const namespace: ?[*:0]const u8 = if (node.name >= 7 and node.name <= 9) element.mathml_namespace else if (node.name >= 10) element.svg_namespace else null;
        const host = node.host and namespace == null;
        var e = css.Element{
            .name = name,
            .namespace = namespace,
            .id = if (node.id) |n| ids[n].ptr else null,
            .classes = &classes,
            .class_count = class_count,
            .attributes = &attributes,
            .attribute_count = attribute_count,
            .lang = if (node.lang) |l| langs[l].ptr else null,
            .state = .{ .hover = node.hover, .focus = node.focus, .checked = node.checked },
            .index = index,
            .count = count,
            .type_index = type_index,
            .type_count = type_count,
            .flags = .{ .root = i == 0, .empty = doc.end(i) == i + 1 and !host, .rtl = node.rtl, .not_html = namespace != null, .container_laid = node.container != null, .slotted = slotted, .starting_style = node.starting },
            .style = if (node.style) |s| @ptrCast(page.blocks[s]) else null,
            .hints = if (node.hints) |h| @ptrCast(page.blocks[styles.len + h]) else null,
            .shadow_tree = if (host) 1 else 0,
            .animation_time_count = 1,
            .animation_times = animation_times[node.time..].ptr,
        };
        if (node.container) |size| {
            e.container_width = size[0];
            e.container_height = size[1];
        }
        const loose = page.ahead > 0 and page.loose & bitOf(i) != 0;
        if (loose) page.loose_open += 1;
        defer if (loose) {
            page.loose_open -= 1;
        };
        try page.enter(&e, depth, mode);
        if (host) {
            try c.enterShadow(null);
            const label = [_]css.Attribute{.{ .name = "part", .value = "label" }};
            const tail = [_]css.Attribute{.{ .name = "part", .value = "tail c1" }};
            const sd = [_][*:0]const u8{"sd"};
            var div = css.Element{ .name = "div", .classes = &sd, .class_count = 1, .attributes = &label, .attribute_count = 1, .count = 2, .state = .{ .hover = node.focus } };
            try page.enter(&div, depth + 1, mode);
            var slot = css.Element{ .name = "slot", .flags = .{ .empty = doc.end(i) == i + 1 } };
            try page.enter(&slot, depth + 2, mode);
            var child = i + 1;
            while (child < doc.end(i)) : (child = doc.end(child)) try page.walkNode(doc, child, depth + 3, true, mode);
            c.leave();
            c.leave();
            var span = css.Element{ .name = "span", .attributes = &tail, .attribute_count = 1, .index = 2, .count = 2, .type_index = 1, .type_count = 1, .flags = .{ .empty = true } };
            try page.enter(&span, depth + 1, mode);
            c.leave();
            c.leaveShadow();
        } else {
            var child = i + 1;
            var kids: u32 = 0;
            const end = if (page.pruned & bitOf(i) != 0) child else doc.end(i);
            while (child < end) : (child = doc.end(child)) {
                try page.walkNode(doc, child, depth + 1, false, mode);
                kids += 1;
            }
            if (page.extra & bitOf(i) != 0) {
                if (mode == .style) {
                    page.order += 1;
                } else {
                    var x = css.Element{ .name = "style", .namespace = namespace, .index = kids + 1, .count = kids + 1, .type_index = 1, .type_count = 1, .flags = .{ .empty = true, .not_html = namespace != null } };
                    try page.enter(&x, depth + 1, mode);
                    c.leave();
                }
            }
        }
        c.leave();
    }

    /// An element entered, styled, and asked for its pseudo-elements and
    /// for the styles it takes on a first line.
    fn enter(page: *Page, e: *css.Element, depth: usize, mode: Mode) !void {
        const c = page.cascade;
        if (page.words > 0) e.marks = page.marks[page.order * page.words ..].ptr;
        e.order = @intCast(page.order);
        e.flags.ordered = page.ahead > 0;
        page.order += 1;
        switch (mode) {
            .mark => {
                _ = try c.enter(e);
                return;
            },
            .mark_gather => {
                _ = c.mark(e);
                return;
            },
            .gather => {
                _ = c.gather(e);
                return;
            },
            .style => {},
        }
        // Of an element styled ahead, html keeps and hands no more than
        // this; a loose one it hands whole, without `order`.
        var given = e;
        // Nothing styled ahead: html walks as before, every element whole.
        if (page.ahead > 0 and page.styled_ahead == 0) e.flags.ordered = false;
        if (page.ahead > 0 and page.styled_ahead > 0) {
            if (page.loose_open > 0) {
                e.flags.ordered = false;
            } else {
                given = &page.handed[depth];
                given.* = .{
                    .name = e.name,
                    .namespace = e.namespace,
                    .flags = .{ .ordered = true, .starting_style = e.flags.starting_style },
                    .order = e.order,
                    .marks = e.marks,
                    .shadow_tree = e.shadow_tree,
                    .style = e.style,
                    .hints = e.hints,
                    .time = e.time,
                    .animation_time_count = e.animation_time_count,
                    .animation_times = e.animation_times,
                    .transitions = e.transitions,
                };
            }
        }
        const style = try c.enter(given);
        try page.styles.append(testing.allocator, style);
        page.open[depth] = style;
        page.lines[depth] = null;
        const own = style orelse return;
        try page.styles.append(testing.allocator, try c.stylePseudo(.before));
        try page.styles.append(testing.allocator, try c.stylePseudo(.after));
        try page.styles.append(testing.allocator, try c.stylePseudo(.marker));
        const line = try c.styleOver(.first_line, 0, own);
        page.lines[depth] = line;
        try page.styles.append(testing.allocator, line);
        try page.styles.append(testing.allocator, try c.styleOver(.first_letter, 0, own));
        try page.styles.append(testing.allocator, try c.styleOver(.selection, 0, own));
        if (line) |l| try page.styles.append(testing.allocator, try c.styleOver(.before, 0, l));
        if (depth > 0) {
            // On its parent's first line, and the parent's first line
            // over it; as it starts.
            if (page.lines[depth - 1]) |l| try page.styles.append(testing.allocator, try c.styleOver(null, 0, l));
            try page.styles.append(testing.allocator, try c.styleOver(.first_line, 1, own));
            if (page.open[depth - 1]) |p| {
                given.flags.starting_style = true;
                try page.styles.append(testing.allocator, try c.styleOver(null, 0, p));
                given.flags.starting_style = false;
            }
        }
    }
};

fn bitOf(i: usize) u64 {
    return @as(u64, 1) << @intCast(i % 64);
}

fn parentOf(doc: *const Doc, i: usize) usize {
    var k = i;
    while (k > 0) {
        k -= 1;
        if (doc.nodes[k].depth < doc.nodes[i].depth) return k;
    }
    return 0;
}

fn parentEnd(doc: *const Doc, i: usize) usize {
    return doc.end(parentOf(doc, i));
}

/// The page's tree styled with the styles shared and without, in either
/// order: the same styles.
fn compare(page: *Page, doc: *const Doc, r: std.Random, sheet_text: []const u8, shadow_text: []const u8, seed: u64, round: usize) !void {
    const c = page.cascade;
    var other: std.ArrayList(?*const css.Style) = .empty;
    defer other.deinit(testing.allocator);
    const shared_first = r.boolean();
    c.shortcuts = shared_first;
    try page.walk(doc);
    try other.appendSlice(testing.allocator, page.styles.items);
    c.shortcuts = !shared_first;
    try page.walk(doc);
    c.shortcuts = true;
    const with = if (shared_first) other.items else page.styles.items;
    const without = if (shared_first) page.styles.items else other.items;
    if (std.mem.eql(?*const css.Style, with, without)) return;
    std.debug.print("seed {d}, change {d}: the styles differ\n{s}\nshadow tree:\n{s}\n", .{ seed, round, sheet_text, shadow_text });
    for (doc.nodes[0..doc.count], 0..) |node, i| {
        std.debug.print("  {d}: depth {d} {s} classes {b} id {?d} data {?d} title {} lang {?d} hover {} focus {} rtl {} container {?any} style {?d} hints {?d} host {}\n", .{ i, node.depth, names[node.name], node.classes, node.id, node.data, node.title, node.lang, node.hover, node.focus, node.rtl, node.container, node.style, node.hints, node.host });
    }
    if (with.len != without.len) {
        std.debug.print("{d} styles shared, {d} not\n", .{ with.len, without.len });
    } else for (with, without, 0..) |x, y, n| {
        if (x == y) continue;
        std.debug.print("style {d}: 0x{x} shared, 0x{x} not\n", .{ n, if (x) |p| @intFromPtr(p) else 0, if (y) |p| @intFromPtr(p) else 0 });
        if (x != null and y != null) {
            inline for (@typeInfo(css.Style).@"struct".fields) |f| {
                if (@field(x.?, f.name) != @field(y.?, f.name)) std.debug.print("  group {s} differs\n", .{f.name});
            }
        }
    }
    return error.TestExpectedEqual;
}

fn runPage(seed: u64) !void {
    var prng = std.Random.DefaultPrng.init(seed);
    const r = prng.random();
    var text_buffer: [16 * 1024]u8 = undefined;
    var w = Writer.fixed(&text_buffer);
    const focused = r.boolean();
    (if (focused) writeFocusedSheet(&w, r) else writeSheet(&w, r)) catch return; // too long: another page
    const text = w.buffered();
    var shadow_buffer: [8 * 1024]u8 = undefined;
    var shadow_writer = Writer.fixed(&shadow_buffer);
    writeShadowSheet(&shadow_writer, r) catch return;
    const shadow_text = shadow_writer.buffered();
    var settings = cascade_module.Settings{
        .width = if (r.boolean()) 400 else 1024,
        .dark = r.boolean(),
        .quirks = r.uintLessThan(u8, 4) == 0,
        .language = if (r.boolean()) "en" else "",
    };
    if (r.boolean()) settings.font_hook = &hook;
    var page = Page{ .cascade = try Cascade.init(test_memory, settings) };
    var made: usize = 0;
    defer {
        page.cascade.deinit();
        page.styles.deinit(testing.allocator);
    }
    const sheet = try sheet_module.parse(test_memory, text, .{});
    defer sheet_module.dispose(sheet);
    const shadow_sheet = try sheet_module.parse(test_memory, shadow_text, .{ .tree = 1 });
    defer sheet_module.dispose(shadow_sheet);
    defer for (page.blocks[0..made]) |b| sheet_module.disposeDeclarations(b);
    for (styles ++ hints, 0..) |block, i| {
        page.blocks[i] = try sheet_module.parseDeclarations(test_memory, block);
        made += 1;
    }
    try page.cascade.addSheet(sheet);
    try page.cascade.addSheet(shadow_sheet);
    if (try page.cascade.usesLookAhead()) page.words = try page.cascade.markWords();
    if (page.words > 16) return;
    var doc = Doc.random(r);
    for (0..changes) |round| {
        try compare(&page, &doc, r, text, shadow_text, seed, round);
        for (0..r.intRangeAtMost(usize, 1, 3)) |_| doc.change(r);
    }
}

test "styles shared (1.29) are the styles worked out without sharing: random pages, changed and styled again" {
    for (0..pages) |n| try runPage(0x5_4A2ED + n);
}
