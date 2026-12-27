// SPDX-License-Identifier: MIT
//! The cascade: sheets put in order, and a tree walked through them, each
//! element answered with its computed style (the plan's §3.3).
//!
//! **The sheets** are flattened once into an index: each sheet where it
//! stands - its imports first, in the layer and under the media they name
//! -, its layers put in one order with every other sheet's of its origin
//! (CSS Cascade 5), and each complex selector of each rule filed under
//! what its subject must have - an id, a class, a name - as browsers file
//! them, so an element is matched against the rules that could match it.
//!
//! **The walk** is the caller's: `enter` an element as it is reached in
//! document order, `leave` it once its children are done. The cascade
//! keeps the open elements and the siblings before each, which is all a
//! selector looks at, and a Bloom filter of the open elements' names,
//! ids and classes that passes over most rules a descendant selector
//! cannot match. A shadow tree is walked inside its host's walk
//! (`enterShadow`): the selectors see nothing above it, and its top
//! elements inherit from its host (CSS Scoping 1, SVG 2's `use`).
//!
//! **Shadow trees from markup** (row 19, as Blink styles them). A page's
//! sheet is of a tree (`Sheet.tree`): its rules are filed apart, with
//! layers of their own, and style that tree's elements alone; the user
//! agent's and the user's style every tree. While no sheet is of a
//! shadow tree the document's rules are filed with the user agent's, and
//! an element is looked up once, as before row 19. The walk is the flat tree's:
//! each open element keeps its parent in its own tree (`Level`) - an
//! element put in a slot has the slot's host for one -, and `treeOf`
//! makes the tree the selectors read from them, a shadow tree's host
//! featureless at its top where the tree is the host's `shadow_tree`.
//! An element is matched in its own tree; as a host by its shadow
//! tree's `:host` rules; put in a slot, by the `::slotted()` rules of
//! the slot's tree and of the slots that one is put in; as a part, by
//! the `::part()` rules of its host's tree, and out through the hosts
//! that export it. Each way is a context (`Matched.context`), sorted
//! before the style attribute and the layers. The Bloom filter holds the
//! flat tree's open elements: more than any tree's ancestors, so it
//! passes over no rule that could match.
//!
//! **Each element** is cascaded as CSS Cascade 5 and 6 say: the
//! declarations that apply sorted by origin and importance, context, the
//! style attribute, layer, scope's nearness, specificity and order; for each
//! property the one on top, `revert`, `revert-layer` and `revert-rule`
//! looking further down; logical properties put on the sides the
//! element's writing mode and direction make them; custom properties
//! worked out, `var()` put in, a cycle invalid; and the values computed
//! (`computed.zig`), each group kept once (`intern.zig`).

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("memory.zig");
const Memory = memory_module.Memory;
const List = memory_module.List;
const syntax = @import("syntax.zig");
const grammar = @import("grammar.zig");
const properties = @import("properties.zig");
const computed = @import("computed.zig");
const anchors = @import("anchors.zig");
const fontrules = @import("fontrules.zig");
const counter_styles = @import("counter_styles.zig");
const custom = @import("custom.zig");
const intern = @import("intern.zig");
const element = @import("element.zig");
const sheet_module = @import("sheet.zig");
const Sheet = sheet_module.Sheet;
const Origin = sheet_module.Origin;
const selectors = @import("selectors.zig");
const media = @import("media.zig");
const values_module = @import("values.zig");
const animations = @import("animations.zig");
const interpolate = @import("interpolate.zig");
const transitions = @import("transitions.zig");
const zoom_module = @import("zoom.zig");

pub const Error = error{OutOfMemory};

const none = sheet_module.none;

const cascade_index = @import("cascade/index.zig");
const LayerNode = cascade_index.LayerNode;
const unstyled = cascade_index.unstyled;
const Buckets = cascade_index.Buckets;
const Index = cascade_index.Index;
const cascade_matching = @import("cascade/matching.zig");
const cascade_compute = @import("cascade/compute.zig");
const SharedStyles = cascade_compute.SharedStyles;
const own_context = cascade_compute.own_context;
const first_line_code = cascade_compute.first_line_code;
const first_letter_code = cascade_compute.first_letter_code;
const Allowed = cascade_compute.Allowed;
const Ranked = cascade_compute.Ranked;
pub const physicalOf = cascade_compute.physicalOf;
const cascade_custom = @import("cascade/custom.zig");
const CustomEntry = cascade_custom.CustomEntry;
const CustomMap = cascade_custom.CustomMap;
const OwnCustom = cascade_custom.OwnCustom;
const CustomMaps = cascade_custom.CustomMaps;
const CustomGroups = cascade_custom.CustomGroups;
const kept_rooms = cascade_custom.kept_rooms;
const Substituted = cascade_custom.Substituted;
const cascade_ahead = @import("cascade/ahead.zig");
pub const Helpers = cascade_ahead.Helpers;
const mergedOf = cascade_ahead.mergedOf;
const Answer = cascade_ahead.Answer;
const Gathered = cascade_ahead.Gathered;
const Job = cascade_ahead.Job;
const Worker = cascade_ahead.Worker;
pub const Ahead = cascade_ahead.Ahead;

/// What a cascade is made with, and remade with when it is reset.
pub const Settings = struct {
    /// The viewport, in CSS pixels.
    width: f64 = 1024,
    height: f64 = 768,
    /// The user prefers a dark scheme.
    dark: bool = false,
    /// Dots per CSS inch.
    dpi: f64 = 96,
    /// `medium`, in pixels.
    font_size: f64 = 16,
    /// `medium` for a text in `monospace` alone, in pixels.
    monospace_size: f64 = 13,
    palette: ?*const css.Palette = null,
    font_hook: ?*const css.FontHook = null,
    quirks: bool = false,
    /// The document's language where its root names none.
    language: []const u8 = "",
    /// The user prefers less motion: `prefers-reduced-motion: reduce`
    /// (1.17, `CSSA_ReducedMotion`).
    reduced_motion: bool = false,
    more_contrast: bool = false,
    print: bool = false,
    /// This walk only works out the look-ahead marks (`:has()` ...): no
    /// style is made.
    mark_walk: bool = false,
    /// How many walks may style ahead at once, the caller's among them
    /// (1.30, `CSSA_Workers`): no more than the helpers' cores.
    workers: u32 = 1,
};

// --- the walk -------------------------------------------------------------------------

/// Memory taken and given back in the order of the walk: the elements
/// below an element are given back when it is left.
pub const Stack = struct {
    backing: Memory,
    chunks: List([]align(8) u8) = .{},
    chunk: usize = 0,
    used: usize = 0,
    /// The size of the chunks taken: `chunk_size`, or the gathered
    /// elements' larger ones (`Gathered.piece`).
    piece: usize = chunk_size,

    const Mark = struct { chunk: usize, used: usize };
    const chunk_size = 16 * 1024;

    pub fn deinit(s: *Stack) void {
        for (s.chunks.items()) |c| s.backing.freeFn(s.backing.context, c.ptr, c.len);
        s.chunks.deinit(s.backing);
    }

    pub fn mark(s: *const Stack) Mark {
        return .{ .chunk = s.chunk, .used = s.used };
    }

    pub fn release(s: *Stack, m: Mark) void {
        s.chunk = m.chunk;
        s.used = m.used;
    }

    fn alloc(s: *Stack, comptime T: type, n: usize) Error![]T {
        if (n == 0) return &.{};
        const size = std.mem.alignForward(usize, n * @sizeOf(T), 8);
        while (true) {
            if (s.chunk < s.chunks.len) {
                const c = s.chunks.items()[s.chunk];
                if (s.used + size <= c.len) {
                    const at: [*]align(8) u8 = @alignCast(c.ptr + s.used);
                    s.used += size;
                    const items: [*]T = @ptrCast(at);
                    return items[0..n];
                }
                if (s.chunk + 1 < s.chunks.len) {
                    s.chunk += 1;
                    s.used = 0;
                    continue;
                }
            }
            const bytes = @max(s.piece, size);
            const block = s.backing.allocFn(s.backing.context, bytes) orelse return error.OutOfMemory;
            if (!s.chunks.append(s.backing, block[0..bytes])) {
                s.backing.freeFn(s.backing.context, block, bytes);
                return error.OutOfMemory;
            }
            s.chunk = s.chunks.len - 1;
            s.used = 0;
        }
    }
};

pub const Level = struct {
    element: *element.Element,
    style: ?*const css.Style = null,
    customs: *const CustomMap = &cascade_custom.empty_customs,
    /// Its children left so far: the siblings before its next child. A
    /// shadow host's, while its shadow tree is open: the elements
    /// assigned to the tree's slots left so far, in the order of the
    /// host's children (row 19).
    children: List(*const element.Element) = .{},
    /// Its parent in its own tree, as a level: the open element above,
    /// or - assigned to a slot - the host whose child it is (row 19);
    /// `none` at the top of a tree.
    tree_parent: u32 = none,
    /// The tree whose page sheets style it: a shadow tree's number, 0
    /// for the document's (row 19).
    tree: u32 = 0,
    /// The level of the host of its tree as that tree's rules see it,
    /// featureless; `none` for the document's tree, and one entered with
    /// a host style or after an element with no shadow tree of its own
    /// (SVG's `use`).
    host: u32 = none,
    /// The shadow tree it hosts (`css.Element.shadow_tree`).
    shadow_tree: u32 = 0,
    /// It is assigned to a slot, and its tree's parent is the slot's
    /// host (`tree_parent`): the slot's tree styles it with
    /// `::slotted()`.
    slotted: bool = false,
    /// The walk's memory after the element was kept.
    mark: Stack.Mark,
    /// Its names are in the Bloom filter, to be taken out when it is
    /// left.
    in_bloom: bool = false,
    /// The rules its `::first-line` and `::first-letter` match: what
    /// `styleOver` styles them by from an element inside it.
    firsts: List(Matched) = .{},
    /// Its content box as a size container, where it was laid out
    /// (`css.Element.container_width`, `ElementFlags.container_laid`).
    container_size: [2]f64 = .{ 0, 0 },
    container_laid: bool = false,
    /// What was styled ahead for it, where it was answered from that
    /// (1.30, `Ahead`).
    answer: ?*const Answer = null,
    /// Its effective zoom: its `zoom` times its parent's on up (1.33,
    /// `zoom.zig`), what its children's values are unzoomed by.
    zoom: f64 = 1,
    /// It is a visited link or in one (1.48, `css.ElementState.visited`):
    /// its colours are the visited pass's.
    visited_link: bool = false,
    /// Where `style` took visited colours (1.48): the style as it was
    /// before, which its children's unvisited pass inherits, and that
    /// with only the inherited properties' visited colours, which their
    /// visited pass inherits - so that `inherit` of a property that is
    /// not inherited takes the unvisited colour, as Blink's does.
    unvisited: ?*const css.Style = null,
    inheritable: ?*const css.Style = null,
};

/// A shadow tree the walk is in (`enterShadow`): the elements entered
/// until it is left are its, and the selectors see nothing above them.
pub const Shadow = struct {
    /// The levels above it: the open elements outside it.
    base: usize = 0,
    /// Its top elements left so far: the siblings before the next.
    roots: List(*const element.Element) = .{},
    /// What its top elements inherit: the host's style and custom
    /// properties.
    host: ?*const css.Style = null,
    customs: *const CustomMap = &cascade_custom.empty_customs,
    /// The walk's memory when it was entered: what its elements took is
    /// given back when it is left.
    mark: Stack.Mark = .{ .chunk = 0, .used = 0 },
    /// Shadow trees entered in it that could not be opened, for
    /// `leaveShadow` to pass over.
    lost: usize = 0,
    /// The tree whose page sheets style its elements (row 19): the
    /// host's `shadow_tree`; else the tree of the element it was entered
    /// after, 0 for none.
    tree: u32 = 0,
    /// The level of its host as its rules see it, featureless: the
    /// element it was entered after, which hosts a shadow tree
    /// (`css.Element.shadow_tree`); `none` for a tree entered with a
    /// host style or after an element that hosts none.
    host_level: u32 = none,
    /// The host's effective zoom (1.33): its top elements' parent's.
    host_zoom: f64 = 1,
};

/// A tree as the selectors read it, made in the cascade's memory (row
/// 19): the elements from its top down to an open one, its host first
/// where it is a shadow tree's that has one, and the siblings before
/// each.
pub const TreeRoom = struct {
    open: List(*const element.Element) = .{},
    before: List([]const *const element.Element) = .{},
    /// The level of each of `open`, the host's too.
    levels: List(u32) = .{},
    tree: element.Tree = .{ .open = &.{}, .before = &.{} },
    host: element.Host = .{},

    fn deinit(r: *TreeRoom, m: Memory) void {
        r.open.deinit(m);
        r.before.deinit(m);
        r.levels.deinit(m);
    }

    /// Where the element at a level stands in it; null where it is not
    /// in it.
    pub fn depthOf(r: *const TreeRoom, level: usize) ?u32 {
        for (r.levels.items(), 0..) |l, d| if (l == level) return @intCast(d);
        return null;
    }

    pub fn last(r: *const TreeRoom) element.Place {
        return .{ .depth = @intCast(r.tree.open.len - 1) };
    }
};

/// What stands for an element `enter` could not keep.
pub var nobody = element.Element{ .name = "" };

/// The groups of the styles made, each kept once.
pub const Groups = struct {
    font: intern.Set(css.Font) = .{},
    text: intern.Set(css.Text) = .{},
    list: intern.Set(css.List) = .{},
    painting: intern.Set(css.Painting) = .{},
    box: intern.Set(css.Box) = .{},
    edges: intern.Set(css.Edges) = .{},
    position: intern.Set(css.Position) = .{},
    background: intern.Set(css.Background) = .{},
    shape: intern.Set(css.Shape) = .{},
    generated: intern.Set(css.Generated) = .{},
    layout: intern.Set(css.Layout) = .{},
    effects: intern.Set(css.Effects) = .{},
    grid: intern.Set(css.Grid) = .{},
    ui: intern.Set(css.UI) = .{},
    containment: intern.Set(css.Containment) = .{},
    columns: intern.Set(css.Columns) = .{},
    animations: intern.Set(css.Animations) = .{},
    gaps: intern.Set(css.Gaps) = .{},
    custom: intern.Set(css.Custom) = .{},
    style: intern.Set(css.Style) = .{},

    fn deinit(g: *Groups, m: Memory) void {
        inline for (@typeInfo(Groups).@"struct".fields) |f| @field(g, f.name).deinit(m);
    }

    fn clear(g: *Groups, m: Memory) void {
        inline for (@typeInfo(Groups).@"struct".fields) |f| @field(g, f.name).clear(m);
    }
};

/// The group of each kind a walk was given back last (`intern.Set`):
/// the next is often the same, as an element's group often is its
/// parent's or sibling's. A walk's own, as several walk at once (1.30);
/// forgotten as the groups are.
const GroupLasts = struct {
    font: ?*const css.Font = null,
    text: ?*const css.Text = null,
    list: ?*const css.List = null,
    painting: ?*const css.Painting = null,
    box: ?*const css.Box = null,
    edges: ?*const css.Edges = null,
    position: ?*const css.Position = null,
    background: ?*const css.Background = null,
    shape: ?*const css.Shape = null,
    generated: ?*const css.Generated = null,
    layout: ?*const css.Layout = null,
    effects: ?*const css.Effects = null,
    grid: ?*const css.Grid = null,
    ui: ?*const css.UI = null,
    containment: ?*const css.Containment = null,
    columns: ?*const css.Columns = null,
    animations: ?*const css.Animations = null,
    gaps: ?*const css.Gaps = null,
    custom: ?*const css.Custom = null,
    style: ?*const css.Style = null,
};

/// The effective zoom of `kept`, styled `style`, its parent `parent`
/// of the effective zoom `parent_zoom` (1.33): its `zoom` times that -
/// but for an element of an `<svg>`'s (`inSvg`), whose lengths are
/// its user units, 1.
fn zoomOf(kept: *const element.Element, parent: ?*const element.Element, parent_zoom: f64, style: ?*const css.Style) f64 {
    if (inSvg(kept, parent)) return 1;
    return parent_zoom * (if (style) |st| st.box.zoom else 1);
}

/// An HTML `<select>` (1.47's base-select).
fn isSelect(kept: *const element.Element) bool {
    return std.mem.eql(u8, kept.namespace, element.html_namespace) and std.ascii.eqlIgnoreCase(kept.name, "select");
}

/// Whether `kept`, its parent `parent`, is an SVG element in an
/// `<svg>` - not one straight in a `<foreignObject>`, nor the outermost
/// `<svg>` -: its lengths are user units, the outermost svg's zoom its
/// whole drawing's, as Chrome 159 draws it - `zoom` on a `<g>`, a shape
/// or a foreignObject scales nothing it draws (1.33).
pub fn inSvg(kept: *const element.Element, parent: ?*const element.Element) bool {
    if (!std.mem.eql(u8, kept.namespace, element.svg_namespace)) return false;
    const up = parent orelse return false;
    return std.mem.eql(u8, up.namespace, element.svg_namespace) and !std.mem.eql(u8, up.name, "foreignObject");
}

/// A style unzoomed (`Walk.unzoomedOf`, 1.33).
const Unzoomed = struct {
    style: ?*const css.Style = null,
    zoom: f64 = 1,
    copy: ?*const css.Style = null,
};

/// A rule an element matched.
pub const Matched = struct {
    occurrence: u32,
    rule: u32,
    specificity: u32,
    /// How far the scope's root is, in generations; maxInt outside a
    /// scope.
    proximity: u32 = std.math.maxInt(u32),
    pseudo: u8,
    /// Its rule is under an `@container` condition (`Entry.container`).
    container: bool = false,
    /// Its rule is under `@starting-style` (`Entry.starting`).
    starting: bool = false,
    /// The context it was matched in (CSS Cascade 5 §6.1, row 19): the
    /// element's own tree `own_context`, a tree further in more, further
    /// out less.
    context: u8 = own_context,
};

/// Where a part stands, the weakest first: class, layer and
/// specificity, then scope's nearness and order.
pub const Key = struct {
    high: u64,
    low: u64,

    pub fn less(a: Key, b: Key) bool {
        return a.high < b.high or (a.high == b.high and a.low < b.low);
    }
};

/// Declarations that apply, of one block and one importance, with where
/// they stand in the cascade.
pub const Part = struct {
    key: Key,
    declared: *const sheet_module.Declared,
    block: sheet_module.Block,
    important: bool,
    origin: Origin,
    /// For revert-layer: the class and layer it is in; for revert-rule
    /// the rule.
    layer: u32,
    rule: u32,
    /// The tree whose sheet it is of (row 19): where `animation-name`'s
    /// `@keyframes` are looked for.
    tree: u32 = 0,
};

/// Classes of declarations, the weakest first (CSS Cascade 5's origins
/// and importance, the style attribute in between).
const Class = enum(u8) {
    user_agent,
    user,
    author,
    author_attribute,
    author_important,
    author_attribute_important,
    user_important,
    user_agent_important,
};

pub fn classOf(origin: Origin, important: bool, attribute: bool) Class {
    return switch (origin) {
        .user_agent => if (important) .user_agent_important else .user_agent,
        .user => if (important) .user_important else .user,
        .author => if (important)
            (if (attribute) .author_attribute_important else .author_important)
        else
            (if (attribute) .author_attribute else .author),
    };
}

/// A longhand's or custom property's state while the parts are walked
/// down for it.
pub const Decision = struct {
    stamp: u32 = 0,
    decided: bool = false,
    /// The declaration found: its part and index in the part's block.
    part: u32 = 0,
    index: u32 = 0,
    skip_origin: ?Origin = null,
    skip_layer: ?struct { class: Class, layer: u32 } = null,
    skip_rule: ?u32 = null,
};

fn sameMedia(a: Settings, b: Settings) bool {
    return a.width == b.width and a.height == b.height and a.dark == b.dark and a.dpi == b.dpi and
        a.font_size == b.font_size and a.reduced_motion == b.reduced_motion and
        a.more_contrast == b.more_contrast and a.print == b.print;
}

/// The layers from `root` down ranked from 0, each after its
/// children, in their order: a walk along the links, not a recursion,
/// for layers go as deep as imports in imports have them.
pub fn rankLayers(layers: []LayerNode, root: u32) void {
    var rank: u16 = 0;
    var node = root;
    while (true) {
        // Down to the first that has no children.
        while (layers[node].first_child != none) node = layers[node].first_child;
        // Ranked, and the ones above it whose last child it is.
        while (true) {
            layers[node].rank = rank;
            rank += 1;
            if (node == root) return;
            if (layers[node].next != none) {
                node = layers[node].next;
                break;
            }
            node = layers[node].parent;
        }
    }
}

/// Whether two selectors' subjects are filed alike.
pub fn sameKeys(a: selectors.Keys, b: selectors.Keys) bool {
    return sameName(a.id, b.id) and sameName(a.class, b.class) and sameName(a.tag, b.tag) and a.root == b.root and sameName(a.attribute, b.attribute);
}

fn sameName(a: ?[]const u8, b: ?[]const u8) bool {
    if (a == null or b == null) return a == null and b == null;
    return std.mem.eql(u8, a.?, b.?);
}

/// One way the element entered last is matched (row 19): in the
/// context `context`, as itself, as what `::slotted()` of a slot it
/// is assigned to reaches, or as a part `::part()` reaches.
pub const Pass = struct {
    context: u8 = own_context,
    slotted: ?selectors.Target = null,
    part: ?selectors.Part = null,
    /// The tree whose page rules it matches: those of another filed
    /// with the user agent's (`Index.merged`) are passed over.
    page: u32 = 0,
    /// Whether it matches the user agent's and the user's rules.
    base: bool = true,
    /// A node of a WebVTT cue (`styleCue`, 1.31): only the `::cue()`
    /// rules are matched, their compounds asked of it.
    cue: ?selectors.Target = null,
};

/// The sheets of a WebVTT track - its file's `STYLE` blocks - attached
/// to the cues of an open element (`Walk.attachCueSheets`, 1.33), and
/// their rules that may style a cue, filed once: as Blink's
/// `MatchVTTRules` collects them, cascaded where a style attribute's
/// declarations stand (`Walk.gatherCueParts`).
const CueSheets = struct {
    /// The level they are attached at: `depth` with their element
    /// entered last; 0 for none attached.
    depth: usize = 0,
    sheets: List(*const Sheet) = .{},
    entries: List(CueEntry) = .{},
    /// The rules a cue's root or node matched, while it is styled.
    found: List(CueFound) = .{},

    fn deinit(cs: *CueSheets, m: Memory) void {
        cs.sheets.deinit(m);
        cs.entries.deinit(m);
        cs.found.deinit(m);
        cs.depth = 0;
    }

    pub fn clear(cs: *CueSheets) void {
        cs.sheets.clear();
        cs.entries.clear();
        cs.found.clear();
        cs.depth = 0;
    }
};

/// A complex selector of a rule of a sheet attached to the cues whose
/// subject is `::cue` or `::cue()`.
const CueEntry = struct {
    sheet: u32,
    rule: u32,
    complex: u32,
    specificity: u32,
    /// The rule's place among the attached sheets' rules, in the order
    /// of the sheets and of their rules.
    order: u32,
    /// The rule is under an `@container` condition, asked of each cue.
    container: bool,
};

/// A rule of a sheet attached to the cues that matched: the highest
/// specificity of its selectors that did.
const CueFound = struct {
    sheet: u32,
    rule: u32,
    order: u32,
    specificity: u32,
};

/// Whether a condition of a sheet is, or is in, a condition of that
/// kind.
pub fn sheetUnder(sheet: *const Sheet, first: u32, kind: @FieldType(sheet_module.Condition, "kind")) bool {
    var at = first;
    const conditions = sheet.conditions.items();
    while (at != none) : (at = conditions[at].parent) {
        if (conditions[at].kind == kind) return true;
    }
    return false;
}

/// `css.Element` as the selectors read it, kept in the walk's memory:
/// its strings copied, one after another in one piece - the caller's
/// last only the call, and `MatchSelector` may ask of any attribute.
pub fn keepElement(given: *const css.Element, stack: *Stack) Error!*element.Element {
    const e = &(try stack.alloc(element.Element, 1))[0];
    const classes = try stack.alloc([]const u8, given.class_count);
    for (classes, 0..) |*class, i| class.* = std.mem.span(given.classes.?[i]);
    const attributes = try stack.alloc(element.Attribute, given.attribute_count);
    for (attributes, 0..) |*a, i| {
        const from = given.attributes.?[i];
        a.* = .{ .name = std.mem.span(from.name), .namespace = if (from.namespace) |ns| std.mem.span(ns) else "", .value = std.mem.span(from.value) };
    }

    const states = try stack.alloc([]const u8, given.custom_state_count);
    for (states, 0..) |*s, i| s.* = std.mem.span(given.custom_states.?[i]);
    e.* = .{
        .name = std.mem.span(given.name),
        .namespace = if (given.namespace) |ns| std.mem.span(ns) else element.html_namespace,
        .html = !given.flags.not_html,
        .id = if (given.id) |id| std.mem.span(id) else "",
        .classes = classes,
        .attributes = attributes,
        .lang = if (given.lang) |l| std.mem.span(l) else null,
        .direction = if (given.flags.rtl) .rtl else .ltr,
        .state = @bitCast(given.state),
        .custom_states = states,
        .root = given.flags.root,
        .empty = given.flags.empty,
        .index = given.index,
        .count = given.count,
        .type_index = given.type_index,
        .type_count = given.type_count,
        .marks = given.marks,
    };
    var size = e.name.len + e.namespace.len + e.id.len + (if (e.lang) |l| l.len else 0);
    for (classes) |class| size += class.len;
    for (attributes) |a| size += a.name.len + a.namespace.len + a.value.len;
    for (states) |state| size += state.len;
    var text = Text{ .room = try stack.alloc(u8, size) };
    e.name = text.keep(e.name);
    e.namespace = text.keep(e.namespace);
    e.id = text.keep(e.id);
    if (e.lang) |l| e.lang = text.keep(l);
    for (classes) |*class| class.* = text.keep(class.*);
    for (attributes) |*a| a.* = .{ .name = text.keep(a.name), .namespace = text.keep(a.namespace), .value = text.keep(a.value) };
    for (states) |*state| state.* = text.keep(state.*);
    return e;
}

/// Strings copied one after another into a piece of the walk's memory
/// of their size.
const Text = struct {
    room: []u8,
    used: usize = 0,

    fn keep(t: *Text, given: []const u8) []const u8 {
        const copy = t.room[t.used..][0..given.len];
        @memcpy(copy, given);
        t.used += given.len;
        return copy;
    }
};

/// How many trees out or in an element's rules are looked for.
pub const max_contexts = 63;

/// The rules filed in `buckets` under `name` in lower case.
pub fn lowerFind(buckets: *const Buckets, keys: []const []u8, name: []const u8) ?[]const u32 {
    var lower: [64]u8 = undefined;
    if (name.len <= lower.len) {
        for (name, 0..) |ch, i| lower[i] = std.ascii.toLower(ch);
        return buckets.find(lower[0..name.len]);
    }
    // A name longer than any filed: the rules of its name are looked
    // for among them all.
    for (keys) |key| if (std.ascii.eqlIgnoreCase(key, name)) return buckets.find(key);
    return null;
}

/// Which open elements are roots of a scope and of each scope it is
/// nested in, as far as `isRoot` has found out: a row for the scope,
/// then one for each further out, a byte for each depth - 0 not asked
/// yet, 1 no root, 2 a root. Each is worked out once. Asked again for
/// every way out through the scopes around, scopes nested in each
/// other whose roots are few would take time that grows with the
/// depth to the power of the nesting: ten `@scope (span)` in each
/// other over 32 elements took 17 seconds.
pub const Roots = struct {
    known: []u8,
    columns: u32,
};

pub const hints_layer: u32 = none - 1;

pub const attribute_layer: u32 = none - 2;

/// The rule of an `@position-try` rule's part (1.42), which `revert-rule`
/// passes over.
pub const try_layer: u32 = none - 3;

pub const try_fallbacks_id = properties.id("position-try-fallbacks");

/// An option of `position-try-fallbacks` an element is styled with
/// (`Walk.stylePositionTry`).
pub const PositionTry = struct {
    part: ?Part = null,
    flip: anchors.Flip,
    area: css.PositionArea = .{},
};

/// A `@position-try` rule found: the sheet it is in, and itself.
pub const PositionTryFound = struct { sheet: *const Sheet, rule: *const sheet_module.PositionTryRule };

/// Where declarations stand, as CSS Cascade 6 sorts them: origin
/// and importance; context - for the page's, the tree it was matched
/// in (row 19): one further out stronger, one further in when
/// important -; the style attribute; layer (turned over when
/// important); specificity; scope's nearness; order. The hints have
/// no context nor rank: they are below every page declaration. The
/// style attribute's has none: its context is above every layer.
pub fn makeKey(origin: Origin, important: bool, attribute: bool, context: ?u8, rank: ?u16, proximity: u32, specificity: u32, order: u32) Key {
    const class: u64 = switch (origin) {
        .user_agent => if (important) 5 else 0,
        .user => if (important) 4 else 1,
        .author => if (important) 3 else 2,
    };
    // The user agent's and the user's sheets style every tree alike.
    const strength: u64 = if (origin != .author) 0 else if (context) |n| (if (important) @as(u64, n) else 255 - @as(u64, n)) else 0;
    const layer: u64 = if (rank) |r| (if (important) 0x10000 - @as(u64, r) else @as(u64, r) + 1) else 0;
    // Nearer is stronger; outside a scope is the farthest.
    const near: u64 = if (proximity == std.math.maxInt(u32)) 0 else 0xFFFF - @as(u64, @min(proximity, 0xFFFE));
    return .{
        .high = (class << 60) | (strength << 52) | (@as(u64, @intFromBool(attribute)) << 51) | (layer << 34) | specificity,
        .low = (near << 32) | order,
    };
}

pub const Cascade = struct {
    memory: Memory,
    /// What the kept tables are made in - the groups' and values' sets,
    /// the styles shared, the maps of custom properties -: memory any
    /// task may take at once (1.30), the cascade's own where one task
    /// styles alone.
    tables: Memory,
    settings: Settings,
    /// What the styles of the cascade's own walk are kept in until the
    /// cascade is reset.
    arena: intern.Arena,
    kept: computed.Kept,
    /// The sheets' `@font-face`, `@font-feature-values` and
    /// `@font-palette-values` that hold, read when the sheets are put in
    /// order (1.12).
    font_rules: fontrules.FontRules,
    /// The sheets' `@counter-style` rules that hold and the predefined
    /// styles, worked out as they are asked for (1.41).
    counter_rules: counter_styles.Rules,
    groups: Groups = .{},
    sheets: List(*Sheet) = .{},
    /// Selector lists on their own whose look-ahead questions the walk
    /// that looks ahead answers as well (`AddSelector`), the caller's.
    added: List(*const Standalone) = .{},
    names: custom.Names,
    index: Index = .{},
    /// The cascade's own walk: the caller's (1.30).
    walk: Walk,
    /// What the kept tables are added to under while several walks
    /// style at once (1.30); null while one does.
    lock: ?*const intern.Lock = null,
    /// What was gathered and styled ahead (1.30, `styleAhead`).
    ahead: Ahead,
    /// What runs the helpers that style ahead; none, and the caller's
    /// walk styles ahead alone (1.30).
    helpers: ?Helpers = null,
    /// The helpers' walks, kept for the next `styleAhead` (1.30).
    workers: [most_workers - 1]?*Worker = @splat(null),
    /// The fewest elements gathered a walk of `styleAheadAsked` has
    /// (`ahead_per_walk`; a test may make it fewer).
    per_walk: u32 = ahead_per_walk,
    /// The custom properties' names the sheets' declarations hold are
    /// numbered (`freeze`): until the index is built again.
    names_frozen: bool = false,
    /// The custom properties' names by number in the order of their
    /// text, and each one's place in that order (`rankNames`): what a
    /// style's custom group is sorted by.
    name_order: List(u32) = .{},
    name_ranks: List(u32) = .{},
    /// Each custom property's name as the styles keep it, by number,
    /// once kept; until the cascade is reset.
    kept_names: List(?[*:0]const u8) = .{},
    /// The registered properties' initial values as they compute, by
    /// number, each worked out when first needed; until the cascade is
    /// reset, or its sheets are put in order again.
    initials: List(?custom.Value) = .{},
    /// The custom group of an element that has no custom property but
    /// the registered ones' initial values.
    empty_group: ?*const css.Custom = null,
    /// The maps whose groups were made, by their entries; until the
    /// cascade is reset, or its sheets are put in order again.
    custom_groups: CustomGroups = .{},
    /// The maps of custom properties worked out, by what they were worked
    /// out of; until the cascade is reset, or its sheets are put in order
    /// again.
    custom_maps: CustomMaps = .{},
    /// The styles shared by the elements worked out of the same
    /// (`Shared`); until the cascade is reset, or its sheets are put in
    /// order again.
    shared: SharedStyles = .{},
    /// How many elements' transitions (`css.Transitions`) are not given
    /// back: their values hold the numbers of the colours made from
    /// `currentcolor` (`computed.MadeColours`), which a reset keeps while
    /// any is.
    transition_sets: usize = 0,
    /// Whether the cascade takes its shortcuts (1.29): styles shared
    /// (`Shared`), maps of custom properties over a base
    /// (`CustomMap.base`), rules passed over by the states their subject
    /// asks (`Entry.states`), the selectors in a `:has()` by what their
    /// subject asks (`Registry.filter`). The tests turn them off to hold
    /// what is worked out without them against what is with them.
    shortcuts: bool = true,

    pub const build = cascade_index.build;
    pub const layerRoot = cascade_index.layerRoot;
    pub const readFontRules = cascade_index.readFontRules;
    pub const stateEffects = cascade_index.stateEffects;
    pub const buildStates = cascade_index.buildStates;
    pub const statesOf = cascade_index.statesOf;
    pub const fontFace = cascade_index.fontFace;
    pub const counterStyle = cascade_index.counterStyle;
    pub const gatherCounterRules = cascade_index.gatherCounterRules;
    pub const placeSheet = cascade_index.placeSheet;
    pub const layerNode = cascade_index.layerNode;
    pub const childLayer = cascade_index.childLayer;
    pub const ruleActive = cascade_index.ruleActive;
    pub const conditionsHold = cascade_index.conditionsHold;
    pub const underContainer = cascade_index.underContainer;
    pub const under = cascade_index.under;
    pub const matchMedia = cascade_index.matchMedia;
    pub const sourceSize = cascade_index.sourceSize;
    pub const mediaHolds = cascade_index.mediaHolds;
    pub const mediaEnvironment = cascade_index.mediaEnvironment;
    pub const file = cascade_index.file;
    pub const fileable = cascade_index.fileable;
    pub const fileUnder = cascade_index.fileUnder;
    pub const ask = cascade_index.ask;
    pub const lowerKey = cascade_index.lowerKey;
    pub const register = cascade_index.register;
    pub const registeredOf = cascade_index.registeredOf;
    pub const keyframesOf = cascade_index.keyframesOf;
    pub const positionTryOf = cascade_index.positionTryOf;
    pub const startTransitions = cascade_index.startTransitions;
    pub const freeTransitions = cascade_index.freeTransitions;
    pub const rankNames = cascade_index.rankNames;
    pub const counts = cascade_index.counts;

    pub const gather = cascade_ahead.gather;
    pub const forgetAhead = cascade_ahead.forgetAhead;
    const dropAhead = cascade_ahead.dropAhead;
    pub const lose = cascade_ahead.lose;
    pub const gatherEnter = cascade_ahead.gatherEnter;
    pub const gatherLeave = cascade_ahead.gatherLeave;
    const gatherEnterShadow = cascade_ahead.gatherEnterShadow;
    pub const gatherLeaveShadow = cascade_ahead.gatherLeaveShadow;
    pub const styleAhead = cascade_ahead.styleAhead;
    pub const styleAheadAsked = cascade_ahead.styleAheadAsked;
    pub const walksFor = cascade_ahead.walksFor;
    pub const freeze = cascade_ahead.freeze;
    pub const workerAt = cascade_ahead.workerAt;
    pub const work = cascade_ahead.work;
    pub const usesLookAhead = cascade_ahead.usesLookAhead;
    pub const markWords = cascade_ahead.markWords;

    pub fn init(m: Memory, settings: Settings) Error!*Cascade {
        return initWith(m, m, settings);
    }

    /// A cascade whose kept tables are made in `tables`, which several
    /// tasks may take memory from at once (1.30).
    pub fn initWith(m: Memory, tables: Memory, settings: Settings) Error!*Cascade {
        const c = m.create(Cascade) orelse return error.OutOfMemory;
        c.* = .{
            .memory = m,
            .tables = tables,
            .settings = settings,
            .arena = .{ .backing = m },
            .kept = .{ .table = tables },
            .font_rules = fontrules.FontRules.init(m),
            .counter_rules = counter_styles.Rules.init(m),
            .names = .{ .memory = m },
            .walk = undefined,
            .ahead = .{ .gathered = .{ .stack = .{ .backing = m, .piece = Gathered.piece } } },
        };
        c.walk.init(c, m, &c.arena) catch {
            m.destroy(Cascade, c);
            return error.OutOfMemory;
        };
        return c;
    }

    pub fn deinit(c: *Cascade) void {
        const m = c.memory;
        c.walk.resetWalk();
        for (&c.workers) |*slot| if (slot.*) |worker| {
            worker.walk.deinit();
            worker.arena.reset();
            m.destroy(Worker, worker);
            slot.* = null;
        };
        c.ahead.gathered.deinit(m);
        c.ahead.jobs.deinit(m);
        c.index.deinit(m);
        c.font_rules.clear();
        c.counter_rules.clear();
        c.groups.deinit(c.tables);
        c.custom_groups.deinit(c.tables);
        c.custom_maps.deinit(c.tables);
        c.shared.deinit(c.tables);
        c.kept.deinit();
        c.walk.deinit();
        c.arena.reset();
        c.sheets.deinit(m);
        c.added.deinit(m);
        c.names.deinit();
        c.name_order.deinit(m);
        c.name_ranks.deinit(m);
        c.kept_names.deinit(m);
        c.initials.deinit(m);
        m.destroy(Cascade, c);
    }

    /// A sheet added after those added before it.
    pub fn addSheet(c: *Cascade, sheet: *Sheet) Error!void {
        if (!c.sheets.append(c.memory, sheet)) return error.OutOfMemory;
        c.index.built = false;
    }

    /// A selector list on its own whose look-ahead questions the walk
    /// that looks ahead answers with the sheets', so that
    /// `matchStandalone` answers them; one that asks none is matched
    /// without, and is not kept.
    pub fn addSelector(c: *Cascade, standalone: *const Standalone) Error!void {
        if (!selectors.usesLookAhead(&standalone.list)) return;
        for (c.added.items()) |known| if (known == standalone) return;
        if (!c.added.append(c.memory, standalone)) return error.OutOfMemory;
        c.index.built = false;
    }

    /// The styles given back and the walk begun again with new settings.
    pub fn reset(c: *Cascade, settings: Settings) void {
        c.walk.endWalk();
        c.dropAhead();
        c.groups.clear(c.tables);
        c.walk.lasts = .{};
        c.walk.unzoomed = @splat(.{});
        c.walk.merges = .{ .{}, .{} };
        c.kept.clear();
        c.kept_names.clear();
        // The custom properties' maps they were read with are given
        // back.
        c.forgetSubstitutions();
        c.arena.reset();
        for (c.workers) |slot| if (slot) |worker| {
            worker.arena.reset();
            worker.walk.lasts = .{};
            worker.walk.unzoomed = @splat(.{});
            worker.walk.merges = .{ .{}, .{} };
            worker.walk.root_style = null;
        };
        c.initials.clear();
        c.empty_group = null;
        c.custom_groups.clear(c.tables);
        c.custom_maps.clear(c.tables);
        c.shared.clear(c.tables);
        // No style is left that holds a colour made from currentcolor,
        // nor a transition: their numbers are free again.
        if (c.transition_sets == 0) c.kept.made.deinit(c.kept.table);
        c.walk.root_style = null;
        // What the media ask, and how the quirks file ids and classes,
        // are worked out again when they changed.
        if (!sameMedia(c.settings, settings) or settings.quirks != c.settings.quirks) c.index.built = false;
        c.settings = settings;
    }

    /// The walk begun again, the styles answered kept (1.14's
    /// `RestartCascade`): the next element entered begins a tree.
    pub fn restart(c: *Cascade) void {
        c.walk.endWalk();
        c.settings.mark_walk = false;
        c.dropAhead();
    }

    /// Every walk's values with var() in them given back
    /// (`Walk.substitutedOf`): the custom properties they were read with
    /// are, or what var() names may be registered otherwise.
    pub fn forgetSubstitutions(c: *Cascade) void {
        c.walk.forgetSubstitutions();
        for (c.workers) |slot| if (slot) |worker| worker.walk.forgetSubstitutions();
    }

    // --- the walk, the caller's ---------------------------------------------------------

    /// The element reached: matched, cascaded and computed against the
    /// one it is in. Null on a walk that only marks.
    pub fn enter(c: *Cascade, given: *const css.Element) Error!?*const css.Style {
        // A walk that gathers makes no style (1.30): the element is
        // passed over, and nothing of the walk styled ahead.
        if (c.ahead.gathering) {
            _ = c.lose();
            return null;
        }
        return c.walk.enter(given);
    }

    /// The element reached in the walk that looks ahead (`MarkElement`):
    /// the first such element after a reset or a restart begins that
    /// walk. False where it could not be entered, and while a walk that
    /// styles is open: the element is not entered then, and its `leave`
    /// passes over it.
    pub fn mark(c: *Cascade, given: *const css.Element) bool {
        if (!c.settings.mark_walk) {
            const w = &c.walk;
            if (w.depth > 0 or w.roots.len > 0 or w.lost > 0 or c.ahead.gathering) {
                w.lost += 1;
                return false;
            }
            c.forgetAhead();
            c.settings.mark_walk = true;
            // On a cascade of several walks, the walk that looks ahead
            // gathers too (1.30).
            if (c.walksFor(0) > 1) c.ahead.gathering = true;
        }
        if (c.ahead.gathering) return c.gatherEnter(given);
        _ = c.walk.enter(given) catch return false;
        return true;
    }

    /// The element left, once its children are done.
    pub fn leave(c: *Cascade) void {
        if (c.ahead.gathering) c.gatherLeave();
        c.walk.leave();
    }

    /// A shadow tree entered (`Walk.enterShadow`).
    pub fn enterShadow(c: *Cascade, host: ?*const css.Style) Error!void {
        if (c.ahead.gathering) return c.gatherEnterShadow(host);
        return c.walk.enterShadow(host);
    }

    /// The shadow tree entered last left, and the elements still open in
    /// it with it.
    pub fn leaveShadow(c: *Cascade) void {
        if (c.ahead.gathering) return c.gatherLeaveShadow();
        c.walk.leaveShadow();
    }

    /// Whether the element entered last is one the list names
    /// (`Walk.matchStandalone`).
    pub fn matchStandalone(c: *Cascade, standalone: *const Standalone) Error!bool {
        return c.walk.matchStandalone(standalone);
    }

    /// The element entered last made `:scope` to `matchStandalone` until
    /// it is left.
    pub fn scopeElement(c: *Cascade) void {
        c.walk.scopeElement();
    }

    /// A pseudo-element of the element entered last; null when it makes
    /// none.
    pub fn stylePseudo(c: *Cascade, pseudo: css.Pseudo) Error!?*const css.Style {
        return c.walk.stylePseudo(pseudo);
    }

    /// The element entered last styled again, or a pseudo-element of it
    /// or of one above it, over `parent` (`Walk.styleOver`).
    pub fn styleOver(c: *Cascade, pseudo: ?css.Pseudo, up: usize, parent: *const css.Style) Error!?*const css.Style {
        return c.walk.styleOver(pseudo, up, parent);
    }

    /// A node of a WebVTT cue of the element entered last (`StyleCue`,
    /// 1.31).
    pub fn styleCue(c: *Cascade, node: *const css.Element, parent: *const css.Style) Error!?*const css.Style {
        return c.walk.styleCue(node, parent);
    }

    /// The element entered last with an option of its
    /// `position-try-fallbacks` (`StylePositionTry`, 1.42;
    /// `Walk.stylePositionTry`).
    pub fn stylePositionTry(c: *Cascade, style: *const css.Style, index: u32) Error!?*const css.Style {
        return c.walk.stylePositionTry(style, index);
    }

    /// A track's sheets attached to the cues of the element entered last
    /// (`AttachCueSheets`, 1.33; `Walk.attachCueSheets`).
    pub fn attachCueSheets(c: *Cascade, sheets: []const *const Sheet) Error!bool {
        if (c.ahead.gathering) return false;
        return c.walk.attachCueSheets(sheets);
    }

    /// Whether the conditions a rule of a sheet attached to the cues is
    /// under hold as far as they are known once: its `@media`; never
    /// `@starting-style`, as no cue is styled for its starting style;
    /// `@container` is asked of each cue (`Walk.containersOf`).
    pub fn cueConditionsHold(c: *const Cascade, sheet: *const Sheet, first: u32) Error!bool {
        const conditions = sheet.conditions.items();
        var at = first;
        while (at != none) : (at = conditions[at].parent) {
            switch (conditions[at].kind) {
                .media => if (!try c.mediaHolds(conditions[at].queries.?)) return false,
                .container => {},
                .starting_style => return false,
            }
        }
        return true;
    }
};

/// A walk through a tree (1.30): what a cascade keeps while elements are
/// entered and left - the open elements, the siblings before each, the
/// Bloom filter, the shadow trees, the rules matched - and its scratch,
/// in memory of its own. A cascade's own walk is its caller's; it styles
/// ahead on walks of its own, one a worker (`StyleAheadTagList`), each
/// reading the index and the sheets and keeping its styles in the tables
/// all of them share.
/// What `Walk.merges` keeps of one `visitedMerged` (1.48).
pub const Merge = struct {
    unvisited: ?*const css.Style = null,
    visited: ?*const css.Style = null,
    merged: ?*const css.Style = null,
};

pub const Walk = struct {
    cascade: *Cascade,
    /// What its lists and scratch are in: one task's.
    memory: Memory,
    /// What the styles it makes are kept in until the cascade is reset:
    /// the cascade's for its own walk.
    arena: *intern.Arena,
    stack: Stack,
    levels: List(Level) = .{},
    depth: usize = 0,
    /// Elements entered that could not even be opened, for `leave` to
    /// pass over.
    lost: usize = 0,
    roots: List(*const element.Element) = .{},
    open: List(*const element.Element) = .{},
    bloom: selectors.Bloom = .{},
    /// The shadow trees entered and not yet left, the innermost last:
    /// `shadow_depth` of them (those after are kept for their memory).
    shadows: List(Shadow) = .{},
    shadow_depth: usize = 0,
    /// Shadow trees entered outside any that could not be opened.
    lost_shadows: usize = 0,
    /// Where the elements assigned to a slot are kept (row 19): they
    /// stay their host's children after their slot is left, until the
    /// outermost shadow tree is.
    side: Stack,
    /// The trees the selectors read while an element is matched: its
    /// own and its host's, and two more for the slots and hosts
    /// `::slotted()` and `::part()` go through (row 19).
    rooms: [4]TreeRoom = .{ .{}, .{}, .{}, .{} },
    /// As many empty lists as elements are open: the siblings
    /// `:host-context()` sees each with.
    no_siblings: List([]const *const element.Element) = .{},
    /// The part names `::part()` is asked of, as one host after another
    /// passes them on (`exportparts`).
    part_names: List([]const u8) = .{},
    part_mapped: List([]const u8) = .{},
    /// The level (`depth` when it was entered) of the open element that
    /// is `:scope` to `matchStandalone` (`ScopeElement`); 0 for none,
    /// where `:scope` is the root.
    scope_level: usize = 0,
    /// The document's root's style, which `rem` is of (CSS Values 4):
    /// the top element styled last outside a shadow tree; kept for a
    /// shadow tree walked later on its own.
    root_style: ?*const css.Style = null,
    // What the last element matched, for its pseudo-elements.
    matched: List(Matched) = .{},
    pseudo_matched: List(Matched) = .{},
    /// What `styleCue` matches a cue's node by, kept apart from the
    /// element's own pseudo-elements' (1.31).
    cue_matched: List(Matched) = .{},
    /// What the element `visited_of` matched in the visited pass (1.48,
    /// `visitedMatch`), kept apart from what it matched as unvisited.
    visited_matched: List(Matched) = .{},
    visited_pseudo_matched: List(Matched) = .{},
    visited_of: ?*const element.Element = null,
    /// The last styles `visitedMerged` made, by what of (1.48): the
    /// links of a page styled alike take one style, which their
    /// children share theirs by.
    merges: [2]Merge = .{ .{}, .{} },
    /// The sheets of a track attached to the cues of an open element
    /// (`attachCueSheets`, 1.33).
    cue_sheets: CueSheets = .{},
    /// The node of a cue `styleCue` is styling; null for a cue's root.
    cue_node: ?selectors.Target = null,
    /// The parts gathered last hold the declarations of a sheet attached
    /// to the cues: a style made of them is not shared, as their keys
    /// tell their places among those sheets alone.
    cue_parts: bool = false,
    /// An option of `position-try-fallbacks` the element entered last is
    /// styled with (`stylePositionTry`, 1.42): its `@position-try` rule's
    /// declarations a part of their own, its tactics' flip, its area.
    position_try: ?PositionTry = null,
    /// The writing mode and whether right to left of the scroll
    /// container whose buttons are matched again (1.47); null for
    /// horizontal and left to right.
    button_axes: ?[2]u8 = null,
    /// The element entered last as it was given, for `styleOver` to read
    /// its `style` and hints again; null once an element is left.
    last_given: ?*const css.Element = null,
    /// The style being made asked a size container's size by a rule's
    /// `@container` condition (row 13).
    asked_container: bool = false,
    /// The longhands a pseudo-element being styled takes, where it takes
    /// only some (`allowedOf`).
    allowed: ?*const Allowed = null,
    /// The custom properties of the style `styleOf` made last (1.48):
    /// what the marker of a `::before` or `::after` inherits of them.
    styled_customs: *const CustomMap = &cascade_custom.empty_customs,
    /// The visited pass (1.48, `MatchContext.visited`): set while an
    /// element in a visited link is matched again for its visited
    /// colours.
    visited_pass: bool = false,
    /// The custom properties of the style the visited pass works
    /// colours out for: its unvisited style's, as Blink applies none a
    /// `:visited` rule declares (`workOut`).
    visited_customs: ?*const CustomMap = null,
    // Scratch.
    parts: List(Part) = .{},
    stamps: List(u32) = .{},
    stamp: u32 = 0,
    /// The stamp of `custom_decisions`: theirs, as they are decided once
    /// for an element, before its longhands are decided again by its
    /// writing mode.
    custom_stamp: u32 = 0,
    /// What `isRoot` has found out in one `scopeProximity` (`Roots`).
    scope_roots: List(u8) = .{},
    decisions: []Decision = &.{},
    custom_decisions: List(Decision) = .{},
    /// The longhands the last `decide` found a declaration for.
    decided: Allowed = .initEmpty(),
    /// The custom properties the last `decide` that decided them found
    /// one for, by number.
    custom_decided: List(u32) = .{},
    text: List(u8) = .{},
    /// A custom group's properties by their names' places, while it is
    /// made: an index plus one, 0 where none is.
    group_slots: List(u32) = .{},
    /// A custom group's properties while it is made, as they come and
    /// in their order: kept from one group to the next, as a page's
    /// groups are often each of some thousand.
    group_ranked: List(Ranked) = .{},
    group_sorted: List(css.CustomProperty) = .{},
    /// A map of custom properties while it is made, before it is copied
    /// into the arena (`customProperties`); kept from one to the next.
    map_entries: List(CustomEntry) = .{},
    /// What the custom properties being worked out are read into and
    /// substituted into, one for each of the first depths of
    /// `CustomWork`'s stack.
    custom_rooms: [kept_rooms]custom.Room = @splat(.{}),
    /// Values with var() in them as they were last read, by their text
    /// and the custom properties put in (`substitutedOf`); made when
    /// first needed, forgotten when the cascade is reset or its sheets
    /// put in order again.
    substitutions: []?*Substituted = &.{},
    /// The declarations of the element's custom properties as
    /// `customProperties` finds its map by (`ownKey`).
    own_key: List(OwnCustom) = .{},
    /// The groups it was given back last (1.30).
    lasts: GroupLasts = .{},
    /// Styles unzoomed (`unzoomedOf`, 1.33), each by the style and the
    /// zoom it was made of; forgotten as its arena is emptied.
    unzoomed: [16]Unzoomed = @splat(.{}),
    /// The font hook its styles ask; null for the settings' (1.30: a
    /// helper's asks the caller's task, `FontDesk`).
    font_hook: ?*const css.FontHook = null,
    /// The level `matched` and `pseudo_matched` are of: the element
    /// entered last's, or `unmatched` where it was answered from what was
    /// styled ahead and is matched only once a call asks for its rules
    /// (1.30).
    matched_at: usize = 0,
    /// The gathered element entered last as it stands in the walk: its
    /// place, flags and sizes as it was gathered, its declarations,
    /// transitions and times as the caller hands them (1.30).
    merged: css.Element = .{ .name = "" },
    /// A custom property's name not numbered before was asked while
    /// several walks style (1.30): what the walk styled since is not
    /// answered from (`numberOf`).
    missed: bool = false,
    /// The elements this walk styled ahead in the last `styleAhead`.
    styled_ahead: u32 = 0,
    /// The builders its styles are worked out in (`builder`), kept and
    /// used again: one for each style being worked out at once (a
    /// registered property's initial value in an element's). Not on the
    /// stack: a builder holds every group, 9 KB (r36).
    builders: List(*computed.Builder) = .{},
    builders_used: usize = 0,

    pub const containersHold = cascade_matching.containersHold;
    pub const containersOf = cascade_matching.containersOf;
    pub const containerHolds = cascade_matching.containerHolds;
    pub const queryContainers = cascade_matching.queryContainers;
    pub const treeOf = cascade_matching.treeOf;
    pub const topSiblings = cascade_matching.topSiblings;
    pub const siblingsBefore = cascade_matching.siblingsBefore;
    pub const shadowAt = cascade_matching.shadowAt;
    pub const matchContext = cascade_matching.matchContext;
    const placeLevel = cascade_matching.placeLevel;
    const langAbove = cascade_matching.langAbove;
    pub const scriptOf = cascade_matching.scriptOf;
    pub const numberOf = cascade_matching.numberOf;
    pub const customsOf = cascade_matching.customsOf;
    pub const match = cascade_matching.match;
    pub const featureless = cascade_matching.featureless;
    pub const matchFiled = cascade_matching.matchFiled;
    pub const matchParts = cascade_matching.matchParts;
    pub const exportParts = cascade_matching.exportParts;
    pub const matchList = cascade_matching.matchList;
    pub const scopeProximity = cascade_matching.scopeProximity;
    pub const rootsFor = cascade_matching.rootsFor;
    pub const isRoot = cascade_matching.isRoot;
    pub const rootHere = cascade_matching.rootHere;
    pub const inScopeOf = cascade_matching.inScopeOf;
    pub const matchStandalone = cascade_matching.matchStandalone;
    pub const scopeElement = cascade_matching.scopeElement;
    pub const standaloneScope = cascade_matching.standaloneScope;
    pub const gatherParts = cascade_matching.gatherParts;
    pub const gatherCueParts = cascade_matching.gatherCueParts;
    pub const matchCueSheets = cascade_matching.matchCueSheets;
    pub const decide = cascade_matching.decide;
    pub const nextStamp = cascade_matching.nextStamp;
    pub const nextCustomStamp = cascade_matching.nextCustomStamp;
    pub const considered = cascade_matching.considered;
    pub const decisionOf = cascade_matching.decisionOf;
    pub const partOf = cascade_matching.partOf;
    pub const layoutParentOf = cascade_matching.layoutParentOf;
    const parentAt = cascade_matching.parentAt;
    pub const parentZoomAt = cascade_matching.parentZoomAt;
    pub const unzoomedOf = cascade_matching.unzoomedOf;

    pub const fontHook = cascade_compute.fontHook;
    pub const ensureMatched = cascade_compute.ensureMatched;
    pub const styleOf = cascade_compute.styleOf;
    pub const visitedStyle = cascade_compute.visitedStyle;
    pub const workOut = cascade_compute.workOut;
    pub const computeOne = cascade_compute.computeOne;
    pub const applySpecified = cascade_compute.applySpecified;
    pub const computePending = cascade_compute.computePending;
    pub const substitutedOf = cascade_compute.substitutedOf;
    pub const forgetSubstitutions = cascade_compute.forgetSubstitutions;
    pub const animate = cascade_compute.animate;
    pub const runKeyframes = cascade_compute.runKeyframes;
    pub const keyframeBuilder = cascade_compute.keyframeBuilder;
    pub const stylePseudo = cascade_compute.stylePseudo;
    pub const pseudoMatched = cascade_compute.pseudoMatched;
    pub const scrollPseudoMatched = cascade_compute.scrollPseudoMatched;
    pub const barPseudoMatched = cascade_compute.barPseudoMatched;
    pub const styleOver = cascade_compute.styleOver;
    pub const styleCue = cascade_compute.styleCue;
    pub const attachCueSheets = cascade_compute.attachCueSheets;
    pub const cueSheetsHere = cascade_compute.cueSheetsHere;
    pub const stylePositionTry = cascade_compute.stylePositionTry;
    pub const overMatched = cascade_compute.overMatched;

    pub const customProperties = cascade_custom.customProperties;
    pub const ownKey = cascade_custom.ownKey;
    pub const keepOwn = cascade_custom.keepOwn;
    pub const declaresRegistered = cascade_custom.declaresRegistered;
    pub const ownCustom = cascade_custom.ownCustom;
    pub const keepStyle = cascade_custom.keepStyle;
    pub const customGroup = cascade_custom.customGroup;
    pub const keepGroup = cascade_custom.keepGroup;
    pub const keepMap = cascade_custom.keepMap;
    pub const keptName = cascade_custom.keptName;
    pub const initialOf = cascade_custom.initialOf;
    pub const registeredValue = cascade_custom.registeredValue;

    pub const runJob = cascade_ahead.runJob;
    pub const keepAnswer = cascade_ahead.keepAnswer;
    pub const isHtml = cascade_ahead.isHtml;

    /// Made where it is kept: a walk is too large to be made on the
    /// caller's stack and copied.
    pub fn init(w: *Walk, c: *Cascade, m: Memory, arena: *intern.Arena) Error!void {
        w.* = .{ .cascade = c, .memory = m, .arena = arena, .stack = .{ .backing = m }, .side = .{ .backing = m } };
        w.decisions = m.alloc(Decision, properties.table.len) orelse return error.OutOfMemory;
        @memset(w.decisions, .{});
    }

    fn deinit(w: *Walk) void {
        const m = w.memory;
        w.resetWalk();
        for (w.levels.items()) |*l| {
            l.children.deinit(m);
            l.firsts.deinit(m);
        }
        w.levels.deinit(m);
        for (w.shadows.items()) |*s| s.roots.deinit(m);
        w.shadows.deinit(m);
        for (&w.rooms) |*r| r.deinit(m);
        w.no_siblings.deinit(m);
        w.part_names.deinit(m);
        w.part_mapped.deinit(m);
        w.side.deinit();
        w.roots.deinit(m);
        w.open.deinit(m);
        w.matched.deinit(m);
        w.pseudo_matched.deinit(m);
        w.cue_matched.deinit(m);
        w.visited_matched.deinit(m);
        w.visited_pseudo_matched.deinit(m);
        w.cue_sheets.deinit(m);
        w.parts.deinit(m);
        w.stamps.deinit(m);
        w.scope_roots.deinit(m);
        w.custom_decisions.deinit(m);
        w.custom_decided.deinit(m);
        w.text.deinit(m);
        w.group_slots.deinit(m);
        w.group_ranked.deinit(m);
        w.group_sorted.deinit(m);
        w.map_entries.deinit(m);
        w.own_key.deinit(m);
        w.dropBuilders();
        for (&w.custom_rooms) |*room| room.deinit(m);
        w.forgetSubstitutions();
        m.free(?*Substituted, w.substitutions);
        w.substitutions = &.{};
        w.stack.deinit();
        m.free(Decision, w.decisions);
        w.decisions = &.{};
    }

    /// Any walk still open closed; one that marked, its roots' level
    /// closed too.
    pub fn endWalk(w: *Walk) void {
        while (w.depth > 0) w.leave();
        if (w.cascade.settings.mark_walk and w.cascade.index.built and w.cascade.index.uses_look_ahead) {
            // The walk that marked is over: the roots' level is closed,
            // for `:nth-last-child(... of S)` among them.
            const roots = [_][]const *const element.Element{w.roots.items()};
            const t = element.Tree{ .open = &.{}, .before = &roots, .quirks = w.cascade.settings.quirks, .document_lang = w.cascade.settings.language };
            w.cascade.index.registry.close(&t, 0);
        }
        w.resetWalk();
    }

    /// The lists only an element's styling holds things in given back -
    /// a helper's, once the call that styled ahead is over: sized by the
    /// sheets, a rule or a custom property each, they would be held for
    /// every core (1.30). Grown again as the walk styles.
    pub fn shed(w: *Walk) void {
        const m = w.memory;
        w.stamps.deinit(m);
        w.custom_decisions.deinit(m);
        w.custom_decided.deinit(m);
        w.group_slots.deinit(m);
        w.group_ranked.deinit(m);
        w.group_sorted.deinit(m);
        w.map_entries.deinit(m);
        w.own_key.deinit(m);
        w.dropBuilders();
    }

    /// A builder for a style to be worked out in, given back with
    /// `giveBuilder` once it is kept.
    pub fn takeBuilder(w: *Walk) Error!*computed.Builder {
        if (w.builders_used == w.builders.len) {
            const b = w.memory.create(computed.Builder) orelse return error.OutOfMemory;
            if (!w.builders.append(w.memory, b)) {
                w.memory.destroy(computed.Builder, b);
                return error.OutOfMemory;
            }
        }
        w.builders_used += 1;
        return w.builders.items()[w.builders_used - 1];
    }

    /// The style of the HTML body - the root `html`'s child - where the
    /// walk is in it and it is styled (`computed.Context.body`).
    pub fn bodyStyle(w: *const Walk) ?*const css.Style {
        if (w.depth < 3) return null;
        const levels = w.levels.items();
        const root = levels[0].element;
        const body = levels[1].element;
        if (!std.mem.eql(u8, root.name, "html") or !std.mem.eql(u8, body.name, "body")) return null;
        if (!std.mem.eql(u8, root.namespace, element.html_namespace) or !std.mem.eql(u8, body.namespace, element.html_namespace)) return null;
        return levels[1].style;
    }

    pub fn giveBuilder(w: *Walk) void {
        w.builders_used -= 1;
    }

    fn dropBuilders(w: *Walk) void {
        if (w.builders_used != 0) return;
        for (w.builders.items()) |b| w.memory.destroy(computed.Builder, b);
        w.builders.deinit(w.memory);
    }

    pub fn resetWalk(w: *Walk) void {
        while (w.depth > 0) w.leave();
        while (w.shadow_depth > 0) w.closeShadow();
        w.lost = 0;
        w.lost_shadows = 0;
        w.scope_level = 0;
        w.roots.clear();
        w.stack.release(.{ .chunk = 0, .used = 0 });
        w.side.release(.{ .chunk = 0, .used = 0 });
        w.bloom.clear();
    }

    /// The element reached: matched, cascaded and computed against the
    /// one it is in. Null on a walk that only marks or gathers. One
    /// gathered (`flags.ordered`) after `styleAhead` is answered what
    /// was styled ahead for it, its rules matched only where a call asks
    /// for them (1.30).
    pub fn enter(w: *Walk, given: *const css.Element) Error!?*const css.Style {
        if (given.flags.ordered) if (w.cascade.ahead.nodeOf(given.order)) |n| {
            const g = &w.cascade.ahead.gathered;
            const node = &g.nodes.items()[n];
            w.merged = mergedOf(node, given);
            const answer = &g.answers.items()[n];
            // Styled ahead for its starting style or not, as it is now.
            const same = node.given.flags.starting_style == given.flags.starting_style;
            if (same and @atomicLoad(u32, &answer.done, .acquire) != 0) return w.enterAnswered(given, n, answer);
            return w.enterWith(&w.merged, g.nodes.items()[n].kept, given);
        };
        return w.enterWith(given, null, given);
    }

    /// `enter`, the element kept already where it was gathered; `asked`
    /// what `styleOver` reads its declarations from again.
    pub fn enterWith(w: *Walk, given: *const css.Element, gathered: ?*element.Element, asked: *const css.Element) Error!?*const css.Style {
        const m = w.memory;
        // The level opened first, so that `leave` closes it whatever
        // fails after.
        if (w.depth == w.levels.len) {
            if (!w.levels.append(m, .{ .element = &nobody, .mark = w.stack.mark() })) {
                w.lost += 1;
                return error.OutOfMemory;
            }
        }
        if (!w.open.reserve(m, 1)) {
            w.lost += 1;
            return error.OutOfMemory;
        }
        const level = &w.levels.items()[w.depth];
        level.element = &nobody;
        level.style = null;
        level.customs = &cascade_custom.empty_customs;
        level.children.clear();
        level.firsts.clear();
        level.in_bloom = false;
        level.answer = null;
        level.unvisited = null;
        level.inheritable = null;
        w.visited_of = null;
        level.mark = w.stack.mark();
        level.container_size = .{ given.container_width, given.container_height };
        level.container_laid = given.flags.container_laid;
        level.tree_parent = none;
        level.tree = 0;
        level.host = none;
        level.shadow_tree = 0;
        level.slotted = false;
        _ = w.open.append(m, &nobody);
        w.depth += 1;

        try w.cascade.build();
        const d = w.depth - 1;
        w.placeLevel(given, d);
        // One assigned to a slot stays its host's child after the slot
        // is left: it is kept apart (`side`).
        const kept = gathered orelse try keepElement(given, if (level.slotted) &w.side else &w.stack);
        // A gathered one's was set as it was gathered: other walks may be
        // reading it.
        if (gathered == null or w.cascade.ahead.gathering) kept.inherited_lang = w.langAbove(d);
        level.element = kept;
        level.mark = w.stack.mark();
        w.open.items()[d] = kept;
        // Inside a base-select `<select>` as its parent is (1.47); a
        // select itself is told so below, once its style says so.
        kept.base_select = w.baseSelectAbove(d);
        if (w.cascade.settings.mark_walk or w.cascade.ahead.gathering) {
            if (w.cascade.settings.mark_walk and w.cascade.index.uses_look_ahead) {
                const t = try w.treeOf(&w.rooms[0], d, false, &w.rooms[1]);
                w.cascade.index.registry.filter = w.cascade.shortcuts;
                try w.cascade.index.registry.enter(w.memory, t, level.tree);
            }
            return null;
        }
        try w.match(d);
        w.matched_at = d;
        w.bloom.push(kept);
        level.in_bloom = true;
        for (w.pseudo_matched.items()) |found| {
            if (found.pseudo != first_line_code and found.pseudo != first_letter_code) continue;
            if (!level.firsts.append(m, found)) return error.OutOfMemory;
        }
        w.last_given = asked;
        // A shadow tree's top element is its host's child; the
        // document's top element its root.
        var host: Level = undefined;
        const shadow = w.shadowAt(w.depth - 1);
        var parent: ?*const Level = if (shadow != null and shadow.?.base == w.depth - 1) blk: {
            host = .{ .element = &nobody, .style = shadow.?.host, .customs = shadow.?.customs, .mark = w.stack.mark(), .zoom = shadow.?.host_zoom };
            break :blk &host;
        } else if (w.depth >= 2) &w.levels.items()[w.depth - 2] else null;
        if (shadow == null and w.depth == 1) w.root_style = null;
        // Below an element that took visited colours (1.48): its own
        // unvisited pass inherits its unvisited style.
        var unvisited_parent: Level = undefined;
        const own_parent = parent;
        if (parent) |p| if (p.unvisited) |u| {
            unvisited_parent = p.*;
            unvisited_parent.style = u;
            parent = &unvisited_parent;
        };
        var style = try w.styleOf(given, kept, parent, w.matched.items(), 0);
        if (!kept.base_select and isSelect(kept)) if (style) |s| if (s.ui.appearance == .base_select) {
            // Its own `appearance` is `base-select` (1.47): cascaded a
            // second time, as Blink does, with the system's rules for
            // it (`:-internal-base-select`) matching.
            kept.base_select = true;
            try w.match(d);
            const again = &w.levels.items()[d];
            again.firsts.clear();
            for (w.pseudo_matched.items()) |found| {
                if (found.pseudo != first_line_code and found.pseudo != first_letter_code) continue;
                if (!again.firsts.append(m, found)) return error.OutOfMemory;
            }
            style = try w.styleOf(given, kept, parent, w.matched.items(), 0);
        };
        if (w.levels.items()[d].visited_link) if (style) |unvisited| {
            style = try w.visitedStyle(given, kept, own_parent, d, unvisited);
        };
        w.levels.items()[w.depth - 1].style = style;
        w.levels.items()[w.depth - 1].zoom = zoomOf(kept, if (parent) |p| p.element else null, if (parent) |p| p.zoom else 1, style);
        if (shadow == null and w.depth == 1) w.root_style = style;
        return style;
    }

    /// A gathered element entered with what was styled ahead for it: its
    /// style, custom properties and the rules of its first line and
    /// letter as they were worked out, its own rules not matched again.
    /// Held against those worked out again in the walk where the cascade
    /// checks (`Ahead.check`).
    fn enterAnswered(w: *Walk, given: *const css.Element, n: u32, answer: *const Answer) Error!?*const css.Style {
        const kept = w.cascade.ahead.gathered.nodes.items()[n].kept;
        if (w.cascade.ahead.check) {
            const fresh = try w.enterWith(&w.merged, kept, given);
            w.levels.items()[w.depth - 1].answer = answer;
            w.cascade.ahead.compare(answer.style, fresh);
            return fresh;
        }
        _ = try w.openAnswered(&w.merged, kept, answer);
        w.last_given = given;
        w.matched_at = unmatched;
        return answer.style;
    }

    /// A level opened for a gathered element with what was styled ahead
    /// for it, as `enter` would have left it but for the rules it
    /// matched.
    fn openAnswered(w: *Walk, given: *const css.Element, kept: *element.Element, answer: *const Answer) Error!*Level {
        const m = w.memory;
        if (w.depth == w.levels.len) {
            if (!w.levels.append(m, .{ .element = &nobody, .mark = w.stack.mark() })) {
                w.lost += 1;
                return error.OutOfMemory;
            }
        }
        if (!w.open.reserve(m, 1)) {
            w.lost += 1;
            return error.OutOfMemory;
        }
        const level = &w.levels.items()[w.depth];
        level.element = &nobody;
        level.style = null;
        level.customs = &cascade_custom.empty_customs;
        level.children.clear();
        level.firsts.clear();
        level.in_bloom = false;
        level.answer = null;
        level.unvisited = null;
        level.inheritable = null;
        w.visited_of = null;
        level.mark = w.stack.mark();
        level.container_size = .{ given.container_width, given.container_height };
        level.container_laid = given.flags.container_laid;
        _ = w.open.append(m, &nobody);
        w.depth += 1;
        try w.cascade.build();
        const d = w.depth - 1;
        w.placeLevel(given, d);
        level.element = kept;
        w.open.items()[d] = kept;
        w.bloom.push(kept);
        level.in_bloom = true;
        if (!level.firsts.reserve(m, answer.firsts.len)) return error.OutOfMemory;
        for (answer.firsts) |found| _ = level.firsts.append(m, found);
        level.answer = answer;
        level.style = answer.style;
        level.zoom = zoomOf(kept, w.parentAt(d), w.parentZoomAt(d), answer.style);
        level.customs = answer.customs;
        level.unvisited = answer.unvisited;
        level.inheritable = answer.inheritable;
        if (w.shadowAt(d) == null and w.depth == 1) w.root_style = answer.style;
        return level;
    }

    /// The way down to a job's parent opened as it was styled: the top
    /// elements before it, each element on the way with its kids before
    /// the next, and the job's parent with its kids before the job's
    /// first.
    pub fn openPath(w: *Walk, job: Job) Error!void {
        const m = w.memory;
        const g = &w.cascade.ahead.gathered;
        const nodes = g.nodes.items();
        const path = &w.rooms[3].levels;
        path.clear();
        var at = job.parent;
        while (at != none) : (at = nodes[at].parent) if (!path.append(m, at)) return error.OutOfMemory;
        std.mem.reverse(u32, path.items());
        const tops = g.tops.items();
        const top_slot = if (path.len > 0) nodes[path.items()[0]].slot else job.first;
        if (!w.roots.reserve(m, top_slot)) return error.OutOfMemory;
        for (tops[0..top_slot]) |t| _ = w.roots.append(m, nodes[t].kept);
        for (path.items(), 0..) |n, i| {
            const node = &nodes[n];
            const answer = &g.answers.items()[n];
            if (@atomicLoad(u32, &answer.done, .acquire) == 0) return error.OutOfMemory;
            const level = try w.openAnswered(&node.given, node.kept, answer);
            const before = if (i + 1 < path.len) nodes[path.items()[i + 1]].slot else job.first;
            const kids = g.kidsOf(n)[0..before];
            if (!level.children.reserve(m, kids.len)) return error.OutOfMemory;
            for (kids) |k| _ = level.children.append(m, nodes[k].kept);
        }
        w.last_given = null;
        w.matched_at = unmatched;
    }

    /// Whether the element at depth `d` is inside a base-select
    /// `<select>` (1.47): its parent is one or inside one, in its own
    /// tree.
    fn baseSelectAbove(w: *Walk, d: usize) bool {
        if (d == 0) return false;
        if (w.shadowAt(d)) |shadow| if (shadow.base == d) return false;
        return w.levels.items()[d - 1].element.base_select;
    }

    /// The element left, once its children are done.
    pub fn leave(w: *Walk) void {
        if (w.lost > 0) {
            w.lost -= 1;
            return;
        }
        if (w.depth == 0) return;
        // A shadow tree entered in it and not left is left first.
        while (w.shadow_depth > 0 and w.shadows.items()[w.shadow_depth - 1].base >= w.depth) w.closeShadow();
        const level = &w.levels.items()[w.depth - 1];
        if (w.cascade.settings.mark_walk and w.cascade.index.built and w.cascade.index.uses_look_ahead and level.element != &nobody) {
            // Its children are all known: those that are an
            // `:nth-last-child(... of S)` marked.
            if (w.treeOf(&w.rooms[0], w.depth - 1, true, null)) |t| w.cascade.index.registry.close(t, level.tree) else |_| {}
        }
        if (level.in_bloom) w.bloom.pop(level.element);
        w.last_given = null;
        // Its descendants given back; it stays as a sibling before the
        // next.
        w.stack.release(level.mark);
        level.children.clear();
        _ = w.open.pop();
        if (w.scope_level == w.depth) w.scope_level = 0;
        w.depth -= 1;
        // The sheets attached to its cues (1.33) with it.
        if (w.cue_sheets.depth > w.depth) w.cue_sheets.clear();
        // One that could not be kept is no sibling the selectors see.
        if (level.element == &nobody) return;
        if (level.slotted) {
            // Assigned to a slot: its host's child, among the others
            // assigned to slots in the order of the host's children.
            const children = &w.levels.items()[level.tree_parent].children;
            if (!children.append(w.memory, level.element)) return;
            const all = children.items();
            var k = all.len - 1;
            while (k > 0 and all[k - 1].index > level.element.index) : (k -= 1) all[k] = all[k - 1];
            all[k] = level.element;
            return;
        }
        const shadow = w.shadowAt(w.depth);
        const siblings = if (shadow != null and shadow.?.base == w.depth)
            &shadow.?.roots
        else if (w.depth == 0)
            &w.roots
        else
            &w.levels.items()[w.depth - 1].children;
        _ = siblings.append(w.memory, level.element);
    }

    /// A shadow tree entered: the elements entered until it is left are
    /// its, the selectors see nothing above them (CSS Scoping 1), and its
    /// top elements inherit from `host`, a style made for a host outside
    /// the walk, or - null - from the element entered last. Entered with
    /// null after an element that hosts a shadow tree
    /// (`css.Element.shadow_tree`), it is that tree, styled by its page
    /// sheets with its host featureless above it (row 19); else it is
    /// styled by the sheets of the tree it is entered in.
    pub fn enterShadow(w: *Walk, host: ?*const css.Style) Error!void {
        const m = w.memory;
        // What the top elements inherit worked out first: a tree that
        // cannot be opened is passed over by `leaveShadow`.
        var style: ?*const css.Style = null;
        var customs: *const CustomMap = &cascade_custom.empty_customs;
        var tree_of: u32 = 0;
        var host_level: u32 = none;
        if (host) |given| {
            style = given;
            customs = w.customsOf(given) catch |err| {
                w.lostShadow().* += 1;
                return err;
            };
            if (w.depth > 0) tree_of = w.levels.items()[w.depth - 1].tree;
        } else if (w.depth > 0) {
            const level = &w.levels.items()[w.depth - 1];
            style = level.style;
            customs = level.customs;
            if (level.shadow_tree != 0 and level.element != &nobody) {
                tree_of = level.shadow_tree;
                host_level = @intCast(w.depth - 1);
            } else tree_of = level.tree;
        }
        if (w.shadow_depth == w.shadows.len) {
            if (!w.shadows.append(m, .{})) {
                w.lostShadow().* += 1;
                return error.OutOfMemory;
            }
        }
        const s = &w.shadows.items()[w.shadow_depth];
        s.base = w.depth;
        s.roots.clear();
        s.host = style;
        s.customs = customs;
        s.mark = w.stack.mark();
        s.lost = 0;
        s.tree = tree_of;
        s.host_level = host_level;
        // The host's effective zoom: the element entered last's, or a
        // style given for none of the open ones its own `zoom` (1.33).
        s.host_zoom = 1;
        if (w.depth > 0 and (host == null or w.levels.items()[w.depth - 1].style == host)) {
            s.host_zoom = w.levels.items()[w.depth - 1].zoom;
        } else if (style) |st| s.host_zoom = st.box.zoom;
        w.shadow_depth += 1;
    }

    /// The shadow tree entered last left, and the elements still open in
    /// it with it.
    pub fn leaveShadow(w: *Walk) void {
        const lost = w.lostShadow();
        if (lost.* > 0) {
            lost.* -= 1;
            return;
        }
        if (w.shadow_depth > 0) w.closeShadow();
    }

    /// Where a shadow tree that could not be opened is counted: in the
    /// innermost one it was entered in.
    pub fn lostShadow(w: *Walk) *usize {
        if (w.shadow_depth > 0) return &w.shadows.items()[w.shadow_depth - 1].lost;
        return &w.lost_shadows;
    }

    fn closeShadow(w: *Walk) void {
        const s = &w.shadows.items()[w.shadow_depth - 1];
        while (w.depth > s.base) w.leave();
        const host: ?*Level = if (s.host_level != none) &w.levels.items()[s.host_level] else null;
        if (w.cascade.settings.mark_walk and w.cascade.index.built and w.cascade.index.uses_look_ahead) {
            // Its top level is closed, for `:nth-last-child(... of S)`
            // among its top elements; below its host where it has one.
            const quirks = w.cascade.settings.quirks;
            const lang = w.cascade.settings.language;
            if (host) |h| {
                const open = [_]*const element.Element{h.element};
                const before = [_][]const *const element.Element{ &.{}, s.roots.items() };
                const t = element.Tree{ .open = &open, .before = &before, .quirks = quirks, .document_lang = lang, .featureless_host = true };
                w.cascade.index.registry.close(&t, s.tree);
                // The host's children assigned to its slots are all
                // known too: their level closed in the host's tree.
                if (h.children.len > 0) {
                    if (w.treeOf(&w.rooms[0], s.host_level, true, null)) |own| w.cascade.index.registry.close(own, h.tree) else |_| {}
                }
            } else {
                const roots = [_][]const *const element.Element{s.roots.items()};
                const t = element.Tree{ .open = &.{}, .before = &roots, .quirks = quirks, .document_lang = lang };
                w.cascade.index.registry.close(&t, s.tree);
            }
        }
        // The host's children assigned to its slots are none of the
        // siblings its next children see.
        if (host) |h| h.children.clear();
        // What its elements took given back: the selectors see them no
        // more.
        w.stack.release(s.mark);
        s.roots.clear();
        w.shadow_depth -= 1;
        // Those assigned to slots too, once out of every shadow tree.
        if (w.shadow_depth == 0) w.side.release(.{ .chunk = 0, .used = 0 });
    }
};

// --- pseudo-elements and selectors on their own ------------------------------------------

/// The code a selector's pseudo-element is filed with: 0 for none, a
/// `css.Pseudo` plus one, or `unstyled` for one no caller asks for.
pub fn pseudoCode(pseudo: ?selectors.PseudoElement) u8 {
    const p = pseudo orelse return 0;
    inline for (@typeInfo(css.Pseudo).@"enum".fields) |f| {
        if (@hasField(selectors.PseudoElement, f.name) and p == @field(selectors.PseudoElement, f.name)) return f.value + 1;
    }
    return unstyled;
}

/// The selectors' pseudo-element a code stands for; null for the element.
pub fn pseudoOf(code: u8) ?selectors.PseudoElement {
    if (code == 0 or code == unstyled) return null;
    inline for (@typeInfo(css.Pseudo).@"enum".fields) |f| {
        if (f.value + 1 == code) return @field(selectors.PseudoElement, f.name);
    }
    return null;
}

comptime {
    // Every pseudo-element a caller may ask for is one the selectors read.
    for (@typeInfo(css.Pseudo).@"enum".fields) |f| {
        if (!@hasField(selectors.PseudoElement, f.name)) @compileError("css.Pseudo." ++ f.name ++ " is no pseudo-element of the selectors'");
    }
}

/// A selector list read on its own (`ParseSelector`).
pub const Standalone = struct {
    memory: Memory,
    list: selectors.SelectorList,
};

/// A selector list on its own, as `querySelector()` reads one: null when
/// it is none.
pub fn parseSelector(m: Memory, text: []const u8) Error!?*Standalone {
    const input = @import("input.zig");
    const preprocessed = try input.fromText(m, text);
    defer m.free(u8, preprocessed);
    var values = try syntax.read(m, preprocessed, .{});
    defer values.deinit(m);
    var list = (try selectors.parse(m, &values, values.all(), .{})) orelse return null;
    const standalone = m.create(Standalone) orelse {
        list.deinit(m);
        return error.OutOfMemory;
    };
    standalone.* = .{ .memory = m, .list = list };
    return standalone;
}

pub fn disposeSelector(standalone: *Standalone) void {
    const m = standalone.memory;
    standalone.list.deinit(m);
    m.destroy(Standalone, standalone);
}

// --- styled ahead, on several cores (1.30) ---------------------------------------------

/// Where `Walk.matched_at` says no level's rules are matched.
pub const unmatched = std.math.maxInt(usize);

/// How many walks style for a cascade at once at most, its caller's
/// among them (`Settings.workers`).
pub const most_workers = 32;

/// The fewest elements gathered for each walk `styleAheadAsked` styles
/// with: a helper takes about a millisecond to begin to style on the
/// host - its caches filled with the sheets' rules -, about what one
/// task styles 250 elements in where the cascade's tables know most of
/// their styles, and must have more than that to style for anything to
/// be saved.
pub const ahead_per_walk = 256;

pub const pseudo_count = @typeInfo(css.Pseudo).@"enum".fields.len;

/// The pseudo-elements styled ahead with each element where the caller
/// names none (`CSSA_Pseudos`): `::before`, `::after` and `::marker`.
pub const default_pseudos: u32 = 1 << css.CSSPE_BEFORE | 1 << css.CSSPE_AFTER | 1 << css.CSSPE_MARKER;

test {
    _ = @import("tests/cascade.zig");
    _ = @import("tests/shared_styles.zig");
    _ = @import("tests/styled_ahead.zig");
    _ = @import("tests/cues.zig");
    _ = @import("tests/cue_sheets.zig");
    _ = @import("tests/internal_center.zig");
    _ = @import("tests/zoom.zig");
    _ = @import("tests/columns_height.zig");
    _ = @import("tests/ruby_overhang.zig");
    _ = @import("tests/spacing_trim.zig");
    _ = @import("tests/text_justify.zig");
    _ = @import("tests/text_box.zig");
    _ = @import("tests/initial_letter.zig");
    _ = @import("tests/review34b.zig");
    _ = @import("tests/font_script.zig");
    _ = @import("tests/counter_styles.zig");
    _ = @import("tests/anchor_position.zig");
    _ = @import("tests/gap_decorations.zig");
    _ = @import("tests/review34c.zig");
    _ = @import("tests/review33b.zig");
    _ = @import("tests/boxtrim.zig");
    _ = @import("tests/decor.zig");
    _ = @import("tests/review35c.zig");
    _ = @import("tests/review35f.zig");
    _ = @import("tests/review35e.zig");
    _ = @import("tests/review35d.zig");
    _ = @import("tests/legacy36.zig");
    _ = @import("tests/legacy36_selectors.zig");
    _ = @import("tests/review36a.zig");
    _ = @import("tests/calc_r38.zig");
    _ = @import("tests/object_view_box.zig");
    _ = @import("tests/svg_geometry.zig");
    _ = @import("tests/review39a.zig");
    _ = @import("tests/base_select.zig");
    _ = @import("tests/review39b.zig");
    _ = @import("tests/scroll_markers.zig");
    _ = @import("tests/review40c.zig");
    _ = @import("tests/visited_r40.zig");
    _ = @import("tests/review40e.zig");
    _ = @import("tests/scrollbar_parts.zig");
    _ = @import("tests/review41a.zig");
}
