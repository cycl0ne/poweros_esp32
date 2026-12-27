// SPDX-License-Identifier: MIT
//! An element's computed style worked out from what it matched (moved
//! out of cascade.zig): the styles siblings share, the properties
//! pseudo-elements allow, the declarations applied in their passes,
//! animations' keyframes, and the styles of pseudo-elements, cues and
//! `@position-try` fallbacks.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const Memory = memory_module.Memory;
const List = memory_module.List;
const syntax = @import("../syntax.zig");
const grammar = @import("../grammar.zig");
const properties = @import("../properties.zig");
const computed = @import("../computed.zig");
const anchors = @import("../anchors.zig");
const custom = @import("../custom.zig");
const intern = @import("../intern.zig");
const element = @import("../element.zig");
const sheet_module = @import("../sheet.zig");
const Sheet = sheet_module.Sheet;
const selectors = @import("../selectors.zig");
const animations = @import("../animations.zig");
const interpolate = @import("../interpolate.zig");
const transitions = @import("../transitions.zig");
const zoom_module = @import("../zoom.zig");
const none = sheet_module.none;
const cascade_mod = @import("../cascade.zig");
const Error = cascade_mod.Error;
const Level = cascade_mod.Level;
const inSvg = cascade_mod.inSvg;
const Matched = cascade_mod.Matched;
const Key = cascade_mod.Key;
const Part = cascade_mod.Part;
const Pass = cascade_mod.Pass;
const sheetUnder = cascade_mod.sheetUnder;
const keepElement = cascade_mod.keepElement;
const hints_layer = cascade_mod.hints_layer;
const attribute_layer = cascade_mod.attribute_layer;
const try_layer = cascade_mod.try_layer;
const try_fallbacks_id = cascade_mod.try_fallbacks_id;
const PositionTry = cascade_mod.PositionTry;
const makeKey = cascade_mod.makeKey;
const Walk = cascade_mod.Walk;
const pseudoCode = cascade_mod.pseudoCode;
const unmatched = cascade_mod.unmatched;
const index_mod = @import("index.zig");
const cascade_custom = @import("custom.zig");
const CustomEntry = cascade_custom.CustomEntry;
const CustomMap = cascade_custom.CustomMap;
const CustomMaps = cascade_custom.CustomMaps;
const Pending = cascade_custom.Pending;
const substitution_slots = cascade_custom.substitution_slots;
const Substituted = cascade_custom.Substituted;
const MapResolver = cascade_custom.MapResolver;

/// What a style is worked out of besides the declarations that apply to
/// it (`Shared`): its parent's style, the style of the box its boxes go
/// into, the root's (`rem`), its parent's custom properties, the size
/// containers its `cq` units are of, and the pseudo-element, the MathML
/// element or HTML `table` it is, and whether a rule's `@container`
/// condition asked a container.
pub const ShareKey = struct {
    parent: ?*const css.Style,
    layout_parent: ?*const css.Style,
    root: ?*const css.Style,
    customs: *const CustomMap,
    query: [2]u64,
    bits: u32,
    /// The parent's effective zoom, as bits (1.33): two parents of one
    /// style may be of two zooms.
    zoom: u64 = @bitCast(@as(f64, 1)),

    fn hash(k: *const ShareKey, parts: []const Part) u64 {
        var h = CustomMaps.mix(@intFromPtr(k.parent), @intFromPtr(k.layout_parent) ^ k.zoom);
        h = CustomMaps.mix(h, @intFromPtr(k.root));
        h = CustomMaps.mix(h, @intFromPtr(k.customs));
        h = CustomMaps.mix(h, k.query[0] ^ (k.query[1] << 1));
        h = CustomMaps.mix(h, @as(u64, k.bits) << 32 | parts.len);
        for (parts) |*part| h = CustomMaps.mix(h, part.key.high ^ (part.key.low *% 0xC2B2AE3D27D4EB4F));
        return h;
    }

    fn same(a: *const ShareKey, b: *const ShareKey) bool {
        return a.parent == b.parent and a.layout_parent == b.layout_parent and a.root == b.root and
            a.customs == b.customs and a.query[0] == b.query[0] and a.query[1] == b.query[1] and a.bits == b.bits and a.zoom == b.zoom;
    }
};

/// A style shared by the elements that are worked out of the same: as
/// Blink's matched properties cache, an element whose declarations - the
/// rules it matched, in the same places of the cascade - and whose
/// `ShareKey` are another's takes the style that one was given, and its
/// custom properties, without cascading and computing them again. A
/// part's key says which declarations it is (`makeKey`: the rule's place,
/// its importance and how it was matched), so the keys alone are kept. A
/// style that read anything else - a font's measures, the element's place
/// among its siblings, its animations' times - is not shared, nor that of
/// an element with declarations of its own (`mayShare`).
pub const Shared = struct {
    hash: u64,
    key: ShareKey,
    parts: []const Key,
    style: ?*const css.Style,
    customs: *const CustomMap,
};

/// The styles shared, by what they were worked out of; until the cascade
/// is reset, or its sheets are put in order again. The entries are in the
/// arena of the walk that made them, the table in the cascade's `tables`.
///
/// Several walks style with a cascade at once while it styles ahead
/// (1.30, `styleAhead`): each has its own arena and the lists it works
/// in (`custom_rooms`, `map_entries`, `group_ranked`, `group_sorted`,
/// `own_key`); this table, the groups, the maps of custom properties
/// (`CustomMaps`, `CustomGroups`), the kept tables and the colours made
/// from `currentcolor` (`computed.MadeColours`) are shared, read without
/// a lock and added to under `Cascade.lock` (`intern.Table`): an entry
/// is put there whole - a map once its `group` is set, a shared style
/// once it is made -, and whichever walk puts one first, the others
/// take that one, so the styles are the pointers one task makes.
pub const SharedStyles = struct {
    table: intern.Table(Shared) = .{},

    pub fn deinit(set: *SharedStyles, table: Memory) void {
        set.table.deinit(table);
    }

    pub fn clear(set: *SharedStyles, table: Memory) void {
        set.table.clear(table);
    }

    const Probe = struct { key: *const ShareKey, parts: []const Part };

    fn same(k: Probe, entry: *const Shared) bool {
        if (entry.parts.len != k.parts.len or !entry.key.same(k.key)) return false;
        for (entry.parts, k.parts) |key, *part| {
            if (key.high != part.key.high or key.low != part.key.low) return false;
        }
        return true;
    }

    fn find(set: *const SharedStyles, key: *const ShareKey, parts: []const Part) ?*const Shared {
        return set.table.find(key.hash(parts), Probe{ .key = key, .parts = parts }, same);
    }

    /// A style kept for the elements worked out of the same as one.
    fn put(set: *SharedStyles, table: Memory, lock: ?*const intern.Lock, values: Memory, key: *const ShareKey, parts: []const Part, style: ?*const css.Style, customs: *const CustomMap) Error!void {
        const keys = values.alloc(Key, parts.len) orelse return error.OutOfMemory;
        for (keys, parts) |*k, *part| k.* = part.key;
        const entry = values.create(Shared) orelse return error.OutOfMemory;
        const h = key.hash(parts);
        entry.* = .{ .hash = h, .key = key.*, .parts = keys, .style = style, .customs = customs };
        _ = try set.table.put(table, lock, h, entry, Probe{ .key = key, .parts = parts }, same, 256);
    }
};

/// The font hook handed to the values in place of the cascade's, which
/// it calls: whether a value asked a font's measures (`Shared`).
pub const HookProbe = struct {
    hook: css.FontHook = .{ .function = call },
    real: ?*const css.FontHook,
    asked: bool = false,

    fn call(hook: *const css.FontHook, font: *const css.Font, size: f32, metrics: *css.FontMetrics) callconv(.c) bool {
        const p: *HookProbe = @constCast(@fieldParentPtr("hook", hook));
        p.asked = true;
        const real = p.real orelse return false;
        return real.function(real, font, size, metrics);
    }
};

/// Whether two maps' entries are the same properties with the same
/// texts: what their groups are made of, besides the registered ones.
pub fn sameEntries(a: *const CustomMap, b: *const CustomMap) bool {
    if (a.base == b.base and a.entries.len == b.entries.len and a.entries.ptr == b.entries.ptr) return true;
    var x = a.iterator();
    var y = b.iterator();
    while (true) {
        const one = x.next();
        const other = y.next();
        if (one == null or other == null) return one == null and other == null;
        const p = one.?;
        const q = other.?;
        if (p.number != q.number) return false;
        if (p.value.text.ptr == q.value.text.ptr and p.value.text.len == q.value.text.len) continue;
        if (!std.mem.eql(u8, p.value.text, q.value.text)) return false;
    }
}

/// Two values alike but for the white space about and between their
/// tokens, which is one space wherever there is any.
pub fn sameTokens(a: []const u8, b: []const u8) bool {
    var i: usize = 0;
    var j: usize = 0;
    const x = std.mem.trim(u8, a, " \t\n\r\x0C");
    const y = std.mem.trim(u8, b, " \t\n\r\x0C");
    while (i < x.len and j < y.len) {
        const space_x = std.ascii.isWhitespace(x[i]);
        const space_y = std.ascii.isWhitespace(y[j]);
        if (space_x and space_y) {
            while (i < x.len and std.ascii.isWhitespace(x[i])) i += 1;
            while (j < y.len and std.ascii.isWhitespace(y[j])) j += 1;
            continue;
        }
        if (space_x or space_y or x[i] != y[j]) return false;
        i += 1;
        j += 1;
    }
    return i == x.len and j == y.len;
}

/// The contexts an element's rules are matched in (row 19), in the order
/// of the trees in shadow-including tree order: the trees of the hosts
/// whose parts it is (`::part()`) before its own, its own, the trees of
/// the slots it is assigned to (`::slotted()`) the outer slot's first,
/// and last the shadow tree it hosts (`:host`).
pub const own_context: u8 = 64;

pub const host_context: u8 = 128;

pub const first_line_code: u8 = @intFromEnum(css.Pseudo.first_line) + 1;

pub const first_letter_code: u8 = @intFromEnum(css.Pseudo.first_letter) + 1;

pub const before_code: u8 = @intFromEnum(css.Pseudo.before) + 1;

pub const after_code: u8 = @intFromEnum(css.Pseudo.after) + 1;

pub const cue_code: u8 = @intFromEnum(css.Pseudo.cue) + 1;

pub const content_id = properties.id("content");

/// Longhands, by number: those a pseudo-element takes.
pub const Allowed = std.StaticBitSet(properties.table.len);

/// The properties `::first-line` takes (CSS Pseudo 4's 2.1.3), as Blink
/// has them (`valid_for_first_line`), and `font-width`, which Blink
/// calls `font-stretch`; those not in the table are passed over, and a
/// logical one is taken as the physical one it is.
pub const first_line_names = [_][]const u8{
    "background-attachment",
    "background-blend-mode",
    "background-clip",
    "background-color",
    "background-image",
    "background-origin",
    "background-position-x",
    "background-position-y",
    "background-repeat",
    "background-size",
    "box-shadow",
    "color",
    "font-family",
    "font-feature-settings",
    "font-kerning",
    "font-optical-sizing",
    "font-palette",
    "font-size",
    "font-size-adjust",
    "font-stretch",
    "font-style",
    "font-synthesis-small-caps",
    "font-synthesis-style",
    "font-synthesis-weight",
    "font-variant-alternates",
    "font-variant-caps",
    "font-variant-east-asian",
    "font-variant-emoji",
    "font-variant-ligatures",
    "font-variant-numeric",
    "font-variant-position",
    "font-variation-settings",
    "font-weight",
    "font-width",
    "letter-spacing",
    "line-height",
    "opacity",
    "ruby-position",
    "text-decoration-color",
    "text-decoration-inset",
    "text-decoration-line",
    "text-decoration-skip-ink",
    "text-decoration-skip-spaces",
    "text-decoration-style",
    "text-decoration-thickness",
    "text-justify",
    "text-shadow",
    "text-transform",
    "text-underline-offset",
    "text-underline-position",
    "vertical-align",
    "visibility",
    "word-spacing",
};

/// `::first-letter`'s (2.2.2): the first line's but `ruby-position`, and
/// the box's own - margins, paddings, borders, `float` - as Blink has
/// them (`valid_for_first_letter`).
pub const first_letter_names = [_][]const u8{
    "background-attachment",
    "background-blend-mode",
    "background-clip",
    "background-color",
    "background-image",
    "background-origin",
    "background-position-x",
    "background-position-y",
    "background-repeat",
    "background-size",
    "border-bottom-color",
    "border-bottom-left-radius",
    "border-bottom-right-radius",
    "border-bottom-style",
    "border-bottom-width",
    "border-end-end-radius",
    "border-end-start-radius",
    "border-image-outset",
    "border-image-repeat",
    "border-image-slice",
    "border-image-source",
    "border-image-width",
    "border-left-color",
    "border-left-style",
    "border-left-width",
    "border-right-color",
    "border-right-style",
    "border-right-width",
    "border-start-end-radius",
    "border-start-start-radius",
    "border-top-color",
    "border-top-left-radius",
    "border-top-right-radius",
    "border-top-style",
    "border-top-width",
    "box-shadow",
    "color",
    "corner-bottom-left-shape",
    "corner-bottom-right-shape",
    "corner-end-end-shape",
    "corner-end-start-shape",
    "corner-start-end-shape",
    "corner-start-start-shape",
    "corner-top-left-shape",
    "corner-top-right-shape",
    "float",
    "font-family",
    "font-feature-settings",
    "font-kerning",
    "font-optical-sizing",
    "font-palette",
    "font-size",
    "font-size-adjust",
    "font-stretch",
    "font-style",
    "font-synthesis-small-caps",
    "font-synthesis-style",
    "font-synthesis-weight",
    "font-variant-alternates",
    "font-variant-caps",
    "font-variant-east-asian",
    "font-variant-emoji",
    "font-variant-ligatures",
    "font-variant-numeric",
    "font-variant-position",
    "font-variation-settings",
    "font-weight",
    "font-width",
    "initial-letter",
    "letter-spacing",
    "line-height",
    "margin-bottom",
    "margin-left",
    "margin-right",
    "margin-top",
    "opacity",
    "padding-bottom",
    "padding-left",
    "padding-right",
    "padding-top",
    "text-decoration-color",
    "text-decoration-inset",
    "text-decoration-line",
    "text-decoration-skip-ink",
    "text-decoration-skip-spaces",
    "text-decoration-style",
    "text-decoration-thickness",
    "text-justify",
    "text-shadow",
    "text-transform",
    "text-underline-offset",
    "text-underline-position",
    "vertical-align",
    "visibility",
    "word-spacing",
};

/// What a cue's root and its nodes take from `::cue` and `::cue()`
/// rules (1.31), as Chrome applies them, measured: the colour, opacity,
/// visibility, the decorations and shadows of the text, the backgrounds,
/// the outline, the fonts but `font-variant`, `line-height` and
/// `white-space` - not the list of WebVTT 1's 7.4, which names
/// `font-variant`, `text-combine-upright` and `ruby-position` too.
pub const cue_names = [_][]const u8{
    "background-attachment",
    "background-blend-mode",
    "background-clip",
    "background-color",
    "background-image",
    "background-origin",
    "background-position-x",
    "background-position-y",
    "background-repeat",
    "background-size",
    "color",
    "font-family",
    "font-size",
    "font-style",
    "font-weight",
    "font-width",
    "line-height",
    "opacity",
    "outline-color",
    "outline-offset",
    "outline-style",
    "outline-width",
    "text-decoration-color",
    "text-decoration-line",
    "text-decoration-style",
    "text-decoration-thickness",
    "text-shadow",
    "text-wrap-mode",
    "text-wrap-style",
    "visibility",
    "white-space-collapse",
};

pub const first_line_allowed = allowedSet(&first_line_names);

pub const first_letter_allowed = allowedSet(&first_letter_names);

pub const cue_allowed = allowedSet(&cue_names);

pub fn allowedSet(comptime names: []const []const u8) Allowed {
    @setEvalBranchQuota(1_000_000);
    var set = Allowed.initEmpty();
    for (names) |name| {
        if (properties.lookup(name)) |property| set.set(property);
    }
    return set;
}

/// A custom property's value as a CSS-wide keyword, when it is one.
pub fn wideOfText(text: []const u8) ?properties.Wide {
    const t = custom.trim(text);
    for (grammar.wide_keywords, 0..) |word, i| if (std.ascii.eqlIgnoreCase(t, word)) return @enumFromInt(i);
    return null;
}

// --- computing ----------------------------------------------------------------------

/// The longhands worked out first, in this order: what the others'
/// values need - the font for its units, the colour for
/// `currentcolor`, the writing mode for the logical units -, and
/// `math-depth` before the size `font-size: math` scales by it.
pub const early = [_]properties.Id{
    // The effective zoom before the widths that are snapped zoomed
    // (1.33).
    properties.id("zoom"),
    properties.id("color-scheme"),
    properties.id("writing-mode"),
    properties.id("direction"),
    properties.id("text-orientation"),
    properties.id("font-family"),
    properties.id("font-style"),
    properties.id("font-weight"),
    properties.id("font-width"),
    properties.id("math-depth"),
    properties.id("font-size"),
    properties.id("font-size-adjust"),
    properties.id("line-height"),
    properties.id("color"),
};

pub const early_set: Allowed = build: {
    var set = Allowed.initEmpty();
    for (early) |property| set.set(property);
    break :build set;
};

pub const flow = [_]properties.Id{ properties.id("writing-mode"), properties.id("direction") };

/// The longhands the pseudo-element `pseudo` (its number, 0 for the
/// element) takes from its rules; null for all of them.
pub fn allowedOf(pseudo: u8) ?*const Allowed {
    if (pseudo == first_line_code) return &first_line_allowed;
    if (pseudo == first_letter_code) return &first_letter_allowed;
    if (pseudo == cue_code) return &cue_allowed;
    return null;
}

// --- styles shared ------------------------------------------------------------------

/// Whether a style may be shared (`Shared`): not one of an element
/// with a style attribute or hints - the caller's declarations, known
/// by no rule -, one styled for its starting style, or one with
/// transitions running.
pub fn mayShare(given: ?*const css.Element, pseudo: u8) bool {
    const g = given orelse return pseudo != 0;
    if (pseudo != 0) return false;
    return g.style == null and g.hints == null and !g.flags.starting_style and g.transitions == null;
}

/// What a style is worked out of besides the declarations that apply.
pub fn shareKeyOf(context: *const computed.Context, customs: *const CustomMap, pseudo: u8, asked_container: bool) ShareKey {
    var bits: u32 = pseudo;
    if (context.mathml) bits |= 1 << 8;
    if (context.html_table) bits |= 1 << 9;
    if (asked_container) bits |= 1 << 10;
    var query: [2]u64 = .{ 0, 0 };
    for (0..2) |axis| {
        if (context.query_found[axis]) bits |= @as(u32, 1) << @intCast(11 + axis);
        if (context.query[axis]) |size| {
            bits |= @as(u32, 1) << @intCast(13 + axis);
            query[axis] = @bitCast(size);
        }
    }
    // The script of its language, which its font keeps (`css.Font.
    // script`, 1.38) and its font's units are measured in (1.37).
    bits |= @as(u32, @intFromEnum(context.script)) << 16;
    return .{ .parent = context.parent, .layout_parent = context.layout_parent, .root = context.root, .customs = customs, .query = query, .bits = bits, .zoom = @as(u64, @bitCast(context.parent_zoom)) ^ @intFromBool(context.zoom_ignored) };
}

/// Whether the element's style runs animations, which its times
/// decide: not shared.
pub fn runsAnimations(b: *const computed.Builder, pseudo: u8) bool {
    if (pseudo != 0) return false;
    const a = &b.animations;
    for (0..a.name_count) |k| {
        if (a.names.?[k] != null) return true;
    }
    return false;
}

/// The address the declarations' `url()`s are read against; null for
/// none.
pub fn addressOf(declared: *const sheet_module.Declared) ?[]const u8 {
    return if (declared.address.len == 0) null else declared.address;
}

// --- animations and transitions (1.17) -----------------------------------------------

/// A `@keyframes` rule found: the sheet it is in, and itself.
pub const Keyframes = struct { sheet: *const Sheet, rule: *const sheet_module.KeyframesRule };

/// Whether keyframe `n`'s value of `property` is mixed by its type,
/// as Blink reads keyframes' values (1.26): `math-depth` only where
/// the keyframe gives an integer - not `add()` nor `auto-add`, not the
/// value beneath where it gives none (`n` below 0) -, `font-size`
/// not where it is `math`; every other property always.
pub fn keyframeMixes(declared: *const sheet_module.Declared, list: []const sheet_module.Keyframe, n: isize, property: properties.Id) bool {
    const depth = property == properties.id("math-depth");
    if (!depth and property != properties.id("font-size")) return true;
    if (n < 0) return !depth;
    var mixes = !depth;
    for (declared.declarationsOf(list[@intCast(n)].block)) |d| {
        if (d.property != property) continue;
        mixes = switch (d.value) {
            .matches => |run| mixes: {
                for (declared.store.matches.items()[run.start..][0..run.count]) |m| {
                    const keyword = m.role == .leaf and m.node.kind == .keyword;
                    if (depth and (keyword or m.role == .function)) break :mixes false;
                    if (!depth and keyword and std.ascii.eqlIgnoreCase(m.node.text, "math")) break :mixes false;
                }
                break :mixes true;
            },
            else => !depth,
        };
    }
    return mixes;
}

pub fn keyframeGives(declared: *const sheet_module.Declared, f: sheet_module.Keyframe, property: properties.Id) bool {
    for (declared.declarationsOf(f.block)) |d| if (d.property == property) return true;
    return false;
}

/// An element's own custom property put in its map where it has a
/// value (`customProperties`).
pub fn ownEntry(merged: *List(CustomEntry), p: Pending) void {
    if (p.state != .done) return;
    merged.room[merged.len] = .{ .number = p.number, .value = p.value, .kept = p.kept };
    merged.len += 1;
}

/// Whether a part's declarations are in a sheet: not the style
/// attribute's or the hints, which are the caller's.
pub fn inSheet(part: *const Part) bool {
    return part.layer != attribute_layer and part.layer != hints_layer;
}

/// A custom property and its name's place among all the names.
pub const Ranked = struct { rank: u32, property: css.CustomProperty };

/// The font hook the walk's styles ask.
pub fn fontHook(w: *const Walk) ?*const css.FontHook {
    return w.font_hook orelse w.cascade.settings.font_hook;
}

/// The rules of the element entered last matched, where it was
/// answered from what was styled ahead and a call asks for them.
pub fn ensureMatched(w: *Walk) Error!void {
    if (w.matched_at != unmatched or w.depth == 0) return;
    try w.match(w.depth - 1);
    w.matched_at = w.depth - 1;
}

pub fn styleOf(w: *Walk, given: ?*const css.Element, kept: *const element.Element, parent: ?*const Level, matched: []const Matched, pseudo: u8) Error!?*const css.Style {
    w.asked_container = false;
    try w.gatherParts(given, matched, pseudo);
    // A pseudo-element that takes only some properties.
    w.allowed = allowedOf(pseudo);
    defer w.allowed = null;
    const parent_style: ?*const css.Style = if (parent) |p| p.style else null;
    // The document's root's: in a shadow tree too, as `rem` is the
    // document's (CSS Scoping 1).
    const root_style: ?*const css.Style = if (w.depth >= 2 or w.shadowAt(w.depth - 1) != null) w.root_style else null;
    var context = computed.Context{
        .memory = w.arena.memory(),
        .parent = parent_style,
        .layout_parent = w.layoutParentOf(parent_style),
        .root = root_style,
        .medium = w.cascade.settings.font_size,
        .monospace = w.cascade.settings.monospace_size,
        .quirks = w.cascade.settings.quirks,
        .viewport = .{ w.cascade.settings.width, w.cascade.settings.height },
        .font_hook = w.fontHook(),
        .dark = w.cascade.settings.dark,
        .palette = w.cascade.settings.palette,
        .kept = &w.cascade.kept,
        .fonts = &w.cascade.font_rules,
        .mathml = pseudo == 0 and std.mem.eql(u8, kept.namespace, element.mathml_namespace),
        .html_table = pseudo == 0 and std.mem.eql(u8, kept.namespace, element.html_namespace) and std.mem.eql(u8, kept.name, "table"),
        .body = if (w.cascade.settings.quirks) w.bodyStyle() else null,
        .parent_zoom = if (parent) |p| p.zoom else 1,
        .zoom_ignored = inSvg(kept, if (parent) |p| p.element else null),
        // The languages' scripts its fonts are measured in (1.37).
        .script = w.scriptOf(kept),
        .parent_script = if (parent) |p| w.scriptOf(p.element) else .none,
        .root_script = if (root_style != null) w.scriptOf(w.levels.items()[0].element) else .none,
    };
    if (index_mod.scrollBit(pseudo) != null) context.laid_elsewhere = true;
    if (pseudo == 0) {
        const e = w.open.items()[w.depth - 1];
        context.sibling_index = @floatFromInt(e.index);
        context.sibling_count = @floatFromInt(e.count);
    }
    if (w.depth > 0) w.queryContainers(pseudo, &context);
    const parent_customs: *const CustomMap = if (parent) |p| p.customs else &cascade_custom.empty_customs;
    // Styled again for its starting style (1.17, `StyleOver`): what
    // its children take stays its own style's.
    const own_level = pseudo == 0 and !(if (given) |g| g.flags.starting_style and w.levels.items()[w.depth - 1].style != null else false);
    // The style worked out before from the same declarations and the
    // same of everything else it is worked out of: that one.
    var share: ?ShareKey = null;
    if (w.cascade.shortcuts and mayShare(given, pseudo) and !w.cue_parts and w.position_try == null) {
        share = shareKeyOf(&context, parent_customs, pseudo, w.asked_container);
        // In the visited pass (1.48) its custom properties are those
        // given it, not its declarations': shared with another of that
        // pass given the same.
        if (w.visited_customs) |given_customs| {
            share.?.customs = given_customs;
            share.?.bits |= 1 << 15;
        }
        if (w.cascade.shared.find(&share.?, w.parts.items())) |hit| {
            if (own_level) w.levels.items()[w.depth - 1].customs = hit.customs;
            w.styled_customs = hit.customs;
            return hit.style;
        }
    }
    // The font hook watched: a style worked out with a font's measures
    // is not shared, as the font may be another once it is loaded.
    var hook = HookProbe{ .real = w.fontHook() };
    if (share != null and context.font_hook != null) context.font_hook = &hook.hook;
    // What it inherits and works its values out against unzoomed
    // (1.33): the parent's lengths divided by its effective zoom.
    if (context.parent_zoom != 1) if (parent_style) |ps| {
        context.parent = try w.unzoomedOf(ps, context.parent_zoom);
    };
    // Worked out in one of the walk's builders, not on the stack (r36).
    const b = try w.takeBuilder();
    defer w.giveBuilder();
    b.begin(&context);
    var customs: *const CustomMap = parent_customs;
    const style = try w.workOut(given, parent_customs, own_level, pseudo, b, &customs);
    w.styled_customs = customs;
    // Not one made with a custom property's name missed (`missed`,
    // 1.30): it is not answered, nor shared.
    if (share) |*key| {
        if (!w.missed and !hook.asked and !b.sibling_read and !runsAnimations(b, pseudo)) try w.cascade.shared.put(w.cascade.tables, w.cascade.lock, w.arena.memory(), key, w.parts.items(), style, customs);
    }
    return style;
}

/// The style of an element in a visited link (1.48), `unvisited` its
/// style as the walk matched it: matched again in the visited pass, in
/// which the link matches `:visited` and not `:link`, and of that
/// style only the colours Blink's visited-dependent properties have
/// taken - each the visited one's red, green and blue with the
/// unvisited one's alpha. The rest, its custom properties too, stay
/// the unvisited style's; its rules are matched again as they were
/// for its pseudo-elements. What it inherits there is its parent's
/// `inheritable`, and where it takes visited colours its level keeps
/// its `unvisited` and `inheritable` styles for its children.
pub fn visitedStyle(w: *Walk, given: ?*const css.Element, kept: *const element.Element, parent: ?*const Level, d: usize, unvisited: *const css.Style) Error!*const css.Style {
    const customs = w.levels.items()[d].customs;
    var visited_parent: Level = undefined;
    const from: ?*const Level = if (parent) |p| blk: {
        visited_parent = p.*;
        visited_parent.style = p.inheritable orelse p.style;
        break :blk &visited_parent;
    } else null;
    try visitedMatch(w, d);
    const visited = blk: {
        w.visited_pass = true;
        w.visited_customs = customs;
        defer {
            w.visited_pass = false;
            w.visited_customs = null;
        }
        break :blk try w.styleOf(given, kept, from, w.visited_matched.items(), 0);
    };
    const level = &w.levels.items()[d];
    level.customs = customs;
    w.styled_customs = customs;
    const v = visited orelse return unvisited;
    const merged = try mergedOnce(w, unvisited, v, .all);
    if (merged != unvisited) {
        level.unvisited = unvisited;
        level.inheritable = try mergedOnce(w, unvisited, v, .inherited);
    }
    return merged;
}

/// A pseudo-element of an element in a visited link (1.48), `unvisited`
/// its style as matched: its `:visited` rules' colours too, as Blink
/// styles `a:visited::before` - matched again in the visited pass with
/// `as_parent` and the unvisited style's custom properties, as
/// `visitedStyle` does the element.
fn visitedPseudo(w: *Walk, level: *const Level, unvisited_parent: *const Level, code: u8, unvisited: ?*const css.Style) Error!?*const css.Style {
    const style = unvisited orelse return null;
    if (!level.visited_link) return style;
    const d = w.depth - 1;
    const customs = w.styled_customs;
    var as_parent = unvisited_parent.*;
    if (level.unvisited != null and as_parent.style == level.unvisited) as_parent.style = level.inheritable orelse level.style;
    if (w.visited_of != level.element) try visitedMatch(w, d);
    const visited = blk: {
        w.visited_pass = true;
        w.visited_customs = customs;
        defer {
            w.visited_pass = false;
            w.visited_customs = null;
        }
        break :blk try w.styleOf(null, level.element, &as_parent, w.visited_pseudo_matched.items(), code);
    };
    w.styled_customs = customs;
    return try mergedOnce(w, style, visited orelse return style, .all);
}

/// `visitedMerged` in the walk's arena, the last one's style taken
/// again where it is of the same two (`Walk.merges`).
fn mergedOnce(w: *Walk, unvisited: *const css.Style, visited: *const css.Style, which: Which) Error!*const css.Style {
    const kept = &w.merges[@intFromEnum(which)];
    if (kept.unvisited == unvisited and kept.visited == visited) return kept.merged.?;
    const merged = try visitedMerged(w.arena.memory(), unvisited, visited, which);
    kept.* = .{ .unvisited = unvisited, .visited = visited, .merged = merged };
    return merged;
}

const Which = enum { all, inherited };

/// The element at depth `d` matched in the visited pass (1.48): into
/// `visited_matched` and `visited_pseudo_matched`, which its pseudo-
/// elements are styled from too, what it matched as unvisited kept.
fn visitedMatch(w: *Walk, d: usize) Error!void {
    std.mem.swap(List(Matched), &w.matched, &w.visited_matched);
    std.mem.swap(List(Matched), &w.pseudo_matched, &w.visited_pseudo_matched);
    defer {
        std.mem.swap(List(Matched), &w.matched, &w.visited_matched);
        std.mem.swap(List(Matched), &w.pseudo_matched, &w.visited_pseudo_matched);
    }
    w.visited_of = null;
    w.visited_pass = true;
    defer w.visited_pass = false;
    try w.match(d);
    w.visited_of = w.levels.items()[d].element;
}

/// `unvisited` with the visited-dependent colours of `visited` (1.48):
/// itself where none differs, else a copy whose groups that differ are
/// copies - each made in `memory`, not on the stack, where a group
/// would make the frame deep. `.inherited`: only those of inherited
/// properties - `color`, `text-emphasis-color`, `fill`, `stroke`,
/// `-webkit-text-stroke-color`, `-webkit-text-fill-color` and
/// `caret-color` -, what an element's children's visited pass inherits.
pub fn visitedMerged(memory: Memory, unvisited: *const css.Style, visited: *const css.Style, which: Which) Error!*const css.Style {
    const u = unvisited;
    const v = visited;
    const all = which == .all;
    var m = Merge{ .memory = memory, .unvisited = u };
    const current = v.text.color.argb;
    if (differs(u.text.color, v.text.color) or differs(u.text.text_emphasis_colour, v.text.text_emphasis_colour)) {
        const g = try m.own(css.Text, "text");
        _ = mergeVisited(&g.color, v.text.color);
        _ = mergeVisited(&g.text_emphasis_colour, v.text.text_emphasis_colour);
    }
    if (all and differs(u.box.text_decoration_color, v.box.text_decoration_color)) {
        const g = try m.own(css.Box, "box");
        _ = mergeVisited(&g.text_decoration_color, v.box.text_decoration_color);
    }
    // A visited `transparent` background is the unvisited one, as
    // Blink's `VisitedDependentColor` has it - only that colour, not
    // another with no alpha, and none of the other properties'.
    if (all and v.background.color.argb != 0 and differs(u.background.color, v.background.color)) {
        const g = try m.own(css.Background, "background");
        _ = mergeVisited(&g.color, v.background.color);
    }
    const borders = for (u.edges.border_color, v.edges.border_color) |a, b| {
        if (differs(a, b)) break true;
    } else false;
    if (all and borders) {
        const g = try m.own(css.Edges, "edges");
        for (&g.border_color, v.edges.border_color) |*side, b| _ = mergeVisited(side, b);
    }
    const p = u.painting;
    const fill = p.fill.kind == .colour and v.painting.fill.kind == .colour and differs(p.fill.colour, v.painting.fill.colour);
    const stroke = p.stroke.kind == .colour and v.painting.stroke.kind == .colour and differs(p.stroke.colour, v.painting.stroke.colour);
    if (fill or stroke) {
        const g = try m.own(css.Painting, "painting");
        if (fill) _ = mergeVisited(&g.fill.colour, v.painting.fill.colour);
        if (stroke) _ = mergeVisited(&g.stroke.colour, v.painting.stroke.colour);
    }
    const e = u.effects;
    const outline = all and differs(e.outline_color, v.effects.outline_color);
    // A gradient's `currentcolor` stops in the visited `color`, as
    // Blink resolves them with its visited-dependent colour.
    const gradients = all and differs(u.text.color, v.text.color) and currentStops(e);
    if (outline or gradients or differs(e.text_stroke_color, v.effects.text_stroke_color) or differs(e.text_fill_color, v.effects.text_fill_color)) {
        const g = try m.own(css.Effects, "effects");
        if (outline) _ = mergeVisited(&g.outline_color, v.effects.outline_color);
        _ = mergeVisited(&g.text_stroke_color, v.effects.text_stroke_color);
        _ = mergeVisited(&g.text_fill_color, v.effects.text_fill_color);
        if (gradients) try visitedStops(memory, g, v.text.color);
    }
    if (differs(u.ui.caret_color, v.ui.caret_color)) {
        const g = try m.own(css.UI, "ui");
        _ = mergeVisited(&g.caret_color, v.ui.caret_color);
    }
    if (!all) return m.out orelse unvisited;
    const column_rule = visitedRule(v.gaps.column, v.columns.rule_color, current);
    if (differs(u.columns.rule_color, column_rule)) {
        const g = try m.own(css.Columns, "columns");
        _ = mergeVisited(&g.rule_color, column_rule);
    }
    const row_rule = visitedRule(v.gaps.row, null, current);
    if (rulesDiffer(u.gaps.column, column_rule) or rulesDiffer(u.gaps.row, row_rule)) {
        const g = try m.own(css.Gaps, "gaps");
        try mergeVisitedRules(memory, &g.column, column_rule);
        try mergeVisitedRules(memory, &g.row, row_rule);
    }
    return m.out orelse unvisited;
}

/// The style `visitedMerged` makes: none until a group differs, then
/// a copy of the unvisited one in `memory`.
const Merge = struct {
    memory: Memory,
    unvisited: *const css.Style,
    out: ?*css.Style = null,

    /// The group `field` of the copy, itself a copy in `memory`.
    fn own(m: *Merge, comptime T: type, comptime field: []const u8) Error!*T {
        const style = m.out orelse blk: {
            const style = m.memory.create(css.Style) orelse return error.OutOfMemory;
            style.* = m.unvisited.*;
            m.out = style;
            break :blk style;
        };
        const group = m.memory.create(T) orelse return error.OutOfMemory;
        group.* = @field(m.unvisited, field).*;
        @field(style, field) = group;
        return group;
    }
};

/// Whether a gradient of `background-image` has a `currentcolor` stop.
fn currentStops(effects: *const css.Effects) bool {
    const images = effects.background_images orelse return false;
    for (images[0..effects.background_image_count]) |image| {
        const gradient = image.gradient orelse continue;
        if (image.kind != .gradient) continue;
        const stops = gradient.stops orelse continue;
        for (stops[0..gradient.stop_count]) |stop| {
            if (stop.colour.current) return true;
        }
    }
    return false;
}

/// The `currentcolor` stops of the gradients of `background-image` the
/// visited `color`'s red, green and blue: those gradients copies in
/// `memory`, and the list of pictures.
fn visitedStops(memory: Memory, effects: *css.Effects, visited: css.Colour) Error!void {
    const n = effects.background_image_count;
    const images = memory.alloc(css.Image, n) orelse return error.OutOfMemory;
    @memcpy(images, effects.background_images.?[0..n]);
    for (images) |*image| {
        const gradient = image.gradient orelse continue;
        if (image.kind != .gradient) continue;
        const stops = gradient.stops orelse continue;
        const copy = memory.create(css.Gradient) orelse return error.OutOfMemory;
        copy.* = gradient.*;
        const own = memory.alloc(css.ColourStop, gradient.stop_count) orelse return error.OutOfMemory;
        @memcpy(own, stops[0..gradient.stop_count]);
        for (own) |*stop| {
            if (stop.colour.current) _ = mergeVisited(&stop.colour, visited);
        }
        copy.stops = own.ptr;
        image.gradient = copy;
    }
    effects.background_images = images.ptr;
}

/// Whether `visited`'s red, green and blue are not `colour`'s, or what
/// it is made from (`sameMaking`).
fn differs(colour: css.Colour, visited: css.Colour) bool {
    return colour.argb & 0x00FF_FFFF != visited.argb & 0x00FF_FFFF or !sameMaking(colour, visited);
}

/// Whether two colours are `currentcolor`, made from it, alike.
fn sameMaking(a: css.Colour, b: css.Colour) bool {
    return a.current == b.current and a.via_current == b.via_current and a.made == b.made;
}

/// Whether `visited`'s red, green and blue are not those of one of the
/// rule's colours.
fn rulesDiffer(rules: css.GapRules, visited: css.Colour) bool {
    const items = rules.colours.items orelse return false;
    for (items[0..rules.colours.count]) |item| {
        if (differs(item, visited)) return true;
    }
    return false;
}

/// A gap rule's colour in the visited pass: Blink's visited colour of
/// a rule is one colour, so a list of more is `currentcolor` there -
/// the visited `color`, as the wpt's css-gaps tests have it.
fn visitedRule(rules: css.GapRules, single: ?css.Colour, current: u32) css.Colour {
    const list = rules.colours;
    if (list.count == 1 and list.auto_count == 0) if (list.items) |items| return items[0];
    if (list.count == 0) if (single) |one| return one;
    return .{ .argb = current, .current = true };
}

/// Each of a gap rule's colours the visited one's red, green and blue
/// with its own alpha, in a list of its own where one differs.
fn mergeVisitedRules(memory: Memory, rules: *css.GapRules, visited: css.Colour) Error!void {
    if (!rulesDiffer(rules.*, visited)) return;
    const items = rules.colours.items.?;
    const n = rules.colours.count;
    const room = memory.alloc(css.Colour, n) orelse return error.OutOfMemory;
    for (room, items[0..n]) |*to, item| {
        to.* = item;
        _ = mergeVisited(to, visited);
    }
    rules.colours.items = room.ptr;
}

/// `colour` the visited colour's red, green and blue with its own
/// alpha, as Blink's `VisitedDependentColor`; whether that changed it.
/// What it is made from is the visited colour's: a `currentcolor`
/// (`current`, `via_current`, `made`) an element that inherits it in
/// its visited pass works out with its own `color` again, not the
/// link's visited one.
fn mergeVisited(colour: *css.Colour, visited: css.Colour) bool {
    const rgb = visited.argb & 0x00FF_FFFF;
    if (colour.argb & 0x00FF_FFFF == rgb and sameMaking(colour.*, visited)) return false;
    const alpha = colour.argb & 0xFF00_0000;
    colour.argb = alpha | rgb;
    colour.c = .{
        @as(f32, @floatFromInt((rgb >> 16) & 0xFF)) / 255,
        @as(f32, @floatFromInt((rgb >> 8) & 0xFF)) / 255,
        @as(f32, @floatFromInt(rgb & 0xFF)) / 255,
    };
    colour.alpha = @as(f32, @floatFromInt(alpha >> 24)) / 255;
    colour.space = .srgb;
    colour.none = 0;
    colour.legacy = true;
    colour.current = visited.current;
    colour.via_current = visited.via_current;
    colour.made = visited.made;
    return true;
}

/// The rest of `styleOf`: the element's declarations decided and its
/// values worked out into `b`, its custom properties put in `customs`.
pub fn workOut(w: *Walk, given: ?*const css.Element, parent_customs: *const CustomMap, own_level: bool, pseudo: u8, b: *computed.Builder, customs: **const CustomMap) Error!?*const css.Style {
    // Custom properties first: every other value may name them.
    try w.decide(.horizontal_tb, .ltr, null, true);
    // ::before and ::after make a box only with content, which no
    // rule gives them here.
    if ((pseudo == before_code or pseudo == after_code) and !w.decided.isSet(content_id)) return null;
    // In the visited pass (1.48) the unvisited style's: Blink applies
    // no custom property a `:visited` rule declares.
    customs.* = w.visited_customs orelse try w.customProperties(parent_customs, null);
    if (own_level) w.levels.items()[w.depth - 1].customs = customs.*;
    // Custom properties that may read its attributes (`attr()`, 1.47):
    // its style its own, not shared.
    if (w.custom_decided.len > 0 and cascade_custom.ownMentionsAttr(w)) b.sibling_read = true;
    // The writing mode and direction, which the logical properties
    // are mapped by.
    try w.decide(.horizontal_tb, .ltr, &flow, false);
    for (flow) |property| try w.computeOne(b, property, customs.*);
    try w.decide(b.text.writing_mode, b.text.direction, null, false);
    for (early) |property| {
        try w.computeOne(b, property, customs.*);
        // The size a family of `monospace` alone takes, before the
        // line height and the units of the rest are worked out.
        if (property == properties.id("font-size")) b.settleFontSize();
    }
    // Its effective zoom, `zoom` inherited or initial too (1.33).
    b.settleZoom();
    // The registered properties the element declares computed as
    // their syntaxes say, now that its font and colour are known, and
    // those that name them put together again: what the rest of its
    // values and its children take.
    if (customs.* != parent_customs and w.visited_customs == null and w.declaresRegistered()) {
        customs.* = try w.customProperties(parent_customs, b);
        if (own_level) w.levels.items()[w.depth - 1].customs = customs.*;
    }
    // The rest in the order of their ids: those no declaration
    // decides keep their defaults.
    var late = w.decided.iterator(.{});
    while (late.next()) |i| {
        if (early_set.isSet(i)) continue;
        const property: properties.Id = @intCast(i);
        if (computed.slotOf(property) == null) continue;
        try w.computeOne(b, property, customs.*);
    }
    // An option of `position-try-fallbacks` (1.42): its area in place
    // of the element's own, its tactics flipping the values.
    if (w.position_try) |t| {
        if (t.area.first != .none) b.position.position_area = t.area;
        try anchors.applyFlip(b, t.flip);
    }
    // Its animations and transitions at its time (1.17).
    if (pseudo == 0) if (given) |g| try w.animate(b, g, customs.*);
    try b.finish();
    // Its lengths zoomed, as the layout takes them (1.33).
    b.settleZoom();
    try zoom_module.zoomBuilder(b);
    // A size container's size asked by a rule's condition.
    if (w.asked_container) b.containment.queried = true;
    if (pseudo == before_code or pseudo == after_code) {
        // ::before and ::after make a box only with content.
        if (b.generated.content != .list) return null;
    }
    return try w.keepStyle(b, try w.customGroup(customs.*));
}

/// One longhand's winning declaration applied to the builder; with
/// none, its default is already there (inherited or initial).
pub fn computeOne(w: *Walk, b: *computed.Builder, property: properties.Id, customs: *const CustomMap) Error!void {
    const declaration = w.decisionOf(property) orelse return;
    try w.applySpecified(b, property, w.partOf(property).declared, declaration.value, customs);
}

/// A declared value applied to the builder.
pub fn applySpecified(w: *Walk, b: *computed.Builder, property: properties.Id, declared: *const sheet_module.Declared, value: properties.Specified, customs: *const CustomMap) Error!void {
    const inherited = properties.get(property).inherited;
    switch (value) {
        .matches => |run| try b.apply(property, .{
            .values = &declared.values,
            .store = &declared.store,
            .matches = declared.store.matches.items()[run.start..][0..run.count],
            .address = addressOf(declared),
        }),
        .initial => b.reset(property),
        .wide => |wide| switch (wide) {
            .inherit => b.inherit(property),
            .initial => b.reset(property),
            // unset, and a revert that found nothing below it.
            else => if (inherited) b.inherit(property) else b.reset(property),
        },
        .pending => |pending| try w.computePending(b, property, declared, pending, customs),
    }
}

/// A value with var() in it: the custom properties put in, read as
/// the property it was written for, and applied; invalid at
/// computed-value time when it is no value, and then unset.
pub fn computePending(w: *Walk, b: *computed.Builder, property: properties.Id, declared: *const sheet_module.Declared, pending: anytype, customs: *const CustomMap) Error!void {
    const inherited = properties.get(property).inherited;
    const text = declared.textOf(.{ .start = pending.start, .end = pending.end });
    const read = try w.substitutedOf(text, pending.from, pending.unitless, customs);
    // Its value is the element's own: not shared with another (1.47).
    if (read.read_attribute) b.sibling_read = true;
    if (read.valid) {
        for (read.out.items()) |d| {
            if (d.property != property and !(properties.get(d.property).logical != null and physicalOf(d.property, b.text.writing_mode, b.text.direction) == property)) continue;
            switch (d.value) {
                .matches => |run| {
                    return b.apply(property, .{ .values = &read.values, .store = &read.store, .matches = read.store.matches.items()[run.start..][0..run.count], .address = addressOf(declared) });
                },
                .initial => return b.reset(property),
                .wide => |wide| return switch (wide) {
                    .inherit => b.inherit(property),
                    .initial => b.reset(property),
                    else => if (inherited) b.inherit(property) else b.reset(property),
                },
                .pending => break,
            }
        }
    }
    if (inherited) b.inherit(property) else b.reset(property);
}

/// The value `text`, written for the property `from`, with the custom
/// properties `customs` put in and read: as it was read last for the
/// same, else read again. A shorthand's is read once for all its
/// longhands, and a rule's once for the elements that have the same
/// custom properties.
pub fn substitutedOf(w: *Walk, text: []const u8, from: properties.Id, unitless: bool, customs: *const CustomMap) Error!*const Substituted {
    const m = w.memory;
    if (w.substitutions.len == 0) {
        w.substitutions = m.alloc(?*Substituted, substitution_slots) orelse return error.OutOfMemory;
        @memset(w.substitutions, null);
    }
    var hasher = std.hash.Wyhash.init(@intFromPtr(customs));
    hasher.update(text);
    hasher.update(std.mem.asBytes(&from));
    hasher.update(&.{@intFromBool(unitless)});
    const at = &w.substitutions[@as(usize, @truncate(hasher.final())) & (substitution_slots - 1)];
    const slot = at.* orelse made: {
        const made = m.create(Substituted) orelse return error.OutOfMemory;
        made.* = .{};
        at.* = made;
        break :made made;
    };
    if (!slot.read_attribute and slot.customs == customs and slot.from == from and slot.unitless == unitless and std.mem.eql(u8, slot.written, text)) {
        return slot;
    }
    slot.clear(m);
    errdefer slot.clear(m);
    w.text.clear();
    // `attr()` reads the element entered last, a pseudo-element's
    // originating element too (1.47).
    var resolver = MapResolver{ .walk = w, .map = customs, .element = if (w.depth > 0) w.open.items()[w.depth - 1] else null };
    const ok = try custom.substitute(m, text, resolver.resolver(), &w.text, 0);
    slot.read_attribute = resolver.read_attribute;
    slot.written = m.alloc(u8, text.len) orelse return error.OutOfMemory;
    @memcpy(slot.written, text);
    if (ok) {
        slot.text = m.alloc(u8, w.text.len) orelse return error.OutOfMemory;
        @memcpy(slot.text, w.text.items());
        slot.values = try syntax.read(m, slot.text, .{});
        slot.valid = try properties.parseWith(m, &slot.values, &slot.store, from, slot.values.all(), false, &slot.out, .{ .unitless = unitless });
    }
    slot.from = from;
    slot.unitless = unitless;
    slot.customs = customs;
    return slot;
}

/// Every value `substitutedOf` keeps given back.
pub fn forgetSubstitutions(w: *Walk) void {
    for (w.substitutions) |*at| if (at.*) |slot| {
        slot.clear(w.memory);
        w.memory.destroy(Substituted, slot);
        at.* = null;
    };
}

/// The element's animations at the times `css.Element` gives, and its
/// transitions at its time, put over its values (CSS Animations 1 §4,
/// CSS Transitions 1 §3): each animation over those before it, the
/// transitions over them all (CSS Cascade 5 §6.1's origins).
pub fn animate(w: *Walk, b: *computed.Builder, given: *const css.Element, customs: *const CustomMap) Error!void {
    const a = &b.animations;
    var named = false;
    for (0..a.name_count) |k| {
        if (a.names.?[k] != null) named = true;
    }
    const set = transitions.setOf(given.transitions);
    const transitioning = if (set) |s| s.list.len > 0 else false;
    if (!transitioning and !named) return;
    const m = w.memory;
    // The values worked out, `currentcolor` as well, are what is mixed.
    const work = m.create(computed.Builder) orelse return error.OutOfMemory;
    defer m.destroy(computed.Builder, work);
    work.* = b.*;
    try work.finish();
    var animated = Allowed.initEmpty();
    // The transitions whose end is still the value: held against the
    // values zoomed, as the styles they were taken from keep them
    // (1.33).
    var zoomed: ?*computed.Builder = null;
    defer if (zoomed) |z| m.destroy(computed.Builder, z);
    if (transitioning) {
        work.settleZoom();
        if (work.zoom != 1) {
            const z = m.create(computed.Builder) orelse return error.OutOfMemory;
            z.* = work.*;
            zoomed = z;
            try zoom_module.zoomBuilder(z);
        }
    }
    if (set) |s| for (s.list.items()) |t| {
        const seen = zoomed orelse work;
        t.applied = if (interpolate.valueOf(seen, t.property)) |v| interpolate.same(t.property, v, t.to.value()) else false;
    };
    // The tree of the declaration that names them: its `@keyframes`
    // (row 19).
    const name_id = properties.id("animation-name");
    const tree_of: u32 = if (w.decisionOf(name_id) != null) w.partOf(name_id).tree else w.levels.items()[w.depth - 1].tree;
    if (named) for (0..a.name_count) |k| {
        const name = a.names.?[k] orelse continue;
        // One without a time has just begun.
        const time = if (k < given.animation_time_count) given.animation_times.?[k] else 0;
        if (std.math.isNan(time)) continue;
        const found = w.cascade.keyframesOf(std.mem.span(name), tree_of) orelse continue;
        const timing = animations.timingOf(a, k);
        const progress = animations.progressOf(timing, time) orelse continue;
        try w.runKeyframes(b, work, found, timing, progress, customs, &animated);
    };
    if (set) |s| for (s.list.items()) |t| {
        if (!t.applied) continue;
        const p = transitions.progressOf(t, given.time) orelse continue;
        _ = try interpolate.mix(work, t.property, t.from.value(), t.to.value(), p, true);
        // Mixed of zoomed values: unzoomed, as the rest is (1.33).
        if (zoomed != null) try zoom_module.scaleProperty(work, t.property, 1 / work.zoom);
        animated.set(t.property);
    };
    var it = animated.iterator(.{});
    while (it.next()) |i| interpolate.copySlot(b, work, @intCast(i));
}

/// One animation's keyframes at `progress`, mixed into `work` for
/// each property they give (CSS Animations 1 §3): between the two
/// keyframes on either side that give it, a keyframe at 0% and at
/// 100% that does not taken as the value beneath.
pub fn runKeyframes(w: *Walk, b: *const computed.Builder, work: *computed.Builder, found: Keyframes, timing: animations.Timing, progress: f64, customs: *const CustomMap, animated: *Allowed) Error!void {
    const m = w.memory;
    const declared = &found.sheet.declared;
    const all = found.sheet.keyframe_list.items()[found.rule.first..][0..found.rule.count];
    // A view timeline's named ranges are not placed yet: those
    // keyframes are left out.
    var frames: List(sheet_module.Keyframe) = .{};
    defer frames.deinit(m);
    for (all) |f| if (f.range == .normal) {
        if (!frames.append(m, f)) return error.OutOfMemory;
    };
    const list = frames.items();
    if (list.len == 0) return;
    // In order of their offsets, those of one offset as written.
    std.sort.insertion(sheet_module.Keyframe, list, {}, struct {
        fn less(_: void, x: sheet_module.Keyframe, y: sheet_module.Keyframe) bool {
            return x.offset < y.offset;
        }
    }.less);
    // What each gives, and its values once worked out, made when
    // first needed.
    const gives = m.alloc(Allowed, list.len) orelse return error.OutOfMemory;
    defer m.free(Allowed, gives);
    const built = m.alloc(?*computed.Builder, list.len) orelse return error.OutOfMemory;
    @memset(built, null);
    defer {
        for (built) |kb| if (kb) |x| m.destroy(computed.Builder, x);
        m.free(?*computed.Builder, built);
    }
    var any = Allowed.initEmpty();
    for (list, gives) |f, *g| {
        g.* = Allowed.initEmpty();
        for (declared.declarationsOf(f.block)) |d| {
            const property = physicalOf(d.property, b.text.writing_mode, b.text.direction);
            if (interpolate.animatable(property)) g.set(property);
        }
        any.setUnion(g.*);
    }
    const timing_function = properties.id("animation-timing-function");
    // A keyframe's `font-size: math` shown: worked out again once
    // `math-depth` is mixed, as Blink applies it after (1.26).
    var size_math = false;
    defer if (size_math) work.mathFontSize();
    var it = any.iterator(.{});
    while (it.next()) |i| {
        const property: properties.Id = @intCast(i);
        // The keyframes on either side, -1 for the value beneath.
        var before: isize = -1;
        var before_offset: f64 = 0;
        var after: isize = -1;
        var after_offset: f64 = 1;
        for (list, gives, 0..) |f, g, n| {
            if (!g.isSet(property)) continue;
            const offset: f64 = f.offset;
            if (offset <= progress) {
                before = @intCast(n);
                before_offset = offset;
            } else {
                after = @intCast(n);
                after_offset = offset;
                break;
            }
        }
        // At a keyframe of 100%, its value.
        if (after < 0 and before >= 0 and before_offset >= 1) {
            after = before;
            after_offset = before_offset;
        }
        const span = after_offset - before_offset;
        const local = if (span <= 0) 1 else (progress - before_offset) / span;
        // The keyframe's own easing, else the animation's.
        var easing = timing.easing;
        if (before >= 0) {
            const kb = try w.keyframeBuilder(b, declared, list, built, @intCast(before), customs);
            if (keyframeGives(declared, list[@intCast(before)], timing_function) and kb.animations.easing_count > 0) easing = kb.animations.easings.?[0];
        }
        // `animation-composition`: each keyframe's value put over the
        // value beneath (CSS Animations 2 §3.8, Web Animations 1
        // §5.4.4); a keyframe missing is the value beneath itself.
        if (timing.composition != .replace) {
            const beneath = interpolate.valueOf(work, property) orelse continue;
            if (before >= 0) try interpolate.compose(try w.keyframeBuilder(b, declared, list, built, @intCast(before), customs), property, beneath, timing.composition == .accumulate);
            if (after >= 0 and after != before) try interpolate.compose(try w.keyframeBuilder(b, declared, list, built, @intCast(after), customs), property, beneath, timing.composition == .accumulate);
        }
        const x = if (before >= 0) interpolate.valueOf(try w.keyframeBuilder(b, declared, list, built, @intCast(before), customs), property) else interpolate.valueOf(work, property);
        const y = if (after >= 0) interpolate.valueOf(try w.keyframeBuilder(b, declared, list, built, @intCast(after), customs), property) else interpolate.valueOf(work, property);
        const p = animations.ease(easing, local);
        if (keyframeMixes(declared, list, before, property) and keyframeMixes(declared, list, after, property)) {
            _ = try interpolate.mixByType(work, property, x orelse continue, y orelse continue, p, false);
        } else {
            // Flipped half way.
            _ = try interpolate.mix(work, property, x orelse continue, y orelse continue, if (p < 0.5) 0 else 1, false);
            const shown = if (p < 0.5) before else after;
            if (property == properties.id("font-size") and shown >= 0 and !keyframeMixes(declared, list, shown, property)) size_math = true;
        }
        animated.set(property);
    }
}

/// A keyframe's values: the element's, its declarations put over them
/// - those of the font first, which the others' units take -, and
/// worked out.
pub fn keyframeBuilder(w: *Walk, b: *const computed.Builder, declared: *const sheet_module.Declared, list: []const sheet_module.Keyframe, built: []?*computed.Builder, n: usize, customs: *const CustomMap) Error!*computed.Builder {
    if (built[n]) |kb| return kb;
    const kb = w.memory.create(computed.Builder) orelse return error.OutOfMemory;
    kb.* = b.*;
    built[n] = kb;
    const declarations = declared.declarationsOf(list[n].block);
    // The early ones in their order (`math-depth` before `font-size`),
    // then the rest as written.
    for (early) |first| {
        for (declarations) |d| {
            if (physicalOf(d.property, kb.text.writing_mode, kb.text.direction) != first) continue;
            if (!interpolate.animatable(first)) continue;
            try w.applySpecified(kb, first, declared, d.value, customs);
            if (first == properties.id("font-size")) kb.settleFontSize();
        }
    }
    for (declarations) |d| {
        const property = physicalOf(d.property, kb.text.writing_mode, kb.text.direction);
        if (early_set.isSet(property)) continue;
        if (!interpolate.animatable(property) and property != properties.id("animation-timing-function")) continue;
        try w.applySpecified(kb, property, declared, d.value, customs);
    }
    try kb.finish();
    return kb;
}

/// A pseudo-element of the element entered last; null when it makes
/// none.
pub fn stylePseudo(w: *Walk, pseudo: css.Pseudo) Error!?*const css.Style {
    if (w.depth == 0 or w.cascade.settings.mark_walk or w.cascade.ahead.gathering) return null;
    const level = &w.levels.items()[w.depth - 1];
    const code: u8 = @intCast(@intFromEnum(pseudo) + 1);
    // A cue's root with a track's sheets attached (1.33) is styled
    // here: what was styled ahead knew none.
    if (scrollPseudo(pseudo)) return w.scrollPseudoMatched(level, pseudo, code);
    if (index_mod.barBit(code) != null) return w.barPseudoMatched(level, code);
    if (level.answer) |a| if (w.last_given != null and a.knows(code) and !(code == cue_code and w.cueSheetsHere())) {
        const answered = a.pseudoOf(code);
        if (!w.cascade.ahead.check) return answered;
        const fresh = try w.pseudoMatched(level, pseudo, code);
        w.cascade.ahead.compare(answered, fresh);
        return fresh;
    };
    return w.pseudoMatched(level, pseudo, code);
}

/// A scroll marker, marker group or button (1.47).
fn scrollPseudo(pseudo: css.Pseudo) bool {
    return switch (pseudo) {
        .scroll_marker, .scroll_marker_group, .scroll_button_block_start, .scroll_button_inline_start, .scroll_button_inline_end, .scroll_button_block_end, .column_scroll_marker => true,
        else => false,
    };
}

/// A scroll marker's, marker group's or button's style (1.47): what
/// follows the pseudo-element matched with the states the element has
/// as it is now given - the caller sets `target_current`, `disabled`,
/// `focus`, `hover` and `active` while it asks for the marker or the
/// button they are of -, what comes before it with the element's own; a
/// physical `::scroll-button()` by the
/// element's writing mode and direction. Null for a marker and a button
/// no rule of the page or the user names, which makes no box; the
/// group always has a style.
pub fn scrollPseudoMatched(w: *Walk, level: *const Level, pseudo: css.Pseudo, code: u8) Error!?*const css.Style {
    // None that no rule of the page's names makes a box: not matched
    // again for it.
    if (pseudo != .scroll_marker_group) {
        const bit = index_mod.scrollBit(code) orelse return null;
        if (w.cascade.index.scroll_named & bit == 0) return null;
    }
    // The states given now the marker's or the button's own, the
    // element's kept for what comes before the pseudo-element.
    const kept = level.element;
    const was = kept.pseudo_state;
    const given: element.State = if (w.last_given) |g| @bitCast(g.state) else kept.state;
    const now: element.State = .{
        .hover = given.hover,
        .active = given.active,
        .focus = given.focus,
        .focus_visible = given.focus_visible,
        .disabled = given.disabled,
        .target_current = given.target_current,
    };
    var axes: ?[2]u8 = null;
    const button = switch (pseudo) {
        .scroll_button_block_start, .scroll_button_inline_start, .scroll_button_inline_end, .scroll_button_block_end => true,
        else => false,
    };
    if (button and w.cascade.index.any_buttons) if (level.style) |s| {
        if (s.text.writing_mode != .horizontal_tb or s.text.direction == .rtl) axes = .{ @intFromEnum(s.text.writing_mode), @intFromBool(s.text.direction == .rtl) };
    };
    const again = @as(u64, @bitCast(now)) != @as(u64, @bitCast(was)) or axes != null;
    if (again) {
        kept.pseudo_state = now;
        w.button_axes = axes;
        w.matched_at = unmatched;
    }
    defer if (again) {
        kept.pseudo_state = was;
        w.button_axes = null;
        w.matched_at = unmatched;
    };
    try w.ensureMatched();
    if (pseudo != .scroll_marker_group) {
        const occurrences = w.cascade.index.occurrences.items();
        const any = for (w.pseudo_matched.items()) |found| {
            if (found.pseudo == code and occurrences[found.occurrence].origin != .user_agent) break true;
        } else false;
        if (!any) return null;
    }
    const as_parent = Level{ .element = level.element, .style = level.style, .customs = level.customs, .mark = level.mark, .zoom = level.zoom };
    return w.styleOf(null, level.element, &as_parent, w.pseudo_matched.items(), code);
}

/// A scroll bar part's style (1.49): what follows the pseudo-element
/// matched with the part's states the caller gives as the element's -
/// the `bar_*` ones, `hover`, `active`, `enabled` and `disabled` -,
/// what comes before it with the element's own. Null for a part no
/// rule of the page's or the user's names, and for every part where
/// the element's `scrollbar-width` or `scrollbar-color` is not `auto`:
/// the standard properties win, as in Chrome 159.
pub fn barPseudoMatched(w: *Walk, level: *const Level, code: u8) Error!?*const css.Style {
    const bit = index_mod.barBit(code) orelse return null;
    if (w.cascade.index.bar_named & bit == 0) return null;
    const own = level.style orelse return null;
    if (own.layout.scrollbar_width != .auto or !own.layout.scrollbar_color_auto) return null;
    const kept = level.element;
    const was = kept.pseudo_state;
    const given: element.State = if (w.last_given) |g| @bitCast(g.state) else kept.state;
    const now: element.State = .{
        .hover = given.hover,
        .active = given.active,
        .enabled = given.enabled,
        .disabled = given.disabled,
        .bar_horizontal = given.bar_horizontal,
        .bar_vertical = given.bar_vertical,
        .bar_decrement = given.bar_decrement,
        .bar_increment = given.bar_increment,
        .bar_start = given.bar_start,
        .bar_end = given.bar_end,
        .bar_double_button = given.bar_double_button,
        .bar_single_button = given.bar_single_button,
        .bar_no_button = given.bar_no_button,
        .bar_corner_present = given.bar_corner_present,
    };
    const again = @as(u64, @bitCast(now)) != @as(u64, @bitCast(was));
    if (again) {
        kept.pseudo_state = now;
        w.matched_at = unmatched;
    }
    defer if (again) {
        kept.pseudo_state = was;
        w.matched_at = unmatched;
    };
    try w.ensureMatched();
    const occurrences = w.cascade.index.occurrences.items();
    const any = for (w.pseudo_matched.items()) |found| {
        if (found.pseudo == code and occurrences[found.occurrence].origin != .user_agent) break true;
    } else false;
    if (!any) return null;
    const as_parent = Level{ .element = level.element, .style = level.unvisited orelse level.style, .customs = level.customs, .mark = level.mark, .zoom = level.zoom };
    return w.styleOf(null, level.element, &as_parent, w.pseudo_matched.items(), code);
}

/// `stylePseudo` worked out from the element's rules.
pub fn pseudoMatched(w: *Walk, level: *const Level, pseudo: css.Pseudo, code: u8) Error!?*const css.Style {
    if (pseudo == .before_marker or pseudo == .after_marker) return nestedMarkerMatched(w, level, pseudo, code);
    try w.ensureMatched();
    var any = false;
    for (w.pseudo_matched.items()) |found| {
        if (found.pseudo == code) any = true;
    }
    if (!any and (pseudo == .before or pseudo == .after)) return null;
    // Its parent is its element: its unvisited style, where it took
    // visited colours (1.48, `visitedPseudo`).
    const as_parent = Level{ .element = level.element, .style = level.unvisited orelse level.style, .customs = level.customs, .mark = level.mark, .zoom = level.zoom };
    return visitedPseudo(w, level, &as_parent, code, try w.styleOf(null, level.element, &as_parent, w.pseudo_matched.items(), code));
}

/// The marker of the element's `::before` or `::after` (1.48,
/// `::before::marker`): the rules that name both pseudo-elements
/// together - not `::marker` alone, as Chrome 159 matches them -
/// cascaded over that pseudo-element's style, which it inherits from,
/// custom properties too. Null where the element has no such
/// pseudo-element.
fn nestedMarkerMatched(w: *Walk, level: *const Level, pseudo: css.Pseudo, code: u8) Error!?*const css.Style {
    const outer: css.Pseudo = if (pseudo == .before_marker) .before else .after;
    const outer_style = (try w.pseudoMatched(level, outer, @as(u8, @intCast(@intFromEnum(outer))) + 1)) orelse return null;
    const outer_customs = w.styled_customs;
    const as_parent = Level{ .element = level.element, .style = outer_style, .customs = outer_customs, .mark = level.mark, .zoom = level.zoom * @as(f64, outer_style.box.zoom) };
    return visitedPseudo(w, level, &as_parent, code, try w.styleOf(null, level.element, &as_parent, w.pseudo_matched.items(), code));
}

/// The element entered last styled again (`pseudo` null), its
/// `::before`, `::after` or `::selection`, or the `::first-line` or
/// `::first-letter` of the element `up` levels above it, as if what
/// it inherits came from `parent`: CSS Pseudo 4's first line and
/// first letter, as
/// Blink styles them - the part of an inline on a block's first line
/// inherits from the block's `::first-line`, and so does what its
/// `::before` and `::after` make there; a block's `::first-line`
/// applies over the style of the first block inside it where its
/// first line is that block's; `::first-letter` inherits from the
/// element its letter is in; a selection's colours where a page
/// names them, so that one that does not costs no style. Null where
/// no rule names that pseudo-element - `::before` and `::after` with
/// no content, as `stylePseudo` has them -; for the element itself
/// once another has been left since it was entered.
pub fn styleOver(w: *Walk, pseudo: ?css.Pseudo, up: usize, parent: *const css.Style) Error!?*const css.Style {
    if (w.depth == 0 or w.cascade.settings.mark_walk or w.cascade.ahead.gathering or up >= w.depth) return null;
    const last = &w.levels.items()[w.depth - 1];
    // A pseudo-element over the element's own style: as it was styled
    // ahead.
    if (last.answer) |a| if (w.last_given != null and up == 0 and parent == last.style) if (pseudo) |which| {
        if (which == .cue and w.cueSheetsHere()) return w.overMatched(last, pseudo, up, parent);
        if (a.over(which)) |answered| {
            if (!w.cascade.ahead.check) return answered;
            const fresh = try w.overMatched(last, pseudo, up, parent);
            w.cascade.ahead.compare(answered, fresh);
            return fresh;
        }
    };
    return w.overMatched(last, pseudo, up, parent);
}

/// A node of a WebVTT cue of the element entered last (1.31): the
/// `::cue()` rules whose compound matches the node and whose part
/// before `::cue` matches the element, cascaded over `parent` and cut
/// to what a cue takes, as `::cue`'s are. The node stands alone: it
/// is no root, and has no parent and no siblings but those its
/// `index` and `count` tell. Null in a walk that looks ahead or
/// gathers, and with no element entered.
pub fn styleCue(w: *Walk, node: *const css.Element, parent: *const css.Style) Error!?*const css.Style {
    if (w.depth == 0 or w.cascade.settings.mark_walk or w.cascade.ahead.gathering) return null;
    const d = w.depth - 1;
    const level = &w.levels.items()[d];
    const mark = w.stack.mark();
    defer w.stack.release(mark);
    const kept = try keepElement(node, &w.stack);
    const alone = [_]*const element.Element{kept};
    const no_siblings = [_][]const *const element.Element{&.{}};
    const cue_tree = element.Tree{ .open = &alone, .before = &no_siblings, .quirks = w.cascade.settings.quirks, .document_lang = w.cascade.settings.language };
    // Matched into a list of their own: the element's pseudo-elements
    // keep theirs.
    std.mem.swap(List(Matched), &w.pseudo_matched, &w.cue_matched);
    defer std.mem.swap(List(Matched), &w.pseudo_matched, &w.cue_matched);
    w.pseudo_matched.clear();
    const own = try w.treeOf(&w.rooms[0], d, false, &w.rooms[1]);
    const place = w.rooms[0].last();
    const pass = Pass{ .page = level.tree, .cue = .{ .tree = &cue_tree, .place = .{ .depth = 0 } } };
    try w.matchFiled(&w.cascade.index.every, own, place, pass);
    if (w.cascade.index.filedOf(level.tree)) |filed| try w.matchFiled(filed, own, place, pass);
    const over = Level{ .element = level.element, .style = parent, .customs = level.customs, .mark = level.mark, .zoom = level.zoom };
    // The rules of a track's sheets attached (1.33) asked of it too.
    w.cue_node = pass.cue;
    defer w.cue_node = null;
    return w.styleOf(null, level.element, &over, w.pseudo_matched.items(), cue_code);
}

/// The sheets of a WebVTT track - its file's `STYLE` blocks -
/// attached to the cues of the element entered last (1.33,
/// `AttachCueSheets`) until it is left or this is called again;
/// those attached before let go. Their rules whose subject is `::cue`
/// or `::cue()` are filed, in the order of the sheets and of their
/// rules: every `@layer` of theirs passed over - their rules are in
/// none -, those under `@media` that does not hold, `@scope` or
/// `@starting-style` left out, those under `@container` asked of each
/// cue; their `@import`s, `@font-face`, `@property` and `@keyframes`
/// not read. A sheet's own origin and tree are not read: they are
/// the page's, in the element's tree. False with no element entered,
/// in a walk that looks ahead or gathers, and without the memory -
/// none attached then.
pub fn attachCueSheets(w: *Walk, sheets: []const *const Sheet) Error!bool {
    w.cue_sheets.clear();
    if (w.depth == 0 or w.lost > 0 or w.cascade.settings.mark_walk or w.cascade.ahead.gathering) return false;
    const m = w.memory;
    const cues = &w.cue_sheets;
    errdefer cues.clear();
    var order: u32 = 0;
    for (sheets, 0..) |sheet, s| {
        defer order += @intCast(sheet.rules.len);
        if (!cues.sheets.append(m, sheet)) return error.OutOfMemory;
        if (sheet.queries) |q| if (!try w.cascade.mediaHolds(q)) continue;
        for (sheet.rules.items(), 0..) |*rule, r| {
            if (rule.scope != none) continue;
            if (!try w.cascade.cueConditionsHold(sheet, rule.condition)) continue;
            const container = sheetUnder(sheet, rule.condition, .container);
            const list = rule.selectors;
            for (list.items(), 0..) |*complex, i| {
                if (complex.invalid) continue;
                const subject = selectors.subjectOf(list, complex);
                if (subject.reach != .element or pseudoCode(subject.pseudo) != cue_code) continue;
                if (!cues.entries.append(m, .{
                    .sheet = @intCast(s),
                    .rule = @intCast(r),
                    .complex = @intCast(i),
                    .specificity = complex.specificity,
                    .order = order + @as(u32, @intCast(r)),
                    .container = container,
                })) return error.OutOfMemory;
            }
        }
    }
    cues.depth = w.depth;
    return true;
}

/// Whether a track's sheets are attached to the cues of the element
/// entered last, and nothing is open inside it.
pub fn cueSheetsHere(w: *const Walk) bool {
    return w.depth > 0 and w.cue_sheets.depth == w.depth;
}

/// `styleOver` worked out from the rules.
/// The element entered last styled with the `index`th option of its
/// `position-try-fallbacks` (`StylePositionTry`, 1.42): `own` its
/// style as the cascade answered it. Null past the last option, for
/// a name no `@position-try` rule of its tree holds, for an element
/// left, and in a walk that looks ahead or gathers.
pub fn stylePositionTry(w: *Walk, own: *const css.Style, index: u32) Error!?*const css.Style {
    if (w.depth == 0 or w.cascade.settings.mark_walk or w.cascade.ahead.gathering) return null;
    if (index >= own.position.try_count) return null;
    const last = &w.levels.items()[w.depth - 1];
    if (last.style != own) return null;
    const given = w.last_given orelse return null;
    try w.ensureMatched();
    // The option: of the declaration that decides the list.
    try w.gatherParts(given, w.matched.items(), 0);
    try w.decide(own.text.writing_mode, own.text.direction, &.{try_fallbacks_id}, false);
    const declaration = w.decisionOf(try_fallbacks_id) orelse return null;
    const declared = w.partOf(try_fallbacks_id).declared;
    const option = switch (declaration.value) {
        .matches => |run| anchors.optionOf(&declared.values, declared.store.matches.items()[run.start..][0..run.count], index),
        .pending => |pending| pending: {
            const read = try w.substitutedOf(declared.textOf(.{ .start = pending.start, .end = pending.end }), pending.from, pending.unitless, last.customs);
            if (!read.valid) return null;
            for (read.out.items()) |d| {
                if (d.property != try_fallbacks_id) continue;
                switch (d.value) {
                    .matches => |run| break :pending anchors.optionOf(&read.values, read.store.matches.items()[run.start..][0..run.count], index),
                    else => return null,
                }
            }
            return null;
        },
        else => null,
    } orelse return null;
    var work = PositionTry{ .area = option.area, .flip = anchors.flipOf(option.tactics[0..option.tactic_count], anchors.modeOf(own.text.writing_mode, own.text.direction)) };
    if (option.name) |name| {
        const found = w.cascade.positionTryOf(name, last.tree) orelse return null;
        work.part = .{
            .key = makeKey(.author, false, true, 0, 0xFFFF, std.math.maxInt(u32), std.math.maxInt(u32), std.math.maxInt(u32)),
            .declared = &found.sheet.declared,
            .block = found.rule.block,
            .important = false,
            .origin = .author,
            .layer = attribute_layer,
            .rule = try_layer,
            .tree = last.tree,
        };
    }
    // Over its parent, as the element was styled.
    var host: Level = undefined;
    const shadow = w.shadowAt(w.depth - 1);
    const parent: ?*const Level = if (shadow != null and shadow.?.base == w.depth - 1) blk: {
        host = .{ .element = &cascade_mod.nobody, .style = shadow.?.host, .customs = shadow.?.customs, .mark = w.stack.mark(), .zoom = shadow.?.host_zoom };
        break :blk &host;
    } else if (w.depth >= 2) &w.levels.items()[w.depth - 2] else null;
    w.position_try = work;
    defer w.position_try = null;
    return w.styleOf(given, last.element, parent, w.matched.items(), 0);
}

pub fn overMatched(w: *Walk, last: *const Level, pseudo: ?css.Pseudo, up: usize, parent: *const css.Style) Error!?*const css.Style {
    if (up == 0) if (pseudo) |p| switch (p) {
        .before, .after, .selection, .target_text, .cue => try w.ensureMatched(),
        else => {},
    } else try w.ensureMatched();
    const which = pseudo orelse {
        if (up != 0) return null;
        const given = w.last_given orelse return null;
        // Its starting style (1.17): none where no rule under
        // `@starting-style` holds for it - its style would be the
        // one it has.
        if (given.flags.starting_style) {
            const any = for (w.matched.items()) |found| {
                if (found.starting) break true;
            } else false;
            if (!any) return null;
        }
        // Its custom properties are still its parent's: no property
        // of the first line is one.
        const shadow = w.shadowAt(w.depth - 1);
        const customs: *const CustomMap = if (shadow != null and shadow.?.base == w.depth - 1)
            shadow.?.customs
        else if (w.depth >= 2)
            w.levels.items()[w.depth - 2].customs
        else
            &cascade_custom.empty_customs;
        const over = Level{ .element = last.element, .style = parent, .customs = customs, .mark = last.mark, .zoom = w.parentZoomAt(w.depth - 1) };
        return w.styleOf(given, last.element, &over, w.matched.items(), 0);
    };
    // A cue's root (1.31) as `::before` and `::after`: over the box
    // its cues are laid out in.
    if (which == .before or which == .after or which == .cue) {
        if (up != 0) return null;
        const over = Level{ .element = last.element, .style = parent, .customs = last.customs, .mark = last.mark, .zoom = last.zoom };
        return w.styleOf(null, last.element, &over, w.pseudo_matched.items(), @intCast(@intFromEnum(which) + 1));
    }
    // The highlights: what is marked, and a fragment's text found
    // (`::target-text`, since 1.11).
    if (which == .selection or which == .target_text) {
        if (up != 0) return null;
        const code: u8 = @intCast(@intFromEnum(which) + 1);
        var named = false;
        for (w.pseudo_matched.items()) |found| {
            if (found.pseudo == code) named = true;
        }
        if (!named) return null;
        const over = Level{ .element = last.element, .style = parent, .customs = last.customs, .mark = last.mark, .zoom = last.zoom };
        return w.styleOf(null, last.element, &over, w.pseudo_matched.items(), code);
    }
    if (which != .first_line and which != .first_letter) return null;
    const level = &w.levels.items()[w.depth - 1 - up];
    const code: u8 = @intCast(@intFromEnum(which) + 1);
    var any = false;
    for (level.firsts.items()) |found| {
        if (found.pseudo == code) any = true;
    }
    if (!any) return null;
    // It is inside the element entered last, whose custom
    // properties it sees.
    const over = Level{ .element = level.element, .style = parent, .customs = last.customs, .mark = last.mark, .zoom = last.zoom };
    return w.styleOf(null, level.element, &over, level.firsts.items(), code);
}

// --- logical properties ------------------------------------------------------------------

/// Each logical longhand's physical ones, by id, known at compile time.
pub const logical_targets = build: {
    @setEvalBranchQuota(500_000);
    var list: [properties.table.len][4]properties.Id = undefined;
    for (properties.table, 0..) |p, i| {
        if (p.logical) |l| {
            var ids: [4]properties.Id = undefined;
            for (l.physical, 0..) |name, k| ids[k] = properties.id(name);
            list[i] = ids;
        }
    }
    break :build list;
};

/// The side a logical property names in a writing mode and direction:
/// 0 top, 1 right, 2 bottom, 3 left; for an axis 0 width, 1 height; for
/// a corner 0 top left, 1 top right, 2 bottom right, 3 bottom left.
pub fn physicalOf(property: properties.Id, writing: css.WritingMode, direction: css.Direction) properties.Id {
    const l = properties.get(property).logical orelse return property;
    const targets = logical_targets[property];
    const horizontal = writing == .horizontal_tb;
    const block_start: u2 = switch (writing) {
        .horizontal_tb => 0,
        .vertical_rl, .sideways_rl => 1,
        .vertical_lr, .sideways_lr => 3,
    };
    // The inline axis runs from top to bottom in vertical modes (bottom
    // to top in sideways-lr), left to right across; rtl turns it round.
    var inline_start: u2 = if (horizontal) 3 else if (writing == .sideways_lr) 2 else 0;
    if (direction == .rtl) inline_start = opposite(inline_start);
    const side: u2 = switch (l.which) {
        .block_start => block_start,
        .block_end => opposite(block_start),
        .inline_start => inline_start,
        .inline_end => opposite(inline_start),
        .inline_axis => return targets[if (horizontal) 0 else 1],
        .block_axis => return targets[if (horizontal) 1 else 0],
        .start_start => return targets[corner(block_start, inline_start)],
        .start_end => return targets[corner(block_start, opposite(inline_start))],
        .end_start => return targets[corner(opposite(block_start), inline_start)],
        .end_end => return targets[corner(opposite(block_start), opposite(inline_start))],
    };
    return targets[side];
}

pub fn opposite(side: u2) u2 {
    return side +% 2;
}

/// The corner two sides meet at: 0 top left, 1 top right, 2 bottom
/// right, 3 bottom left.
pub fn corner(a: u2, b: u2) usize {
    const top = a == 0 or b == 0;
    const left = a == 3 or b == 3;
    if (top) return if (left) 0 else 1;
    return if (left) 3 else 2;
}
