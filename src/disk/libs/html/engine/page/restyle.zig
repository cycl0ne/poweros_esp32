// SPDX-License-Identifier: MIT
//! A page styled again where its program gives an element a state - the
//! pointer over it, the focus, the target - for what that state
//! reaches only (`Page.setState`; the html and css plan's E50).
//!
//! **What changes.** The elements whose states change are the one given
//! a state and the one that had it, and for `:hover`, `:active` and the
//! `-within`s the elements they are in up to the one both are in. For
//! each, the cascade says what its sheets' rules reach (css.library
//! 1.14's `StateEffects`): the element, what it holds, its later
//! siblings and what they hold - or any element, for a state in
//! `:has()` and the like, and the page is styled again whole.
//!
//! **Styled again.** The cascade's walk is begun again with its styles
//! kept (`RestartCascade`), and walks down to each element reached: the
//! elements above it, and the siblings before each of them, are entered
//! as the first walk entered them - in their places, with their marks
//! for `:has()` and their declarations -, what else they hold passed
//! over. Each element entered is styled again, and an element answered
//! as before is answered the same style: what did not change is the
//! same pointer, and what is in it is passed over too, unless a state
//! reaches it. An element whose style changed has what it holds styled
//! again, for what it inherits. Those reached have their
//! pseudo-elements' styles asked again as the builder asked them.
//!
//! **Styled ahead** (since 1.57): where the cascade styles on several
//! tasks and the walk will style at least `ahead_least` elements known
//! before it - those above the elements reached, the siblings before
//! each, those reached and what is reached within them -, those are
//! gathered first and styled ahead on its workers, as the builder's
//! first walk gathers a page (`build.zig`); then the walk hands each by
//! its place, and what else an element whose style changed holds is
//! styled in the walk.
//!
//! **Painted again.** Where what changed is drawn and nothing of where
//! anything is - colours, backgrounds, shadows, outlines, decorations,
//! a transform or a filter for another, the caret, the pointer
//! (`paintOnly`) - each box of an element that changed, and each item
//! of its lines, is given the new style for the old one, an inline
//! `<svg>` its picture made again, and the page is painted again, not
//! laid out; those boxes kept (`Page.restyled`), what they drew is what
//! is compared with what they draw (`damage.ofBoxes`). Anything else - a box's size or kind, a pseudo-element
//! that comes or goes, a box in a style the builder made of the
//! element's (a field's, a marker's picture's), a first line's style -
//! and the page is styled and laid out again whole. The boxes and items
//! are found by their elements, as the first restyle after a layout put
//! them (`Owned`): what an element that changed has, not every box.
//!
//! **An `<svg>` that draws `<foreignObject>`s** (since 1.61), as Chrome
//! 158 restyles one - the foreignObject a layout root of its own, its
//! svg's graphics drawn alone -: walked into (`SvgAgain`), its file
//! written again as `Builder.inlineSvgOf` writes it, every element of it
//! styled again; what each foreignObject holds walked as any element's,
//! its box's style made again where its element, its svg or the SVG
//! elements between changed (`foreignStyleOf`). Where what places it is
//! as it was (`samePlace`) and what changed is drawn alone, the page is
//! painted again: the stretches of its graphics given to the svg's box
//! where they differ (`Box.svg_items`). A change that lays out otherwise
//! lays the page out again whole, as anywhere else.
//!
//! **Moving.** Each element styled again keeps its animations up
//! (`animate.zig`); where a state changed its style, its transitions
//! start from its style before (`StartTransitions`). A frame of the
//! page's animations (`moving`) styles again the elements that move as
//! a state given each would, and comes to the same: painted again, or
//! styled and laid out again whole.

const std = @import("std");
const css = @import("sdk").css;
const sdk_html = @import("sdk").html;
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const PointerMap = memory_mod.PointerMap;
const tree = @import("../tree.zig");
const walk = @import("../walk.zig");
const flat = @import("../flat.zig");
const box_mod = @import("box.zig");
const build_mod = @import("build.zig");
const fields = @import("fields.zig");
const langfont = @import("langfont.zig");
const pictures_mod = @import("pictures.zig");
const page_mod = @import("page.zig");
const animate = @import("animate.zig");
const inline_svg = @import("inline_svg.zig");
const custom_bars = @import("custom_bars.zig");

const Box = box_mod.Box;
const Node = tree.Node;
const Page = page_mod.Page;
const Error = memory_mod.PageError;

/// What an element was styled as when the page was last styled, and
/// what the builder asked of it: what a restyle compares with.
pub const Record = struct {
    /// Its place among the document's elements, in the order a walk
    /// enters them: where its marks for `:has()` are.
    order: u32,
    style: *const css.Style,
    /// Its `::before`, `::after`, `::selection` and `::target-text` were
    /// asked for, and answered these - null for none.
    pseudos: bool = false,
    before: ?*const css.Style = null,
    after: ?*const css.Style = null,
    selection: ?*const css.Style = null,
    target_text: ?*const css.Style = null,
    /// Its `::marker` was asked for, and answered this.
    marked: bool = false,
    marker: ?*const css.Style = null,
    /// A block container: its `::first-line` and `::first-letter` were
    /// asked for; it has one of them.
    container: bool = false,
    own_firsts: bool = false,
    /// What it holds may be on a first formatted line, in a style made
    /// of its.
    line: bool = false,
    /// An `<svg>` drawn as a picture of what it holds.
    svg: bool = false,
    /// One that draws `<foreignObject>`s, whose boxes it holds (since
    /// 1.59): walked into as it is styled again (`SvgAgain`, since 1.61).
    /// Its file is written again at its style's effective zoom
    /// (`box.zoomOf`, since 1.66).
    foreign: bool = false,
    /// Its bars' parts' styles were asked for (a scroll container, the
    /// root or the body; `custom_bars.entered`, since 1.79), and
    /// answered these - null for none.
    bars_asked: bool = false,
    bars: ?*const custom_bars.Custom = null,
};

pub const Records = PointerMap(Record);

/// The boxes and the items of lines of each element - its own, its
/// texts', and those of the anonymous boxes in them (`ownerOf`) -, as
/// the page is laid out: where a restyle finds those of the elements
/// whose styles changed, the boxes not walked again each time. Made by
/// the first restyle after a layout (`ownedOf`), given back as the page
/// is laid out again (`Page.owned`). Only an element with a record can
/// be styled again: those of the others are left out.
pub const Owned = struct {
    made: bool = false,
    /// Each element's last box in `boxes` and last run of items in
    /// `runs`, by its place in the walk (`Record.order`); each of those
    /// links to the one of the same element before it.
    heads: List(Heads) = .{},
    boxes: List(BoxLink) = .{},
    runs: List(ItemRun) = .{},
    /// The boxes of no element.
    loose: List(*Box) = .{},

    pub fn deinit(o: *Owned, m: Memory) void {
        o.heads.deinit(m);
        o.boxes.deinit(m);
        o.runs.deinit(m);
        o.loose.deinit(m);
        o.* = .{};
    }

    /// The heads of the element with the record `rec`; none where it has
    /// no box nor item.
    fn headsOf(o: *const Owned, rec: *const Record) Heads {
        return if (rec.order < o.heads.len) o.heads.items()[rec.order] else .{};
    }
};

/// Where an element's chains of boxes and of runs of items begin; `none`
/// for none.
const Heads = struct { box: u32 = none, run: u32 = none };
const none = std.math.maxInt(u32);

/// A box, and where the box of the same element before it is.
const BoxLink = struct { box: *Box, next: u32 };

/// Items of an element's one after another in a block's lines, and
/// where the run of the same element before them is.
const ItemRun = struct { first: [*]box_mod.Item, count: u32, next: u32 };

pub const Outcome = enum {
    /// No style changed: nothing is drawn otherwise.
    unseen,
    /// The boxes have their new styles: the page is to be painted again.
    painted,
    /// The page is to be styled and laid out again whole.
    whole,
};

/// What the walk is to do at an element: style it again, style again
/// what it holds, and walk to the elements reached that it holds.
const reached: u8 = 1;
const reached_within: u8 = 2;
const above: u8 = 4;

/// An element whose states change, and which (`css.ElementState`'s
/// bits).
const Flip = struct { node: *const Node, states: u64 };

/// `css.ElementState`'s defaults, which `StateEffects` reads a change
/// against: `defined` is true.
const default_states: u64 = @bitCast(css.ElementState{});

/// An element the walk is in.
const Level = struct {
    style: *const css.Style,
    /// What it holds is reached: each element in it styled again.
    within: bool,
    /// Each child is entered - what it holds is reached, or its style
    /// changed -; else those up to `last`, the last an element reached
    /// is or is in, and none after it (`passed`).
    all: bool,
    last: ?*const Node,
    passed: bool,
    /// Styled in the walk though what it reaches was styled ahead
    /// (`build.Builder.Styled.loose`): so is what it holds (since 1.57).
    loose: bool = false,
    kind: LevelKind = .element,
};

/// What an element the walk is in is (since 1.61): one walked as the
/// builder walks it; an `<svg>` that draws `<foreignObject>`s or an SVG
/// element in one, whose file is written again as each child is walked
/// (`SvgAgain`); a foreignObject it draws, what it holds walked as any
/// element's.
const LevelKind = enum { element, svg, graphic, foreign };

/// An `<svg>` that draws `<foreignObject>`s styled again (since 1.61):
/// its file written again as the walk goes through what it holds, each
/// of its elements styled again as `Builder.inlineSvgOf` styles them -
/// at its place counted from the svg's, `order` and `at` -, its
/// foreignObjects' boxes met in order (`next`), the svg's box's
/// children.
const SvgAgain = struct {
    svg: inline_svg.Svg,
    box: *Box,
    style: *const css.Style,
    order: u32,
    at: u32 = 1,
    next: ?*Box,
};

/// What an `<svg>` that draws foreignObjects draws now (`Box.svg_items`),
/// null where it did not change, and what the pointer finds in it
/// (`Box.svg_hit`, since 1.62).
const SvgSlot = struct { box: *Box, items: ?[]const box_mod.SvgItem, hit: *pictures_mod.SvgHit };

/// A drawn foreignObject's SVG elements as they are styled now
/// (`Foreign.chain`).
const ChainSlot = struct { foreign: *box_mod.Foreign, chain: []const box_mod.SvgAncestor };

/// A scroll container's bars' parts' styles that paint them otherwise
/// and place them alike (`custom_bars.Custom.placesSame`, r41's review):
/// those it had, `had`, and those it is given, kept in the builder's
/// pool - its boxes and the root box that drew `had` drawing them.
const BarSlot = struct { rec: *Record, had: *const custom_bars.Custom, to: *const custom_bars.Custom };

/// A scroll container's bars' parts asked again (`walkTo`): false where
/// they are others the page is to be built again for; where they paint
/// otherwise alone - a thumb's colour on its container's `:hover` -,
/// kept in `slots` to be painted again. On a frame of its own: a
/// `Custom` is larger than `walkTo`'s frame may grow by.
noinline fn barsAgain(b: *build_mod.Builder, s: @FieldType(page_mod.Options, "styler"), cascade: *css.Cascade, element: *css.Element, style: *const css.Style, rec: *Record, m: Memory, slots: *List(BarSlot)) Error!bool {
    var again: custom_bars.Custom = .{};
    const found = custom_bars.ask(s, cascade, element, custom_bars.cornerPresent(style), &again);
    if (found != (rec.bars != null)) return false;
    const had = rec.bars orelse return true;
    if (had.same(&again)) return true;
    if (!had.placesSame(&again)) return false;
    const kept = b.pool.create(custom_bars.Custom) orelse return error.OutOfMemory;
    kept.* = again;
    try slots.append(m, .{ .rec = rec, .had = had, .to = kept });
    return true;
}

/// The fewest elements a restyle styles before they are styled ahead on
/// the cascade's workers (since 1.57), as many as css.library styles
/// ahead at least.
const ahead_least = build_mod.ahead_least;

/// An element the walk that gathers is in (`gatherTo`): as `Level`
/// without the style, the style not changed.
const Known = struct { within: bool, all: bool, last: ?*const Node, passed: bool };

/// An element whose styles changed: its own, its `::before`'s, its
/// `::after`'s and its marker's, as they were and are; an `<svg>`'s
/// picture made again.
const Change = struct {
    node: *const Node,
    old: [4]?*const css.Style,
    new: [4]?*const css.Style,
    picture: ?*const pictures_mod.Picture = null,
    /// What the pointer finds in that picture (since 1.62).
    svg_hit: ?*pictures_mod.SvgHit = null,
    /// The element's own style now, for its record, where its box's -
    /// `old[0]` and `new[0]` - is made of it: a drawn foreignObject's
    /// (since 1.61).
    own: ?*const css.Style = null,

    /// The style a box or an item of the element's in the style `style`
    /// is in now; null for one not of these.
    fn newOf(c: *const Change, style: *const css.Style) ?*const css.Style {
        for (c.old, c.new) |o, n| {
            if (o == style) return n;
        }
        return null;
    }
};

/// The style a box of a change's element, or an item of a line of it,
/// in `style` is given: `Change.newOf`'s; for a checkbox or a radio
/// button the system draws, in the style made of its element's
/// (`Builder.checkStyle`), the one made of its new style. Null where it
/// cannot be told (since 1.57).
fn restyledOf(b: *build_mod.Builder, lang: *langfont.Cache, c: *const Change, box: *const Box, style: *const css.Style) Error!?*const css.Style {
    if (c.newOf(style)) |to| return to;
    // An outside marker's or its text's, its white space set apart:
    // the same of the new (`Builder.outsideSpaces`, since 1.78).
    for (c.old[0..], c.new[0..]) |was, now| {
        const kept = was orelse continue;
        if (now != null and build_mod.Builder.spacesOf(style, kept)) return try b.outsideSpaces(now.?);
    }
    // One made for a script (`langfont.zig`, since 1.64): made again of
    // the new style - a checkbox's too, of the one made of it below.
    const for_script = lang.made.get(style);
    if (for_script) |made| {
        if (c.newOf(made.original)) |to| return try lang.styleFor(b.memory, b.pool, to, made.script);
    }
    const plain = if (for_script) |made| made.original else style;
    const was = c.old[0] orelse return null;
    const now = c.new[0] orelse return null;
    const themed = b.themed orelse return null;
    const made = themed.get(was) orelse return null;
    if (made.* != plain or !fields.drawnCheck(box.field, now)) return null;
    const checked = try b.checkStyle(now);
    return if (for_script) |s| try lang.styleFor(b.memory, b.pool, checked, s.script) else checked;
}

const Slot = struct { at: *(*const css.Style), to: *const css.Style };
const PictureSlot = struct { box: *Box, to: *const pictures_mod.Picture };
const HitSlot = struct { box: *Box, hit: *pictures_mod.SvgHit };

/// The page styled again for its states, as they were `was` and are
/// now (`page.user`), where it was laid out and the styler can tell
/// what a state reaches; what is to be done after.
pub fn restyle(page: *Page, was: walk.UserStates) Error!Outcome {
    const s = page.options.styler;
    const effects = s.vtable.stateEffects orelse return .whole;
    if (s.vtable.restart == null) return .whole;
    const cascade = page.cascade orelse return .whole;
    if (!page.laid or page.root == null or page.records.count == 0) return .whole;
    const m = page.memory;

    var flips: List(Flip) = .{};
    defer flips.deinit(m);
    const now = page.user;
    try flipped(&flips, m, was.hover, now.hover, .{}, .{ .hover = true }, false);
    try flipped(&flips, m, was.active, now.active, .{}, .{ .active = true }, false);
    try flipped(&flips, m, was.focus, now.focus, .{ .focus = true }, .{ .focus_within = true }, true);
    try flipped(&flips, m, if (was.focus_visible) was.focus else null, if (now.focus_visible) now.focus else null, .{ .focus_visible = true }, .{}, false);
    try flipped(&flips, m, was.target, now.target, .{ .target = true }, .{ .target_within = true }, false);
    if (flips.len == 0) return .unseen;

    var b = builderFor(page, cascade);
    defer b.deinit();

    // What their rules reach.
    var flags: PointerMap(u8) = .{};
    defer flags.deinit(m);
    var targets: List(*const Node) = .{};
    defer targets.deinit(m);
    for (flips.items()) |f| {
        const element = try b.describer.describe(f.node, .{ .index = 1, .count = 1, .type_index = 1, .type_count = 1, .slotted = flat.isSlotted(f.node) }, null);
        const reach = effects(s.context, cascade, &element, @bitCast(f.states ^ default_states));
        if (reach & css.CSSSE_ANCESTORS != 0) return .whole;
        if (reach & css.CSSSE_SELF != 0) try mark(&flags, &targets, m, f.node, reached);
        if (reach & css.CSSSE_DESCENDANTS != 0) try mark(&flags, &targets, m, f.node, reached_within);
        if (reach & css.CSSSE_SIBLINGS != 0) {
            var at = f.node.next;
            while (at) |n| : (at = n.next) {
                if (n.kind == tree.ELEMENT) try mark(&flags, &targets, m, n, reached | reached_within);
            }
        }
    }
    if (targets.len == 0) return .unseen;
    // A scroll marker or button their rules reach - `#s:hover
    // ::scroll-button(right)` -, which only a whole build makes again
    // (since 1.77).
    if (page.scroll_subjects.len > 0 and scrollReached(page, &flags)) return .whole;
    return walkTo(page, &b, &flags, &targets, true);
}

/// The elements whose animations or transitions ran styled again at the
/// page's time (`animate.zig`), as a state given each would style it
/// alone - and what it holds where its style changed.
pub fn moving(page: *Page, nodes: []const *const Node) Error!Outcome {
    const s = page.options.styler;
    if (s.vtable.restart == null) return .whole;
    const cascade = page.cascade orelse return .whole;
    if (!page.laid or page.root == null or page.records.count == 0) return .whole;
    const m = page.memory;
    var b = builderFor(page, cascade);
    defer b.deinit();
    var flags: PointerMap(u8) = .{};
    defer flags.deinit(m);
    var targets: List(*const Node) = .{};
    defer targets.deinit(m);
    for (nodes) |n| try mark(&flags, &targets, m, n, reached);
    if (targets.len == 0) return .unseen;
    return walkTo(page, &b, &flags, &targets, false);
}

/// The style the page's root element was given; null where it has
/// none.
fn rootStyleOf(page: *const Page) ?*const css.Style {
    var child = page.document.node.first;
    while (child) |c| : (child = c.next) {
        if (c.kind != tree.ELEMENT) continue;
        const rec = page.records.get(c) orelse return null;
        return rec.style;
    }
    return null;
}

/// A builder for styling elements again as the page's last walk styled
/// them.
pub fn builderFor(page: *Page, cascade: *css.Cascade) build_mod.Builder {
    var b = build_mod.Builder.init(page.memory, &page.boxes, page.options.styler, page.options.unicode_base, cascade, &page.options.settings, page.document.flags & sdk_html.HTMLDF_XML == 0);
    b.abort = &page.abort;
    b.initial_letter = page.options.initial_letter;
    b.box_reflect = page.options.box_reflect;
    b.object_view_box = page.options.object_view_box;
    b.svg_geometry = page.options.svg_geometry;
    b.scroll_markers = page.options.scroll_markers;
    b.scrollbar_parts = page.options.scrollbar_parts;
    b.scroll_marks = &page.scroll_marks;
    b.describer.scroll_marks = &page.scroll_marks;
    b.describer.visited = &page.visited;
    b.nested_marker = page.options.nested_marker;
    b.describer.user = page.user;
    b.describer.trees = &page.trees;
    b.describer.forms = &page.forms;
    b.forms = &page.forms;
    b.describer.top = &page.top;
    b.top = &page.top;
    b.describer.containers = &page.containers;
    b.describer.motions = &page.motions;
    b.describer.time = page.time;
    b.pictures = &page.pictures;
    b.nested_owner = page;
    b.lang_fonts = &page.lang_fonts;
    // The ids as the tree has them now (since 1.62).
    page.svg_ids.forget(page.memory);
    page.svg_ids.external = page.externalDocuments();
    page.svg_ids.wide_filters = page.options.filter_base;
    b.svg_ids = &page.svg_ids;
    b.mask_types = &page.mask_types;
    b.themed = &page.themed;
    b.media = &page.media;
    b.describer.media = &page.media;
    b.mark_words = page.mark_words;
    return b;
}

/// The walk to the elements `flags` marks, styling each again, and what
/// came of it: the boxes given their new styles where only what is drawn
/// changed. `states`: a state changed - the elements' transitions are
/// started from their styles before.
fn walkTo(page: *Page, b: *build_mod.Builder, flags: *PointerMap(u8), targets: *List(*const Node), states: bool) Error!Outcome {
    const s = page.options.styler;
    const restart = s.vtable.restart.?;
    const cascade = page.cascade.?;
    const m = page.memory;
    // The elements of the inline `<svg>`s written again: their
    // transitions started where a state changed (since 1.64).
    b.svg_states = states;
    defer if (b.motion_started) {
        page.motion_started = true;
    };
    // Their attributes' lengths in units of the root's font as the page
    // styled it (`Builder.svgUnits`, since 1.64).
    b.root_style = rootStyleOf(page);
    for (targets.items()) |t| {
        var at = flat.parentOf(t);
        while (at) |n| : (at = flat.parentOf(n)) {
            if (n.kind != tree.ELEMENT) break;
            if (flags.get(n)) |v| {
                if (v.* & above != 0) break;
                v.* |= above;
            } else try flags.put(m, n, above);
        }
    }

    // The walk to them; what it will style, where that is many, styled
    // ahead on the cascade's workers first (since 1.57).
    restart(s.context, cascade);
    if (b.settings.workers > 1 and s.vtable.gather != null and s.vtable.styleAhead != null and
        (try gatherTo(page, null, flags)).? >= ahead_least)
    {
        if (try gatherTo(page, b, flags)) |count| {
            if (count > 0) b.ahead = s.vtable.styleAhead.?(s.context, cascade, build_mod.ahead_pseudos) > 0;
        }
        // Not styled ahead - the cascade stopped taking them, the first
        // too, or styled none -: the walk that gathered ended, begun
        // again for the walk that styles.
        if (!b.ahead) restart(s.context, cascade);
    }
    // What was styled ahead given back once the walk has answered it.
    defer if (b.ahead) restart(s.context, cascade);
    var changes: List(Change) = .{};
    defer changes.deinit(m);
    var levels: List(Level) = .{};
    defer levels.deinit(m);
    // The `<svg>`s that draw foreignObjects the walk is in, the
    // innermost last, and what they and their foreignObjects draw now
    // (since 1.61).
    var svgs: List(SvgAgain) = .{};
    defer {
        for (svgs.items()) |*a| a.svg.deinit();
        svgs.deinit(m);
    }
    var svg_slots: List(SvgSlot) = .{};
    defer svg_slots.deinit(m);
    var chain_slots: List(ChainSlot) = .{};
    defer chain_slots.deinit(m);
    var bar_slots: List(BarSlot) = .{};
    defer bar_slots.deinit(m);
    // The flat tree, as the builder walked it: a shadow tree entered
    // where its host's children are walked.
    var w = try walk.Walk.initFlat(m, page.document.node);
    defer w.deinit();
    while (try w.next()) |event| switch (event) {
        // An SVG element's text written into its file again.
        .text => |n| if (levels.len > 0) switch (levels.items()[levels.len - 1].kind) {
            .svg, .graphic => try svgs.items()[svgs.len - 1].svg.text(n),
            .element, .foreign => {},
        },
        .leave => |n| {
            s.vtable.leave(s.context, cascade);
            const done = levels.pop().?;
            switch (done.kind) {
                .element => {},
                .graphic, .foreign => try svgs.items()[svgs.len - 1].svg.leave(n),
                .svg => {
                    const again = &svgs.items()[svgs.len - 1];
                    const kept = try svgAgainDone(page, b, again, &svg_slots);
                    again.svg.deinit();
                    _ = svgs.pop();
                    if (!kept) return .whole;
                    if (svgs.len == 0) w.with_text = false;
                },
            }
        },
        .enter_shadow => if (!s.vtable.enterShadowTree(s.context, cascade)) return error.OutOfMemory,
        .leave_shadow => s.vtable.leaveShadowTree(s.context, cascade),
        .enter => |e| {
            const parent: ?*Level = if (levels.len > 0) &levels.items()[levels.len - 1] else null;
            // An element of an `<svg>` written again (since 1.61).
            if (parent) |p| if (p.kind == .svg or p.kind == .graphic) {
                if (!try enterInSvg(page, b, &w, e.node, e.place, p.*, &svgs.items()[svgs.len - 1], &levels, flags, &changes, &chain_slots)) return .whole;
                continue;
            };
            const f: u8 = if (flags.get(e.node)) |v| v.* else 0;
            const wanted = if (parent) |p| !p.passed else f != 0;
            if (parent) |p| {
                if (!p.all and p.last == e.node) p.passed = true;
            }
            const record = page.records.get(e.node);
            if (!wanted or record == null) {
                // Not styled by the first walk either, or of no use.
                w.skipChildren();
                continue;
            }
            const rec = record.?;
            const marks: ?[*]u32 = if (page.mark_words > 0) page.has_marks[rec.order * page.mark_words ..].ptr else null;
            var element: css.Element = undefined;
            const st = try b.styledKept(e.node, e.place, marks, rec.order, b.kept_nodes.get(e.node), if (parent) |p| p.loose else false, &element, if (parent) |p| p.style else null);
            defer b.drop(st);
            const style = st.style;
            // Its animations kept up; its transitions started where a
            // state changed its style (`animate.zig`).
            if (states and style != rec.style) if (s.vtable.startTransitions) |start| {
                const had = if (page.motions.of(e.node)) |mo| mo.transitions != null else false;
                if (had or animate.transitions(style)) {
                    if (start(s.context, cascade, &element, rec.style, style)) page.motion_started = true;
                }
            };
            try page.motions.styled(m, e.node, style, page.time, element.transitions);
            const in_within = if (parent) |p| p.within else false;
            const within = in_within or f & reached_within != 0;
            const own_changed = style != rec.style;
            // Its fallbacks' styles are made as it is built (since 1.72).
            if (page.options.anchors and own_changed and (style.position.try_count != 0 or rec.style.position.try_count != 0)) return .whole;
            // Not shown before, nor now: nothing of it or in it is drawn.
            if (style.box.display.box == .none and rec.style.box.display.box == .none) {
                s.vtable.leave(s.context, cascade);
                w.skipChildren();
                continue;
            }
            var change = Change{
                .node = e.node,
                .old = .{ rec.style, rec.before, rec.after, rec.marker },
                .new = .{ style, rec.before, rec.after, rec.marker },
            };
            if (f & reached != 0 or in_within or own_changed) {
                // Its pseudo-elements asked again, as the builder asked
                // them: those that are drawn in styles made of other
                // boxes' as they were.
                if (rec.line and own_changed) return .whole;
                if (rec.pseudos) {
                    change.new[1] = s.vtable.stylePseudo(s.context, cascade, .before);
                    change.new[2] = s.vtable.stylePseudo(s.context, cascade, .after);
                    if (s.vtable.styleOver(s.context, cascade, .selection, 0, style) != rec.selection) return .whole;
                    if (s.vtable.styleOver(s.context, cascade, .target_text, 0, style) != rec.target_text) return .whole;
                }
                if (rec.marked) change.new[3] = s.vtable.stylePseudo(s.context, cascade, .marker);
                // Its bars' parts asked again: any other, the page built
                // again (since 1.79).
                if (rec.bars_asked) if (!try barsAgain(b, s, cascade, &element, style, rec, m, &bar_slots)) return .whole;
                if (rec.container) {
                    if (rec.own_firsts) return .whole;
                    if (s.vtable.styleOver(s.context, cascade, .first_line, 0, style) != null) return .whole;
                    if (s.vtable.styleOver(s.context, cascade, .first_letter, 0, style) != null) return .whole;
                }
            }
            var changed = false;
            for (change.old, change.new) |o, n| {
                if (o == n) continue;
                // A pseudo-element that comes or goes, or a style that
                // lays out otherwise.
                if (!paintOnly(o orelse return .whole, n orelse return .whole, page.options.gaps, page.options.anchors)) return .whole;
                changed = true;
            }
            // Two of its boxes' styles the same before and not after:
            // which box has which cannot be told.
            for (0..4) |i| {
                for (i + 1..4) |j| {
                    if (change.old[i] != null and change.old[i] == change.old[j] and change.new[i] != change.new[j]) return .whole;
                }
            }
            const descend = within or own_changed or f & above != 0;
            if (rec.svg and rec.foreign and descend) {
                // What it holds drawn as a picture, but for the
                // foreignObjects whose boxes it holds: walked into, its
                // file written again as it is (since 1.61).
                const box = (try svgBoxOf(page, e.node, rec)) orelse return .whole;
                var svg = try inline_svg.Svg.init(m, e.node, style, b.settings.languages, box_mod.zoomOf(style));
                svg.ids = b.svg_ids;
                svg.out.external = if (b.svg_ids) |i| i.external else null;
                svg.out.units = b.svgUnits(e.node);
                svg.out.geometry = b.svg_geometry;
                svgs.append(m, .{ .svg = svg, .box = box, .style = style, .order = rec.order, .next = box.first }) catch |err| {
                    svg.deinit();
                    return err;
                };
                try levels.append(m, .{ .kind = .svg, .style = style, .within = within, .all = true, .last = null, .passed = false, .loose = st.loose });
                w.with_text = true;
            } else if (rec.svg) {
                // What it holds is drawn as a picture: made again.
                if (descend) {
                    change.picture = try b.inlineSvgOf(e.node, style, marks, rec.order, null, 0, box_mod.zoomOf(style)) orelse return .whole;
                    change.svg_hit = b.svg_hit;
                    changed = true;
                }
                s.vtable.leave(s.context, cascade);
                w.skipChildren();
            } else if (descend) {
                if (e.node.space == tree.NS_SVG) return .whole;
                const all = within or own_changed;
                const last = if (all) null else lastAbove(e.node, flags);
                try levels.append(m, .{ .style = style, .within = within, .all = all, .last = last, .passed = !all and last == null, .loose = st.loose });
            } else {
                s.vtable.leave(s.context, cascade);
                w.skipChildren();
            }
            if (changed) try changes.append(m, change);
        },
    };
    // What the pointer finds in each svg written again, as it is styled
    // now - a graphic's `cursor` too - (since 1.62); nothing else of it
    // drawn otherwise where its items are as they were.
    var drawn_slots: usize = 0;
    for (svg_slots.items()) |slot| {
        slot.box.svg_hit = slot.hit;
        if (slot.items != null) drawn_slots += 1;
    }
    if (changes.len == 0 and drawn_slots == 0 and chain_slots.len == 0 and bar_slots.len == 0) return .unseen;

    // The boxes and the items of lines in the old styles, each found in
    // its element's: all of them, or the page is laid out again.
    const owned = try ownedOf(page);
    var slots: List(Slot) = .{};
    defer slots.deinit(m);
    var pictures: List(PictureSlot) = .{};
    defer pictures.deinit(m);
    var hides: List(*Box) = .{};
    defer hides.deinit(m);
    var hits: List(HitSlot) = .{};
    defer hits.deinit(m);
    // Those given new styles or pictures kept for the page painted
    // again: what alone may be drawn otherwise (`damage.ofBoxes`); and
    // whether each changed in its opacity and its transform alone.
    page.restyled.clear();
    page.restyled_own.clear();
    page.restyled_moves = true;
    for (changes.items()) |*c| {
        const heads = owned.headsOf(page.records.get(c.node) orelse continue);
        var link = heads.box;
        while (link != none) : (link = owned.boxes.items()[link].next) {
            const box = owned.boxes.items()[link].box;
            if (box.line != null) return .whole;
            const to = try restyledOf(b, &page.lang_fonts, c, box, box.style) orelse return .whole;
            if (to != box.style) {
                try slots.append(m, .{ .at = &box.style, .to = to });
                try page.restyled.append(page.memory, box);
                try page.restyled_own.append(page.memory, box);
                if (!movesOnly(box.style, to)) page.restyled_moves = false;
                if (hiddenByStyle(box)) try hides.append(m, box);
            }
            if (c.svg_hit) |hit| {
                if (box.svg_hit != null) try hits.append(m, .{ .box = box, .hit = hit });
            }
            if (c.picture) |picture| {
                if (box.picture) |had| {
                    if (had != picture) {
                        if (had.width != picture.width or had.height != picture.height or !std.meta.eql(had.ratio, picture.ratio)) return .whole;
                        try pictures.append(m, .{ .box = box, .to = picture });
                        try page.restyled.append(page.memory, box);
                        page.restyled_moves = false;
                    }
                }
            }
        }
        link = heads.run;
        while (link != none) : (link = owned.runs.items()[link].next) {
            const run = owned.runs.items()[link];
            for (run.first[0..run.count]) |*item| {
                const to = try restyledOf(b, &page.lang_fonts, c, item.box, item.style) orelse return .whole;
                if (to != item.style) {
                    try slots.append(m, .{ .at = &item.style, .to = to });
                    try page.restyled.append(page.memory, item.box);
                    if (!movesOnly(item.style, to)) page.restyled_moves = false;
                }
            }
        }
    }
    // A box of no element in the style of one that changed: which it
    // is cannot be told.
    for (owned.loose.items()) |box| {
        for (changes.items()) |*c| {
            if (c.newOf(page.lang_fonts.originalOf(box.style)) != null) return .whole;
        }
    }
    for (slots.items()) |slot| slot.at.* = slot.to;
    for (hides.items()) |box| box.flags.hidden = box.style.text.visibility != .visible;
    for (pictures.items()) |p| p.box.picture = p.to;
    for (hits.items()) |h| h.box.svg_hit = h.hit;
    // What the `<svg>`s that draw foreignObjects draw, and what places
    // their foreignObjects (since 1.61).
    for (svg_slots.items()) |slot| {
        slot.box.svg_items = slot.items orelse continue;
        try page.restyled.append(page.memory, slot.box);
        page.restyled_moves = false;
    }
    for (chain_slots.items()) |slot| slot.foreign.chain = slot.chain;
    for (bar_slots.items()) |slot| {
        var link = owned.headsOf(slot.rec).box;
        while (link != none) : (link = owned.boxes.items()[link].next) {
            const box = owned.boxes.items()[link].box;
            if (box.custom_bars != slot.had) continue;
            box.custom_bars = slot.to;
            try page.restyled.append(page.memory, box);
        }
        // The body's drawn by the root box, for the viewport.
        if (page.root) |r| if (r.custom_bars == slot.had) {
            r.custom_bars = slot.to;
            try page.restyled.append(page.memory, r);
        };
        slot.rec.bars = slot.to;
        page.restyled_moves = false;
    }
    for (changes.items()) |c| {
        const r = page.records.get(c.node) orelse continue;
        r.style = c.own orelse c.new[0].?;
        r.before = c.new[1];
        r.after = c.new[2];
        r.marker = c.new[3];
    }
    return .painted;
}

/// The box of an `<svg>` that draws foreignObjects, with the record
/// `rec`: its replaced box, which holds their boxes; null where it is
/// not found (since 1.61).
fn svgBoxOf(page: *Page, node: *const Node, rec: *const Record) Error!?*Box {
    const owned = try ownedOf(page);
    var link = owned.headsOf(rec).box;
    while (link != none) : (link = owned.boxes.items()[link].next) {
        const box = owned.boxes.items()[link].box;
        if (box.node != node or box.pseudo != .none) continue;
        const first = box.first orelse continue;
        if (first.foreign != null) return box;
    }
    return null;
}

/// An element `walkTo` enters whose parent - `parent`, its level - is an
/// `<svg>` written again (`again`) or an SVG element in it (since 1.61):
/// styled again and written into the file - what it holds walked -, as
/// `Builder.inlineSvgOf` does; one the file leaves out passed over. A
/// drawn `<foreignObject>`, its box the svg box's next child: styled
/// again as an element whose box's style is made of its own
/// (`foreignStyleOf`), each of the SVG elements between it and the svg
/// placing it as it did (`samePlace`), and what it holds walked as any
/// element's. False where the page is to be laid out again whole.
/// Apart from the walk, its element's description off its frame.
noinline fn enterInSvg(page: *Page, b: *build_mod.Builder, w: *walk.Walk, node: *const Node, place: walk.Place, parent: Level, again: *SvgAgain, levels: *List(Level), flags: *PointerMap(u8), changes: *List(Change), chains: *List(ChainSlot)) Error!bool {
    const s = page.options.styler;
    const cascade = page.cascade.?;
    const m = page.memory;
    if (!again.svg.admits(node)) {
        w.skipChildren();
        again.at +|= @intCast(try walk.countFlat(m, node));
        return true;
    }
    const here = again.at;
    again.at +|= 1;
    const order = again.order +| here;
    const marks: ?[*]u32 = if (page.mark_words > 0) page.has_marks[order * page.mark_words ..].ptr else null;
    var element: css.Element = undefined;
    const st = try b.styled(node, place, marks, &element, parent.style);
    defer b.drop(st);
    const style = st.style;
    // Its animations kept up and its transitions started, as the
    // builder does for an svg's elements (since 1.64).
    if (try page.motions.styledInSvg(m, s, cascade, node, &element, style, page.time, b.svg_states)) page.motion_started = true;
    // Its geometry as it is now (`svg_clip.Shapes`, since 1.79).
    if (b.svg_geometry) try page.svg_ids.shapes.keep(m, node, style);
    const f: u8 = if (flags.get(node)) |v| v.* else 0;
    const within = parent.within or f & reached_within != 0;
    if (try again.svg.enter(node, style, parent.style) == .written) {
        try levels.append(m, .{ .kind = .graphic, .style = style, .within = within, .all = true, .last = null, .passed = false, .loose = st.loose });
        return true;
    }

    // A drawn foreignObject: what it holds is counted, not written.
    again.at = here +| @as(u32, @intCast(try walk.countFlat(m, node)));
    const box = again.next orelse return false;
    again.next = box.next;
    const fo = box.foreign orelse return false;
    if (box.node != node) return false;
    const rec = page.records.get(node) orelse return false;
    const own_changed = style != rec.style;
    if (own_changed and !(paintOnly(rec.style, style, page.options.gaps, page.options.anchors) and samePlace(rec.style, style))) return false;
    // Its `x` and `y` as they were, where its style places it (since
    // 1.79).
    if (own_changed and fo.geometry and !sameCorner(rec.style, style)) return false;
    // The SVG elements between, placing it as they did.
    const chain = again.svg.ancestors();
    if (chain.len != fo.chain.len) return false;
    for (chain, fo.chain) |now, was| {
        if (now.node != was.node) return false;
        if (now.style != was.style and !samePlace(was.style, now.style)) return false;
    }
    const made = try foreignStyleOf(b, box, rec.style, style, again.style, chain);
    if (made.chain.ptr != fo.chain.ptr) try chains.append(m, .{ .foreign = fo, .chain = made.chain });
    var change = Change{
        .node = node,
        .old = .{ box.style, rec.before, rec.after, rec.marker },
        .new = .{ made.style.?, rec.before, rec.after, rec.marker },
        .own = style,
    };
    // Its pseudo-elements asked again as the builder asked them (`build.
    // foreignOf`): no first letter for an element of SVG's.
    if (f & reached != 0 or parent.within or own_changed) {
        if (rec.line and own_changed) return false;
        if (rec.pseudos) {
            change.new[1] = s.vtable.stylePseudo(s.context, cascade, .before);
            change.new[2] = s.vtable.stylePseudo(s.context, cascade, .after);
            if (s.vtable.styleOver(s.context, cascade, .selection, 0, style) != rec.selection) return false;
            if (s.vtable.styleOver(s.context, cascade, .target_text, 0, style) != rec.target_text) return false;
        }
        if (rec.container) {
            if (rec.own_firsts) return false;
            if (s.vtable.styleOver(s.context, cascade, .first_line, 0, style) != null) return false;
        }
    }
    var changed = own_changed;
    for (change.old, change.new) |o, n| {
        if (o == n) continue;
        if (!paintOnly(o orelse return false, n orelse return false, page.options.gaps, page.options.anchors)) return false;
        changed = true;
    }
    for (0..4) |i| {
        for (i + 1..4) |j| {
            if (change.old[i] != null and change.old[i] == change.old[j] and change.new[i] != change.new[j]) return false;
        }
    }
    if (changed) try changes.append(m, change);
    if (!(within or own_changed or f & above != 0)) {
        // Nothing in it reached.
        w.skipChildren();
        try again.svg.leave(node);
        s.vtable.leave(s.context, cascade);
        return true;
    }
    const all = within or own_changed;
    const last = if (all) null else lastAbove(node, flags);
    try levels.append(m, .{ .kind = .foreign, .style = made.style.?, .within = within, .all = all, .last = last, .passed = !all and last == null, .loose = st.loose });
    return true;
}

/// The style of a drawn foreignObject's box `box` as its element is
/// styled `style` now, its svg `svg` and the SVG elements between
/// `chain` (`Builder.foreignStyle`), with what that is made of: the
/// box's own where they are as they were, one made before of the same
/// (`Foreign.made`), else made - with the groups of the box's style
/// where they come out the same, for what did not change to be the
/// same pointer -, `chain` kept in the builder's pool (since 1.61).
fn foreignStyleOf(b: *build_mod.Builder, box: *Box, own: *const css.Style, style: *const css.Style, svg: *const css.Style, chain: []const box_mod.SvgAncestor) Error!box_mod.ForeignMade {
    const fo = box.foreign.?;
    const now = box_mod.ForeignMade{ .style = box.style, .own = own, .svg = fo.svg.style, .chain = fo.chain };
    for ([_]box_mod.ForeignMade{ now, fo.made[0], fo.made[1] }) |k| {
        if (k.style != null and k.own == style and k.svg == svg and sameChain(k.chain, chain)) return k;
    }
    const was = box.style;
    const made: *css.Style = @constCast(try b.foreignStyle(style, svg, chain));
    if (sameGroup(css.Box, was.box, made.box)) made.box = was.box;
    if (sameGroup(css.Layout, was.layout, made.layout)) made.layout = was.layout;
    if (sameGroup(css.Containment, was.containment, made.containment)) made.containment = was.containment;
    const kept = b.pool.alloc(box_mod.SvgAncestor, chain.len) orelse return error.OutOfMemory;
    @memcpy(kept, chain);
    const out = box_mod.ForeignMade{ .style = made, .own = style, .svg = svg, .chain = kept };
    fo.made = .{ out, now };
    return out;
}

fn sameChain(a: []const box_mod.SvgAncestor, z: []const box_mod.SvgAncestor) bool {
    if (a.len != z.len) return false;
    for (a, z) |x, y| {
        if (x.node != y.node or x.style != y.style) return false;
    }
    return true;
}

/// Whether an SVG element styled `old`, and now `new`, places a
/// `<foreignObject>` that it is or holds where it did (`svg_space.place`):
/// its font's size, which its lengths' `em`s are of, its transforms and
/// their origin and box, its `width`, `height` and `overflow` as they
/// were (since 1.61).
fn samePlace(old: *const css.Style, new: *const css.Style) bool {
    if (old.font != new.font and !same(f32, &old.font.size, &new.font.size)) return false;
    const a = old.box;
    const z = new.box;
    if (a != z) {
        if (!same(@TypeOf(a.transform_count), &a.transform_count, &z.transform_count) or
            !same(@TypeOf(a.transforms), &a.transforms, &z.transforms) or
            !same(@TypeOf(a.transform_origin), &a.transform_origin, &z.transform_origin) or
            !same(@TypeOf(a.width), &a.width, &z.width) or !same(@TypeOf(a.height), &a.height, &z.height) or
            !same(@TypeOf(a.overflow_x), &a.overflow_x, &z.overflow_x)) return false;
    }
    const e = old.effects;
    const g = new.effects;
    if (e != g) {
        if (!same(@TypeOf(e.translate), &e.translate, &g.translate) or !same(@TypeOf(e.rotate), &e.rotate, &g.rotate) or
            !same(@TypeOf(e.scale), &e.scale, &g.scale) or !same(@TypeOf(e.transform_box), &e.transform_box, &g.transform_box)) return false;
    }
    return true;
}

/// Whether a foreignObject styled `old`, and now `new`, has its `x`
/// and `y` as they were (`svg_space.place`, since 1.79): only where its
/// style has the geometry properties (`Foreign.geometry`).
fn sameCorner(old: *const css.Style, new: *const css.Style) bool {
    if (old.shape == new.shape) return true;
    return same(css.LengthPercentage, &old.shape.x, &new.shape.x) and same(css.LengthPercentage, &old.shape.y, &new.shape.y);
}

/// An `<svg>` written again (`again`) left: its file finished and what
/// it draws made of it (`Box.svg_items`) - each stretch of its graphics
/// a picture, its foreignObjects their boxes, its groups' effects -,
/// kept in `slots` for its box where any differs from what it has, with
/// what the pointer finds in it (since 1.62).
/// False where it does not draw the same things in the same order - a
/// foreignObject or a group more or less: the page laid out again whole
/// (since 1.61). Apart from the walk, as `enterInSvg`.
noinline fn svgAgainDone(page: *Page, b: *build_mod.Builder, again: *SvgAgain, slots: *List(SvgSlot)) Error!bool {
    const box = again.box;
    if (again.next != null or box.svg_items.len == 0) return false;
    const written = try again.svg.finish();
    const h = written.hit;
    const hit = try page.pictures.keepHit(again.svg.root, h.file, h.split, h.close, h.targets);
    const had = box.svg_items;
    // Held against what it drew, item by item; made only where one
    // differs.
    var out: ?[]box_mod.SvgItem = null;
    var k: usize = 0;
    // The groups' filter primitives' styles (`SvgGroup.styled`).
    var kept_styles = box_mod.styledOf(had);
    for (written.items) |item| {
        const now: box_mod.SvgItem = switch (item) {
            .slice => |address| .{ .slice = (try page.pictures.findWritten(address)) orelse continue },
            .foreign => |i| .{ .foreign = foreignAt(box, i) orelse return false },
            .open => |g| .{ .open = try b.svgGroupOf(g, foreignAt(box, g.foreign), &page.pictures, &kept_styles) },
            .close => .close,
        };
        if (k == had.len or std.meta.activeTag(had[k]) != std.meta.activeTag(now)) return false;
        const differs = switch (now) {
            .slice => |p| p != had[k].slice,
            .foreign => |fo| if (fo != had[k].foreign) return false else false,
            .open => |g| !std.meta.eql(g, had[k].open),
            .close => false,
        };
        if (differs and out == null) {
            const room = b.pool.alloc(box_mod.SvgItem, had.len) orelse return error.OutOfMemory;
            @memcpy(room, had);
            out = room;
        }
        if (out) |o| o[k] = now;
        k += 1;
    }
    if (k != had.len) return false;
    // Its picture - the whole file - is not drawn while it draws items
    // (`Painter.replacedContent`), and keeps its size while the svg's
    // own style lays it out as before: left as it is, not made again
    // for nothing.
    try slots.append(page.memory, .{ .box = box, .items = out, .hit = hit });
    return true;
}

/// The box of an `<svg>`'s foreignObject `i`, counted from 0: its box's
/// child `i`.
fn foreignAt(svg: *Box, i: u32) ?*Box {
    var at = svg.first;
    var k: u32 = 0;
    while (at) |c| : (at = c.next) {
        if (k == i) return c;
        k += 1;
    }
    return null;
}

/// What `walkTo` will style that is known before it styles - the
/// elements above those `flags` marks, the siblings before each, those
/// reached and what those reached within hold; not what an element whose
/// style changes holds, nor what an inline `<svg>` does -, entered in
/// the same order. Without `b` counted up to `ahead_least`; with it each
/// handed to the cascade to be styled ahead (`Builder.gatherOne`), its
/// declarations kept by its node, and how many; null where the cascade
/// stopped taking them (since 1.57).
fn gatherTo(page: *Page, b: ?*build_mod.Builder, flags: *PointerMap(u8)) Error!?usize {
    const s = page.options.styler;
    const cascade = page.cascade.?;
    const m = page.memory;
    var levels: List(Known) = .{};
    defer levels.deinit(m);
    var w = try walk.Walk.initFlat(m, page.document.node);
    defer w.deinit();
    var count: usize = 0;
    while (try w.next()) |event| switch (event) {
        .text => {},
        .leave => {
            if (b != null) s.vtable.leave(s.context, cascade);
            _ = levels.pop();
        },
        .enter_shadow => if (b != null and !s.vtable.enterShadowTree(s.context, cascade)) return error.OutOfMemory,
        .leave_shadow => if (b != null) s.vtable.leaveShadowTree(s.context, cascade),
        .enter => |e| {
            const parent: ?*Known = if (levels.len > 0) &levels.items()[levels.len - 1] else null;
            const f: u8 = if (flags.get(e.node)) |v| v.* else 0;
            const wanted = if (parent) |p| !p.passed else f != 0;
            if (parent) |p| {
                if (!p.all and p.last == e.node) p.passed = true;
            }
            const record = page.records.get(e.node);
            if (!wanted or record == null) {
                w.skipChildren();
                continue;
            }
            const rec = record.?;
            if (b) |builder| {
                const marks: ?[*]u32 = if (page.mark_words > 0) page.has_marks[rec.order * page.mark_words ..].ptr else null;
                if (!try builder.gatherOne(e.node, e.place, marks, rec.order, true)) return null;
            } else if (count + 1 >= ahead_least) return count + 1;
            count += 1;
            const within = (if (parent) |p| p.within else false) or f & reached_within != 0;
            if ((within or f & above != 0) and !rec.svg) {
                const last = if (within) null else lastAbove(e.node, flags);
                try levels.append(m, .{ .within = within, .all = within, .last = last, .passed = !within and last == null });
            } else {
                if (b != null) s.vtable.leave(s.context, cascade);
                w.skipChildren();
            }
        },
    };
    return count;
}

/// The elements whose states change as the element that has one goes
/// from `old` to `new`, added to `flips`: `own` the states of that
/// element alone - and of the hosts of the shadow trees it is in, where
/// `hosts` (`:focus`) -, `chain` those of the elements it is in too, up
/// the flat tree - those set otherwise than their defaults.
fn flipped(flips: *List(Flip), m: Memory, old: ?*const Node, new: ?*const Node, own: css.ElementState, chain: css.ElementState, hosts: bool) Error!void {
    if (old == new) return;
    const own_bits = @as(u64, @bitCast(own)) ^ default_states;
    const chain_bits = @as(u64, @bitCast(chain)) ^ default_states;
    for ([2]?*const Node{ old, new }) |from| {
        var at = from;
        while (at) |n| : (at = flat.parentOf(n)) {
            if (n.kind != tree.ELEMENT) break;
            var bits: u64 = 0;
            if (hasOwn(n, old, hosts) != hasOwn(n, new, hosts)) bits |= own_bits;
            if (holds(n, old) != holds(n, new)) bits |= chain_bits;
            if (bits == 0) continue;
            for (flips.items()) |*f| {
                if (f.node == n) {
                    f.states |= bits;
                    break;
                }
            } else try flips.append(m, .{ .node = n, .states = bits });
        }
    }
}

fn holds(n: *const Node, x: ?*const Node) bool {
    return if (x) |y| flat.isInclusiveAncestor(n, y) else false;
}

/// Whether `n` has a state of its own where `x` has it: it is `x`, or
/// - `hosts` - a host of a shadow tree `x` is in.
fn hasOwn(n: *const Node, x: ?*const Node, hosts: bool) bool {
    const y = x orelse return false;
    return n == y or (hosts and n.shadow != null and flat.inShadowOf(n, y));
}

/// Whether the element of a scroll marker or button is among those
/// reached, or in one whose descendants are.
fn scrollReached(page: *const Page, flags: *const PointerMap(u8)) bool {
    for (page.scroll_subjects.items()) |s| {
        if (s.kind == .link) continue;
        if (flags.get(s.node)) |v| if (v.* & reached != 0) return true;
        var at = flat.parentOf(s.node);
        while (at) |n| : (at = flat.parentOf(n)) {
            if (flags.get(n)) |v| if (v.* & reached_within != 0) return true;
        }
    }
    return false;
}

fn mark(flags: *PointerMap(u8), targets: *List(*const Node), m: Memory, node: *const Node, flag: u8) Error!void {
    if (flags.get(node)) |v| {
        v.* |= flag;
        return;
    }
    try flags.put(m, node, flag);
    try targets.append(m, node);
}

/// The last child of `node` in the flat tree that is an element reached
/// or holds one: of its shadow root's children where it is a host, of
/// the nodes assigned to it where it is a slot that has them.
fn lastAbove(node: *const Node, flags: *const PointerMap(u8)) ?*const Node {
    var last: ?*const Node = null;
    var at = node.first;
    var host: ?*const Node = null;
    if (node.shadow) |shadow| {
        at = shadow.first;
    } else if (tree.isHtml(node, .slot)) {
        if (flat.treeHost(node)) |h| if (flat.slotAssigns(h, node)) {
            host = h;
            at = h.first;
        };
    }
    while (at) |c| : (at = c.next) {
        if (host != null and flat.assignedSlot(host.?, c) != node) continue;
        if (c.kind == tree.ELEMENT and flags.get(c) != null) last = c;
    }
    return last;
}

/// Whether the builder hides a box by its style's `visibility`: an
/// element's own box but a text or a line break, and a `<details>`'s
/// content; the rest are drawn by their styles alone.
fn hiddenByStyle(box: *const Box) bool {
    if (box.pseudo == .details_content) return true;
    if (box.pseudo != .none or box.flags.anonymous or box.kind == .text or box.kind == .line_break) return false;
    const n = box.node orelse return false;
    return n.kind == tree.ELEMENT;
}

/// The page's boxes and items of lines by their elements (`Owned`),
/// made where the page was laid out since: each box walked once.
fn ownedOf(page: *Page) Error!*const Owned {
    const o = &page.owned;
    if (o.made) return o;
    const m = page.memory;
    errdefer o.deinit(m);
    var stack: List(*Box) = .{};
    defer stack.deinit(m);
    // The element found last, and where its heads are: the boxes and
    // items of one element that follow each other not looked up again.
    var last: ?*const Node = null;
    var place: ?u32 = null;
    try stack.append(m, page.root.?);
    while (stack.pop()) |box| {
        if (box.next) |n| try stack.append(m, n);
        if (box.first) |n| try stack.append(m, n);
        if (box.marker) |n| try stack.append(m, n);
        if (ownerOf(box)) |owner| {
            if (owner != last) place = try placeOf(o, m, page, owner);
            last = owner;
            if (place) |p| {
                const heads = &o.heads.items()[p];
                try o.boxes.append(m, .{ .box = box, .next = heads.box });
                heads.box = @intCast(o.boxes.len - 1);
            }
        } else try o.loose.append(m, box);
        const lines = box.lines orelse continue;
        // The item before was of the same element, in the run this one
        // goes on.
        var on = false;
        for (lines.items) |*item| {
            const owner = ownerOf(item.box) orelse {
                on = false;
                continue;
            };
            if (owner != last) {
                place = try placeOf(o, m, page, owner);
                on = false;
            }
            last = owner;
            const p = place orelse continue;
            const heads = &o.heads.items()[p];
            if (on) {
                o.runs.items()[heads.run].count += 1;
            } else {
                try o.runs.append(m, .{ .first = @ptrCast(item), .count = 1, .next = heads.run });
                heads.run = @intCast(o.runs.len - 1);
                on = true;
            }
        }
    }
    o.made = true;
    return o;
}

/// Where the heads of `owner` are in `o`, made where they are not yet;
/// null for an element without a record.
fn placeOf(o: *Owned, m: Memory, page: *const Page, owner: *const Node) Error!?u32 {
    const rec = page.records.get(owner) orelse return null;
    while (o.heads.len <= rec.order) try o.heads.append(m, .{});
    return rec.order;
}

/// The element a box is of: its own, a text's, or for an anonymous one
/// the one of the box it is in.
fn ownerOf(box: *const Box) ?*const Node {
    var at: ?*const Box = box;
    while (at) |b| : (at = b.parent) {
        const n = b.node orelse continue;
        if (n.kind == tree.ELEMENT) return n;
        const p = n.parent orelse return null;
        return if (p.kind == tree.ELEMENT) p else null;
    }
    return null;
}

/// Whether an element styled `old` and now `new` is drawn otherwise but
/// laid out as it was: what differs is drawn alone - colours,
/// backgrounds, shadows, outlines, decorations, the corners, a
/// transform or a filter for another, SVG's painting, the caret and the
/// pointer, custom properties, `visibility` but `collapse`, a column
/// rule -, and nothing the builder makes boxes of: whether it is a
/// stacking context (`opacity` below 1 or not, a transform or none, a
/// filter or none) stays. Gap decorations (`gaps`: the styles have them,
/// since 1.72) are worked out as the container is laid out: one that
/// changes lays it out again. So does an anchor's transform (`anchors`:
/// the styles have anchor positioning, since 1.72).
pub fn paintOnly(old: *const css.Style, new: *const css.Style, gaps: bool, anchors: bool) bool {
    if (gaps and old.gaps != new.gaps) return false;
    // An anchor's transform: the boxes placed by it are laid out by
    // where it lands (`anchor.rectOf`, since 1.72).
    if (anchors and old.position.anchor_name.count > 0 and !sameTransform(old, new)) return false;
    if (old.font != new.font or old.list != new.list or old.position != new.position or old.shape != new.shape or
        old.generated != new.generated or old.layout != new.layout or old.grid != new.grid or old.containment != new.containment) return false;
    // A column rule is drawn alone.
    if (old.columns != new.columns and !sameBut(css.Columns, old.columns, new.columns, &.{ "rule_width", "rule_style", "rule_color" })) return false;
    if (old.text != new.text) {
        // `collapse` takes a table's row or column out.
        if (old.text.visibility != new.text.visibility and (old.text.visibility == .collapse or new.text.visibility == .collapse)) return false;
        // css.library 1.21's emphasis marks' colour is `currentcolor` at
        // first: it changes with `color`, and is drawn alone.
        if (!sameBut(css.Text, old.text, new.text, &.{ "color", "visibility", "text_underline_position", "text_underline_offset", "text_decoration_skip_ink", "text_emphasis_colour" })) return false;
    }
    if (old.box != new.box) {
        const a = old.box;
        const z = new.box;
        if ((a.opacity < 1) != (z.opacity < 1) or (a.transform_count > 0) != (z.transform_count > 0) or (a.filter_count > 0) != (z.filter_count > 0)) return false;
        if (!sameBut(css.Box, a, z, &.{ "opacity", "text_decoration_line", "text_decoration_style", "text_decoration_color", "text_decoration_thickness", "transform_origin", "filter_count", "filters", "transform_count", "transforms", "text_decoration_inset" })) return false;
    }
    if (old.edges != new.edges) {
        // A collapsed table border's colour is weighed as the table is
        // laid out; a shape a float makes may follow the corners.
        const d = new.box.display;
        if (d.internal != .none or d.inside == .table or new.layout.shape_outside.kind != .none) return false;
        if (!sameBut(css.Edges, old.edges, new.edges, &.{ "border_color", "radius", "border_three_d", "corner_shape" })) return false;
    }
    if (old.effects != new.effects) {
        const a = old.effects;
        const z = new.effects;
        if (a.translate.none != z.translate.none or a.rotate.none != z.rotate.none or a.scale.none != z.scale.none or
            (a.backdrop_filter_count > 0) != (z.backdrop_filter_count > 0)) return false;
        if (!sameBut(css.Effects, a, z, &.{
            "background_image_count", "background_images",  "background_blend_mode_count", "background_blend_modes",
            "background_clip_count",  "background_clips",   "box_shadow_count",            "box_shadows",
            "text_shadow_count",      "text_shadows",       "outline_style",               "outline_width",
            "outline_color",          "outline_color_auto", "outline_offset",              "outline_offset_inset",
            "border_image",           "object_position",    "backdrop_filter_count",       "backdrop_filters",
            "translate",              "rotate",             "scale",                       "text_stroke_width",
            "text_stroke_color",      "text_fill_color",    "border_shape",
        })) return false;
    }
    if (old.ui != new.ui and !sameBut(css.UI, old.ui, new.ui, &.{
        "accent_color_auto", "accent_color",    "caret_color_auto", "caret_color",        "caret_text_auto", "caret_text",
        "caret_shape",       "caret_animation", "cursor",           "cursor_image_count", "cursor_images",
    })) return false;
    // `background`, `painting` and `custom` are drawn alone.
    return true;
}

/// Whether an element styled `old` and now `new` differs in its
/// opacity and its transform alone - `transform`, `translate`, `rotate`,
/// `scale` and their origin -, and in what is not drawn: its custom
/// properties, its animations, the pointer. What its box's own group
/// does then is all that changes (`fx.Group.own`). Within `paintOnly`:
/// an opacity below 1 or not, a transform or none, as it was.
pub fn movesOnly(old: *const css.Style, new: *const css.Style) bool {
    if (!sameGroup(css.Font, old.font, new.font) or !sameGroup(css.Text, old.text, new.text) or
        !sameGroup(css.List, old.list, new.list) or !sameGroup(css.Painting, old.painting, new.painting) or
        !sameGroup(css.Edges, old.edges, new.edges) or !sameGroup(css.Position, old.position, new.position) or
        !sameGroup(css.Background, old.background, new.background) or !sameGroup(css.Shape, old.shape, new.shape) or
        !sameGroup(css.Generated, old.generated, new.generated) or !sameGroup(css.Layout, old.layout, new.layout) or
        !sameGroup(css.Grid, old.grid, new.grid) or !sameGroup(css.Containment, old.containment, new.containment) or
        !sameGroup(css.Columns, old.columns, new.columns)) return false;
    if (old.box != new.box and !sameBut(css.Box, old.box, new.box, &.{ "opacity", "transform_origin", "transform_count", "transforms" })) return false;
    if (old.effects != new.effects and !sameBut(css.Effects, old.effects, new.effects, &.{ "translate", "rotate", "scale" })) return false;
    if (old.ui != new.ui and !sameBut(css.UI, old.ui, new.ui, &.{ "cursor", "cursor_image_count", "cursor_images" })) return false;
    return true;
}

/// Whether two styles transform a box alike: `transform`, `translate`,
/// `rotate`, `scale` and the origin.
fn sameTransform(old: *const css.Style, new: *const css.Style) bool {
    const a = old.box;
    const z = new.box;
    if (a != z and !(a.transform_count == z.transform_count and a.transforms == z.transforms and same(css.TransformOrigin, &a.transform_origin, &z.transform_origin))) return false;
    const e = old.effects;
    const f = new.effects;
    return e == f or (same(@TypeOf(e.translate), &e.translate, &f.translate) and same(@TypeOf(e.rotate), &e.rotate, &f.rotate) and same(@TypeOf(e.scale), &e.scale, &f.scale));
}

fn sameGroup(comptime T: type, a: *const T, z: *const T) bool {
    return a == z or sameBut(T, a, z, &.{});
}

/// Whether two groups of a style are the same but in the fields
/// `except`.
fn sameBut(comptime T: type, a: *const T, z: *const T, comptime except: []const []const u8) bool {
    comptime for (except) |name| {
        if (!@hasField(T, name)) @compileError(@typeName(T) ++ " has no field " ++ name);
    };
    @setEvalBranchQuota(20000);
    inline for (@typeInfo(T).@"struct".fields) |field| {
        const skip = comptime for (except) |name| {
            if (std.mem.eql(u8, name, field.name)) break true;
        } else false;
        if (!skip and !same(field.type, &@field(a, field.name), &@field(z, field.name))) return false;
    }
    return true;
}

/// Whether two values' fields are the same - a number by its bits, a
/// pointer by its address -, as css.library compares the groups it
/// keeps once. Not byte for byte: two groups that differ in one field
/// may differ in the padding of the others.
fn same(comptime T: type, a: *const T, z: *const T) bool {
    switch (@typeInfo(T)) {
        .int, .bool, .@"enum" => return a.* == z.*,
        .float => {
            const Bits = std.meta.Int(.unsigned, @bitSizeOf(T));
            return @as(Bits, @bitCast(a.*)) == @as(Bits, @bitCast(z.*));
        },
        .pointer => |p| {
            if (p.size == .slice) return a.ptr == z.ptr and a.len == z.len;
            return a.* == z.*;
        },
        .optional => |o| switch (@typeInfo(o.child)) {
            .pointer => return a.* == z.*,
            else => {
                if (a.* == null or z.* == null) return a.* == null and z.* == null;
                return same(o.child, &a.*.?, &z.*.?);
            },
        },
        .@"struct" => |s| {
            if (s.layout == .@"packed") {
                const Bits = s.backing_integer.?;
                return @as(Bits, @bitCast(a.*)) == @as(Bits, @bitCast(z.*));
            }
            inline for (s.fields) |f| {
                if (!same(f.type, &@field(a.*, f.name), &@field(z.*, f.name))) return false;
            }
            return true;
        },
        .array => |arr| {
            for (a, z) |*x, *y| if (!same(arr.child, x, y)) return false;
            return true;
        },
        else => @compileError("restyle: no comparison for " ++ @typeName(T)),
    }
}
