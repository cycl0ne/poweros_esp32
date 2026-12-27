// SPDX-License-Identifier: MIT
//! The styles of a document's elements (since 1.9): worked out by
//! css.library before anything is drawn, and kept for the drawing.
//!
//! **Sheets.** Every `style` element whose `type` is empty or `text/css`
//! is a sheet of the page, for the media its `media` names; its pieces
//! of text - those comments part, a CDATA section's - are one text, as a
//! browser reads it. Under them is SVG 2's sheet of the system's, which
//! clips a nested `svg`, a `symbol`, an `image`, a `marker` and a
//! `pattern` to its viewport unless the page says otherwise. An
//! `@import` is not fetched.
//!
//! **The walk.** The document's elements are handed to the cascade in
//! their order (`StyleElement` ... `LeaveElement`): each by its name, in
//! SVG's namespace, with its id, its classes and its attributes - those
//! the document keeps -, its `lang`, its `style` attribute's
//! declarations, its presentation attributes as hints (`ParseHints`) and
//! its place among its siblings. The presentation attributes are those
//! 1.8 read, which SVG 1.1 and 2 have: not `transform` - the drawing
//! reads it, and a sheet's `transform` over it - and not `font`, which
//! SVG 2, the browsers and resvg do not read as an attribute (1.8 read
//! it, but not with a size of no unit), nor `marker`, `font-kerning`,
//! `mix-blend-mode` and `isolation`, which are CSS's alone; `xml:space`
//! is `white-space` (`pre` or `normal`).
//!
//! **`use`.** What a `use` draws is styled as SVG 2 has it: a shadow tree
//! of the `use` (`EnterShadowTree`), the element it names and those
//! inside walked again in it - inheriting from the `use`, and seen by a
//! selector as a tree of its own. Each `use` has an instance of its own,
//! a block of entries after the document's: the `use` whose entry is `u`
//! has the block from `blocks[u]` on, the element it names first and
//! those inside after it in the document's order, so a node `n` inside
//! it is the entry `blocks[u] + (n - named)`. A `use` without a block -
//! one that names nothing, one inside what it names, one past the most
//! entries, `max_instance_entries` - draws nothing.
//!
//! **Ahead.** A sheet that asks about what comes after an element -
//! `:has()`, `:nth-last-child(... of S)` - has the document walked twice,
//! the first time only to mark (`MarkElement`); without the room for the
//! marks the second walk alone, in which such a selector matches nothing.
//!
//! **Media.** The viewport a media query sees is the picture's size, in
//! CSS pixels, and `prefers-color-scheme` is the screen's: what the
//! caller says (`Media`).
//!
//! Elements deeper than `max_depth` have no style, nor anything inside
//! them; they are not drawn.

const std = @import("std");
const sdk = @import("sdk");
const css = sdk.css;
const utility = sdk.utility;
const vector = sdk.vector;
const document = @import("document.zig");
const values = @import("values.zig");
const Document = document.Document;
const Name = document.Name;
const Tag = document.Tag;
const none = document.none;

/// Room of the caller's, as `ext.AllocRoom` gives it.
const Room = []align(@alignOf(vector.Point)) u8;

/// What the styles are worked out for: the viewport media queries see,
/// in CSS pixels, and whether the screen the picture is for is dark.
pub const Media = struct {
    width: f32,
    height: f32,
    dark: bool = false,
    /// What measures a font for CSS's units of its measures (`ex`,
    /// `ch` ...; since 1.20); css.library's fallbacks without.
    font_hook: ?*const css.FontHook = null,
    /// Each text content element drawn as its glyphs' cells in its fill
    /// (`PDTA_HitBoxes`, since 1.21); not handed to a picture it shows.
    hit_boxes: bool = false,
    /// The id the address the file was read from names after its `#`
    /// (`DTA_SourceAddress`'s fragment, since 1.28): its element matches
    /// `:target`, those it is in `:target-within`, as Chrome 159 styles
    /// a picture `x.svg#id`; empty for none.
    target: []const u8 = "",
};

/// The most entries the instances of `use`s take, all of them.
pub const max_instance_entries = 1 << 18;
/// The most `style` elements read as sheets.
pub const max_sheets = 32;
/// The deepest element styled.
pub const max_depth = 64;
/// The entries and the words of marks the work block holds; a document
/// of more has room of its own.
pub const work_entries = 2048;
pub const work_mark_words = 2048;
/// An element's classes, attributes and hints handed on, at most; and
/// the bytes of its strings.
const max_classes = 32;
const max_attributes = 96;
const max_hints = 64;
const string_room = 16 * 1024;

/// SVG 2's sheet of the system's (§ 18.2 of SVG 2's user agent sheet):
/// what clips to its viewport.
const user_agent_sheet = "svg:not(:root), symbol, image, marker, pattern { overflow: hidden } *:not(svg), *:not(foreignObject) > svg { transform-origin: 0 0 }";

const xml_namespace = "http://www.w3.org/XML/1998/namespace";

const tag_count = @typeInfo(Tag).@"enum".fields.len;
const name_count = @typeInfo(Name).@"enum".fields.len;

/// What the walk needs besides the table: too much for a stack.
pub const Scratch = struct {
    styles: [work_entries]?*const css.Style = undefined,
    blocks: [work_entries]u32 = undefined,
    marks: [work_mark_words]u32 = undefined,
    levels: [max_depth + 1]Level = undefined,
    strings: [string_room]u8 = undefined,
    classes: [max_classes][*:0]const u8 = undefined,
    attributes: [max_attributes]css.Attribute = undefined,
    hints: [max_hints]css.Hint = undefined,
};

/// An element whose children are being walked.
const Level = struct {
    /// The element; none for what the root is in.
    node: u32,
    /// The entries of the children: a child's number plus this, wrapping.
    delta: u32,
    /// The element's own delta, for its children after its shadow tree.
    own_delta: u32,
    /// The next child; none when they are done.
    child: u32,
    /// Only `child`, not its siblings: the root, a shadow tree's top.
    single: bool,
    /// A `use`'s shadow tree being walked, its own children next.
    shadow: bool,
    /// The children's places: the elements so far and in all, and so by
    /// their names.
    index: u32 = 0,
    count: u32 = 0,
    type_index: [tag_count]u32 = undefined,
    type_count: [tag_count]u32 = undefined,
};

/// The styles worked out, and what holds them.
pub const Table = struct {
    /// Each entry's style; null for none - a `#text`, an element past
    /// the deepest, one there was not the memory for.
    styles: []?*const css.Style = &.{},
    /// Each `use` entry's instance: the entry of the element it names,
    /// the first of its block; none for none.
    blocks: []u32 = &.{},
    /// The cascade the styles are of, and the sheets added to it.
    cascade: ?*css.Cascade = null,
    sheets: [max_sheets + 1]*css.Sheet = undefined,
    sheet_count: u32 = 0,
    /// The caller's room the entries and the marks are in, when the
    /// work's were too few.
    room: ?Room = null,
    marks_room: ?Room = null,

    /// The style of `entry`; null for none.
    pub fn get(t: *const Table, entry: u32) ?*const css.Style {
        return if (entry < t.styles.len) t.styles[entry] else null;
    }

    /// The first entry of the instance of the `use` whose entry is
    /// `entry`; none for none.
    pub fn instance(t: *const Table, entry: u32) u32 {
        return if (entry < t.blocks.len) t.blocks[entry] else none;
    }

    /// Everything given back: the cascade - and with it the styles -, the
    /// sheets and the room.
    pub fn dispose(t: *Table, cb: anytype, ext: anytype) void {
        if (t.cascade) |cascade| cb.DisposeCascade(cascade);
        for (t.sheets[0..t.sheet_count]) |sheet| cb.DisposeSheet(sheet);
        if (t.room) |room| ext.FreeRoom(room);
        if (t.marks_room) |room| ext.FreeRoom(room);
        t.* = .{};
    }

    fn addSheet(t: *Table, cb: anytype, text: []const u8, media: ?[*:0]const u8, origin: css.Origin) void {
        if (t.sheet_count == t.sheets.len) return;
        const tags = [_]utility.TagItem{
            .{ .tag = css.CSSA_Origin, .data = @intFromEnum(origin) },
            .{ .tag = if (media != null) css.CSSA_Media else utility.TAG_IGNORE, .data = if (media) |m| @intFromPtr(m) else 0 },
            .{},
        };
        const sheet = cb.ParseSheetTagList(text.ptr, text.len, &tags) orelse return;
        if (!cb.AddSheet(t.cascade.?, sheet)) {
            cb.DisposeSheet(sheet);
            return;
        }
        t.sheets[t.sheet_count] = sheet;
        t.sheet_count += 1;
    }
};

/// The styles of `doc`'s elements worked out through `cb` - css.library,
/// or what has its calls by their names - for `media`. `ext` gives the
/// room for a document of more entries than the work's, and for a
/// `style` element's text in pieces. With no cascade - no memory for one
/// - the table is empty, and nothing is drawn.
pub fn build(cb: anytype, ext: anytype, doc: *const Document, scratch: *Scratch, media: Media) Table {
    var t = Table{};
    if (doc.nodes.len == 0) return t;
    const tags = [_]utility.TagItem{
        .{ .tag = css.CSSA_Width, .data = pixels(media.width) },
        .{ .tag = css.CSSA_Height, .data = pixels(media.height) },
        .{ .tag = css.CSSA_Scheme, .data = @intFromEnum(if (media.dark) css.Scheme.dark else css.Scheme.light) },
        .{ .tag = if (media.font_hook != null) css.CSSA_FontHook else utility.TAG_IGNORE, .data = if (media.font_hook) |hook| @intFromPtr(hook) else 0 },
        .{},
    };
    const cascade = cb.CreateCascadeTagList(&tags) orelse return t;
    t.cascade = cascade;
    t.addSheet(cb, user_agent_sheet, null, .user_agent);
    readSheets(&t, cb, ext, doc, scratch);

    var walker = Walker(@TypeOf(cb)){ .cb = cb, .cascade = cascade, .doc = doc, .scratch = scratch };
    if (media.target.len > 0) walker.target = doc.byId(media.target) orelse none;
    walker.limit = @intCast(doc.nodes.len + max_instance_entries);
    const total = walker.run(.count);
    walker.limit = total;
    if (total <= work_entries) {
        t.styles = scratch.styles[0..total];
        t.blocks = scratch.blocks[0..total];
    } else {
        const bytes = @as(usize, total) * (@sizeOf(?*const css.Style) + @sizeOf(u32));
        const room = ext.AllocRoom(bytes + 8) orelse return t;
        t.room = room;
        const at = std.mem.alignForward(usize, @intFromPtr(room.ptr), 8);
        const styles: [*]?*const css.Style = @ptrFromInt(at);
        const blocks: [*]u32 = @ptrFromInt(at + @as(usize, total) * @sizeOf(?*const css.Style));
        t.styles = styles[0..total];
        t.blocks = blocks[0..total];
    }
    @memset(t.styles, null);
    @memset(t.blocks, none);
    walker.styles = t.styles;
    walker.blocks = t.blocks;

    // What looks ahead, marked in a first walk.
    if (cb.CascadeUsesHas(cascade)) marked: {
        const words = cb.CascadeMarkWords(cascade);
        if (words == 0) break :marked;
        const all = @as(usize, total) * words;
        const marks: []u32 = if (all <= work_mark_words) scratch.marks[0..all] else room: {
            const room = ext.AllocRoom(all * @sizeOf(u32)) orelse break :marked;
            t.marks_room = room;
            const at: [*]u32 = @ptrCast(@alignCast(room.ptr));
            break :room at[0..all];
        };
        @memset(marks, 0);
        walker.marks = marks;
        walker.mark_words = words;
        _ = walker.run(.mark);
        // The instances again, as the first walk gave them.
        @memset(t.blocks, none);
        cb.ResetCascade(cascade, null);
    }
    _ = walker.run(.style);
    return t;
}

/// A size as `CSSA_Width` and `CSSA_Height` take it: whole pixels, one
/// at least.
fn pixels(size: f32) usize {
    if (!(size >= 1)) return 1;
    if (size >= 1 << 24) return 1 << 24;
    return @intFromFloat(@round(size));
}

/// The `style` elements' sheets, in the document's order, into the
/// cascade.
fn readSheets(t: *Table, cb: anytype, ext: anytype, doc: *const Document, scratch: *Scratch) void {
    for (doc.nodes, 0..) |node, i| {
        if (node.tag != .style) continue;
        const at: u32 = @intCast(i);
        if (doc.get(at, .type)) |kind| {
            const named = values.trim(kind);
            if (named.len != 0 and !values.eqlLower(named, "text/css")) continue;
        }
        // The media it is for, as a C string.
        var media: ?[*:0]const u8 = null;
        if (doc.get(at, .media)) |given| {
            if (given.len < scratch.strings.len) {
                @memcpy(scratch.strings[0..given.len], given);
                scratch.strings[given.len] = 0;
                media = @ptrCast(&scratch.strings);
            }
        }
        // Its text: one piece as it is, more joined.
        var pieces: usize = 0;
        var length: usize = 0;
        var only: []const u8 = "";
        for (doc.attributesOf(at)) |a| {
            if (a.name != .@"#text") continue;
            pieces += 1;
            length += a.value.len;
            only = a.value;
        }
        if (pieces == 0) continue;
        if (pieces == 1) {
            t.addSheet(cb, only, media, .author);
            continue;
        }
        const room = ext.AllocRoom(@max(length, 1)) orelse {
            // No room to join them: each a sheet of its own.
            for (doc.attributesOf(at)) |a| {
                if (a.name == .@"#text") t.addSheet(cb, a.value, media, .author);
            }
            continue;
        };
        defer ext.FreeRoom(room);
        var filled: usize = 0;
        for (doc.attributesOf(at)) |a| {
            if (a.name != .@"#text") continue;
            @memcpy(room[filled..][0..a.value.len], a.value);
            filled += a.value.len;
        }
        t.addSheet(cb, room[0..filled], media, .author);
    }
}

const Mode = enum {
    /// The entries counted, the instances among them: nothing styled.
    count,
    mark,
    style,
};

/// An element's place among its parent's elements, from 1, and among
/// those of its name.
const Position = struct { index: u32, count: u32, type_index: u32, type_count: u32 };

fn Walker(comptime CB: type) type {
    return struct {
        const W = @This();

        cb: CB,
        cascade: *css.Cascade,
        doc: *const Document,
        scratch: *Scratch,
        styles: []?*const css.Style = &.{},
        blocks: []u32 = &.{},
        marks: []u32 = &.{},
        mark_words: u32 = 0,
        mode: Mode = .count,
        /// The next entry an instance takes, and the most there are.
        next_entry: u32 = 0,
        limit: u32 = 0,
        depth: u32 = 0,
        /// Shadow trees open.
        shadows: u32 = 0,
        /// The element the file's address names (`Media.target`); none
        /// for none.
        target: u32 = none,

        /// The document walked as `mode` says; the entries there are.
        fn run(w: *W, mode: Mode) u32 {
            const nodes = w.doc.nodes;
            w.mode = mode;
            w.next_entry = @intCast(nodes.len);
            w.depth = 0;
            w.shadows = 0;
            w.push(.{ .node = none, .delta = 0, .own_delta = 0, .child = 0, .single = true, .shadow = false });
            while (w.depth > 0) {
                const level = &w.scratch.levels[w.depth - 1];
                if (level.child == none) {
                    if (level.shadow) {
                        // Its shadow tree done: the `use`'s own children.
                        if (w.mode != .count) w.cb.LeaveShadowTree(w.cascade);
                        w.shadows -= 1;
                        level.shadow = false;
                        level.single = false;
                        level.delta = level.own_delta;
                        level.child = nodes[level.node].first_child;
                        place(w.doc, level);
                        continue;
                    }
                    w.depth -= 1;
                    if (level.node != none and w.mode != .count) w.cb.LeaveElement(w.cascade);
                    continue;
                }
                const node = level.child;
                level.child = if (level.single) none else nodes[node].next;
                const tag = nodes[node].tag;
                if (tag == .@"#text") continue;
                const entry = node +% level.delta;
                level.index += 1;
                level.type_index[@intFromEnum(tag)] += 1;
                const position = Position{
                    .index = level.index,
                    .count = level.count,
                    .type_index = level.type_index[@intFromEnum(tag)],
                    .type_count = level.type_count[@intFromEnum(tag)],
                };
                const delta = level.delta;
                w.enter(node, entry, position);
                // The deepest: left at once, nothing inside it walked.
                if (w.depth == w.scratch.levels.len) {
                    if (w.mode != .count) w.cb.LeaveElement(w.cascade);
                    continue;
                }
                var next = Level{ .node = node, .delta = delta, .own_delta = delta, .child = nodes[node].first_child, .single = false, .shadow = false };
                if (tag == .use) {
                    if (w.instanceOf(node, entry)) |made| {
                        if (w.mode != .count) _ = w.cb.EnterShadowTree(w.cascade, null);
                        w.shadows += 1;
                        next.shadow = true;
                        next.single = true;
                        next.child = made.target;
                        next.delta = made.block -% made.target;
                    }
                }
                w.push(next);
            }
            return w.next_entry;
        }

        fn push(w: *W, level: Level) void {
            w.scratch.levels[w.depth] = level;
            place(w.doc, &w.scratch.levels[w.depth]);
            w.depth += 1;
        }

        /// The instance of the `use` `node`, its entry `entry`: the element
        /// it names and the first entry of its block, taken now. Null for
        /// one that names nothing, one inside what it names, and one past
        /// the entries there may be.
        fn instanceOf(w: *W, node: u32, entry: u32) ?struct { target: u32, block: u32 } {
            const doc = w.doc;
            const target = doc.byHref(doc.get(node, .href) orelse return null) orelse return null;
            var up = node;
            while (up != none) : (up = doc.nodes[up].parent) if (up == target) return null;
            for (w.scratch.levels[0..w.depth]) |open| if (open.node == target) return null;
            const size = subtreeEnd(doc, target) - target;
            if (size > w.limit - w.next_entry) return null;
            const block = w.next_entry;
            w.next_entry += size;
            if (w.mode != .count) w.blocks[entry] = block;
            return .{ .target = target, .block = block };
        }

        /// The element `node` handed to the cascade as its entry `entry`.
        fn enter(w: *W, node: u32, entry: u32, position: Position) void {
            if (w.mode == .count) return;
            var element = w.elementOf(node, position);
            if (w.marks.len != 0) element.marks = w.marks[@as(usize, entry) * w.mark_words ..].ptr;
            if (w.mode == .style) {
                w.styles[entry] = w.cb.StyleElement(w.cascade, &element);
            } else {
                _ = w.cb.MarkElement(w.cascade, &element);
            }
            if (element.style) |declarations| w.cb.DisposeDeclarations(@constCast(declarations));
            if (element.hints) |declarations| w.cb.DisposeDeclarations(@constCast(declarations));
        }

        /// `node` as css.library is told of it: its strings in the
        /// scratch's room, its `style` and its hints read.
        fn elementOf(w: *W, node: u32, position: Position) css.Element {
            const doc = w.doc;
            const s = w.scratch;
            const tag = doc.nodes[node].tag;
            var strings = Strings{ .room = &s.strings };
            var element = css.Element{
                .name = switch (tag) {
                    .other, .feOther, .@"#unknown", .@"#animation" => "",
                    else => @tagName(tag),
                },
                .namespace = document.svg_namespace,
                .index = position.index,
                .count = position.count,
                .type_index = position.type_index,
                .type_count = position.type_count,
                .flags = .{ .not_html = true, .root = node == 0 and w.shadows == 0, .empty = doc.nodes[node].first_child == none },
            };
            const attributes = doc.attributesOf(node);
            var class_count: u32 = 0;
            var hint_count: u32 = 0;
            // What selectors ask most first: the id, the classes, the
            // language; then the declarations.
            for (attributes) |a| switch (a.name) {
                .id => element.id = strings.copy(a.value),
                .lang => element.lang = strings.copy(values.trim(a.value)),
                .class => {
                    var words = std.mem.tokenizeAny(u8, a.value, " \t\r\n\x0c");
                    while (words.next()) |word| {
                        if (class_count == max_classes) break;
                        s.classes[class_count] = strings.copy(word) orelse break;
                        class_count += 1;
                    }
                },
                .style => element.style = w.cb.ParseDeclarations(a.value.ptr, a.value.len),
                else => if (hintOf(a.name, a.value) orelse geometryHint(tag, a.name, a.value)) |hint| {
                    if (hint_count < max_hints) {
                        s.hints[hint_count] = hint;
                        hint_count += 1;
                    }
                },
            };
            if (class_count != 0) {
                element.classes = &s.classes;
                element.class_count = class_count;
            }
            if (hint_count != 0) element.hints = w.cb.ParseHints(&s.hints, hint_count);
            var attribute_count: u32 = 0;
            for (attributes) |a| {
                if (a.name == .@"#text" or a.name == .other) continue;
                if (attribute_count == max_attributes) break;
                const value = strings.copy(a.value) orelse continue;
                const named = attribute_names[@intFromEnum(a.name)];
                s.attributes[attribute_count] = .{ .name = named.name, .namespace = named.namespace, .value = value };
                attribute_count += 1;
            }
            if (attribute_count != 0) {
                element.attributes = &s.attributes;
                element.attribute_count = attribute_count;
            }
            if (w.target != none) {
                element.state.target = node == w.target;
                var up = w.target;
                while (up != none and up < doc.nodes.len) : (up = doc.nodes[up].parent) {
                    if (up == node) {
                        element.state.target_within = true;
                        break;
                    }
                }
            }
            return element;
        }
    };
}

/// The children of `level` counted, all and by their names, before they
/// are walked.
fn place(doc: *const Document, level: *Level) void {
    level.index = 0;
    level.count = 0;
    if (level.child == none) return;
    @memset(&level.type_index, 0);
    @memset(&level.type_count, 0);
    var child = level.child;
    while (child != none) : (child = if (level.single) none else doc.nodes[child].next) {
        const tag = doc.nodes[child].tag;
        if (tag == .@"#text") continue;
        level.count += 1;
        level.type_count[@intFromEnum(tag)] += 1;
    }
}

/// The first node after `node` and all inside it: their numbers are in
/// the document's order.
fn subtreeEnd(doc: *const Document, node: u32) u32 {
    var at = node;
    while (at != none) : (at = doc.nodes[at].parent) {
        if (doc.nodes[at].next != none) return doc.nodes[at].next;
    }
    return @intCast(doc.nodes.len);
}

/// C strings in a room of their own, one after another.
const Strings = struct {
    room: []u8,
    used: usize = 0,

    /// A copy of `text`, or null when there is no more room.
    fn copy(s: *Strings, text: []const u8) ?[*:0]const u8 {
        if (text.len >= s.room.len - s.used) return null;
        const at = s.room[s.used..];
        @memcpy(at[0..text.len], text);
        at[text.len] = 0;
        s.used += text.len + 1;
        return @ptrCast(at.ptr);
    }
};

/// An attribute's name as a selector sees it.
const AttributeName = struct { name: [*:0]const u8, namespace: ?[*:0]const u8 = null };

const attribute_names = names: {
    var table: [name_count]AttributeName = undefined;
    for (@typeInfo(Name).@"enum".fields, 0..) |field, i| table[i] = .{ .name = field.name };
    table[@intFromEnum(Name.@"xlink:href")] = .{ .name = "href", .namespace = document.xlink_namespace };
    table[@intFromEnum(Name.@"xml:space")] = .{ .name = "space", .namespace = xml_namespace };
    break :names table;
};

/// The presentation attributes: the property each is a hint of.
const hint_names = names: {
    var table: [name_count]?[*:0]const u8 = @splat(null);
    const all = [_]Name{
        .fill,                   .@"fill-opacity",                .@"fill-rule",           .stroke,
        .@"stroke-width",        .@"stroke-opacity",              .@"stroke-linecap",      .@"stroke-linejoin",
        .@"stroke-miterlimit",   .@"stroke-dasharray",            .@"stroke-dashoffset",   .opacity,
        .color,                  .display,                        .visibility,             .@"stop-color",
        .@"stop-opacity",        .filter,                         .@"clip-path",           .mask,
        .@"clip-rule",           .@"mask-type",                   .overflow,               .@"font-family",
        .@"font-size",           .@"font-weight",                 .@"font-style",          .@"text-anchor",
        .@"letter-spacing",      .@"word-spacing",                .@"text-decoration",     .@"white-space",
        .@"background-color",    .@"flood-opacity",               .@"paint-order",         .@"lighting-color",
        .@"flood-color",         .@"color-interpolation-filters", .@"color-interpolation", .@"image-rendering",
        .@"shape-rendering",     .@"marker-start",                .@"marker-mid",          .@"marker-end",
        .@"dominant-baseline",   .@"alignment-baseline",          .@"baseline-shift",      .@"writing-mode",
        .@"text-rendering",      .@"font-variant",                .@"font-stretch",        .@"font-variation-settings",
        .@"font-optical-sizing", .kerning,                        .direction,              .@"unicode-bidi",
        .@"transform-origin",    .@"vector-effect",
    };
    for (all) |name| table[@intFromEnum(name)] = @tagName(name);
    break :names table;
};

/// The hint an attribute gives; null for one that is no presentation
/// attribute.
fn hintOf(name: Name, value: []const u8) ?css.Hint {
    if (name == .@"xml:space") {
        const word = values.trim(value);
        const space: []const u8 = if (std.mem.eql(u8, word, "preserve")) "pre" else if (std.mem.eql(u8, word, "default")) "normal" else return null;
        return .{ .name = "white-space", .value = space.ptr, .length = space.len };
    }
    const property = hint_names[@intFromEnum(name)] orelse return null;
    return .{ .name = property, .value = value.ptr, .length = value.len };
}

/// The hint an attribute of SVG 2's geometry properties gives (since
/// 1.28), where its element `tag` is one it is a property of: `x` and
/// `y` of a rect, an image, a foreignObject, an svg and a use, `cx` and
/// `cy` of a circle and an ellipse, `r` of a circle, `rx` and `ry` of a
/// rect and an ellipse, `d` of a path - as Chrome 159 maps them (a
/// nested svg's then drawn by its attributes all the same, as Chrome
/// draws it); null for the others, whose attributes are drawn as they
/// are.
fn geometryHint(tag: Tag, name: Name, value: []const u8) ?css.Hint {
    if (!isGeometry(tag, name)) return null;
    return .{ .name = @tagName(name), .value = value.ptr, .length = value.len };
}

/// Whether an attribute `name` of an element `tag` is a geometry
/// property's (`geometryHint`): one drawn as the element's style has it.
pub fn isGeometry(tag: Tag, name: Name) bool {
    return switch (name) {
        .x, .y => tag == .rect or tag == .image or tag == .foreignObject or tag == .svg or tag == .use,
        .cx, .cy => tag == .circle or tag == .ellipse,
        .r => tag == .circle,
        .rx, .ry => tag == .rect or tag == .ellipse,
        .d => tag == .path,
        else => false,
    };
}

// --- tests ---------------------------------------------------------------------

const testing = std.testing;

test "a subtree's end, an attribute's name, a hint" {
    var text = "<svg><g id='a'><rect/><circle/></g><rect id='b'/></svg>".*;
    const counts = document.count(&text).?;
    var block: [4096]u8 align(8) = undefined;
    const doc = document.build(&text, counts, block[0..document.bytesFor(counts)], document.host_sorter);
    const a = doc.byId("a").?;
    try testing.expectEqual(a + 3, subtreeEnd(&doc, a));
    try testing.expectEqual(@as(u32, @intCast(doc.nodes.len)), subtreeEnd(&doc, doc.byId("b").?));
    try testing.expectEqualStrings("href", std.mem.span(attribute_names[@intFromEnum(Name.@"xlink:href")].name));
    try testing.expectEqualStrings("stroke-width", std.mem.span(attribute_names[@intFromEnum(Name.@"stroke-width")].name));
    try testing.expectEqualStrings("pre", hintOf(.@"xml:space", " preserve ").?.value[0..3]);
    try testing.expect(hintOf(.transform, "scale(2)") == null);
    try testing.expect(hintOf(.@"mix-blend-mode", "multiply") == null);
    try testing.expectEqualStrings("fill", std.mem.span(hintOf(.fill, "red").?.name));
}
