// SPDX-License-Identifier: MIT
//! Computed values: each longhand's cascaded value worked out for one
//! element into the groups of `css.Style` (sdk/libs/css/css.zig).
//!
//! The cascade hands a `Builder` the declaration that won for each
//! longhand, the font's first (an `em` is the font's size; `math-depth`
//! before the size, which `font-size: math` scales by it, 1.26), then the
//! colour (`currentcolor` is it), the writing mode and the rest. A value
//! is computed as CSS says: lengths in pixels, percentages kept for the
//! layout, colours resolved, keywords as the enums of css.zig.
//!
//! Each longhand has a slot: where its value lives in its group, how
//! many bytes. `inherit` copies those bytes from the parent's group,
//! `initial` from a group of initial values - so neither needs a word of
//! code a property. A value given is worked out by the slot's handler.

const std = @import("std");
const numeral = @import("numeral");
const css = @import("sdk").css;
const memory_module = @import("memory.zig");
const Memory = memory_module.Memory;
const syntax = @import("syntax.zig");
const grammar = @import("grammar.zig");
const Match = grammar.Match;
const properties = @import("properties.zig");
const calc = @import("calc.zig");
const values_module = @import("values.zig");
const Unit = values_module.Unit;
const colour = @import("colour.zig");
const intern = @import("intern.zig");
const serialize = @import("serialize.zig");
const effects = @import("effects.zig");
const gaps_mod = @import("gaps.zig");
const fontrules = @import("fontrules.zig");
const grid = @import("grid.zig");
const ui = @import("ui.zig");
const containment = @import("containment.zig");
const anchors = @import("anchors.zig");
const columns_mod = @import("columns.zig");
const animations_mod = @import("animations.zig");
const counter_styles = @import("counter_styles.zig");
const interpolate = @import("interpolate.zig");

pub const Error = error{OutOfMemory};

/// A declaration's value as the cascade hands it over: its sheet's
/// component values, the store its matches are in, and its matches.
pub const Source = struct {
    values: *const syntax.Values,
    store: *const grammar.Store,
    matches: []const Match,
    /// The address of the sheet it was written in, its `url()`s are read
    /// against; null where it has none.
    address: ?[]const u8 = null,
};

/// What the units that need the font are, in pixels.
pub const Metrics = struct {
    ex: f64,
    cap: f64,
    ch: f64,
    ic: f64,
    /// `ch` where the element is set upright down a column (since 1.22).
    ch_upright: f64,
    /// The line of `line-height: normal`, for `lh` and `rlh` (since
    /// 1.36); 0 where the font cannot say.
    line: f64 = 0,

    /// CSS's fallbacks when the font cannot say: half an em, seven
    /// tenths of one, half an em, a whole one; `0` upright an em.
    pub fn fallback(size: f64) Metrics {
        return .{ .ex = size / 2, .cap = size * 0.7, .ch = size / 2, .ic = size, .ch_upright = size };
    }
};

/// Whether text of `text` is set upright down a column: `ch` is then the
/// advance of `0` along it (CSS Values 4's 6.1.1).
fn setUpright(text: *const css.Text) bool {
    return (text.writing_mode == .vertical_rl or text.writing_mode == .vertical_lr) and text.text_orientation == .upright;
}

/// What an element's values are worked out against.
pub const Context = struct {
    /// Memory the styles keep - lists, strings, calculations: the
    /// cascade's, given back when it is reset.
    memory: Memory,
    /// The parent's style; null at the root.
    parent: ?*const css.Style = null,
    /// The style of the box the element's boxes go into, where that is
    /// not the parent's: past a parent that is `display: contents`, the
    /// nearest element above that makes boxes (CSS Display 3 §2.5). What
    /// makes a flex container's child a block.
    layout_parent: ?*const css.Style = null,
    /// A scroll container's marker, group or button (1.47): its box goes
    /// where the layout puts it - into the group, beside the scroller -,
    /// not into its element's, so it is no item of its element's flex
    /// box or grid; the layout blockifies it where its box is one.
    laid_elsewhere: bool = false,
    /// The root element's font size, line height and measures (`rem`,
    /// `rlh`, `rex` ...); at the root its own are taken.
    root: ?*const css.Style = null,
    /// `medium`, in pixels.
    medium: f64 = 16,
    /// `medium` for a text in `monospace` alone, in pixels.
    monospace: f64 = 13,
    /// The document is in quirks mode: the keywords' sizes are the old
    /// browsers'.
    quirks: bool = false,
    /// The viewport, in CSS pixels.
    viewport: [2]f64 = .{ 1024, 768 },
    font_hook: ?*const css.FontHook = null,
    /// The user prefers a dark scheme.
    dark: bool = false,
    palette: ?*const css.Palette = null,
    /// The element's place among its siblings (`sibling-index()`).
    sibling_index: f64 = 1,
    sibling_count: f64 = 1,
    /// The `cq` units' containers, width and height (1.15): whether the
    /// element has a size container above it on the axis, and its
    /// content box once laid out (`calc.Environment`'s).
    query_found: [2]bool = .{ false, false },
    query: [2]?f64 = .{ null, null },
    /// Where strings and lists are kept once; without it each is a copy
    /// of its own.
    kept: ?*Kept = null,
    /// The sheets' `@font-feature-values` and `@font-palette-values`
    /// (1.12); without them an alternate's name and a palette's name
    /// name nothing.
    fonts: ?*const fontrules.FontRules = null,
    /// The element is MathML's, and not a pseudo-element of one: only
    /// such an element's `display` is `math` or `block math` (1.26).
    mathml: bool = false,
    /// The element is HTML's `table`, not a pseudo-element of one: a
    /// `-webkit-` `text-align` it is given or inherits is `start` there,
    /// as Blink's style adjuster has it (1.26).
    html_table: bool = false,
    /// The HTML body's style in quirks mode, where it is styled: what a
    /// user agent's `color: -internal-quirk-inherit` is (r36, the
    /// Quirks standard's 3.6, Blink's `TextLinkColors::TextColor`).
    body: ?*const css.Style = null,
    /// The parent's effective zoom: its `zoom` times its parent's, on up
    /// to the root (1.33, `zoom.zig`). `parent` is its style unzoomed -
    /// its lengths divided by it -, and the element's values are worked
    /// out unzoomed against it, then multiplied by the element's own
    /// effective zoom (`Builder.zoom`).
    parent_zoom: f64 = 1,
    /// An element in an `<svg>` whose lengths are user units: its own
    /// `zoom` scales none of them, its effective zoom 1 (1.33).
    zoom_ignored: bool = false,
    /// The scripts of the languages of the element, its parent and the
    /// root, which the font hook is told with each font it measures
    /// (`css.FontMetrics.script`, 1.37): the units of a font's measures
    /// are of the font as it is drawn in its element's language, as
    /// Chrome picks its generic families by it.
    script: css.FontScript = .none,
    parent_script: css.FontScript = .none,
    root_script: css.FontScript = .none,
};

/// The strings and lists a cascade's styles point to, each kept once, so
/// that groups with the same values compare the same (`intern.zig`).
pub const Kept = struct {
    /// What the tables are in; what they hold is in `Context.memory`.
    table: Memory,
    /// What additions are taken under while several tasks style with
    /// these tables (1.30); null while one does (`intern.zig`).
    lock: ?*const intern.Lock = null,
    strings: intern.Strings = .{},
    families: intern.Lists(css.Family) = .{},
    settings: intern.Lists(css.AxisSetting) = .{},
    lengths: intern.Lists(css.LengthPercentage) = .{},
    counters: intern.Lists(css.Counter) = .{},
    items: intern.Lists(css.ContentItem) = .{},
    filters: intern.Lists(css.Filter) = .{},
    transforms: intern.Lists(css.Transform) = .{},
    texts: intern.Lists([*:0]const u8) = .{},
    custom_properties: intern.Lists(css.CustomProperty) = .{},
    background_images: intern.Lists(css.BackgroundImage) = .{},
    background_sizes: intern.Lists(css.BackgroundSize) = .{},
    background_repeats: intern.Lists(css.BackgroundRepeat) = .{},
    attachments: intern.Lists(css.Attachment) = .{},
    visual_boxes: intern.Lists(css.VisualBox) = .{},
    shape_commands: intern.Lists(css.ShapeCommand) = .{},
    // The effects group's (1.9).
    images: intern.Lists(css.Image) = .{},
    image_options: intern.Lists(css.ImageOption) = .{},
    gradients: intern.Lists(css.Gradient) = .{},
    colour_stops: intern.Lists(css.ColourStop) = .{},
    shadows: intern.Lists(css.Shadow) = .{},
    blend_modes: intern.Lists(css.BlendMode) = .{},
    background_clips: intern.Lists(css.BackgroundClip) = .{},
    geometry_boxes: intern.Lists(css.GeometryBox) = .{},
    length_pairs: intern.Lists(css.LengthPair) = .{},
    mask_modes: intern.Lists(css.MaskMode) = .{},
    mask_composites: intern.Lists(css.MaskComposite) = .{},
    // The grid group's (1.10).
    track_items: intern.Lists(css.TrackItem) = .{},
    track_sizes: intern.Lists(css.TrackSize) = .{},
    grid_areas: intern.Lists(css.GridArea) = .{},
    // The UI group's (1.11).
    cursor_images: intern.Lists(css.CursorImage) = .{},
    // The font group's (1.12).
    features: intern.Lists(css.FeatureSetting) = .{},
    palette_colours: intern.Lists(css.PaletteColour) = .{},
    // The animations group's (1.17).
    optional_texts: intern.Lists(?[*:0]const u8) = .{},
    numbers: intern.Lists(f32) = .{},
    easings: intern.Lists(css.Easing) = .{},
    linear_stops: intern.Lists(css.LinearStop) = .{},
    directions: intern.Lists(css.AnimationDirection) = .{},
    play_states: intern.Lists(css.PlayState) = .{},
    fill_modes: intern.Lists(css.FillMode) = .{},
    compositions: intern.Lists(css.Composition) = .{},
    behaviors: intern.Lists(css.TransitionBehavior) = .{},
    axes: intern.Lists(css.TimelineAxis) = .{},
    timelines: intern.Lists(css.Timeline) = .{},
    range_edges: intern.Lists(css.RangeEdge) = .{},
    view_insets: intern.Lists(css.ViewInset) = .{},
    // The gaps group's (1.42): its widths are `numbers`.
    border_styles: intern.Lists(css.BorderStyle) = .{},
    colours: intern.Lists(css.Colour) = .{},
    // Calculations (1.14): their trees' nodes and children, and the
    // calculations made of them.
    calc_nodes: intern.Lists(calc.Node) = .{},
    calc_kids: intern.Lists(u32) = .{},
    expressions: intern.Set(Expression) = .{},
    /// The calculation kept last, while one task styles: the next is
    /// often the same.
    last_expression: ?*const Expression = null,
    /// The colours made from `currentcolor` (1.29).
    made: MadeColours = .{},

    pub fn deinit(k: *Kept) void {
        k.strings.deinit(k.table);
        inline for (list_fields) |name| @field(k, name).deinit(k.table);
        k.calc_nodes.deinit(k.table);
        k.calc_kids.deinit(k.table);
        k.expressions.deinit(k.table);
        k.made.deinit(k.table);
    }

    /// Forgets everything (the memory it was in is emptied) but the
    /// colours made from `currentcolor`, which are in the tables' own.
    pub fn clear(k: *Kept) void {
        k.strings.clear(k.table);
        inline for (list_fields) |name| @field(k, name).clear(k.table);
        k.calc_nodes.clear(k.table);
        k.calc_kids.clear(k.table);
        k.expressions.clear(k.table);
        k.last_expression = null;
    }

    const list_fields = .{
        "families",          "settings",         "lengths",            "counters",         "items",           "filters",        "transforms", "texts",           "custom_properties",
        "background_images", "background_sizes", "background_repeats", "attachments",      "visual_boxes",    "shape_commands", "images",     "image_options",   "gradients",
        "colour_stops",      "shadows",          "blend_modes",        "background_clips", "geometry_boxes",  "length_pairs",   "mask_modes", "mask_composites", "track_items",
        "track_sizes",       "grid_areas",       "cursor_images",      "features",         "palette_colours", "optional_texts", "numbers",    "easings",         "linear_stops",
        "directions",        "play_states",      "fill_modes",         "compositions",     "behaviors",       "axes",           "timelines",  "range_edges",     "view_insets",
        "border_styles",     "colours",
    };

    pub fn listOf(k: *Kept, comptime T: type) *intern.Lists(T) {
        inline for (list_fields) |name| {
            if (@TypeOf(@field(k, name)) == intern.Lists(T)) return &@field(k, name);
        }
        @compileError("computed: no list of " ++ @typeName(T));
    }
};

/// The colours made from `currentcolor` a cascade's styles hold
/// (`css.Colour.made`), each kept once by its computed value as Chrome
/// writes it, numbered from 1 in the order they are first met: two
/// equal numbers are one value, two others are not. Kept past the
/// cascade's restarts, so that a style kept from one walk to the next -
/// a restyle's, a hover's - finds its colours by the same numbers, and
/// past its resets while a transition runs, whose values hold them; given
/// back at a reset otherwise (`Cascade.reset`). At most `most` of them,
/// some 1.5 KB each: a page that makes more - a script that mixes
/// `currentcolor` by a percentage it changes each frame - has those past
/// them worked out as a colour of their own (`made` 0), which an
/// element that inherits it takes as it is and a border of `inset`,
/// `outset`, `groove` or `ridge` is shaded from (1.29).
pub const MadeColours = struct {
    /// How many a cascade keeps at most.
    pub const most = 512;
    /// The slots the numbers are found in by their texts' hashes: twice
    /// as many, so a table of `most` is half full.
    const slot_count = 2 * most;

    pub const Entry = struct {
        /// The computed value as Chrome writes it:
        /// `color-mix(in srgb, currentcolor, rgb(255, 0, 0))`.
        text: []u8,
        hash: u64,
        /// `text` read, worked out again with an element's colour.
        values: syntax.Values,
        /// The colour with #EEEEEE put in for `currentcolor`
        /// (`css.Edges.border_three_d`).
        three_d: u32,
    };

    /// The entries by their numbers, and the numbers by their texts'
    /// hashes (0 for none): made with the first colour, for `most`, so
    /// that an entry stays where it is while other tasks read it (1.30).
    const Room = struct {
        entries: [most]*Entry,
        slots: [slot_count]u32,
    };

    room: ?*Room = null,
    /// How many there are: written under the tables' lock.
    len: u32 = 0,

    /// Every colour given back: their numbers are free again (`most`).
    pub fn deinit(made: *MadeColours, table: Memory) void {
        if (made.room) |room| {
            for (room.entries[0..made.len]) |entry| free(table, entry);
            table.destroy(Room, room);
        }
        made.* = .{};
    }

    fn free(table: Memory, entry: *Entry) void {
        entry.values.deinit(table);
        table.free(u8, entry.text);
        table.destroy(Entry, entry);
    }

    /// How many colours are kept.
    pub fn count(made: *const MadeColours) u32 {
        return @atomicLoad(u32, &made.len, .acquire);
    }

    /// The colour numbered `number`; null for 0.
    pub fn of(made: *const MadeColours, number: u32) ?*const Entry {
        if (number == 0 or number > made.count()) return null;
        return made.room.?.entries[number - 1];
    }

    /// The number of the colour written `text`, if it is kept. Without
    /// a lock: a number is put in its slot after its entry is made.
    pub fn find(made: *const MadeColours, text: []const u8) ?u32 {
        const room = @atomicLoad(?*Room, &made.room, .acquire) orelse return null;
        const h = std.hash.Wyhash.hash(0, text);
        const mask = slot_count - 1;
        var at: usize = @intCast(h & mask);
        while (true) : (at = (at + 1) & mask) {
            const number = @atomicLoad(u32, &room.slots[at], .acquire);
            if (number == 0) return null;
            const entry = room.entries[number - 1];
            if (entry.hash == h and std.mem.eql(u8, entry.text, text)) return number;
        }
    }

    /// The colour written `text` kept, under `lock` where several tasks
    /// style: its number - the one it already has, where another task
    /// kept it meanwhile -; 0 once there are `most`. The entry is made
    /// before the lock is taken, and given back after it where it is
    /// not wanted.
    pub fn add(made: *MadeColours, table: Memory, lock: ?*const intern.Lock, text: []const u8, three_d: u32) Error!u32 {
        if (@atomicLoad(?*Room, &made.room, .acquire) == null) {
            const room = table.create(Room) orelse return error.OutOfMemory;
            @memset(&room.slots, 0);
            if (lock) |l| l.acquire();
            const had = made.room != null;
            if (!had) @atomicStore(?*Room, &made.room, room, .release);
            if (lock) |l| l.release();
            if (had) table.destroy(Room, room);
        }
        const entry = table.create(Entry) orelse return error.OutOfMemory;
        const copy = table.alloc(u8, text.len) orelse {
            table.destroy(Entry, entry);
            return error.OutOfMemory;
        };
        @memcpy(copy, text);
        const values = syntax.read(table, copy, .{}) catch {
            table.free(u8, copy);
            table.destroy(Entry, entry);
            return error.OutOfMemory;
        };
        const h = std.hash.Wyhash.hash(0, text);
        entry.* = .{ .text = copy, .hash = h, .values = values, .three_d = three_d };
        const room = made.room.?;
        if (lock) |l| l.acquire();
        const number: u32 = number: {
            if (lock != null) if (made.find(text)) |known| break :number known;
            if (made.len >= most) break :number 0;
            room.entries[made.len] = entry;
            const number = made.len + 1;
            const mask = slot_count - 1;
            var at: usize = @intCast(h & mask);
            while (room.slots[at] != 0) at = (at + 1) & mask;
            @atomicStore(u32, &room.slots[at], number, .release);
            @atomicStore(u32, &made.len, number, .release);
            break :number number;
        };
        if (lock) |l| l.release();
        if (number == 0 or room.entries[number - 1] != entry) free(table, entry);
        return number;
    }
};

/// A calculation kept for the layout (`css.Calc`): a tree and its root.
pub const Expression = struct {
    tree: calc.Tree,
    root: u32,
    /// How many nodes deep the tree goes: working it out takes stack for
    /// each.
    depth: u32 = 1,
};

/// The groups of one element's style being worked out.
pub const Builder = struct {
    context: *const Context,
    font: css.Font,
    text: css.Text,
    list: css.List,
    painting: css.Painting,
    box: css.Box,
    edges: css.Edges,
    position: css.Position,
    background: css.Background,
    shape: css.Shape,
    generated: css.Generated,
    layout: css.Layout,
    effects: css.Effects,
    grid: css.Grid,
    ui: css.UI,
    containment: css.Containment,
    columns: css.Columns,
    animations: css.Animations,
    /// Since 1.42.
    gaps: css.Gaps = .{},
    /// The element's font's measures, asked of the hook when a value
    /// first needs them: of the font as it was when a value first could
    /// (`metrics_font`, `environment`), since the font last changed.
    metrics: ?Metrics = null,
    metrics_font: ?css.Font = null,
    /// The root's font's, the same.
    root_metrics: ?Metrics = null,
    /// A value read the element's place among its siblings
    /// (`sibling-index()`): its style is its own (`calc.Environment`).
    sibling_read: bool = false,
    /// `color` was given another value once the rest were worked out -
    /// an animation's or a transition's -: the colours made from
    /// `currentcolor` are worked out again with it (1.29).
    recoloured: bool = false,
    /// `color` is its initial value: the root's that no declaration
    /// gives one, or one given `initial` - `CanvasText` of the
    /// element's scheme, as Chrome 159 has it: white where it is dark
    /// (`finish`, since 1.45).
    colour_initial: bool = false,
    /// The element's effective zoom: its `zoom` times the parent's
    /// effective zoom (1.33); its lengths are multiplied by it once
    /// worked out (`zoom.zoomBuilder`).
    zoom: f64 = 1,

    /// The inherited groups as the parent's, the others initial.
    pub fn init(context: *const Context) Builder {
        var b: Builder = undefined;
        b.begin(context);
        return b;
    }

    /// `init` where `b` is: no builder in a frame of its own beside
    /// the caller's (1.42's review: 7 KB off the deepest style's stack).
    pub fn begin(b: *Builder, context: *const Context) void {
        // The groups set one by one where the builder is, not made
        // beside it and copied (a frame of one builder, since 1.42).
        b.* = Builder{
            .context = context,
            .font = undefined,
            .text = undefined,
            .list = undefined,
            .painting = undefined,
            .box = undefined,
            .edges = undefined,
            .position = undefined,
            .background = undefined,
            .shape = undefined,
            .generated = undefined,
            .layout = undefined,
            .effects = undefined,
            .grid = undefined,
            .ui = undefined,
            .containment = undefined,
            .columns = undefined,
            .animations = undefined,
            .zoom = context.parent_zoom,
        };
        inline for (.{ "font", "text", "list", "painting", "box", "edges", "position", "background", "shape", "generated", "layout", "effects", "grid", "ui", "containment", "columns", "animations" }) |name| {
            @field(b.*, name) = @field(initial, name);
        }
        if (context.parent) |parent| {
            b.font = parent.font.*;
            b.text = parent.text.*;
            b.list = parent.list.*;
            b.painting = parent.painting.*;
            // The layout and effects groups are not inherited, but some
            // of their fields.
            for (inherited_spans) |span| b.copyFrom(parent, span);
        } else {
            b.font.size = @floatCast(context.medium);
            b.colour_initial = true;
        }
    }

    /// The longhand's value given: worked out into its slot. A value
    /// read as another property's (a logical property's is its physical
    /// one's, `<'border-top-width'>`) is handed on as that property's own.
    pub fn apply(b: *Builder, property: properties.Id, source: Source) Error!void {
        const slot = slotOf(property) orelse return;
        var s = source;
        while (s.matches.len > 1 and s.matches[0].role == .property and s.matches[0].inner == s.matches.len - 1) s.matches = s.matches[1..];
        if (s.matches.len == 0) return;
        try slot.handler(b, s);
    }

    /// The longhand's value as the parent's (`inherit`); the initial
    /// one at the root.
    pub fn inherit(b: *Builder, property: properties.Id) void {
        const slot = slotOf(property) orelse return;
        const parent = b.context.parent orelse return b.reset(property);
        if (property == properties.id("color")) b.colour_initial = false;
        b.copyFrom(parent, .{ .group = slot.group, .offset = slot.offset, .size = slot.size });
        if (slot.also) |part| b.copyFrom(parent, part);
    }

    fn copyFrom(b: *Builder, parent: *const css.Style, part: Span) void {
        const from: []const u8 = switch (part.group) {
            inline else => |g| std.mem.asBytes(@field(parent, @tagName(g))),
        };
        @memcpy(b.bytes(part.group)[part.offset..][0..part.size], from[part.offset..][0..part.size]);
    }

    fn copyInitial(b: *Builder, part: Span) void {
        const from: []const u8 = switch (part.group) {
            inline else => |g| std.mem.asBytes(&@field(initial, @tagName(g))),
        };
        @memcpy(b.bytes(part.group)[part.offset..][0..part.size], from[part.offset..][0..part.size]);
    }

    /// The longhand's initial value (`initial`).
    pub fn reset(b: *Builder, property: properties.Id) void {
        const slot = slotOf(property) orelse return;
        if (property == properties.id("color")) b.colour_initial = true;
        b.copyInitial(.{ .group = slot.group, .offset = slot.offset, .size = slot.size });
        if (slot.also) |part| b.copyInitial(part);
        if (slot.group == .font and property == properties.id("font-size")) {
            // `medium`, for the family the element has.
            b.font.size_keyword = 4;
            b.font.size_absolute = false;
            b.font.size = @floatCast(b.keywordSize(4));
            b.fontChanged();
        }
    }

    /// The size of the keyword `keyword` (1 for `xx-small` to 8 for
    /// `xxx-large`) for the element's family, as Blink has it: from its
    /// tables for a `medium` of 9 to 16 pixels - in quirks mode the old
    /// browsers' -, and in proportion to `medium` past them.
    fn keywordSize(b: *const Builder, keyword: u8) f64 {
        const medium = if (isMonospace(&b.font)) b.context.monospace else b.context.medium;
        const row = @round(medium);
        if (row >= 9 and row <= 16) {
            const table = if (b.context.quirks) &quirks_sizes else &strict_sizes;
            return table[@as(usize, @intFromFloat(row)) - 9][keyword - 1];
        }
        return @max(size_factors[keyword - 1] * medium, 6);
    }

    /// What browsers do to a size not in absolute units when the family
    /// turns to `monospace` alone or from it, between an element and its
    /// parent - given in `em` or `%`, or taken from the parent: a
    /// keyword's is the keyword's for the new family, any other is
    /// scaled by the two `medium`s. So `<pre>` and `<code>` are 13
    /// pixels on a page of 16 that sets no size of its own, and 16 again
    /// in a font of another family inside them.
    pub fn settleFontSize(b: *Builder) void {
        if (b.font.size_absolute) return;
        const was = if (b.context.parent) |p| isMonospace(p.font) else false;
        const now = isMonospace(&b.font);
        if (was == now) return;
        if (b.font.size_keyword != 0) {
            b.font.size = @floatCast(b.keywordSize(b.font.size_keyword));
        } else if (b.context.medium > 0 and b.context.monospace > 0) {
            const ratio = b.context.monospace / b.context.medium;
            const size: f64 = b.font.size;
            b.font.size = sizeWithin(if (now) size * ratio else size / ratio);
        }
        b.fontChanged();
    }

    /// `font-size: math` worked out again for the element's
    /// `math-depth` as it is now: what a keyframe that gives it shows
    /// once the depth is mixed (1.26).
    pub fn mathFontSize(b: *Builder) void {
        const parent: f64 = if (b.context.parent) |p| p.font.size else b.context.medium;
        b.font.size = sizeWithin(parent * mathScale(b));
        b.font.size_keyword = 0;
        b.font.size_absolute = if (b.context.parent) |p| p.font.size_absolute else false;
        b.settleFontSize();
        b.fontChanged();
    }

    /// The effective zoom as the element's `zoom` makes it now: its own
    /// times its parent's (1.33). Before the widths that snap zoomed
    /// (`borderWidth`) are worked out.
    pub fn settleZoom(b: *Builder) void {
        b.zoom = if (b.context.zoom_ignored) 1 else b.context.parent_zoom * b.box.zoom;
        // Kept in the style, for the layout (1.37).
        b.box.effective_zoom = @floatCast(b.zoom);
    }

    pub fn bytes(b: *Builder, group: Group) []u8 {
        return switch (group) {
            inline else => |g| std.mem.asBytes(&@field(b, @tagName(g))),
        };
    }

    /// What is left once every longhand is in: a border with no style
    /// has no width, `currentcolor` is the element's colour, and so is
    /// it in a colour made from it (1.29).
    pub fn finish(b: *Builder) Error!void {
        // The initial `color`, `CanvasText`, of a dark scheme (1.45).
        if (b.colour_initial and b.usedDark()) {
            const index = @intFromEnum(css.SystemColour.canvas_text);
            const argb = if (b.context.palette) |palette| palette.dark[index] else colour.dark_palette[index];
            b.text.color = fromColour(colour.fromRgb24(argb & 0xFFFFFF, @as(f64, @floatFromInt(argb >> 24)) / 255));
            b.recoloured = true;
        }
        for (0..4) |i| {
            if (b.edges.border_style[i] == .none or b.edges.border_style[i] == .hidden) b.edges.border_width[i] = 0;
        }
        if (b.columns.rule_style == .none or b.columns.rule_style == .hidden) b.columns.rule_width = 0;
        // A colour made from `currentcolor` is worked out again where it
        // may have been with another colour than the element's (1.29).
        const again = b.recolour();
        for (&b.edges.border_color) |*c| try b.settleColour(c, again);
        try b.settleColour(&b.box.text_decoration_color, again);
        try b.settleColour(&b.background.color, again);
        try b.settleColour(&b.shape.stop_color, again);
        try b.settleColour(&b.shape.flood_color, again);
        try b.settleColour(&b.shape.lighting_color, again);
        try b.settleColour(&b.painting.fill.colour, again);
        try b.settleColour(&b.painting.stroke.colour, again);
        // A copy: the list is kept with the styles, and another element
        // of another colour may have it (1.29).
        try effects.resolveColours(css.Filter, b, b.box.filter_count, &b.box.filters, again);
        try b.settleColour(&b.layout.scrollbar_thumb, again);
        try b.settleColour(&b.layout.scrollbar_track, again);
        try b.settleColour(&b.effects.outline_color, again);
        try b.settleColour(&b.columns.rule_color, again);
        // The rules' colours in the gaps (1.42).
        try gaps_mod.settle(b, again);
        try b.settleColour(&b.effects.text_stroke_color, again);
        try b.settleColour(&b.effects.text_fill_color, again);
        try b.settleColour(&b.text.text_emphasis_colour, again);
        try b.settleColour(&b.ui.accent_color, again);
        try b.settleColour(&b.ui.caret_color, again);
        try b.settleColour(&b.ui.caret_text, again);
        try effects.resolveColours(css.Shadow, b, b.effects.box_shadow_count, &b.effects.box_shadows, again);
        try effects.resolveColours(css.Shadow, b, b.effects.text_shadow_count, &b.effects.text_shadows, again);
        try effects.resolveColours(css.Filter, b, b.effects.backdrop_filter_count, &b.effects.backdrop_filters, again);
        for (b.edges.border_color, &b.edges.border_three_d) |c, *three_d| three_d.* = b.threeD(c);
        try settleFeatures(b);
        b.settleLayout();
        b.settleText();
        // Its anchor functions, once its position is known (1.42).
        try anchors.settle(b);
        // The script of the element's language, which its text is
        // shaped in (1.38): the one its font's measures are asked in.
        b.font.script = b.context.script;
    }

    /// An HTML `table`'s `-webkit-left`, `-webkit-right` or
    /// `-webkit-center` - its own or inherited, from a `<center>` - is
    /// `start`, as Blink's style adjuster sets it back: the blocks in
    /// its cells are not moved by what the table is in, nor their lines
    /// (1.26).
    fn settleText(b: *Builder) void {
        if (!b.context.html_table) return;
        switch (b.text.text_align) {
            .webkit_left, .webkit_right, .webkit_center => b.text.text_align = .start,
            else => {},
        }
    }

    /// What the layout's values make of each other (CSS 2.1 §9.7, CSS
    /// Display 3 §2.7, CSS Flexbox 1 §4, CSS Overflow 4 §4.2, CSS Box
    /// Alignment 3 §6.1): a box positioned absolutely does not float;
    /// one that floats or is positioned so, the root's and a flex, grid
    /// or math container's child are blocks (a math box's as Blink has
    /// it, 1.26) - not a `-webkit-box`'s, whose children keep their
    /// display as Blink keeps it (1.28) -; a legacy flex box laid out
    /// vertically with `-webkit-line-clamp`, or a `line-clamp` that
    /// clamps, is a block that clamps its lines; `justify-items: legacy`
    /// is the parent's legacy value, or normal.
    fn settleLayout(b: *Builder) void {
        const l = &b.layout;
        // `math` and `block math` on an element that is not MathML's, or
        // on a pseudo-element, are `inline` and `block` (1.26).
        if (b.box.display.inside == .math and !b.context.mathml) b.box.display.inside = .flow;
        l.display_before = b.box.display;
        const absolute = l.position == .absolute or l.position == .fixed;
        if (absolute) l.float = .none;
        const clamps = l.webkit_line_clamp != 0 or (l.max_lines != 0 and (l.@"continue" == .collapse or l.@"continue" == .webkit_legacy));
        if (l.webkit_box and l.webkit_box_orient_vertical and clamps) b.box.display.inside = .flow_root;
        const container = b.context.layout_parent orelse b.context.parent;
        const parent_box: ?css.Display = if (container) |p| p.box.display else null;
        const legacy_parent = if (container) |p| p.layout.webkit_box else false;
        const item = if (b.context.laid_elsewhere) false else if (parent_box) |d| d.box == .normal and ((d.inside == .flex and !legacy_parent) or d.inside == .grid or d.inside == .math) else false;
        if (absolute or l.float != .none or b.context.parent == null or item) blockify(&b.box.display);
        if (l.justify_items.kind == .legacy and !l.justify_items.legacy) {
            const inherited = if (b.context.parent) |p| p.layout.justify_items else css.Alignment{};
            l.justify_items = if (inherited.legacy) inherited else .{};
        }
    }

    // --- what the units need -----------------------------------------------------

    /// The units of the element's own values, in pixels; those of its
    /// font's measures of the font as it is now, asked of the hook where
    /// a value needs them.
    pub fn environment(b: *Builder) calc.Environment {
        if (b.metrics == null and b.metrics_font == null) b.metrics_font = b.font;
        return b.environmentAt(b.font.size, own_font, b.lineHeight(), b.font.line_height.kind == .normal);
    }

    /// The units of `font-size` itself: the parent's font.
    fn parentEnvironment(b: *Builder) calc.Environment {
        const size: f64 = if (b.context.parent) |p| p.font.size else b.context.medium;
        const lh: f64 = if (b.context.parent) |p| lineHeightOf(p.font) else size * 1.2;
        const normal = if (b.context.parent) |p| p.font.line_height.kind == .normal else false;
        return b.environmentAt(@floatCast(size), parent_font, lh, normal);
    }

    /// The fonts the units of a font's measures may be of (`measure`).
    const own_font: u8 = 0;
    const parent_font: u8 = 1;

    /// `normal`: whether `line_height` is of `line-height: normal` - `lh`
    /// is then the font's own line, where it says one (1.36).
    fn environmentAt(b: *Builder, size: f32, font: u8, line_height: f64, normal: bool) calc.Environment {
        const root_font: ?*const css.Font = if (b.context.root) |r| r.font else null;
        // The root's as it is unzoomed (1.33): its effective zoom is its
        // own `zoom`.
        const root_zoom: f64 = if (b.context.root) |r| r.box.zoom else 1;
        const rem: f64 = if (root_font) |f| f.size / root_zoom else size;
        const rlh: f64 = if (root_font) |f| lineHeightOf(f) / root_zoom else line_height;
        const view = b.context.viewport;
        return .{
            .em = size,
            .rem = rem,
            .measures = .{ .context = b, .font = font, .measure = measure },
            .lh = line_height,
            .rlh = rlh,
            .lh_normal = normal,
            .rlh_normal = if (root_font) |f| f.line_height.kind == .normal else normal,
            .small = view,
            .large = view,
            .dynamic = view,
            .vertical = b.text.writing_mode != .horizontal_tb,
            .sibling_index = b.context.sibling_index,
            .sibling_count = b.context.sibling_count,
            .sibling_read = &b.sibling_read,
            .container_found = b.context.query_found,
            .container = b.context.query,
            .queried = &b.containment.queried,
        };
    }

    /// `ex`, `cap`, `ch` and `ic` of the element's font or its parent's
    /// (`font`), or of the root's - the font's own where it is the root.
    /// `ch` is the advance of `0` across, or down the column where the
    /// element whose font it is sets its text upright in one. Since 1.36
    /// the font's line of `line-height: normal` after them, for `lh` and
    /// `rlh`, 0 where it cannot say.
    fn measure(context: *anyopaque, font: u8, root: bool) [5]f64 {
        const b: *Builder = @ptrCast(@alignCast(context));
        var upright = false;
        const m = if (root and b.context.root != null) m: {
            upright = setUpright(b.context.root.?.text);
            // The root's font's measures unzoomed (1.33).
            const r = b.rootMetrics(b.context.root.?.font, b.context.root_script);
            const z = b.context.root.?.box.zoom;
            if (z == 1) break :m r;
            break :m Metrics{ .ex = r.ex / z, .cap = r.cap / z, .ch = r.ch / z, .ic = r.ic / z, .ch_upright = r.ch_upright / z, .line = r.line / z };
        } else if (font == own_font) m: {
            upright = setUpright(&b.text);
            break :m b.ownMetrics();
        } else if (b.context.parent) |p| m: {
            upright = setUpright(p.text);
            break :m b.metricsOf(p.font, b.context.parent_script);
        } else Metrics.fallback(b.context.medium);
        return .{ m.ex, m.cap, if (upright) m.ch_upright else m.ch, m.ic, m.line };
    }

    fn ownMetrics(b: *Builder) Metrics {
        if (b.metrics) |m| return m;
        const m = b.metricsOf(if (b.metrics_font) |*f| f else &b.font, b.context.script);
        b.metrics = m;
        return m;
    }

    /// The font changed: its measures are asked again.
    fn fontChanged(b: *Builder) void {
        b.metrics = null;
        b.metrics_font = null;
    }

    fn rootMetrics(b: *Builder, font: *const css.Font, script: css.FontScript) Metrics {
        if (b.root_metrics) |m| return m;
        const m = b.metricsOf(font, script);
        b.root_metrics = m;
        return m;
    }

    /// The hook's measures of `font` as it is drawn in a language of
    /// `script` (1.37).
    fn metricsOf(b: *Builder, font: *const css.Font, script: css.FontScript) Metrics {
        var m = Metrics.fallback(font.size);
        const hook = b.context.font_hook orelse return m;
        var got = css.FontMetrics{ .script = script };
        if (!hook.function(hook, font, font.size, &got)) return m;
        if (got.x_height > 0) m.ex = got.x_height;
        if (got.cap_height > 0) m.cap = got.cap_height;
        if (got.zero_advance > 0) m.ch = got.zero_advance;
        if (got.ideograph_advance > 0) m.ic = got.ideograph_advance;
        if (got.zero_upright > 0) m.ch_upright = got.zero_upright;
        if (got.line_spacing > 0) m.line = got.line_spacing;
        return m;
    }

    fn lineHeight(b: *Builder) f64 {
        return lineHeightOf(&b.font);
    }

    /// Whether the element's colours are of a dark scheme: what
    /// `color-scheme` allows, and of that what the user prefers.
    pub fn usedDark(b: *const Builder) bool {
        return usedDarkOf(b.text.color_scheme, b.context.dark);
    }

    /// What a colour is read with: the element's colour, scheme,
    /// palettes and units.
    fn colourContext(b: *const Builder, env: *const calc.Environment) colour.Context {
        var context = colour.Context{ .dark = b.usedDark(), .current = toColour(b.text.color), .environment = env };
        if (b.context.palette) |palette| {
            context.light_palette = @ptrCast(&palette.light);
            context.dark_palette = @ptrCast(&palette.dark);
        }
        return context;
    }

    /// Whether the colours made from `currentcolor` (`css.Colour.made`)
    /// may have been worked out with another colour than the element's:
    /// the parent's, inherited or taken with `inherit`, or its own
    /// before an animation gave it another (1.29).
    fn recolour(b: *const Builder) bool {
        if (b.recoloured) return true;
        const parent = b.context.parent orelse return false;
        return !sameColour(b.text.color, parent.text.color);
    }

    /// `currentcolor` made the element's colour; where `again`, a colour
    /// made from it worked out again with that colour, as Chrome works
    /// out an inherited one (1.29).
    pub fn settleColour(b: *Builder, c: *css.Colour, again: bool) Error!void {
        resolveCurrent(c, b.text.color);
        if (!again or c.made == 0) return;
        const kept = b.context.kept orelse return;
        const made = kept.made.of(c.made) orelse return;
        const env = b.environment();
        const context = b.colourContext(&env);
        const parsed = try colour.parse(b.context.memory, &made.values, 0, &context) orelse return;
        switch (parsed) {
            .colour => |worked| {
                const number = c.made;
                c.* = fromColour(worked);
                c.via_current = true;
                c.made = number;
            },
            .later => {},
        }
    }

    /// What a border in `c` of `inset`, `outset`, `groove` or `ridge` is
    /// shaded from (`css.Edges.border_three_d`, 1.29).
    fn threeD(b: *const Builder, c: css.Colour) u32 {
        if (c.current) return 0xFF000000 | three_d_current;
        if (c.made != 0) if (b.context.kept) |kept| if (kept.made.of(c.made)) |made| return made.three_d;
        return c.argb;
    }
};

/// Whether two colours `color` gives are the same colour.
fn sameColour(x: css.Colour, y: css.Colour) bool {
    return x.argb == y.argb and std.mem.eql(f32, &x.c, &y.c) and x.alpha == y.alpha and x.space == y.space and x.none == y.none and x.legacy == y.legacy;
}

/// Whether colours of `scheme` are dark where the user prefers a dark
/// scheme or not: `normal` and a scheme without `dark` are light, one
/// without `light` dark, and one with both what the user prefers.
pub fn usedDarkOf(scheme: css.ColorScheme, prefers_dark: bool) bool {
    if (scheme.dark and !scheme.light) return true;
    if (scheme.light and !scheme.dark) return false;
    if (!scheme.light and !scheme.dark) return false;
    return prefers_dark;
}

fn lineHeightOf(font: *const css.Font) f64 {
    return switch (font.line_height.kind) {
        .normal => font.size * 1.2,
        .number => font.size * font.line_height.value,
        .length => font.line_height.value,
    };
}

/// `currentcolor` (`c.current`) made the element's colour; the flag is
/// kept.
pub fn resolveCurrent(c: *css.Colour, current: css.Colour) void {
    if (!c.current) return;
    c.argb = current.argb;
    c.c = current.c;
    c.alpha = current.alpha;
    c.space = current.space;
    c.none = current.none;
    c.legacy = current.legacy;
}

// --- the slots ----------------------------------------------------------------------

pub const Group = enum { font, text, list, painting, box, edges, position, background, shape, generated, layout, effects, grid, ui, containment, columns, animations, gaps };

pub const Handler = *const fn (b: *Builder, source: Source) Error!void;

pub const Slot = struct {
    group: Group,
    offset: u16,
    size: u16,
    handler: Handler,
    /// A field of another group the property's value goes into as well,
    /// taken with the rest by `inherit` and `reset`.
    also: ?Span = null,
};

/// Bytes of a group.
const Span = struct {
    group: Group,
    offset: u16,
    size: u16,
};

fn GroupType(comptime group: Group) type {
    return @FieldType(Builder, @tagName(group));
}

/// The bytes of fields `first` to `last` of a group.
pub fn fields(comptime group: Group, comptime first: []const u8, comptime last: []const u8, handler: Handler) Slot {
    // Room for the slot table's every property, which is worked out
    // with these.
    @setEvalBranchQuota(10_000);
    const G = GroupType(group);
    const start = @offsetOf(G, first);
    const end = @offsetOf(G, last) + @sizeOf(@FieldType(G, last));
    return .{ .group = group, .offset = start, .size = end - start, .handler = handler };
}

pub fn field(comptime group: Group, comptime name: []const u8, handler: Handler) Slot {
    return fields(group, name, name, handler);
}

/// A field, and one of another group the value goes into as well.
pub fn fieldAnd(comptime group: Group, comptime name: []const u8, comptime other: Group, comptime other_name: []const u8, handler: Handler) Slot {
    var slot = field(group, name, handler);
    const G = GroupType(other);
    slot.also = .{ .group = other, .offset = @offsetOf(G, other_name), .size = @sizeOf(@FieldType(G, other_name)) };
    return slot;
}

/// Fields `first` to `last` of a group, and `other_first` to
/// `other_last` of another the value goes into as well.
pub fn fieldsAnd(comptime group: Group, comptime first: []const u8, comptime last: []const u8, comptime other: Group, comptime other_first: []const u8, comptime other_last: []const u8, handler: Handler) Slot {
    var slot = fields(group, first, last, handler);
    const G = GroupType(other);
    const start = @offsetOf(G, other_first);
    slot.also = .{ .group = other, .offset = start, .size = @offsetOf(G, other_last) + @sizeOf(@FieldType(G, other_last)) - start };
    return slot;
}

/// One side of an array of four (`edges.margin[1]`).
fn side(comptime group: Group, comptime name: []const u8, comptime index: usize, handler: Handler) Slot {
    const G = GroupType(group);
    const Element = @typeInfo(@FieldType(G, name)).array.child;
    return .{ .group = group, .offset = @offsetOf(G, name) + index * @sizeOf(Element), .size = @sizeOf(Element), .handler = handler };
}

/// A keyword into an enum field: its words with `-` as `_`.
pub fn keywordInto(comptime group: Group, comptime name: []const u8) Slot {
    return field(group, name, struct {
        fn f(b: *Builder, s: Source) Error!void {
            const T = @FieldType(GroupType(group), name);
            const word = firstKeyword(s) orelse return;
            if (enumOf(T, word)) |v| @field(@field(b, @tagName(group)), name) = v;
        }
    }.f);
}

/// `text-align`: Blink's `-webkit-match-parent` (1.26) is the parent's
/// value, a start or end in it made left or right by the parent's
/// direction (CSS Text 4's `match-parent`, which since 1.32 is not read,
/// as Chrome 158 takes it not - nor `text-align-last`'s), a `-webkit-`
/// one kept as it is; start at the root. Blink's `-webkit-left`, `-webkit-right` and
/// `-webkit-center` keep their names, and a child inherits them so
/// (1.26; 1.25 read them and left them out); its `-webkit-auto` is
/// `start` (1.26). Its `-internal-center` - a header cell's in a user
/// agent's sheet alone (`properties.Options.user_agent`), HTML's rule
/// that centres a `<th>` only where what it is in leaves its alignment
/// as it starts - is `center` where the parent's is `start`, its initial
/// value, or there is no parent, and the parent's otherwise - `left`,
/// `end`, `-webkit-right` ... -, as Blink's `TextAlign::ApplyValue`
/// makes it (1.32): what is in the cell inherits that, and nothing sees
/// the keyword.
fn alignInto(comptime name: []const u8) Slot {
    return field(.text, name, struct {
        fn f(b: *Builder, s: Source) Error!void {
            const T = @FieldType(css.Text, name);
            const word = firstKeyword(s) orelse return;
            if (std.ascii.eqlIgnoreCase(word, "-internal-center")) {
                const inherited: T = if (b.context.parent) |parent| @field(parent.text, name) else .start;
                @field(b.text, name) = if (inherited == .start) .center else inherited;
                return;
            }
            const value: T = if (std.ascii.eqlIgnoreCase(word, "-webkit-match-parent"))
                .match_parent
            else if (std.ascii.eqlIgnoreCase(word, "-webkit-auto"))
                .start
            else
                enumOf(T, if (word[0] == '-') word[1..] else word) orelse return;
            if (value != .match_parent) {
                @field(b.text, name) = value;
                return;
            }
            const parent = b.context.parent orelse {
                @field(b.text, name) = .start;
                return;
            };
            const rtl = parent.text.direction == .rtl;
            @field(b.text, name) = switch (@field(parent.text, name)) {
                .start => if (rtl) .right else .left,
                .end => if (rtl) .left else .right,
                else => |inherited| inherited,
            };
        }
    }.f);
}

fn sideHandler(comptime group: Group, comptime name: []const u8, comptime index: usize, comptime kind: enum { size, lp, width, style, colour, radius }) Slot {
    return side(group, name, index, struct {
        fn f(b: *Builder, s: Source) Error!void {
            const target = &@field(@field(b, @tagName(group)), name)[index];
            switch (kind) {
                .size => {
                    target.* = try sizeValue(b, s);
                    if (group == .edges and comptime std.mem.eql(u8, name, "margin")) marginQuirk(b, s, index);
                },
                .lp => target.* = try lengthPercentageOf(b, s),
                .width => target.* = try borderWidth(b, s),
                .style => if (firstKeyword(s)) |w| {
                    if (enumOf(css.BorderStyle, w)) |v| target.* = v;
                },
                .colour => target.* = try colourOf(b, s, s.matches[0]),
                .radius => target.* = try radius(b, s),
            }
        }
    }.f);
}

/// A margin's quirk (1.44, `css.MarginQuirk`): whether the user agent's
/// sheet gave the margin in Blink's `__qem`, kept for the block-start or
/// block-end side the physical side `index` is in the element's writing
/// mode.
fn marginQuirk(b: *Builder, s: Source, index: usize) void {
    var quirky = false;
    for (s.matches) |m| {
        if (m.role == .leaf and m.node.kind == .basic and !m.is_calc and token(s, m).flags.quirky) quirky = true;
    }
    const start: usize, const end: usize = switch (b.text.writing_mode) {
        .horizontal_tb => .{ 0, 2 },
        .vertical_rl, .sideways_rl => .{ 1, 3 },
        .vertical_lr, .sideways_lr => .{ 3, 1 },
    };
    if (index == start) b.layout.margin_quirk.block_start = quirky;
    if (index == end) b.layout.margin_quirk.block_end = quirky;
}

/// `scroll-padding-top` and its kin: the side's length, and its flag of
/// `auto` as well.
fn scrollPadding(comptime index: usize) Slot {
    var slot = side(.ui, "scroll_padding", index, ui.paddingInto(index));
    slot.also = .{ .group = .ui, .offset = @offsetOf(css.UI, "scroll_padding_auto") + index, .size = 1 };
    return slot;
}

const slot_table = [_]struct { []const u8, Slot }{
    // The font.
    .{ "font-family", fields(.font, "families", "family_count", fontFamily) },
    .{ "font-size", field(.font, "size", fontSize) },
    .{ "font-weight", field(.font, "weight", fontWeight) },
    .{ "font-style", field(.font, "style", fontStyle) },
    .{ "font-width", field(.font, "width", fontWidth) },
    .{ "line-height", field(.font, "line_height", lineHeightHandler) },
    .{ "font-size-adjust", field(.font, "size_adjust", fontSizeAdjust) },
    .{ "font-optical-sizing", keywordInto(.font, "optical_sizing") },
    .{ "font-kerning", keywordInto(.font, "kerning") },
    .{ "font-synthesis-weight", keywordInto(.font, "synthesis_weight") },
    .{ "font-synthesis-style", keywordInto(.font, "synthesis_style") },
    .{ "font-synthesis-small-caps", keywordInto(.font, "synthesis_small_caps") },
    .{ "font-synthesis-position", keywordInto(.font, "synthesis_position") },
    .{ "font-variant-caps", keywordInto(.font, "variant_caps") },
    .{ "font-variant-position", keywordInto(.font, "variant_position") },
    .{ "font-variant-emoji", keywordInto(.font, "variant_emoji") },
    .{ "font-variant-ligatures", field(.font, "variant_ligatures", flagsInto(.font, "variant_ligatures", css.Ligatures)) },
    .{ "font-variant-numeric", field(.font, "variant_numeric", flagsInto(.font, "variant_numeric", css.NumericVariant)) },
    .{ "font-variant-east-asian", field(.font, "variant_east_asian", flagsInto(.font, "variant_east_asian", css.EastAsianVariant)) },
    .{ "font-variant-alternates", field(.font, "variant_alternates", fontVariantAlternates) },
    .{ "font-variation-settings", fields(.font, "variation_count", "variations", fontVariationSettings) },
    .{ "font-feature-settings", fields(.font, "feature_count", "features", fontFeatureSettings) },
    .{ "font-language-override", field(.font, "language_override", fontLanguageOverride) },
    .{ "font-palette", field(.font, "palette", fontPalette) },
    // The text.
    .{ "color", field(.text, "color", colourProperty) },
    .{ "direction", keywordInto(.text, "direction") },
    .{ "writing-mode", field(.text, "writing_mode", writingMode) },
    .{ "text-orientation", field(.text, "text_orientation", textOrientation) },
    .{ "text-align", alignInto("text_align") },
    .{ "text-align-last", keywordInto(.text, "text_align_last") },
    .{ "text-transform", field(.text, "text_transform", textTransform) },
    .{ "text-indent", field(.text, "text_indent", textIndent) },
    .{ "letter-spacing", field(.text, "letter_spacing", letterSpacing) },
    .{ "word-spacing", field(.text, "word_spacing", wordSpacing) },
    .{ "white-space-collapse", keywordInto(.text, "white_space_collapse") },
    .{ "text-wrap-mode", keywordInto(.text, "text_wrap_mode") },
    .{ "text-wrap-style", keywordInto(.text, "text_wrap_style") },
    .{ "tab-size", field(.text, "tab_size", tabSize) },
    .{ "word-break", keywordInto(.text, "word_break") },
    .{ "overflow-wrap", keywordInto(.text, "overflow_wrap") },
    .{ "line-break", keywordInto(.text, "line_break") },
    .{ "hyphens", keywordInto(.text, "hyphens") },
    .{ "hyphenate-character", field(.text, "hyphenate_character", hyphenateCharacter) },
    .{ "hyphenate-limit-chars", field(.text, "hyphenate_limit_chars", hyphenateLimitChars) },
    .{ "text-rendering", keywordInto(.text, "text_rendering") },
    .{ "text-underline-position", field(.text, "text_underline_position", flagsInto(.text, "text_underline_position", css.UnderlinePosition)) },
    .{ "text-underline-offset", field(.text, "text_underline_offset", underlineOffset) },
    .{ "text-decoration-skip-ink", keywordInto(.text, "text_decoration_skip_ink") },
    .{ "visibility", keywordInto(.text, "visibility") },
    .{ "color-scheme", field(.text, "color_scheme", colorScheme) },
    .{ "quotes", field(.text, "quotes", quotes) },
    // East Asian text (1.21).
    .{ "text-combine-upright", keywordInto(.text, "text_combine_upright") },
    .{ "ruby-position", keywordInto(.text, "ruby_position") },
    .{ "ruby-align", keywordInto(.text, "ruby_align") },
    .{ "ruby-overhang", keywordInto(.text, "ruby_overhang") },
    .{ "text-emphasis-style", field(.text, "text_emphasis_style", emphasisStyle) },
    .{ "text-emphasis-color", field(.text, "text_emphasis_colour", colourInto(.text, "text_emphasis_colour")) },
    .{ "text-emphasis-position", field(.text, "text_emphasis_position", flagsInto(.text, "text_emphasis_position", css.EmphasisPosition)) },
    // MathML Core's (1.26).
    .{ "math-depth", field(.text, "math_depth", mathDepth) },
    .{ "math-style", keywordInto(.text, "math_style") },
    .{ "math-shift", keywordInto(.text, "math_shift") },
    // CSS Text 4's (1.37).
    .{ "text-spacing-trim", keywordInto(.text, "text_spacing_trim") },
    // CSS Text 3's (1.39).
    .{ "text-justify", keywordInto(.text, "text_justify") },
    // CSS Inline 3's (1.41).
    .{ "text-box-edge", field(.text, "text_box_edge", textBoxEdge) },
    // CSS Text 4's and 5's (1.43).
    .{ "text-autospace", keywordInto(.text, "text_autospace") },
    .{ "text-fit", field(.text, "text_fit", textFit) },
    .{ "-webkit-text-security", keywordInto(.text, "text_security") },
    // Lists.
    .{ "list-style-type", field(.list, "list_style_type", listStyleType) },
    .{ "list-style-position", keywordInto(.list, "list_style_position") },
    .{ "list-style-image", fieldAnd(.list, "list_style_image", .effects, "list_style_image", effects.listStyleImage) },
    // SVG's painting.
    .{ "fill", field(.painting, "fill", paintInto("fill")) },
    .{ "fill-opacity", field(.painting, "fill_opacity", opacityInto(.painting, "fill_opacity")) },
    .{ "fill-rule", keywordInto(.painting, "fill_rule") },
    .{ "stroke", field(.painting, "stroke", paintInto("stroke")) },
    .{ "stroke-width", field(.painting, "stroke_width", lpInto(.painting, "stroke_width")) },
    .{ "stroke-opacity", field(.painting, "stroke_opacity", opacityInto(.painting, "stroke_opacity")) },
    .{ "stroke-linecap", keywordInto(.painting, "stroke_linecap") },
    .{ "stroke-linejoin", keywordInto(.painting, "stroke_linejoin") },
    .{ "stroke-miterlimit", field(.painting, "stroke_miterlimit", numberInto(.painting, "stroke_miterlimit")) },
    .{ "stroke-dasharray", fields(.painting, "dash_count", "stroke_dasharray", dashArray) },
    .{ "stroke-dashoffset", field(.painting, "stroke_dashoffset", lpInto(.painting, "stroke_dashoffset")) },
    .{ "marker-start", field(.painting, "marker_start", urlInto(.painting, "marker_start")) },
    .{ "marker-mid", field(.painting, "marker_mid", urlInto(.painting, "marker_mid")) },
    .{ "marker-end", field(.painting, "marker_end", urlInto(.painting, "marker_end")) },
    .{ "paint-order", fields(.painting, "paint_order", "paint_order_normal", paintOrder) },
    .{ "text-anchor", keywordInto(.painting, "text_anchor") },
    .{ "dominant-baseline", field(.painting, "dominant_baseline", dominantBaseline) },
    .{ "color-interpolation", keywordInto(.painting, "color_interpolation") },
    .{ "color-interpolation-filters", keywordInto(.painting, "color_interpolation_filters") },
    .{ "shape-rendering", keywordInto(.painting, "shape_rendering") },
    .{ "image-rendering", keywordInto(.painting, "image_rendering") },
    .{ "clip-rule", keywordInto(.painting, "clip_rule") },
    // The box.
    .{ "display", field(.box, "display", display) },
    .{ "box-sizing", keywordInto(.box, "box_sizing") },
    .{ "width", field(.box, "width", sizeInto(.box, "width")) },
    .{ "height", field(.box, "height", sizeInto(.box, "height")) },
    .{ "min-width", field(.box, "min_width", sizeInto(.box, "min_width")) },
    .{ "min-height", field(.box, "min_height", sizeInto(.box, "min_height")) },
    .{ "max-width", field(.box, "max_width", sizeInto(.box, "max_width")) },
    .{ "max-height", field(.box, "max_height", sizeInto(.box, "max_height")) },
    .{ "aspect-ratio", field(.box, "aspect_ratio", aspectRatio) },
    .{ "zoom", field(.box, "zoom", zoom) },
    .{ "align-content", fieldAnd(.box, "align_content", .layout, "align_content_overflow", alignContent) },
    .{ "vertical-align", field(.box, "vertical_align", verticalAlign) },
    .{ "overflow-x", keywordInto(.box, "overflow_x") },
    .{ "overflow-y", keywordInto(.box, "overflow_y") },
    .{ "opacity", field(.box, "opacity", opacityInto(.box, "opacity")) },
    .{ "unicode-bidi", keywordInto(.box, "unicode_bidi") },
    .{ "isolation", keywordInto(.box, "isolation") },
    .{ "mix-blend-mode", keywordInto(.box, "mix_blend_mode") },
    .{ "text-decoration-line", field(.box, "text_decoration_line", decorationLine) },
    .{ "text-decoration-style", keywordInto(.box, "text_decoration_style") },
    .{ "text-decoration-color", field(.box, "text_decoration_color", colourInto(.box, "text_decoration_color")) },
    .{ "text-decoration-thickness", field(.box, "text_decoration_thickness", decorationThickness) },
    .{ "text-decoration-inset", field(.box, "text_decoration_inset", decorationInset) },
    .{ "transform", fields(.box, "transform_count", "transforms", transformList) },
    .{ "transform-origin", field(.box, "transform_origin", transformOrigin) },
    .{ "filter", fields(.box, "filter_count", "filters", filter) },
    .{ "clip-path", fieldAnd(.box, "clip_path", .effects, "clip_path", effects.clipPath) },
    .{ "mask-image", fieldsAnd(.box, "mask_image", "mask_image", .effects, "mask_image_count", "mask_images", effects.maskImages) },
    .{ "mask-type", keywordInto(.box, "mask_type") },
    .{ "view-transition-name", field(.box, "view_transition_name", identInto(.box, "view_transition_name")) },
    .{ "view-transition-class", field(.box, "view_transition_class", identInto(.box, "view_transition_class")) },
    // The edges.
    .{ "margin-top", sideHandler(.edges, "margin", 0, .size) },
    .{ "margin-right", sideHandler(.edges, "margin", 1, .size) },
    .{ "margin-bottom", sideHandler(.edges, "margin", 2, .size) },
    .{ "margin-left", sideHandler(.edges, "margin", 3, .size) },
    .{ "padding-top", sideHandler(.edges, "padding", 0, .lp) },
    .{ "padding-right", sideHandler(.edges, "padding", 1, .lp) },
    .{ "padding-bottom", sideHandler(.edges, "padding", 2, .lp) },
    .{ "padding-left", sideHandler(.edges, "padding", 3, .lp) },
    .{ "border-top-width", sideHandler(.edges, "border_width", 0, .width) },
    .{ "border-right-width", sideHandler(.edges, "border_width", 1, .width) },
    .{ "border-bottom-width", sideHandler(.edges, "border_width", 2, .width) },
    .{ "border-left-width", sideHandler(.edges, "border_width", 3, .width) },
    .{ "border-top-style", sideHandler(.edges, "border_style", 0, .style) },
    .{ "border-right-style", sideHandler(.edges, "border_style", 1, .style) },
    .{ "border-bottom-style", sideHandler(.edges, "border_style", 2, .style) },
    .{ "border-left-style", sideHandler(.edges, "border_style", 3, .style) },
    .{ "border-top-color", sideHandler(.edges, "border_color", 0, .colour) },
    .{ "border-right-color", sideHandler(.edges, "border_color", 1, .colour) },
    .{ "border-bottom-color", sideHandler(.edges, "border_color", 2, .colour) },
    .{ "border-left-color", sideHandler(.edges, "border_color", 3, .colour) },
    .{ "border-top-left-radius", sideHandler(.edges, "radius", 0, .radius) },
    .{ "border-top-right-radius", sideHandler(.edges, "radius", 1, .radius) },
    .{ "border-bottom-right-radius", sideHandler(.edges, "radius", 2, .radius) },
    .{ "border-bottom-left-radius", sideHandler(.edges, "radius", 3, .radius) },
    // CSS Borders 4's (1.43).
    .{ "corner-top-left-shape", side(.edges, "corner_shape", 0, cornerShapeInto(0)) },
    .{ "corner-top-right-shape", side(.edges, "corner_shape", 1, cornerShapeInto(1)) },
    .{ "corner-bottom-right-shape", side(.edges, "corner_shape", 2, cornerShapeInto(2)) },
    .{ "corner-bottom-left-shape", side(.edges, "corner_shape", 3, cornerShapeInto(3)) },
    // The position.
    .{ "top", sideHandler(.position, "inset", 0, .size) },
    .{ "right", sideHandler(.position, "inset", 1, .size) },
    .{ "bottom", sideHandler(.position, "inset", 2, .size) },
    .{ "left", sideHandler(.position, "inset", 3, .size) },
    // Anchor positioning (1.42).
    .{ "anchor-name", field(.position, "anchor_name", anchors.anchorName) },
    .{ "position-anchor", field(.position, "position_anchor", anchors.positionAnchor) },
    .{ "anchor-scope", field(.position, "anchor_scope", anchors.anchorScope) },
    .{ "position-area", field(.position, "position_area", anchors.positionArea) },
    .{ "position-visibility", field(.position, "position_visibility", anchors.positionVisibility) },
    .{ "position-try-fallbacks", field(.position, "try_count", anchors.tryFallbacks) },
    .{ "position-try-order", keywordInto(.position, "try_order") },
    // The background.
    .{ "background-color", field(.background, "color", colourInto(.background, "color")) },
    .{ "background-image", fieldsAnd(.background, "image_count", "images", .effects, "background_image_count", "background_images", backgroundImages) },
    .{ "background-position-x", fields(.background, "position_x_count", "positions_x", backgroundPositions(false)) },
    .{ "background-position-y", fields(.background, "position_y_count", "positions_y", backgroundPositions(true)) },
    .{ "background-size", fields(.background, "size_count", "sizes", backgroundSizes) },
    .{ "background-repeat", fields(.background, "repeat_count", "repeats", backgroundRepeats) },
    .{ "background-attachment", fields(.background, "attachment_count", "attachments", keywordList(css.Attachment, "attachment_count", "attachments", .scroll)) },
    .{ "background-origin", fields(.background, "origin_count", "origins", keywordList(css.VisualBox, "origin_count", "origins", .padding_box)) },
    .{ "background-clip", fieldsAnd(.background, "clip_count", "clips", .effects, "background_clip_count", "background_clips", effects.backgroundClips) },
    // SVG's shapes.
    .{ "stop-color", field(.shape, "stop_color", colourInto(.shape, "stop_color")) },
    .{ "stop-opacity", field(.shape, "stop_opacity", opacityInto(.shape, "stop_opacity")) },
    .{ "flood-color", field(.shape, "flood_color", colourInto(.shape, "flood_color")) },
    .{ "flood-opacity", field(.shape, "flood_opacity", opacityInto(.shape, "flood_opacity")) },
    .{ "lighting-color", field(.shape, "lighting_color", colourInto(.shape, "lighting_color")) },
    .{ "alignment-baseline", field(.shape, "alignment_baseline", alignmentBaseline) },
    .{ "baseline-shift", fields(.shape, "baseline_shift", "baseline_shift_value", baselineShift) },
    .{ "vector-effect", keywordInto(.shape, "vector_effect") },
    // SVG 2's geometry properties (1.49).
    .{ "x", field(.shape, "x", lpInto(.shape, "x")) },
    .{ "y", field(.shape, "y", lpInto(.shape, "y")) },
    .{ "cx", field(.shape, "cx", lpInto(.shape, "cx")) },
    .{ "cy", field(.shape, "cy", lpInto(.shape, "cy")) },
    .{ "r", field(.shape, "r", lpInto(.shape, "r")) },
    .{ "rx", fieldAnd(.shape, "rx", .shape, "rx_auto", radiusInto("rx")) },
    .{ "ry", fieldAnd(.shape, "ry", .shape, "ry_auto", radiusInto("ry")) },
    .{ "d", field(.shape, "d", pathDataInto) },
    // What is generated.
    .{ "content", fieldsAnd(.generated, "content", "content_alt", .effects, "content_image_count", "content_images", content) },
    .{ "counter-reset", fields(.generated, "reset_count", "counter_reset", countersInto("reset", 0)) },
    .{ "counter-increment", fields(.generated, "increment_count", "counter_increment", countersInto("increment", 1)) },
    .{ "counter-set", fields(.generated, "set_count", "counter_set", countersInto("set", 0)) },
    // The layout (1.7).
    .{ "position", keywordInto(.layout, "position") },
    .{ "float", keywordInto(.layout, "float") },
    .{ "clear", keywordInto(.layout, "clear") },
    .{ "z-index", fields(.layout, "z_index_auto", "z_index", zIndex) },
    .{ "will-change", field(.layout, "will_change", willChange) },
    .{ "pointer-events", keywordInto(.layout, "pointer_events") },
    .{ "table-layout", keywordInto(.layout, "table_layout") },
    .{ "border-collapse", keywordInto(.layout, "border_collapse") },
    .{ "caption-side", keywordInto(.layout, "caption_side") },
    .{ "empty-cells", keywordInto(.layout, "empty_cells") },
    .{ "border-spacing", field(.layout, "border_spacing", borderSpacing) },
    .{ "flex-direction", keywordInto(.layout, "flex_direction") },
    .{ "flex-wrap", fieldAnd(.layout, "flex_wrap", .layout, "flex_wrap_balance", flexWrap) },
    .{ "flex-line-count", field(.layout, "flex_line_count", flexLineCount) },
    .{ "flex-grow", field(.layout, "flex_grow", flexFactor("flex_grow")) },
    .{ "flex-shrink", field(.layout, "flex_shrink", flexFactor("flex_shrink")) },
    .{ "flex-basis", field(.layout, "flex_basis", flexBasis) },
    .{ "order", field(.layout, "order", flexOrder) },
    .{ "justify-content", field(.layout, "justify_content", alignmentInto("justify_content")) },
    .{ "align-items", field(.layout, "align_items", alignmentInto("align_items")) },
    .{ "align-self", field(.layout, "align_self", alignmentInto("align_self")) },
    .{ "justify-items", field(.layout, "justify_items", alignmentInto("justify_items")) },
    .{ "justify-self", field(.layout, "justify_self", alignmentInto("justify_self")) },
    .{ "row-gap", field(.layout, "row_gap", gapInto("row_gap")) },
    .{ "column-gap", field(.layout, "column_gap", gapInto("column_gap")) },
    .{ "-webkit-box-orient", field(.layout, "webkit_box_orient_vertical", boxOrient) },
    .{ "-webkit-box-direction", field(.layout, "webkit_box_reverse", boxDirection) },
    .{ "-webkit-box-pack", keywordInto(.layout, "webkit_box_pack") },
    .{ "-webkit-box-align", keywordInto(.layout, "webkit_box_align") },
    .{ "-webkit-box-flex", field(.layout, "webkit_box_flex", boxFlex) },
    .{ "-webkit-box-ordinal-group", field(.layout, "webkit_box_ordinal_group", boxOrdinalGroup) },
    // CSS Inline 3's (1.41).
    .{ "text-box-trim", keywordInto(.layout, "text_box_trim") },
    .{ "baseline-source", keywordInto(.layout, "baseline_source") },
    .{ "frame-sizing", keywordInto(.layout, "frame_sizing") },
    .{ "initial-letter", field(.layout, "initial_letter", initialLetter) },
    // CSS Box 4's (1.43).
    .{ "margin-trim", field(.layout, "margin_trim", marginTrim) },
    .{ "text-overflow", fields(.layout, "text_overflow_pair", "text_overflow", textOverflow) },
    .{ "max-lines", fields(.layout, "max_lines", "max_lines_auto", maxLines) },
    .{ "block-ellipsis", field(.layout, "block_ellipsis", blockEllipsis) },
    .{ "continue", field(.layout, "continue", continueInto) },
    .{ "-webkit-line-clamp", field(.layout, "webkit_line_clamp", webkitLineClamp) },
    .{ "overflow-clip-margin", fields(.layout, "overflow_clip_margin_box", "overflow_clip_margin", overflowClipMargin) },
    .{ "scrollbar-width", keywordInto(.layout, "scrollbar_width") },
    .{ "scrollbar-gutter", field(.layout, "scrollbar_gutter", scrollbarGutter) },
    .{ "scrollbar-color", fields(.layout, "scrollbar_color_auto", "scrollbar_track", scrollbarColor) },
    .{ "shape-outside", fieldAnd(.layout, "shape_outside", .effects, "shape_outside_image", shapeOutside) },
    .{ "shape-margin", field(.layout, "shape_margin", lpInto(.layout, "shape_margin")) },
    .{ "shape-image-threshold", field(.layout, "shape_image_threshold", opacityInto(.layout, "shape_image_threshold")) },
    // Pictures and paint (E38).
    .{ "background-blend-mode", fields(.effects, "background_blend_mode_count", "background_blend_modes", keywordListIn(.effects, css.BlendMode, "background_blend_mode_count", "background_blend_modes", .normal)) },
    .{ "box-shadow", fields(.effects, "box_shadow_count", "box_shadows", effects.boxShadows) },
    .{ "text-shadow", fields(.effects, "text_shadow_count", "text_shadows", effects.textShadows) },
    .{ "outline-color", fields(.effects, "outline_color", "outline_color_auto", effects.outlineColor) },
    .{ "outline-style", keywordInto(.effects, "outline_style") },
    .{ "outline-width", field(.effects, "outline_width", effects.outlineWidth) },
    .{ "outline-offset", fields(.effects, "outline_offset", "outline_offset_inset", effects.outlineOffset) },
    .{ "border-image-source", effectsField("border_image", "source", effects.borderImageSource) },
    .{ "border-image-slice", effectsFields("border_image", "slice", "fill", effects.borderImageSlice) },
    .{ "border-image-width", effectsField("border_image", "width", effects.borderImageWidth) },
    .{ "border-image-outset", effectsField("border_image", "outset", effects.borderImageOutset) },
    .{ "border-image-repeat", effectsField("border_image", "repeat", effects.borderImageRepeat) },
    .{ "object-fit", field(.effects, "object_fit", effects.objectFit) },
    .{ "object-position", field(.effects, "object_position", effects.objectPosition) },
    .{ "object-view-box", field(.effects, "object_view_box", effects.objectViewBox) },
    .{ "image-orientation", field(.effects, "image_orientation_none", effects.imageOrientation) },
    .{ "backdrop-filter", fields(.effects, "backdrop_filter_count", "backdrop_filters", effects.backdropFilter) },
    .{ "mask-mode", fields(.effects, "mask_mode_count", "mask_modes", keywordListIn(.effects, css.MaskMode, "mask_mode_count", "mask_modes", .match_source)) },
    .{ "mask-repeat", fields(.effects, "mask_repeat_count", "mask_repeats", effects.maskRepeats) },
    .{ "mask-position", fields(.effects, "mask_position_count", "mask_positions", effects.maskPositions) },
    .{ "mask-clip", fields(.effects, "mask_clip_count", "mask_clips", effects.maskClips) },
    .{ "mask-origin", fields(.effects, "mask_origin_count", "mask_origins", effects.maskOrigins) },
    .{ "mask-size", fields(.effects, "mask_size_count", "mask_sizes", effects.maskSizes) },
    .{ "mask-composite", fields(.effects, "mask_composite_count", "mask_composites", keywordListIn(.effects, css.MaskComposite, "mask_composite_count", "mask_composites", .add)) },
    .{ "translate", field(.effects, "translate", effects.translate) },
    .{ "rotate", field(.effects, "rotate", effects.rotate) },
    .{ "scale", field(.effects, "scale", effects.scale) },
    .{ "transform-box", keywordInto(.effects, "transform_box") },
    .{ "offset-path", field(.effects, "offset_path", effects.offsetPath) },
    .{ "offset-distance", field(.effects, "offset_distance", effects.offsetDistance) },
    .{ "offset-position", field(.effects, "offset_position", effects.offsetPosition) },
    .{ "offset-anchor", field(.effects, "offset_anchor", effects.offsetAnchor) },
    .{ "offset-rotate", fields(.effects, "offset_rotate_auto", "offset_rotate", effects.offsetRotate) },
    .{ "-webkit-text-stroke-width", field(.effects, "text_stroke_width", effects.textStrokeWidth) },
    .{ "-webkit-text-stroke-color", field(.effects, "text_stroke_color", colourInto(.effects, "text_stroke_color")) },
    .{ "-webkit-text-fill-color", field(.effects, "text_fill_color", colourInto(.effects, "text_fill_color")) },
    // Three dimensions (1.20).
    .{ "perspective", field(.effects, "perspective", effects.perspective) },
    .{ "perspective-origin", field(.effects, "perspective_origin", effects.perspectiveOrigin) },
    .{ "transform-style", keywordInto(.effects, "transform_style") },
    .{ "backface-visibility", keywordInto(.effects, "backface_visibility") },
    .{ "clip", field(.effects, "clip", effects.clipRect) },
    .{ "border-shape", field(.effects, "border_shape", effects.borderShape) },
    .{ "-webkit-box-reflect", field(.effects, "box_reflect", effects.boxReflect) },
    // The grid group (1.10).
    .{ "grid-template-columns", field(.grid, "template_columns", grid.templateColumns) },
    .{ "grid-template-rows", field(.grid, "template_rows", grid.templateRows) },
    .{ "grid-template-areas", field(.grid, "template_areas", grid.templateAreas) },
    .{ "grid-auto-columns", fields(.grid, "auto_column_count", "auto_columns", grid.autoColumns) },
    .{ "grid-auto-rows", fields(.grid, "auto_row_count", "auto_rows", grid.autoRows) },
    .{ "grid-auto-flow", fields(.grid, "auto_flow_column", "auto_flow_dense", grid.autoFlow) },
    .{ "grid-row-start", field(.grid, "row_start", grid.lineInto("row_start")) },
    .{ "grid-row-end", field(.grid, "row_end", grid.lineInto("row_end")) },
    .{ "grid-column-start", field(.grid, "column_start", grid.lineInto("column_start")) },
    .{ "grid-column-end", field(.grid, "column_end", grid.lineInto("column_end")) },
    // The UI group (1.11).
    .{ "appearance", keywordInto(.ui, "appearance") },
    .{ "accent-color", fields(.ui, "accent_color_auto", "accent_color", ui.accentColor) },
    .{ "caret-color", fields(.ui, "caret_color_auto", "caret_text", ui.caretColor) },
    .{ "caret-shape", keywordInto(.ui, "caret_shape") },
    .{ "caret-animation", keywordInto(.ui, "caret_animation") },
    .{ "field-sizing", keywordInto(.ui, "field_sizing") },
    .{ "user-select", keywordInto(.ui, "user_select") },
    .{ "interactivity", keywordInto(.ui, "interactivity") },
    .{ "resize", keywordInto(.ui, "resize") },
    .{ "cursor", fields(.ui, "cursor", "cursor_images", ui.cursor) },
    .{ "touch-action", field(.ui, "touch_action", ui.touchAction) },
    .{ "scroll-behavior", keywordInto(.ui, "scroll_behavior") },
    .{ "overscroll-behavior-x", side(.ui, "overscroll_behavior", 0, ui.overscrollInto(0)) },
    .{ "overscroll-behavior-y", side(.ui, "overscroll_behavior", 1, ui.overscrollInto(1)) },
    .{ "scroll-snap-type", fields(.ui, "scroll_snap_type", "scroll_snap_mandatory", ui.snapType) },
    .{ "scroll-snap-align", field(.ui, "scroll_snap_align", ui.snapAlign) },
    .{ "scroll-snap-stop", field(.ui, "scroll_snap_stop_always", ui.snapStop) },
    .{ "overflow-anchor", field(.ui, "overflow_anchor_none", ui.overflowAnchor) },
    .{ "scroll-padding-top", scrollPadding(0) },
    .{ "scroll-padding-right", scrollPadding(1) },
    .{ "scroll-padding-bottom", scrollPadding(2) },
    .{ "scroll-padding-left", scrollPadding(3) },
    .{ "scroll-margin-top", side(.ui, "scroll_margin", 0, ui.marginInto(0)) },
    .{ "scroll-margin-right", side(.ui, "scroll_margin", 1, ui.marginInto(1)) },
    .{ "scroll-margin-bottom", side(.ui, "scroll_margin", 2, ui.marginInto(2)) },
    .{ "scroll-margin-left", side(.ui, "scroll_margin", 3, ui.marginInto(3)) },
    // The containment group (1.15).
    .{ "contain", field(.containment, "contain", containment.contain) },
    .{ "content-visibility", keywordInto(.containment, "content_visibility") },
    .{ "contain-intrinsic-width", field(.containment, "intrinsic_width", containment.intrinsicInto(0)) },
    .{ "contain-intrinsic-height", field(.containment, "intrinsic_height", containment.intrinsicInto(1)) },
    .{ "container-type", fieldAnd(.containment, "container_type", .containment, "container_anchored", anchors.containerType) },
    .{ "container-name", fields(.containment, "container_name_count", "container_names", containment.containerName) },
    .{ "scroll-marker-group", field(.containment, "scroll_marker_group", containment.scrollMarkerGroup) },
    .{ "scroll-target-group", field(.containment, "scroll_target_group_auto", containment.scrollTargetGroup) },
    // The columns group (1.16).
    .{ "column-count", field(.columns, "count", columns_mod.count) },
    .{ "column-width", fields(.columns, "width_auto", "width", columns_mod.width) },
    // Lists in the gaps group since 1.42, their first values the
    // columns group's rule too.
    .{ "column-rule-width", gapsAnd("column", "widths", "rule_width", gaps_mod.listInto(.column, .width)) },
    .{ "column-rule-style", gapsAnd("column", "styles", "rule_style", gaps_mod.listInto(.column, .style)) },
    .{ "column-rule-color", gapsAnd("column", "colours", "rule_color", gaps_mod.listInto(.column, .colour)) },
    .{ "column-span", field(.columns, "span_all", columns_mod.span) },
    .{ "column-fill", keywordInto(.columns, "fill") },
    .{ "break-before", keywordInto(.columns, "break_before") },
    .{ "break-after", keywordInto(.columns, "break_after") },
    .{ "break-inside", keywordInto(.columns, "break_inside") },
    .{ "widows", field(.columns, "widows", columns_mod.linesInto(0)) },
    .{ "orphans", field(.columns, "orphans", columns_mod.linesInto(1)) },
    .{ "box-decoration-break", field(.columns, "decoration_clone", columns_mod.decorationBreak) },
    // Multi-column Layout 2's (1.34).
    .{ "column-height", fields(.columns, "height_auto", "height", columns_mod.height) },
    .{ "column-wrap", keywordInto(.columns, "wrap") },
    // The gaps group (1.42).
    .{ "row-rule-width", gapsField("row", "widths", gaps_mod.listInto(.row, .width)) },
    .{ "row-rule-style", gapsField("row", "styles", gaps_mod.listInto(.row, .style)) },
    .{ "row-rule-color", gapsField("row", "colours", gaps_mod.listInto(.row, .colour)) },
    .{ "column-rule-break", gapsKeyword("column", "rule_break") },
    .{ "row-rule-break", gapsKeyword("row", "rule_break") },
    .{ "column-rule-inset-cap-start", gapsInset("column", "cap", 0) },
    .{ "column-rule-inset-cap-end", gapsInset("column", "cap", 1) },
    .{ "column-rule-inset-junction-start", gapsInset("column", "junction", 0) },
    .{ "column-rule-inset-junction-end", gapsInset("column", "junction", 1) },
    .{ "row-rule-inset-cap-start", gapsInset("row", "cap", 0) },
    .{ "row-rule-inset-cap-end", gapsInset("row", "cap", 1) },
    .{ "row-rule-inset-junction-start", gapsInset("row", "junction", 0) },
    .{ "row-rule-inset-junction-end", gapsInset("row", "junction", 1) },
    .{ "column-rule-visibility-items", gapsKeyword("column", "visibility") },
    .{ "row-rule-visibility-items", gapsKeyword("row", "visibility") },
    .{ "rule-overlap", keywordInto(.gaps, "overlap") },
    // The animations group (1.17).
    .{ "animation-name", fields(.animations, "name_count", "names", animations_mod.names) },
    .{ "animation-duration", fields(.animations, "duration_count", "durations", animations_mod.durations) },
    .{ "animation-timing-function", fields(.animations, "easing_count", "easings", animations_mod.easings) },
    .{ "animation-iteration-count", fields(.animations, "iteration_count", "iterations", animations_mod.iterations) },
    .{ "animation-direction", fields(.animations, "direction_count", "directions", animations_mod.keywordsInto(css.AnimationDirection, "direction_count", "directions")) },
    .{ "animation-play-state", fields(.animations, "play_state_count", "play_states", animations_mod.keywordsInto(css.PlayState, "play_state_count", "play_states")) },
    .{ "animation-delay", fields(.animations, "delay_count", "delays", animations_mod.delays) },
    .{ "animation-fill-mode", fields(.animations, "fill_mode_count", "fill_modes", animations_mod.keywordsInto(css.FillMode, "fill_mode_count", "fill_modes")) },
    .{ "animation-composition", fields(.animations, "composition_count", "compositions", animations_mod.keywordsInto(css.Composition, "composition_count", "compositions")) },
    .{ "animation-timeline", fields(.animations, "timeline_count", "timelines", animations_mod.timelines) },
    .{ "animation-range-start", fields(.animations, "range_start_count", "range_starts", animations_mod.rangeStarts) },
    .{ "animation-range-end", fields(.animations, "range_end_count", "range_ends", animations_mod.rangeEnds) },
    .{ "transition-property", fields(.animations, "transition_none", "transition_properties", animations_mod.transitionProperties) },
    .{ "transition-duration", fields(.animations, "transition_duration_count", "transition_durations", animations_mod.transitionDurations) },
    .{ "transition-timing-function", fields(.animations, "transition_easing_count", "transition_easings", animations_mod.transitionEasings) },
    .{ "transition-delay", fields(.animations, "transition_delay_count", "transition_delays", animations_mod.transitionDelays) },
    .{ "transition-behavior", fields(.animations, "transition_behavior_count", "transition_behaviors", animations_mod.keywordsInto(css.TransitionBehavior, "transition_behavior_count", "transition_behaviors")) },
    .{ "scroll-timeline-name", fields(.animations, "scroll_timeline_name_count", "scroll_timeline_names", animations_mod.scrollTimelineNames) },
    .{ "scroll-timeline-axis", fields(.animations, "scroll_timeline_axis_count", "scroll_timeline_axes", animations_mod.keywordsInto(css.TimelineAxis, "scroll_timeline_axis_count", "scroll_timeline_axes")) },
    .{ "view-timeline-name", fields(.animations, "view_timeline_name_count", "view_timeline_names", animations_mod.viewTimelineNames) },
    .{ "view-timeline-axis", fields(.animations, "view_timeline_axis_count", "view_timeline_axes", animations_mod.keywordsInto(css.TimelineAxis, "view_timeline_axis_count", "view_timeline_axes")) },
    .{ "view-timeline-inset", fields(.animations, "view_timeline_inset_count", "view_timeline_insets", animations_mod.viewInsets) },
    .{ "timeline-scope", fields(.animations, "timeline_scope_all", "timeline_scope", animations_mod.timelineScope) },
};

/// A field of an axis's rules in the gaps group (`column.widths`, 1.42).
fn gapsField(comptime axis: []const u8, comptime name: []const u8, handler: Handler) Slot {
    const offset = @offsetOf(css.Gaps, axis) + @offsetOf(css.GapRules, name);
    return .{ .group = .gaps, .offset = offset, .size = @sizeOf(@FieldType(css.GapRules, name)), .handler = handler };
}

/// A column list, and the columns group's field its first value goes
/// into as well.
fn gapsAnd(comptime axis: []const u8, comptime name: []const u8, comptime columns_name: []const u8, handler: Handler) Slot {
    var slot = gapsField(axis, name, handler);
    slot.also = .{ .group = .columns, .offset = @offsetOf(css.Columns, columns_name), .size = @sizeOf(@FieldType(css.Columns, columns_name)) };
    return slot;
}

/// A keyword into an enum field of an axis's rules.
fn gapsKeyword(comptime axis: []const u8, comptime name: []const u8) Slot {
    return gapsField(axis, name, struct {
        fn f(b: *Builder, s: Source) Error!void {
            const T = @FieldType(css.GapRules, name);
            const word = firstKeyword(s) orelse return;
            if (enumOf(T, word)) |v| @field(@field(b.gaps, axis), name) = v;
        }
    }.f);
}

/// One end's inset, at a cap or a junction, of an axis's rules.
fn gapsInset(comptime axis: []const u8, comptime which: []const u8, comptime end: usize) Slot {
    const offset = @offsetOf(css.Gaps, axis) + @offsetOf(css.GapRules, which) + end * @sizeOf(css.RuleInset);
    const handler = gaps_mod.insetInto(if (std.mem.eql(u8, axis, "column")) .column else .row, if (std.mem.eql(u8, which, "cap")) .cap else .junction, end);
    return .{ .group = .gaps, .offset = offset, .size = @sizeOf(css.RuleInset), .handler = handler };
}

/// A field of a struct in the effects group (`border_image.slice`).
fn effectsField(comptime outer: []const u8, comptime name: []const u8, handler: Handler) Slot {
    return effectsFields(outer, name, name, handler);
}

fn effectsFields(comptime outer: []const u8, comptime first: []const u8, comptime last: []const u8, handler: Handler) Slot {
    const T = @FieldType(css.Effects, outer);
    const base = @offsetOf(css.Effects, outer);
    const start = base + @offsetOf(T, first);
    const end = base + @offsetOf(T, last) + @sizeOf(@FieldType(T, last));
    return .{ .group = .effects, .offset = start, .size = end - start, .handler = handler };
}

/// Each longhand's slot, by its id; null for one with none (a logical
/// property, which the cascade maps onto a physical one).
const slots: [properties.table.len]?Slot = build: {
    @setEvalBranchQuota(200_000);
    var list: [properties.table.len]?Slot = @splat(null);
    for (slot_table) |entry| {
        const i = for (properties.table, 0..) |p, j| {
            if (std.mem.eql(u8, p.name, entry[0])) break j;
        } else @compileError("computed: no property " ++ entry[0]);
        list[i] = entry[1];
    }
    break :build list;
};

pub fn slotOf(property: properties.Id) ?Slot {
    if (property >= slots.len) return null;
    return slots[property];
}

/// A box's display as a block's (CSS Display 3 §2.7): an inline box a
/// block box of the same inside, a box of a table's or ruby's inside a
/// block; `inline-block` is `block`.
pub fn blockify(d: *css.Display) void {
    if (d.box != .normal) return;
    if (d.internal != .none) {
        d.* = .{ .outside = .block, .inside = .flow, .list_item = d.list_item };
        return;
    }
    if (d.outside == .block) return;
    d.outside = .block;
    if (d.inside == .flow_root) d.inside = .flow;
}

/// The fields of the layout and effects groups' inherited properties,
/// which an element takes from its parent though the groups are not
/// inherited: each property's slot, and the field of another group its
/// value goes into as well.
const inherited_spans: []const Span = build: {
    @setEvalBranchQuota(200_000);
    var list: []const Span = &.{};
    for (slot_table) |entry| {
        const inherited = for (properties.table) |p| {
            if (std.mem.eql(u8, p.name, entry[0])) break p.inherited;
        } else unreachable;
        if (!inherited) continue;
        const slot = entry[1];
        if (slot.group == .layout or slot.group == .effects or slot.group == .ui or slot.group == .columns) list = list ++ &[_]Span{.{ .group = slot.group, .offset = slot.offset, .size = slot.size }};
        if (slot.also) |also| {
            if (also.group == .layout or also.group == .effects or also.group == .ui or also.group == .columns) list = list ++ &[_]Span{also};
        }
    }
    break :build list;
};

/// The values a group starts with: CSS's initial values, computed.
pub const initial = struct {
    // Chrome's standard family, its generic family `serif`: named as
    // Chrome names it, so a reader of the families tells it from a
    // page's `serif` - html.library takes another family for it in
    // Japanese, Korean and Chinese, as Chrome does (since 1.35).
    const families = [_]css.Family{.{ .name = "-webkit-standard", .generic = .serif }};
    pub const font = css.Font{ .families = &families, .family_count = 1 };
    pub const text = css.Text{};
    pub const list = css.List{ .list_style_type = .{ .name = "disc" } };
    pub const painting = css.Painting{};
    pub const box = css.Box{};
    /// A border's width is `medium` until `finish` finds no style for
    /// it.
    pub const edges = css.Edges{ .border_width = .{ 3, 3, 3, 3 } };
    pub const position = css.Position{};
    pub const layout = css.Layout{};
    pub const background = css.Background{};
    pub const shape = css.Shape{};
    pub const generated = css.Generated{};
    pub const effects = css.Effects{};
    pub const grid = css.Grid{};
    pub const ui = css.UI{};
    pub const containment = css.Containment{};
    pub const columns = css.Columns{};
    pub const animations = css.Animations{};
    pub const gaps = css.Gaps{};
};

// --- reading a value ----------------------------------------------------------------

pub fn firstKeyword(s: Source) ?[]const u8 {
    for (s.matches) |m| {
        if (m.role == .leaf and m.node.kind == .keyword) return m.node.text;
    }
    return null;
}

pub fn hasKeyword(s: Source, word: []const u8) bool {
    for (s.matches) |m| {
        if (m.role == .leaf and m.node.kind == .keyword and std.ascii.eqlIgnoreCase(m.node.text, word)) return true;
    }
    return false;
}

/// The value of an enum whose tag is the keyword, in lower case with
/// `-` as `_`.
pub fn enumOf(comptime T: type, word: []const u8) ?T {
    var buffer: [40]u8 = undefined;
    if (word.len > buffer.len) return null;
    for (word, 0..) |c, i| buffer[i] = if (c == '-') '_' else std.ascii.toLower(c);
    return std.meta.stringToEnum(T, buffer[0..word.len]);
}

pub fn token(s: Source, m: Match) *const syntax.Value {
    return &s.values.items()[m.start];
}

/// A copy of `text` the style keeps, with a zero after it.
pub fn keep(b: *Builder, text: []const u8) Error![*:0]const u8 {
    if (b.context.kept) |k| return k.strings.intern(k.table, k.lock, b.context.memory, text);
    const copy = b.context.memory.alloc(u8, text.len + 1) orelse return error.OutOfMemory;
    @memcpy(copy[0..text.len], text);
    copy[text.len] = 0;
    return @ptrCast(copy.ptr);
}

pub fn keepSlice(b: *Builder, comptime T: type, items: []const T) Error![*]const T {
    return keepSliceIn(b.context, T, items);
}

/// `keepSlice` in the memory of `context` (1.33).
pub fn keepSliceIn(context: *const Context, comptime T: type, items: []const T) Error![*]const T {
    if (context.kept) |k| return (try k.listOf(T).intern(k.table, k.lock, context.memory, items)).ptr;
    const copy = context.memory.alloc(T, @max(items.len, 1)) orelse return error.OutOfMemory;
    @memcpy(copy[0..items.len], items);
    return copy.ptr;
}

/// A time in seconds: the token's, or a math function's worked out
/// (1.17).
pub fn secondsOf(b: *Builder, s: Source, m: Match) Error!f64 {
    const env = b.environment();
    return canonicalIn(b, s, m, &env);
}

/// A number: the token's, or a math function's worked out.
pub fn numberOf(b: *Builder, s: Source, m: Match) Error!f64 {
    const env = b.environment();
    return numberIn(b, s, m, &env);
}

/// A number of a font property (`font-weight`, `font-size-adjust`,
/// `font-variation-settings`): its font-relative units are the parent's
/// font's, as CSS Values 4 has them in the `font-*` properties, which
/// make the element's own font.
fn fontNumberOf(b: *Builder, s: Source, m: Match) Error!f64 {
    const env = b.parentEnvironment();
    return numberIn(b, s, m, &env);
}

fn numberIn(b: *Builder, s: Source, m: Match, env: *const calc.Environment) Error!f64 {
    if (!m.is_calc) return token(s, m).number;
    var scratch: calc.Tree = .{};
    defer scratch.deinit(b.context.memory);
    const root = calc.simplify(&s.store.tree, m.payload, &scratch, b.context.memory, .{ .environment = env }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.Complex => return 0,
    };
    const n = calc.numeric(&scratch, root) orelse return 0;
    var number = if (std.math.isNan(n.number)) 0 else n.number;
    // An integer to the nearest, a half towards +infinity (CSS Values 4).
    if (m.node.basic == .integer) number = @floor(number + 0.5);
    return std.math.clamp(number, m.node.low, m.node.high);
}

/// A length in pixels: a dimension's, a plain number's (SVG's, or 0), or
/// a math function's. `env` gives what the units that need the element
/// are.
pub fn pixels(b: *Builder, s: Source, m: Match, env: *const calc.Environment) Error!f64 {
    if (m.is_calc) {
        const lp = try calcLength(b, s, m, env);
        return lp.px;
    }
    const t = token(s, m);
    return switch (t.kind) {
        .number => t.number,
        .dimension => blk: {
            const unit = values_module.unitOf(s.values.string(t.value)) orelse break :blk t.number;
            break :blk t.number * (unitPixels(unit, env) orelse 1);
        },
        else => 0,
    };
}

fn unitPixels(unit: Unit, env: *const calc.Environment) ?f64 {
    if (Unit.canonicalFactor(unit)) |factor| return factor;
    return env.px(unit);
}

/// A length-percentage of the element.
pub fn lengthPercentage(b: *Builder, s: Source, m: Match) Error!css.LengthPercentage {
    const env = b.environment();
    return lengthPercentageIn(b, s, m, &env);
}

fn lengthPercentageIn(b: *Builder, s: Source, m: Match, env: *const calc.Environment) Error!css.LengthPercentage {
    if (m.is_calc) return calcLength(b, s, m, env);
    const t = token(s, m);
    if (t.kind == .percentage) return .{ .percent = @floatCast(t.number), .kind = .percentage };
    return .{ .px = @floatCast(try pixels(b, s, m, env)), .kind = .length };
}

/// The first length-percentage leaf of the value.
fn lengthPercentageOf(b: *Builder, s: Source) Error!css.LengthPercentage {
    for (s.matches) |m| {
        if (m.role == .leaf and m.node.kind == .basic) return lengthPercentage(b, s, m);
    }
    return .{};
}

/// A math function's length-percentage: a length, a percentage, their
/// sum, or what neither holds, kept for the layout.
pub fn calcLength(b: *Builder, s: Source, m: Match, env: *const calc.Environment) Error!css.LengthPercentage {
    const memory = b.context.memory;
    var scratch: calc.Tree = .{};
    defer scratch.deinit(memory);
    // Its anchor functions' names kept, and the writing mode they are
    // read by (1.42).
    var keeper = anchors.Keeper{ .b = b, .values = s.values };
    const anchor_keep = calc.AnchorKeep{ .context = &keeper, .keep = anchors.Keeper.keepName, .mode = anchors.modeOf(b.text.writing_mode, b.text.direction) };
    const root = calc.simplify(&s.store.tree, m.payload, &scratch, memory, .{ .environment = env, .hint = .length, .anchor_keep = &anchor_keep }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.Complex => return .{},
    };
    if (linear(&scratch, root)) |sum| {
        var lp = sum;
        // A length alone is clamped to the property's range now.
        if (lp.kind == .length) lp.px = @floatCast(std.math.clamp(@as(f64, lp.px), m.node.low, m.node.high));
        if (lp.kind == .percentage) lp.percent = @floatCast(@max(@as(f64, lp.percent), @min(m.node.low, 0)));
        return lp;
    }
    return keepLength(b, &scratch, root);
}

/// A calculation in `scratch` as a style keeps it: a length, a
/// percentage or their sum as two numbers, else a copy of the expression
/// in the style's memory.
pub fn keepLength(b: *Builder, scratch: *const calc.Tree, root: u32) Error!css.LengthPercentage {
    if (linear(scratch, root)) |sum| return sum;
    const memory = b.context.memory;
    var copy: calc.Tree = .{};
    const top = calc.simplify(scratch, root, &copy, memory, .{ .hint = .length }) catch |err| {
        copy.deinit(memory);
        switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            error.Complex => return .{},
        }
    };
    return .{ .kind = .expression, .expression = @ptrCast(try keepTree(b, &copy, top)) };
}

/// A calculation's tree, made in the style's memory, kept for the
/// layout - the tree given up. Where the cascade keeps values once, the
/// one copy of it (1.14): two groups with the same calculation then
/// compare the same, and an element styled again is answered the style
/// it had.
fn keepTree(b: *Builder, tree: *calc.Tree, root: u32) Error!*const Expression {
    return keepTreeIn(b.context, tree, root);
}

/// `keepTree` in the memory of `context` (1.33).
pub fn keepTreeIn(context: *const Context, tree: *calc.Tree, root: u32) Error!*const Expression {
    const memory = context.memory;
    const depth = calc.depthOf(tree, root);
    if (context.kept) |k| {
        defer tree.deinit(memory);
        const nodes = try k.calc_nodes.intern(k.table, k.lock, memory, tree.nodes.items());
        const kids = try k.calc_kids.intern(k.table, k.lock, memory, tree.kids.items());
        // Only read from now on: the lists' room is the kept copies.
        const e = Expression{
            .tree = .{ .nodes = .{ .room = @constCast(nodes), .len = nodes.len }, .kids = .{ .room = @constCast(kids), .len = kids.len } },
            .root = root,
            .depth = depth,
        };
        return k.expressions.intern(k.table, k.lock, memory, if (k.lock == null) &k.last_expression else null, &e);
    }
    const kept = memory.create(Expression) orelse {
        tree.deinit(memory);
        return error.OutOfMemory;
    };
    kept.* = .{ .tree = tree.*, .root = root, .depth = depth };
    return kept;
}

/// A length, a percentage, or a sum of the two, as two numbers.
fn linear(tree: *const calc.Tree, root: u32) ?css.LengthPercentage {
    const node = tree.node(root);
    var lp = css.LengthPercentage{};
    var px = false;
    var percent = false;
    const kids: []const u32 = if (node.op == .sum) tree.children(root) else &.{root};
    for (kids) |kid| {
        const k = tree.node(kid);
        if (k.op != .value) return null;
        const n: f32 = @floatCast(if (std.math.isNan(k.number)) 0 else k.number);
        switch (k.unit) {
            .px => {
                lp.px += n;
                px = true;
            },
            .percent => {
                lp.percent += n;
                percent = true;
            },
            .none => if (n == 0) {
                px = true;
            } else return null,
            else => return null,
        }
    }
    lp.kind = if (px and percent) .both else if (percent) .percentage else .length;
    return lp;
}

/// The value of `css.Calc` with its percentages of `basis` (CalcValue).
/// How many nodes deep a calculation kept for the layout goes.
pub fn calcDepth(expression: *const css.Calc) u32 {
    const e: *const Expression = @ptrCast(@alignCast(expression));
    return e.depth;
}

pub fn calcValue(expression: *const css.Calc, basis: f64, memory: Memory) f64 {
    const e: *const Expression = @ptrCast(@alignCast(expression));
    const result = calc.resolve(&e.tree, e.root, memory, basis, .length, null) catch return 0;
    return if (std.math.isNan(result)) 0 else result;
}

// --- colours -------------------------------------------------------------------------

/// The colour a leaf is, worked out; `currentcolor` kept as itself (the
/// element's colour, filled in by `finish`), and so a `light-dark()`
/// whose branch for the scheme is `currentcolor` (1.29).
pub fn colourOf(b: *Builder, s: Source, m: Match) Error!css.Colour {
    const t = token(s, m);
    if (t.kind == .ident and std.ascii.eqlIgnoreCase(s.values.string(t.value), "currentcolor")) {
        return .{ .current = true };
    }
    var parsed: ?colour.Parsed = null;
    if (m.node.kind == .basic and m.node.basic == .colour and m.payload < s.store.colours.len) parsed = s.store.colours.items()[m.payload];
    if (parsed) |p| switch (p) {
        .colour => |c| return fromColour(c),
        .later => {},
    };
    return colourLater(b, s, m);
}

/// A colour that needs the element: read again with its colour, scheme
/// and units. One made from `currentcolor` is `via_current`, and `made`
/// its computed value as the cascade keeps it (1.29).
fn colourLater(b: *Builder, s: Source, m: Match) Error!css.Colour {
    const env = b.environment();
    const context = b.colourContext(&env);
    const parsed = try colour.parse(b.context.memory, s.values, m.start, &context) orelse return .{ .legacy = true };
    const ready = switch (parsed) {
        .colour => |c| c,
        .later => return .{ .legacy = true },
    };
    switch (colour.currentIn(s.values, m.start, context.dark)) {
        .none => return fromColour(ready),
        .itself => return .{ .current = true },
        .within => {
            var c = fromColour(ready);
            c.via_current = true;
            c.made = try madeOf(b, s.values, m.start, &context);
            return c;
        },
    }
}

/// The number of the colour made from `currentcolor` at `at` in the
/// cascade's `MadeColours`, kept there now if it is new; 0 without them,
/// for a value too long to write, or once they are as many as they are
/// at most (`MadeColours.most`) (1.29).
fn madeOf(b: *Builder, values: *const syntax.Values, at: u32, context: *const colour.Context) Error!u32 {
    const kept = b.context.kept orelse return 0;
    const memory = b.context.memory;
    // Written on the stack; a long one in the tables' memory, which is
    // given back (the styles' is not before a reset).
    var stack: [256]u8 = undefined;
    var size: usize = stack.len;
    while (size <= 1 << 16) : (size *= 2) {
        const room: []u8 = if (size == stack.len) &stack else (kept.table.alloc(u8, size) orelse return error.OutOfMemory);
        defer if (size != stack.len) kept.table.free(u8, room);
        var out = std.Io.Writer.fixed(room);
        serialize.computedColour(&out, memory, values, at, context) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            error.WriteFailed => continue,
        };
        const text = out.buffered();
        if (kept.made.find(text)) |number| return number;
        if (kept.made.count() >= MadeColours.most) return 0;
        // Chrome works out the colour of a border in `inset`, `outset`,
        // `groove` or `ridge` with #EEEEEE for `currentcolor`, as Blink's
        // `ComputedStyleUtils::BorderSideColor` does.
        var grey = context.*;
        grey.current = colour.fromRgb24(three_d_current, 1);
        const three_d: u32 = if (try colour.parse(memory, values, at, &grey)) |p| switch (p) {
            .colour => |g| colour.toArgb(&g),
            .later => 0xFF000000 | three_d_current,
        } else 0xFF000000 | three_d_current;
        return kept.made.add(kept.table, kept.lock, text, three_d);
    }
    return 0;
}

/// What Chrome takes `currentcolor` for in the colour of a border of
/// `inset`, `outset`, `groove` or `ridge` (outside tables): #EEEEEE.
const three_d_current: u32 = 0xEEEEEE;

/// The bit of `css.Colour.none` for the alpha; the three below it are
/// the components'.
const alpha_none: u8 = 1 << 3;

/// A colour as `css.Colour` holds it: one written as `hsl()` or `hwb()`
/// without a `none`, kept in its own components while it is read, made
/// the sRGB it is.
pub fn fromColour(c: colour.Colour) css.Colour {
    var components = [3]f64{ c.c[0], c.c[1], c.c[2] };
    var space = c.space;
    if (c.legacy and (space == .hsl or space == .hwb)) {
        components = colour.componentsIn(&c, .srgb);
        space = .srgb;
    }
    var none = c.none & 0b111;
    if (c.none & colour.Colour.alpha_none != 0) none |= alpha_none;
    return .{
        .argb = colour.toArgb(&c),
        .c = .{ @floatCast(components[0]), @floatCast(components[1]), @floatCast(components[2]) },
        .alpha = @floatCast(c.alpha),
        .space = std.meta.stringToEnum(css.ColourSpace, @tagName(space)) orelse .srgb,
        .none = none,
        .legacy = c.legacy,
    };
}

pub fn toColour(c: css.Colour) colour.Colour {
    var none = c.none & 0b111;
    if (c.none & alpha_none != 0) none |= colour.Colour.alpha_none;
    return .{
        .c = .{ c.c[0], c.c[1], c.c[2], 0 },
        .alpha = c.alpha,
        .space = std.meta.stringToEnum(colour.Space, @tagName(c.space)) orelse .srgb,
        .none = none,
        .legacy = c.legacy,
    };
}

fn colourInto(comptime group: Group, comptime name: []const u8) Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            @field(@field(b, @tagName(group)), name) = try colourOf(b, s, s.matches[0]);
        }
    }.f;
}

/// `color`: its `currentcolor` is the parent's colour.
fn colourProperty(b: *Builder, s: Source) Error!void {
    const m = s.matches[0];
    const t = token(s, m);
    if (t.kind == .ident and std.ascii.eqlIgnoreCase(s.values.string(t.value), "currentcolor")) {
        // A user agent's `-internal-quirk-inherit`: the body's (r36).
        const from = if (t.flags.quirky) b.context.body else b.context.parent;
        b.text.color = if (from) |p| p.text.color else initial.text.color;
        b.text.color.current = false;
        b.colour_initial = from == null;
        return;
    }
    if (b.context.parent) |p| b.text.color = p.text.color;
    b.text.color.current = false;
    b.colour_initial = false;
    // `light-dark(currentcolor, ...)` is the parent's colour too; the
    // colour is the colour, whatever it was made from (1.29).
    var c = try colourOf(b, s, m);
    resolveCurrent(&c, b.text.color);
    c.current = false;
    c.via_current = false;
    c.made = 0;
    b.text.color = c;
}

// --- handlers ------------------------------------------------------------------------

fn numberInto(comptime group: Group, comptime name: []const u8) Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            for (s.matches) |m| if (m.role == .leaf and m.node.kind == .basic) {
                @field(@field(b, @tagName(group)), name) = @floatCast(try numberOf(b, s, m));
                return;
            };
        }
    }.f;
}

/// An opacity: a number, a percentage as one, clamped from 0 to 1.
fn opacityInto(comptime group: Group, comptime name: []const u8) Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            for (s.matches) |m| if (m.role == .leaf and m.node.kind == .basic) {
                var n = try numberOf(b, s, m);
                if (m.node.basic == .percentage or (!m.is_calc and token(s, m).kind == .percentage)) n /= 100;
                if (m.is_calc and m.node.basic == .percentage) n = try percentOf(b, s, m) / 100;
                @field(@field(b, @tagName(group)), name) = @floatCast(std.math.clamp(n, 0, 1));
                return;
            };
        }
    }.f;
}

/// A percentage math function's value, in percent.
pub fn percentOf(b: *Builder, s: Source, m: Match) Error!f64 {
    const env = b.environment();
    return percentIn(b, s, m, &env);
}

fn percentIn(b: *Builder, s: Source, m: Match, env: *const calc.Environment) Error!f64 {
    var scratch: calc.Tree = .{};
    defer scratch.deinit(b.context.memory);
    const root = calc.simplify(&s.store.tree, m.payload, &scratch, b.context.memory, .{ .environment = env }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.Complex => return 0,
    };
    const n = calc.numeric(&scratch, root) orelse return 0;
    // Clamped to the grammar's range, as a math function is.
    return std.math.clamp(if (std.math.isNan(n.number)) 0 else n.number, m.node.low, m.node.high);
}

fn lpInto(comptime group: Group, comptime name: []const u8) Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            @field(@field(b, @tagName(group)), name) = try lengthPercentageOf(b, s);
        }
    }.f;
}

/// `auto`, `none`, an intrinsic size, or a length-percentage.
fn sizeValue(b: *Builder, s: Source) Error!css.Size {
    var result = css.Size{ .kind = .length_percentage };
    for (s.matches, 0..) |m, i| {
        if (m.role == .function) {
            // fit-content(<length-percentage>)
            result.kind = .fit_content_of;
            if (i + 1 < s.matches.len) result.value = try lengthPercentage(b, s, s.matches[i + 1]);
            return result;
        }
        if (m.role != .leaf) continue;
        if (m.node.kind == .keyword) {
            const word = m.node.text;
            result.kind = if (std.ascii.eqlIgnoreCase(word, "auto"))
                .auto
            else if (std.ascii.eqlIgnoreCase(word, "none"))
                .none
            else if (std.ascii.eqlIgnoreCase(word, "min-content"))
                .min_content
            else if (std.ascii.eqlIgnoreCase(word, "max-content"))
                .max_content
            else if (std.ascii.eqlIgnoreCase(word, "fit-content"))
                .fit_content
            else if (std.ascii.eqlIgnoreCase(word, "content"))
                .content
            else
                .stretch;
            return result;
        }
        result.value = try lengthPercentage(b, s, m);
        return result;
    }
    return result;
}

fn sizeInto(comptime group: Group, comptime name: []const u8) Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            @field(@field(b, @tagName(group)), name) = try sizeValue(b, s);
        }
    }.f;
}

/// A border's width: thin, medium and thick as 1, 3 and 5 pixels, a
/// length snapped as CSS snaps a border's (a whole number of device
/// pixels, at least one when not 0).
pub fn borderWidth(b: *Builder, s: Source) Error!f32 {
    const m = s.matches[0];
    var px: f64 = 0;
    if (m.node.kind == .keyword) {
        px = if (std.ascii.eqlIgnoreCase(m.node.text, "thin")) 1 else if (std.ascii.eqlIgnoreCase(m.node.text, "thick")) 5 else 3;
    } else {
        const env = b.environment();
        px = try pixels(b, s, m, &env);
    }
    // Snapped as it is drawn, zoomed, and kept unzoomed (1.33): Blink's
    // width at a zoom of 0.5 of `medium` is one pixel, two unzoomed.
    if (b.zoom != 1) return @floatCast(snapBorder(px * b.zoom) / b.zoom);
    return @floatCast(snapBorder(px));
}

pub fn snapBorder(px: f64) f64 {
    if (px <= 0) return 0;
    if (px < 1) return 1;
    return @floor(px);
}

/// A corner's shape (1.43): its keyword or `superellipse()` as the
/// latter's parameter - `round` 1, `squircle` 2, `bevel` 0, `scoop` -1,
/// `square` and `infinity` +infinity, `notch` and `-infinity` -infinity.
fn cornerShapeInto(comptime index: usize) Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            for (s.matches) |m| {
                if (m.role != .leaf) continue;
                const k: f32 = if (m.node.kind == .keyword) blk: {
                    const word = m.node.text;
                    const table = [_]struct { []const u8, f32 }{
                        .{ "round", 1 },                    .{ "squircle", 2 },                   .{ "bevel", 0 },
                        .{ "scoop", -1 },                   .{ "square", std.math.inf(f32) },     .{ "notch", -std.math.inf(f32) },
                        .{ "infinity", std.math.inf(f32) }, .{ "-infinity", -std.math.inf(f32) },
                    };
                    for (table) |entry| {
                        if (std.ascii.eqlIgnoreCase(word, entry[0])) break :blk entry[1];
                    }
                    return;
                } else blk: {
                    const n = try numberOf(b, s, m);
                    break :blk if (std.math.isNan(n)) 1 else @floatCast(n);
                };
                b.edges.corner_shape[index] = k;
                return;
            }
        }
    }.f;
}

/// `margin-trim` (1.43): `block` both block ends, else those named.
fn marginTrim(b: *Builder, s: Source) Error!void {
    var v: css.MarginTrim = .{};
    for (s.matches) |m| {
        if (m.role != .leaf or m.node.kind != .keyword) continue;
        const word = m.node.text;
        if (std.ascii.eqlIgnoreCase(word, "block")) {
            v.block_start = true;
            v.block_end = true;
        } else if (std.ascii.eqlIgnoreCase(word, "block-start")) {
            v.block_start = true;
        } else if (std.ascii.eqlIgnoreCase(word, "block-end")) v.block_end = true;
    }
    b.layout.margin_trim = v;
}

fn radius(b: *Builder, s: Source) Error!css.Radius {
    var r = css.Radius{};
    var n: usize = 0;
    for (s.matches) |m| {
        if (m.role != .leaf) continue;
        const lp = try lengthPercentage(b, s, m);
        if (n == 0) r.horizontal = lp;
        r.vertical = lp;
        n += 1;
    }
    return r;
}

fn urlInto(comptime group: Group, comptime name: []const u8) Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            const target = &@field(@field(b, @tagName(group)), name);
            target.* = null;
            for (s.matches) |m| if (m.role == .leaf and m.node.kind == .basic and m.node.basic == .url) {
                target.* = try keep(b, grammar.urlText(s.values, m.start));
                return;
            };
        }
    }.f;
}

/// `none`, or the names given one space apart.
fn identInto(comptime group: Group, comptime name: []const u8) Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            const target = &@field(@field(b, @tagName(group)), name);
            target.* = null;
            var text: [256]u8 = undefined;
            var len: usize = 0;
            for (s.matches) |m| {
                if (m.role != .leaf) continue;
                const word = if (m.node.kind == .keyword) m.node.text else s.values.string(token(s, m).value);
                if (m.node.kind == .keyword and std.ascii.eqlIgnoreCase(word, "none")) return;
                if (len > 0 and len < text.len) {
                    text[len] = ' ';
                    len += 1;
                }
                const n = @min(word.len, text.len - len);
                @memcpy(text[len..][0..n], word[0..n]);
                len += n;
            }
            target.* = try keep(b, text[0..len]);
        }
    }.f;
}

/// Keywords into a set of flags named as they are.
fn flagsInto(comptime group: Group, comptime name: []const u8, comptime T: type) Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            var flags = T{};
            for (s.matches) |m| {
                if (m.role != .leaf or m.node.kind != .keyword) continue;
                var buffer: [40]u8 = undefined;
                const word = m.node.text;
                if (word.len > buffer.len) continue;
                for (word, 0..) |c, i| buffer[i] = if (c == '-') '_' else std.ascii.toLower(c);
                const lower = buffer[0..word.len];
                inline for (@typeInfo(T).@"struct".fields) |flag| {
                    if (flag.type == bool and std.mem.eql(u8, flag.name, flagName(T, lower))) @field(flags, flag.name) = true;
                }
            }
            @field(@field(b, @tagName(group)), name) = flags;
        }
    }.f;
}

/// A keyword's flag where its name is not the keyword's own
/// (`common-ligatures` is `common`).
fn flagName(comptime T: type, word: []const u8) []const u8 {
    if (T == css.Ligatures) {
        const names = [_][2][]const u8{
            .{ "common_ligatures", "common" },               .{ "no_common_ligatures", "no_common" },
            .{ "discretionary_ligatures", "discretionary" }, .{ "no_discretionary_ligatures", "no_discretionary" },
            .{ "historical_ligatures", "historical" },       .{ "no_historical_ligatures", "no_historical" },
        };
        for (names) |pair| if (std.mem.eql(u8, word, pair[0])) return pair[1];
    }
    return word;
}

fn fontFamily(b: *Builder, s: Source) Error!void {
    var list: [64]css.Family = undefined;
    var n: usize = 0;
    for (s.matches) |m| {
        if (m.role != .leaf or n == list.len) continue;
        if (m.node.kind == .keyword) {
            list[n] = .{ .name = try keep(b, m.node.text), .generic = enumOf(css.Generic, m.node.text) orelse .none };
            n += 1;
            continue;
        }
        if (m.node.kind != .basic or m.node.basic != .family_name) continue;
        const t = token(s, m);
        if (t.kind == .string) {
            list[n] = .{ .name = try keep(b, s.values.string(t.value)) };
        } else {
            // Words, one space between.
            var text: [256]u8 = undefined;
            var len: usize = 0;
            var cursor = syntax.Cursor.of(s.values, .{ .start = m.start, .end = m.end });
            while (true) {
                cursor.skipWhitespace();
                if (cursor.done()) break;
                const word = s.values.string(cursor.value().value);
                if (len > 0 and len < text.len) {
                    text[len] = ' ';
                    len += 1;
                }
                const k = @min(word.len, text.len - len);
                @memcpy(text[len..][0..k], word[0..k]);
                len += k;
                cursor.skip();
            }
            list[n] = .{ .name = try keep(b, text[0..len]) };
        }
        n += 1;
    }
    if (n == 0) return;
    b.font.families = try keepSlice(b, css.Family, list[0..n]);
    b.font.family_count = @intCast(n);
    b.fontChanged();
}

/// `xx-small` to `xxx-large`, 1 to 8.
const size_keywords = [_][]const u8{ "xx-small", "x-small", "small", "medium", "large", "x-large", "xx-large", "xxx-large" };

/// The keywords' sizes as Blink keeps them for a `medium` of 9 to 16
/// pixels, a row each: Mozilla's and MacIE's, and in quirks mode the
/// old browsers' for the legacy `<font size>`.
const strict_sizes = [8][8]f64{
    .{ 9, 9, 9, 9, 11, 14, 18, 27 },
    .{ 9, 9, 9, 10, 12, 15, 20, 30 },
    .{ 9, 9, 10, 11, 13, 17, 22, 33 },
    .{ 9, 9, 10, 12, 14, 18, 24, 36 },
    .{ 9, 10, 12, 13, 16, 20, 26, 39 },
    .{ 9, 10, 12, 14, 17, 21, 28, 42 },
    .{ 9, 10, 13, 15, 18, 23, 30, 45 },
    .{ 9, 10, 13, 16, 18, 24, 32, 48 },
};
const quirks_sizes = [8][8]f64{
    .{ 9, 9, 9, 9, 11, 14, 18, 28 },
    .{ 9, 9, 9, 10, 12, 15, 20, 31 },
    .{ 9, 9, 9, 11, 13, 17, 22, 34 },
    .{ 9, 9, 10, 12, 14, 18, 24, 37 },
    .{ 9, 9, 10, 13, 16, 20, 26, 40 },
    .{ 9, 9, 11, 14, 17, 21, 28, 42 },
    .{ 9, 10, 12, 15, 17, 23, 30, 45 },
    .{ 9, 10, 13, 16, 18, 24, 32, 48 },
};
/// Past the tables, in proportion to `medium`, never below 6 pixels.
const size_factors = [8]f64{ 0.60, 0.75, 0.89, 1.0, 1.2, 1.5, 2.0, 3.0 };

/// A family of `monospace` alone, which browsers give a `medium` of its
/// own; `monospace, monospace` is not.
fn isMonospace(font: *const css.Font) bool {
    return font.family_count == 1 and font.families[0].generic == .monospace;
}

/// Whether a size given in `m` is as absolute as the parent's, as Blink
/// has it: a percentage, or a length in a font's units other than
/// `rem`. Any other length is absolute, and so is a calculation,
/// whatever is in it.
fn relativeSize(s: Source, m: Match) bool {
    if (m.is_calc) return false;
    const t = token(s, m);
    if (t.kind == .percentage) return true;
    if (t.kind != .dimension) return false;
    const unit = values_module.unitOf(s.values.string(t.value)) orelse return false;
    const at = @intFromEnum(unit);
    return unit != .rem and at >= @intFromEnum(Unit.em) and at <= @intFromEnum(Unit.rlh);
}

fn fontSize(b: *Builder, s: Source) Error!void {
    const parent_font: ?*const css.Font = if (b.context.parent) |p| p.font else null;
    const parent: f64 = if (parent_font) |f| f.size else b.context.medium;
    const parent_absolute = if (parent_font) |f| f.size_absolute else false;
    const m = s.matches[0];
    var px: f64 = parent;
    var keyword: u8 = 0;
    var absolute = parent_absolute;
    if (m.node.kind == .keyword) {
        const word = m.node.text;
        for (size_keywords, 1..) |name, k| {
            if (std.ascii.eqlIgnoreCase(word, name)) keyword = @intCast(k);
        }
        if (keyword != 0) {
            px = b.keywordSize(keyword);
            absolute = false;
        }
        if (std.ascii.eqlIgnoreCase(word, "larger")) px = parent * 1.2;
        if (std.ascii.eqlIgnoreCase(word, "smaller")) px = parent / 1.2;
        if (std.ascii.eqlIgnoreCase(word, "math")) px = parent * mathScale(b);
    } else {
        const env = b.parentEnvironment();
        const lp = try lengthPercentageIn(b, s, m, &env);
        px = switch (lp.kind) {
            .length => lp.px,
            .percentage, .both => lp.px + lp.percent * parent / 100,
            .expression => calcValue(lp.expression.?, parent, b.context.memory),
        };
        absolute = parent_absolute or !relativeSize(s, m);
    }
    b.font.size = sizeWithin(px);
    b.font.size_keyword = keyword;
    b.font.size_absolute = absolute;
    b.fontChanged();
}

/// A font's size as Blink keeps it: none below 0, none above 10000
/// pixels; none at all for what is not a number - a size of 0 scaled by
/// `font-size: math` past what a float holds (1.26).
fn sizeWithin(px: f64) f32 {
    if (std.math.isNan(px)) return 0;
    return @floatCast(std.math.clamp(px, 0, max_font_size));
}

const max_font_size = 10000;

/// What `font-size: math` scales the parent's size by (CSS Fonts 4's
/// `math`, MathML Core's scale factor; 1.26), as Blink works it out, in
/// single precision: from the parent's `math-depth` A to the element's B,
/// 0.71 a level - but from a depth of 0 or less to 2 or more the
/// parent's first available font's `scriptScriptPercentScaleDown` for
/// two of the levels, from 1 to more its ratio to
/// `scriptPercentScaleDown` for one, and up to 1 from below
/// `scriptPercentScaleDown` for one (`css.FontMetrics`, 0.71 and 0.71
/// squared where the font cannot say) -, and the inverse where B is
/// below A.
fn mathScale(b: *Builder) f32 {
    var low: i32 = if (b.context.parent) |p| p.text.math_depth else 0;
    var high: i32 = b.text.math_depth;
    if (low == high) return 1;
    const invert = high < low;
    if (invert) std.mem.swap(i32, &low, &high);
    const default: f32 = 0.71;
    const factors = scriptFactors(b);
    // A scale of 0 - and one that is not a finite number - is one the
    // font cannot say.
    const script: f32 = if (factors[0] > 0 and std.math.isFinite(factors[0])) factors[0] else default;
    const script_script: f32 = if (factors[1] > 0 and std.math.isFinite(factors[1])) factors[1] else default * default;
    var exponent: i64 = @as(i64, high) - low;
    var scale: f32 = 1;
    if (low <= 0 and high >= 2) {
        scale *= script_script;
        exponent -= 2;
    } else if (low == 1) {
        scale *= script_script / script;
        exponent -= 1;
    } else if (high == 1) {
        scale *= script;
        exponent -= 1;
    }
    scale = @floatCast(scale * std.math.pow(f64, default, @floatFromInt(exponent)));
    // Many levels down past what a float holds: 0; up, the inverse of
    // that, infinite - a size within its limits all the same
    // (`sizeWithin`).
    return if (invert) 1 / scale else scale;
}

/// The parent's first available font's `scriptPercentScaleDown` and
/// `scriptScriptPercentScaleDown` over 100, asked of the font hook for
/// the parent's font at its size - at the root, for the initial font at
/// `medium` -; zero for what it cannot say (1.26).
fn scriptFactors(b: *Builder) [2]f32 {
    const hook = b.context.font_hook orelse return .{ 0, 0 };
    var root_font: css.Font = initial.font;
    root_font.size = @floatCast(b.context.medium);
    const font: *const css.Font = if (b.context.parent) |p| p.font else &root_font;
    var got = css.FontMetrics{ .script = if (b.context.parent != null) b.context.parent_script else b.context.script };
    if (!hook.function(hook, font, font.size, &got)) return .{ 0, 0 };
    return .{ got.script_scale_down, got.script_script_scale_down };
}

/// `math-depth` as MathML Core computes it (1.26): `auto-add`
/// the parent's, one more where the parent's `math-style` is `compact`;
/// `add()` the parent's and the integer; an integer itself. Within
/// -32768 to 32767, as Blink keeps it.
fn mathDepth(b: *Builder, s: Source) Error!void {
    const parent = b.context.parent;
    const inherited: i64 = if (parent) |p| p.text.math_depth else 0;
    const m = firstLeaf(s) orelse return;
    const depth: i64 = if (m.node.kind == .keyword)
        inherited + @intFromBool(if (parent) |p| p.text.math_style == .compact else false)
    else if (s.matches[0].role == .function)
        inherited + try integerOf(b, s, m)
    else
        try integerOf(b, s, m);
    b.text.math_depth = @intCast(std.math.clamp(depth, std.math.minInt(i16), std.math.maxInt(i16)));
}

fn fontWeight(b: *Builder, s: Source) Error!void {
    const parent: f64 = if (b.context.parent) |p| p.font.weight else 400;
    const m = s.matches[0];
    if (m.node.kind == .keyword) {
        const word = m.node.text;
        b.font.weight = if (std.ascii.eqlIgnoreCase(word, "normal"))
            400
        else if (std.ascii.eqlIgnoreCase(word, "bold"))
            700
        else if (std.ascii.eqlIgnoreCase(word, "bolder"))
            @floatCast(bolder(parent))
        else
            @floatCast(lighter(parent));
        return;
    }
    b.font.weight = @floatCast(std.math.clamp(try fontNumberOf(b, s, m), 1, 1000));
}

/// CSS Fonts 4's table of the weights `bolder` and `lighter` make.
fn bolder(w: f64) f64 {
    if (w < 350) return 400;
    if (w < 550) return 700;
    return @max(w, 900);
}

fn lighter(w: f64) f64 {
    if (w < 100) return w;
    if (w < 550) return 100;
    if (w < 750) return 400;
    return 700;
}

fn fontStyle(b: *Builder, s: Source) Error!void {
    const word = firstKeyword(s) orelse return;
    if (std.ascii.eqlIgnoreCase(word, "normal")) {
        b.font.style = .{};
    } else if (std.ascii.eqlIgnoreCase(word, "italic")) {
        b.font.style = .{ .kind = .italic };
    } else {
        var angle: f64 = 14;
        var given = false;
        const env = b.parentEnvironment();
        for (s.matches) |m| if (m.role == .leaf and m.node.kind == .basic) {
            angle = try angleIn(b, s, m, &env);
            given = true;
        };
        b.font.style = if (angle == 0) .{} else .{ .kind = .oblique, .angle = @floatCast(angle), .angle_given = given };
    }
    b.fontChanged();
}

/// `dominant-baseline`, SVG 1.1's words too (E25): `use-script` and
/// `reset-size` as auto, `no-change` the parent's - which the painting
/// group starts as -, the edges as text-top and text-bottom.
fn dominantBaseline(b: *Builder, s: Source) Error!void {
    const word = firstKeyword(s) orelse return;
    if (std.ascii.eqlIgnoreCase(word, "no-change")) return;
    const legacy = [_]struct { []const u8, css.DominantBaseline }{
        .{ "use-script", .auto },           .{ "reset-size", .auto },
        .{ "text-before-edge", .text_top }, .{ "text-after-edge", .text_bottom },
    };
    for (legacy) |entry| if (std.ascii.eqlIgnoreCase(word, entry[0])) {
        b.painting.dominant_baseline = entry[1];
        return;
    };
    if (enumOf(css.DominantBaseline, word)) |v| b.painting.dominant_baseline = v;
}

/// `alignment-baseline`, SVG 1.1's edges too (E25), as text-top and
/// text-bottom.
fn alignmentBaseline(b: *Builder, s: Source) Error!void {
    const word = firstKeyword(s) orelse return;
    const legacy = [_]struct { []const u8, css.AlignmentBaseline }{
        .{ "before-edge", .text_top },   .{ "text-before-edge", .text_top },
        .{ "after-edge", .text_bottom }, .{ "text-after-edge", .text_bottom },
    };
    for (legacy) |entry| if (std.ascii.eqlIgnoreCase(word, entry[0])) {
        b.shape.alignment_baseline = entry[1];
        return;
    };
    if (enumOf(css.AlignmentBaseline, word)) |v| b.shape.alignment_baseline = v;
}

/// `writing-mode`, SVG 1.1's words as Writing Modes 3 §10.1 computes
/// them.
fn writingMode(b: *Builder, s: Source) Error!void {
    const word = firstKeyword(s) orelse return;
    const legacy = [_]struct { []const u8, css.WritingMode }{
        .{ "lr", .horizontal_tb },    .{ "lr-tb", .horizontal_tb }, .{ "rl", .horizontal_tb },
        .{ "rl-tb", .horizontal_tb }, .{ "tb", .vertical_rl },      .{ "tb-rl", .vertical_rl },
    };
    for (legacy) |entry| if (std.ascii.eqlIgnoreCase(word, entry[0])) {
        b.text.writing_mode = entry[1];
        return;
    };
    if (enumOf(css.WritingMode, word)) |v| b.text.writing_mode = v;
}

/// `text-orientation`: its old `sideways-right` is `sideways` (1.21).
fn textOrientation(b: *Builder, s: Source) Error!void {
    const word = firstKeyword(s) orelse return;
    if (std.ascii.eqlIgnoreCase(word, "sideways-right")) {
        b.text.text_orientation = .sideways;
    } else if (enumOf(css.TextOrientation, word)) |v| b.text.text_orientation = v;
}

/// `text-emphasis-style` (CSS Text Decoration 3 §3.1; 1.21): a string
/// as written; a shape alone filled; `filled` or `open` alone the shape
/// of the element's typographic mode - `sesame` where it is vertical
/// (`vertical-rl`, `vertical-lr`), `circle` across and in the sideways
/// modes.
fn emphasisStyle(b: *Builder, s: Source) Error!void {
    var style = css.EmphasisStyle{};
    var fill = false;
    for (s.matches) |m| {
        if (m.role != .leaf) continue;
        if (m.node.kind == .basic and m.node.basic == .string) {
            style = .{ .shape = .string, .string = try keep(b, s.values.string(token(s, m).value)) };
            break;
        }
        if (m.node.kind != .keyword) continue;
        const word = m.node.text;
        if (std.ascii.eqlIgnoreCase(word, "open")) {
            style.open = true;
            fill = true;
        } else if (std.ascii.eqlIgnoreCase(word, "filled")) {
            fill = true;
        } else if (enumOf(css.EmphasisShape, word)) |shape| style.shape = shape;
    }
    if (fill and style.shape == .none) {
        const vertical = b.text.writing_mode == .vertical_rl or b.text.writing_mode == .vertical_lr;
        style.shape = if (vertical) .sesame else .circle;
    }
    b.text.text_emphasis_style = style;
}

/// `transform`: its functions in their order, each `X` and `Y` form as
/// the function of both (E24); the three-dimensional ones (row 16) each
/// `X`, `Y` and `Z` form as the function of three - `rotateX()` a
/// `rotate3d` about `1 0 0`, `translateZ()` a `translate3d` of 0, 0 and
/// its length, `scaleZ()` a `scale3d` of 1, 1 and its factor -, and
/// `perspective(none)` a perspective infinitely far.
fn transformList(b: *Builder, s: Source) Error!void {
    var list: [64]css.Transform = undefined;
    var n: usize = 0;
    var i: usize = 0;
    const env = b.environment();
    while (i < s.matches.len) : (i += 1) {
        const f = s.matches[i];
        if (f.role != .function) continue;
        const inner = s.matches[i + 1 ..][0..f.inner];
        i += f.inner;
        if (n == list.len) continue;
        // The function's leaves, in order: matrix3d()'s sixteen at most;
        // a keyword is perspective()'s none.
        var leaves: [16]Match = undefined;
        var count: usize = 0;
        var none = false;
        for (inner) |m| {
            if (m.role != .leaf) continue;
            if (m.node.kind == .keyword) {
                none = true;
            } else if (m.node.kind == .basic and count < leaves.len) {
                leaves[count] = m;
                count += 1;
            }
        }
        const name = f.node.text;
        var t = css.Transform{ .kind = .matrix };
        if (std.ascii.eqlIgnoreCase(name, "perspective")) {
            t.kind = .perspective;
            t.values[0] = if (none or count == 0) std.math.inf(f32) else @floatCast(@max(0, try pixels(b, s, leaves[0], &env)));
            list[n] = t;
            n += 1;
            continue;
        }
        if (count == 0) continue;
        if (std.ascii.eqlIgnoreCase(name, "matrix")) {
            if (count < 6) continue;
            for (0..6) |k| t.values[k] = @floatCast(try numberOf(b, s, leaves[k]));
        } else if (std.ascii.eqlIgnoreCase(name, "translate")) {
            t.kind = .translate;
            t.x = try lengthPercentage(b, s, leaves[0]);
            if (count > 1) t.y = try lengthPercentage(b, s, leaves[1]);
        } else if (std.ascii.eqlIgnoreCase(name, "translateX")) {
            t.kind = .translate;
            t.x = try lengthPercentage(b, s, leaves[0]);
        } else if (std.ascii.eqlIgnoreCase(name, "translateY")) {
            t.kind = .translate;
            t.y = try lengthPercentage(b, s, leaves[0]);
        } else if (std.ascii.eqlIgnoreCase(name, "scale")) {
            t.kind = .scale;
            t.values[0] = @floatCast(try factorOf(b, s, leaves[0]));
            t.values[1] = if (count > 1) @floatCast(try factorOf(b, s, leaves[1])) else t.values[0];
        } else if (std.ascii.eqlIgnoreCase(name, "scaleX")) {
            t.kind = .scale;
            t.values[0] = @floatCast(try factorOf(b, s, leaves[0]));
            t.values[1] = 1;
        } else if (std.ascii.eqlIgnoreCase(name, "scaleY")) {
            t.kind = .scale;
            t.values[0] = 1;
            t.values[1] = @floatCast(try factorOf(b, s, leaves[0]));
        } else if (std.ascii.eqlIgnoreCase(name, "rotate")) {
            t.kind = .rotate;
            t.values[0] = @floatCast(try angleOf(b, s, leaves[0]));
        } else if (std.ascii.eqlIgnoreCase(name, "skew")) {
            t.kind = .skew;
            t.values[0] = @floatCast(try angleOf(b, s, leaves[0]));
            if (count > 1) t.values[1] = @floatCast(try angleOf(b, s, leaves[1]));
        } else if (std.ascii.eqlIgnoreCase(name, "skewX")) {
            t.kind = .skew;
            t.values[0] = @floatCast(try angleOf(b, s, leaves[0]));
        } else if (std.ascii.eqlIgnoreCase(name, "skewY")) {
            t.kind = .skew;
            t.values[1] = @floatCast(try angleOf(b, s, leaves[0]));
        } else if (std.ascii.eqlIgnoreCase(name, "matrix3d")) {
            if (count < 16) continue;
            t.kind = .matrix3d;
            for (0..16) |k| t.values[k] = @floatCast(try numberOf(b, s, leaves[k]));
        } else if (std.ascii.eqlIgnoreCase(name, "translate3d")) {
            if (count < 3) continue;
            t.kind = .translate3d;
            t.x = try lengthPercentage(b, s, leaves[0]);
            t.y = try lengthPercentage(b, s, leaves[1]);
            t.values[0] = @floatCast(try pixels(b, s, leaves[2], &env));
        } else if (std.ascii.eqlIgnoreCase(name, "translateZ")) {
            t.kind = .translate3d;
            t.values[0] = @floatCast(try pixels(b, s, leaves[0], &env));
        } else if (std.ascii.eqlIgnoreCase(name, "scale3d")) {
            if (count < 3) continue;
            t.kind = .scale3d;
            for (0..3) |k| t.values[k] = @floatCast(try factorOf(b, s, leaves[k]));
        } else if (std.ascii.eqlIgnoreCase(name, "scaleZ")) {
            t.kind = .scale3d;
            t.values[0] = 1;
            t.values[1] = 1;
            t.values[2] = @floatCast(try factorOf(b, s, leaves[0]));
        } else if (std.ascii.eqlIgnoreCase(name, "rotate3d")) {
            if (count < 4) continue;
            t.kind = .rotate3d;
            for (0..3) |k| t.values[k] = @floatCast(try numberOf(b, s, leaves[k]));
            t.values[3] = @floatCast(try angleOf(b, s, leaves[3]));
        } else if (axisOf(name)) |axis| {
            t.kind = .rotate3d;
            t.values[axis] = 1;
            t.values[3] = @floatCast(try angleOf(b, s, leaves[0]));
        } else continue;
        list[n] = t;
        n += 1;
    }
    b.box.transform_count = @intCast(n);
    b.box.transforms = if (n == 0) null else try keepSlice(b, css.Transform, list[0..n]);
}

/// The axis `rotateX()`, `rotateY()` and `rotateZ()` turn about: 0, 1
/// or 2.
fn axisOf(name: []const u8) ?usize {
    const names = [_][]const u8{ "rotateX", "rotateY", "rotateZ" };
    for (names, 0..) |n, axis| if (std.ascii.eqlIgnoreCase(name, n)) return axis;
    return null;
}

// --- the backgrounds ---------------------------------------------------------------

/// The items of a list longhand's value: its matches between the commas
/// at its own level.
pub const Items = struct {
    matches: []const Match,
    at: usize = 0,
    done: bool = false,

    pub fn next(it: *Items) ?[]const Match {
        if (it.done) return null;
        const from = it.at;
        var i = from;
        while (i < it.matches.len) {
            const m = it.matches[i];
            if (m.role == .separator and (m.node.kind == .repeat or m.node.text[0] == ',')) break;
            i += 1 + switch (m.role) {
                .function, .property, .group, .part => m.inner,
                else => 0,
            };
        }
        if (i >= it.matches.len) {
            it.done = true;
            return it.matches[from..];
        }
        it.at = i + 1;
        return it.matches[from..i];
    }
};

/// The most layers a background is given: those after are passed over.
pub const most_layers = 64;

/// `background-image`: each item's address, with the address of the
/// sheet it was written in; none for `none`.
fn backgroundImages(b: *Builder, s: Source) Error!void {
    var list: [most_layers]css.BackgroundImage = undefined;
    var n: usize = 0;
    var items = Items{ .matches = s.matches };
    while (items.next()) |item| {
        if (n == list.len) break;
        var image = css.BackgroundImage{};
        for (item) |m| if (m.role == .leaf and m.node.kind == .basic and m.node.basic == .url) {
            image.url = try keep(b, grammar.urlText(s.values, m.start));
            if (s.address) |a| image.base = try keep(b, a);
            break;
        };
        list[n] = image;
        n += 1;
    }
    b.background.image_count = @intCast(n);
    b.background.images = if (n == 0) null else try keepSlice(b, css.BackgroundImage, list[0..n]);
    try effects.backgroundImages(b, s);
}

/// `background-position-x` or `-y`: each item an offset from the left or
/// the top.
fn backgroundPositions(comptime vertical: bool) Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            var list: [most_layers]css.LengthPercentage = undefined;
            var n: usize = 0;
            var items = Items{ .matches = s.matches };
            while (items.next()) |item| {
                if (n == list.len) break;
                list[n] = try positionOf(b, s, item);
                n += 1;
            }
            const kept: ?[*]const css.LengthPercentage = if (n == 0) null else try keepSlice(b, css.LengthPercentage, list[0..n]);
            if (vertical) {
                b.background.position_y_count = @intCast(n);
                b.background.positions_y = kept;
            } else {
                b.background.position_x_count = @intCast(n);
                b.background.positions_x = kept;
            }
        }
    }.f;
}

/// One side of a background's position: the edge a keyword names and
/// the offset from it, as an offset from the left or the top - `right
/// 10px` is `calc(100% - 10px)`, `center` 50%.
fn positionOf(b: *Builder, s: Source, item: []const Match) Error!css.LengthPercentage {
    var keyword: ?[]const u8 = null;
    var offset: ?css.LengthPercentage = null;
    for (item) |m| {
        if (m.role != .leaf) continue;
        if (m.node == &grammar.initial_item) return .{ .kind = .percentage };
        if (m.node.kind == .keyword) {
            keyword = m.node.text;
        } else offset = try lengthPercentage(b, s, m);
    }
    const word = keyword orelse return offset orelse .{ .kind = .percentage };
    if (std.ascii.eqlIgnoreCase(word, "center")) return .{ .percent = 50, .kind = .percentage };
    const from_edge = offset orelse css.LengthPercentage{ .kind = .percentage };
    if (std.ascii.eqlIgnoreCase(word, "right") or std.ascii.eqlIgnoreCase(word, "bottom")) return fromFarEdge(b, from_edge);
    return from_edge;
}

/// An offset from the right or the bottom as one from the left or the
/// top: 100% less it.
pub fn fromFarEdge(b: *Builder, lp: css.LengthPercentage) Error!css.LengthPercentage {
    switch (lp.kind) {
        .length => return .{ .percent = 100, .px = -lp.px, .kind = if (lp.px == 0) .percentage else .both },
        .percentage => return .{ .percent = 100 - lp.percent, .kind = .percentage },
        .both => return .{ .percent = 100 - lp.percent, .px = -lp.px, .kind = .both },
        .expression => {
            const memory = b.context.memory;
            const e: *const Expression = @ptrCast(@alignCast(lp.expression.?));
            var tree: calc.Tree = .{};
            const top = made: {
                errdefer tree.deinit(memory);
                const copied = calc.simplify(&e.tree, e.root, &tree, memory, .{ .hint = .length }) catch |err| switch (err) {
                    error.OutOfMemory => return error.OutOfMemory,
                    error.Complex => {
                        tree.deinit(memory);
                        return .{};
                    },
                };
                const hundred = try tree.add(memory, .{ .op = .value, .unit = .percent, .number = 100 }, &.{});
                const less = try tree.add(memory, .{ .op = .negate }, &.{copied});
                break :made try tree.add(memory, .{ .op = .sum }, &.{ hundred, less });
            };
            return .{ .kind = .expression, .expression = @ptrCast(try keepTree(b, &tree, top)) };
        },
    }
}

/// `background-size`: `cover`, `contain`, or a width and a height, the
/// height `auto` where only the width is given.
fn backgroundSizes(b: *Builder, s: Source) Error!void {
    // In memory, not on the stack: the caller's 32 KB.
    const list = b.context.memory.create([most_layers]css.BackgroundSize) orelse return error.OutOfMemory;
    defer b.context.memory.destroy([most_layers]css.BackgroundSize, list);
    const n = try sizesOf(b, s, list);
    b.background.size_count = @intCast(n);
    b.background.sizes = if (n == 0) null else try keepSlice(b, css.BackgroundSize, list[0..n]);
}

/// `<bg-size>#`'s items (`background-size`, `mask-size`).
pub fn sizesOf(b: *Builder, s: Source, list: *[most_layers]css.BackgroundSize) Error!usize {
    var n: usize = 0;
    var items = Items{ .matches = s.matches };
    while (items.next()) |item| {
        if (n == list.len) break;
        var size = css.BackgroundSize{};
        var sides: [2]css.Size = .{ .{}, .{} };
        var k: usize = 0;
        for (item) |m| {
            if (m.role != .leaf or k == 2) continue;
            if (m.node.kind == .keyword) {
                if (std.ascii.eqlIgnoreCase(m.node.text, "cover")) {
                    size.kind = .cover;
                } else if (std.ascii.eqlIgnoreCase(m.node.text, "contain")) {
                    size.kind = .contain;
                } else if (m.node != &grammar.initial_item) k += 1;
                continue;
            }
            sides[k] = .{ .kind = .length_percentage, .value = try lengthPercentage(b, s, m) };
            k += 1;
        }
        size.width = sides[0];
        size.height = sides[1];
        list[n] = size;
        n += 1;
    }
    return n;
}

/// `background-repeat`: across and down, one word for both.
fn backgroundRepeats(b: *Builder, s: Source) Error!void {
    var list: [most_layers]css.BackgroundRepeat = undefined;
    const n = repeatsOf(s, &list);
    b.background.repeat_count = @intCast(n);
    b.background.repeats = if (n == 0) null else try keepSlice(b, css.BackgroundRepeat, list[0..n]);
}

/// `<repeat-style>#`'s items (`background-repeat`, `mask-repeat`).
pub fn repeatsOf(s: Source, list: *[most_layers]css.BackgroundRepeat) usize {
    var n: usize = 0;
    var items = Items{ .matches = s.matches };
    while (items.next()) |item| {
        if (n == list.len) break;
        var words: [2]css.Repeat = .{ .repeat, .repeat };
        var k: usize = 0;
        var repeat = css.BackgroundRepeat{};
        for (item) |m| {
            if (m.role != .leaf or m.node.kind != .keyword or k == 2) continue;
            const word = m.node.text;
            if (std.ascii.eqlIgnoreCase(word, "repeat-x")) {
                repeat = .{ .x = .repeat, .y = .no_repeat };
            } else if (std.ascii.eqlIgnoreCase(word, "repeat-y")) {
                repeat = .{ .x = .no_repeat, .y = .repeat };
            } else if (enumOf(css.Repeat, word)) |r| {
                words[k] = r;
                k += 1;
            }
        }
        if (k == 1) repeat = .{ .x = words[0], .y = words[0] };
        if (k == 2) repeat = .{ .x = words[0], .y = words[1] };
        list[n] = repeat;
        n += 1;
    }
    return n;
}

/// A list of keywords, each an enum's value; `first` - the initial
/// value - for an item a shorthand gave none.
fn keywordList(comptime T: type, comptime count_name: []const u8, comptime list_name: []const u8, comptime first: T) Handler {
    return keywordListIn(.background, T, count_name, list_name, first);
}

/// A list of keywords into a group's list.
pub fn keywordListIn(comptime group: Group, comptime T: type, comptime count_name: []const u8, comptime list_name: []const u8, comptime first: T) Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            var list: [most_layers]T = undefined;
            var n: usize = 0;
            var items = Items{ .matches = s.matches };
            while (items.next()) |item| {
                if (n == list.len) break;
                var v: T = first;
                for (item) |m| if (m.role == .leaf and m.node.kind == .keyword) {
                    if (enumOf(T, m.node.text)) |e| v = e;
                };
                list[n] = v;
                n += 1;
            }
            @field(@field(b, @tagName(group)), count_name) = @intCast(n);
            @field(@field(b, @tagName(group)), list_name) = if (n == 0) null else try keepSlice(b, T, list[0..n]);
        }
    }.f;
}

/// A scale's factor: a number, or a percentage as one.
pub fn factorOf(b: *Builder, s: Source, m: Match) Error!f64 {
    if (m.node.basic == .percentage) {
        if (m.is_calc) return try percentOf(b, s, m) / 100;
        return token(s, m).number / 100;
    }
    return numberOf(b, s, m);
}

/// An angle in degrees.
pub fn angleOf(b: *Builder, s: Source, m: Match) Error!f64 {
    const env = b.environment();
    return angleIn(b, s, m, &env);
}

fn angleIn(b: *Builder, s: Source, m: Match, env: *const calc.Environment) Error!f64 {
    if (m.is_calc) {
        var scratch: calc.Tree = .{};
        defer scratch.deinit(b.context.memory);
        const root = calc.simplify(&s.store.tree, m.payload, &scratch, b.context.memory, .{ .environment = env }) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            error.Complex => return 0,
        };
        const n = calc.numeric(&scratch, root) orelse return 0;
        return std.math.clamp(if (std.math.isNan(n.number)) 0 else n.number, m.node.low, m.node.high);
    }
    const t = token(s, m);
    if (t.kind == .number) return t.number;
    return colour.degrees(t.number, s.values.string(t.value)) orelse t.number;
}

const font_widths = [_]struct { []const u8, f32 }{
    .{ "ultra-condensed", 50 }, .{ "extra-condensed", 62.5 }, .{ "condensed", 75 }, .{ "semi-condensed", 87.5 },
    .{ "normal", 100 },         .{ "semi-expanded", 112.5 },  .{ "expanded", 125 }, .{ "extra-expanded", 150 },
    .{ "ultra-expanded", 200 },
};

fn fontWidth(b: *Builder, s: Source) Error!void {
    const m = s.matches[0];
    if (m.node.kind == .keyword) {
        for (font_widths) |entry| if (std.ascii.eqlIgnoreCase(m.node.text, entry[0])) {
            b.font.width = entry[1];
        };
        // SVG 1.1's (E25): the keyword's width next to the parent's -
        // which the font group starts as -, the narrowest and the widest
        // at the ends.
        const parent = b.font.width;
        if (std.ascii.eqlIgnoreCase(m.node.text, "narrower")) {
            b.font.width = font_widths[0][1];
            for (font_widths) |entry| if (entry[1] < parent) {
                b.font.width = entry[1];
            };
        } else if (std.ascii.eqlIgnoreCase(m.node.text, "wider")) {
            b.font.width = font_widths[font_widths.len - 1][1];
            for (font_widths) |entry| if (entry[1] > parent) {
                b.font.width = entry[1];
                break;
            };
        }
        return;
    }
    const env = b.parentEnvironment();
    b.font.width = @floatCast(if (m.is_calc) try percentIn(b, s, m, &env) else token(s, m).number);
}

fn lineHeightHandler(b: *Builder, s: Source) Error!void {
    const m = s.matches[0];
    if (m.node.kind == .keyword) {
        b.font.line_height = .{};
        return;
    }
    if (m.node.basic == .number) {
        b.font.line_height = .{ .kind = .number, .value = @floatCast(try numberOf(b, s, m)) };
        return;
    }
    // `lh` of the parent's line height (CSS Values 4's 6.1.1), as
    // Chrome 159 has it: 2lh under one of 20px is 40px (1.33).
    var env = b.environment();
    env.lh = if (b.context.parent) |p| lineHeightOf(p.font) else b.context.medium * 1.2;
    // Of the parent's font where its line height is `normal` (1.36).
    env.lh_normal = if (b.context.parent) |p| p.font.line_height.kind == .normal else false;
    env.lh_font = Builder.parent_font;
    const lp = try lengthPercentageIn(b, s, m, &env);
    const px: f64 = switch (lp.kind) {
        .length => lp.px,
        .percentage, .both => lp.px + lp.percent * b.font.size / 100,
        .expression => calcValue(lp.expression.?, b.font.size, b.context.memory),
    };
    b.font.line_height = .{ .kind = .length, .value = @floatCast(@max(px, 0)) };
}

fn fontSizeAdjust(b: *Builder, s: Source) Error!void {
    var adjust = css.FontSizeAdjust{ .kind = .number };
    for (s.matches) |m| {
        if (m.role != .leaf) continue;
        if (m.node.kind == .keyword) {
            if (std.ascii.eqlIgnoreCase(m.node.text, "none")) {
                b.font.size_adjust = .{};
                return;
            }
            if (std.ascii.eqlIgnoreCase(m.node.text, "from-font")) {
                adjust.kind = .from_font;
            } else if (enumOf(css.FontMetric, m.node.text)) |metric| adjust.metric = metric;
            continue;
        }
        adjust.value = @floatCast(try fontNumberOf(b, s, m));
    }
    b.font.size_adjust = adjust;
}

/// `font-variation-settings`: each axis once, the last setting of it
/// kept, in the order of their tags (CSS Fonts 4's computed value).
fn fontVariationSettings(b: *Builder, s: Source) Error!void {
    var list: [64]css.AxisSetting = undefined;
    var n: usize = 0;
    var pending: ?[4]u8 = null;
    for (s.matches) |m| {
        if (m.role != .leaf or m.node.kind != .basic) continue;
        if (m.node.basic == .opentype_tag) {
            const text = s.values.string(token(s, m).value);
            pending = text[0..4].*;
        } else if (pending) |tag| {
            const value: f32 = @floatCast(try fontNumberOf(b, s, m));
            pending = null;
            for (list[0..n]) |*setting| {
                if (std.mem.eql(u8, &setting.tag, &tag)) {
                    setting.value = value;
                    break;
                }
            } else if (n < list.len) {
                list[n] = .{ .tag = tag, .value = value };
                n += 1;
            }
        }
    }
    b.context.memory.sort(css.AxisSetting, list[0..n], {}, struct {
        fn less(_: void, one: css.AxisSetting, two: css.AxisSetting) bool {
            return std.mem.order(u8, &one.tag, &two.tag) == .lt;
        }
    }.less);
    b.font.variation_count = @intCast(n);
    b.font.variations = if (n == 0) null else try keepSlice(b, css.AxisSetting, list[0..n]);
}

/// `font-feature-settings` (1.12): each feature once, the last setting
/// of it kept, in the order of their tags; the alternates' features are
/// put to it once the element's values are all known (`settleFeatures`).
fn fontFeatureSettings(b: *Builder, s: Source) Error!void {
    var list: [fontrules.max_features]css.FeatureSetting = undefined;
    const numbers = FontNumbers{ .b = b, .s = s };
    const n = if (hasKeyword(s, "normal")) 0 else try fontrules.featureSettings(s.values, s.matches, numbers, &list);
    b.font.feature_count = @intCast(n);
    b.font.features = if (n == 0) null else try keepSlice(b, css.FeatureSetting, list[0..n]);
}

/// A feature's number: a math function worked out as a font property's.
const FontNumbers = struct {
    b: *Builder,
    s: Source,

    pub fn number(numbers: FontNumbers, m: Match) Error!f64 {
        return fontNumberOf(numbers.b, numbers.s, m);
    }
};

/// The features `font-variant-alternates` asks for put after
/// `font-feature-settings`', which keep theirs, for the element's
/// families, through the sheets' `@font-feature-values` (CSS Fonts 4
/// §7.2); the list as it was where it has none and asks none.
fn settleFeatures(b: *Builder) Error!void {
    const f = &b.font;
    const old: []const css.FeatureSetting = if (f.features) |list| list[0..f.feature_count] else &.{};
    var any = false;
    for (old) |feature| any = any or feature.alternate;
    if (f.variant_alternates == null and !any) return;
    var list: [fontrules.max_features]css.FeatureSetting = undefined;
    var n: usize = 0;
    for (old) |feature| {
        if (feature.alternate) continue;
        list[n] = feature;
        n += 1;
    }
    if (f.variant_alternates) |written| {
        const families = f.families[0..f.family_count];
        n = try fontrules.alternates(b.context.fonts, b.context.memory, families, std.mem.span(written), &list, n);
    }
    fontrules.sortFeatures(list[0..n]);
    f.feature_count = @intCast(n);
    f.features = if (n == 0) null else try keepSlice(b, css.FeatureSetting, list[0..n]);
}

/// `font-language-override` (1.12): the tag as written, the spaces at
/// its end left out.
fn fontLanguageOverride(b: *Builder, s: Source) Error!void {
    b.font.language_override = null;
    for (s.matches) |m| {
        if (m.role != .leaf or m.node.kind != .basic) continue;
        const tag = std.mem.trimEnd(u8, s.values.string(token(s, m).value), " ");
        b.font.language_override = try keep(b, tag);
    }
}

/// `font-palette` (1.12): a keyword, or the `@font-palette-values` its
/// name names - its families, base and colours copied into the style.
fn fontPalette(b: *Builder, s: Source) Error!void {
    var palette = css.FontPalette{};
    for (s.matches) |m| {
        if (m.role != .leaf) continue;
        if (m.node.kind == .keyword) {
            palette.kind = enumOf(css.FontPaletteKind, m.node.text) orelse .normal;
            continue;
        }
        const name = s.values.string(token(s, m).value);
        palette.kind = .custom;
        palette.name = try keep(b, name);
        const rules = b.context.fonts orelse continue;
        const rule = rules.paletteNamed(name) orelse continue;
        palette.base_kind = rule.base_kind;
        palette.base = rule.base;
        var families: [16][*:0]const u8 = undefined;
        const count = @min(rule.families.len, families.len);
        for (rule.families[0..count], 0..) |family, i| families[i] = try keep(b, std.mem.span(family));
        palette.family_count = @intCast(count);
        palette.families = if (count == 0) null else try keepSlice(b, [*:0]const u8, families[0..count]);
        palette.colour_count = @intCast(rule.colours.len);
        palette.colours = if (rule.colours.len == 0) null else try keepSlice(b, css.PaletteColour, rule.colours);
    }
    b.font.palette = palette;
}

/// `font-variant-alternates` as written, its words in lower case.
fn fontVariantAlternates(b: *Builder, s: Source) Error!void {
    if (hasKeyword(s, "normal")) {
        b.font.variant_alternates = null;
        return;
    }
    const first = s.matches[0];
    const last = s.matches[s.matches.len - 1];
    const text = s.values.text[s.values.items()[first.start].from..s.values.items()[last.end - 1].to];
    b.font.variant_alternates = try keep(b, text);
}

fn textTransform(b: *Builder, s: Source) Error!void {
    var t = css.TextTransform{};
    for (s.matches) |m| {
        if (m.role != .leaf or m.node.kind != .keyword) continue;
        if (std.ascii.eqlIgnoreCase(m.node.text, "full-width")) {
            t.full_width = true;
        } else if (std.ascii.eqlIgnoreCase(m.node.text, "full-size-kana")) {
            t.full_size_kana = true;
        } else if (enumOf(css.TextTransformKind, m.node.text)) |kind| t.kind = kind;
    }
    b.text.text_transform = t;
}

fn textIndent(b: *Builder, s: Source) Error!void {
    var indent = css.TextIndent{};
    for (s.matches) |m| {
        if (m.role != .leaf) continue;
        if (m.node.kind == .keyword) {
            if (std.ascii.eqlIgnoreCase(m.node.text, "hanging")) indent.hanging = true;
            if (std.ascii.eqlIgnoreCase(m.node.text, "each-line")) indent.each_line = true;
            continue;
        }
        indent.value = try lengthPercentage(b, s, m);
    }
    b.text.text_indent = indent;
}

fn letterSpacing(b: *Builder, s: Source) Error!void {
    if (hasKeyword(s, "normal")) {
        b.text.letter_spacing = .{};
        return;
    }
    b.text.letter_spacing = .{ .normal = false, .value = try lengthPercentageOf(b, s) };
}

fn wordSpacing(b: *Builder, s: Source) Error!void {
    b.text.word_spacing = if (hasKeyword(s, "normal")) .{} else try lengthPercentageOf(b, s);
}

fn tabSize(b: *Builder, s: Source) Error!void {
    const m = s.matches[0];
    if (m.node.basic == .number) {
        b.text.tab_size = .{ .value = @floatCast(try numberOf(b, s, m)) };
    } else {
        const env = b.environment();
        b.text.tab_size = .{ .is_length = true, .value = @floatCast(try pixels(b, s, m, &env)) };
    }
}

fn hyphenateCharacter(b: *Builder, s: Source) Error!void {
    const m = s.matches[0];
    b.text.hyphenate_character = if (m.node.kind == .keyword) null else try keep(b, s.values.string(token(s, m).value));
}

/// The three numbers, 0 for `auto`; a third left out the second, a
/// second left out `auto` (1.24).
fn hyphenateLimitChars(b: *Builder, s: Source) Error!void {
    var limits: [3]u16 = .{ 0, 0, 0 };
    var n: usize = 0;
    for (s.matches) |m| {
        if (m.role != .leaf) continue;
        if (n == limits.len) break;
        limits[n] = if (m.node.kind == .keyword) 0 else @intCast(std.math.clamp(try integerOf(b, s, m), 1, std.math.maxInt(u16)));
        n += 1;
    }
    if (n == 2) limits[2] = limits[1];
    b.text.hyphenate_limit_chars = .{ .word = limits[0], .before = limits[1], .after = limits[2] };
}

fn underlineOffset(b: *Builder, s: Source) Error!void {
    b.text.text_underline_offset = if (hasKeyword(s, "auto")) .{} else .{ .auto = false, .value = try lengthPercentageOf(b, s) };
}

/// The schemes named, in their order: the keywords as CSS writes them,
/// other names as written.
fn colorScheme(b: *Builder, s: Source) Error!void {
    var scheme = css.ColorScheme{};
    var names: [256]u8 = undefined;
    var n: usize = 0;
    for (s.matches) |m| {
        if (m.role != .leaf) continue;
        const word = if (m.node.kind == .keyword) m.node.text else s.values.string(token(s, m).value);
        if (m.node.kind == .keyword) {
            if (std.ascii.eqlIgnoreCase(word, "normal")) continue;
            if (std.ascii.eqlIgnoreCase(word, "only")) {
                scheme.only = true;
                continue;
            }
            if (std.ascii.eqlIgnoreCase(word, "light")) scheme.light = true;
            if (std.ascii.eqlIgnoreCase(word, "dark")) scheme.dark = true;
        }
        if (n + word.len + 1 > names.len) continue;
        if (n > 0) {
            names[n] = ' ';
            n += 1;
        }
        @memcpy(names[n..][0..word.len], word);
        n += word.len;
    }
    if (n > 0) scheme.names = try keep(b, names[0..n]);
    b.text.color_scheme = scheme;
}

fn quotes(b: *Builder, s: Source) Error!void {
    if (firstKeyword(s)) |word| {
        if (std.ascii.eqlIgnoreCase(word, "none")) {
            b.text.quotes = .{ .kind = .none };
            return;
        }
        b.text.quotes = .{ .kind = if (std.ascii.eqlIgnoreCase(word, "match-parent")) .match_parent else .auto };
        return;
    }
    var list: [32][*:0]const u8 = undefined;
    var n: usize = 0;
    for (s.matches) |m| {
        if (m.role != .leaf or n == list.len) continue;
        list[n] = try keep(b, s.values.string(token(s, m).value));
        n += 1;
    }
    b.text.quotes = .{ .kind = .list, .count = @intCast(n), .strings = try keepSlice(b, [*:0]const u8, list[0..n]) };
}

fn listStyleType(b: *Builder, s: Source) Error!void {
    const m = s.matches[0];
    if (m.node.kind == .keyword and std.ascii.eqlIgnoreCase(m.node.text, "none")) {
        b.list.list_style_type = .{ .kind = .none, .name = "none" };
        return;
    }
    if (m.role == .function) {
        b.list.list_style_type = .{ .name = try symbolsName(b, s, s.matches[0 .. m.inner + 1]) };
        return;
    }
    const t = token(s, m);
    if (t.kind == .string) {
        b.list.list_style_type = .{ .kind = .string, .name = try keep(b, s.values.string(t.value)) };
        return;
    }
    const name = if (m.node.kind == .keyword) m.node.text else s.values.string(t.value);
    b.list.list_style_type = .{ .name = try counterStyleName(b, name) };
}

/// A `symbols()` function kept as a counter style's name, written as
/// Chrome 159 serializes it - `symbols(cyclic "*")`, its type where it
/// names one -, which css.library's `CounterStyle` reads again (since
/// 1.41). `matches` are the function's and those inside it.
fn symbolsName(b: *Builder, s: Source, matches: []const Match) Error![*:0]const u8 {
    var room: [512]u8 = undefined;
    var w = std.Io.Writer.fixed(&room);
    w.writeAll("symbols(") catch {};
    var first = true;
    for (matches[1..]) |m| {
        if (m.role != .leaf) continue;
        // The default, `symbolic`, left out as Chrome 159 writes it.
        if (m.node.kind == .keyword and std.ascii.eqlIgnoreCase(m.node.text, "symbolic")) continue;
        if (!first) w.writeByte(' ') catch {};
        first = false;
        if (m.node.kind == .keyword) {
            for (m.node.text) |c| w.writeByte(std.ascii.toLower(c)) catch {};
            continue;
        }
        w.writeByte('"') catch {};
        for (s.values.string(token(s, m).value)) |c| {
            if (c == '"' or c == '\\') w.writeByte('\\') catch {};
            w.writeByte(c) catch {};
        }
        w.writeByte('"') catch {};
    }
    w.writeByte(')') catch {};
    return keep(b, w.buffered());
}

/// A counter style's name kept: the predefined styles' names are matched
/// in any case and kept in lower case, any other is the author's own and
/// kept as written (CSS Counter Styles 3).
fn counterStyleName(b: *Builder, name: []const u8) Error![*:0]const u8 {
    if (std.ascii.eqlIgnoreCase(name, "none")) return "none";
    return keep(b, counter_styles.canonical(name));
}

/// fill and stroke: none, a colour, a url (with what to paint when it
/// names nothing), or the context's paint.
fn paintInto(comptime name: []const u8) Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            var paint = css.Paint{};
            for (s.matches) |m| {
                if (m.role != .leaf) continue;
                if (m.node.kind == .keyword) {
                    const word = m.node.text;
                    if (std.ascii.eqlIgnoreCase(word, "context-fill")) paint.kind = .context_fill;
                    if (std.ascii.eqlIgnoreCase(word, "context-stroke")) paint.kind = .context_stroke;
                    if (std.ascii.eqlIgnoreCase(word, "none") and paint.kind == .url) paint.fallback = .none;
                    continue;
                }
                if (m.node.basic == .url) {
                    paint.kind = .url;
                    paint.url = try keep(b, grammar.urlText(s.values, m.start));
                } else if (m.node.basic == .colour) {
                    paint.colour = try colourOf(b, s, m);
                    if (paint.kind == .url) paint.fallback = .colour else paint.kind = .colour;
                }
            }
            @field(b.painting, name) = paint;
        }
    }.f;
}

fn dashArray(b: *Builder, s: Source) Error!void {
    var list: [64]css.LengthPercentage = undefined;
    var n: usize = 0;
    for (s.matches) |m| {
        if (m.role != .leaf or m.node.kind != .basic or n == list.len) continue;
        list[n] = try lengthPercentage(b, s, m);
        n += 1;
    }
    b.painting.dash_count = @intCast(n);
    b.painting.stroke_dasharray = if (n == 0) null else try keepSlice(b, css.LengthPercentage, list[0..n]);
}

fn paintOrder(b: *Builder, s: Source) Error!void {
    var order: [3]css.PaintOrderPart = .{ .fill, .stroke, .markers };
    var n: usize = 0;
    for (s.matches) |m| {
        if (m.role != .leaf or m.node.kind != .keyword or n == 3) continue;
        const part = enumOf(css.PaintOrderPart, m.node.text) orelse continue;
        order[n] = part;
        n += 1;
    }
    const written = n;
    // The rest in their own order.
    for ([_]css.PaintOrderPart{ .fill, .stroke, .markers }) |part| {
        if (n == 3) break;
        if (std.mem.indexOfScalar(css.PaintOrderPart, order[0..n], part) == null) {
            order[n] = part;
            n += 1;
        }
    }
    b.painting.paint_order = order;
    b.painting.paint_order_normal = written == 0;
}

fn display(b: *Builder, s: Source) Error!void {
    var d = css.Display{};
    var outside: ?css.DisplayOutside = null;
    var inside: ?css.DisplayInside = null;
    for (s.matches) |m| {
        if (m.role != .leaf or m.node.kind != .keyword) continue;
        const word = m.node.text;
        if (std.ascii.eqlIgnoreCase(word, "list-item")) {
            d.list_item = true;
        } else if (std.ascii.eqlIgnoreCase(word, "contents")) {
            d.box = .contents;
        } else if (std.ascii.eqlIgnoreCase(word, "none")) {
            d.box = .none;
        } else if (enumOf(css.DisplayOutside, word)) |o| {
            outside = o;
        } else if (enumOf(css.DisplayInside, word)) |i| {
            inside = i;
        } else if (enumOf(css.DisplayInternal, word)) |internal| {
            d.internal = internal;
            d.outside = .block;
            d.inside = if (internal == .table_cell or internal == .table_caption) .flow_root else .flow;
        } else {
            // The legacy forms: inline and what is inside.
            outside = .@"inline";
            inside = if (std.ascii.eqlIgnoreCase(word, "inline-block"))
                .flow_root
            else if (std.ascii.eqlIgnoreCase(word, "inline-table"))
                .table
            else if (std.ascii.eqlIgnoreCase(word, "inline-grid"))
                .grid
            else if (std.ascii.eqlIgnoreCase(word, "-webkit-box")) blk: {
                outside = .block;
                b.layout.webkit_box = true;
                break :blk .flex;
            } else blk: {
                if (std.ascii.eqlIgnoreCase(word, "-webkit-inline-box")) b.layout.webkit_box = true;
                break :blk .flex;
            };
        }
    }
    if (outside == null and inside == null and d.box == .normal and d.internal == .none) {
        // `list-item` alone, or with flow or flow-root only.
        outside = .block;
    }
    if (inside != null and outside == null) {
        // CSS Display 4: `ruby` and `math` alone are inline (1.26: `math`).
        outside = if (inside.? == .ruby or inside.? == .math) .@"inline" else .block;
    }
    if (outside) |o| d.outside = o;
    if (inside) |i| d.inside = i;
    if (d.list_item and outside == null) d.outside = .block;
    b.box.display = d;
}

fn aspectRatio(b: *Builder, s: Source) Error!void {
    var ratio = css.AspectRatio{ .auto = false };
    var numbers: [2]f64 = .{ 0, 1 };
    var n: usize = 0;
    for (s.matches) |m| {
        if (m.role != .leaf) continue;
        if (m.node.kind == .keyword) {
            ratio.auto = true;
            continue;
        }
        if (n < 2) numbers[n] = try numberOf(b, s, m);
        n += 1;
    }
    if (n > 0) {
        ratio.width = @floatCast(numbers[0]);
        ratio.height = @floatCast(if (n > 1) numbers[1] else 1);
    }
    b.box.aspect_ratio = ratio;
}

fn zoom(b: *Builder, s: Source) Error!void {
    const m = s.matches[0];
    if (m.node.kind == .keyword) {
        b.box.zoom = 1;
        b.settleZoom();
        return;
    }
    var n = try numberOf(b, s, m);
    if (m.node.basic == .percentage) n /= 100;
    b.box.zoom = @floatCast(if (n == 0) 1 else n);
    b.settleZoom();
}

/// `align-content`: `flow-start` and `flow-end` kept as they are, as
/// `alignmentInto` keeps them (since 1.27).
fn alignContent(b: *Builder, s: Source) Error!void {
    var value = css.AlignContent.normal;
    var overflow = css.OverflowPosition.none;
    var first_or_last: ?[]const u8 = null;
    for (s.matches) |m| {
        if (m.role != .leaf or m.node.kind != .keyword) continue;
        const word = m.node.text;
        if (std.ascii.eqlIgnoreCase(word, "first") or std.ascii.eqlIgnoreCase(word, "last")) {
            first_or_last = word;
        } else if (std.ascii.eqlIgnoreCase(word, "baseline")) {
            value = if (first_or_last) |w| (if (std.ascii.eqlIgnoreCase(w, "last")) .last_baseline else .first_baseline) else .baseline;
        } else if (std.ascii.eqlIgnoreCase(word, "safe")) {
            overflow = .safe;
        } else if (std.ascii.eqlIgnoreCase(word, "unsafe")) {
            overflow = .unsafe;
        } else if (enumOf(css.AlignContent, word)) |v| value = v;
    }
    b.box.align_content = value;
    b.layout.align_content_overflow = overflow;
}

fn verticalAlign(b: *Builder, s: Source) Error!void {
    const m = s.matches[0];
    if (m.node.kind == .keyword) {
        b.box.vertical_align = .{ .kind = enumOf(css.VerticalAlignKind, m.node.text) orelse .baseline };
        return;
    }
    b.box.vertical_align = .{ .kind = .length, .value = try lengthPercentage(b, s, m) };
}

fn decorationLine(b: *Builder, s: Source) Error!void {
    var line = css.DecorationLine{};
    for (s.matches) |m| {
        if (m.role != .leaf or m.node.kind != .keyword) continue;
        const word = m.node.text;
        if (std.ascii.eqlIgnoreCase(word, "underline")) line.underline = true;
        if (std.ascii.eqlIgnoreCase(word, "overline")) line.overline = true;
        if (std.ascii.eqlIgnoreCase(word, "line-through")) line.line_through = true;
        if (std.ascii.eqlIgnoreCase(word, "blink")) line.blink = true;
        if (std.ascii.eqlIgnoreCase(word, "spelling-error")) line.spelling_error = true;
        if (std.ascii.eqlIgnoreCase(word, "grammar-error")) line.grammar_error = true;
    }
    b.box.text_decoration_line = line;
}

fn decorationThickness(b: *Builder, s: Source) Error!void {
    if (firstKeyword(s)) |word| {
        b.box.text_decoration_thickness = .{ .kind = if (std.ascii.eqlIgnoreCase(word, "from-font")) .from_font else .auto };
        return;
    }
    b.box.text_decoration_thickness = .{ .kind = .length, .value = try lengthPercentageOf(b, s) };
}

/// `text-decoration-inset` (1.43): `auto`, or the start's inset and the
/// end's, one value both.
fn decorationInset(b: *Builder, s: Source) Error!void {
    if (firstKeyword(s) != null) {
        b.box.text_decoration_inset = .{ .auto = true };
        return;
    }
    var v: [2]css.LengthPercentage = .{ .{}, .{} };
    var n: usize = 0;
    for (s.matches) |m| {
        if (m.role != .leaf or m.node.kind != .basic or n == 2) continue;
        v[n] = try lengthPercentage(b, s, m);
        n += 1;
    }
    b.box.text_decoration_inset = .{ .start = v[0], .end = if (n == 2) v[1] else v[0] };
}

fn transformOrigin(b: *Builder, s: Source) Error!void {
    var origin = css.TransformOrigin{};
    const center = css.LengthPercentage{ .percent = 50, .kind = .percentage };
    var values: [3]?css.LengthPercentage = .{ null, null, null };
    var vertical_first = false;
    var n: usize = 0;
    for (s.matches) |m| {
        if (m.role != .leaf or n == 3) continue;
        if (m.node.kind == .keyword) {
            const word = m.node.text;
            const v: css.LengthPercentage = if (std.ascii.eqlIgnoreCase(word, "left") or std.ascii.eqlIgnoreCase(word, "top"))
                .{ .kind = .percentage }
            else if (std.ascii.eqlIgnoreCase(word, "right") or std.ascii.eqlIgnoreCase(word, "bottom"))
                .{ .percent = 100, .kind = .percentage }
            else
                center;
            if (n == 0 and (std.ascii.eqlIgnoreCase(word, "top") or std.ascii.eqlIgnoreCase(word, "bottom"))) vertical_first = true;
            if (n == 1 and vertical_first == false and (std.ascii.eqlIgnoreCase(word, "left") or std.ascii.eqlIgnoreCase(word, "right"))) vertical_first = true;
            values[n] = v;
        } else values[n] = try lengthPercentage(b, s, m);
        n += 1;
    }
    if (vertical_first and n >= 1) {
        const first = values[0];
        values[0] = if (n >= 2) values[1] else center;
        values[1] = first;
    }
    origin.x = values[0] orelse center;
    origin.y = values[1] orelse center;
    if (values[2]) |z| origin.z = z.px;
    b.box.transform_origin = origin;
}

fn filter(b: *Builder, s: Source) Error!void {
    var list: [32]css.Filter = undefined;
    const n = try filtersOf(b, s, &list);
    b.box.filter_count = @intCast(n);
    b.box.filters = if (n == 0) null else try keepSlice(b, css.Filter, list[0..n]);
}

/// The filters of `filter` or `backdrop-filter`.
pub fn filtersOf(b: *Builder, s: Source, list: *[32]css.Filter) Error!usize {
    var n: usize = 0;
    var i: usize = 0;
    while (i < s.matches.len) : (i += 1) {
        const m = s.matches[i];
        if (n == list.len) break;
        if (m.role == .leaf and m.node.kind == .basic and m.node.basic == .url) {
            list[n] = .{ .kind = .url, .url = try keep(b, grammar.urlText(s.values, m.start)) };
            // Read against its sheet's address (since 1.49), as an image's.
            if (s.address) |a| list[n].base = try keep(b, a);
            n += 1;
            continue;
        }
        if (m.role != .function) continue;
        const kind = enumOf(css.FilterKind, m.node.text) orelse continue;
        var f = css.Filter{ .kind = kind, .amount = switch (kind) {
            .blur, .hue_rotate => 0,
            .grayscale, .invert, .sepia => 1,
            else => 1,
        } };
        const inner = s.matches[i + 1 ..][0..m.inner];
        var lengths: usize = 0;
        for (inner) |leaf| {
            if (leaf.role != .leaf or leaf.node.kind != .basic) continue;
            switch (leaf.node.basic) {
                .colour => f.colour = try colourOf(b, s, leaf),
                .length => {
                    const env = b.environment();
                    const px: f32 = @floatCast(try pixels(b, s, leaf, &env));
                    switch (kind) {
                        .blur => f.amount = px,
                        else => switch (lengths) {
                            0 => f.x = px,
                            1 => f.y = px,
                            else => f.blur = px,
                        },
                    }
                    lengths += 1;
                },
                .angle => f.amount = @floatCast(try angleOf(b, s, leaf)),
                .percentage => f.amount = @floatCast((if (leaf.is_calc) try percentOf(b, s, leaf) else token(s, leaf).number) / 100),
                else => f.amount = @floatCast(if (kind == .hue_rotate) try angleOf(b, s, leaf) else try numberOf(b, s, leaf)),
            }
        }
        // Amounts above 1 are 1 where they would make no sense.
        if (kind == .grayscale or kind == .invert or kind == .opacity or kind == .sepia) f.amount = @min(f.amount, 1);
        list[n] = f;
        n += 1;
        i += m.inner;
    }
    return n;
}

fn baselineShift(b: *Builder, s: Source) Error!void {
    const m = s.matches[0];
    if (m.node.kind == .keyword) {
        b.shape.baseline_shift = enumOf(css.BaselineShiftKind, m.node.text) orelse .length;
        b.shape.baseline_shift_value = .{};
        return;
    }
    b.shape.baseline_shift = .length;
    b.shape.baseline_shift_value = try lengthPercentage(b, s, m);
}

/// `rx` and `ry` (1.49): `auto`, or a length-percentage, a calculation
/// clamped at 0 as its grammar's range has it.
fn radiusInto(comptime name: []const u8) Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            const m = s.matches[0];
            const is_auto = m.node.kind == .keyword;
            @field(b.shape, name ++ "_auto") = is_auto;
            @field(b.shape, name) = if (is_auto) .{} else try lengthPercentage(b, s, m);
        }
    }.f;
}

/// `d` (1.49): `path()`'s data with absolute commands, as Chrome 159
/// computes it (`M 10 5 H 50` for `m 10 5 h 40`), null for `none` and
/// for empty data.
fn pathDataInto(b: *Builder, s: Source) Error!void {
    b.shape.d = null;
    for (s.matches) |m| if (m.role == .leaf and m.node.kind == .basic and m.node.basic == .string) {
        const given = s.values.string(token(s, m).value);
        const room = b.context.memory.alloc(u8, interpolate.absoluteRoom(given.len)) orelse return error.OutOfMemory;
        defer b.context.memory.free(u8, room);
        var w: std.Io.Writer = .fixed(room);
        interpolate.absolutePath(&w, given) catch unreachable;
        if (w.buffered().len != 0) b.shape.d = try keep(b, w.buffered());
        return;
    };
}

fn content(b: *Builder, s: Source) Error!void {
    const g = &b.generated;
    // `normal` and `none` alone; a quote alone is a list of one.
    const alone = s.matches[0].node.text;
    if (s.matches.len == 1 and s.matches[0].node.kind == .keyword and
        (std.ascii.eqlIgnoreCase(alone, "none") or std.ascii.eqlIgnoreCase(alone, "normal")))
    {
        g.* = .{
            .reset_count = g.reset_count,
            .counter_reset = g.counter_reset,
            .increment_count = g.increment_count,
            .counter_increment = g.counter_increment,
            .set_count = g.set_count,
            .counter_set = g.counter_set,
            .content = if (std.ascii.eqlIgnoreCase(s.matches[0].node.text, "none")) .none else .normal,
        };
        b.effects.content_image_count = 0;
        b.effects.content_images = null;
        return;
    }
    var list: [64]css.ContentItem = undefined;
    // Each item's picture, for the effects group: none but for a picture.
    var images: [64]css.Image = @splat(.{});
    var pictures: usize = 0;
    var n: usize = 0;
    var alt: ?[]const u8 = null;
    var after_slash = false;
    var i: usize = 0;
    while (i < s.matches.len) : (i += 1) {
        const m = s.matches[i];
        if (m.role == .separator) {
            after_slash = true;
            continue;
        }
        if (n == list.len) break;
        if (m.role == .function and effects.isImageFunction(m.node.text)) {
            if (!after_slash) {
                images[n] = try effects.imageOf(b, s, s.matches[i..][0 .. m.inner + 1]);
                pictures += 1;
                list[n] = .{ .kind = .url, .text = if (images[n].url) |u| u else "" };
                n += 1;
            }
            i += m.inner;
            continue;
        }
        if (m.role == .function) {
            const inner = s.matches[i + 1 ..][0..m.inner];
            var item = css.ContentItem{ .kind = .counter };
            const name = m.node.text;
            if (std.ascii.eqlIgnoreCase(name, "counters")) item.kind = .counters;
            if (std.ascii.eqlIgnoreCase(name, "attr")) item.kind = .attr;
            var strings: usize = 0;
            var idents: usize = 0;
            var skip: usize = 0;
            for (inner, 0..) |leaf, k| {
                if (skip > 0) {
                    skip -= 1;
                    continue;
                }
                // `symbols()` as the style (since 1.41).
                if (leaf.role == .function) {
                    item.style = try symbolsName(b, s, inner[k..][0 .. leaf.inner + 1]);
                    skip = leaf.inner;
                    continue;
                }
                if (leaf.role != .leaf) continue;
                const t = token(s, leaf);
                if (t.kind == .string) {
                    item.separator = try keep(b, s.values.string(t.value));
                    strings += 1;
                } else if (t.kind == .ident) {
                    const word = s.values.string(t.value);
                    if (idents == 0) {
                        item.text = try keep(b, word);
                    } else {
                        item.style = if (item.kind == .attr) try keep(b, word) else try counterStyleName(b, word);
                    }
                    idents += 1;
                }
            }
            i += m.inner;
            if (after_slash) {
                continue;
            }
            list[n] = item;
            n += 1;
            continue;
        }
        if (m.role != .leaf) continue;
        if (m.node.kind == .keyword) {
            const kind = enumOf(css.ContentKind, m.node.text) orelse continue;
            if (!after_slash) {
                list[n] = .{ .kind = kind };
                n += 1;
            }
            continue;
        }
        const t = token(s, m);
        if (after_slash) {
            if (t.kind == .string) alt = s.values.string(t.value);
            continue;
        }
        if (t.kind == .string) {
            list[n] = .{ .kind = .string, .text = try keep(b, s.values.string(t.value)) };
        } else {
            list[n] = .{ .kind = .url, .text = try keep(b, grammar.urlText(s.values, m.start)) };
            images[n] = try effects.imageOf(b, s, s.matches[i..][0..1]);
            pictures += 1;
        }
        n += 1;
    }
    b.effects.content_image_count = if (pictures == 0) 0 else @intCast(n);
    b.effects.content_images = if (pictures == 0) null else try keepSlice(b, css.Image, images[0..n]);
    g.content = .list;
    g.content_count = @intCast(n);
    g.content_items = try keepSlice(b, css.ContentItem, list[0..n]);
    g.content_alt = if (alt) |text| try keep(b, text) else null;
}

/// counter-reset, -increment and -set: each counter and its value, the
/// default where none is given.
fn countersInto(comptime which: []const u8, comptime default: i32) Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            var list: [64]css.Counter = undefined;
            var n: usize = 0;
            var reversed = false;
            for (s.matches) |m| {
                if (m.role == .function) {
                    reversed = true;
                    continue;
                }
                if (m.role != .leaf) continue;
                if (m.node.kind == .keyword) continue; // none
                const t = token(s, m);
                if (m.node.basic == .integer) {
                    if (n > 0) {
                        list[n - 1].value = @intFromFloat(std.math.clamp(try numberOf(b, s, m), -2147483648, 2147483647));
                        list[n - 1].value_given = true;
                    }
                    continue;
                }
                if (t.kind != .ident or n == list.len) continue;
                list[n] = .{ .name = try keep(b, s.values.string(t.value)), .value = default, .reversed = reversed, .value_given = false };
                n += 1;
                reversed = false;
            }
            const items: ?[*]const css.Counter = if (n == 0) null else try keepSlice(b, css.Counter, list[0..n]);
            if (comptime std.mem.eql(u8, which, "reset")) {
                b.generated.reset_count = @intCast(n);
                b.generated.counter_reset = items;
            } else if (comptime std.mem.eql(u8, which, "increment")) {
                b.generated.increment_count = @intCast(n);
                b.generated.counter_increment = items;
            } else {
                b.generated.set_count = @intCast(n);
                b.generated.counter_set = items;
            }
        }
    }.f;
}

// --- the layout (1.7) ---------------------------------------------------------------

pub fn firstLeaf(s: Source) ?Match {
    for (s.matches) |m| if (m.role == .leaf) return m;
    return null;
}

/// An integer, as `<integer>` rounds it, within an i32.
pub fn integerOf(b: *Builder, s: Source, m: Match) Error!i32 {
    const n = try numberOf(b, s, m);
    return @intFromFloat(std.math.clamp(@round(n), @as(f64, std.math.minInt(i32)), @as(f64, std.math.maxInt(i32))));
}

fn zIndex(b: *Builder, s: Source) Error!void {
    const m = firstLeaf(s) orelse return;
    if (m.node.kind == .keyword) {
        b.layout.z_index_auto = true;
        b.layout.z_index = 0;
        return;
    }
    b.layout.z_index_auto = false;
    b.layout.z_index = try integerOf(b, s, m);
}

/// `flex-wrap` (1.43): `balance` wraps, unless `wrap-reverse` is given.
fn flexWrap(b: *Builder, s: Source) Error!void {
    var wrap: css.FlexWrap = .nowrap;
    var balance = false;
    for (s.matches) |m| {
        if (m.role != .leaf or m.node.kind != .keyword) continue;
        const word = m.node.text;
        if (std.ascii.eqlIgnoreCase(word, "balance")) {
            balance = true;
        } else if (enumOf(css.FlexWrap, word)) |v| wrap = v;
    }
    if (balance and wrap == .nowrap) wrap = .wrap;
    b.layout.flex_wrap = wrap;
    b.layout.flex_wrap_balance = balance;
}

/// `flex-line-count` (1.43): at least 1, `calc(NaN)` 1 as Chrome 159
/// computes it.
fn flexLineCount(b: *Builder, s: Source) Error!void {
    const m = firstLeaf(s) orelse return;
    const n = try numberOf(b, s, m);
    b.layout.flex_line_count = if (std.math.isNan(n)) 1 else @intFromFloat(std.math.clamp(@round(n), 1, @as(f64, std.math.maxInt(i32))));
}

fn flexOrder(b: *Builder, s: Source) Error!void {
    const m = firstLeaf(s) orelse return;
    b.layout.order = try integerOf(b, s, m);
}

/// The properties whose values other than their initial ones make a box
/// a stacking context, and those that make it the containing block of
/// boxes positioned fixed inside it: what `will-change` naming them
/// brings at once (CSS Will Change 1 §3). `perspective` other than none
/// and `transform-style: preserve-3d` make both, as a transform does
/// (CSS Transforms 2). Their `-webkit-` aliases too, which name the
/// same properties (Compat's 3; Chrome 159, 1.42).
const stacking_names = [_][]const u8{ "opacity", "transform", "translate", "rotate", "scale", "filter", "backdrop-filter", "mix-blend-mode", "isolation", "clip-path", "mask", "mask-image", "mask-border", "perspective", "transform-style", "contain", "view-transition-name", "offset-path" } ++ webkit_names;
const fixed_container_names = [_][]const u8{ "transform", "translate", "rotate", "scale", "perspective", "transform-style", "filter", "backdrop-filter", "contain", "offset-path", "-webkit-transform", "-webkit-perspective", "-webkit-transform-style", "-webkit-filter", "-webkit-backdrop-filter" };
const webkit_names = [_][]const u8{ "-webkit-transform", "-webkit-perspective", "-webkit-transform-style", "-webkit-filter", "-webkit-backdrop-filter", "-webkit-clip-path", "-webkit-mask", "-webkit-mask-image" };

fn named(list: []const []const u8, word: []const u8) bool {
    for (list) |name| if (std.ascii.eqlIgnoreCase(name, word)) return true;
    return false;
}

fn willChange(b: *Builder, s: Source) Error!void {
    var w = css.WillChange{};
    var names: [256]u8 = undefined;
    var n: usize = 0;
    for (s.matches) |m| {
        if (m.role != .leaf) continue;
        const word = if (m.node.kind == .keyword) m.node.text else s.values.string(token(s, m).value);
        if (std.ascii.eqlIgnoreCase(word, "auto")) continue;
        if (std.ascii.eqlIgnoreCase(word, "scroll-position")) {
            w.scroll_position = true;
        } else if (std.ascii.eqlIgnoreCase(word, "contents")) {
            w.contents = true;
        } else {
            if (named(&stacking_names, word)) w.stacking = true;
            if (named(&fixed_container_names, word)) {
                w.fixed_container = true;
                w.absolute_container = true;
            }
            if (std.ascii.eqlIgnoreCase(word, "position")) w.absolute_container = true;
        }
        if (n + word.len + 2 > names.len) continue;
        if (n > 0) {
            names[n..][0..2].* = ", ".*;
            n += 2;
        }
        @memcpy(names[n..][0..word.len], word);
        n += word.len;
    }
    if (n > 0) w.names = try keep(b, names[0..n]);
    b.layout.will_change = w;
}

/// `border-spacing`: one length for both, or the horizontal and the
/// vertical, never below 0.
fn borderSpacing(b: *Builder, s: Source) Error!void {
    var px: [2]f32 = .{ 0, 0 };
    var n: usize = 0;
    const env = b.environment();
    for (s.matches) |m| {
        if (m.role != .leaf) continue;
        if (n < 2) px[n] = @floatCast(@max(0, try pixels(b, s, m, &env)));
        n += 1;
    }
    if (n == 1) px[1] = px[0];
    b.layout.border_spacing = px;
}

/// `flex-grow` and `flex-shrink`, and the 0 and 1 `flex` implies.
fn flexFactor(comptime name: []const u8) Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            const m = firstLeaf(s) orelse return;
            @field(b.layout, name) = if (m.node.kind == .keyword)
                numeral.readSingle(m.node.text) orelse 0
            else
                @floatCast(@max(0, try numberOf(b, s, m)));
        }
    }.f;
}

/// `flex-basis`: `content`, `flex`'s implied 0%, or a size as `width`
/// takes.
fn flexBasis(b: *Builder, s: Source) Error!void {
    if (firstLeaf(s)) |m| {
        if (m.node == &grammar.implied.zero_percent) {
            b.layout.flex_basis = .{ .kind = .length_percentage, .value = .{ .kind = .percentage } };
            return;
        }
    }
    b.layout.flex_basis = try sizeValue(b, s);
}

/// A box alignment value: its position, `safe` or `unsafe`, `legacy`,
/// `last baseline`. `flow-start` and `flow-end`, Chrome 158's names of
/// `flex-start` and `flex-end`, kept as their own values (since 1.27;
/// 1.26 read them as `flex-start` and `flex-end`), as Chrome keeps them
/// - a transition runs from one to the other.
fn alignmentInto(comptime name: []const u8) Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            var a = css.Alignment{};
            var last = false;
            var legacy = false;
            var position: ?css.AlignKind = null;
            for (s.matches) |m| {
                if (m.role != .leaf or m.node.kind != .keyword) continue;
                const word = m.node.text;
                if (std.ascii.eqlIgnoreCase(word, "safe")) {
                    a.overflow = .safe;
                } else if (std.ascii.eqlIgnoreCase(word, "unsafe")) {
                    a.overflow = .unsafe;
                } else if (std.ascii.eqlIgnoreCase(word, "first")) {
                    last = false;
                } else if (std.ascii.eqlIgnoreCase(word, "last")) {
                    last = true;
                } else if (std.ascii.eqlIgnoreCase(word, "legacy")) {
                    legacy = true;
                } else if (std.ascii.eqlIgnoreCase(word, "baseline")) {
                    position = if (last) .last_baseline else .baseline;
                } else if (enumOf(css.AlignKind, word)) |k| position = k;
            }
            // `safe anchor-center` is `anchor-center` (Chrome 158).
            if (position == .anchor_center) a.overflow = .none;
            if (legacy) {
                if (position) |p| {
                    a.kind = p;
                    a.legacy = true;
                } else a.kind = .legacy;
            } else if (position) |p| a.kind = p;
            @field(b.layout, name) = a;
        }
    }.f;
}

fn gapInto(comptime name: []const u8) Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            const m = firstLeaf(s) orelse return;
            @field(b.layout, name) = if (m.node.kind == .keyword) .{} else .{ .normal = false, .value = try lengthPercentage(b, s, m) };
        }
    }.f;
}

/// `-webkit-box-orient`: `vertical`, or `block-axis` in a horizontal
/// writing mode.
fn boxOrient(b: *Builder, s: Source) Error!void {
    const word = firstKeyword(s) orelse return;
    b.layout.webkit_box_orient_vertical = std.ascii.eqlIgnoreCase(word, "vertical") or std.ascii.eqlIgnoreCase(word, "block-axis");
}

/// `-webkit-box-direction` (1.28): `reverse`.
fn boxDirection(b: *Builder, s: Source) Error!void {
    const word = firstKeyword(s) orelse return;
    b.layout.webkit_box_reverse = std.ascii.eqlIgnoreCase(word, "reverse");
}

/// `-webkit-box-flex` (1.28): a number of any sign, held within a
/// float's range (`calc(infinity)` its greatest), as Blink keeps it.
fn boxFlex(b: *Builder, s: Source) Error!void {
    const m = firstLeaf(s) orelse return;
    const n: f64 = if (m.node.kind == .keyword) numeral.read(m.node.text) orelse 0 else try numberOf(b, s, m);
    const most: f64 = std.math.floatMax(f32);
    b.layout.webkit_box_flex = if (std.math.isNan(n)) 0 else @floatCast(std.math.clamp(n, -most, most));
}

/// `-webkit-box-ordinal-group` (1.28): an integer from 1 - a calculation
/// rounded, a half up, and held at 1 - to 4294967295, as Blink keeps it
/// (an unsigned integer: 2147483648 stays 2147483648, though it is
/// written back as 2147483647).
fn boxOrdinalGroup(b: *Builder, s: Source) Error!void {
    const m = firstLeaf(s) orelse return;
    const n: f64 = if (m.node.kind == .keyword) numeral.read(m.node.text) orelse 1 else try numberOf(b, s, m);
    const rounded = if (std.math.isNan(n)) 1 else @floor(n + 0.5);
    b.layout.webkit_box_ordinal_group = @intFromFloat(std.math.clamp(rounded, 1, @as(f64, std.math.maxInt(u32))));
}

/// `text-box-edge` (1.41): `auto`, or an over edge and an under edge -
/// `text` alone both `text`.
fn textBoxEdge(b: *Builder, s: Source) Error!void {
    var edge = css.TextBoxEdge{ .auto = false };
    var n: usize = 0;
    for (s.matches) |m| {
        if (m.role != .leaf or m.node.kind != .keyword) continue;
        const word = m.node.text;
        if (n == 0) {
            if (std.ascii.eqlIgnoreCase(word, "auto")) {
                b.text.text_box_edge = .{};
                return;
            }
            edge.over = enumOf(css.TextBoxOver, word) orelse return;
        } else {
            edge.under = enumOf(css.TextBoxUnder, word) orelse return;
        }
        n += 1;
    }
    if (n == 0) return;
    b.text.text_box_edge = edge;
}

/// `text-fit` (1.43): `none`, or `grow` or `shrink`, how - `consistent`
/// where none is written -, and the most it scales to, in percent of the
/// font size (0 for no most).
fn textFit(b: *Builder, s: Source) Error!void {
    var fit = css.TextFit{};
    for (s.matches) |m| {
        if (m.role != .leaf) continue;
        if (m.node.kind == .keyword) {
            const word = m.node.text;
            if (std.ascii.eqlIgnoreCase(word, "none")) {
                b.text.text_fit = .{};
                return;
            } else if (std.ascii.eqlIgnoreCase(word, "grow")) {
                fit.kind = .grow;
            } else if (std.ascii.eqlIgnoreCase(word, "shrink")) {
                fit.kind = .shrink;
            } else if (enumOf(@FieldType(css.TextFit, "method"), word)) |method| {
                fit.method = method;
            }
        } else {
            const n = if (m.is_calc) try percentOf(b, s, m) else token(s, m).number;
            fit.limit = @floatCast(@max(0, n));
        }
    }
    if (fit.kind == .none) return;
    b.text.text_fit = fit;
}

fn textOverflow(b: *Builder, s: Source) Error!void {
    var sides: [2]css.TextOverflow = .{ .{}, .{} };
    var n: usize = 0;
    for (s.matches) |m| {
        if (m.role != .leaf) continue;
        if (n == 2) break;
        sides[n] = if (m.node.kind == .keyword)
            .{ .kind = if (std.ascii.eqlIgnoreCase(m.node.text, "ellipsis")) .ellipsis else .clip }
        else
            .{ .kind = .string, .string = try keep(b, s.values.string(token(s, m).value)) };
        n += 1;
    }
    b.layout.text_overflow_pair = n == 2;
    b.layout.text_overflow = sides;
}

/// `initial-letter` (1.42): its size, and its sink as Blink keeps it
/// (`StyleInitialLetter`) - the integer given, the size's whole part for
/// `drop` or none given, 1 for `raise` -, the keyword kept; `normal` all
/// 0.
fn initialLetter(b: *Builder, s: Source) Error!void {
    var v: css.InitialLetter = .{};
    var sink: ?f64 = null;
    for (s.matches) |m| {
        if (m.role != .leaf) continue;
        if (m.node.kind == .keyword) {
            if (std.ascii.eqlIgnoreCase(m.node.text, "drop")) v.sink_keyword = .drop;
            if (std.ascii.eqlIgnoreCase(m.node.text, "raise")) v.sink_keyword = .raise;
        } else if (m.node.basic == .integer) {
            sink = try numberOf(b, s, m);
            v.sink_keyword = .given;
        } else v.size = @floatCast(try numberOf(b, s, m));
    }
    if (v.size >= 1) {
        const whole = @as(f64, @floor(v.size));
        const n: f64 = if (sink) |given| given else if (v.sink_keyword == .raise) 1 else whole;
        v.sink = @intFromFloat(std.math.clamp(n, 1, std.math.maxInt(i32)));
    } else v = .{};
    b.layout.initial_letter = v;
}

fn maxLines(b: *Builder, s: Source) Error!void {
    b.layout.max_lines = 0;
    b.layout.max_lines_auto = false;
    for (s.matches) |m| {
        if (m.role != .leaf) continue;
        if (m.node.kind == .keyword) {
            b.layout.max_lines_auto = true;
        } else b.layout.max_lines = @intCast(@max(1, try integerOf(b, s, m)));
    }
}

fn blockEllipsis(b: *Builder, s: Source) Error!void {
    const m = firstLeaf(s) orelse return;
    b.layout.block_ellipsis = if (m.node.kind == .keyword)
        .{ .kind = if (std.ascii.eqlIgnoreCase(m.node.text, "ellipsis")) .ellipsis else .no_ellipsis }
    else
        .{ .kind = .string, .string = try keep(b, s.values.string(token(s, m).value)) };
}

fn continueInto(b: *Builder, s: Source) Error!void {
    const word = firstKeyword(s) orelse return;
    b.layout.@"continue" = if (std.ascii.eqlIgnoreCase(word, "-webkit-legacy")) .webkit_legacy else enumOf(css.Continue, word) orelse .normal;
}

fn webkitLineClamp(b: *Builder, s: Source) Error!void {
    const m = firstLeaf(s) orelse return;
    b.layout.webkit_line_clamp = if (m.node.kind == .keyword) 0 else @intCast(@max(1, try integerOf(b, s, m)));
}

fn overflowClipMargin(b: *Builder, s: Source) Error!void {
    b.layout.overflow_clip_margin_box = .padding_box;
    b.layout.overflow_clip_margin = 0;
    const env = b.environment();
    for (s.matches) |m| {
        if (m.role != .leaf) continue;
        if (m.node.kind == .keyword) {
            if (enumOf(css.VisualBox, m.node.text)) |v| b.layout.overflow_clip_margin_box = v;
        } else b.layout.overflow_clip_margin = @floatCast(try pixels(b, s, m, &env));
    }
}

fn scrollbarGutter(b: *Builder, s: Source) Error!void {
    b.layout.scrollbar_gutter = .{ .stable = hasKeyword(s, "stable"), .both_edges = hasKeyword(s, "both-edges") };
}

/// `scrollbar-color`: the thumb's colour and the track's, or auto.
fn scrollbarColor(b: *Builder, s: Source) Error!void {
    var colours: [2]css.Colour = .{ .{}, .{} };
    var n: usize = 0;
    for (s.matches) |m| {
        if (m.role != .leaf or m.node.kind != .basic) continue;
        if (n < 2) colours[n] = try colourOf(b, s, m);
        n += 1;
    }
    b.layout.scrollbar_color_auto = n < 2;
    b.layout.scrollbar_thumb = if (n < 2) .{} else colours[0];
    b.layout.scrollbar_track = if (n < 2) .{} else colours[1];
}

// --- shapes ---------------------------------------------------------------------------

/// The leaves and separators of a function's matches, in order: what a
/// basic shape is read from.
pub const ShapeReader = struct {
    b: *Builder,
    s: Source,
    items: []const Match,
    at: usize = 0,

    pub fn skipWrappers(r: *ShapeReader) void {
        while (r.at < r.items.len and r.items[r.at].role != .leaf and r.items[r.at].role != .separator) r.at += 1;
    }

    pub fn done(r: *ShapeReader) bool {
        r.skipWrappers();
        return r.at >= r.items.len;
    }

    pub fn word(r: *ShapeReader) ?[]const u8 {
        r.skipWrappers();
        if (r.at >= r.items.len) return null;
        const m = r.items[r.at];
        if (m.role != .leaf or m.node.kind != .keyword) return null;
        return m.node.text;
    }

    pub fn take(r: *ShapeReader, text: []const u8) bool {
        const w = r.word() orelse return false;
        if (!std.ascii.eqlIgnoreCase(w, text)) return false;
        r.at += 1;
        return true;
    }

    /// A separator (`,` or `/`) next: passed.
    pub fn separator(r: *ShapeReader) bool {
        r.skipWrappers();
        if (r.at >= r.items.len or r.items[r.at].role != .separator) return false;
        r.at += 1;
        return true;
    }

    /// A `/` next: passed (since 1.43; a `,` there ends a command).
    pub fn slash(r: *ShapeReader) bool {
        r.skipWrappers();
        if (r.at >= r.items.len or r.items[r.at].role != .separator) return false;
        if (!std.mem.eql(u8, r.items[r.at].node.text, "/")) return false;
        r.at += 1;
        return true;
    }

    /// The leaf next, not a keyword.
    pub fn value(r: *ShapeReader) ?Match {
        r.skipWrappers();
        if (r.at >= r.items.len) return null;
        const m = r.items[r.at];
        if (m.role != .leaf or m.node.kind == .keyword) return null;
        r.at += 1;
        return m;
    }

    pub fn lp(r: *ShapeReader) Error!?css.LengthPercentage {
        const m = r.value() orelse return null;
        return try lengthPercentage(r.b, r.s, m);
    }

    /// A `<position>`: its keywords and offsets as an x and a y from the
    /// top left corner.
    pub fn position(r: *ShapeReader) Error![2]css.LengthPercentage {
        const Part = struct { word: ?[]const u8 = null, offset: ?css.LengthPercentage = null };
        var parts: [4]Part = undefined;
        var n: usize = 0;
        while (n < 4) {
            if (r.word()) |w| {
                if (!isPositionWord(w)) break;
                r.at += 1;
                parts[n] = .{ .word = w };
            } else if (try r.lp()) |v| {
                parts[n] = .{ .offset = v };
            } else break;
            n += 1;
        }
        const half = css.LengthPercentage{ .percent = 50, .kind = .percentage };
        switch (n) {
            0 => return .{ half, half },
            1 => {
                if (parts[0].word) |w| {
                    if (isVertical(w)) return .{ half, edgeOf(w) };
                    return .{ edgeOf(w), half };
                }
                return .{ parts[0].offset.?, half };
            },
            2 => {
                if (parts[0].word != null and parts[1].word != null) {
                    var x = parts[0].word.?;
                    var y = parts[1].word.?;
                    if (isVertical(x) or isHorizontal(y)) std.mem.swap([]const u8, &x, &y);
                    return .{ edgeOf(x), edgeOf(y) };
                }
                const x = if (parts[0].word) |w| edgeOf(w) else parts[0].offset.?;
                const y = if (parts[1].word) |w| edgeOf(w) else parts[1].offset.?;
                return .{ x, y };
            },
            else => {
                // Each keyword with the offset after it from its edge.
                var out: [2]css.LengthPercentage = .{ half, half };
                var i: usize = 0;
                while (i < n) : (i += 1) {
                    const w = parts[i].word orelse continue;
                    const offset: ?css.LengthPercentage = if (i + 1 < n and parts[i + 1].word == null) parts[i + 1].offset else null;
                    const axis: usize = if (isVertical(w)) 1 else 0;
                    out[axis] = if (offset) |o|
                        (if (isFar(w)) try fromFarEdge(r.b, o) else o)
                    else
                        edgeOf(w);
                }
                return out;
            },
        }
    }
};

fn isPositionWord(w: []const u8) bool {
    for ([_][]const u8{ "left", "right", "top", "bottom", "center", "x-start", "x-end", "y-start", "y-end" }) |known| {
        if (std.ascii.eqlIgnoreCase(w, known)) return true;
    }
    return false;
}

fn isVertical(w: []const u8) bool {
    return std.ascii.eqlIgnoreCase(w, "top") or std.ascii.eqlIgnoreCase(w, "bottom") or std.ascii.eqlIgnoreCase(w, "y-start") or std.ascii.eqlIgnoreCase(w, "y-end");
}

fn isHorizontal(w: []const u8) bool {
    return std.ascii.eqlIgnoreCase(w, "left") or std.ascii.eqlIgnoreCase(w, "right") or std.ascii.eqlIgnoreCase(w, "x-start") or std.ascii.eqlIgnoreCase(w, "x-end");
}

fn isFar(w: []const u8) bool {
    return std.ascii.eqlIgnoreCase(w, "right") or std.ascii.eqlIgnoreCase(w, "bottom") or std.ascii.eqlIgnoreCase(w, "x-end") or std.ascii.eqlIgnoreCase(w, "y-end");
}

/// A keyword of a position as the percentage it stands for.
fn edgeOf(w: []const u8) css.LengthPercentage {
    if (std.ascii.eqlIgnoreCase(w, "center")) return .{ .percent = 50, .kind = .percentage };
    if (isFar(w)) return .{ .percent = 100, .kind = .percentage };
    return .{ .kind = .percentage };
}

/// 100% less `a` and `c`: `rect()`'s and `xywh()`'s far sides as an
/// inset's.
pub fn hundredLess(b: *Builder, a: css.LengthPercentage, c: css.LengthPercentage) Error!css.LengthPercentage {
    if (a.kind == .expression or c.kind == .expression) return fromFarEdge(b, if (a.kind == .expression) a else c);
    const px = a.px + c.px;
    const percent = a.percent + c.percent;
    return .{ .px = -px, .percent = 100 - percent, .kind = if (px == 0) .percentage else .both };
}

/// Four sides from one to four values, as `margin` has them.
pub fn fourSides(list: []const css.LengthPercentage) [4]css.LengthPercentage {
    return switch (list.len) {
        0 => .{ .{}, .{}, .{}, .{} },
        1 => .{ list[0], list[0], list[0], list[0] },
        2 => .{ list[0], list[1], list[0], list[1] },
        3 => .{ list[0], list[1], list[2], list[1] },
        else => .{ list[0], list[1], list[2], list[3] },
    };
}

/// `round` and what `border-radius` takes after it: the corners' radii.
pub fn roundCorners(r: *ShapeReader) Error![4]css.Radius {
    var h: [4]css.LengthPercentage = undefined;
    var v: [4]css.LengthPercentage = undefined;
    var nh: usize = 0;
    var nv: usize = 0;
    while (nh < 4) : (nh += 1) h[nh] = (try r.lp()) orelse break;
    if (r.separator()) {
        while (nv < 4) : (nv += 1) v[nv] = (try r.lp()) orelse break;
    }
    const corners = [4][4]usize{ .{ 0, 0, 0, 0 }, .{ 0, 1, 0, 1 }, .{ 0, 1, 2, 1 }, .{ 0, 1, 2, 3 } };
    var out: [4]css.Radius = undefined;
    for (0..4) |corner| {
        const horizontal = if (nh == 0) css.LengthPercentage{} else h[corners[nh - 1][corner]];
        const vertical = if (nv == 0) horizontal else v[corners[nv - 1][corner]];
        out[corner] = .{ .horizontal = horizontal, .vertical = vertical };
    }
    return out;
}

pub fn shapeRadius(r: *ShapeReader, shape: *css.ShapeOutside, i: usize) Error!bool {
    if (r.word()) |w| {
        const kind = enumOf(css.ShapeRadius, w) orelse return false;
        r.at += 1;
        shape.radius[i] = kind;
        return true;
    }
    const v = (try r.lp()) orelse return false;
    shape.radius[i] = .length;
    shape.lengths[i] = v;
    return true;
}

pub fn fillRule(r: *ShapeReader, shape: *css.ShapeOutside) void {
    if (r.take("evenodd")) {
        shape.fill_rule = .evenodd;
    } else if (!r.take("nonzero")) return;
    _ = r.separator();
}

/// `shape()`'s commands, one between each comma and the next.
pub fn shapeCommands(r: *ShapeReader, list: []css.ShapeCommand) Error!usize {
    var n: usize = 0;
    while (!r.done() and n < list.len) {
        const verb_word = r.word() orelse break;
        const verb = enumOf(css.ShapeVerb, verb_word) orelse break;
        r.at += 1;
        var c = css.ShapeCommand{ .verb = verb };
        switch (verb) {
            .close => {},
            .move, .line, .curve, .smooth, .arc => {
                if (r.take("by")) {
                    c.by = true;
                    c.point = .{ (try r.lp()) orelse .{}, (try r.lp()) orelse .{} };
                } else if (r.take("to")) {
                    c.point = try r.position();
                }
                if (verb == .curve or verb == .smooth) {
                    if (r.take("with")) {
                        var k: usize = 0;
                        while (k < 2) : (k += 1) {
                            // A second control point after a `/`; a `,`
                            // ends the command (since 1.43).
                            if (k > 0 and !r.slash()) break;
                            // A pair with `from`, else a position to the box's
                            // corner (`to`), a pair from the start (`by`).
                            const mark = r.at;
                            const x = try r.lp();
                            const y = if (x != null) try r.lp() else null;
                            if (x != null and y != null and r.take("from")) {
                                c.control[k * 2] = x.?;
                                c.control[k * 2 + 1] = y.?;
                                const anchor = r.word() orelse "start";
                                r.at += 1;
                                c.control_anchor[k] = enumOf(css.ShapeAnchor, anchor) orelse .start;
                                // From the origin, a `to` command's point is
                                // the position it is.
                                if (!c.by and c.control_anchor[k] == .origin) c.control_absolute[k] = true;
                            } else if (!c.by) {
                                r.at = mark;
                                const p = try r.position();
                                c.control[k * 2] = p[0];
                                c.control[k * 2 + 1] = p[1];
                                c.control_absolute[k] = true;
                            } else {
                                c.control[k * 2] = x orelse .{};
                                c.control[k * 2 + 1] = y orelse .{};
                            }
                            c.control_count += 1;
                        }
                    }
                }
                if (verb == .arc) {
                    while (true) {
                        if (r.take("of")) {
                            c.radius[0] = (try r.lp()) orelse .{};
                            const second = try r.lp();
                            c.radius[1] = second orelse c.radius[0];
                            c.radius_two = second != null;
                        } else if (r.take("cw")) {
                            c.clockwise = true;
                        } else if (r.take("ccw")) {
                            c.clockwise = false;
                        } else if (r.take("large")) {
                            c.large = true;
                        } else if (r.take("small")) {
                            c.large = false;
                        } else if (r.take("rotate")) {
                            if (r.value()) |m| c.rotate = @floatCast(try angleOf(r.b, r.s, m));
                        } else break;
                    }
                }
            },
            .hline, .vline => {
                if (r.take("by")) {
                    c.by = true;
                    c.point[0] = (try r.lp()) orelse .{};
                } else if (r.take("to")) {
                    if (r.word()) |w| {
                        r.at += 1;
                        c.point[0] = edgeOf(w);
                    } else c.point[0] = (try r.lp()) orelse .{};
                }
            },
        }
        list[n] = c;
        n += 1;
        if (!r.separator()) break;
    }
    return n;
}

/// `shape-outside`: none, a picture, a basic shape on a reference box,
/// or the box alone.
fn shapeOutside(b: *Builder, s: Source) Error!void {
    var shape = css.ShapeOutside{};
    var i: usize = 0;
    while (i < s.matches.len) : (i += 1) {
        const m = s.matches[i];
        if (m.role == .function) {
            if (effects.isImageFunction(m.node.text)) {
                shape.kind = .image;
                i += m.inner;
                continue;
            }
            const box = shape.box;
            const box_given = shape.box_given;
            shape = try shapeFunction(b, s, m, s.matches[i + 1 ..][0..m.inner]);
            shape.box = box;
            shape.box_given = box_given;
            i += m.inner;
            continue;
        }
        if (m.role != .leaf) continue;
        if (m.node.kind == .keyword) {
            const word = m.node.text;
            if (std.ascii.eqlIgnoreCase(word, "none")) continue;
            if (std.ascii.eqlIgnoreCase(word, "margin-box")) {
                shape.box = .margin_box;
            } else if (enumOf(css.VisualBox, word)) |v| shape.box = switch (v) {
                .border_box => .border_box,
                .padding_box => .padding_box,
                .content_box => .content_box,
            } else continue;
            shape.box_given = true;
            if (shape.kind == .none) shape.kind = .box;
        } else if (m.node.kind == .basic and m.node.basic == .url) {
            shape.kind = .image;
            shape.image.url = try keep(b, grammar.urlText(s.values, m.start));
            if (s.address) |a| shape.image.base = try keep(b, a);
        }
    }
    b.layout.shape_outside = shape;
    b.effects.shape_outside_image = if (shape.kind == .image) try effects.imageOf(b, s, s.matches) else .{};
}

/// A basic shape's function (`circle()`, `inset()` ...) worked out:
/// what `shape-outside`, `clip-path` and `offset-path` have of it.
pub fn shapeFunction(b: *Builder, s: Source, m: Match, items: []const Match) Error!css.ShapeOutside {
    var shape = css.ShapeOutside{};
    const kind = m.node.text;
    var r = ShapeReader{ .b = b, .s = s, .items = items };
    if (std.ascii.eqlIgnoreCase(kind, "inset")) {
        shape.kind = .inset;
        var list: [4]css.LengthPercentage = undefined;
        var n: usize = 0;
        while (n < 4) : (n += 1) list[n] = (try r.lp()) orelse break;
        shape.lengths = fourSides(list[0..n]);
        if (r.take("round")) {
            shape.round = try roundCorners(&r);
            shape.round_given = true;
        }
    } else if (std.ascii.eqlIgnoreCase(kind, "rect") or std.ascii.eqlIgnoreCase(kind, "xywh")) {
        shape.kind = .inset;
        var list: [4]?css.LengthPercentage = .{ null, null, null, null };
        for (&list) |*v| {
            if (r.take("auto")) continue;
            v.* = try r.lp();
        }
        const zero = css.LengthPercentage{ .kind = .percentage };
        if (std.ascii.eqlIgnoreCase(kind, "rect")) {
            shape.lengths = .{
                list[0] orelse zero,
                if (list[1]) |v| try fromFarEdge(b, v) else zero,
                if (list[2]) |v| try fromFarEdge(b, v) else zero,
                list[3] orelse zero,
            };
        } else {
            const x = list[0] orelse zero;
            const y = list[1] orelse zero;
            shape.lengths = .{ y, try hundredLess(b, x, list[2] orelse zero), try hundredLess(b, y, list[3] orelse zero), x };
        }
        if (r.take("round")) {
            shape.round = try roundCorners(&r);
            shape.round_given = true;
        }
    } else if (std.ascii.eqlIgnoreCase(kind, "circle") or std.ascii.eqlIgnoreCase(kind, "ellipse")) {
        const ellipse = std.ascii.eqlIgnoreCase(kind, "ellipse");
        shape.kind = if (ellipse) .ellipse else .circle;
        if (try shapeRadius(&r, &shape, 0)) {
            if (ellipse) _ = try shapeRadius(&r, &shape, 1);
        }
        if (r.take("at")) {
            shape.at = try r.position();
            shape.at_given = true;
        }
    } else if (std.ascii.eqlIgnoreCase(kind, "polygon")) {
        shape.kind = .polygon;
        if (r.take("evenodd")) {
            shape.fill_rule = .evenodd;
        } else _ = r.take("nonzero");
        if (r.take("round")) shape.lengths[0] = (try r.lp()) orelse .{};
        _ = r.separator();
        // In memory, not on the stack: a program's stack is 32 KB. As
        // many points as are written (since 1.43; 128 before), the room
        // doubled as they come.
        var points = b.context.memory.alloc(css.LengthPercentage, 256) orelse return error.OutOfMemory;
        defer b.context.memory.free(css.LengthPercentage, points);
        var n: usize = 0;
        while (true) {
            if (n + 2 > points.len) {
                const more = b.context.memory.alloc(css.LengthPercentage, points.len * 2) orelse return error.OutOfMemory;
                @memcpy(more[0..n], points[0..n]);
                b.context.memory.free(css.LengthPercentage, points);
                points = more;
            }
            const x = (try r.lp()) orelse break;
            const y = (try r.lp()) orelse break;
            points[n] = x;
            points[n + 1] = y;
            n += 2;
            if (!r.separator()) break;
        }
        shape.point_count = @intCast(n / 2);
        shape.points = if (n == 0) null else try keepSlice(b, css.LengthPercentage, points[0..n]);
    } else if (std.ascii.eqlIgnoreCase(kind, "path")) {
        shape.kind = .path;
        fillRule(&r, &shape);
        if (r.value()) |v| shape.path = try keep(b, s.values.string(token(s, v).value));
    } else if (std.ascii.eqlIgnoreCase(kind, "shape")) {
        shape.kind = .shape;
        fillRule(&r, &shape);
        if (r.take("from")) {
            const from = try r.position();
            shape.point_count = 1;
            shape.points = try keepSlice(b, css.LengthPercentage, &from);
        }
        _ = r.separator();
        const commands = b.context.memory.alloc(css.ShapeCommand, 128) orelse return error.OutOfMemory;
        defer b.context.memory.free(css.ShapeCommand, commands);
        const n = try shapeCommands(&r, commands);
        shape.command_count = @intCast(n);
        shape.commands = if (n == 0) null else try keepSlice(b, css.ShapeCommand, commands[0..n]);
    }
    return shape;
}

// --- registered custom properties ---------------------------------------------------

/// A registered custom property's value as it computes (CSS Properties
/// and Values 1, "Calculation of Computed Values"), written into `out`
/// from the matches of its syntax: a length in pixels; an angle, a time
/// and a resolution in their canonical units; a number worked out, an
/// integer rounded; a percentage as it is; a length-percentage as one of
/// the two or their sum in `calc()`; a colour computed and written as
/// CSS Color 4 writes one, but `currentcolor` and a colour made from it
/// kept as Chrome keeps them (1.29: `currentcolor`,
/// `color-mix(in srgb, currentcolor, rgb(255, 0, 0))`). Keywords, names,
/// strings, addresses and pictures are written as they are. A list's
/// items are a space apart, or a comma and a space; a function's
/// arguments as its grammar separates them.
pub fn registeredText(b: *Builder, s: Source, out: *std.Io.Writer) serialize.Error!void {
    var w = RegisteredWriter{ .b = b, .s = s, .out = out };
    try w.range(0, s.matches.len);
}

const RegisteredWriter = struct {
    b: *Builder,
    s: Source,
    out: *std.Io.Writer,
    last: enum { nothing, separator, value } = .nothing,

    fn space(w: *RegisteredWriter) serialize.Error!void {
        if (w.last == .value) try w.out.writeByte(' ');
        w.last = .value;
    }

    /// The matches from `from` to `to`, each at its level.
    fn range(w: *RegisteredWriter, from: usize, to: usize) serialize.Error!void {
        var i = from;
        while (i < to) {
            const m = w.s.matches[i];
            try w.one(i);
            i += 1 + switch (m.role) {
                .function, .property, .group, .part => m.inner,
                else => 0,
            };
        }
    }

    fn one(w: *RegisteredWriter, i: usize) serialize.Error!void {
        const m = w.s.matches[i];
        switch (m.role) {
            .leaf => {
                try w.space();
                try w.leaf(m);
            },
            .separator => {
                const comma = m.node.kind == .repeat or m.node.text[0] == ',';
                try w.out.writeAll(if (comma) ", " else " / ");
                w.last = .separator;
            },
            .function => {
                try w.space();
                try w.out.writeAll(m.node.text);
                try w.out.writeByte('(');
                w.last = .nothing;
                try w.range(i + 1, i + 1 + m.inner);
                try w.out.writeByte(')');
                w.last = .value;
            },
            .property, .group, .part => try w.range(i + 1, i + 1 + m.inner),
        }
    }

    fn leaf(w: *RegisteredWriter, m: Match) serialize.Error!void {
        const b = w.b;
        const s = w.s;
        const out = w.out;
        const as_written = syntax.Range{ .start = m.start, .end = m.end };
        if (m.node.kind != .basic) return serialize.sourceText(out, s.values, as_written);
        const env = b.environment();
        switch (m.node.basic) {
            .length => {
                try values_module.writeNumber(out, try pixels(b, s, m, &env));
                try out.writeAll("px");
            },
            .percentage => {
                try values_module.writeNumber(out, if (m.is_calc) try percentIn(b, s, m, &env) else token(s, m).number);
                try out.writeByte('%');
            },
            .length_percentage => try writeLengthPercentage(out, try lengthPercentageIn(b, s, m, &env)),
            .number, .integer => try values_module.writeNumber(out, try numberIn(b, s, m, &env)),
            .angle => {
                try values_module.writeNumber(out, try angleIn(b, s, m, &env));
                try out.writeAll("deg");
            },
            .time, .frequency, .resolution, .flex => {
                const base: values_module.Base = switch (m.node.basic) {
                    .time => .time,
                    .frequency => .frequency,
                    .resolution => .resolution,
                    else => .flex,
                };
                try values_module.writeDimension(out, try canonicalIn(b, s, m, &env), Unit.canonical(base));
            },
            .colour => {
                // `currentcolor`, and a colour made from it, kept as
                // Chrome 158 keeps them (1.29).
                const c = try colourOf(b, s, m);
                if (c.current) return out.writeAll("currentcolor");
                if (c.via_current) {
                    if (b.context.kept) |kept| if (kept.made.of(c.made)) |made| return out.writeAll(made.text);
                    const context = b.colourContext(&env);
                    return serialize.computedColour(out, b.context.memory, s.values, m.start, &context);
                }
                const plain = toColour(c);
                try serialize.colourValue(out, null, &plain);
            },
            .string => try serialize.string(out, s.values.string(token(s, m).value)),
            .url => try serialize.url(out, grammar.urlText(s.values, m.start)),
            else => try serialize.sourceText(out, s.values, as_written),
        }
    }
};

/// A dimension in its canonical unit (seconds, dots per pixel ...), a
/// math function's worked out.
fn canonicalIn(b: *Builder, s: Source, m: Match, env: *const calc.Environment) Error!f64 {
    if (m.is_calc) {
        var scratch: calc.Tree = .{};
        defer scratch.deinit(b.context.memory);
        const root = calc.simplify(&s.store.tree, m.payload, &scratch, b.context.memory, .{ .environment = env }) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            error.Complex => return 0,
        };
        const n = calc.numeric(&scratch, root) orelse return 0;
        return std.math.clamp(if (std.math.isNan(n.number)) 0 else n.number, m.node.low, m.node.high);
    }
    const t = token(s, m);
    if (t.kind != .dimension) return t.number;
    const unit = values_module.unitOf(s.values.string(t.value)) orelse return t.number;
    return t.number * (Unit.canonicalFactor(unit) orelse 1);
}

/// A length-percentage as its computed value: a length in pixels, a
/// percentage, their sum as `calc()` (the percentage first), or the
/// calculation as it is left.
pub fn writeLengthPercentage(out: *std.Io.Writer, lp: css.LengthPercentage) serialize.Error!void {
    switch (lp.kind) {
        .length => {
            try values_module.writeNumber(out, lp.px);
            try out.writeAll("px");
        },
        .percentage => {
            try values_module.writeNumber(out, lp.percent);
            try out.writeByte('%');
        },
        .both => {
            try out.writeAll("calc(");
            try values_module.writeNumber(out, lp.percent);
            try out.writeByte('%');
            const negative = lp.px < 0 or (lp.px == 0 and std.math.signbit(lp.px));
            try out.writeAll(if (negative) " - " else " + ");
            try values_module.writeNumber(out, if (negative) -lp.px else lp.px);
            try out.writeAll("px)");
        },
        .expression => {
            const e: *const Expression = @ptrCast(@alignCast(lp.expression.?));
            try calc.write(out, &e.tree, e.root);
        },
    }
}

// --- tests ---------------------------------------------------------------------------

const testing = std.testing;
const test_memory = memory_module.test_memory;

/// A test's arena: what a style keeps, given back at the end.
const TestArena = struct {
    arena: std.heap.ArenaAllocator,

    fn memory(t: *TestArena) Memory {
        return .{ .context = t, .allocFn = alloc, .freeFn = free, .sorter = test_memory.sorter };
    }

    fn alloc(context: ?*anyopaque, bytes: usize) ?[*]align(8) u8 {
        const t: *TestArena = @ptrCast(@alignCast(context.?));
        const slice = t.arena.allocator().alignedAlloc(u8, .@"8", bytes) catch return null;
        return slice.ptr;
    }

    fn free(context: ?*anyopaque, block: [*]align(8) u8, bytes: usize) void {
        _ = context;
        _ = block;
        _ = bytes;
    }
};

/// One declaration applied to a builder.
fn applyText(b: *Builder, name: []const u8, text: []const u8) !void {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    var store: grammar.Store = .{};
    defer store.deinit(test_memory);
    var out: memory_module.List(properties.Declaration) = .{};
    defer out.deinit(test_memory);
    try testing.expect(try properties.parse(test_memory, &values, &store, properties.lookup(name).?, values.all(), false, &out));
    for (out.items()) |declaration| switch (declaration.value) {
        .matches => |run| try b.apply(declaration.property, .{ .values = &values, .store = &store, .matches = store.matches.items()[run.start..][0..run.count] }),
        .initial => b.reset(declaration.property),
        .wide => |wide| switch (wide) {
            .inherit => b.inherit(declaration.property),
            else => b.reset(declaration.property),
        },
        .pending => {},
    };
}

test "grid values computed (1.10): tracks with names and repeats, areas, lines and the shorthands" {
    var arena = TestArena{ .arena = std.heap.ArenaAllocator.init(testing.allocator) };
    defer arena.arena.deinit();
    const context = Context{ .memory = arena.memory() };
    var b = Builder.init(&context);
    try applyText(&b, "grid-template", "[top] \"a a b\" 40px [mid] \"c . b\" [bottom] / 1fr [x] minmax(10px, 20%)");
    const rows = b.grid.template_rows;
    try testing.expectEqual(css.TrackListKind.tracks, rows.kind);
    const r = rows.items.?[0..rows.count];
    try testing.expectEqual(@as(usize, 5), r.len);
    try testing.expectEqualStrings("top", std.mem.span(r[0].names.?[0]));
    try testing.expectEqual(@as(f32, 40), r[1].size.min.value.px);
    try testing.expectEqualStrings("mid", std.mem.span(r[2].names.?[0]));
    try testing.expectEqual(css.TrackBreadthKind.auto, r[3].size.min.kind);
    try testing.expectEqualStrings("bottom", std.mem.span(r[4].names.?[0]));
    const columns = b.grid.template_columns.items.?[0..b.grid.template_columns.count];
    try testing.expectEqual(@as(usize, 3), columns.len);
    try testing.expectEqual(css.TrackBreadthKind.flex, columns[0].size.max.kind);
    try testing.expectEqual(@as(f32, 1), columns[0].size.max.fr);
    try testing.expectEqualStrings("x", std.mem.span(columns[1].names.?[0]));
    try testing.expectEqual(css.TrackSizeKind.minmax, columns[2].size.kind);
    try testing.expectEqual(@as(f32, 20), columns[2].size.max.value.percent);
    const areas = b.grid.template_areas;
    try testing.expectEqual(@as(u32, 2), areas.rows);
    try testing.expectEqual(@as(u32, 3), areas.columns);
    const list = areas.areas.?[0..areas.count];
    try testing.expectEqual(@as(usize, 3), list.len);
    try testing.expectEqualStrings("a", std.mem.span(list[0].name));
    try testing.expectEqual([4]u32{ 1, 2, 1, 3 }, [4]u32{ list[0].row_start, list[0].row_end, list[0].column_start, list[0].column_end });
    try testing.expectEqualStrings("b", std.mem.span(list[1].name));
    try testing.expectEqual([4]u32{ 1, 3, 3, 4 }, [4]u32{ list[1].row_start, list[1].row_end, list[1].column_start, list[1].column_end });
    try testing.expectEqual([4]u32{ 2, 3, 1, 2 }, [4]u32{ list[2].row_start, list[2].row_end, list[2].column_start, list[2].column_end });

    try applyText(&b, "grid-template-columns", "repeat(2, [x] 10px) repeat(auto-fit, 5em)");
    const repeats = b.grid.template_columns.items.?[0..b.grid.template_columns.count];
    try testing.expectEqual(@as(usize, 7), repeats.len);
    try testing.expectEqual(css.TrackItemKind.repeat, repeats[0].kind);
    try testing.expectEqual(@as(u32, 2), repeats[0].times);
    try testing.expectEqual(css.TrackItemKind.repeat_end, repeats[3].kind);
    try testing.expectEqual(css.RepeatKind.auto_fit, repeats[4].repeat);
    try testing.expectEqual(@as(f32, 80), repeats[5].size.min.value.px);

    // Two names of one line are one line's (`"a" [b] [c] "d"`).
    try applyText(&b, "grid-template", "\"a\" [b] [c] \"d\"");
    const joined_rows = b.grid.template_rows.items.?[0..b.grid.template_rows.count];
    try testing.expectEqual(@as(usize, 3), joined_rows.len);
    try testing.expectEqual(@as(u32, 2), joined_rows[1].name_count);

    try applyText(&b, "grid-area", "a / 2 x / span 3");
    try testing.expectEqual(css.GridLineKind.line, b.grid.row_start.kind);
    try testing.expectEqualStrings("a", std.mem.span(b.grid.row_start.name.?));
    try testing.expectEqual(@as(i32, 0), b.grid.row_start.number);
    try testing.expectEqual(@as(i32, 2), b.grid.column_start.number);
    try testing.expectEqual(css.GridLineKind.span, b.grid.row_end.kind);
    try testing.expectEqual(@as(i32, 3), b.grid.row_end.number);
    // A column's end left out is its start only where that is a name alone.
    try testing.expectEqual(css.GridLineKind.auto, b.grid.column_end.kind);
    try applyText(&b, "grid-column", "side");
    try testing.expectEqualStrings("side", std.mem.span(b.grid.column_end.name.?));

    try applyText(&b, "grid", "auto-flow dense 30px / 100px");
    try testing.expect(!b.grid.auto_flow_column and b.grid.auto_flow_dense);
    try testing.expectEqual(@as(u32, 1), b.grid.auto_row_count);
    try testing.expectEqual(@as(f32, 30), b.grid.auto_rows.?[0].min.value.px);
    try testing.expectEqual(css.TrackListKind.none, b.grid.template_rows.kind);
    try testing.expectEqual(@as(u32, 0), b.grid.template_areas.rows);
    try applyText(&b, "grid", "none / auto-flow 1fr");
    try testing.expect(b.grid.auto_flow_column and !b.grid.auto_flow_dense);

    // `place-items` and its kin copy their first value where they have
    // one alone.
    try applyText(&b, "place-items", "start");
    try testing.expectEqual(css.AlignKind.start, b.layout.align_items.kind);
    try testing.expectEqual(css.AlignKind.start, b.layout.justify_items.kind);
    try applyText(&b, "place-self", "end center");
    try testing.expectEqual(css.AlignKind.end, b.layout.align_self.kind);
    try testing.expectEqual(css.AlignKind.center, b.layout.justify_self.kind);

    try applyText(&b, "grid-template-columns", "subgrid [a] [] repeat(auto-fill, [b])");
    const sub = b.grid.template_columns;
    try testing.expectEqual(css.TrackListKind.subgrid, sub.kind);
    try testing.expectEqual(@as(u32, 5), sub.count);
    try testing.expectEqual(@as(u32, 0), sub.items.?[1].name_count);
    try testing.expectEqual(css.RepeatKind.auto_fill, sub.items.?[2].repeat);
}

test "UI values computed (1.11): fields, the caret, the pointer and scrolling" {
    var arena = TestArena{ .arena = std.heap.ArenaAllocator.init(testing.allocator) };
    defer arena.arena.deinit();
    const context = Context{ .memory = arena.memory() };
    var b = Builder.init(&context);
    try applyText(&b, "appearance", "menulist-button");
    try testing.expectEqual(css.Appearance.menulist_button, b.ui.appearance);
    try applyText(&b, "-webkit-appearance", "none");
    try testing.expectEqual(css.Appearance.none, b.ui.appearance);
    try applyText(&b, "accent-color", "red");
    try testing.expect(!b.ui.accent_color_auto);
    try testing.expectEqual(@as(u32, 0xFFFF0000), b.ui.accent_color.argb);
    try applyText(&b, "caret-color", "currentcolor blue");
    try testing.expect(!b.ui.caret_color_auto and b.ui.caret_color.current);
    try testing.expect(!b.ui.caret_text_auto);
    try testing.expectEqual(@as(u32, 0xFF0000FF), b.ui.caret_text.argb);
    // No `caret` shorthand since 1.44: Chrome 159 reads none.
    try applyText(&b, "caret-shape", "block");
    try applyText(&b, "caret-animation", "manual");
    try applyText(&b, "caret-color", "auto");
    try testing.expectEqual(css.CaretShape.block, b.ui.caret_shape);
    try testing.expectEqual(css.CaretAnimation.manual, b.ui.caret_animation);
    try testing.expect(b.ui.caret_color_auto);
    try applyText(&b, "cursor", "url(a.png) 3 4, image-set(\"b.png\" 1x, \"c.png\" 2x), text");
    try testing.expectEqual(css.Cursor.text, b.ui.cursor);
    try testing.expectEqual(@as(u32, 2), b.ui.cursor_image_count);
    const images = b.ui.cursor_images.?[0..2];
    try testing.expect(images[0].hotspot and images[0].x == 3 and images[0].y == 4);
    try testing.expectEqual(css.ImageKind.url, images[0].image.kind);
    try testing.expect(!images[1].hotspot);
    try testing.expectEqual(@as(u32, 2), images[1].image.option_count);
    try applyText(&b, "cursor", "not-allowed");
    try testing.expectEqual(css.Cursor.not_allowed, b.ui.cursor);
    try testing.expectEqual(@as(u32, 0), b.ui.cursor_image_count);
    try applyText(&b, "touch-action", "pan-y pinch-zoom");
    try testing.expectEqual(css.CSSTA_PAN_Y | css.CSSTA_PINCH_ZOOM, b.ui.touch_action);
    try applyText(&b, "overscroll-behavior", "contain none");
    try testing.expectEqual([2]css.Overscroll{ .contain, .none }, b.ui.overscroll_behavior);
    try applyText(&b, "scroll-snap-type", "y mandatory");
    try testing.expectEqual(css.SnapAxis.y, b.ui.scroll_snap_type);
    try testing.expect(b.ui.scroll_snap_mandatory);
    try applyText(&b, "scroll-snap-align", "center");
    try testing.expectEqual([2]css.SnapAlign{ .center, .center }, b.ui.scroll_snap_align);
    try applyText(&b, "scroll-snap-align", "start end");
    try testing.expectEqual([2]css.SnapAlign{ .start, .end }, b.ui.scroll_snap_align);
    try applyText(&b, "scroll-padding", "10px auto 5%");
    try testing.expect(!b.ui.scroll_padding_auto[0] and b.ui.scroll_padding_auto[1] and !b.ui.scroll_padding_auto[2] and b.ui.scroll_padding_auto[3]);
    try testing.expectEqual(@as(f32, 10), b.ui.scroll_padding[0].px);
    try testing.expectEqual(@as(f32, 5), b.ui.scroll_padding[2].percent);
    try applyText(&b, "scroll-margin", "1em 2px");
    try testing.expectEqual([4]f32{ 16, 2, 16, 2 }, b.ui.scroll_margin);
    try applyText(&b, "scroll-behavior", "smooth");
    try testing.expectEqual(css.ScrollBehavior.smooth, b.ui.scroll_behavior);
    try applyText(&b, "overflow-anchor", "none");
    try testing.expect(b.ui.overflow_anchor_none);
    try applyText(&b, "user-select", "none");
    try testing.expectEqual(css.UserSelect.none, b.ui.user_select);
    try applyText(&b, "field-sizing", "content");
    try testing.expectEqual(css.FieldSizing.content, b.ui.field_sizing);
}

test "values computed" {
    var arena = TestArena{ .arena = std.heap.ArenaAllocator.init(testing.allocator) };
    defer arena.arena.deinit();
    const context = Context{ .memory = arena.memory() };
    var b = Builder.init(&context);
    try applyText(&b, "font-size", "20px");
    try testing.expectEqual(@as(f32, 20), b.font.size);
    try applyText(&b, "margin", "1em auto 10% calc(10% + 2em)");
    try testing.expectEqual(css.Size{ .kind = .length_percentage, .value = .{ .px = 20 } }, b.edges.margin[0]);
    try testing.expectEqual(css.SizeKind.auto, b.edges.margin[1].kind);
    try testing.expectEqual(css.LengthKind.percentage, b.edges.margin[2].value.kind);
    try testing.expectEqual(css.LengthPercentage{ .px = 40, .percent = 10, .kind = .both }, b.edges.margin[3].value);
    try applyText(&b, "font-weight", "bolder");
    try testing.expectEqual(@as(f32, 700), b.font.weight);
    try applyText(&b, "display", "inline-block");
    try testing.expectEqual(css.Display{ .outside = .@"inline", .inside = .flow_root }, b.box.display);
    try applyText(&b, "display", "list-item");
    try testing.expectEqual(css.Display{ .outside = .block, .list_item = true }, b.box.display);
    try applyText(&b, "color", "red");
    try testing.expectEqual(@as(u32, 0xFFFF0000), b.text.color.argb);
    try applyText(&b, "border", "2.5px solid currentcolor");
    try applyText(&b, "border-left-style", "none");
    try b.finish();
    try testing.expectEqual(@as(f32, 2), b.edges.border_width[0]);
    try testing.expectEqual(@as(f32, 0), b.edges.border_width[3]);
    try testing.expectEqual(@as(u32, 0xFFFF0000), b.edges.border_color[0].argb);
    try applyText(&b, "font-family", "\"Helvetica Neue\", Arial  Black, sans-serif");
    try testing.expectEqual(@as(u32, 3), b.font.family_count);
    try testing.expectEqualStrings("Arial Black", std.mem.span(b.font.families[1].name));
    try testing.expectEqual(css.Generic.sans_serif, b.font.families[2].generic);
    try applyText(&b, "line-height", "150%");
    try testing.expectEqual(css.LineHeight{ .kind = .length, .value = 30 }, b.font.line_height);
    try applyText(&b, "width", "min(10%, 3em)");
    try testing.expectEqual(css.LengthKind.expression, b.box.width.value.kind);
    try testing.expectEqual(@as(f64, 60), calcValue(b.box.width.value.expression.?, 1000, test_memory));
    try testing.expectEqual(@as(f64, 5), calcValue(b.box.width.value.expression.?, 50, test_memory));
    try applyText(&b, "counter-reset", "a b 3 reversed(c)");
    try testing.expectEqual(@as(u32, 3), b.generated.reset_count);
    try testing.expectEqual(@as(i32, 3), b.generated.counter_reset.?[1].value);
    try testing.expect(b.generated.counter_reset.?[2].reversed);
    try testing.expect(!b.generated.counter_reset.?[2].value_given);
    // A quote alone is content, not `normal` (`q::before`).
    try applyText(&b, "content", "open-quote");
    try testing.expect(b.generated.content == .list);
    try testing.expectEqual(@as(u32, 1), b.generated.content_count);
    try testing.expectEqual(css.ContentKind.open_quote, b.generated.content_items.?[0].kind);
    try applyText(&b, "content", "none");
    try testing.expect(b.generated.content == .none);
    try applyText(&b, "content", "normal");
    try testing.expect(b.generated.content == .normal);
    try applyText(&b, "opacity", "150%");
    try testing.expectEqual(@as(f32, 1), b.box.opacity);
    try applyText(&b, "transform-origin", "top left");
    try testing.expectEqual(css.LengthKind.percentage, b.box.transform_origin.x.kind);
    try testing.expectEqual(@as(f32, 0), b.box.transform_origin.y.percent);
    b.inherit(properties.id("width"));
    try testing.expectEqual(css.SizeKind.auto, b.box.width.kind);
}

test "image-set(): each choice's picture, resolution and type, the type in a choice of a resolution too" {
    var arena = TestArena{ .arena = std.heap.ArenaAllocator.init(testing.allocator) };
    defer arena.arena.deinit();
    const context = Context{ .memory = arena.memory() };
    var b = Builder.init(&context);
    try applyText(&b, "background-image", "image-set(url(a.png) 2x type('image/png'), 'b.avif' 1x type(\"image/avif\"), linear-gradient(red, blue) 96dpi, url(c.png) type('image/jxl'))");
    const set = b.effects.background_images.?[0];
    try testing.expectEqual(css.ImageKind.image_set, set.kind);
    try testing.expectEqual(@as(u32, 4), set.option_count);
    const o = set.options.?;
    try testing.expectEqualStrings("a.png", std.mem.span(o[0].image.url.?));
    try testing.expectEqual(@as(f32, 2), o[0].resolution);
    try testing.expectEqualStrings("image/png", std.mem.span(o[0].type.?));
    try testing.expectEqualStrings("b.avif", std.mem.span(o[1].image.url.?));
    try testing.expectEqualStrings("image/avif", std.mem.span(o[1].type.?));
    try testing.expectEqual(css.ImageKind.gradient, o[2].image.kind);
    try testing.expectEqual(@as(f32, 1), o[2].resolution);
    try testing.expect(o[2].type == null);
    try testing.expectEqual(@as(f32, 1), o[3].resolution);
    try testing.expectEqualStrings("image/jxl", std.mem.span(o[3].type.?));
}

test "a child inherits" {
    var arena = TestArena{ .arena = std.heap.ArenaAllocator.init(testing.allocator) };
    defer arena.arena.deinit();
    const root_context = Context{ .memory = arena.memory() };
    var root = Builder.init(&root_context);
    try applyText(&root, "font-size", "10px");
    try applyText(&root, "color", "blue");
    try applyText(&root, "fill", "currentcolor");
    try root.finish();
    const style = css.Style{
        .font = &root.font,
        .text = &root.text,
        .list = &root.list,
        .painting = &root.painting,
        .box = &root.box,
        .edges = &root.edges,
        .position = &root.position,
        .background = &root.background,
        .shape = &root.shape,
        .generated = &root.generated,
        .custom = &.{},
        .layout = &root.layout,
    };
    const child_context = Context{ .memory = arena.memory(), .parent = &style, .root = &style };
    var child = Builder.init(&child_context);
    try applyText(&child, "font-size", "2em");
    try testing.expectEqual(@as(f32, 20), child.font.size);
    try applyText(&child, "color", "lime");
    try applyText(&child, "padding-left", "2rem");
    try child.finish();
    try testing.expectEqual(@as(f32, 20), child.edges.padding[3].px);
    // fill: currentcolor, inherited, is the child's own colour.
    try testing.expectEqual(@as(u32, 0xFF00FF00), child.painting.fill.colour.argb);
    try applyText(&child, "margin-top", "inherit");
    try testing.expectEqual(css.SizeKind.length_percentage, child.edges.margin[0].kind);
}

/// A builder's groups as a style, for a child to inherit from.
fn styleOfBuilder(b: *Builder) css.Style {
    return .{
        .font = &b.font,
        .text = &b.text,
        .list = &b.list,
        .painting = &b.painting,
        .box = &b.box,
        .edges = &b.edges,
        .position = &b.position,
        .background = &b.background,
        .shape = &b.shape,
        .generated = &b.generated,
        .custom = &.{},
        .layout = &b.layout,
    };
}

/// An element's font size, its family and size given as the cascade
/// gives them - the family first, then the size, then settled.
fn sizeIn(context: *const Context, family: ?[]const u8, size: ?[]const u8) !Builder {
    var b = Builder.init(context);
    if (family) |f| try applyText(&b, "font-family", f);
    if (size) |s| try applyText(&b, "font-size", s);
    b.settleFontSize();
    return b;
}

test "monospace alone: 13 pixels where the size is the browser's, kept where the page set one (E27)" {
    var arena = TestArena{ .arena = std.heap.ArenaAllocator.init(testing.allocator) };
    defer arena.arena.deinit();
    const memory = arena.memory();
    const root_context = Context{ .memory = memory };
    var root = try sizeIn(&root_context, null, null);
    try testing.expectEqual(@as(f32, 16), root.font.size);
    const page = styleOfBuilder(&root);
    const in_page = Context{ .memory = memory, .parent = &page, .root = &page };

    // <pre>: the family alone, the size taken: medium for monospace.
    var pre = try sizeIn(&in_page, "monospace", null);
    try testing.expectEqual(@as(f32, 13), pre.font.size);
    // Given in em: in proportion, then scaled; a keyword: the monospace
    // row of the table.
    try testing.expectEqual(@as(f32, 13), (try sizeIn(&in_page, "monospace", "1em")).font.size);
    try testing.expectEqual(@as(f32, 12), (try sizeIn(&in_page, "monospace", "small")).font.size);
    try testing.expectEqual(@as(f32, 13), (try sizeIn(&in_page, "monospace", "initial")).font.size);
    try testing.expectEqual(@as(f32, 13), (try sizeIn(&in_page, "monospace", "100%")).font.size);
    // The root's line, `normal`: 19.2 pixels, and so 15.6.
    try testing.expectEqual(@as(f32, 15.6), (try sizeIn(&in_page, "monospace", "1rlh")).font.size);
    // Absolute: as given - a length in pixels, `rem`, and a calculation
    // even of `em`, as Blink has them.
    try testing.expectEqual(@as(f32, 16), (try sizeIn(&in_page, "monospace", "16px")).font.size);
    try testing.expectEqual(@as(f32, 16), (try sizeIn(&in_page, "monospace", "1rem")).font.size);
    try testing.expectEqual(@as(f32, 18), (try sizeIn(&in_page, "monospace", "calc(1em + 2px)")).font.size);
    try testing.expectEqual(@as(f32, 12), (try sizeIn(&in_page, "monospace", "calc(10px + 2px)")).font.size);
    // Not alone: the page's medium.
    try testing.expectEqual(@as(f32, 16), (try sizeIn(&in_page, "monospace, monospace", null)).font.size);
    try testing.expectEqual(@as(f32, 16), (try sizeIn(&in_page, "Courier, monospace", null)).font.size);
    try testing.expectEqual(@as(f32, 13), (try sizeIn(&in_page, null, "small")).font.size);

    // Inside <pre>: twice its size in em, and another family back at 16.
    const pre_style = styleOfBuilder(&pre);
    const in_pre = Context{ .memory = memory, .parent = &pre_style, .root = &page };
    try testing.expectEqual(@as(f32, 26), (try sizeIn(&in_pre, null, "2em")).font.size);
    try testing.expectEqual(@as(f32, 15.6), (try sizeIn(&in_pre, null, "larger")).font.size);
    try testing.expectEqual(@as(f32, 16), (try sizeIn(&in_pre, "serif", null)).font.size);
    try testing.expectEqual(@as(f32, 16), (try sizeIn(&in_pre, "serif", "1em")).font.size);

    // A page that sets its size in pixels keeps it in monospace too.
    var sized = try sizeIn(&root_context, null, "20px");
    const sized_style = styleOfBuilder(&sized);
    const in_sized = Context{ .memory = memory, .parent = &sized_style, .root = &sized_style };
    try testing.expectEqual(@as(f32, 20), (try sizeIn(&in_sized, "monospace", null)).font.size);
    try testing.expectEqual(@as(f32, 20), (try sizeIn(&in_sized, "monospace", "1em")).font.size);

    // The root in monospace, another monospace medium, quirks mode's
    // table, and a medium past the tables.
    try testing.expectEqual(@as(f32, 13), (try sizeIn(&root_context, "monospace", null)).font.size);
    const fifteen = Context{ .memory = memory, .monospace = 15, .parent = &page, .root = &page };
    try testing.expectEqual(@as(f32, 15), (try sizeIn(&fifteen, "monospace", null)).font.size);
    const quirky = Context{ .memory = memory, .quirks = true, .parent = &page, .root = &page };
    try testing.expectEqual(@as(f32, 10), (try sizeIn(&quirky, "monospace", "small")).font.size);
    try testing.expectEqual(@as(f32, 13), (try sizeIn(&quirky, null, "small")).font.size);
    const twenty = Context{ .memory = memory, .medium = 20 };
    try testing.expectEqual(@as(f32, 12), (try sizeIn(&twenty, null, "xx-small")).font.size);
    try testing.expectEqual(@as(f32, 40), (try sizeIn(&twenty, null, "xx-large")).font.size);
    const eight = Context{ .memory = memory, .medium = 8 };
    try testing.expectEqual(@as(f32, 6), (try sizeIn(&eight, null, "xx-small")).font.size);
}

test "containment computed (1.15): contain, content-visibility, contain-intrinsic-size, containers" {
    var arena = TestArena{ .arena = std.heap.ArenaAllocator.init(testing.allocator) };
    defer arena.arena.deinit();
    const context = Context{ .memory = arena.memory() };
    var b = Builder.init(&context);
    try applyText(&b, "contain", "strict");
    try testing.expectEqual(css.CSSCN_SIZE | css.CSSCN_LAYOUT | css.CSSCN_STYLE | css.CSSCN_PAINT, b.containment.contain);
    try applyText(&b, "contain", "content");
    try testing.expectEqual(css.CSSCN_LAYOUT | css.CSSCN_STYLE | css.CSSCN_PAINT, b.containment.contain);
    try applyText(&b, "contain", "paint inline-size");
    try testing.expectEqual(css.CSSCN_INLINE_SIZE | css.CSSCN_PAINT, b.containment.contain);
    try applyText(&b, "contain", "none");
    try testing.expectEqual(@as(u32, 0), b.containment.contain);
    try applyText(&b, "content-visibility", "auto");
    try testing.expectEqual(css.ContentVisibility.auto, b.containment.content_visibility);
    try applyText(&b, "contain-intrinsic-size", "auto 10px none");
    try testing.expectEqual(css.IntrinsicSize{ .auto = true, .none = false, .length = 10 }, b.containment.intrinsic_width);
    try testing.expectEqual(css.IntrinsicSize{ .auto = false, .none = true, .length = 0 }, b.containment.intrinsic_height);
    try applyText(&b, "contain-intrinsic-size", "2em");
    try testing.expectEqual(css.IntrinsicSize{ .none = false, .length = 32 }, b.containment.intrinsic_height);
    try applyText(&b, "container", "card side / inline-size");
    try testing.expectEqual(css.ContainerType.inline_size, b.containment.container_type);
    try testing.expectEqual(@as(u32, 2), b.containment.container_name_count);
    try testing.expectEqualStrings("side", std.mem.span(b.containment.container_names.?[1]));
    try applyText(&b, "container", "none");
    try testing.expectEqual(css.ContainerType.normal, b.containment.container_type);
    try testing.expectEqual(@as(u32, 0), b.containment.container_name_count);
}

test "columns computed (1.16): counts, widths, rules, spans, breaks, widows and orphans" {
    var arena = TestArena{ .arena = std.heap.ArenaAllocator.init(testing.allocator) };
    defer arena.arena.deinit();
    const context = Context{ .memory = arena.memory() };
    var b = Builder.init(&context);
    try testing.expectEqual(@as(u32, 0), b.columns.count);
    try testing.expect(b.columns.width_auto);
    try applyText(&b, "columns", "3 10em");
    try testing.expectEqual(@as(u32, 3), b.columns.count);
    try testing.expect(!b.columns.width_auto);
    try testing.expectEqual(@as(f32, 160), b.columns.width);
    try applyText(&b, "columns", "auto");
    try testing.expectEqual(@as(u32, 0), b.columns.count);
    try testing.expect(b.columns.width_auto);
    try applyText(&b, "column-rule", "thin dotted red");
    try testing.expectEqual(@as(f32, 1), b.columns.rule_width);
    try testing.expectEqual(css.BorderStyle.dotted, b.columns.rule_style);
    try applyText(&b, "column-span", "all");
    try testing.expect(b.columns.span_all);
    try applyText(&b, "column-fill", "balance-all");
    try testing.expectEqual(css.ColumnFill.balance_all, b.columns.fill);
    try applyText(&b, "page-break-before", "always");
    try testing.expectEqual(css.BreakBetween.page, b.columns.break_before);
    try applyText(&b, "page-break-after", "left");
    try testing.expectEqual(css.BreakBetween.left, b.columns.break_after);
    try applyText(&b, "break-inside", "avoid-column");
    try testing.expectEqual(css.BreakInside.avoid_column, b.columns.break_inside);
    try applyText(&b, "widows", "3");
    try applyText(&b, "orphans", "4");
    try testing.expectEqual(@as(u32, 3), b.columns.widows);
    try testing.expectEqual(@as(u32, 4), b.columns.orphans);
    try applyText(&b, "-webkit-box-decoration-break", "clone");
    try testing.expect(b.columns.decoration_clone);
    // A rule with no style has no width.
    try applyText(&b, "column-rule", "5px none");
    try b.finish();
    try testing.expectEqual(@as(f32, 0), b.columns.rule_width);
}

test "animations computed (1.17): names, times, easings, timelines, ranges, transitions" {
    var arena = TestArena{ .arena = std.heap.ArenaAllocator.init(testing.allocator) };
    defer arena.arena.deinit();
    const context = Context{ .memory = arena.memory() };
    var b = Builder.init(&context);
    try testing.expectEqual(@as(u32, 0), b.animations.name_count);
    try applyText(&b, "animation", "spin 2s steps(4, jump-none) infinite alternate, none 500ms ease-in");
    const a = &b.animations;
    try testing.expectEqual(@as(u32, 2), a.name_count);
    try testing.expectEqualStrings("spin", std.mem.span(a.names.?[0].?));
    try testing.expect(a.names.?[1] == null);
    try testing.expectEqual(@as(f32, 2), a.durations.?[0]);
    try testing.expectEqual(@as(f32, 0.5), a.durations.?[1]);
    try testing.expectEqual(css.EasingKind.steps, a.easings.?[0].kind);
    try testing.expectEqual(@as(u32, 4), a.easings.?[0].steps);
    try testing.expectEqual(css.StepPosition.jump_none, a.easings.?[0].position);
    try testing.expectEqual(css.EasingKind.ease_in, a.easings.?[1].kind);
    try testing.expect(std.math.isInf(a.iterations.?[0]));
    try testing.expectEqual(@as(f32, 1), a.iterations.?[1]);
    try testing.expectEqual(css.AnimationDirection.alternate, a.directions.?[0]);
    // The shorthand's reset-only longhands stay initial.
    try testing.expectEqual(@as(u32, 0), a.timeline_count);
    try applyText(&b, "animation-timing-function", "linear(0, 0.5 25% 75%, 1)");
    const e = a.easings.?[0];
    try testing.expectEqual(css.EasingKind.stops, e.kind);
    try testing.expectEqual(@as(u32, 4), e.stop_count);
    try testing.expectEqual(@as(f32, 0.75), e.stops.?[2].input);
    try testing.expectEqual(@as(f32, 1), e.stops.?[3].input);
    try applyText(&b, "animation-timeline", "scroll(root x), view(y 10px auto), --t");
    try testing.expectEqual(css.Scroller.root, a.timelines.?[0].scroller);
    try testing.expectEqual(css.TimelineAxis.x, a.timelines.?[0].axis);
    try testing.expectEqual(css.TimelineKind.view, a.timelines.?[1].kind);
    try testing.expectEqual(@as(f32, 10), a.timelines.?[1].inset.start.length.px);
    try testing.expect(a.timelines.?[1].inset.end.auto);
    try testing.expectEqualStrings("--t", std.mem.span(a.timelines.?[2].name.?));
    try applyText(&b, "animation-range", "entry 10% exit");
    try testing.expectEqual(css.RangeName.entry, a.range_starts.?[0].name);
    try testing.expectEqual(@as(f32, 10), a.range_starts.?[0].offset.percent);
    try testing.expectEqual(css.RangeName.exit, a.range_ends.?[0].name);
    try testing.expect(!a.range_ends.?[0].given);
    try applyText(&b, "transition", "opacity 1s cubic-bezier(0.1, 0.2, 0.3, 0.4) -1s, all 2s allow-discrete");
    try testing.expectEqual(@as(u32, 2), a.transition_property_count);
    try testing.expectEqualStrings("opacity", std.mem.span(a.transition_properties.?[0].?));
    try testing.expect(a.transition_properties.?[1] == null);
    try testing.expectEqual(@as(f32, -1), a.transition_delays.?[0]);
    try testing.expectEqual(@as(f32, 0.3), a.transition_easings.?[0].x2);
    try testing.expectEqual(css.TransitionBehavior.allow_discrete, a.transition_behaviors.?[1]);
    try applyText(&b, "transition-property", "none");
    try testing.expect(a.transition_none);
    try testing.expectEqual(@as(u32, 0), a.transition_property_count);
}
