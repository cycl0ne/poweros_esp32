// SPDX-License-Identifier: MIT
//! A style sheet read: its style rules made flat, in the order they
//! cascade, each with the layer, scope and conditions it is in; and its
//! other at-rules kept for what reads them.
//!
//! **Nesting made flat.** A rule nested in a rule (`.a { .b { } }`) is a
//! rule of its own after its parent, its selectors read relative to the
//! parent's (`&`); declarations after a nested rule are a rule of their
//! own too, with the parent's selectors (`&`), as CSS Nesting's nested
//! declarations rule is. A group rule - `@media`, `@supports`, `@layer`,
//! `@scope`, `@container`, `@starting-style` - gives the rules in it its
//! condition, layer or scope, at the top or in a rule.
//!
//! **`@supports` is answered now** (`supports.zig`): what the library
//! reads does not change, so a block whose condition is false is passed
//! over. `@media` and `@container` are kept as conditions, answered by
//! the cascade against its screen and, from row 13, a container.
//!
//! **Layers** are numbered as the sheet names them first, each with the
//! layer it is in; the cascade puts the layers of all its sheets in one
//! order. **Scopes** keep their two selector lists; a rule in one has its
//! selectors read relative to `:where(:scope)`, so that one without
//! `:scope` or `&` matches below the scope's root, as CSS Cascade 6 has
//! it.
//!
//! **`@import`** is kept with its address, layer and media for the caller
//! to fetch and hand back (`attach`); `@namespace` gives the selectors
//! their namespaces. `@property` is read into a registration. The rest -
//! `@font-face`, `@counter-style`, `@keyframes`, `@page`,
//! `@font-feature-values`, `@font-palette-values`, `@view-transition` -
//! is kept as its block, for the rows that use it.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("memory.zig");
const Memory = memory_module.Memory;
const List = memory_module.List;
const input = @import("input.zig");
const syntax = @import("syntax.zig");
const grammar = @import("grammar.zig");
const properties = @import("properties.zig");
const selectors = @import("selectors.zig");
const media = @import("media.zig");
const supports = @import("supports.zig");
const custom = @import("custom.zig");

pub const Error = error{OutOfMemory};

/// No index: no layer, scope, condition or parent.
pub const none: u32 = std.math.maxInt(u32);

pub const Origin = enum(u8) { user_agent, user, author };

/// A custom property declared: its name and its value as written.
pub const Custom = struct {
    /// The name, `--` and all, and the value: parts of the text.
    name: []const u8,
    value: []const u8,
    important: bool,
};

/// A declaration block: its longhands' declarations and its custom
/// properties, ranges of the lists they are kept in.
pub const Block = struct {
    first: u32 = 0,
    count: u32 = 0,
    first_custom: u32 = 0,
    custom_count: u32 = 0,
    /// Whether any of them is `!important`: else the cascade passes
    /// over its important part.
    important: bool = false,

    pub fn isEmpty(block: Block) bool {
        return block.count == 0 and block.custom_count == 0;
    }
};

/// What declarations are kept in: a sheet's text, its values and the
/// longhands and custom properties its blocks declare.
pub const Declared = struct {
    memory: Memory,
    /// The text the values were read from, decoded: the sheet's own.
    text: []u8 = &.{},
    values: syntax.Values = .{ .text = "" },
    store: grammar.Store = .{},
    declarations: List(properties.Declaration) = .{},
    customs: List(Custom) = .{},
    /// The address of the sheet they are in, which their `url()`s are
    /// read against: the sheet's own copy; empty for none.
    address: []const u8 = "",
    /// A user agent's sheet's, whose values may use Blink's `-internal-`
    /// keywords (`properties.Options.user_agent`, since 1.32).
    user_agent: bool = false,

    pub fn deinit(d: *Declared) void {
        d.customs.deinit(d.memory);
        d.declarations.deinit(d.memory);
        d.store.deinit(d.memory);
        d.values.deinit(d.memory);
        d.memory.free(u8, d.text);
    }

    /// A block's declarations read: each one the library knows with a
    /// value it takes; the others passed over.
    pub fn readBlock(d: *Declared, items: []const syntax.Item) Error!Block {
        var block = Block{ .first = @intCast(d.declarations.len), .first_custom = @intCast(d.customs.len) };
        for (items) |item| {
            if (item.kind != .declaration) continue;
            try d.readDeclaration(item);
        }
        block.count = @intCast(d.declarations.len - block.first);
        block.custom_count = @intCast(d.customs.len - block.first_custom);
        for (d.declarationsOf(block)) |declaration| block.important = block.important or declaration.important;
        for (d.customsOf(block)) |declaration| block.important = block.important or declaration.important;
        return block;
    }

    fn readDeclaration(d: *Declared, item: syntax.Item) Error!void {
        const name = d.values.string(item.name);
        if (syntax.isCustomName(name)) {
            if (!d.customs.append(d.memory, .{ .name = name, .value = d.textOf(item.prelude), .important = item.important })) return error.OutOfMemory;
            return;
        }
        const property = properties.lookup(name) orelse return;
        if (item.prelude.isEmpty()) return;
        _ = try properties.parseWith(d.memory, &d.values, &d.store, property, item.prelude, item.important, &d.declarations, .{ .user_agent = d.user_agent });
    }

    /// The text of a range of values, as written.
    pub fn textOf(d: *const Declared, range: syntax.Range) []const u8 {
        if (range.isEmpty()) return "";
        const items = d.values.items();
        var last = range.start;
        var i = range.start;
        while (i < range.end) : (i = items[i].end) last = i;
        return d.values.text[items[range.start].from..items[last].to];
    }

    pub fn declarationsOf(d: *const Declared, block: Block) []const properties.Declaration {
        return d.declarations.items()[block.first..][0..block.count];
    }

    pub fn customsOf(d: *const Declared, block: Block) []const Custom {
        return d.customs.items()[block.first_custom..][0..block.custom_count];
    }
};

/// A style rule: its selectors and its declarations, and what it is in.
pub const Rule = struct {
    selectors: *selectors.SelectorList,
    block: Block,
    /// The layer, scope and condition it is in: indices of the sheet's
    /// lists, or `none`.
    layer: u32 = none,
    scope: u32 = none,
    condition: u32 = none,
};

/// A layer the sheet names: its own name and the layer it is in.
pub const Layer = struct {
    parent: u32 = none,
    /// Empty for an anonymous layer (`@layer { }`), which is a layer of
    /// its own wherever it is.
    name: []const u8,
};

/// A condition rules are under: `@media`, `@container`, or
/// `@starting-style`, which holds only for a transition's start (row
/// 15). The condition it is in is under its parent. `@container`'s
/// holds for some elements: the cascade asks it of each (row 13).
pub const Condition = struct {
    parent: u32 = none,
    kind: enum(u8) { media, container, starting_style },
    /// `@media`'s queries; `@container`'s conditions
    /// (`media.parseContainer`).
    queries: ?*media.MediaList = null,
    /// `@container`'s prelude, as written.
    prelude: syntax.Range = .{},
};

/// An `@scope` rule: the roots' selectors (null: the root of the tree)
/// and the limits'. A scope in a scope has its roots inside its
/// parent's.
pub const Scope = struct {
    parent: u32 = none,
    start: ?*selectors.SelectorList = null,
    end: ?*selectors.SelectorList = null,
};

pub const Import = struct {
    /// The address as written, ended by a zero for the caller.
    address: [:0]const u8,
    /// The layer the imported sheet's rules go into, or `none`.
    layer: u32 = none,
    /// How many of the sheet's layers were named before it: the
    /// imported sheet's layers come after those and before the rest.
    layers_before: u32 = 0,
    queries: ?*media.MediaList = null,
    /// The sheet, once the caller has fetched it.
    sheet: ?*Sheet = null,
};

/// An at-rule kept as written for the row that reads it.
pub const Kept = struct {
    kind: KeptKind,
    /// The at-rule's prelude and its block's contents.
    prelude: syntax.Range,
    block: syntax.Range,
    layer: u32 = none,
    condition: u32 = none,
};

/// A `@keyframes` rule read (1.17): its name and its keyframes, the
/// sheet's `keyframe_list` from `first`, `count` of them, in the order
/// they were written.
pub const KeyframesRule = struct {
    name: []const u8,
    layer: u32 = none,
    condition: u32 = none,
    first: u32 = 0,
    count: u32 = 0,
};

/// A keyframe: one of its selector's offsets - from 0 to 1, of a view
/// timeline's `range` where it names one - and its declarations, but
/// those marked `!important`. A selector of several offsets makes one
/// keyframe for each, sharing the declarations.
pub const Keyframe = struct {
    offset: f32,
    range: css.RangeName = .normal,
    block: Block,
};

/// A `@position-try` rule read (1.42): its name and the declarations it
/// keeps (`positionTry`).
pub const PositionTryRule = struct {
    name: []const u8,
    layer: u32 = none,
    condition: u32 = none,
    block: Block = .{},
};

pub const KeptKind = enum(u8) {
    font_face,
    counter_style,
    keyframes,
    page,
    font_feature_values,
    font_palette_values,
    view_transition,
};

/// Whether `@position-try` keeps a declaration of the property (1.42).
pub fn positionTryKeeps(name: []const u8) bool {
    const kept = [_][]const u8{
        "top",                "right",             "bottom",              "left",               "inset",            "inset-block",
        "inset-inline",       "inset-block-start", "inset-block-end",     "inset-inline-start", "inset-inline-end", "margin",
        "margin-top",         "margin-right",      "margin-bottom",       "margin-left",        "margin-block",     "margin-inline",
        "margin-block-start", "margin-block-end",  "margin-inline-start", "margin-inline-end",  "width",            "height",
        "min-width",          "min-height",        "max-width",           "max-height",         "inline-size",      "block-size",
        "min-inline-size",    "min-block-size",    "max-inline-size",     "max-block-size",     "align-self",       "justify-self",
        "place-self",         "position-anchor",   "position-area",
    };
    for (kept) |k| if (std.ascii.eqlIgnoreCase(name, k)) return true;
    return false;
}

/// A keyframe selector's offsets, into `out`; null where one does not
/// read.
fn keyframeOffsets(values: *const syntax.Values, range: syntax.Range, out: []Keyframe) ?usize {
    var cursor = syntax.Cursor.of(values, range);
    var n: usize = 0;
    while (true) {
        cursor.skipWhitespace();
        if (cursor.done() or n == out.len) return null;
        var k = Keyframe{ .offset = 0, .block = .{} };
        switch (cursor.kind()) {
            .ident => {
                const word = values.string(cursor.value().value);
                if (std.ascii.eqlIgnoreCase(word, "from")) {
                    k.offset = 0;
                } else if (std.ascii.eqlIgnoreCase(word, "to")) {
                    k.offset = 1;
                } else {
                    var lower: [16]u8 = undefined;
                    if (word.len > lower.len) return null;
                    for (word, 0..) |c, i| lower[i] = if (c == '-') '_' else std.ascii.toLower(c);
                    k.range = std.meta.stringToEnum(css.RangeName, lower[0..word.len]) orelse return null;
                    if (k.range == .normal or k.range == .scroll) return null;
                    cursor.skip();
                    cursor.skipWhitespace();
                    if (cursor.done() or cursor.kind() != .percentage) return null;
                    k.offset = @floatCast(cursor.value().number / 100);
                }
            },
            .percentage => {
                const p = cursor.value().number;
                if (p < 0 or p > 100) return null;
                k.offset = @floatCast(p / 100);
            },
            else => return null,
        }
        out[n] = k;
        n += 1;
        cursor.skip();
        cursor.skipWhitespace();
        if (cursor.done()) return n;
        if (cursor.kind() != .comma) return null;
        cursor.skip();
    }
}

pub const Namespace = selectors.Namespaces.Prefix;

/// What a sheet is read with.
pub const Options = struct {
    origin: Origin = .author,
    /// The shadow tree whose sheet it is, as the caller numbers them from
    /// 1; 0 for the document's (`CSSA_Tree`, row 19).
    tree: u32 = 0,
    /// The address its `url()`s are read against.
    address: ?[]const u8 = null,
    /// The media it is for (`<link media>`).
    media: ?[]const u8 = null,
    /// The encoding the protocol names, and the referring document's.
    charset: ?[]const u8 = null,
    document_charset: ?[]const u8 = null,
};

pub const Sheet = struct {
    declared: Declared,
    origin: Origin,
    /// The shadow tree whose sheet it is (`Options.tree`): an author
    /// sheet styles that tree's elements alone; 0 for the document's.
    /// An imported sheet counts as its importer's tree.
    tree: u32 = 0,
    address: []u8 = &.{},
    rules: List(Rule) = .{},
    layers: List(Layer) = .{},
    conditions: List(Condition) = .{},
    scopes: List(Scope) = .{},
    imports: List(Import) = .{},
    /// The sheet this one is an import of, once it is attached to it.
    importer: ?*Sheet = null,
    /// The prefixes `@namespace` declares, and the default namespace.
    namespaces: List(Namespace) = .{},
    default_namespace: ?[]const u8 = null,
    registrations: List(custom.Registration) = .{},
    kept: List(Kept) = .{},
    /// Its `@keyframes` rules, read (1.17).
    keyframes: List(KeyframesRule) = .{},
    keyframe_list: List(Keyframe) = .{},
    /// Its `@position-try` rules, read (1.42).
    position_tries: List(PositionTryRule) = .{},
    /// The sheet's own media (`CSSA_Media`); null for all.
    queries: ?*media.MediaList = null,
    /// Selector lists the sheet made itself: `&` for declarations after
    /// nested rules, and `:where(:scope)` for a scope's - read from
    /// `synthetic`.
    synthetic: syntax.Values = .{ .text = "" },
    /// Every selector list, to be given back.
    lists: List(*selectors.SelectorList) = .{},
    media_lists: List(*media.MediaList) = .{},

    pub fn memory(sheet: *const Sheet) Memory {
        return sheet.declared.memory;
    }

    pub fn deinit(sheet: *Sheet) void {
        const m = sheet.memory();
        for (sheet.lists.items()) |list| {
            list.deinit(m);
            m.destroy(selectors.SelectorList, list);
        }
        sheet.lists.deinit(m);
        for (sheet.media_lists.items()) |list| {
            list.deinit(m);
            m.destroy(media.MediaList, list);
        }
        sheet.media_lists.deinit(m);
        for (sheet.registrations.items()) |*r| r.syntax.deinit(m);
        sheet.registrations.deinit(m);
        sheet.rules.deinit(m);
        sheet.layers.deinit(m);
        sheet.conditions.deinit(m);
        sheet.scopes.deinit(m);
        for (sheet.imports.items()) |import| {
            m.free(u8, @constCast(import.address.ptr)[0 .. import.address.len + 1]);
            if (import.sheet) |imported| dispose(imported);
        }
        sheet.imports.deinit(m);
        sheet.namespaces.deinit(m);
        sheet.kept.deinit(m);
        sheet.keyframes.deinit(m);
        sheet.keyframe_list.deinit(m);
        sheet.position_tries.deinit(m);
        sheet.synthetic.deinit(m);
        m.free(u8, sheet.address);
        sheet.declared.deinit();
    }

    /// The sheet the caller fetched for the `index`-th import; the
    /// imported sheet is then the importing one's until it is given back,
    /// and one there before it is given back now. False past the last
    /// import, for a sheet that is this one or imports it - a sheet is
    /// never in itself - and for one that would stand deeper than
    /// `max_import_depth` imports, with what it imports, below the sheet
    /// no other imports.
    pub fn attach(sheet: *Sheet, index: u32, imported: *Sheet) bool {
        if (index >= sheet.imports.len) return false;
        if (imported.contains(sheet)) return false;
        if (sheet.importDepth() + 1 + imported.importHeight() > max_import_depth) return false;
        const slot = &sheet.imports.items()[index];
        if (slot.sheet) |old| if (old != imported) dispose(old);
        slot.sheet = imported;
        imported.importer = sheet;
        return true;
    }

    /// Whether `other` is this sheet or one imported into it, however
    /// deep: whether the sheets `other` is an import of reach this one.
    fn contains(sheet: *const Sheet, other: *const Sheet) bool {
        var at: ?*const Sheet = other;
        while (at) |one| : (at = one.importer) {
            if (one == sheet) return true;
        }
        return false;
    }

    /// How many imports deep the sheet stands: 0 for one nothing imports.
    fn importDepth(sheet: *const Sheet) u32 {
        var n: u32 = 0;
        var at = sheet.importer;
        while (at) |one| : (at = one.importer) n += 1;
        return n;
    }

    /// How many imports deep what the sheet imports goes: 0 for none.
    /// No more than `max_import_depth`, as `attach` keeps it, so the
    /// recursion is bounded.
    fn importHeight(sheet: *const Sheet) u32 {
        var most: u32 = 0;
        for (sheet.imports.items()) |import| {
            if (import.sheet) |imported| most = @max(most, 1 + imported.importHeight());
        }
        return most;
    }

    pub fn declarationsOf(sheet: *const Sheet, rule: *const Rule) []const properties.Declaration {
        return sheet.declared.declarationsOf(rule.block);
    }

    /// A layer's names from the outermost in, into `out`; its depth.
    pub fn layerPath(sheet: *const Sheet, layer: u32, out: [][]const u8) usize {
        var n: usize = 0;
        var at = layer;
        while (at != none and n < out.len) : (at = sheet.layers.items()[at].parent) n += 1;
        var i = n;
        at = layer;
        while (i > 0) : (at = sheet.layers.items()[at].parent) {
            i -= 1;
            out[i] = sheet.layers.items()[at].name;
        }
        return n;
    }
};

// --- reading --------------------------------------------------------------------------

/// Blink's `__qem` in a user agent's sheet (1.44): an em, the margin it
/// is of a quirky one (`tokens.Flags.quirky`); nowhere else a unit. And
/// its `-internal-quirk-inherit` (r36), a `color` as the body's: read
/// as `currentcolor` (its name the pool's) with the same flag.
fn quirkyEms(m: Memory, values: *syntax.Values) Error!void {
    var current: ?syntax.Text = null;
    for (values.list.items()) |*v| {
        if (v.kind == .ident and std.ascii.eqlIgnoreCase(values.string(v.value), "-internal-quirk-inherit")) {
            if (current == null) {
                current = .{ .start = @intCast(values.text.len + values.pool.len), .len = "currentcolor".len };
                if (!values.pool.appendSlice(m, "currentcolor")) return error.OutOfMemory;
            }
            v.flags.quirky = true;
            v.value = current.?;
            continue;
        }
        if (v.kind != .dimension or v.value.len != 5) continue;
        if (!std.mem.eql(u8, values.string(v.value), "__qem")) continue;
        v.flags.quirky = true;
        v.value.start += 3;
        v.value.len = 2;
    }
}

/// A sheet's bytes read. What it cannot read it passes over; it fails
/// only for memory.
pub fn parse(m: Memory, bytes: []const u8, options: Options) Error!*Sheet {
    const sheet = m.create(Sheet) orelse return error.OutOfMemory;
    sheet.* = .{ .declared = .{ .memory = m, .user_agent = options.origin == .user_agent }, .origin = options.origin, .tree = options.tree };
    errdefer {
        sheet.deinit();
        m.destroy(Sheet, sheet);
    }
    const decoded = try input.decode(m, bytes, .{ .protocol = options.charset, .environment = options.document_charset });
    sheet.declared.text = decoded.text;
    sheet.declared.values = try syntax.read(m, decoded.text, .{});
    if (options.origin == .user_agent) try quirkyEms(m, &sheet.declared.values);
    if (options.address) |address| {
        sheet.address = m.alloc(u8, address.len) orelse return error.OutOfMemory;
        @memcpy(sheet.address, address);
        sheet.declared.address = sheet.address;
    }
    sheet.synthetic = try syntax.read(m, synthetic_text, .{});
    var reader = Reader{ .sheet = sheet };
    if (options.media) |text| sheet.queries = try reader.mediaText(text);
    var items: List(syntax.Item) = .{};
    defer items.deinit(m);
    try syntax.rules(m, &sheet.declared.values, sheet.declared.values.all(), true, &items);
    try reader.topLevel(items.items());
    return sheet;
}

pub fn dispose(sheet: *Sheet) void {
    const m = sheet.memory();
    sheet.deinit();
    m.destroy(Sheet, sheet);
    if (m.releaseFn) |release| release(m.context);
}

/// The text the sheet's own selectors are read from: `&` (values 0 to
/// 1) and `:where(:scope)` (from 2).
const synthetic_text = "& :where(:scope)";
const ampersand_range = syntax.Range{ .start = 0, .end = 1 };
const where_scope_range = syntax.Range{ .start = 2, .end = 6 };

/// Where a rule stands: the rule it is nested in, and the layer, scope
/// and condition around it.
/// The most imports a sheet stands below the one no sheet imports: what
/// `attach` takes, and what the cascade reads.
pub const max_import_depth = 16;

/// The most blocks a rule is read in: style rules nested in each other,
/// and `@media`, `@supports`, `@layer`, `@scope`, `@container` and
/// `@starting-style` blocks, in any mix. What lies deeper is passed over,
/// which keeps the stack that reading takes in bounds. WebKit has bounded
/// the nesting of rules since 2023 (its bug 258272); 32 is what Firefox's
/// bug 2019102 proposes for nested `@media`, `@supports`, `@scope` and
/// `@container` rules, and further than sheets go.
const max_depth = 32;

const Context = struct {
    /// How many blocks the rule is in: 0 at the top level.
    depth: u32 = 0,
    /// The selectors `&` stands for: those of the style rule this one is
    /// nested in; null at the top level and right in a scope.
    parent: ?*selectors.SelectorList = null,
    /// Right in a scope's block, not in a style rule there: rules are
    /// relative to `:scope`, declarations are the root's.
    scoped: bool = false,
    layer: u32 = none,
    scope: u32 = none,
    condition: u32 = none,
};

const Reader = struct {
    sheet: *Sheet,
    /// Where the sheet is in what CSS allows first: `@import` only before
    /// any other rule but `@charset` and `@layer` statements, and
    /// `@namespace` before any other but those and `@import`.
    stage: enum { imports, namespaces, rules } = .imports,
    /// The `:where(:scope)` list a scope's rules are relative to.
    where_scope: ?*selectors.SelectorList = null,

    fn memory(r: *const Reader) Memory {
        return r.sheet.memory();
    }

    fn values(r: *const Reader) *const syntax.Values {
        return &r.sheet.declared.values;
    }

    fn name(r: *const Reader, item: syntax.Item) []const u8 {
        return r.values().string(item.name);
    }

    fn topLevel(r: *Reader, items: []const syntax.Item) Error!void {
        for (items) |item| {
            switch (item.kind) {
                .at_rule => {
                    const n = r.name(item);
                    if (std.ascii.eqlIgnoreCase(n, "charset")) continue;
                    if (std.ascii.eqlIgnoreCase(n, "import")) {
                        if (r.stage == .imports) try r.import(item);
                        continue;
                    }
                    if (std.ascii.eqlIgnoreCase(n, "namespace")) {
                        if (r.stage != .rules) {
                            r.stage = .namespaces;
                            try r.namespace(item);
                        }
                        continue;
                    }
                    // `@layer a, b;` keeps `@import` allowed after it.
                    if (std.ascii.eqlIgnoreCase(n, "layer") and item.block == null) {
                        try r.layerStatement(item, .{});
                        continue;
                    }
                    r.stage = .rules;
                    try r.atRule(item, .{});
                },
                .qualified_rule => {
                    r.stage = .rules;
                    try r.styleRule(item, .{});
                },
                else => {},
            }
        }
    }

    /// What a group rule holds: at the top level its rules; in a style
    /// rule declarations too, which apply to the parent's selectors.
    fn group(r: *Reader, block: u32, context: Context) Error!void {
        var items: List(syntax.Item) = .{};
        defer items.deinit(r.memory());
        try syntax.blockContents(r.memory(), r.values(), syntax.inside(r.values(), block), &items);
        try r.contents(items.items(), context);
    }

    /// Rules and declarations of a block, in order: each run of
    /// declarations a rule of its own after the rules before it. A block
    /// deeper than `max_depth` is passed over.
    fn contents(r: *Reader, items: []const syntax.Item, outer: Context) Error!void {
        if (outer.depth >= max_depth) return;
        var context = outer;
        context.depth += 1;
        var i: usize = 0;
        while (i < items.len) {
            const item = items[i];
            switch (item.kind) {
                .declaration => {
                    // A run of declarations: a rule of `&` (or of
                    // `:where(:scope)` directly in a scope).
                    var j = i;
                    while (j < items.len and items[j].kind != .at_rule and items[j].kind != .qualified_rule) j += 1;
                    const parent = context.parent orelse try r.scopeParent(context);
                    if (parent) |p| try r.declarationsRule(items[i..j], p, context);
                    i = j;
                    continue;
                },
                .qualified_rule => try r.styleRule(item, context),
                .at_rule => {
                    const n = r.name(item);
                    if (std.ascii.eqlIgnoreCase(n, "layer") and item.block == null) {
                        try r.layerStatement(item, context);
                    } else try r.atRule(item, context);
                },
                .invalid => {},
            }
            i += 1;
        }
    }

    /// The selectors declarations directly in a scope apply to:
    /// `:where(:scope)`; null outside a scope, where they apply to
    /// nothing.
    fn scopeParent(r: *Reader, context: Context) Error!?*selectors.SelectorList {
        if (!context.scoped) return null;
        return try r.whereScope();
    }

    fn whereScope(r: *Reader) Error!*selectors.SelectorList {
        if (r.where_scope) |list| return list;
        const list = (try r.selectorList(&r.sheet.synthetic, where_scope_range, .{ .relative = .scope })) orelse unreachable;
        r.where_scope = list;
        return list;
    }

    /// A rule of declarations alone: `&`, the rule they are in, or
    /// `:where(:scope)` right in a scope.
    fn declarationsRule(r: *Reader, items: []const syntax.Item, parent: *selectors.SelectorList, context: Context) Error!void {
        const block = try r.sheet.declared.readBlock(items);
        if (block.isEmpty()) return;
        const list = if (context.parent != null)
            (try r.selectorList(&r.sheet.synthetic, ampersand_range, .{ .parent = parent, .relative = .nesting })) orelse return
        else
            parent;
        try r.addRule(.{ .selectors = list, .block = block, .layer = context.layer, .scope = context.scope, .condition = context.condition });
    }

    /// What a selector list is read as, from where it stands.
    const Reading = struct {
        parent: ?*const selectors.SelectorList = null,
        relative: selectors.Relative = .none,
        pseudo_elements: bool = true,
    };

    fn addRule(r: *Reader, rule: Rule) Error!void {
        if (!r.sheet.rules.append(r.memory(), rule)) return error.OutOfMemory;
    }

    fn namespaces(r: *const Reader) selectors.Namespaces {
        return .{ .default = r.sheet.default_namespace, .prefixes = r.sheet.namespaces.items() };
    }

    /// A selector list read, kept by the sheet; null when it is none.
    fn selectorList(r: *Reader, from: *const syntax.Values, range: syntax.Range, reading: Reading) Error!?*selectors.SelectorList {
        const m = r.memory();
        const parse_context = selectors.ParseContext{
            .namespaces = r.namespaces(),
            .parent = reading.parent,
            .relative = reading.relative,
            .pseudo_elements = reading.pseudo_elements,
            .user_agent = r.sheet.origin == .user_agent,
        };
        var list = (try selectors.parse(m, from, range, parse_context)) orelse return null;
        const kept = m.create(selectors.SelectorList) orelse {
            list.deinit(m);
            return error.OutOfMemory;
        };
        kept.* = list;
        if (!r.sheet.lists.append(m, kept)) {
            kept.deinit(m);
            m.destroy(selectors.SelectorList, kept);
            return error.OutOfMemory;
        }
        return kept;
    }

    /// A style rule, and the rules nested in it after it.
    fn styleRule(r: *Reader, item: syntax.Item, context: Context) Error!void {
        const block_index = item.block orelse return;
        // Nested in a rule, relative to it; right in a scope, to its root.
        const reading = Reading{
            .parent = context.parent,
            .relative = if (context.parent != null) .nesting else if (context.scoped) .scope else .none,
        };
        const list = (try r.selectorList(r.values(), item.prelude, reading)) orelse return;
        var items: List(syntax.Item) = .{};
        defer items.deinit(r.memory());
        try syntax.blockContents(r.memory(), r.values(), syntax.inside(r.values(), block_index), &items);
        const all = items.items();
        // The declarations before the first nested rule are the rule's
        // own.
        var first_rule: usize = 0;
        while (first_rule < all.len and all[first_rule].kind == .declaration) first_rule += 1;
        const own = try r.sheet.declared.readBlock(all[0..first_rule]);
        try r.addRule(.{ .selectors = list, .block = own, .layer = context.layer, .scope = context.scope, .condition = context.condition });
        if (first_rule == all.len) return;
        var nested = context;
        nested.parent = list;
        nested.scoped = false;
        try r.contents(all[first_rule..], nested);
    }

    fn atRule(r: *Reader, item: syntax.Item, context: Context) Error!void {
        const inner = try r.atRulePrelude(item, context) orelse return;
        try r.group(item.block.?, inner);
    }

    /// An at-rule's prelude: what the rules in its block are read in, or
    /// null for one whose block holds no rules or is not read. A function
    /// of its own: what the prelude takes is off the stack while the
    /// block is read, which `atRule` does for each rule in another.
    noinline fn atRulePrelude(r: *Reader, item: syntax.Item, context: Context) Error!?Context {
        const n = r.name(item);
        const block = item.block;
        const Known = enum { media, supports, layer, scope, container, starting_style, property, font_face, counter_style, keyframes, page, font_feature_values, font_palette_values, view_transition, position_try };
        var name_buffer: [32]u8 = undefined;
        const known = std.meta.stringToEnum(Known, lowerName(n, &name_buffer)) orelse blk: {
            if (std.ascii.eqlIgnoreCase(n, "-webkit-keyframes")) break :blk Known.keyframes;
            return null;
        };
        switch (known) {
            .media => {
                _ = block orelse return null;
                const queries = try r.mediaRange(item.prelude);
                var inner = context;
                inner.condition = try r.addCondition(.{ .parent = context.condition, .kind = .media, .queries = queries });
                return inner;
            },
            .supports => {
                _ = block orelse return null;
                const answer = try supports.evaluate(r.memory(), r.values(), item.prelude, r.supportsHooks());
                if (answer != .yes) return null;
                return context;
            },
            .layer => {
                _ = block orelse return null;
                var inner = context;
                inner.layer = try r.layerBlockName(item.prelude, context.layer) orelse return null;
                return inner;
            },
            .scope => {
                _ = block orelse return null;
                const scope_index = try r.scope(item.prelude, context) orelse return null;
                var inner = context;
                inner.scope = scope_index;
                // Inside, `&` is the scope's root, not the outer rule.
                inner.parent = null;
                inner.scoped = true;
                return inner;
            },
            .container => {
                _ = block orelse return null;
                // A prelude that does not parse: the rule is not read.
                var list = try media.parseContainer(r.memory(), r.values(), item.prelude) orelse return null;
                const queries = try r.keepMedia(&list);
                var inner = context;
                inner.condition = try r.addCondition(.{ .parent = context.condition, .kind = .container, .queries = queries, .prelude = item.prelude });
                return inner;
            },
            .starting_style => {
                _ = block orelse return null;
                var inner = context;
                inner.condition = try r.addCondition(.{ .parent = context.condition, .kind = .starting_style });
                return inner;
            },
            .property => {
                if (context.parent == null) try r.property(item);
                return null;
            },
            .position_try => {
                if (context.parent == null) if (block) |b| try r.positionTry(item, b, context);
                return null;
            },
            else => {
                // Kept as written, at the top level or in a group rule.
                if (context.parent != null) return null;
                const b = block orelse return null;
                const kind: KeptKind = switch (known) {
                    .font_face => .font_face,
                    .counter_style => .counter_style,
                    .keyframes => .keyframes,
                    .page => .page,
                    .font_feature_values => .font_feature_values,
                    .font_palette_values => .font_palette_values,
                    .view_transition => .view_transition,
                    else => unreachable,
                };
                if (!r.sheet.kept.append(r.memory(), .{ .kind = kind, .prelude = item.prelude, .block = syntax.inside(r.values(), b), .layer = context.layer, .condition = context.condition })) return error.OutOfMemory;
                if (kind == .keyframes) try r.keyframes(item, b, context);
                return null;
            },
        }
    }

    /// A `@keyframes` rule (CSS Animations 1 §3): its name - a name but
    /// `none` and the CSS-wide keywords, or a string -, then each
    /// keyframe whose selector reads, `from`, `to`, percentages from 0%
    /// to 100%, or a view timeline's range and a percentage (CSS
    /// Scroll-driven Animations 1 §4.5). A rule of another name is not
    /// read; a keyframe of another selector is left out.
    fn keyframes(r: *Reader, item: syntax.Item, block: u32, context: Context) Error!void {
        const m = r.memory();
        const text = r.values();
        var cursor = syntax.Cursor.of(text, item.prelude);
        cursor.skipWhitespace();
        if (cursor.done()) return;
        const kind = cursor.kind();
        if (kind != .ident and kind != .string) return;
        const rule_name = text.string(cursor.value().value);
        if (kind == .ident) {
            for ([_][]const u8{ "none", "initial", "inherit", "unset", "revert", "revert-layer", "revert-rule", "default" }) |word| {
                if (std.ascii.eqlIgnoreCase(rule_name, word)) return;
            }
        } else if (rule_name.len == 0) return;
        cursor.skip();
        cursor.skipWhitespace();
        if (!cursor.done()) return;
        var rule = KeyframesRule{ .name = rule_name, .layer = context.layer, .condition = context.condition, .first = @intCast(r.sheet.keyframe_list.len) };
        var items: List(syntax.Item) = .{};
        defer items.deinit(m);
        try syntax.blockContents(m, text, syntax.inside(text, block), &items);
        var declarations: List(syntax.Item) = .{};
        defer declarations.deinit(m);
        for (items.items()) |keyframe| {
            if (keyframe.kind != .qualified_rule) continue;
            const inner = keyframe.block orelse continue;
            var offsets: [16]Keyframe = undefined;
            const n = keyframeOffsets(text, keyframe.prelude, &offsets) orelse continue;
            var inner_items: List(syntax.Item) = .{};
            defer inner_items.deinit(m);
            try syntax.blockContents(m, text, syntax.inside(text, inner), &inner_items);
            declarations.clear();
            for (inner_items.items()) |d| {
                if (d.kind != .declaration or d.important) continue;
                if (!declarations.append(m, d)) return error.OutOfMemory;
            }
            const read = try r.sheet.declared.readBlock(declarations.items());
            for (offsets[0..n]) |*k| {
                k.block = read;
                if (!r.sheet.keyframe_list.append(m, k.*)) return error.OutOfMemory;
            }
        }
        rule.count = @intCast(r.sheet.keyframe_list.len - rule.first);
        if (!r.sheet.keyframes.append(m, rule)) return error.OutOfMemory;
    }

    /// A `@position-try` rule (CSS Anchor Positioning 1 §5.1), as Chrome
    /// 159 reads it: a `<dashed-ident>` alone for its name, its block's
    /// declarations of the insets, the margins, the sizes, the
    /// self-alignment, `position-anchor` and `position-area` - their
    /// shorthands and logical ones too -, none `!important`; every other
    /// declaration, custom properties and nested rules dropped.
    fn positionTry(r: *Reader, item: syntax.Item, block: u32, context: Context) Error!void {
        const m = r.memory();
        const text = r.values();
        var cursor = syntax.Cursor.of(text, item.prelude);
        cursor.skipWhitespace();
        if (cursor.done() or cursor.kind() != .ident) return;
        const rule_name = text.string(cursor.value().value);
        if (!std.mem.startsWith(u8, rule_name, "--")) return;
        cursor.skip();
        cursor.skipWhitespace();
        if (!cursor.done()) return;
        var items: List(syntax.Item) = .{};
        defer items.deinit(m);
        try syntax.blockContents(m, text, syntax.inside(text, block), &items);
        var declarations: List(syntax.Item) = .{};
        defer declarations.deinit(m);
        for (items.items()) |d| {
            if (d.kind != .declaration or d.important) continue;
            if (!positionTryKeeps(text.string(d.name))) continue;
            if (!declarations.append(m, d)) return error.OutOfMemory;
        }
        const read = try r.sheet.declared.readBlock(declarations.items());
        if (!r.sheet.position_tries.append(m, .{ .name = rule_name, .layer = context.layer, .condition = context.condition, .block = read })) return error.OutOfMemory;
    }

    fn addCondition(r: *Reader, condition: Condition) Error!u32 {
        if (!r.sheet.conditions.append(r.memory(), condition)) return error.OutOfMemory;
        return @intCast(r.sheet.conditions.len - 1);
    }

    fn supportsHooks(r: *Reader) supports.Hooks {
        return .{ .context = r, .selector = selectorSupported };
    }

    /// `selector()` of `@supports`: one complex selector the library
    /// reads, its `:is()` and `:where()` read unforgiving.
    fn selectorSupported(context: ?*anyopaque, from: *const syntax.Values, range: syntax.Range) supports.Error!bool {
        const r: *Reader = @ptrCast(@alignCast(context.?));
        return selectors.supported(r.memory(), from, range, r.namespaces());
    }

    // --- media -------------------------------------------------------------------------

    fn mediaRange(r: *Reader, range: syntax.Range) Error!*media.MediaList {
        const m = r.memory();
        var list = try media.parse(m, r.values(), range);
        return r.keepMedia(&list);
    }

    fn mediaText(r: *Reader, text: []const u8) Error!*media.MediaList {
        var list = try media.parseText(r.memory(), text);
        return r.keepMedia(&list);
    }

    fn keepMedia(r: *Reader, list: *media.MediaList) Error!*media.MediaList {
        const m = r.memory();
        const kept = m.create(media.MediaList) orelse {
            list.deinit(m);
            return error.OutOfMemory;
        };
        kept.* = list.*;
        if (!r.sheet.media_lists.append(m, kept)) {
            kept.deinit(m);
            m.destroy(media.MediaList, kept);
            return error.OutOfMemory;
        }
        return kept;
    }

    // --- layers ------------------------------------------------------------------------

    /// The layer of that name in `parent`, named now if it was not yet.
    fn layer(r: *Reader, parent: u32, layer_name: []const u8) Error!u32 {
        if (layer_name.len > 0) for (r.sheet.layers.items(), 0..) |l, i| {
            if (l.parent == parent and std.mem.eql(u8, l.name, layer_name)) return @intCast(i);
        };
        if (!r.sheet.layers.append(r.memory(), .{ .parent = parent, .name = layer_name })) return error.OutOfMemory;
        return @intCast(r.sheet.layers.len - 1);
    }

    /// How many layers deep `layer` is: 0 for none, 1 for one in no
    /// other.
    fn layerDepth(r: *const Reader, layer_index: u32) u32 {
        var n: u32 = 0;
        var at = layer_index;
        while (at != none) : (at = r.sheet.layers.items()[at].parent) n += 1;
        return n;
    }

    /// Whether the name from the cursor on, in `parent`, is no deeper
    /// than `max_depth` layers: `a.b` is `a`'s `b`, as deep as `@layer b`
    /// in `@layer a`, and layers go as deep as blocks do.
    fn layerNameFits(r: *const Reader, from: syntax.Cursor, parent: u32) bool {
        var cursor = from;
        var parts: u32 = 0;
        while (cursor.kind() == .ident) {
            parts += 1;
            cursor.skip();
            if (cursor.kind() != .delim or !std.mem.eql(u8, r.values().string(cursor.value().value), ".")) break;
            cursor.skip();
        }
        return r.layerDepth(parent) + parts <= max_depth;
    }

    /// `a.b.c` from the cursor on: the innermost layer; null when the
    /// name is none, or deeper than layers go.
    fn layerName(r: *Reader, cursor: *syntax.Cursor, parent: u32) Error!?u32 {
        if (!r.layerNameFits(cursor.*, parent)) return null;
        var at = parent;
        while (true) {
            if (cursor.kind() != .ident) return null;
            const part = r.values().string(cursor.value().value);
            if (isWideKeyword(part) or std.ascii.eqlIgnoreCase(part, "default")) return null;
            at = try r.layer(at, part);
            cursor.skip();
            // `.b`: a delim `.` and an ident, nothing between.
            if (cursor.kind() == .delim and std.mem.eql(u8, r.values().string(cursor.value().value), ".")) {
                cursor.skip();
                continue;
            }
            return at;
        }
    }

    /// `@layer a, b.c;`: the layers named, in this order.
    fn layerStatement(r: *Reader, item: syntax.Item, context: Context) Error!void {
        var cursor = syntax.Cursor.of(r.values(), item.prelude);
        cursor.skipWhitespace();
        if (cursor.done()) return;
        // The names are checked first: a statement with a bad name names
        // none.
        var check = cursor;
        while (true) {
            if (!r.layerNameFits(check, context.layer)) return;
            if (!validLayerName(r.values(), &check)) return;
            check.skipWhitespace();
            if (check.done()) break;
            if (check.kind() != .comma) return;
            check.skip();
            check.skipWhitespace();
        }
        while (true) {
            _ = try r.layerName(&cursor, context.layer);
            cursor.skipWhitespace();
            if (cursor.done()) return;
            cursor.skip();
            cursor.skipWhitespace();
        }
    }

    /// `@layer name { }` or `@layer { }`: the layer the block is in.
    fn layerBlockName(r: *Reader, prelude: syntax.Range, parent: u32) Error!?u32 {
        var cursor = syntax.Cursor.of(r.values(), prelude);
        cursor.skipWhitespace();
        if (cursor.done()) {
            if (r.layerDepth(parent) >= max_depth) return null;
            return try r.layer(parent, "");
        }
        var check = cursor;
        if (!validLayerName(r.values(), &check)) return null;
        check.skipWhitespace();
        if (!check.done()) return null;
        return try r.layerName(&cursor, parent);
    }

    // --- scopes ------------------------------------------------------------------------

    /// `(start)? [to (end)]?`: the scope, or null when the prelude is
    /// none.
    fn scope(r: *Reader, prelude: syntax.Range, context: Context) Error!?u32 {
        var cursor = syntax.Cursor.of(r.values(), prelude);
        cursor.skipWhitespace();
        var s = Scope{ .parent = context.scope };
        if (cursor.kind() == .open_paren) {
            // The roots: `&` the rule the scope is in, or, in a scope,
            // that scope's root (`:where(:scope)`, as `&` is with no rule).
            const start_reading = Reading{ .parent = context.parent, .pseudo_elements = false };
            s.start = (try r.selectorList(r.values(), syntax.inside(r.values(), cursor.at), start_reading)) orelse return null;
            cursor.skip();
            cursor.skipWhitespace();
        }
        if (cursor.kind() == .ident and std.ascii.eqlIgnoreCase(r.values().string(cursor.value().value), "to")) {
            cursor.skip();
            cursor.skipWhitespace();
            if (cursor.kind() != .open_paren) return null;
            s.end = (try r.selectorList(r.values(), syntax.inside(r.values(), cursor.at), .{ .relative = .scope, .pseudo_elements = false })) orelse return null;
            cursor.skip();
            cursor.skipWhitespace();
        }
        if (!cursor.done()) return null;
        if (!r.sheet.scopes.append(r.memory(), s)) return error.OutOfMemory;
        return @intCast(r.sheet.scopes.len - 1);
    }

    // --- imports and namespaces ---------------------------------------------------------

    /// `@import url [layer | layer(name)]? [supports(...)]? media?;`
    fn import(r: *Reader, item: syntax.Item) Error!void {
        if (item.block != null) return;
        var cursor = syntax.Cursor.of(r.values(), item.prelude);
        cursor.skipWhitespace();
        const written = r.address(&cursor) orelse return;
        cursor.skipWhitespace();
        var result = Import{ .address = "", .layers_before = @intCast(r.sheet.layers.len) };
        // layer
        if (cursor.kind() == .ident and std.ascii.eqlIgnoreCase(r.values().string(cursor.value().value), "layer")) {
            cursor.skip();
            result.layer = try r.layer(none, "");
            cursor.skipWhitespace();
        } else if (cursor.kind() == .function and std.ascii.eqlIgnoreCase(r.values().string(cursor.value().value), "layer")) {
            var inner = syntax.Cursor.of(r.values(), syntax.inside(r.values(), cursor.at));
            inner.skipWhitespace();
            var check = inner;
            if (!validLayerName(r.values(), &check)) return;
            check.skipWhitespace();
            if (!check.done()) return;
            result.layer = (try r.layerName(&inner, none)) orelse return;
            cursor.skip();
            cursor.skipWhitespace();
        }
        // supports()
        if (cursor.kind() == .function and std.ascii.eqlIgnoreCase(r.values().string(cursor.value().value), "supports")) {
            const answer = try supports.evaluateImport(r.memory(), r.values(), syntax.inside(r.values(), cursor.at), r.supportsHooks());
            // A sheet whose condition is false is not fetched.
            if (answer != .yes) return;
            cursor.skip();
            cursor.skipWhitespace();
        }
        if (!cursor.done()) result.queries = try r.mediaRange(cursor.rest());
        const m = r.memory();
        const copy = m.alloc(u8, written.len + 1) orelse return error.OutOfMemory;
        @memcpy(copy[0..written.len], written);
        copy[written.len] = 0;
        result.address = copy[0..written.len :0];
        if (!r.sheet.imports.append(m, result)) {
            m.free(u8, copy);
            return error.OutOfMemory;
        }
    }

    /// A `url()` or a string.
    fn address(r: *Reader, cursor: *syntax.Cursor) ?[]const u8 {
        const v = cursor.value();
        switch (cursor.kind()) {
            .string, .url => {
                cursor.skip();
                return r.values().string(v.value);
            },
            .function => {
                if (!std.ascii.eqlIgnoreCase(r.values().string(v.value), "url")) return null;
                var inner = syntax.Cursor.of(r.values(), syntax.inside(r.values(), cursor.at));
                inner.skipWhitespace();
                if (inner.kind() != .string) return null;
                const text = r.values().string(inner.value().value);
                inner.skip();
                inner.skipWhitespace();
                if (!inner.done()) return null;
                cursor.skip();
                return text;
            },
            else => return null,
        }
    }

    /// `@namespace prefix? url;`
    fn namespace(r: *Reader, item: syntax.Item) Error!void {
        if (item.block != null) return;
        var cursor = syntax.Cursor.of(r.values(), item.prelude);
        cursor.skipWhitespace();
        var prefix: []const u8 = "";
        if (cursor.kind() == .ident) {
            prefix = r.values().string(cursor.value().value);
            cursor.skip();
            cursor.skipWhitespace();
        }
        const url = r.address(&cursor) orelse return;
        cursor.skipWhitespace();
        if (!cursor.done()) return;
        if (prefix.len == 0) {
            r.sheet.default_namespace = url;
            return;
        }
        // A prefix named again names the new address.
        for (r.sheet.namespaces.items()) |*n| if (std.mem.eql(u8, n.prefix, prefix)) {
            n.url = url;
            return;
        };
        if (!r.sheet.namespaces.append(r.memory(), .{ .prefix = prefix, .url = url })) return error.OutOfMemory;
    }

    // --- @property -------------------------------------------------------------------------

    /// `@property --name { syntax: ...; inherits: ...; initial-value: ... }`:
    /// a registration when its descriptors make one.
    fn property(r: *Reader, item: syntax.Item) Error!void {
        const m = r.memory();
        const block = item.block orelse return;
        var cursor = syntax.Cursor.of(r.values(), item.prelude);
        cursor.skipWhitespace();
        if (cursor.kind() != .ident) return;
        const property_name = r.values().string(cursor.value().value);
        if (!syntax.isCustomName(property_name)) return;
        cursor.skip();
        cursor.skipWhitespace();
        if (!cursor.done()) return;
        var items: List(syntax.Item) = .{};
        defer items.deinit(m);
        try syntax.blockContents(m, r.values(), syntax.inside(r.values(), block), &items);
        var syntax_text: ?[]const u8 = null;
        var inherits: ?bool = null;
        var initial: ?syntax.Range = null;
        for (items.items()) |d| {
            if (d.kind != .declaration) continue;
            const descriptor = r.values().string(d.name);
            if (std.ascii.eqlIgnoreCase(descriptor, "syntax")) {
                const one = syntax.oneValue(r.values(), d.prelude);
                switch (one) {
                    .index => |i| {
                        const v = &r.values().items()[i];
                        if (v.kind == .string) syntax_text = r.values().string(v.value);
                    },
                    .failure => {},
                }
            } else if (std.ascii.eqlIgnoreCase(descriptor, "inherits")) {
                const one = syntax.oneValue(r.values(), d.prelude);
                switch (one) {
                    .index => |i| {
                        const v = &r.values().items()[i];
                        if (v.kind == .ident) {
                            const word = r.values().string(v.value);
                            if (std.ascii.eqlIgnoreCase(word, "true")) inherits = true;
                            if (std.ascii.eqlIgnoreCase(word, "false")) inherits = false;
                        }
                    },
                    .failure => {},
                }
            } else if (std.ascii.eqlIgnoreCase(descriptor, "initial-value")) {
                initial = d.prelude;
            }
        }
        const text = syntax_text orelse return;
        const inherit = inherits orelse return;
        var parsed = (try custom.parseSyntax(m, text)) orelse return;
        errdefer parsed.deinit(m);
        var initial_text: ?[]const u8 = null;
        if (initial) |range| {
            initial_text = r.sheet.declared.textOf(range);
            if (!parsed.universal) {
                // The initial value: one the syntax takes, that needs no
                // element to be computed.
                if (!custom.computationallyIndependent(r.values(), range)) {
                    parsed.deinit(m);
                    return;
                }
                var store: grammar.Store = .{};
                defer store.deinit(m);
                if (!try custom.matchesSyntax(m, &parsed, r.values(), range, &store, properties.grammars)) {
                    parsed.deinit(m);
                    return;
                }
            }
        } else if (!parsed.universal) {
            parsed.deinit(m);
            return;
        }
        if (!r.sheet.registrations.append(m, .{ .name = property_name, .syntax = parsed, .inherits = inherit, .initial = initial_text })) return error.OutOfMemory;
    }
};

fn isWideKeyword(word: []const u8) bool {
    for (grammar.wide_keywords) |k| if (std.ascii.eqlIgnoreCase(k, word)) return true;
    return false;
}

/// Whether the cursor is at a layer name - idents joined by `.` - and
/// past it if so.
fn validLayerName(v: *const syntax.Values, cursor: *syntax.Cursor) bool {
    while (true) {
        if (cursor.kind() != .ident) return false;
        const part = v.string(cursor.value().value);
        if (isWideKeyword(part) or std.ascii.eqlIgnoreCase(part, "default")) return false;
        cursor.skip();
        if (cursor.kind() == .delim and std.mem.eql(u8, v.string(cursor.value().value), ".")) {
            cursor.skip();
            continue;
        }
        return true;
    }
}

/// An at-rule's name in lower case with `-` as `_`, in `buffer`, for
/// `stringToEnum`; a name too long for it is none.
fn lowerName(text: []const u8, buffer: []u8) []const u8 {
    if (text.len > buffer.len) return "";
    for (text, 0..) |c, i| buffer[i] = if (c == '-') '_' else std.ascii.toLower(c);
    return buffer[0..text.len];
}

// --- a style attribute ----------------------------------------------------------------

/// A declaration block on its own: a `style` attribute's, or an
/// element's presentational hints.
pub const Declarations = struct {
    declared: Declared,
    block: Block = .{},

    pub fn deinit(d: *Declarations) void {
        d.declared.deinit();
    }
};

pub fn parseDeclarations(m: Memory, text: []const u8) Error!*Declarations {
    const d = m.create(Declarations) orelse return error.OutOfMemory;
    d.* = .{ .declared = .{ .memory = m } };
    errdefer {
        d.deinit();
        m.destroy(Declarations, d);
    }
    d.declared.text = try input.fromText(m, text);
    d.declared.values = try syntax.read(m, d.declared.text, .{});
    var items: List(syntax.Item) = .{};
    defer items.deinit(m);
    try syntax.declarationList(m, &d.declared.values, d.declared.values.all(), &items);
    d.block = try d.declared.readBlock(items.items());
    return d;
}

/// A presentational hint as `parseHints` reads it: a property's name and
/// its value as an attribute holds it.
pub const Hint = struct {
    name: []const u8,
    value: []const u8,
};

/// An element's presentational hints read into a block: each value read
/// on its own as its property's, without `!important`, a number without
/// a unit a length in pixels where the property takes a length (SVG 2's
/// presentation attributes); one whose property is not known, or whose
/// value the property does not take, passed over. `hint(context, i)`
/// gives the `i`th of `count`.
pub fn parseHints(m: Memory, count: usize, context: anytype, comptime hint: fn (@TypeOf(context), usize) Hint) Error!*Declarations {
    const d = m.create(Declarations) orelse return error.OutOfMemory;
    d.* = .{ .declared = .{ .memory = m } };
    errdefer {
        d.deinit();
        m.destroy(Declarations, d);
    }
    // The values one after another in one text, each preprocessed on
    // its own, and where each ends.
    var text: List(u8) = .{};
    defer text.deinit(m);
    const ends = m.alloc(usize, count) orelse return error.OutOfMemory;
    defer m.free(usize, ends);
    for (0..count) |i| {
        const decoded = try input.fromText(m, hint(context, i).value);
        defer m.free(u8, decoded);
        if (std.mem.eql(u8, hint(context, i).name, "d")) {
            try pathHint(m, &text, decoded);
        } else if (!text.appendSlice(m, decoded)) return error.OutOfMemory;
        ends[i] = text.len;
    }
    d.declared.text = m.alloc(u8, text.len) orelse return error.OutOfMemory;
    @memcpy(d.declared.text, text.items());
    d.declared.values = .{ .text = d.declared.text };
    var from: usize = 0;
    for (0..count) |i| {
        const start: u32 = @intCast(d.declared.values.list.len);
        try syntax.readSpan(m, &d.declared.values, from, ends[i], .{});
        from = ends[i];
        const range = syntax.trim(&d.declared.values, .{ .start = start, .end = @intCast(d.declared.values.list.len) });
        const name = hint(context, i).name;
        if (range.isEmpty() or syntax.isCustomName(name)) continue;
        const property = properties.lookup(name) orelse continue;
        _ = try properties.parseWith(m, &d.declared.values, &d.declared.store, property, range, false, &d.declared.declarations, .{ .unitless = true });
    }
    d.block = .{ .count = @intCast(d.declared.declarations.len) };
    return d;
}

/// A `<path>`'s `d` attribute as `d`'s value (1.49): its path data up
/// to the first error, as SVG draws it, in a `path()` - `none` where
/// nothing is before the error.
fn pathHint(m: Memory, text: *List(u8), data: []const u8) Error!void {
    const whole = properties.pathDataPrefix(data);
    if (whole.len == 0) {
        if (!text.appendSlice(m, "none")) return error.OutOfMemory;
        return;
    }
    if (!text.appendSlice(m, "path(\"")) return error.OutOfMemory;
    for (whole) |c| {
        // Path data's characters are ASCII; a line's end is a space.
        const ok = switch (c) {
            '"', '\\' => text.appendSlice(m, &.{ '\\', c }),
            '\n', '\r', 0x0C => text.appendSlice(m, " "),
            else => text.appendSlice(m, &.{c}),
        };
        if (!ok) return error.OutOfMemory;
    }
    if (!text.appendSlice(m, "\")")) return error.OutOfMemory;
}

pub fn disposeDeclarations(d: *Declarations) void {
    const m = d.declared.memory;
    d.deinit();
    m.destroy(Declarations, d);
}
