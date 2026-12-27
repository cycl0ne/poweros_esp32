// SPDX-License-Identifier: MIT
//! Blocks laid out in normal flow (CSS 2's 10.3, 10.6 and 8.3.1, CSS
//! Box Sizing 3): each block's width from its containing block's, its
//! children stacked down it, their margins collapsing where they adjoin,
//! and its height from what they take; the lines of a block of inline
//! content are `line.zig`'s.
//!
//! **Margins collapse** as Blink's LayoutNG collapses them, by struts: a
//! strut is the margins that adjoin so far - the largest positive and
//! the most negative -, and a block hands its caller the strut that
//! collapses through its top edge (its own top margin, and its first
//! child's where nothing parts them), the one at its bottom edge, and
//! whether the two meet (a block of no height through which margins
//! collapse). The caller places it below what came before by the strut
//! that ends there. A flow root - the root, an inline block, a block
//! whose overflow is not visible, a table, a flex box, a grid - keeps
//! its children's margins inside.
//!
//! **Widths** solve CSS 2's equation of the margins, borders, paddings
//! and width with the containing block's, `auto` margins taking what is
//! left over, `min-width` and `max-width` then holding it in, and
//! `box-sizing` saying whether a width given is the content's or the
//! border box's. An inline block is as wide as its content asks, within
//! the room there is (shrink to fit), from its content's least and
//! greatest widths (`intrinsic`). A `text-align` of `-webkit-left`,
//! `-webkit-right` or `-webkit-center` - HTML's `<center>`'s and
//! `align`'s, css.library's own values since its 1.26 - puts the box's
//! block-level children narrower than it at the side it names, as
//! Blink does (`left`, `right` and `center` do not); beside floats, in
//! the room they leave, where their `auto` margins put them too. A
//! block-level child's `justify-self` - or its parent's `justify-items`
//! for `auto` - puts it ahead of those (`justifyOf`), as Chrome 158
//! does, an `auto` width as its content asks then. Sizes and places add
//! up saturating, as Blink's `LayoutUnit`s do: a page's `padding:
//! 99999999px` reaches as far as 32 bits of 64ths go.
//!
//! **A replaced box** - a picture - is as large as CSS 2's 10.3.2 and
//! 10.6.2 say: a size its style gives, the other side from it by its
//! ratio, else its natural size; held in by its least and greatest
//! sizes, by the table of 10.4 where both sides are its own; 300 by 150
//! pixels where it has no natural size. A drawn picture - an SVG
//! file's - may have a ratio and no size, or a side alone. Its
//! `aspect-ratio`, where not `auto`, is its ratio in place of its own.
//!
//! **A drawn `<foreignObject>`** (since 1.59), a child of its `<svg>`'s
//! replaced box, is laid out once the page is placed, its svg's size
//! known (`layOutForeigns`): its border box its `width` by `height` in
//! user units, a flow root at the svg's content box's corner, what it
//! holds in its own frame; the svg's viewBox and the transforms that
//! draw it elsewhere are its matrix (`svg_space.place`), which layout
//! never sees. What it holds reaches nowhere past its svg.
//!
//! **Kept for the layout**, as Blink keeps its layout results and
//! `MinMaxSizes`: a flex or grid item's last layout (`Box.laid`), given
//! again where it is laid out once more within the same; and each box's
//! least and greatest widths (`Box.sizes`), given again where they are
//! asked for once more within the same `Layout.measure` - not inside a
//! multi-column container's measure, a subgrid's or an orthogonal
//! flow's, nor while a MathML box lays out its children
//! (`Layout.math_target`), nor on a page that holds vertical boxes. Both
//! are in the layout's pool and forgotten with what a layout leaves
//! (`Page.forget`); a page styled again has new boxes.
//!
//! **A MathML box** (`Box.math`, since 1.53) lays out what it holds as
//! `math/layout.zig` says - a row, a fraction, scripts and the rest -,
//! from the least and greatest widths it gives too; its children each
//! as wide as their content asks, as inline blocks are.
//!
//! In the flow's own directions: a box's start side is the left one
//! where its containing block runs left to right, the right one where
//! it runs right to left; the block direction is down, until row 17
//! sets text vertically.

const std = @import("std");
const css = @import("sdk").css;
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const Pool = memory_mod.Pool;
const PointerMap = memory_mod.PointerMap;
const seam = @import("seam.zig");
const box_mod = @import("box.zig");
const custom_bars = @import("custom_bars.zig");
const line = @import("line.zig");
const hints = @import("hints.zig");
const tree = @import("../tree.zig");

/// Where a box that scrolls - its element's - was scrolled to, in 64ths
/// from its start (`Page.kept`).
pub const KeptScroll = struct { node: *const tree.Node, x: i32, y: i32 };
const table = @import("table.zig");
const float_mod = @import("float.zig");
const position = @import("position.zig");
const flex = @import("flex.zig");
const grid = @import("grid.zig");
const frameset_mod = @import("frameset.zig");
const shape_mod = @import("shape.zig");
const fields = @import("fields.zig");
const transform = @import("transform.zig");
const UnicodeBase = @import("sdk").interface.unicode.UnicodeBase;
const columns = @import("columns.zig");
const frame_mod = @import("frame.zig");
const math_layout = @import("math/layout.zig");
const svg_space = @import("svg_space.zig");
const trim = @import("trim.zig");
const ruby = @import("ruby.zig");
const letter_mod = @import("letter.zig");

const Box = box_mod.Box;
const Face = box_mod.Face;
const top = box_mod.top;
const right = box_mod.right;
const bottom = box_mod.bottom;
const left = box_mod.left;

pub const Error = memory_mod.PageError;

/// An element and the language its text is in (`Layout.languages`).
pub const KnownLanguage = struct {
    node: ?*const tree.Node = null,
    language: ?[]const u8 = null,
};

/// A measure of text the layout keeps (`Layout.keptMeasure`): the
/// kerning of a space with the character beside it in a face, as
/// `line.spaceKerning` measured it, or a piece's width shaped with what
/// is around it (`line.shapedWidth`) - `owner` the face or font, `bytes`
/// the text with what it was measured from and how, `how` which measure
/// (since 1.72).
pub const Measured = struct {
    owner: usize = 0,
    bytes: [64]u8 = undefined,
    len: u8 = 0,
    how: u8 = 0,
    value: i32 = 0,
};

/// How many measures a layout keeps (`Layout.measured`).
const measured_count = 1024;

/// What a page is laid out with: its fonts, and memory for what layout
/// leaves.
pub const Layout = struct {
    memory: Memory,
    /// The lines' arrays: given back whole before the page is laid out
    /// again.
    pool: *Pool,
    fonts: seam.Fonts,
    /// unicode.library (`page.Options.unicode_base`).
    unicode_base: *UnicodeBase,
    styler: seam.Styler,
    /// Where a word may break with a hyphen
    /// (`page.Options.hyphenation`); none, and `hyphens: auto` breaks as
    /// `manual` does.
    hyphenation: ?seam.Hyphenation = null,
    /// Whether the styles keep `text-justify` (`page.Options.
    /// text_justify`); else each line widens as `auto` has it.
    text_justify: bool = true,
    /// Whether the styles keep `text-box-trim` and `text-box-edge`
    /// (`page.Options.text_box`); else no line is trimmed.
    text_box: bool = true,
    /// Whether the styles keep `baseline-source` (`page.Options.
    /// baseline_source`); else an inline block is aligned by the
    /// baseline `auto` gives it.
    baseline_source: bool = true,
    /// Whether the styles keep `initial-letter` (`page.Options.
    /// initial_letter`); else none is laid out as one.
    initial_letter: bool = true,
    /// Whether the styles keep anchor positioning (`page.Options.
    /// anchors`); else nothing is placed by an anchor.
    anchors: bool = true,
    /// Whether the styles keep `clip` (`page.Options.clip_rect`); else
    /// no box is clipped by one.
    clip_rect: bool = true,
    /// Whether the styles keep gap decorations (`page.Options.gaps`);
    /// else a multi-column container's column rule alone is drawn.
    gaps: bool = true,
    /// Whether the styles keep `margin-trim` (`page.Options.
    /// margin_trim`); else no margin is trimmed.
    margin_trim: bool = true,
    /// Whether the styles keep `corner-shape` (`page.Options.
    /// corner_shape`); else every corner is round.
    corner_shape: bool = true,
    /// The box being laid out whose margins at its end are trimmed by a
    /// `margin-trim` of the block it is the last in-flow child of (since
    /// 1.73): where its own bottom margin collapses with what it holds,
    /// its children's margins at its end are trimmed as well, as Chrome
    /// 159 trims them. Set before each child is laid out; here, not in
    /// `Containing`, which would grow every layout frame.
    margins_end_trimmed: ?*const Box = null,
    /// Whether the styles keep `text-decoration-inset` (`page.Options.
    /// decoration_inset`); else no decoration line is inset.
    decoration_inset: bool = true,
    /// Whether the styles keep `text-autospace` (`page.Options.
    /// text_autospace`); else no space is put between ideographs and
    /// letters.
    text_autospace: bool = true,
    /// Whether the styles keep `text-fit` (`page.Options.text_fit`); else
    /// no line is grown or shrunk to fit.
    text_fit: bool = true,
    /// Whether the styles keep `border-shape` (`page.Options.
    /// border_shape`); else no border is shaped.
    border_shape: bool = true,
    /// Whether `background-clip` reads `border-area` (`page.Options.
    /// border_area`); else no background is clipped to its border's
    /// area.
    border_area: bool = true,
    /// Whether the styles keep `flex-wrap: balance` and `flex-line-count`
    /// (`page.Options.flex_balance`); else every flex line is filled
    /// greedily.
    flex_balance: bool = true,
    /// The styles keep the user agent's quirky margins
    /// (`css.Layout.margin_quirk`, css.library 1.44;
    /// `page.Options.margin_quirk`): in quirks mode a body or a table
    /// cell passes over those that meet its start or its end.
    margin_quirk: bool = false,
    /// The styles keep `-webkit-text-security` (`page.Options.
    /// text_security`); else no text is masked.
    text_security: bool = true,
    /// The styles keep `-webkit-box-reflect` (`page.Options.
    /// box_reflect`); else no box is reflected.
    box_reflect: bool = true,
    /// The styles keep both pictures of a `-webkit-cross-fade()`
    /// (`page.Options.cross_fade`, since 1.75); else none is blended.
    cross_fade: bool = true,
    /// The grids laid out in the flow of the multi-column container being
    /// laid out, for their rules worked out again where its flow breaks
    /// them (`gaps.ofGridBroken`); null outside one.
    gap_grids: ?*@import("gaps.zig").Plans = null,
    /// The anchors of this layout by name (`anchor.Map`), found the
    /// first time a box asks for one.
    anchor_map: ?*@import("anchor.zig").Map = null,
    /// Whether a box was placed by anchors in this layout: a scroll then
    /// lays the page out again (`Page.scrollNode`), the boxes where their
    /// anchors were scrolled to (since 1.72).
    anchored_any: bool = false,
    /// Whether the style `anchor.resolve` last worked out asked for its
    /// box's default anchor: an `anchor()` or `anchor-size()` naming
    /// none, an area, anchor-centring (`position-visibility:
    /// anchor-valid`).
    default_asked: bool = false,
    /// Whether an anchor a box was placed by was seen through a box that
    /// scrolls between it and that box's containing block, or one
    /// `fixed` from one that is not, or the other way round: a scroll of
    /// a box, or of the page, then lays the page out again
    /// (`Page.scrollNode`); else what scrolls moves the box and its
    /// anchors alike (since 1.72).
    anchored_scrolls: bool = false,
    anchored_view: bool = false,
    /// Where the page's boxes that scroll were scrolled to before this
    /// layout (`Page.kept`), which boxes placed by anchors are placed by
    /// (since 1.72).
    kept_scrolls: []const KeptScroll = &.{},
    /// Where the viewport was scrolled to before it, in 64ths.
    kept_view: [2]i32 = .{ 0, 0 },
    /// The cap heights initial letters were last sized by (since 1.72).
    letter_caps: letter_mod.Caps = .{},
    /// The document's own language, which text with no `lang` over it
    /// is in (`line.documentLanguage`): looked for once the boxes are
    /// made, the document maybe changed, and kept here - `language_length`
    /// bytes, none for 0.
    language: [32]u8 = undefined,
    language_length: u8 = 0,
    language_found: bool = false,
    /// The languages the text of the last elements asked about is in
    /// (`line.languageOf`), each with its element - its `lang` looked
    /// for up the tree once, not for each of its texts -, the next to be
    /// put in at `languages_next`; emptied as the document's own
    /// language is looked for again.
    languages: [8]KnownLanguage = @splat(.{}),
    languages_next: u8 = 0,
    /// The measures of text kept (`keptMeasure`), made as the first is
    /// kept; the faces and fonts they are of stay open with the layout,
    /// and they with them (since 1.72).
    measured: ?[]Measured = null,
    /// The fonts opened, one for each font group the cascade made.
    faces: PointerMap(*Face) = .{},
    face_list: memory_mod.List(*Face) = .{},
    /// The faces made of a font group's for what is drawn in it
    /// otherwise (`variant`): its emphasis marks', its forms half, a
    /// third and a quarter as wide. In `face_list` too.
    variants: PointerMap(Variants) = .{},
    /// The fonts `text-fit` grows or shrinks a font group's to
    /// (`fittedFont`, since 1.73), made as they are first asked for.
    fitted_fonts: memory_mod.List(FittedFont) = .{},
    /// Their faces (`fittedFace`): copies of the faces opened, the fonts
    /// kept open by those.
    fitted_faces: memory_mod.List(*Face) = .{},
    quirks: bool = false,
    /// The page is in quirks or limited-quirks mode: a line's height is
    /// that of what it holds alone (the Quirks standard's 3.3, Blink's
    /// `InLineHeightQuirksMode`; `line.heightOf`).
    line_quirks: bool = false,
    /// The floats of the block formatting context being laid out.
    bfc: *float_mod.Context = undefined,
    /// The page's pictures: a float's `shape-outside` picture found as
    /// the float is placed (`shape.zig`, since 1.73). None, and such a
    /// float wraps nothing, where the page has none.
    pictures: ?*@import("pictures.zig").Pictures = null,
    /// The page's ids and its inline svgs' shapes' geometry: what an
    /// `offset-path: url()` moves along (`motion.zig`, since 1.79).
    svg_ids: ?*@import("svg_filter.zig").Ids = null,
    /// The boxes positioned absolutely put aside until their containing
    /// blocks are laid out (`position.zig`).
    waiting: memory_mod.List(position.Waiting) = .{},
    /// The lines `-webkit-line-clamp` counts while the block it clamps
    /// is laid out (`WebkitClamp`, since 1.56).
    webkit_clamp: WebkitClamp = .{},
    /// The viewport, in 64ths: the initial containing block, and what
    /// a box `fixed` is positioned in.
    viewport_width: i32 = 0,
    viewport_height: i32 = 0,
    root: ?*Box = null,
    /// Heights known as widths are found.
    measure: Measure = .{},
    /// What the grid a subgrid is in gives it, as the subgrid is laid out
    /// or measured (`grid.Frame`, its box named in it).
    subgrid: ?*const grid.Frame = null,
    /// While a multi-column container's content is measured: the widths
    /// of the spanners in its flow, which are not a column's.
    spans: ?*Sizes = null,
    /// How high the content of the block laid out last made it, with its
    /// scroll bars, before its own height was applied (`Laid.natural`).
    natural: i32 = 0,
    /// Set from another task where the page's layouts are to stop
    /// (`Page.abort`); none, and they go on.
    abort: ?*const std.atomic.Value(bool) = null,
    /// How many blocks were laid out afresh, not given again from their
    /// `Laid`: what a page's layout costs, for the tests.
    fresh: u32 = 0,
    /// How many boxes had their least and greatest content widths found
    /// afresh, not given again from `Box.sizes` (`intrinsic`): for the
    /// tests too.
    sized: u32 = 0,
    /// The styles seen in vertical frames (`frame.zig`), kept as the
    /// faces are.
    frames: frame_mod.Styles = .{},
    /// How far the last layout moved the page to the right, in 64ths: as
    /// far as what a page whose start is at its right draws reaches left
    /// of it (`frame.lead`).
    lead: i32 = 0,
    /// The frame of the page's principal writing mode, which its initial
    /// containing block is laid out in (`frame.principalOf`).
    principal: box_mod.Frame = .horizontal,
    /// The page holds a box whose writing mode is vertical: its boxes are
    /// given their frames as it is laid out. Met as a page not known to
    /// hold one is laid out (`met_vertical`, `frame.note`), which is then
    /// laid out again so (`Page.layOutRoot`), and known till its boxes
    /// are made again - a page that holds none pays nothing more.
    vertical: bool = false,
    met_vertical: bool = false,
    /// An orthogonal flow laid out, and the room it has along its lines,
    /// where it is known: what its least and greatest widths' percentages
    /// and `stretch` are of as it is measured (`frame.zig`).
    crossing: Crossing = .{},
    /// The orthogonal flows measured in their own frames while the page is
    /// placed, or a flex or grid container laid out or measured
    /// (`frame.crossingLaid`), each in the rooms and with the percentage
    /// bases it was last measured in, and their widths along their own
    /// lines (`frame.alongSizes`); and how deep in such layouts the
    /// layout is: kept till it leaves the outermost (`enterMeasured`,
    /// since 1.70). A grid measures an orthogonal item for its columns,
    /// again in its rows, and its own widths so too: grids of crossing
    /// writing modes nested eight deep measured their innermost thousands
    /// of times over.
    crossed: memory_mod.PointerMap([4]Crossed) = .{},
    crossed_along: memory_mod.PointerMap(Sizes) = .{},
    crossed_depth: u32 = 0,
    /// The orthogonal flows measured for what they add to their
    /// container's widths (`frame.crossingSizes`) while it is kept: a
    /// flex item so measured has its flex base size of that measure, as
    /// Blink keeps it (`flex.laidOf`).
    crossed_sized: memory_mod.PointerMap(void) = .{},
    /// The heights flex items of a column were measured to, their
    /// content laid out in no height (`flex.measureHeight`), each in the
    /// width and the measure it was measured in - the last two kept -,
    /// while it is kept: a column of columns nested measures each item
    /// once in each, as Blink's layout result cache gives them, not
    /// again for each level above it (since html.library 1.76).
    flex_heights: memory_mod.PointerMap([2]FlexHeight) = .{},
    /// What the MathML box being laid out is stretched to by the box it
    /// is in, and the italic correction of the operator laid out last
    /// (`math/layout.zig`, since 1.53).
    math_target: math_layout.Stretch = .{},
    math_italic: math_layout.Italic = .{},
    /// The `<svg>`s laid out that hold drawn `<foreignObject>`s, whose
    /// boxes are laid out once all is placed (`layOutForeigns`, since
    /// 1.59) - an svg laid out more than once maybe in it more than once.
    foreigns: memory_mod.List(*Box) = .{},
    /// The page holds a ruby annotation (`holdsAnnotation`), as Blink
    /// marks a document that holds one (`ContainsAnnotations`): a block's
    /// first line's annotations may then reach into the margins above it
    /// and the room the block before it leaves at its end
    /// (`Containing.annotation_space`, since 1.63). Found as the page is
    /// laid out.
    annotations: bool = false,

    pub const Crossing = struct {
        box: ?*const Box = null,
        room: i32 = 0,
        /// As wide as the room along its lines, not shrunk to fit: a box
        /// positioned absolutely its insets stretch so (`position.layOutIn`,
        /// since 1.76).
        exact: bool = false,
    };

    /// An orthogonal flow measured (`crossed`): the room it was given
    /// along its lines and its percentages' basis, its content-box height,
    /// its content's and its borders' and paddings' down its blocks then
    /// - the last four so measured kept: a grid's item is measured in no
    /// room, in its rows as its grid's widths are found, and in them as
    /// the grid is laid out.
    pub const Crossed = struct {
        known: ?i32 = null,
        basis: i32 = 0,
        height: i32 = 0,
        content: i32 = 0,
        edges: i32 = 0,
        set: bool = false,
    };

    /// A flex or grid container's layout or measure entered: what its
    /// orthogonal items are measured to is kept till the outermost is left
    /// (`leaveMeasured`) - no box is made or freed within it.
    pub fn enterMeasured(l: *Layout) void {
        l.crossed_depth += 1;
    }

    pub fn leaveMeasured(l: *Layout) void {
        l.crossed_depth -= 1;
        if (l.crossed_depth > 0) return;
        if (l.crossed.count > 0) l.crossed.clear();
        if (l.crossed_along.count > 0) l.crossed_along.clear();
        if (l.crossed_sized.count > 0) l.crossed_sized.clear();
        if (l.flex_heights.count > 0) l.flex_heights.clear();
    }

    /// A flex item's height measured (`flex_heights`): the constraint it
    /// was measured in, and what it came to.
    pub const FlexHeight = struct {
        width: i32 = 0,
        percent_basis: i32 = 0,
        percent_height: ?i32 = null,
        measure: Measure = .{},
        crossing: Crossing = .{},
        height: i32 = 0,
        set: bool = false,

        pub fn same(a: FlexHeight, b: FlexHeight) bool {
            return a.set and a.width == b.width and a.percent_basis == b.percent_basis and
                std.meta.eql(a.percent_height, b.percent_height) and std.meta.eql(a.measure, b.measure) and
                a.crossing.box == b.crossing.box and a.crossing.room == b.crossing.room and a.crossing.exact == b.crossing.exact;
        }
    };

    /// The measure kept for `owner`, `bytes` and `how` (`keepMeasure`);
    /// null for none.
    pub fn keptMeasure(l: *const Layout, owner: *const anyopaque, bytes: []const u8, how: u8) ?i32 {
        const all = l.measured orelse return null;
        const k = &all[measuredSlot(owner, bytes, how)];
        if (k.owner != @intFromPtr(owner) or k.how != how or !std.mem.eql(u8, k.bytes[0..k.len], bytes)) return null;
        return k.value;
    }

    /// Keeps a measure, in place of one before it in its slot; none where
    /// there is not the memory, or `bytes` are longer than kept.
    pub fn keepMeasure(l: *Layout, owner: *const anyopaque, bytes: []const u8, how: u8, value: i32) void {
        if (bytes.len > @typeInfo(@FieldType(Measured, "bytes")).array.len) return;
        const all = l.measured orelse made: {
            const made = l.memory.alloc(Measured, measured_count) orelse return;
            @memset(made, .{});
            l.measured = made;
            break :made made;
        };
        const k = &all[measuredSlot(owner, bytes, how)];
        k.* = .{ .owner = @intFromPtr(owner), .len = @intCast(bytes.len), .how = how, .value = value };
        @memcpy(k.bytes[0..bytes.len], bytes);
    }

    fn measuredSlot(owner: *const anyopaque, bytes: []const u8, how: u8) usize {
        var h: u32 = 2166136261;
        const at: usize = @intFromPtr(owner);
        for ([_]u8{ @truncate(at >> 3), @truncate(at >> 11), @truncate(at >> 19), how }) |b| h = (h ^ b) *% 16777619;
        for (bytes) |b| h = (h ^ b) *% 16777619;
        return h % measured_count;
    }

    pub fn deinit(l: *Layout) void {
        if (l.measured) |all| l.memory.free(Measured, all);
        l.measured = null;
        for (l.face_list.items()) |f| {
            l.fonts.close(f.font);
            if (f.features.len > 0) l.memory.free(css.FeatureSetting, f.features);
            l.memory.destroy(Face, f);
        }
        l.face_list.deinit(l.memory);
        l.faces.deinit(l.memory);
        for (l.fitted_fonts.items()) |f| l.memory.destroy(css.Font, f.font);
        l.fitted_fonts.deinit(l.memory);
        for (l.fitted_faces.items()) |f| l.memory.destroy(Face, f);
        l.fitted_faces.deinit(l.memory);
        l.letter_caps = .{};
        l.variants.deinit(l.memory);
        l.waiting.deinit(l.memory);
        l.frames.deinit(l.memory);
        l.foreigns.deinit(l.memory);
        l.crossed.deinit(l.memory);
        l.crossed_along.deinit(l.memory);
        l.crossed_sized.deinit(l.memory);
        l.flex_heights.deinit(l.memory);
    }

    /// Stopped where the program asked (`AbortLayout`): before each
    /// block laid out.
    pub fn stopped(l: *const Layout) Error!void {
        const a = l.abort orelse return;
        if (a.load(.monotonic)) return error.Aborted;
    }

    /// The font of a font group, opened once.
    pub fn face(l: *Layout, font: *const css.Font) memory_mod.Error!*const Face {
        if (l.faces.get(font)) |f| return f.*;
        const f = if (l.fitted_fonts.len > 0) try l.fittedFace(font) orelse try l.opened(font) else try l.opened(font);
        try l.faces.put(l.memory, font, f);
        return f;
    }

    /// The face of a font `text-fit` scales (`fittedFont`): the scaled
    /// font's, its ascent, descent and `normal` line height its own
    /// font's at the size it was laid out at, scaled - not those of the
    /// font at the scaled size, each rounded there -, as Blink scales a
    /// line's metrics by its paint scale (`InlineBoxState::
    /// ComputeTextMetrics`, since 1.73). Null for another font.
    fn fittedFace(l: *Layout, font: *const css.Font) memory_mod.Error!?*Face {
        const fit = for (l.fitted_fonts.items()) |f| {
            if (f.font == font) break f;
        } else return null;
        const base = try l.face(fit.from);
        const open = try l.opened(font);
        const made = l.memory.create(Face) orelse return error.OutOfMemory;
        errdefer l.memory.destroy(Face, made);
        made.* = open.*;
        const scaled = struct {
            fn of(v: i32, s: f32) i32 {
                return @intFromFloat(std.math.clamp(@round(@as(f32, @floatFromInt(v)) * s), -1e9, 1e9));
            }
        }.of;
        made.metrics.ascent = scaled(base.metrics.ascent, fit.scale);
        made.metrics.descent = scaled(base.metrics.descent, fit.scale);
        made.normal = @max(1, scaled(if (base.normal > 0) base.normal else base.metrics.normalLineHeight(), fit.scale));
        made.fit_from = base;
        made.fit = fit.scale;
        try l.fitted_faces.append(l.memory, made);
        return made;
    }

    /// A font group's font as `text-fit` grows or shrinks it: `scale`
    /// times its size, all else as it is (CSS Text 5's 9.1, since 1.73).
    pub const FittedFont = struct { from: *const css.Font, scale: f32, font: *css.Font };

    /// The font of a font group `scale` times as large (`FittedFont`),
    /// made once - its face opened as another font group's
    /// (`face`) - and kept as long as the faces are.
    pub fn fittedFont(l: *Layout, font: *const css.Font, scale: f32) memory_mod.Error!*const css.Font {
        for (l.fitted_fonts.items()) |f| {
            if (f.from == font and f.scale == scale) return f.font;
        }
        const made = l.memory.create(css.Font) orelse return error.OutOfMemory;
        made.* = font.*;
        made.size = font.size * scale;
        l.fitted_fonts.append(l.memory, .{ .from = font, .scale = scale, .font = made }) catch {
            l.memory.destroy(css.Font, made);
            return error.OutOfMemory;
        };
        return made;
    }

    /// How many times its own font group's size a font is that
    /// `fittedFont` made: 1 for any other.
    pub fn fitOf(l: *const Layout, font: *const css.Font) f32 {
        for (l.fitted_fonts.items()) |f| {
            if (f.font == font) return f.scale;
        }
        return 1;
    }

    /// What a font group's face is made for besides its own text
    /// (`variant`).
    pub const Variant = enum(u8) {
        /// Emphasis marks (`emphasis.zig`): the font at half its size, as
        /// CSS Text Decoration 3's 3.1 draws them. Since 1.33.
        mark,
        /// A text set across as one upright unit (`text-combine-upright`)
        /// wider than an em: the font's forms half, a third and a quarter
        /// as wide (OpenType's `hwid`, `twid` and `qwid`), as Blink tries
        /// them. Since 1.34.
        half_width,
        third_width,
        quarter_width,
        /// A fullwidth bracket or dot drawn half as wide for
        /// `text-spacing-trim` (`trim.zig`): the font's `halt` forms,
        /// down a column its `vhal` ones. Since 1.66.
        halt,
        vertical_halt,
    };

    pub const Variants = struct {
        faces: [@typeInfo(Variant).@"enum".fields.len]?*Face = @splat(null),
        /// How the font group's face draws what `text-spacing-trim`
        /// sorts (`hanKerning`), once asked: across, and standing
        /// upright down a column (since 1.67).
        han: ?trim.FontData = null,
        han_down: ?trim.FontData = null,
    };

    /// A font group's face made for `which`, opened once.
    pub fn variant(l: *Layout, font: *const css.Font, which: Variant) memory_mod.Error!*const Face {
        const at = @intFromEnum(which);
        var v: Variants = .{};
        if (l.variants.get(font)) |kept| {
            if (kept.faces[at]) |f| return f;
            v = kept.*;
        }
        var made = font.*;
        var features: []css.FeatureSetting = &.{};
        switch (which) {
            // Half the size to the nearest pixel, as Blink makes the
            // marks' font (`CreateScaledFontData`, since 1.62).
            .mark => made.size = @round(font.size * 0.5),
            .half_width, .third_width, .quarter_width, .halt, .vertical_halt => {
                // The font group's own after it, which win (`_look.zig`);
                // before `halt` and `vhal`, which win, as Blink's
                // `HanKerning` adds them after the page's (since 1.69: a
                // `"halt" 0` of the page no longer keeps a character
                // whole).
                const own: []const css.FeatureSetting = if (font.features) |list| list[0..font.feature_count] else &.{};
                features = l.memory.alloc(css.FeatureSetting, own.len +| 1) orelse return error.OutOfMemory;
                const added: css.FeatureSetting = .{ .tag = switch (which) {
                    .half_width => "hwid".*,
                    .third_width => "twid".*,
                    .halt => "halt".*,
                    .vertical_halt => "vhal".*,
                    else => "qwid".*,
                } };
                if (which == .halt or which == .vertical_halt) {
                    @memcpy(features[0..own.len], own);
                    features[own.len] = added;
                } else {
                    features[0] = added;
                    @memcpy(features[1..], own);
                }
                made.features = features.ptr;
                made.feature_count = @intCast(features.len);
            },
        }
        const f = l.opened(&made) catch |e| {
            if (features.len > 0) l.memory.free(css.FeatureSetting, features);
            return e;
        };
        f.features = features;
        v.faces[at] = f;
        try l.variants.put(l.memory, font, v);
        return f;
    }

    /// How the face of a font group draws the characters
    /// `text-spacing-trim` sorts by their glyphs (`trim.FontData`) -
    /// across, or standing upright down a column (`down`, since 1.67) -,
    /// found once each (since 1.66).
    pub fn hanKerning(l: *Layout, font: *const css.Font, down: bool) memory_mod.Error!*trim.FontData {
        const f = try l.face(font);
        if (l.variants.get(font) == null) try l.variants.put(l.memory, font, .{});
        const v = l.variants.get(font).?;
        const kept = if (down) &v.han_down else &v.han;
        if (kept.* == null) kept.* = trim.FontData.find(l.fonts, f.font, down);
        return &kept.*.?;
    }

    /// Whether the font group's face draws the candidate `char` of
    /// `text-spacing-trim` (`trim.candidateIndex`) narrower in its
    /// `halt` form - down a column standing upright (`column`'s
    /// `central`) its `vhal` form, since 1.67 -: in the font that draws
    /// it, its own or since 1.70 the fallback that has the character it
    /// lacks, whose features are the face's (as Blink's `HanKerning`
    /// asks the font of the run the character is in). Measured once
    /// each, across and down (since 1.66).
    pub fn trimmable(l: *Layout, font: *const css.Font, char: u32, column: ?seam.Orientation) memory_mod.Error!bool {
        const index = trim.candidateIndex(char) orelse return false;
        const bit = @as(u64, 1) << index;
        const down = if (column) |o| o.central() else false;
        const data = try l.hanKerning(font, down);
        if (data.known & bit != 0) return data.trimmable & bit != 0;
        const plain = try l.face(font);
        var yes = false;
        {
            const halted = try l.variant(font, if (down) .vertical_halt else .halt);
            var bytes: [4]u8 = undefined;
            const n = std.unicode.utf8Encode(@intCast(char), &bytes) catch 0;
            const text = bytes[0..n];
            // Down a column as the text stands; across where it is set
            // sideways, as its line is.
            const along: ?seam.Orientation = if (down) column else null;
            // After an ideograph of the font's (since 1.69), as it is
            // shaped beside one (`line.Content.aroundAt`, down a column
            // too since 1.69) and as Blink's `HanKerning` shapes it, in
            // the script for Han: a simplified Chinese quotation mark
            // down a column its corner bracket, halved. Where the seam
            // shapes none so, alone - down a column halved only where it
            // is the glyph it is beside one.
            var han_room: [4]u8 = undefined;
            const han = hanIn(l, plain.font, &han_room);
            const around_whole = if (han.len != 0) l.fonts.lengthAround(plain.font, han, text, "", .{}, along, false) else null;
            const around_half = if (around_whole != null) l.fonts.lengthAround(halted.font, han, text, "", .{}, along, false) else null;
            if (around_whole) |whole| if (around_half) |half| {
                yes = half < whole;
            };
            if (around_whole == null or around_half == null) {
                const whole = l.fonts.lengthIn(plain.font, text, .{}, along, false);
                const half = l.fonts.lengthIn(halted.font, text, .{}, along, false);
                yes = half < whole and (!down or l.fonts.sameAlone(plain.font, char, true));
            }
        }
        // `hanKerning`'s entry, which `variant` may have moved.
        const kept = try l.hanKerning(font, down);
        kept.known |= bit;
        if (yes) kept.trimmable |= bit;
        return yes;
    }

    /// The first ideograph of `seam.Fonts.han_before` the font has, as
    /// UTF-8 in `room`; empty where it has none (`trimmable`).
    fn hanIn(l: *Layout, font: *anyopaque, room: *[4]u8) []const u8 {
        for (seam.Fonts.han_before) |c| {
            if (l.fonts.glyph(font, c) == 0) continue;
            const n = std.unicode.utf8Encode(c, room) catch return "";
            return room[0..n];
        }
        return "";
    }

    /// `font` opened, its face in `face_list`, closed with the layout:
    /// since 1.76 at the size its `font-size-adjust` makes it
    /// (`seam.adjustedSize`), its first font measured at its own size
    /// for it.
    fn opened(l: *Layout, font: *const css.Font) memory_mod.Error!*Face {
        const f = l.memory.create(Face) orelse return error.OutOfMemory;
        errdefer l.memory.destroy(Face, f);
        var metrics: seam.Metrics = undefined;
        var handle = l.fonts.open(font, &metrics) orelse return error.OutOfMemory;
        var size = font.size;
        if (font.size_adjust.kind == .number) {
            const adjusted = seam.adjustedSize(font, &metrics);
            if (adjusted != font.size) {
                var sized = font.*;
                sized.size = adjusted;
                l.fonts.close(handle);
                handle = l.fonts.open(&sized, &metrics) orelse return error.OutOfMemory;
                size = adjusted;
            }
        }
        errdefer l.fonts.close(handle);
        f.* = .{ .font = handle, .metrics = metrics, .size = seam.fromPx(size) };
        try l.face_list.append(l.memory, f);
        return f;
    }

    /// A length-percentage in 64ths, its percentage of `basis`.
    pub fn length(l: *Layout, value: css.LengthPercentage, basis: i32) i32 {
        if (value.kind == .expression) {
            const e = value.expression orelse return 0;
            return seam.fromPx(l.styler.vtable.calc(l.styler.context, e, toPx(basis)));
        }
        if (value.kind == .length) return seam.fromPx(value.px);
        return seam.fromPx(value.px) +| percentOf(value.percent, basis);
    }
};

fn toPx(value: i32) f32 {
    return @as(f32, @floatFromInt(value)) / seam.unit;
}

/// `percent` of `basis`, as Blink takes a percentage of a length: the
/// product in floating point, the fraction below a 64th dropped.
pub fn percentOf(percent: f32, basis: i32) i32 {
    return seam.fromPx(percent * toPx(basis) / 100);
}

/// The margins that adjoin: the largest positive and the most negative;
/// and apart the largest positive quirky one (a user agent's `__qem`,
/// since 1.74), as Blink's `MarginStrut` keeps them - -1 there where the
/// margins are at the start of a quirky container, which takes no quirky
/// margin (`is_quirky_container_start`).
pub const Strut = struct {
    positive: i32 = 0,
    negative: i32 = 0,
    quirky: i32 = 0,

    pub fn add(s: *Strut, margin: i32) void {
        if (margin > 0) s.positive = @max(s.positive, margin) else s.negative = @min(s.negative, margin);
    }

    /// A margin that may be quirky (`Layout.margin_quirk`).
    pub fn addQuirky(s: *Strut, margin: i32, quirky: bool) void {
        if (!quirky or margin <= 0) return s.add(margin);
        if (s.quirky >= 0) s.quirky = @max(s.quirky, margin);
    }

    pub fn merge(s: *Strut, other: Strut) void {
        s.positive = @max(s.positive, other.positive);
        s.negative = @min(s.negative, other.negative);
        if (s.quirky >= 0) s.quirky = @max(s.quirky, other.quirky);
    }

    pub fn sum(s: Strut) i32 {
        return @max(s.positive, s.quirky) +| s.negative;
    }

    /// The sum without the quirky margins, a quirky container's at its
    /// end (Blink's `QuirkyContainerSum`).
    pub fn plainSum(s: Strut) i32 {
        return s.positive +| s.negative;
    }

    /// The same margins at the start of a quirky container: no quirky
    /// one taken from now on.
    pub fn quirkyStart(s: Strut) Strut {
        return .{ .positive = s.positive, .negative = s.negative, .quirky = -1 };
    }
};

/// Whether a box is a quirky container (since 1.74, Blink's
/// `IsQuirkyContainer`): in quirks mode a body or a table cell, which
/// passes over the quirky margins at its start and its end.
fn quirkyContainer(l: *const Layout, box: *const Box) bool {
    if (!l.quirks or !l.margin_quirk or box.flags.anonymous or box.pseudo != .none) return false;
    if (box.part == .cell) return true;
    const n = box.node orelse return false;
    return tree.isHtml(n, .body);
}

/// Whether a box's block-start margin is quirky (since 1.74, Blink's
/// `HasMarginBlockStartQuirk`); `end` the block-end one's, which a box
/// its margins collapse through takes from its start too.
fn marginQuirky(l: *const Layout, box: *const Box, end: bool) bool {
    if (!l.margin_quirk or box.flags.anonymous) return false;
    const q = box.style.layout.margin_quirk;
    return if (end) q.block_end else q.block_start;
}

/// What a block is laid out in.
pub const Containing = struct {
    /// The containing block's content width, and its height where it is
    /// known (percentages of it are worked out against it).
    width: i32,
    height: ?i32 = null,
    /// It runs right to left.
    rtl: bool = false,
    /// The side the box it is in puts its blocks at (`alignsWithin`):
    /// its `-webkit-` `text-align`'s.
    align_blocks: ?hints.Alignment = null,
    /// The `justify-items` of the block the box is laid out in, which
    /// its `justify-self: auto` is (`justifyOf`, since 1.53): `normal`
    /// for an anonymous one; null where the box is not a block-level box
    /// in block layout and `justify-self` puts it nowhere.
    justify_items: ?css.Alignment = null,
    /// The box is as wide as its content asks, within `width`: an inline
    /// block.
    shrink: bool = false,
    /// The box's border box is `width` wide, whatever its style says: a
    /// table's cell, as wide as its columns.
    exact: bool = false,
    /// `width` is the room the box has, not a width percentages of its
    /// width are of, which are none: an orthogonal flow's in a block
    /// whose height is not known (`frame.zig`).
    unknown_width: bool = false,
    /// What a percentage of its paddings and margins is of, where not
    /// `width`: a cell's, of its table's content box.
    percent_basis: ?i32 = null,
    /// A cell's border-box height as its own `height` sets it, or as its
    /// rows make it in a table of a set height: what is in it takes
    /// percentages of its heights of that, less its borders and paddings
    /// (Blink's table cells); none, and they take none.
    cell_height: ?i32 = null,
    /// The content box of a table cell whose height is not known yet,
    /// in a table, row or cell given a height: a scroll container in it
    /// whose height is a percentage of it is as high as its least height
    /// (CSS Tables 3's 3.9, Blink's restricted cells); in others such a
    /// percentage is `auto`.
    measuring_cell: bool = false,
    /// Where the containing block's content box is across its block
    /// formatting context, and where the box's border box begins down
    /// it as far as that is known - as if no margin collapsed with its
    /// top margin but those before it -, in 64ths from the top left of
    /// the border box of the box that begins the context (`float.zig`).
    bfc_x: i32 = 0,
    bfc_y: i32 = 0,
    /// The room floats leave a box that avoids them - a flow root, a
    /// table, a picture -, across the containing block's content box;
    /// null where it has all of it.
    room: ?[2]i32 = null,
    /// The box's content height, whatever its style says: a box
    /// positioned absolutely between two insets, a flex item.
    forced_height: ?i32 = null,
    /// That height is not one what the box holds takes percentages of:
    /// a flex item's in a column whose height is not known (CSS Flexbox
    /// 1's 9.8).
    forced_indefinite: bool = false,
    /// The box is a flex item: a table is as wide as `width` and as high
    /// as `forced_height` say - its table box's borders and paddings
    /// not counted in the height - as its container sizes it.
    item: bool = false,
    /// Its own height, least and greatest heights not applied: a flex
    /// item measured for the height its content makes it.
    unsized: bool = false,
    /// Where `unsized`: the height its content's percentages are of
    /// all the same, its own height where that is definite - Blink's
    /// intrinsic block size, laid out in its constraint space
    /// (keyword-sizes-on-abspos; since html.library 1.76).
    unsized_basis: ?i32 = null,
    /// The margins that adjoin the box's top border edge, collapsed into
    /// `bfc_y` - those of a first child that collapse through its top
    /// collapse with them there.
    strut: Strut = .{},
    /// The floats placed while those margins were still to be settled,
    /// from this one of its formatting context's on: a child whose
    /// margin would carry them down with it - one that clears them, one
    /// that does not fit beside them - settles them first, without its
    /// margin, and goes below them (Blink's adjoining floats).
    /// A float's index (u32: no `usize` to pad every copy of a
    /// `Containing` to 8 bytes, r36).
    adjoining: ?u32 = null,
    /// A multi-column container's content box's width, its flow laid out
    /// as wide as a column: what a spanner in its flow is laid out
    /// across (`columns.zig`) - and where that content box is across its
    /// formatting context, which the spanner begins at.
    span_width: ?i32 = null,
    span_x: i32 = 0,
    /// Room above the box that the ruby annotations of its first line may
    /// reach into, as Blink gives it (`BlockStartAnnotationSpace`, since
    /// 1.63): for a block, what the block before it left at its end
    /// (`Outcome.annotation_space`); for a block's lines, given to
    /// `line.layout`, that with its top padding and the margins collapsed
    /// above it (`annotationSpace`).
    annotation_space: i32 = 0,
    /// `text-box-trim` (CSS Inline 3 §4.1, since 1.71) of a block it is
    /// the first or the last in-flow child of, passed on to it as Blink
    /// passes it (`ShouldTextBoxTrimNodeStart`, `...End`): its first
    /// formatted line's block-start edge, its last one's block-end edge,
    /// trimmed to their root inline box's `text-box-edge` - unless its
    /// own border or padding comes between. For a block's lines, given
    /// to `line.layout`: its own, or those passed on (`trimOf`).
    trim_start: bool = false,
    trim_end: bool = false,
    /// `height` is not the containing block's own, which is not known,
    /// but the one quirks mode's percentage height quirk passes down to
    /// it (`passesPercentBasis`, r36): only `height` takes percentages
    /// of it - not a replaced box's least and greatest heights, nor an
    /// inset down or up (Blink's; the Quirks standard's 3.5 "for the
    /// purpose of calculating the height").
    quirky_height: bool = false,

    /// The height an inset down or up takes percentages of.
    pub fn insetHeight(cb: Containing) ?i32 {
        return if (cb.quirky_height) null else cb.height;
    }
};

/// What laying out a block hands its caller about its margins.
pub const Outcome = struct {
    /// The margins that collapse through its top edge, and at its bottom
    /// edge.
    top: Strut = .{},
    bottom: Strut = .{},
    /// The two meet: nothing parts its top margin from its bottom one.
    through: bool = false,
    /// The room its content leaves at its end, below its last line's
    /// text, that the annotations of the first line of the block after it
    /// may reach into (`Containing.annotation_space`): as Blink measures
    /// it (`BlockEndAnnotationSpace`, since 1.63) on a page that holds an
    /// annotation, for a block in its parent's formatting context with no
    /// bottom border.
    annotation_space: i32 = 0,
};

/// A box's least and greatest content widths: the widest thing that
/// cannot break, and the whole of it on lines that break only where
/// they must.
pub const Sizes = struct { min: i32 = 0, max: i32 = 0 };

/// The paddings, borders and margins that do not depend on the box's
/// width: all but the `auto` margins, percentages of the containing
/// block's width.
pub fn resolveEdges(l: *Layout, box: *Box, cb_width: i32) void {
    const none: box_mod.Sides = .{ 0, 0, 0, 0 };
    // An anonymous picture - a marker's, generated content's - has a
    // style of its own (`plainStyle`): its marker's margin.
    if (box.flags.anonymous and !box.flags.replaced and !box.flags.field_inner) {
        box.margin = none;
        box.border = none;
        box.padding = none;
    } else {
        const e = box.style.edges;
        for (0..4) |side| {
            box.padding[side] = @max(0, l.length(e.padding[side], cb_width));
            box.border[side] = if (e.border_style[side] == .none or e.border_style[side] == .hidden) 0 else seam.fromPx(e.border_width[side]);
            const m = e.margin[side];
            box.margin[side] = if (m.kind == .length_percentage) l.length(m.value, cb_width) else 0;
        }
        // A checkbox or a radio button the system draws has no padding
        // and no border in its style (`Builder.checkStyle`).
    }
    // A table's parts take their own of the style.
    switch (box.part) {
        .none, .caption => {},
        .wrapper => {
            box.border = none;
            box.padding = none;
        },
        .table => box.margin = none,
        .cell => {
            box.margin = none;
            // Its collapsed borders are of its table's frame: turned into
            // its own where it is laid out in that (since 1.75).
            if (box.cell.collapsed) {
                const outer = frame_mod.outerOf(l, box);
                box.border = if (box.frame != outer and frame_mod.inOwn(l, box))
                    frame_mod.turned(i32, frame_mod.physical(i32, box.cell.border, outer), box.frame)
                else
                    box.cell.border;
            }
        },
        .row_group, .row, .column_group, .column => {
            box.margin = none;
            box.border = none;
            box.padding = none;
        },
    }
    if (box.flags.split_start) {
        box.margin[left] = 0;
        box.border[left] = 0;
        box.padding[left] = 0;
    }
    if (box.flags.split_end) {
        box.margin[right] = 0;
        box.border[right] = 0;
        box.padding[right] = 0;
    }
}

fn borderPadding(box: *const Box, a: usize, b: usize) i32 {
    return box.border[a] +| box.border[b] +| box.padding[a] +| box.padding[b];
}

/// A width or height as a content-box size: null for `auto`, for a
/// percentage of a size not known, and for what only the content can
/// say (`sizes` then says it).
pub fn specified(l: *Layout, box: *Box, size: css.Size, basis: ?i32, bp: i32, sizes: ?Sizes, available: i32) ?i32 {
    const v: i32 = switch (size.kind) {
        .auto, .none, .stretch, .content => return null,
        .length_percentage => blk: {
            if (size.value.kind != .length and basis == null) return null;
            break :blk l.length(size.value, basis orelse 0);
        },
        .min_content => return if (sizes) |s| s.min else null,
        .max_content => return if (sizes) |s| s.max else null,
        .fit_content => return if (sizes) |s| @min(s.max, @max(s.min, available -| bp)) else null,
        .fit_content_of => blk: {
            const s = sizes orelse return null;
            const limit = l.length(size.value, basis orelse 0);
            break :blk @min(s.max, @max(s.min, limit)) +| if (box.style.box.box_sizing == .border_box) bp else 0;
        },
    };
    return if (box.style.box.box_sizing == .border_box) @max(0, v -| bp) else @max(0, v);
}

/// A width or height its style gives as a content-box size, of `basis`
/// where it is a percentage: null for `auto` and what only the content
/// can say.
pub fn specifiedSize(l: *Layout, box: *Box, size: css.Size, basis: ?i32, bp: i32) ?i32 {
    return specified(l, box, size, basis, bp, null, 0);
}

pub fn needsSizes(size: css.Size) bool {
    return switch (size.kind) {
        .min_content, .max_content, .fit_content, .fit_content_of => true,
        else => false,
    };
}

/// A block's width and its `auto` margins, as CSS 2's 10.3.3 solves
/// them, held in by `min-width` and `max-width` (10.4).
fn resolveWidth(l: *Layout, box: *Box, cb: Containing) Error!void {
    if (cb.exact) {
        box.width = cb.width;
        box.margin[left] = 0;
        box.margin[right] = 0;
        return;
    }
    if (box.flags.anonymous) {
        box.width = cb.width;
        return;
    }
    const st = box.style;
    const bp = borderPadding(box, left, right);
    // Its content's widths measured only where they are asked for: an
    // inline block's of a width given are not, as Blink measures none -
    // what it holds measured so is laid out as it was (`flex.laidOf`).
    // Within its containing block's height and its own, as one that
    // shrinks to fit is (below): Chrome 159 makes a `width: max-content`
    // body 120 high hold a balanced column of `height: 100%` in two lines
    // (since 1.73).
    var sizes: ?Sizes = null;
    if (needsSizes(st.box.width) or needsSizes(st.box.min_width) or needsSizes(st.box.max_width)) {
        sizes = try intrinsicOwn(l, box, cb.height, ownForced(box, cb));
    }
    const margins = st.edges.margin;
    const start_auto = margins[left].kind == .auto;
    const end_auto = margins[right].kind == .auto;
    // Percentages of a width not known are none (`Containing.unknown_width`).
    const basis: ?i32 = if (cb.unknown_width) null else cb.width;
    // `fit-content`'s room its containing block's width less its margins
    // (CSS Sizing 3's 5.2), as Chrome 159 fills it (keyword-sizes-on-*;
    // since html.library 1.76).
    const avail = cb.width -| (if (start_auto) 0 else box.margin[left]) -| (if (end_auto) 0 else box.margin[right]);
    var width = specified(l, box, st.box.width, basis, bp, sizes, avail);
    // `stretch`: its margin box as wide as its containing block, where
    // it would shrink to fit too (CSS Sizing 4's 6.1).
    // An orthogonal flow's margins there counted nothing where they
    // would adjoin its parent's, as its height's (`stretchedHeight`).
    if (st.box.width.kind == .stretch and cb.shrink) {
        const ignore = crossingIgnores(l, box);
        width = @max(0, cb.width -| (if (start_auto or ignore[0]) 0 else box.margin[left]) -| (if (end_auto or ignore[1]) 0 else box.margin[right]) -| bp);
    }
    const justify = justifyOf(box, cb);
    const stretches = if (justify) |j| j.kind == .stretch else false;
    // `auto`, and a height it is given: as wide as its ratio makes that
    // height, held in by its least and greatest, and no narrower than
    // its content where its least width is `auto` (CSS Sizing 4's 5.1) -
    // as wide as it has room for where its `justify-self` stretches it.
    if (width == null and st.box.width.kind == .auto and !stretches) {
        if (ratioOf(box)) |ra| {
            const bp_h = borderPadding(box, top, bottom);
            const given_h = if (st.box.height.kind == .stretch) (if (cb.unsized) null else stretchedHeight(box, cb)) else specified(l, box, st.box.height, cb.height, bp_h, null, 0);
            if (given_h) |given| {
                const least_h = specified(l, box, st.box.min_height, cb.height, bp_h, null, 0) orelse 0;
                const most_h = @max(least_h, specified(l, box, st.box.max_height, cb.height, bp_h, null, 0) orelse no_limit);
                var w = ra.widthOf(clampSize(given, least_h, most_h), bp, bp_h);
                if (ratioHoldsContent(box, st.box.min_width)) {
                    if (sizes == null) sizes = try intrinsic(l, box);
                    w = @max(w, sizes.?.min);
                }
                width = w;
            }
        }
    }
    if (width == null and cb.shrink) {
        // Measured within its containing block's height where that is
        // known: a percentage of it its own height, which the orthogonal
        // flows it holds have along their lines (`frame.crossingSizes`).
        // Within its own height too where that is known (`enter`).
        if (sizes == null) sizes = try intrinsicOwn(l, box, cb.height, ownForced(box, cb));
        const s = sizes.?;
        const room = cb.width -| box.margin[left] -| box.margin[right] -| bp;
        // A ruby annotation as wide as its content, whatever the room
        // and its white space: Chrome 159 never wraps one (since 1.64).
        width = if (box.flags.ruby_annotation) s.max else @min(@max(s.min, room), s.max);
    }
    // `auto`, and a `justify-self` that puts it somewhere: as wide as
    // its content asks, within the room its margins - and floats - leave
    // it (fit-content), as Chrome 158 sizes it; `stretch` fills the
    // room as `normal` does.
    // A form control's of `width: auto` likewise - an `<input>`'s, a
    // `<button>`'s, a `<select>`'s, a `<textarea>`'s -, a block too, not
    // as wide as the room in its block (Blink's `AutoWidthShouldFitContent`):
    // Chrome 159 makes a `<button style="display: flex">` of nothing but a
    // padding as wide as that (gap-018; since 1.73).
    const fits = box.field != .none and !box.flags.anonymous and !cb.item and !cb.exact and !(if (box.parent) |p| box_mod.holdsItems(p) else false);
    if (width == null and st.box.width.kind == .auto and (justify != null or fits) and !stretches) {
        if (sizes == null) sizes = try intrinsic(l, box);
        var from: i32 = if (start_auto) 0 else box.margin[left];
        var to: i32 = cb.width -| (if (end_auto) 0 else box.margin[right]);
        if (cb.room) |room| {
            from = @max(from, room[0]);
            to = @min(to, room[1]);
        }
        width = @min(@max(sizes.?.min, to -| from -| bp), sizes.?.max);
    }
    // Its margins as given: each width tried is solved from them.
    const given = box.margin;
    var used = solve(box, cb, width, start_auto, end_auto, bp);
    // A least or greatest width `stretch`: what fills the room
    // (`fillWidth`).
    var most: ?i32 = if (st.box.max_width.kind == .stretch) fillWidth(box, cb, given, start_auto, end_auto, bp) else if (st.box.max_width.kind != .none) specified(l, box, st.box.max_width, basis, bp, sizes, avail) else null;
    var least = if (st.box.min_width.kind == .stretch) fillWidth(box, cb, given, start_auto, end_auto, bp) else specified(l, box, st.box.min_width, basis, bp, sizes, avail);
    if (transferredWidths(l, box, cb.height)) |t| withTransferred(&least, &most, t);
    if (most) |m| {
        if (used > m) {
            box.margin = given;
            used = solve(box, cb, m, start_auto, end_auto, bp);
        }
    }
    if (least) |m| {
        if (used < m) {
            box.margin = given;
            used = solve(box, cb, m, start_auto, end_auto, bp);
        }
    }
    if (cb.room) |room| {
        const solved = box.margin;
        const across = avoid(box, cb, room, used, width == null, bp);
        if (width == null) {
            // As wide as the room, within its least and greatest widths
            // still - put in the room as one of that width is.
            var held = across;
            if (most) |m| held = @min(held, m);
            if (least) |m| held = @max(held, m);
            if (held != across) {
                box.margin = solved;
                beside(box, cb, room, held +| bp);
            }
            used = held;
        } else used = across;
    }
    box.width = used +| bp;
}

/// The content width a block's `stretch` gives it (CSS Sizing 4's 6.1),
/// its margins `given`: that of one `auto` wide, its `auto` margins
/// none - the room floats
/// leave it beside them (`avoid`) -, its margin box as wide as its
/// containing block where it would shrink to fit.
fn fillWidth(box: *Box, cb: Containing, given: [4]i32, start_auto: bool, end_auto: bool, bp: i32) i32 {
    const kept = box.margin;
    defer box.margin = kept;
    box.margin = given;
    if (cb.shrink) return @max(0, cb.width -| (if (start_auto) 0 else box.margin[left]) -| (if (end_auto) 0 else box.margin[right]) -| bp);
    const used = solve(box, cb, null, start_auto, end_auto, bp);
    return if (cb.room) |room| avoid(box, cb, room, used, true, bp) else used;
}

/// The side a box puts its block-level children at: that its
/// `text-align`'s `-webkit-left`, `-webkit-right` or `-webkit-center`
/// names (css.library 1.26) - what HTML's `<center>` and `align` give
/// it, as Chrome's sheet and hints do, and what it inherits so -; none
/// for another value, `left`, `right` and `center` too, as Blink has it
/// (`WebkitTextAlignAndJustifySelfOffset`). `above`, what the box it is
/// in puts its blocks at, says nothing of the box's own: a child that
/// sets its `text-align` again puts its blocks by that, and an HTML
/// table's is set back to the start (css.library), so its cells put
/// theirs nowhere unless their own says so.
pub fn alignsWithin(box: *const Box, above: ?hints.Alignment) ?hints.Alignment {
    _ = above;
    return switch (box.style.text.text_align) {
        .webkit_left => .left,
        .webkit_right => .right,
        .webkit_center => .center,
        else => null,
    };
}

/// A picture's size `size` where its `justify-self` stretches its
/// `auto` width (`justifyStretches`), as Chrome 158 sizes it: as wide as
/// the room its margins - and floats - leave it (`stretchedSize`).
fn stretchedReplaced(l: *Layout, box: *Box, cb: Containing, size: [2]i32, bp: i32, bp_h: i32) [2]i32 {
    const margins = box.style.edges.margin;
    var from: i32 = if (margins[left].kind == .auto) 0 else box.margin[left];
    var to: i32 = cb.width -| (if (margins[right].kind == .auto) 0 else box.margin[right]);
    if (cb.room) |room| {
        from = @max(from, room[0]);
        to = @min(to, room[1]);
    }
    return stretchedSize(l, box, to -| from -| bp, if (cb.unknown_width) null else cb.width, cb.height, size, bp, bp_h);
}

/// A picture's size `size` stretched across: its content width `room`,
/// held in by its least and greatest widths (of `basis`); as high as its
/// ratio makes that where its height is `auto` (of `height`), held in
/// by its least and greatest heights.
pub fn stretchedSize(l: *Layout, box: *Box, room: i32, basis: ?i32, height: ?i32, size: [2]i32, bp: i32, bp_h: i32) [2]i32 {
    const st = box.style;
    var w: i32 = @max(0, room);
    if (st.box.max_width.kind != .none) {
        if (specified(l, box, st.box.max_width, basis, bp, null, basis orelse 0)) |m| w = @min(w, m);
    }
    if (specified(l, box, st.box.min_width, basis, bp, null, basis orelse 0)) |m| w = @max(w, m);
    var h = size[1];
    if (st.box.height.kind == .auto) {
        if (throughRatio(l, box, w, false)) |high| {
            const least_h = specified(l, box, st.box.min_height, height, bp_h, null, 0) orelse 0;
            const most_h = @max(least_h, specified(l, box, st.box.max_height, height, bp_h, null, 0) orelse no_limit);
            h = clampSize(high, least_h, most_h);
        }
    }
    return .{ w, h };
}

/// A block-level box's `justify-self` in block layout, as Chrome 158
/// has it (CSS Align 3's 6.1, Blink's `ResolvedJustifySelf`): its own,
/// or for `auto` the `justify-items` of the block it is in - the
/// position of a `legacy` one -; null for `normal`, which leaves it
/// where its margins put it (or a `-webkit-` `text-align`,
/// `alignsWithin`), and where the box is not laid out in a block
/// (`Containing.justify_items`): a float, an inline block, a flex or
/// grid item, a cell, a box positioned absolutely - and an anonymous
/// one. A block in an inline box is in an anonymous block in Blink,
/// whose `justify-items` is `normal`: its `auto` is that.
pub fn justifyOf(box: *const Box, cb: Containing) ?css.Alignment {
    const items = cb.justify_items orelse return null;
    if (box.flags.anonymous or cb.exact or cb.shrink or cb.item or box.flags.legend) return null;
    var al = box.style.layout.justify_self;
    if (al.kind == .auto) al = if (box.split_from != null) css.Alignment{} else items;
    return switch (al.kind) {
        .auto, .normal, .legacy => null,
        else => al,
    };
}

/// Whether a box's `justify-self` stretches it (`justifyOf`): an `auto`
/// width the room it has, a table's, a picture's and a field's too.
pub fn justifyStretches(box: *const Box, cb: Containing) bool {
    const al = justifyOf(box, cb) orelse return false;
    return al.kind == .stretch;
}

/// How far in from its containing block's start side a box goes, its
/// margin box leaving `free` of the room it has across it (less than
/// none where it is the wider), as its `justify-self` `al` puts it
/// (Blink's `WebkitTextAlignAndJustifySelfOffset`): none at the start
/// - for `stretch` and a baseline too -, all of it at the end, half in
/// the middle; `left` and `right` as the block runs, `self-start` and
/// `self-end` as the box does. Where it is the wider, it sticks out at
/// the side it is put at - at its end where it is `safe`.
pub fn justifyOffset(al: css.Alignment, box: *const Box, rtl: bool, free_in: i32) i32 {
    const free = if (al.overflow == .safe) @max(0, free_in) else free_in;
    // An orthogonal box's self sides its block's, which its direction
    // does not turn: a `vertical-lr` box's `self-start` its left, a
    // `vertical-rl` one's its right, in a horizontal block whatever its
    // `direction` (justify-self-htb-ltr-vlr; since html.library 1.76).
    const parent_frame = if (box.parent) |p| p.frame else box.frame;
    const turned = if (box.frame.vertical() != parent_frame.vertical())
        frame_mod.axisFrom(box.frame, parent_frame, 0).flipped != rtl
    else
        (box.style.text.direction == .rtl) != rtl;
    return switch (al.kind) {
        // `flow-end` (css.library 1.27) as `flex-end`: `end`.
        .end, .flex_end, .flow_end => free,
        .center, .anchor_center => @divTrunc(free, 2),
        .left => if (rtl) free else 0,
        .right => if (rtl) 0 else free,
        .self_start => if (turned) free else 0,
        .self_end => if (turned) 0 else free,
        else => 0,
    };
}

/// A box that avoids floats put in the room they leave, `room` across
/// its containing block's content box, `solve` having left its margins
/// as given (an `auto` one 0): its border box there - its margins may
/// reach over the floats -, as wide as the room where its width is
/// `auto`; one of a width of its own put in the room as `beside` says.
/// Its content width is answered, its margins set.
pub fn avoid(box: *Box, cb: Containing, room: [2]i32, used: i32, auto_width: bool, bp: i32) i32 {
    if (auto_width) {
        const from = @max(box.margin[left], room[0]);
        const to = @min(cb.width -| box.margin[right], room[1]);
        const inside = @max(0, to -| from -| bp);
        // At its start side of what its margins leave: right to left
        // left of it where that is narrower than its borders and
        // paddings (Blink's `LayoutNewFormattingContext`).
        const x = if (cb.rtl) to -| inside -| bp else from;
        box.margin[left] = x;
        box.margin[right] = cb.width -| x -| inside -| bp;
        return inside;
    }
    beside(box, cb, room, used +| bp);
    return used;
}

/// A box whose border box is `size` across put in the room floats leave
/// it, as Blink puts a formatting context of its own in a layout
/// opportunity (`LayoutNewFormattingContext`): from the room's start
/// side, or from where its start margin puts it where that is further
/// in, its margins as given; moved along from there by its `auto`
/// margins, which share what the room leaves it - one at its start
/// takes it all -, else by its `justify-self` (`justifyOf`), else by
/// the side the box it is in puts its blocks at
/// (`Containing.align_blocks`), given what the room and its margins
/// leave - none where that is nothing for the latter.
fn beside(box: *Box, cb: Containing, room: [2]i32, size: i32) void {
    const given = box.margin;
    const line_left = @max(given[left], room[0]);
    const line_right = @min(cb.width -| given[right], room[1]);
    const across = room[1] -| room[0];
    const own = !box.flags.anonymous;
    const margins = box.style.edges.margin;
    const left_auto = own and margins[left].kind == .auto;
    const right_auto = own and margins[right].kind == .auto;
    // How far in from its start side.
    var offset: i32 = 0;
    if (left_auto or right_auto) {
        // What the room leaves within the margins given - an `auto` one
        // none -, which the `auto` margins share (Blink's
        // `LayoutNewFormattingContext`: the line's room less its
        // margins).
        const avail = line_right -| line_left;
        const start_auto = if (cb.rtl) right_auto else left_auto;
        const end_auto = if (cb.rtl) left_auto else right_auto;
        if (start_auto and end_auto) {
            offset = @max(0, @divTrunc(avail -| size, 2));
        } else if (start_auto) {
            offset = @max(0, avail -| size);
        }
    } else if (justifyOf(box, cb)) |al| {
        offset = justifyOffset(al, box, cb.rtl, across -| size -| given[left] -| given[right]);
    } else if (cb.align_blocks) |a| {
        const free = @max(0, across -| size -| given[left] -| given[right]);
        offset = switch (a) {
            .center => @divTrunc(free, 2),
            .left => if (cb.rtl) free else 0,
            .right => if (cb.rtl) 0 else free,
        };
    }
    const x = if (cb.rtl) line_right -| offset -| size else line_left +| offset;
    box.margin[left] = x;
    box.margin[right] = cb.width -| x -| size;
}

/// CSS 2's equation solved for a content width `width` (null for
/// `auto`): the margins it leaves are put in the box; the content width
/// is answered.
pub fn solve(box: *Box, cb: Containing, width: ?i32, start_auto_in: bool, end_auto_in: bool, bp: i32) i32 {
    const start: usize = if (cb.rtl) right else left;
    const end: usize = if (cb.rtl) left else right;
    var start_auto = start_auto_in;
    var end_auto = end_auto_in;
    if (cb.rtl) std.mem.swap(bool, &start_auto, &end_auto);
    if (cb.shrink) {
        // An inline block's auto margins are none.
        if (start_auto) box.margin[start] = 0;
        if (end_auto) box.margin[end] = 0;
        return width.?;
    }
    if (start_auto) box.margin[start] = 0;
    if (end_auto) box.margin[end] = 0;
    const w = width orelse {
        return @max(0, cb.width -| box.margin[left] -| box.margin[right] -| bp);
    };
    // Beside floats its margins stay as given: `avoid` puts it in the
    // room they leave.
    if (cb.room != null) return w;
    const left_over = cb.width -| box.margin[left] -| box.margin[right] -| bp -| w;
    if (start_auto and end_auto) {
        if (left_over > 0) {
            box.margin[start] = @divTrunc(left_over, 2);
            box.margin[end] = left_over -| box.margin[start];
        }
    } else if (start_auto) {
        box.margin[start] = cb.width -| box.margin[end] -| bp -| w;
    } else if (end_auto) {
        box.margin[end] = cb.width -| box.margin[start] -| bp -| w;
    } else if (justifyOf(box, cb)) |al| {
        // Its `justify-self` (since 1.53): its margin box put in what is
        // left over as that says, ahead of a `-webkit-` `text-align`.
        box.margin[start] +|= justifyOffset(al, box, cb.rtl, left_over);
        box.margin[end] = cb.width -| bp -| w -| box.margin[start];
    } else if (cb.align_blocks) |a| {
        // A `-webkit-` `text-align` of the box it is in: the margin box
        // put at the side it names, in what is left over - none where
        // the box is too wide, which sticks out at its end -, from its
        // start (Blink's `WebkitTextAlignAndJustifySelfOffset`).
        const free = @max(0, left_over);
        box.margin[start] +|= switch (a) {
            .center => @divTrunc(free, 2),
            .left => if (cb.rtl) free else 0,
            .right => if (cb.rtl) 0 else free,
        };
        box.margin[end] = cb.width -| bp -| w -| box.margin[start];
    } else {
        // Over-constrained: the end margin gives way.
        box.margin[end] = cb.width -| box.margin[start] -| bp -| w;
    }
    return w;
}

// --- replaced boxes --------------------------------------------------

/// What CSS 2 makes a box of no natural size: 300 by 150 pixels.
const default_width: i32 = 300 *| seam.unit;
const default_height: i32 = 150 *| seam.unit;
const no_limit: i32 = std.math.maxInt(i32) / 2;

/// That size across and down in the frame a box is laid out in: its
/// width along the blocks of a vertical one (`frame.zig`); times its
/// zoom (`Box.zoom`, since 1.62), as Chrome 159 sizes one zoomed.
fn defaultSize(box: *const Box) [2]i32 {
    const w = zoomed(default_width, box.zoom);
    const h = zoomed(default_height, box.zoom);
    return if (box.frame.vertical()) .{ h, w } else .{ w, h };
}

/// A natural size in 64ths times a box's zoom (`Box.zoom`, since 1.62),
/// to the nearest 64th.
fn zoomed(v: i32, zoom: f32) i32 {
    if (zoom == 1) return v;
    const z = @round(@as(f64, @floatFromInt(v)) * zoom);
    return @intFromFloat(std.math.clamp(z, 0, @as(f64, @floatFromInt(no_limit))));
}

/// A replaced box's natural size and ratio, in 64ths.
const Natural = struct {
    width: ?i32 = null,
    height: ?i32 = null,
    /// A width and a height.
    ratio: ?[2]i64 = null,
    /// Without a natural size it is 300 by 150 (a picture, a canvas, a
    /// video, a frame); the others - form controls, whose content makes
    /// their size, a later row's - are as large as their style says.
    defaults: bool = false,
};

/// A picture's natural size; a `<canvas>`'s, its `width` and `height`
/// (300 and 150 unless given). Its ratio its own, or its
/// `aspect-ratio`'s where that is not `auto`, or where it has none of
/// its own. `styler` works out its `object-view-box`'s `calc()` insets
/// (null: their lengths alone, where only whether it has a ratio is
/// asked).
fn naturalOf(box: *const Box, styler: ?*const seam.Styler) Natural {
    var n = Natural{};
    if (box.picture) |p| {
        n.defaults = true;
        // The file's own under `image-orientation: none`; a drawn
        // picture's ratio its own, which it may have without a size.
        var own = p.naturalAt(box.style.effects.image_orientation_none, box.density);
        // An inline `<svg>` without a `viewBox`, whose file is written
        // without its `width` and `height`: theirs (since 1.61).
        if (box.node) |node| if (tree.isNamed(node, tree.NS_SVG, "svg") and svg_space.sizedByPage(node)) {
            // Its user units, an em of its font unzoomed (since 1.62).
            const given = svg_space.natural(node, box.style.font.size / box.zoom);
            own = .{ .width = given.width, .height = given.height, .ratio = given.ratio };
        };
        // Zoomed, as its style's lengths are (since 1.62).
        if (own.width > 0) n.width = zoomed(own.width, box.zoom);
        if (own.height > 0) n.height = zoomed(own.height, box.zoom);
        n.ratio = own.ratio;
    } else if (box.field != .none) {
        // A checkbox's, a radio button's, a range's, a colour's
        // (`fields.zig`); none where `appearance: none` takes its
        // drawing away - but a range's, which keeps its thumb and its
        // room to slide in, as Blink's does (since 1.35). No ratio:
        // stretched, it is as wide and as high as it is stretched to, as
        // the browsers' fields are.
        if (box.style.ui.appearance != .none or box.field == .range) {
            if (fields.naturalSize(box.field)) |natural| {
                // A range with a `<datalist>` room across it for its
                // tick marks, as Blink's (since 1.57).
                var size = natural;
                if (box.field == .range) if (box.node) |node| if (fields.rangeList(node) != null) {
                    size[1] = @max(size[1], fields.range_list_height * seam.unit);
                };
                // Along its own lines and across them - a range down
                // its column in a vertical writing mode (since 1.32) -,
                // seen in the frame it is laid out in.
                const own = box_mod.Frame.of(box.style.text.writing_mode);
                const across = own.vertical() != box.frame.vertical();
                n.width = zoomed(size[if (across) 1 else 0], box.zoom);
                n.height = zoomed(size[if (across) 0 else 1], box.zoom);
            }
        }
        const ar = box.style.box.aspect_ratio;
        if (ratioPair(ar.width, ar.height)) |r| n.ratio = r;
        return n;
    } else if (box.node) |node| {
        switch (tree.tagIn(node)) {
            .canvas => {
                n.defaults = true;
                const w = if (tree.attributeValue(node, "width")) |v| hints.nonNegative(v) orelse 300 else 300;
                const h = if (tree.attributeValue(node, "height")) |v| hints.nonNegative(v) orelse 150 else 150;
                n.width = zoomed(@as(i32, @intCast(@min(w, 1 << 20))) *| seam.unit, box.zoom);
                n.height = zoomed(@as(i32, @intCast(@min(h, 1 << 20))) *| seam.unit, box.zoom);
            },
            // A picture that is not there has no size of its own: what
            // the page gives it, or none (Blink's).
            // A frame's document none either (since 1.75).
            .video => n.defaults = true,
            // An iframe's sides its `frame-sizing` takes from its
            // document's content (`nested.measure`).
            .iframe => {
                n.defaults = true;
                if (box.nested) |f| {
                    n.width = f.natural[0];
                    n.height = f.natural[1];
                }
            },
            .object, .embed => if (box.nested != null) {
                n.defaults = true;
            },
            else => {},
        }
    }
    // A picture's or a canvas's part `object-view-box` shows: its
    // natural size, and its ratio (since 1.77).
    const canvas = if (box.node) |node| tree.tagIn(node) == .canvas else false;
    if (box.view_box) if (box.picture != null or canvas) if (n.width) |w| if (n.height) |h| {
        if (@import("pictures.zig").viewBox(box.style.effects.object_view_box, .{ w, h }, styler)) |v| {
            n.width = v[2];
            n.height = v[3];
            n.ratio = .{ v[2], v[3] };
        }
    };
    // In a vertical frame its width is along the blocks (`frame.zig`).
    if (box.frame.vertical()) {
        std.mem.swap(?i32, &n.width, &n.height);
        if (n.ratio) |r| n.ratio = .{ r[1], r[0] };
    }
    // Size containment: the size `contain-intrinsic-size` gives along
    // what is contained, and no ratio of its own (CSS Contain 2's 3.3).
    const width_contained = box_mod.widthContained(box);
    const height_contained = box_mod.heightContained(box);
    if (width_contained or height_contained) {
        n.ratio = null;
        n.defaults = false;
        if (width_contained) n.width = box_mod.intrinsicOf(box, false);
        if (height_contained) n.height = box_mod.intrinsicOf(box, true);
    }
    if (n.ratio == null and !width_contained and !height_contained) {
        if (n.width) |w| {
            if (n.height) |h| {
                if (w > 0 and h > 0) n.ratio = .{ w, h };
            }
        }
    }
    const ar = box.style.box.aspect_ratio;
    if (ratioPair(ar.width, ar.height)) |r| {
        if (!ar.auto or n.ratio == null) n.ratio = r;
    }
    return n;
}

/// A replaced box's ratio: its picture's, or its `aspect-ratio`'s.
pub fn naturalRatio(box: *const Box) ?[2]i64 {
    return naturalOf(box, null).ratio;
}

/// `v` taken through a ratio, `v` times `to` over `from`, the 64th
/// below dropped as Blink's `LayoutUnit::MulDiv` drops it.
fn through(v: i32, to: i64, from: i64) i32 {
    if (from == 0) return 0;
    const q = @divTrunc(@as(i64, v) *| to, from);
    return @intCast(std.math.clamp(q, -@as(i64, no_limit), @as(i64, no_limit)));
}

/// A replaced box's content size along an axis for `stretch`: its
/// containing block's `size` less its margins at sides `lo` and `hi`
/// and its borders and paddings `bp` there; null where that size is not
/// known, which leaves it `auto`.
fn replacedStretch(box: *const Box, size: ?i32, lo: usize, hi: usize, bp: i32) ?i32 {
    const room = size orelse return null;
    return @max(0, room -| box.margin[lo] -| box.margin[hi] -| bp);
}

fn clampSize(v: i32, least: i32, most: i32) i32 {
    return @max(least, @min(v, most));
}

/// A replaced box's content box, across and down (CSS 2's 10.3.2,
/// 10.6.2 and 10.4): a side its style gives, the other from it by the
/// box's ratio, else from its natural size; each held in by its least
/// and greatest. `cb_width` is null for its size alone, an intrinsic
/// width: a percentage of it is then none. `bp_w` and `bp_h` are its
/// borders and paddings across and down.
pub fn replacedSize(l: *Layout, box: *Box, cb_width: ?i32, cb_height: ?i32, bp_w: i32, bp_h: i32) [2]i32 {
    return replacedSizeIn(l, box, cb_width, cb_height, cb_height, bp_w, bp_h);
}

/// `replacedSize` where its least and greatest heights take their
/// percentages of `limits_height`: none where quirks mode's percentage
/// height quirk gives `cb_height` (`Containing.quirky_height`), as
/// Chrome 159 sizes a replaced box (r36).
fn replacedSizeIn(l: *Layout, box: *Box, cb_width: ?i32, cb_height: ?i32, limits_height: ?i32, bp_w: i32, bp_h: i32) [2]i32 {
    const st = box.style.box;
    const n = naturalOf(box, &l.styler);
    // Its `aspect-ratio`'s ratio, not `auto`, of the box `box-sizing`
    // names (CSS Sizing 4's 5.1): of its border box for `border-box`, as
    // Chrome 159 sizes a picture (aspect-ratio's box-sizing-*; since
    // html.library 1.76).
    const cv = RatioOf{ .r = n.ratio orelse .{ 1, 1 }, .bp = if (n.ratio != null and borderRatio(box)) .{ bp_w, bp_h } else .{ 0, 0 } };
    const default_w: i32 = if (n.defaults) defaultSize(box)[0] else 0;
    const default_h: i32 = if (n.defaults) defaultSize(box)[1] else 0;
    // `stretch`: its margin box as large as its containing block's
    // content box, where that is known (`replacedStretch`).
    const fill_w = replacedStretch(box, cb_width, left, right, bp_w);
    const fill_h = replacedStretch(box, cb_height, top, bottom, bp_h);
    const given_w = if (st.width.kind == .stretch) fill_w else specified(l, box, st.width, cb_width, bp_w, null, 0);
    const given_h = if (st.height.kind == .stretch) fill_h else specified(l, box, st.height, cb_height, bp_h, null, 0);
    // Its content sizes, for a least or greatest size of `min-content`,
    // `max-content` or `fit-content`, a picture's of its own size: of
    // the other side given by its ratio, else its natural size held in
    // by the other side's least and greatest lengths through its ratio
    // (Chrome 159's, CSS Sizing 3's 5.1); none for a form control, its
    // content's (`Natural.defaults` false).
    var sizes_w: ?Sizes = null;
    var sizes_h: ?Sizes = null;
    if (n.defaults) {
        const r = n.ratio;
        var content_w: i32 = if (given_h != null and r != null) cv.w(given_h.?) else n.width orelse if (r != null and n.height != null) cv.w(n.height.?) else default_w;
        var content_h: i32 = if (given_w != null and r != null) cv.h(given_w.?) else n.height orelse if (r != null and n.width != null) cv.h(n.width.?) else default_h;
        if (r != null) {
            if (given_h == null) {
                const lo = specified(l, box, st.min_height, limits_height, bp_h, null, 0) orelse 0;
                const hi = if (st.max_height.kind == .none) null else specified(l, box, st.max_height, limits_height, bp_h, null, 0);
                if (hi) |m| content_w = @min(content_w, cv.w(m));
                content_w = @max(content_w, cv.w(lo));
            }
            if (given_w == null) {
                const lo = specified(l, box, st.min_width, cb_width, bp_w, null, 0) orelse 0;
                const hi = if (st.max_width.kind == .none) null else specified(l, box, st.max_width, cb_width, bp_w, null, 0);
                if (hi) |m| content_h = @min(content_h, cv.h(m));
                content_h = @max(content_h, cv.h(lo));
            }
        }
        sizes_w = .{ .min = content_w, .max = content_w };
        sizes_h = .{ .min = content_h, .max = content_h };
    }
    const least_w = (if (st.min_width.kind == .stretch) fill_w else specified(l, box, st.min_width, cb_width, bp_w, sizes_w, 0)) orelse 0;
    const most_w = @max(least_w, (if (st.max_width.kind == .stretch) fill_w else if (st.max_width.kind == .none) null else specified(l, box, st.max_width, cb_width, bp_w, sizes_w, 0)) orelse no_limit);
    const least_h = (if (st.min_height.kind == .stretch) fill_h else specified(l, box, st.min_height, limits_height, bp_h, sizes_h, 0)) orelse 0;
    const most_h = @max(least_h, (if (st.max_height.kind == .stretch) fill_h else if (st.max_height.kind == .none) null else specified(l, box, st.max_height, limits_height, bp_h, sizes_h, 0)) orelse no_limit);
    if (given_w) |gw| {
        const w = clampSize(gw, least_w, most_w);
        const h = given_h orelse if (n.ratio != null) cv.h(w) else n.height orelse default_h;
        return .{ w, clampSize(h, least_h, most_h) };
    }
    if (given_h) |gh| {
        const h = clampSize(gh, least_h, most_h);
        const w = if (n.ratio != null) cv.w(h) else n.width orelse default_w;
        return .{ clampSize(w, least_w, most_w), h };
    }
    const r = n.ratio orelse return .{
        clampSize(n.width orelse default_w, least_w, most_w),
        clampSize(n.height orelse default_h, least_h, most_h),
    };
    // Both sides its own, by its ratio; with a ratio and no size, as wide
    // as the room there is (CSS 2's suggestion).
    const w = n.width orelse if (n.height) |nh| cv.w(nh) else if (cb_width) |cw| @max(0, cw -| box.margin[left] -| box.margin[right] -| bp_w) else default_w;
    const h = if (n.width == null and n.height != null) n.height.? else cv.h(w);
    const held = heldIn(w +| cv.bp[0], h +| cv.bp[1], r, least_w +| cv.bp[0], most_w +| cv.bp[0], least_h +| cv.bp[1], most_h +| cv.bp[1]);
    return .{ @max(0, held[0] -| cv.bp[0]), @max(0, held[1] -| cv.bp[1]) };
}

/// A picture's ratio taking a content width to a height and back, of
/// its border box where `bp` holds its borders and paddings
/// (`borderRatio`).
const RatioOf = struct {
    r: [2]i64,
    bp: [2]i32,

    fn h(c: RatioOf, width: i32) i32 {
        return @max(0, through(width +| c.bp[0], c.r[1], c.r[0]) -| c.bp[1]);
    }

    fn w(c: RatioOf, height: i32) i32 {
        return @max(0, through(height +| c.bp[1], c.r[0], c.r[1]) -| c.bp[0]);
    }
};

/// Whether a picture's ratio is its `aspect-ratio`'s of its border box:
/// a ratio not `auto`, and `box-sizing: border-box`.
fn borderRatio(box: *const Box) bool {
    const ar = box.style.box.aspect_ratio;
    return box.style.box.box_sizing == .border_box and !ar.auto and ar.width > 0 and ar.height > 0;
}

/// A replaced box's content box as its natural size and ratio make it,
/// no least or greatest size applied: what a picture that is a flex item
/// asks along its main axis. `cb_width` and `bp_w` as `replacedSize`
/// takes them.
pub fn naturalSize(l: *const Layout, box: *Box, cb_width: ?i32, bp_w: i32) [2]i32 {
    const n = naturalOf(box, &l.styler);
    const default_w: i32 = if (n.defaults) defaultSize(box)[0] else 0;
    const default_h: i32 = if (n.defaults) defaultSize(box)[1] else 0;
    const r = n.ratio orelse return .{ n.width orelse default_w, n.height orelse default_h };
    const w = n.width orelse if (n.height) |nh| through(nh, r[0], r[1]) else if (cb_width) |cw| @max(0, cw -| box.margin[left] -| box.margin[right] -| bp_w) else default_w;
    const h = if (n.width == null and n.height != null) n.height.? else through(w, r[1], r[0]);
    return .{ w, h };
}

/// A box's preferred aspect ratio of its own (CSS Sizing 4's 5): its
/// `aspect-ratio`, of its content box or of the box `box-sizing` names -
/// of its content box always for `auto && <ratio>`, as no box that is
/// not a picture has a ratio of its own to take first.
pub const Ratio = struct {
    r: [2]i64,
    content: bool,

    /// The content height it makes of a content width.
    pub fn heightOf(ra: Ratio, width: i32, bp_w: i32, bp_h: i32) i32 {
        if (ra.content) return through(@max(0, width), ra.r[1], ra.r[0]);
        return @max(0, through(@max(0, width) +| bp_w, ra.r[1], ra.r[0]) -| bp_h);
    }

    /// The content width it makes of a content height.
    pub fn widthOf(ra: Ratio, height: i32, bp_w: i32, bp_h: i32) i32 {
        if (ra.content) return through(@max(0, height), ra.r[0], ra.r[1]);
        return @max(0, through(@max(0, height) +| bp_h, ra.r[0], ra.r[1]) -| bp_w);
    }
};

/// The ratio of a box that is not a picture (`naturalOf` has a
/// picture's): a block's, an inline block's, a flex container's. Null
/// where it has none: no `aspect-ratio`, or a box it does not apply to -
/// an anonymous one, a table or a part of one.
pub fn ratioOf(box: *const Box) ?Ratio {
    if (box.flags.replaced or box.flags.anonymous or box.part != .none) return null;
    if (box.kind != .block and box.kind != .inline_block) return null;
    const ar = box.style.box.aspect_ratio;
    const r = ratioPair(ar.width, ar.height) orelse return null;
    return .{ .r = r, .content = ar.auto or box.style.box.box_sizing != .border_box };
}

/// An `aspect-ratio`'s width and height as a ratio of whole numbers,
/// both scaled by the power of two that makes the larger of them
/// 2^23 to 2^24: one of fractions of a 64th kept - Chrome 159 makes a
/// block 100 wide of `0.00025 / 0.0001` 40 high (fractional-aspect-
/// ratio) -, and `3 / 2` exactly so, not a 64th short (since
/// html.library 1.76). Null for none.
fn ratioPair(width: f32, height: f32) ?[2]i64 {
    if (!(width > 0) or !(height > 0) or !std.math.isFinite(width) or !std.math.isFinite(height)) return null;
    const most = @max(width, height);
    const scale: f64 = std.math.ldexp(@as(f64, 1), 23 - std.math.frexp(@as(f64, most)).exponent + 1);
    const w: i64 = @intFromFloat(@round(@as(f64, width) * scale));
    const h: i64 = @intFromFloat(@round(@as(f64, height) * scale));
    if (w <= 0 or h <= 0) return null;
    return .{ w, h };
}

/// The least and greatest widths a box's ratio carries over from its
/// least and greatest heights where its height is the ratio's to make -
/// `auto`, or a percentage of a height not known - and its width is not
/// given as a length (CSS Sizing 4's 5.2.1, as Blink's
/// `ComputeTransferredMinMaxInlineSizes`); null for any other.
pub fn transferredWidths(l: *Layout, box: *Box, cb_height: ?i32) ?Sizes {
    const ra = ratioOf(box) orelse return null;
    const st = box.style;
    if (st.box.width.kind == .length_percentage) return null;
    const bp_w = borderPadding(box, left, right);
    const bp_h = borderPadding(box, top, bottom);
    if (specified(l, box, st.box.height, cb_height, bp_h, null, 0) != null) return null;
    var s = Sizes{ .min = 0, .max = no_limit };
    const least_h = specified(l, box, st.box.min_height, cb_height, bp_h, null, 0) orelse 0;
    if (least_h > 0) s.min = ra.widthOf(least_h, bp_w, bp_h);
    if (st.box.max_height.kind != .none) {
        if (specified(l, box, st.box.max_height, cb_height, bp_h, null, 0)) |m| s.max = ra.widthOf(m, bp_w, bp_h);
    }
    s.max = @max(s.max, s.min);
    return s;
}

/// A box's least and greatest widths `least` and `most` with those its
/// ratio carries over (`transferredWidths`): its own least width kept
/// over a greatest carried over.
pub fn withTransferred(least: *?i32, most: *?i32, t: Sizes) void {
    const most_v = most.* orelse no_limit;
    const least_v = @max(least.* orelse 0, @min(t.min, most_v));
    least.* = least_v;
    most.* = @max(@min(most_v, t.max), least_v);
}

/// Whether a box with a ratio is held no smaller than its content along
/// the side the ratio makes (CSS Sizing 4's 5.1): where its least size
/// there is `auto`, and it is no scroll container.
pub fn ratioHoldsContent(box: *const Box, least: css.Size) bool {
    return least.kind == .auto and !box.flags.scrolls;
}

/// A replaced box's content size along one side from its size along the
/// other by its ratio: its width from its height `size` (`across`), or
/// its height from its width; null where it has no ratio.
pub fn throughRatio(l: *const Layout, box: *const Box, size: i32, across: bool) ?i32 {
    const r = naturalOf(box, &l.styler).ratio orelse return null;
    return if (across) through(size, r[0], r[1]) else through(size, r[1], r[0]);
}

/// CSS 2's table of 10.4: a size `w` by `h` of ratio `r` held in by its
/// least and greatest widths and heights, the ratio kept as far as they
/// let it be.
fn heldIn(w: i32, h: i32, r: [2]i64, least_w: i32, most_w: i32, least_h: i32, most_h: i32) [2]i32 {
    if (w <= 0 or h <= 0) return .{ clampSize(w, least_w, most_w), clampSize(h, least_h, most_h) };
    const wide = @as(i64, w);
    const high = @as(i64, h);
    if (w > most_w and h > most_h) {
        if (@as(i64, most_w) *| high <= @as(i64, most_h) *| wide) return .{ most_w, @max(least_h, through(most_w, r[1], r[0])) };
        return .{ @max(least_w, through(most_h, r[0], r[1])), most_h };
    }
    if (w < least_w and h < least_h) {
        if (@as(i64, least_w) *| high <= @as(i64, least_h) *| wide) return .{ @min(most_w, through(least_h, r[0], r[1])), least_h };
        return .{ least_w, @min(most_h, through(least_w, r[1], r[0])) };
    }
    if (w < least_w and h > most_h) return .{ least_w, most_h };
    if (w > most_w and h < least_h) return .{ most_w, least_h };
    if (w > most_w) return .{ most_w, @max(through(most_w, r[1], r[0]), least_h) };
    if (w < least_w) return .{ least_w, @min(through(least_w, r[1], r[0]), most_h) };
    if (h > most_h) return .{ @max(through(most_h, r[0], r[1]), least_w), most_h };
    if (h < least_h) return .{ @min(through(least_h, r[0], r[1]), most_w), least_h };
    return .{ w, h };
}

/// The borders and fixed paddings of two sides, from the style alone,
/// before the box's edges are resolved.
pub fn fixedBorderPadding(st: *const css.Style, a: usize, b: usize) i32 {
    var v: i32 = 0;
    const e = st.edges;
    for ([_]usize{ a, b }) |side| {
        if (e.padding[side].kind == .length) v +|= seam.fromPx(e.padding[side].px);
        if (e.border_style[side] != .none and e.border_style[side] != .hidden) v +|= seam.fromPx(e.border_width[side]);
    }
    return v;
}

/// A size taken of the containing block's: a percentage, or a
/// calculation that may hold one.
/// A table cell whose table's height or own height is given: what is in it
/// is laid out once as if its percentages of the cell's height were of
/// nothing yet.
fn restrictedCell(cell: *const Box) bool {
    // Its own height a length, or its table's any (Blink's
    // `IsRestrictedBlockSizeTableCell`: a percentage of the cell's own
    // is not, nor a row's height - since 1.75).
    const h = cell.style.box.height;
    if (h.kind == .length_percentage and h.value.kind == .length) return true;
    const row = cell.parent orelse return false;
    var at = row.parent;
    while (at) |b| : (at = b.parent) {
        if (b.part == .table) return b.style.box.height.kind != .auto;
    }
    return false;
}

fn isPercentage(size: css.Size) bool {
    return size.kind == .length_percentage and size.value.kind != .length;
}

/// The root element's box laid out for a viewport `width` by `height`,
/// in 64ths.
pub fn layoutRoot(l: *Layout, root: *Box, width: i32, height: i32) Error!void {
    var outside = float_mod.Context{};
    defer outside.deinit(l.memory);
    l.bfc = &outside;
    l.waiting.clear();
    l.foreigns.clear();
    l.root = root;
    l.anchor_map = null;
    l.anchored_any = false;
    l.anchored_scrolls = false;
    l.anchored_view = false;
    l.lead = 0;
    l.met_vertical = false;
    l.annotations = holdsAnnotation(root);
    // A page whose writing mode is vertical: laid out in its frame
    // turned, the initial containing block with it, and put back once
    // all is placed (`frame.zig`).
    const principal = frame_mod.principalOf(root);
    l.principal = principal;
    // Its orthogonal flows measured once in each room while it is placed
    // (`Layout.crossed`).
    {
        l.enterMeasured();
        defer l.leaveMeasured();
        if (principal.vertical()) {
            errdefer frame_mod.restore(l, root);
            try frame_mod.enter(l, root, principal);
            l.viewport_width = height;
            l.viewport_height = width;
            try placeRoot(l, root, height, width);
            l.viewport_width = width;
            l.viewport_height = height;
            try frame_mod.settleRoot(l, root, principal, width, height);
        } else if (l.vertical) {
            // A horizontal page that holds a vertical box: each box given its
            // frame, what a vertical one's content leaves put back.
            errdefer frame_mod.restore(l, root);
            try frame_mod.enter(l, root, principal);
            l.viewport_width = width;
            l.viewport_height = height;
            try placeRoot(l, root, width, height);
            try frame_mod.settleRoot(l, root, principal, width, height);
        } else {
            l.viewport_width = width;
            l.viewport_height = height;
            try placeRoot(l, root, width, height);
        }
    }
    // The foreignObjects the `<svg>`s draw, now that their sizes are
    // known.
    try layOutForeigns(l);
    // A page whose start is at its right begins where what it draws
    // reaches leftwards.
    frame_mod.lead(l, root, principal);
    // Those `sticky`, told how they are held.
    try position.settleSticky(l, root);
}

/// The root laid out in the initial containing block, `width` by
/// `height`, and placed; the boxes positioned in that block or in the
/// viewport laid out after it.
fn placeRoot(l: *Layout, root: *Box, width: i32, height: i32) Error!void {
    const rtl = root.style.text.direction == .rtl;
    const cb = Containing{ .width = width, .height = height, .rtl = rtl };
    // A root floated: as wide as its content, at its side of the
    // initial containing block.
    const side: ?float_mod.Side = switch (root.style.layout.float) {
        .none => null,
        .left => .left,
        .right => .right,
        .inline_start => if (rtl) .right else .left,
        .inline_end => if (rtl) .left else .right,
    };
    // A root positioned absolutely or `fixed`: laid out and placed in
    // the initial containing block as any box so positioned, its static
    // position the block's top left, as Chrome 159 places it (CSS 2's
    // abspos-containing-block-initial-004a to -004d; since html.library
    // 1.76).
    const pos = root.style.layout.position;
    if (root.flags.positioned and (pos == .absolute or pos == .fixed)) {
        root.x = 0;
        root.y = 0;
        try l.waiting.append(l.memory, .{ .box = root, .container = root, .x = 0, .y = 0, .cb = null });
        try position.layOutAtRoot(l, root);
        return;
    }
    if (side) |s| {
        try layoutAtomic(l, root, cb);
        root.x = if (s == .right) width -| root.margin[right] -| root.width else root.margin[left];
    } else {
        _ = try layoutBlock(l, root, cb);
        root.x = root.margin[left];
    }
    root.y = root.margin[top];
    // Moved where it is positioned relatively.
    if (root.flags.positioned and root.style.layout.position == .relative) {
        const d = position.relative(l, root, width, height, rtl);
        root.x +|= d[0];
        root.y +|= d[1];
    }
    // The boxes positioned in the initial containing block, or in the
    // viewport.
    try position.layOutAtRoot(l, root);
}

/// The `<foreignObject>`s drawn by the `<svg>`s laid out (`foreigns`),
/// each laid out once all is placed and put onto the physical frame,
/// its svg's size known (since 1.59): those in an svg in one as they are
/// met, its svg put among them as that one is laid out. Not in the
/// frame of every page's layout: what places them is large.
noinline fn layOutForeigns(l: *Layout) Error!void {
    if (l.foreigns.len == 0) return;
    var done: PointerMap(bool) = .{};
    defer done.deinit(l.memory);
    var i: usize = 0;
    while (i < l.foreigns.len) : (i += 1) {
        const svg = l.foreigns.items()[i];
        if (done.get(svg) != null) continue;
        try done.put(l.memory, svg, true);
        var at = svg.first;
        while (at) |fo| : (at = fo.next) {
            if (fo.foreign != null) try layOutForeign(l, svg, fo);
        }
    }
}

/// A drawn `<foreignObject>`, a box of `svg`'s (`Box.foreign`), laid out
/// as Chrome 158 lays one out (since 1.59): placed in its svg's viewport
/// as SVG places it (`svg_space.place`) - its `width` and `height` in
/// user units its border box's, whatever its `box-sizing`, the matrix
/// that draws it and the viewports that cut it off kept for its
/// painting -, and laid out at that size as a block that is a flow root,
/// its margins, least and greatest sizes of no effect, what it holds in
/// its own frame where its writing mode is vertical. It is at the
/// corner of its svg's content box: what draws it elsewhere is its
/// matrix, which layout never sees.
fn layOutForeign(l: *Layout, svg: *Box, fo: *Box) Error!void {
    const f = fo.foreign.?;
    const cx = svg.border[left] +| svg.padding[left];
    const cy = svg.border[top] +| svg.padding[top];
    const content = [2]f32{
        pxOf(@max(0, svg.width -| cx -| svg.border[right] -| svg.padding[right])),
        pxOf(@max(0, svg.height -| cy -| svg.border[bottom] -| svg.padding[bottom])),
    };
    var clips: [svg_space.max_clips]box_mod.SvgClip = undefined;
    const placed = svg_space.place(svg.node.?, f.chain, fo.node.?, fo.style, content, svg.zoom, &clips, f.geometry);
    f.matrix = placed.matrix;
    f.clips = &.{};
    if (placed.clip_count > 0) {
        const kept = l.pool.alloc(box_mod.SvgClip, placed.clip_count) orelse return error.OutOfMemory;
        @memcpy(kept, clips[0..placed.clip_count]);
        f.clips = kept;
    }
    // Its size as a float is a layout unit: the fraction below a 64th
    // dropped, as Blink's `LayoutUnit` takes it.
    const w = @max(0, seam.fromPx(placed.width));
    const h = @max(0, seam.fromPx(placed.height));
    resolveEdges(l, fo, w);
    const bp_across = borderPadding(fo, left, right);
    const bp_down = borderPadding(fo, top, bottom);
    const cb = Containing{
        .width = @max(w, bp_across),
        .height = h,
        .exact = true,
        .forced_height = @max(0, h -| bp_down),
        .percent_basis = w,
        .rtl = fo.style.text.direction == .rtl,
    };
    if (l.vertical) {
        // Its own frame, the page's whatever: what it holds is in its
        // own space, as its svg draws it.
        try frame_mod.enter(l, fo, .horizontal);
        errdefer frame_mod.restore(l, fo);
        _ = try layoutBlock(l, fo, cb);
        try frame_mod.settleRoot(l, fo, .horizontal, fo.width, fo.height);
    } else {
        _ = try layoutBlock(l, fo, cb);
    }
    fo.x = cx;
    fo.y = cy;
    fo.margin = .{ 0, 0, 0, 0 };
}

/// A length in 64ths in CSS pixels.
fn pxOf(v: i32) f32 {
    return @as(f32, @floatFromInt(v)) / @as(f32, @floatFromInt(seam.unit));
}

/// A block laid out in `cb`: its edges, width, children and height. Its
/// place is the caller's to set. A flow root lays out its floats in a
/// formatting context of its own, and is as high as they reach where
/// its height is `auto`; a scroll container takes the room of its
/// scroll bars from its content, between its padding and its border;
/// the boxes positioned absolutely whose containing block it is are
/// laid out once it is.
pub fn layoutBlock(l: *Layout, box: *Box, cb: Containing) Error!Outcome {
    // A flex or grid item laid out again within what it was laid out in
    // last, nothing in it laid out since: as it was. A flex in a flex
    // measures its items, and they theirs, as many times over as they
    // are deep (the html and css plan's row 12: GitHub's page was laid
    // out ten times for each of its boxes).
    if (box.laid) |was| {
        if (was.holds(l, cb) or was.holdsAs(l, box, cb)) {
            was.give(box);
            try position.waitAgain(l, was.waiting);
            return was.outcome;
        }
    }
    // What holds it is laid out otherwise now.
    var up: ?*Box = box;
    while (up) |b| : (up = b.parent) {
        if (b.laid) |was| was.valid = false;
    }
    if (!cb.item or l.subgrid != null or !box.flags.flow_root or isSubgrid(box)) return layoutOwn(l, box, cb);
    const waiting_mark = l.waiting.len;
    const out = try layoutOwn(l, box, cb);
    // The boxes in it positioned for a containing block outside it, which
    // it left put aside: kept with it, and put aside again where it is
    // given again - else they would not be laid out. GitHub's headings
    // for screen readers (`.sr-only`, absolute in a box far above) kept
    // every flex item around them from being given again, and the page
    // was laid out 128 times over where they were deepest (html.library
    // 1.17).
    const left_waiting = l.waiting.items()[waiting_mark..];
    const kept = l.pool.alloc(position.Waiting, left_waiting.len) orelse return out;
    @memcpy(kept, left_waiting);
    const laid = box.laid orelse (l.pool.create(Laid) orelse return out);
    laid.* = .{ .cb = cb, .outcome = out, .left = .of(box), .waiting = kept, .natural = l.natural };
    box.laid = laid;
    return out;
}

/// Whether two containing blocks are alike but for the height they give
/// the box, or none, and what percentages of heights are of.
fn alikeButHeight(a: Containing, b: Containing) bool {
    var x = a;
    var y = b;
    x.height = null;
    y.height = null;
    x.forced_height = null;
    y.forced_height = null;
    x.forced_indefinite = false;
    y.forced_indefinite = false;
    x.unsized = false;
    y.unsized = false;
    return std.meta.eql(x, y);
}

/// Whether a size takes a percentage of a height, or fills it
/// (`stretch`), where it is a height: an expression is taken for one.
fn ofHeight(size: css.Size) bool {
    return switch (size.kind) {
        .length_percentage, .fit_content_of => size.value.kind != .length,
        .stretch => true,
        else => false,
    };
}

/// Whether a box takes a percentage of the height of the block it is
/// in, or fills it: its height, least or greatest height, inset down or
/// up, or - a flex item (`item`) - its flex basis.
fn takesHeight(b: *const Box, item: bool) bool {
    const st = b.style;
    if (ofHeight(st.box.height) or ofHeight(st.box.min_height) or ofHeight(st.box.max_height)) return true;
    if (ofHeight(st.position.inset[top]) or ofHeight(st.position.inset[bottom])) return true;
    return item and ofHeight(st.layout.flex_basis);
}

/// Whether a box, as high as it was, lays out as it was whatever height
/// what it holds takes percentages of - its own, as a definite height,
/// or none: nothing in its flow or on its lines takes one of it, and of
/// a flex container's items - which take theirs of it, and are as
/// definite as it is - neither those nor what they hold (as deep as
/// items go). A block whose height is `auto` holds that off from what
/// is in it. A grid, a table, columns and a row gap of a percentage are
/// taken for such. Found once a styling, and kept on the box.
pub fn heightsFree(l: *const Layout, box: *Box) bool {
    switch (box.heights) {
        .free => return true,
        .taken => return false,
        .unknown => {},
    }
    const gap = box.style.layout.row_gap;
    var free = !box_mod.isGridContainer(box) and !box.flags.multicol and box.part == .none and
        (gap.normal or gap.value.kind == .length);
    if (free) free = childrenFree(l, box, box);
    box.heights = if (free) .free else .taken;
    return free;
}

/// Whether the children of `parent` - `holder`, or an inline box on its
/// lines - take no percentage of `holder`'s height (`heightsFree`); nor
/// what is in a block that passes that height on to what it holds - an
/// anonymous one, or in quirks mode one of `height: auto`
/// (`passesPercentBasis`, r36).
fn childrenFree(l: *const Layout, holder: *Box, parent: *const Box) bool {
    const items = box_mod.isFlexContainer(holder) and parent == holder;
    var child = parent.first;
    while (child) |c| : (child = c.next) {
        if (c.kind == .text or c.kind == .line_break or c.out.absolutely()) continue;
        if (takesHeight(c, items)) return false;
        if (c.kind == .@"inline") {
            if (!childrenFree(l, holder, c)) return false;
        } else if (items) {
            if (c.part != .none or !heightsFree(l, c)) return false;
        } else if (passesPercentBasis(l, c)) {
            if (!childrenFree(l, holder, c)) return false;
        }
    }
    return true;
}

/// A box's last layout (`Box.laid`): what it was laid out within, what
/// it gave, and what it left on the box.
pub const Laid = struct {
    cb: Containing,
    outcome: Outcome,
    left: Left,
    /// The boxes positioned for a containing block outside it that it
    /// put aside, as it left them.
    waiting: []const position.Waiting = &.{},
    /// How high its content made it, with its scroll bars (`Layout.natural`).
    natural: i32 = 0,
    /// Nothing in it laid out since.
    valid: bool = true,

    const Left = struct {
        width: i32,
        height: i32,
        margin: box_mod.Sides,
        border: box_mod.Sides,
        padding: box_mod.Sides,
        lines: ?*box_mod.Lines,
        first_baseline: ?i32,
        last_baseline: ?i32,
        grid: ?*box_mod.Grid,
        cell: box_mod.Cell,
        scroll: ?*box_mod.Scroll,
        sticky: ?*box_mod.Sticky,
        clamp_lines: u32,
        clamp_mark: u32,
        clamp_ellipsis: ?[]const u8,
        multicol: ?*box_mod.Multicol,
        gap_rules: []box_mod.GapRule,

        fn of(b: *const Box) Left {
            return .{
                .width = b.width,
                .height = b.height,
                .margin = b.margin,
                .border = b.border,
                .padding = b.padding,
                .lines = b.lines,
                .first_baseline = b.first_baseline,
                .last_baseline = b.last_baseline,
                .grid = b.grid,
                .cell = b.cell,
                .scroll = b.scroll,
                .sticky = b.sticky,
                .clamp_lines = b.clamp_lines,
                .clamp_mark = b.clamp_mark,
                .clamp_ellipsis = b.clamp_ellipsis,
                .multicol = b.multicol,
                .gap_rules = b.gap_rules,
            };
        }
    };

    fn holds(laid: *const Laid, l: *const Layout, cb: Containing) bool {
        return laid.valid and l.subgrid == null and std.meta.eql(laid.cb, cb);
    }

    /// Whether laid out within `cb`, which gives it another height to be,
    /// or none, it would be as it was all the same - as Blink's layout
    /// cache passes by such a change: a flex item measured, then laid out
    /// as high as it measured; laid out, then stretched as high as it
    /// already is. So where its own height is its content's, it comes out
    /// as high as it was, and nothing in it takes a percentage of a height
    /// (`heightsFree`), which would be of another one now.
    fn holdsAs(laid: *const Laid, l: *Layout, box: *Box, cb: Containing) bool {
        if (!laid.valid or l.subgrid != null or !alikeButHeight(laid.cb, cb)) return false;
        if (box.flags.replaced or box.part != .none or box.field != .none or box.flags.multicol) return false;
        const st = box.style;
        if ((!box.flags.anonymous and st.box.height.kind != .auto) or ratioOf(box) != null) return false;
        const e = laid.left;
        const bp = e.border[top] +| e.border[bottom] +| e.padding[top] +| e.padding[bottom];
        const now = cb.forced_height orelse laid.natural;
        if (now != e.height -| bp) return false;
        // Its least and greatest heights leave it so.
        if (!box.flags.anonymous and !cb.unsized) {
            const least = specified(l, box, st.box.min_height, cb.height, bp, null, 0) orelse 0;
            if (now < least) return false;
            if (st.box.max_height.kind != .none) {
                if (specified(l, box, st.box.max_height, cb.height, bp, null, 0)) |most| {
                    if (now > most) return false;
                }
            }
        }
        return heightsFree(l, box);
    }

    fn give(laid: *const Laid, b: *Box) void {
        const e = laid.left;
        b.width = e.width;
        b.height = e.height;
        b.margin = e.margin;
        b.border = e.border;
        b.padding = e.padding;
        b.lines = e.lines;
        b.first_baseline = e.first_baseline;
        b.last_baseline = e.last_baseline;
        b.grid = e.grid;
        b.cell = e.cell;
        b.scroll = e.scroll;
        b.sticky = e.sticky;
        b.clamp_lines = e.clamp_lines;
        b.clamp_mark = e.clamp_mark;
        b.clamp_ellipsis = e.clamp_ellipsis;
        b.multicol = e.multicol;
        b.gap_rules = e.gap_rules;
    }
};

/// A grid whose columns or rows are its grid's: laid out with its
/// grid's tracks.
fn isSubgrid(box: *const Box) bool {
    if (!box_mod.isGridContainer(box)) return false;
    const gs = box.style.grid;
    return gs.template_columns.kind == .subgrid or gs.template_rows.kind == .subgrid;
}

/// A block laid out afresh: in its own frame where that is not the one
/// its parent lays it out in (`frame.layoutFramed`) - unless it is in
/// its own already, measured as it is laid out there.
fn layoutOwn(l: *Layout, box: *Box, cb: Containing) Error!Outcome {
    const outer = frame_mod.outerOf(l, box);
    if (box.frame != outer and !frame_mod.inOwn(l, box)) return frame_mod.layoutFramed(l, box, cb, outer);
    return layoutFresh(l, box, cb);
}

/// A replaced box's width and margins set, and its content height
/// (`layoutFresh`): apart, off that frame (r36).
fn sizeReplaced(l: *Layout, box: *Box, cb: Containing) Error!?i32 {
    const st = box.style;
    var height: ?i32 = null;
    const bp = borderPadding(box, left, right);
    // Its percentages of its containing block's width where it is laid
    // out at a width given (`Containing.exact`): of the box positioned
    // absolutely's, a flex item's, as Chrome 159 resolves them (CSS2's
    // absolute-replaced-width-006; since html.library 1.76).
    const basis = if (cb.exact) cb.percent_basis orelse cb.width else cb.width;
    var size = replacedSizeIn(l, box, basis, cb.height, cb.insetHeight(), bp, borderPadding(box, top, bottom));
    // `width: stretch` as a `justify-self` that stretches: the room
    // floats leave it too.
    if ((st.box.width.kind == .auto and justifyStretches(box, cb)) or (st.box.width.kind == .stretch and !cb.unknown_width)) size = stretchedReplaced(l, box, cb, size, bp, borderPadding(box, top, bottom));
    _ = solve(box, cb, size[0], st.edges.margin[left].kind == .auto, st.edges.margin[right].kind == .auto, bp);
    if (cb.room) |room| _ = avoid(box, cb, room, size[0], false, bp);
    box.width = size[0] +| bp;
    height = size[1];
    // An `<svg>` that draws foreignObjects: their boxes laid out once
    // all is placed.
    if (box.first != null and l.foreigns.last() != box) try l.foreigns.append(l.memory, box);
    // A flex item's, as its container sizes it: as high as its ratio
    // makes it at that width, where its style gives no height.
    if (cb.exact) {
        box.width = cb.width;
        box.margin[left] = 0;
        box.margin[right] = 0;
        // A height not given, or of a percentage of none.
        const unset = st.box.height.kind == .auto or (cb.height == null and isPercentage(st.box.height));
        if (cb.item and unset) {
            if (throughRatio(l, box, cb.width -| bp, false)) |h| {
                const bp_h = borderPadding(box, top, bottom);
                const least_h = specified(l, box, st.box.min_height, cb.height, bp_h, null, 0) orelse 0;
                const most_h = @max(least_h, specified(l, box, st.box.max_height, cb.height, bp_h, null, 0) orelse no_limit);
                height = clampSize(h, least_h, most_h);
            }
        }
    }
    if (cb.forced_height) |forced| height = forced;
    return height;
}

/// A block's content height laid out at `height: auto`, to be measured
/// (`layoutFresh`): apart, its copy of `cb` off its frame (r36).
fn heightAtAuto(l: *Layout, box: *Box, cb: Containing, basis: ?i32) Error!i32 {
    var measuring = cb;
    measuring.unsized = true;
    measuring.unsized_basis = basis;
    const waiting_mark = l.waiting.len;
    _ = try layoutBlock(l, box, measuring);
    l.waiting.len = waiting_mark;
    return box.height -| borderPadding(box, top, bottom);
}

pub fn layoutFresh(l: *Layout, box: *Box, cb: Containing) Error!Outcome {
    try l.stopped();
    l.fresh +%= 1;
    frame_mod.note(l, box);
    if (box.part == .wrapper) {
        // The boxes positioned in the table laid out once it is.
        const waiting_mark = l.waiting.len;
        const o = try table.layoutWrapper(l, box, cb);
        try table.layOutPartsWaiting(l, box, waiting_mark);
        try position.layOutWaiting(l, table.tableOf(box), waiting_mark, false);
        try position.layOutWaiting(l, box, waiting_mark, false);
        return o;
    }
    resolveEdges(l, box, cb.percent_basis orelse cb.width);
    const st = box.style;
    const anonymous = box.flags.anonymous;
    const replaced = box.flags.replaced;
    // A cell's height is its row's, its own `height` one of what makes
    // that (`table.zig`).
    const cell = box.part == .cell;
    var height: ?i32 = null;
    var forced_set: ?i32 = null;
    // Its height is one what it holds takes percentages of.
    var definite = true;
    // Its height is its ratio's, and grows with its content.
    var ratio_grows = false;
    // Its height held in by its content's where its least or greatest is
    // `min-content`, `max-content` or `fit-content`.
    var content_held = false;
    if (replaced) {
        height = try @call(.never_inline, sizeReplaced, .{ l, box, cb });
    } else {
        try resolveWidth(l, box, cb);
        // A frameset fills the viewport, at its margins' place, without
        // its borders and padding (`frameset.zig`, since 1.75).
        if (frameset_mod.isFrameset(box)) {
            box.border = .{ 0, 0, 0, 0 };
            box.padding = .{ 0, 0, 0, 0 };
            box.width = l.viewport_width;
            forced_set = l.viewport_height;
        }
        if (!anonymous and !cell and !cb.unsized) height = specified(l, box, st.box.height, cb.height, borderPadding(box, top, bottom), null, 0);
        if (!anonymous and !cell and !cb.unsized and st.box.height.kind == .stretch) height = stretchedHeight(box, cb);
        if (height == null and cb.measuring_cell and box.flags.scrolls and isPercentage(st.box.height)) height = 0;
        if (cb.forced_height) |forced| {
            height = forced;
            definite = !cb.forced_indefinite;
        }
        if (forced_set) |h| height = h;
        // An `auto` height its ratio makes of its width (CSS Sizing 4's
        // 5.1): definite, and as high as its content where its least
        // height is `auto`.
        if (height == null and !cell) {
            if (ratioOf(box)) |ra| {
                height = ra.heightOf(box.width -| borderPadding(box, left, right), borderPadding(box, left, right), borderPadding(box, top, bottom));
                ratio_grows = ratioHoldsContent(box, st.box.min_height);
            }
        }
        // `min-height` or `max-height` as its content makes it (`min-content`,
        // `max-content`, `fit-content`): a height it is given held in by the
        // one it takes at `auto`, laid out first to be measured. A flow
        // root's, whose floats stay in it.
        // Not a flow root's: held in by the height its content takes as
        // it is laid out, as Chrome 159 holds it (block-size-with-min-or-
        // max-content-2; since html.library 1.77). Not one its ratio
        // gives, which stays as it makes it (intrinsic-size-010).
        if (height != null and st.box.height.kind != .auto and cb.forced_height == null and !anonymous and !cell and !cb.unsized and !box.flags.flow_root and
            (needsSizes(st.box.min_height) or needsSizes(st.box.max_height))) content_held = true;
        if (height != null and cb.forced_height == null and !anonymous and !cell and !cb.unsized and box.flags.flow_root and
            (needsSizes(st.box.min_height) or needsSizes(st.box.max_height)))
        {
            const at_auto = try @call(.never_inline, heightAtAuto, .{ l, box, cb, if (definite) height else null });
            if (needsSizes(st.box.max_height)) height = @min(height.?, at_auto);
            if (needsSizes(st.box.min_height)) height = @max(height.?, at_auto);
        }
    }
    const bp_given = borderPadding(box, top, bottom);
    // A replaced box's size is held in already; a foreignObject's is its
    // own, its least and greatest of no effect (since 1.59).
    const unsized = anonymous or replaced or cell or cb.unsized or box.foreign != null or forced_set != null;
    // A box positioned absolutely has its least and greatest heights of
    // `stretch` held in where it is placed (`position.layOutIn`).
    // There a height given it is held in by them all
    // (`position.layOutIn`): its lengths too.
    const placed_out = box.out.absolutely();
    const held_out = placed_out and !replaced and cb.forced_height != null and (st.box.min_height.kind == .stretch or st.box.max_height.kind == .stretch);
    const least: i32 = if (unsized or held_out) 0 else if (st.box.min_height.kind == .stretch and !replaced) (if (placed_out) 0 else stretchedHeight(box, cb) orelse 0) else specified(l, box, st.box.min_height, cb.height, bp_given, null, 0) orelse 0;
    const most: ?i32 = if (unsized or held_out or st.box.max_height.kind == .none) null else if (st.box.max_height.kind == .stretch and !replaced) (if (placed_out) null else stretchedHeight(box, cb)) else specified(l, box, st.box.max_height, cb.height, bp_given, null, 0);
    // Its height held in by its least and greatest: what what it holds
    // takes percentages of, and a flex or grid container's size its items
    // are laid out in (as Chrome 159 has them, its used block size).
    const clamped: ?i32 = if (height) |h| clampSize(h, least, @max(least, most orelse no_limit)) else null;
    // The room a quirky root or body of an `auto` height fills.
    const fills: ?i32 = if (height == null and !replaced and fillsViewport(l, box)) cb.height else null;

    const flow_root = box.flags.flow_root;
    // A flow root's floats are its own, placed from its border box.
    var own_floats = float_mod.Context{};
    const outer_floats = l.bfc;
    if (flow_root) l.bfc = &own_floats;
    defer if (flow_root) {
        own_floats.deinit(l.memory);
        l.bfc = outer_floats;
    };
    const floats_mark = l.bfc.mark();
    const waiting_mark = l.waiting.len;
    const box_bfc_x: i32 = if (flow_root) 0 else cb.bfc_x +| box.margin[left];
    const box_bfc_y: i32 = if (flow_root) 0 else cb.bfc_y;
    // `-webkit-line-clamp` (since 1.56): a block it clamps counts the
    // lines of those in its flow as they are laid out; a block in that
    // flow counts its own on, one in a formatting context of its own
    // none (`WebkitClamp`).
    const clamp_outer = l.webkit_clamp;
    const clamp_most = if (replaced) null else webkitClampOf(box);
    const clamp_counts = clamp_most == null and (clamp_outer.left > 0 or clamp_outer.past) and inClampFlow(box);
    if (clamp_most) |_| unclamp(box);
    if (!clamp_counts) l.webkit_clamp = .{};
    defer if (!clamp_counts) {
        l.webkit_clamp = clamp_outer;
    };

    // A scroll container's bars: where it always has them, and where its
    // gutter is kept. In a vertical frame the bar along its lines is at
    // the physical bottom whichever way they run, its line-left side but
    // in `sideways-lr` (`frame.scrollBack`).
    const rtl = st.text.direction == .rtl;
    const bars_left = if (box.frame == .horizontal) rtl else box.frame == .lr_up;
    var bars = Bars{};
    const scrolls = box.flags.scrolls and !replaced;
    const overflow = box_mod.usedOverflow(st.box.overflow_x, st.box.overflow_y);
    const thickness = barThicknessOf(box, true);
    const thickness_h = barThicknessOf(box, false);
    if (scrolls) {
        const gutter = st.layout.scrollbar_gutter;
        if (overflow[1] == .scroll or (gutter.stable and box_mod.scrollsAlong(overflow[1]))) bars.v = thickness;
        if (gutter.stable and gutter.both_edges and box_mod.scrollsAlong(overflow[1])) bars.both = true;
        if (overflow[0] == .scroll) bars.h = thickness_h;
    }

    // `text-box-trim` (since 1.71): its first and last formatted lines'
    // ends trimmed, its own or passed on to it.
    const box_trim = if (l.text_box and !replaced) trimOf(box, cb) else Trim{};

    var out = Outcome{};
    var natural: i32 = 0;
    var tries: u32 = 0;
    while (true) : (tries +|= 1) {
        // The bars are laid out as more of its border: its border box is
        // as its style makes it, its content the less for them - but for
        // an `auto` height, which they add to.
        bars.put(box, bars_left);
        const content_width = box.contentWidth();
        const top_collapses = !flow_root and box.border[top] == 0 and box.padding[top] == 0;
        // Its least height too, as Blink collapses them: where that makes
        // it higher than its content, they are lost below (margin-collapse-
        // min-height-001; since html.library 1.77).
        const bottom_collapses = !flow_root and box.border[bottom] == 0 and box.padding[bottom] == 0 and height == null;
        out = Outcome{};
        out.top.addQuirky(box.margin[top], marginQuirky(l, box, false));
        var content: i32 = 0;
        // What its last line, or its last child, left at its end for
        // ruby annotations, and where its content ended then
        // (`Outcome.annotation_space`).
        var annotation_end: i32 = 0;
        var annotation_content: i32 = 0;
        // As high as what it holds is for its `align-content`, where
        // that is not its content's height: a multi-column container's
        // columns filled to the height given (`columns.Made.held`).
        var held: ?i32 = null;
        // A grid's tracks' reach, across and down.
        var tracks_reach: ?[2]i32 = null;
        var empty = true;
        var inner_bottom = Strut{};
        box.first_baseline = null;
        box.last_baseline = null;
        // Counted afresh where it is laid out again.
        box.clamp_mark = std.math.maxInt(u32);
        if (clamp_most) |n| {
            l.webkit_clamp = .{ .container = box, .left = n };
        } else if (clamp_counts) l.webkit_clamp = clamp_outer;
        const clamp_start = l.webkit_clamp;
        var inner = Containing{
            .width = content_width,
            .height = if (cell) (if (cb.cell_height) |h| @max(0, h -| bp_given -| bars.h) else null) else if (clamped != null and definite) @max(0, clamped.? -| bars.h) else if (cb.unsized_basis) |h| @max(0, h -| bars.h) else null,
            .rtl = rtl,
            .align_blocks = alignsWithin(box, cb.align_blocks),
            .justify_items = if (anonymous) css.Alignment{} else st.layout.justify_items,
            .bfc_x = box_bfc_x +| box.border[left] +| box.padding[left],
            .bfc_y = box_bfc_y +| box.border[top] +| box.padding[top],
            .strut = if (top_collapses) cb.strut else .{},
            .adjoining = if (top_collapses) cb.adjoining else null,
            .measuring_cell = cell and cb.cell_height == null and restrictedCell(box),
            // A spanner in its flow spans the multi-column container's
            // columns (`columns.zig`), but in a formatting context of
            // its own.
            .span_width = if (flow_root) null else cb.span_width,
            .span_x = cb.span_x,
        };
        // A height that says nothing passes on what its own height's
        // percentages are of: an anonymous block's, and in quirks mode
        // a block's whose height is `auto` (`passesPercentBasis`).
        if (inner.height == null and !cell and clamped == null and passesPercentBasis(l, box)) {
            inner.height = cb.height;
            inner.quirky_height = cb.height != null and (cb.quirky_height or !box.flags.anonymous);
        }
        // A quirky root and body fill the viewport: what they hold takes
        // percentages of that, less their margins (`fillsViewport`).
        if (fills) |room| {
            inner.height = @max(0, @max(bp_given, room -| box.margin[top] -| box.margin[bottom]) -| bp_given -| bars.h);
            inner.quirky_height = false;
        }
        // A fieldset's rendered legend laid out first, out of its
        // children while its content is: what it reaches below the
        // border pushes that down, in less room where its height is
        // given (`layOutLegend`, since 1.54).
        var legend: ?*Box = null;
        var legend_before: ?*Box = null;
        var pushed: i32 = 0;
        if (!replaced and !box.flags.skipped) {
            if (legendOf(box)) |lg| {
                // In its content box whole: the scroll bars are the
                // anonymous box's below it (since 1.55).
                const bar_left: i32 = if (bars_left or bars.both) bars.v else 0;
                const bar_right: i32 = if (!bars_left or bars.both) bars.v else 0;
                pushed = try layOutLegend(l, box, lg, inner, inner.width +| bar_left +| bar_right, bar_left);
                if (inner.height) |h| inner.height = @max(0, h -| pushed);
                legend_before = takeOut(box, lg);
                legend = lg;
            }
        }
        errdefer if (legend) |lg| putBack(box, lg, legend_before);
        // What a MathML box draws laid out with it again.
        if (box.math != .none) box.marks = &.{};
        if (replaced) {
            empty = false;
        } else if (forced_set) |h| {
            try frameset_mod.layOut(l, box, h);
            content = h;
            empty = false;
        } else if (box.flags.skipped) {
            // Its contents skipped: none of them laid out, its size its
            // containment's (CSS Contain 2's 4).
        } else if (math_layout.handles(box)) {
            // A MathML box (since 1.53): what it holds placed by what it
            // is, its baseline set.
            content = try math_layout.layout(l, box, inner);
            empty = false;
        } else if (box_mod.isFlexContainer(box)) {
            // Its items, in the height it is given or as high as they
            // make it, within its least and greatest heights; a ratio's
            // height that grows with them the least it may be - but the
            // length a column's lines are broken at.
            // A fieldset's the anonymous box below its legend, which is
            // no item (since 1.55): the less high by what that pushes.
            const lay = st.layout;
            const column_lines = lay.flex_wrap != .nowrap and !lay.webkit_box and (lay.flex_direction == .column or lay.flex_direction == .column_reverse);
            const grows = ratio_grows and !column_lines;
            const known: ?i32 = if (grows) null else if (clamped) |h| @max(0, h -| bars.h -| pushed) else null;
            const floor = if (grows) @max(least, height.?) else least;
            content = try flex.layout(l, box, inner, known, @max(0, floor -| bars.h -| pushed), if (most) |m| @max(0, m -| bars.h -| pushed) else null);
            empty = false;
        } else if (box_mod.isGridContainer(box)) {
            // Its items, in its rows sized in the height it is given or
            // as high as they make it, within its least and greatest
            // heights - a fieldset's below its legend.
            const known: ?i32 = if (ratio_grows) null else if (clamped) |h| @max(0, h -| bars.h -| pushed) else null;
            const floor = if (ratio_grows) @max(least, height.?) else least;
            const made = try grid.layout(l, box, inner, known, @max(0, floor -| bars.h -| pushed), if (most) |m| @max(0, m -| bars.h -| pushed) else null);
            content = made.height;
            tracks_reach = made.reach;
            empty = false;
        } else if (box.flags.multicol) {
            // Its content in columns (`columns.zig`): balanced, or as
            // high as it is given.
            // Its height within its least and greatest, as Chrome 158
            // fills the columns to it (since 1.61).
            const known: ?i32 = if (height != null and definite and !ratio_grows) @max(0, @max(least, if (most) |m| @min(height.?, m) else height.?) -| bars.h -| pushed) else null;
            // Its flow's first and last formatted lines trimmed as any
            // block's (`layoutFlow`); at its columns' breaks too
            // (`text_box.zig`).
            // In `inner` itself, set back after: no copy of it on this
            // frame (r36), nor below.
            inner.trim_start = box_trim.start;
            inner.trim_end = box_trim.end;
            const made = try columns.layout(l, box, inner, known, if (most) |m| @max(0, m -| bars.h -| pushed) else null);
            inner.trim_start = false;
            inner.trim_end = false;
            content = made.height;
            if (!made.empty) held = made.held;
            empty = made.empty;
        } else if (box.flags.lines) {
            // Its first line's ruby annotations in the room above it.
            inner.annotation_space = annotationSpace(l, box, cb, flow_root);
            inner.trim_start = box_trim.start;
            inner.trim_end = box_trim.end;
            const r = try line.layout(l, box, content_width, inner);
            inner.annotation_space = 0;
            inner.trim_start = false;
            inner.trim_end = false;
            if (r.nonempty) {
                empty = false;
                content = r.height;
                // Its last line's annotations reach into its bottom
                // padding, as Blink collapses them with it.
                if (r.end_space < 0) content -|= @min(box.padding[bottom], -r.end_space);
                annotation_end = r.end_space;
                annotation_content = r.height;
                box.first_baseline = r.first_baseline +| box.border[top] +| box.padding[top];
                box.last_baseline = r.last_baseline +| box.border[top] +| box.padding[top];
            }
        } else if (box.first != null) {
            inner.trim_start = box_trim.start;
            // Its last formatted line's end trimmed: the trim passed on
            // to its last child in the flow (`trimEndGuess`); where that
            // holds nothing, laid out again, the trim passed on to the
            // last that does, as Blink lays it out again
            // (`RelayoutForTextBoxTrimEnd`). Only where that is asked.
            // Not inlined: its two layouts' outcomes would grow this
            // frame past 4 KB.
            const r = try @call(.never_inline, childrenTrimmed, .{ l, box, inner, top_collapses, bottom_collapses, box_trim.end, floats_mark, waiting_mark, clamp_start });
            inner.trim_start = false;
            if (top_collapses) out.top.merge(r.top);
            empty = r.through;
            annotation_end = r.annotation_space;
            annotation_content = r.height;
            if (bottom_collapses) {
                inner_bottom = r.bottom;
                content = r.height;
            } else {
                // A quirky container passes over the quirky margins at
                // its end (since 1.74).
                content = r.height +| (if (quirkyContainer(l, box)) r.bottom.plainSum() else r.bottom.sum());
            }
        }
        // A list item that holds no line - nor a block with one - as high
        // as a line of its own with its marker outside it on it, as
        // Chrome 159 makes one (`line.emptyMarkerLine`, since 1.71).
        if (box.flags.list_item and !box.flags.skipped and !replaced and !box.flags.multicol and box.first_baseline == null) {
            if (try line.emptyMarkerLine(l, box)) |m| {
                content = @max(content, m[1]);
                box.first_baseline = m[0] +| box.border[top] +| box.padding[top];
                empty = false;
            }
        }
        // A flow root holds its floats - a multi-column container in its
        // columns.
        if (flow_root and !replaced and !box.flags.multicol) {
            if (own_floats.lowest()) |low| content = @max(content, low -| box.border[top] -| box.padding[top]);
        }
        // `line-clamp`: an auto height ends with the last line it keeps.
        if (!replaced and clamp_most == null and clampOf(box.style) != null) {
            if (clamp(l, box)) |end| content = end -| box.border[top] -| box.padding[top];
        }
        // `-webkit-line-clamp` as Chrome 158 has it: where it clamps at a
        // line of this block, or of a block in its flow, its content ends
        // there - its margins at its end none of what is in it (since
        // 1.56).
        if (clamp_most != null or clamp_counts) {
            if (webkitClamp(l, box, clamp_start, inner)) |end| {
                content = end;
                inner_bottom = .{};
            }
        }
        // What it holds, where a field's own height is put in its place.
        var flowed: ?i32 = null;
        // A field's own height: a text field of lines' rows, a list's
        // options (`fields.zig`).
        if (box.field != .none and !replaced) {
            if (try fieldHeight(l, box)) |h| {
                flowed = content;
                content = h;
            }
        } else if (box.pseudo == .none and !replaced and box.kind != .text) {
            if (try baseListHeight(l, box)) |h| {
                flowed = content;
                content = h;
            }
        }
        // A fieldset's content below its legend.
        if (pushed > 0) {
            moveContent(l, box, pushed, waiting_mark);
            content +|= pushed;
            if (held) |h| held = h +| pushed;
        }
        // Size containment: as high as `contain-intrinsic-height` makes
        // it, whatever it holds (CSS Contain 2's 3.3) - a grid as high as
        // its rows sized as if it had no items where it gives nothing.
        // What it holds still reaches as far as it does - a field's
        // content, not its own height (contain-size-select-elem-003).
        var flow_height = content;
        if (!replaced and box_mod.heightContained(box) and !(box_mod.isGridContainer(box) and st.containment.intrinsic_height.none)) {
            if (flowed) |f| flow_height = f +| pushed;
            content = (if (st.containment.intrinsic_height.none) try emptyField(l, box, true) else null) orelse box_mod.intrinsicOf(box, true);
        }
        natural = content +| bars.h;
        // A block in a multi-column container's flow that holds spanners:
        // the heights it is given are those of its pieces in the columns
        // alone, as Chrome 158 breaks it, higher by the spanners in its
        // flow (since 1.61).
        const spanned: i32 = if (inner.span_width != null and !box.flags.multicol and (height != null or least > 0 or most != null)) columns.spannedIn(box, height orelse if (least > 0) least else most.?) else 0;
        var used = if (height) |h| h +| spanned else content +| bars.h;
        if (ratio_grows) used = @max(used, content +| bars.h);
        if (content_held) {
            if (needsSizes(st.box.max_height)) used = @min(used, content +| bars.h);
            if (needsSizes(st.box.min_height)) used = @max(used, content +| bars.h);
        }
        if (most) |m| used = @min(used, m +| spanned);
        used = @max(used, least +| if (least > 0) spanned else 0);
        // Nor where a max-height makes it lower: Chrome 159 keeps the
        // last child's margin in then (it fails margin-collapse-038; a
        // box of max-height 20 holding one 30 high with a margin of 10
        // below is 20 high, the margin not past it).
        if (bottom_collapses and used != content +| bars.h) inner_bottom = .{};
        // A fieldset as high as its legend pushes its content at least,
        // whatever height it is given (as Chrome 158 has it) - but where
        // its size is contained.
        if (!box_mod.heightContained(box)) used = @max(used, pushed +| bars.h);
        // A quirky root or body as high as the room it is in, less its
        // margins as they collapse (Blink's `body_margin_block_sum`).
        if (fills) |room| {
            var bottom_strut = Strut{};
            bottom_strut.add(box.margin[bottom]);
            if (bottom_collapses and !empty) bottom_strut.merge(inner_bottom);
            used = @max(used, room -| out.top.sum() -| bottom_strut.sum() -| bp_given);
        }
        box.height = used +| bp_given;
        // The room it leaves the next block's ruby annotations at its end,
        // as Blink finds it: from its content's end - counted from its
        // top padding's bottom where Blink counts it from its top, as
        // Chrome 159 has it - less what its last line or child left, to
        // its bottom border (`BlockEndAnnotationSpace`, since 1.63).
        if (l.annotations and !flow_root and !clampsOwn(box) and box.border[bottom] == 0 and annotation_end > 0) {
            const before = box.border[top] +| box.padding[top];
            const end = box.height -| bars.h;
            out.annotation_space = @max(0, end -| (before +| before +| annotation_content -| annotation_end));
        }
        // Its content down its block axis as its `align-content` puts it
        // (since 1.54, `contentOffset`): in the room its content box
        // leaves it, what it holds moved as a whole.
        var moved: i32 = 0;
        if (alignsContent(box)) {
            moved = contentOffset(st, used -| bars.h -| (held orelse flow_height));
            if (moved != 0) moveContent(l, box, moved, waiting_mark);
        }
        if (legend) |lg| putBack(box, lg, legend_before);
        legend = null;
        // Its content in the middle of a field higher than it, as the
        // browsers have a line of text, a select and a button (`safe
        // center`).
        // A line of text's text stands in the middle even where it is
        // higher than the field, as Blink has it.
        if (centresContent(box)) {
            const free = used -| content -| bars.h;
            if (free > 0 or (free < 0 and box.field == .text)) shiftContent(box, @divTrunc(free, 2));
        }
        if (box.flags.list_item and !box.flags.skipped) try line.placeMarker(l, box);
        if (box.flags.multicol) columns.showFirstBaseline(box);

        // Its margins meet where it holds nothing, has no border nor
        // padding below and no least height, its height `auto` or 0 -
        // CSS 2's 8.3.1, as Blink has a block of `height: 0` collapse
        // through (since 1.73).
        const zero_height = bottom_collapses or (!flow_root and box.border[bottom] == 0 and box.padding[bottom] == 0 and least == 0 and height != null and height.? == 0);
        const self_collapses = empty and top_collapses and zero_height and used == 0 and !replaced;
        // Its bottom margin quirky where it is so, or where its margins
        // meet and its top one is (Blink's self-collapsing child).
        out.bottom.addQuirky(box.margin[bottom], marginQuirky(l, box, true) or (self_collapses and marginQuirky(l, box, false)));
        if (bottom_collapses and !empty) out.bottom.merge(inner_bottom);
        if (self_collapses) {
            out.through = true;
            out.bottom.merge(inner_bottom);
        } else if (empty and !top_collapses and bottom_collapses) {
            out.bottom.merge(inner_bottom);
        }
        // The boxes positioned in it, now that it is laid out.
        try position.layOutWaiting(l, box, waiting_mark, box.flags.lines);
        if (!scrolls) {
            bars.take(box, bars_left);
            break;
        }
        // What it holds reaches past its scrollport: bars where it may
        // have them, and laid out again with them.
        // A grid's in-flow content its tracks where alignment put them
        // and its items, not as high as its rows add up to - those
        // moved up past its content box reach nowhere one scrolls to
        // (since 1.75).
        var reach = overflowIn(l, box, if (tracks_reach != null) 0 else if (moved != 0) (held orelse flow_height) +| moved else flow_height);
        // A grid's tracks with its end paddings.
        if (tracks_reach) |r| {
            if (!rtl) reach[0] = @max(reach[0], box.padding[left] +| r[0] +| box.padding[right]);
            reach[1] = @max(reach[1], box.padding[top] +| r[1] +| box.padding[bottom]);
        }
        const port = box.width -| box.border[left] -| box.border[right];
        var port_h = box.height -| box.border[top] -| box.border[bottom];
        // A fieldset's content scrolled in the anonymous box below its
        // legend, as Chrome 158 has it (`Box.scrollport`, since 1.55):
        // what it holds reaches from that box's top.
        if (pushed > 0) {
            port_h -|= pushed;
            reach[1] -|= pushed;
        }
        // Its lines starting at its right: what it holds reaches as far
        // as it goes left past its scrollport, its left padding with
        // it, and past its right, where it starts, nowhere one may
        // scroll to, as Chrome has it (since 1.49). A vertical frame's
        // `frame.scrollBack` turns it. A flex box's content starts
        // where its axes do, at its right or its bottom: so from there
        // (`flex.scrollFlips`, since 1.55). A `vertical-rl` or a
        // `vertical-lr` box's lines running up, right to left, start at
        // its bottom - its turned frame's right -: so from there too, a
        // flex box's where its axes do along its lines, as Chrome 159
        // has it (since 1.77).
        const turned = box.frame == .rl or box.frame == .lr;
        const flex_flips: [2]bool = if (box_mod.isFlexContainer(box)) flex.scrollFlips(box) else .{ rtl, false };
        const flips: [2]bool = if (turned) .{ flex_flips[0], false } else if (box.frame != .horizontal) .{ false, false } else flex_flips;
        var lead_by: i32 = 0;
        if (flips[0]) {
            const edge = box.border[left] +| box.padding[left];
            lead_by = @max(0, edge -| leftmostInside(box, 0, edge));
            reach[0] = port +| lead_by;
        }
        var lead_down: i32 = 0;
        if (flips[1]) {
            // A fieldset's content from the top of the anonymous box
            // below its legend, the legend not in it (since 1.55).
            const lg = legendOf(box);
            const before = if (lg) |g| takeOut(box, g) else null;
            defer if (lg) |g| putBack(box, g, before);
            const edge = box.border[top] +| pushed +| box.padding[top];
            lead_down = @max(0, edge -| flex.topmostInside(box, 0, edge));
            reach[1] = port_h +| lead_down;
        }
        // Taken out as they were put in, before more are added.
        bars.take(box, bars_left);
        var again = false;
        if (overflow[1] == .auto and bars.v == 0 and reach[1] > port_h and thickness > 0) {
            bars.v = thickness;
            again = true;
        }
        if (overflow[0] == .auto and bars.h == 0 and reach[0] > port and thickness_h > 0) {
            bars.h = thickness_h;
            again = true;
        }
        if (!again or tries >= 2) {
            try keepScroll(l, box, bars, .{ @max(reach[0], port), @max(reach[1], port_h) }, overflow, rtl);
            // What it holds moved right as far as it reaches left, and
            // scrolled that far: its start seen, the rest to be
            // scrolled back to, as `frame.scrollBack` has a
            // `vertical-rl` one.
            if (lead_by > 0) {
                frame_mod.moveContent(box, box, lead_by);
                box.scroll.?.x = lead_by;
                box.scroll.?.lead = lead_by;
            }
            if (lead_down > 0) {
                const lg = legendOf(box);
                const before = if (lg) |g| takeOut(box, g) else null;
                flex.moveDown(box, lead_down);
                if (lg) |g| putBack(box, g, before);
                box.scroll.?.y = lead_down;
                box.scroll.?.lead_down = lead_down;
            }
            break;
        }
        l.bfc.reset(floats_mark);
        l.waiting.len = waiting_mark;
    }

    // Layout containment keeps its baselines in: it has none to be
    // aligned by (CSS Contain 2's 3.2).
    if (!replaced and box_mod.containOf(box) & css.CSSCN_LAYOUT != 0) {
        box.first_baseline = null;
        box.last_baseline = null;
    }
    if (flow_root) {
        // Nothing inside collapses with its own margins.
        out.top = .{};
        out.top.addQuirky(box.margin[top], marginQuirky(l, box, false));
        out.bottom = .{};
        out.bottom.addQuirky(box.margin[bottom], marginQuirky(l, box, true));
        out.through = false;
    }
    l.natural = natural;
    return out;
}

/// The room above a block's first line that its ruby annotations may
/// reach into, as Blink gives it (`ComputeInitialBlockStartAnnotationSpace`,
/// since 1.63): its top padding - and on a page that holds an annotation
/// (`Layout.annotations`), for a block in its parent's formatting context
/// with no top border, the margins collapsed above it (`cb.strut`, its own
/// with them) and what the block before it left at its end
/// (`Containing.annotation_space`) with it, where those make more.
fn annotationSpace(l: *const Layout, box: *const Box, cb: Containing, flow_root: bool) i32 {
    const padding = box.padding[top];
    if (!l.annotations or flow_root or clampsOwn(box) or box.border[top] != 0) return padding;
    return @max(padding, cb.strut.sum() +| padding +| cb.annotation_space);
}

/// A block its `line-clamp` clamps: its lines laid out as in a formatting
/// context of their own beside what is around it, as the tests of Blink's
/// clamp have them (`line-clamp-026`): no annotation of theirs in the
/// room around it.
fn clampsOwn(box: *const Box) bool {
    return !box.flags.anonymous and clampOf(box.style) != null;
}

/// How far the ruby annotations of line `ln` of `ls` reach past its line
/// box at its end: all they reach past it where they are all under its
/// text (`Line.annotation_room`), else none counted. For a clamped block,
/// whose content ends with the line (`clamp`).
fn underReach(ls: *const box_mod.Lines, ln: box_mod.Line) i32 {
    var under = false;
    for (ls.fragments[ln.first..][0..ln.count]) |f| {
        if (f.kind != .atomic) continue;
        const b = ls.items[f.item].box;
        if (!b.flags.ruby_annotation) continue;
        if (!ruby.isUnder(b, false)) return 0;
        under = true;
    }
    return if (under) ln.annotation_room else 0;
}

/// Whether the boxes from `root` down hold a ruby annotation
/// (`Layout.annotations`).
fn holdsAnnotation(root: *const Box) bool {
    var at: ?*const Box = root;
    while (at) |b| {
        if (b.flags.ruby_annotation) return true;
        if (b.first) |kid| {
            at = kid;
            continue;
        }
        var up: ?*const Box = b;
        at = null;
        while (up) |u| : (up = u.parent) {
            if (u == root) break;
            if (u.next) |n| {
                at = n;
                break;
            }
        }
    }
    return false;
}

/// How many lines `line-clamp` keeps of a block and the blocks in its
/// flow (CSS Overflow 4's 4.1): `max-lines` where `continue` clamps -
/// `line-clamp`'s `collapse` or `-webkit-legacy` -, or
/// `-webkit-line-clamp` on a block of `display: -webkit-box`; null for
/// no clamp.
pub fn clampOf(st: *const css.Style) ?u32 {
    const lay = st.layout;
    // A block container's: not a flex or grid container's - a
    // `-webkit-box` not vertical is one -, nor a table's.
    const inside = st.box.display.inside;
    if (inside != .flow and inside != .flow_root) return null;
    const legacy_box = lay.webkit_box and lay.webkit_box_orient_vertical;
    if (lay.webkit_line_clamp > 0) {
        // `-webkit-line-clamp` - written after `line-clamp`, as the
        // browsers take it - clamps a vertical `-webkit-box` only.
        return if (legacy_box) lay.webkit_line_clamp else null;
    }
    if (lay.max_lines == 0) return null;
    return switch (lay.@"continue") {
        .collapse => lay.max_lines,
        .webkit_legacy => if (legacy_box) lay.max_lines else null,
        else => null,
    };
}

/// What ends the last line a clamp keeps: `block-ellipsis` - an
/// ellipsis for `-webkit-line-clamp` -; null for nothing.
fn ellipsisOf(container: *const css.Style, block: *const css.Style) ?[]const u8 {
    if (container.layout.webkit_line_clamp > 0 and container.layout.max_lines == 0) return ellipsis;
    const e = block.layout.block_ellipsis;
    return switch (e.kind) {
        .no_ellipsis => null,
        .ellipsis => ellipsis,
        .string => if (e.string) |s| std.mem.span(s) else null,
    };
}

/// U+2026, an ellipsis.
pub const ellipsis = "\u{2026}";

/// `box`'s lines and those of the blocks in its flow clamped as its
/// `line-clamp` says: what is after the last line it keeps neither
/// drawn nor found, an ellipsis at that line's end. How far down `box`'s
/// border box that line ends; null where there is nothing after it,
/// and nothing is clamped.
fn clamp(l: *Layout, box: *Box) ?i32 {
    // An anonymous block has its parent's style, but not its
    // `line-clamp`: that is not inherited.
    if (box.flags.anonymous) return null;
    const n = clampOf(box.style) orelse return null;
    unclamp(box);
    // A `fieldset`'s content is in its anonymous content box, a
    // formatting context of its own (HTML's rendering, 15.3.13), which
    // clamping passes by as it does every other.
    if (box.node) |node| {
        if (tree.tagIn(node) == .fieldset) return null;
    }
    // A text field of lines' lines are its value's, which no clamp cuts
    // (a button's and a list's are cut as any block's).
    if (box.field == .textarea) return null;
    var c = Clamper{ .container = box, .left = n };
    c.walk(box, 0);
    var at = c.last orelse return null;
    if (!c.more) {
        unclamp(box);
        // Nothing cut, but its floats still end where its content does.
        box.flags.clamps = true;
        return null;
    }
    at.block.clamp_lines = at.lines;
    at.block.clamp_ellipsis = ellipsisOf(box.style, at.block.style);
    // The last line it keeps its last formatted one, for `text-box-trim`.
    const kept = &at.block.lines.?.lines[at.lines - 1];
    const was = kept.height;
    trimClampLine(l, box, at.block, kept);
    at.bottom = at.bottom -| was +| kept.height;
    box.flags.clamps = true;
    // Its last baseline the last line's it keeps, as Blink has a clamped
    // block's (since 1.56).
    box.last_baseline = at.baseline;
    // What that line's annotations reach past its end in its bottom
    // padding, as where the content ends with it (since 1.63).
    if (at.block == box and at.lines > 0) {
        const ls = box.lines.?;
        return at.bottom -| @min(box.padding[bottom], underReach(ls, ls.lines[at.lines - 1]));
    }
    return at.bottom;
}

/// What a clamp left from a layout before: all shown again.
fn unclamp(box: *Box) void {
    box.clamp_lines = std.math.maxInt(u32);
    box.clamp_mark = std.math.maxInt(u32);
    box.flags.clamps = false;
    box.clamp_ellipsis = null;
    var child = box.first;
    while (child) |c| : (child = c.next) {
        c.flags.clamped = false;
        unclamp(c);
    }
}

/// The lines of a block and of the blocks in its flow counted to the
/// last one a clamp keeps; what comes after it marked.
const Clamper = struct {
    container: *Box,
    left: u32,
    /// The block of the last line kept, how many of its lines are, and
    /// where the last ends and its baseline is, down the container's
    /// border box.
    last: ?struct { block: *Box, lines: u32, bottom: i32, baseline: i32 } = null,
    /// Lines come after it: there is something to clamp.
    more: bool = false,

    fn walk(c: *Clamper, box: *Box, y: i32) void {
        if (box.lines) |ls| {
            // A line of nothing but empty inline boxes is none (CSS 2's
            // 9.4.2): it is not counted, nor shown after the last kept.
            for (ls.lines, 0..) |ln, index| {
                if (ln.height == 0) continue;
                if (c.last != null) {
                    c.more = true;
                    return;
                }
                c.left -|= 1;
                if (c.left > 0) continue;
                const in = y +| box.border[top] +| box.padding[top] +| ln.top;
                c.last = .{ .block = box, .lines = @intCast(index +| 1), .bottom = in +| ln.height, .baseline = in +| ln.baseline };
            }
            return;
        }
        var child = box.first;
        while (child) |b| : (child = b.next) {
            if (b.kind != .block) continue;
            if (c.last != null) {
                // After the last line kept: not shown.
                b.flags.clamped = true;
                if (!c.more and hasLines(b)) c.more = true;
                continue;
            }
            // Only the lines of the blocks in its flow count.
            if (b.out != .none or b.flags.flow_root or b.part != .none) continue;
            c.walk(b, y +| b.y);
        }
    }
};

/// The top margins of the first children in a block's flow that
/// collapse through its top, and theirs, added to `s`, as far as their
/// styles tell before they are laid out: Chrome 159 clears none whose
/// border box would be below the floats with them - a child's top margin
/// of 150 past a float 50 high (clear-on-parent-with-margins-no-clearance;
/// since html.library 1.76) - nor one inside that clears other floats,
/// its place the same (no-clearance-due-to-large-margin-after-left-right).
/// Only lengths; none past a top border or padding, nor a formatting
/// context's own.
fn topMarginsWithin(box: *const Box, s: *Strut) void {
    var b = box;
    var depth: u32 = 0;
    while (depth < 32) : (depth += 1) {
        if (b.flags.flow_root or b.flags.replaced or b.kind != .block or b.part != .none or b.field != .none) return;
        const e = b.style.edges;
        if (e.border_style[top] != .none and e.border_style[top] != .hidden and e.border_width[top] > 0) return;
        if (e.padding[top].kind != .length or e.padding[top].px != 0) return;
        var first = b.first;
        while (first) |f| : (first = f.next) {
            if (f.out == .none) break;
        }
        const c = first orelse return;
        if (c.kind != .block or c.flags.anonymous) return;
        const m = c.style.edges.margin[top];
        if (m.kind != .length_percentage or m.value.kind != .length) return;
        s.add(seam.fromPx(m.value.px));
        b = c;
    }
}

/// Whether a box has a line, or a block in it has.
fn hasLines(box: *const Box) bool {
    if (box.lines) |ls| {
        for (ls.lines) |ln| {
            if (ln.height > 0) return true;
        }
        return false;
    }
    var child = box.first;
    while (child) |c| : (child = c.next) {
        if (c.kind == .block and hasLines(c)) return true;
    }
    return false;
}

/// `-webkit-line-clamp` as Chrome 158 clamps, Blink's legacy line clamp
/// (since 1.56): the lines of the blocks in the flow of the block it
/// clamps counted as they are laid out, in order. The block holding the
/// line it clamps at ends there - an `auto` height as high as that
/// line's bottom, with its end padding and border -, and so does each
/// block it is in, up to the one clamping, which is as high as that
/// makes it; what is in them has no margin at their end. That line ends
/// with an ellipsis where anything in the flow comes after it, else
/// nothing is clamped. What comes after is laid out as it follows - in
/// that block, below the block that ends there - and is drawn, found and
/// scrolled to as anything is, past the clamping block's end but where
/// that cuts what it holds off (`line-clamp`, `clamp`, hides it); a
/// block in the flow laid out after that line ends with the first line
/// or block in its flow, as Blink has every block past the clamp.
pub const WebkitClamp = struct {
    /// The block clamping; null where none counts lines.
    container: ?*Box = null,
    /// Lines left to count, the one it clamps at with them: 0 once that
    /// is met.
    left: u32 = 0,
    /// The block whose line it clamps at, once met: null where nothing
    /// in the flow comes after that line.
    at: ?*Box = null,
    /// Past that line: what is laid out now comes after it.
    past: bool = false,
};

/// How many lines `-webkit-line-clamp` keeps of a block it clamps as
/// Chrome 158 does (`WebkitClamp`); null for none: not on a vertical
/// `-webkit-box`, nor where `clamp` passes by one - an anonymous block,
/// a fieldset, a text field of lines -, nor on a block of columns,
/// which `clamp` clamps.
fn webkitClampOf(box: *const Box) ?u32 {
    if (box.flags.anonymous or box.flags.multicol or box.field == .textarea) return null;
    if (box.style.layout.webkit_line_clamp == 0) return null;
    const n = clampOf(box.style) orelse return null;
    if (box.node) |node| {
        if (tree.tagIn(node) == .fieldset) return null;
    }
    return n;
}

/// Whether a block is in the flow of the block it is in, its lines
/// counted with those (as `Clamper` walks them): not out of the flow,
/// nor a formatting context of its own, nor a table's part.
fn inClampFlow(box: *const Box) bool {
    return box.kind == .block and box.out == .none and !box.flags.flow_root and box.part == .none;
}

/// A block's part in a `-webkit-line-clamp` (`WebkitClamp`), all in it
/// laid out (`start` the count as it began): its lines counted, and
/// where the clamp is met on one, the ellipsis put there and its last
/// baseline that line's; or, met in a block in its flow, its last
/// baseline that of its child holding that. Where its content then
/// ends, down its content box - for one past the clamp, after the first
/// line or block in its flow -; null where it is not clamped in it.
fn webkitClamp(l: *Layout, box: *Box, start: WebkitClamp, inner: Containing) ?i32 {
    const c = &l.webkit_clamp;
    const container = c.container orelse return null;
    const inset = box.border[top] +| box.padding[top];
    if (start.past) {
        if (box.lines) |ls| {
            for (ls.lines) |ln| {
                if (ln.height > 0) return ln.top +| ln.height;
            }
            return null;
        }
        var child = box.first;
        while (child) |ch| : (child = ch.next) {
            if (ch.out == .none) return flowTop(l, ch, inner) +| ch.height -| inset;
        }
        return null;
    }
    if (start.left == 0) return null;
    if (box.lines) |ls| {
        // A line of nothing but empty inline boxes is none, as `clamp`
        // counts them.
        for (ls.lines, 0..) |ln, index| {
            if (ln.height == 0) continue;
            c.left -|= 1;
            if (c.left > 0) continue;
            if (!flowsOn(box, ls, index, container)) return null;
            c.at = box;
            c.past = true;
            box.clamp_mark = @intCast(index +| 1);
            box.clamp_ellipsis = ellipsisOf(container.style, box.style);
            box.last_baseline = inset +| ln.top +| ln.baseline;
            trimClampLine(l, container, box, &ls.lines[index]);
            return ln.top +| ls.lines[index].height;
        }
        return null;
    }
    const at = c.at orelse return null;
    var child = at;
    while (child.parent) |p| : (child = p) {
        if (p == box) break;
    } else return null;
    const y = flowTop(l, child, inner);
    if (child.last_baseline) |b| box.last_baseline = y +| b;
    return y +| child.height -| inset;
}

/// The line a `-webkit-line-clamp` clamps at, `ln` of `box`'s lines,
/// trimmed at its end to its root inline box's `text-box-edge` where the
/// block clamping trims its end (`text-box-trim`, since 1.71): the last
/// line before the clamp is its last formatted line, as Chrome 159 has
/// it - but not through a border or padding at the end of a block
/// between, as the trim is not passed on through one (`trimOf`). Across
/// lines only.
fn trimClampLine(l: *Layout, container: *const Box, box: *const Box, ln: *box_mod.Line) void {
    if (!l.text_box or box.frame.vertical()) return;
    const own = container.style.layout.text_box_trim;
    if (own != .trim_end and own != .trim_both) return;
    var between: ?*const Box = box;
    while (between) |b| : (between = b.parent) {
        if (b == container) break;
        if (b.border[bottom] != 0 or b.padding[bottom] != 0) return;
    }
    const face = l.face(box.style.font) catch return;
    const m = &face.metrics;
    const edges = line.edgesOf(box.style.text.text_box_edge, m, m.ascent, m.descent, false);
    ln.height = ln.baseline +| edges[1];
}

/// Where a block laid out in its parent's flow (`inner` the parent's
/// content box) was put down its parent's border box by
/// `layoutChildren`, before it was moved where it is positioned
/// relatively - or the inline boxes it was put out of are.
fn flowTop(l: *Layout, c: *const Box, inner: Containing) i32 {
    var y = c.y;
    if (c.flags.positioned and c.style.layout.position == .relative) y -|= position.relative(l, c, inner.width, inner.insetHeight(), inner.rtl)[1];
    var split = c.split_from;
    while (split) |ib| : (split = ib.parent) {
        if (ib.kind != .@"inline") break;
        if (!ib.flags.positioned or ib.style.layout.position != .relative) continue;
        y -|= position.relative(l, ib, inner.width, inner.insetHeight(), inner.rtl)[1];
    }
    return y;
}

/// Whether anything in the flow comes after line `index` of a block's
/// lines, up to the end of the block clamping (`container`): a line with
/// something on it, or a box in the flow after the block or after one
/// it is in - an empty one too, as Chrome 158 has it -, not a float nor
/// one positioned absolutely.
fn flowsOn(box: *const Box, ls: *const box_mod.Lines, index: usize, container: *const Box) bool {
    for (ls.lines[index +| 1..]) |ln| {
        if (ln.height > 0) return true;
    }
    var b = box;
    while (b != container) {
        var after = b.next;
        while (after) |s| : (after = s.next) {
            if (s.out == .none) return true;
        }
        b = b.parent orelse return false;
    }
    return false;
}

/// The scroll bars a scroll container shows, or keeps the room of: the
/// vertical one's thickness, at its end side - at both where its gutter
/// is kept at both edges -, the horizontal one's at its bottom.
const Bars = struct {
    v: i32 = 0,
    h: i32 = 0,
    both: bool = false,

    /// Laid out as if the bars were more of its border, between it and
    /// the padding.
    fn put(b: Bars, box: *Box, rtl: bool) void {
        box.border[if (rtl) left else right] +|= b.v;
        if (b.both) box.border[if (rtl) right else left] +|= b.v;
        box.border[bottom] +|= b.h;
    }

    fn take(b: Bars, box: *Box, rtl: bool) void {
        box.border[if (rtl) left else right] -|= b.v;
        if (b.both) box.border[if (rtl) right else left] -|= b.v;
        box.border[bottom] -|= b.h;
    }
};

/// How thick a scroll bar is (`scrollbar-width`), as Chrome draws its
/// own (Fluent's): 15 pixels, 10 thin - two thirds, rounded (since
/// 1.49; 11 before).
pub fn barThickness(st: *const css.Style) i32 {
    return switch (st.layout.scrollbar_width) {
        .auto => 15 *| seam.unit,
        .thin => 10 *| seam.unit,
        .none => 0,
    };
}

/// How thick a box's vertical bar (`vertical`) or horizontal one is:
/// as its bars' parts' styles have it where it has them (its
/// `::-webkit-scrollbar`'s width, its height; `custom_bars.thickness`,
/// since 1.79), else as `barThickness`.
pub fn barThicknessOf(box: *const Box, vertical: bool) i32 {
    if (box.custom_bars) |c| return custom_bars.thickness(c, vertical);
    return barThickness(box.style);
}

/// A scroll container's state, from what its content reaches (`reach`)
/// and its bars: where it was scrolled to is the page's to give back
/// (`Page.restoreScrolls`) - not where a layout before this one, one
/// that measured it, left it; at its scroll origin until then, as
/// Chrome 158 has one never scrolled (since 1.55).
fn keepScroll(l: *Layout, box: *Box, bars: Bars, reach: [2]i32, overflow: [2]css.Overflow, rtl: bool) Error!void {
    const s = box.scroll orelse blk: {
        const made = l.pool.create(box_mod.Scroll) orelse return error.OutOfMemory;
        made.* = .{};
        box.scroll = made;
        break :blk made;
    };
    s.width = reach[0];
    s.height = reach[1];
    s.bar_v = bars.v;
    s.bar_h = bars.h;
    s.bar_left = rtl;
    s.along_x = box_mod.scrollsAlong(overflow[0]);
    s.along_y = box_mod.scrollsAlong(overflow[1]);
    s.x = 0;
    s.y = 0;
    s.lead = 0;
    s.lead_down = 0;
}

/// How far what a box holds reaches from the top left of its
/// scrollport - its padding box, less its bars, which are in its border
/// as it is laid out: its scrollable overflow (CSS Overflow 3's 2.2),
/// the border boxes of what is in it and its lines' content, and its
/// content in the flow - `flow` high, its margins in - with its end
/// padding.
pub fn overflowOf(box: *const Box, flow: i32) [2]i32 {
    return overflowIn(null, box, flow);
}

/// `overflowOf` with a layout, which a transformed box's transform is
/// resolved in: what it holds where its transform puts it, the box
/// around that (CSS Overflow 3's 2.2, as Chrome 159 counts it -
/// css-overflow's scrollable-overflow-transform-*; since html.library
/// 1.76). Without one, as it is laid out.
pub fn overflowIn(l: ?*Layout, box: *const Box, flow: i32) [2]i32 {
    var reach = [2]i32{ 0, 0 };
    reachOf(.{ .scroller = box, .l = l }, box, 0, 0, &reach, true);
    const down = box.padding[top] +| flow +| box.padding[bottom];
    return .{ reach[0] -| box.border[left] +| box.padding[right], @max(reach[1] -| box.border[top], down) };
}

/// The box whose scrollable overflow is counted (`reachOf`), and the
/// layout transforms are resolved in, if any.
const Reach = struct { scroller: *const Box, l: ?*Layout };

/// The right and bottom edges of what `box` holds, its border box at
/// (`x`, `y`), into `reach`: not past a box that cuts off what it holds.
/// A box transformed: its border box and what it holds, where its
/// transform puts them (`overflowIn`).
fn reachOf(scroller: Reach, box: *const Box, x: i32, y: i32, reach: *[2]i32, own: bool) void {
    if (!own) if (scroller.l) |l| {
        const p = @import("paint.zig").Placer{ .layout = l, .viewport_width = l.viewport_width, .viewport_height = l.viewport_height };
        if (p.transformOf(box)) |m| {
            var inner = [2]i32{ x, y };
            reachUntransformed(scroller, box, x, y, &inner, false);
            const b = @import("fx.zig").transformedBounds(m, 0, 0, toPx(inner[0] -| x), toPx(inner[1] -| y));
            // None where it lies wholly before the scroll origin, out of
            // reach (scrollable-overflow-transform-009).
            if (std.math.isFinite(b[0] + b[2]) and std.math.isFinite(b[1] + b[3])) {
                const ends = [2]i32{ x +| seam.fromPx(b[0] + b[2]), y +| seam.fromPx(b[1] + b[3]) };
                if (ends[0] <= scroller.scroller.border[left] or ends[1] <= scroller.scroller.border[top]) return;
                reach[0] = @max(reach[0], x +| seam.fromPx(b[0] + b[2]));
                reach[1] = @max(reach[1], y +| seam.fromPx(b[1] + b[3]));
            }
            return;
        }
    };
    reachUntransformed(scroller, box, x, y, reach, own);
}

fn reachUntransformed(scroller: Reach, box: *const Box, x: i32, y: i32, reach: *[2]i32, own: bool) void {
    if (!own) {
        reach[0] = @max(reach[0], x +| box.width);
        reach[1] = @max(reach[1], y +| box.height);
        // What layout containment holds is ink overflow, no one's to
        // scroll to (CSS Contain 2's 3.2).
        if (box_mod.containOf(box) & css.CSSCN_LAYOUT != 0) return;
        if (box.flags.clips) {
            // What a box cuts off and scrolls not - `overflow: clip`,
            // paint containment - reaches as far as its overflow clip
            // edge, `overflow-clip-margin` past its padding box (as
            // Blink has it).
            if (box.flags.scrolls) return;
            var inner = reach.*;
            reachOf(scroller, box, x, y, &inner, true);
            const a = @import("paint.zig").clipArea(box, x, y);
            const painted = box_mod.containOf(box) & css.CSSCN_PAINT != 0;
            const st = box.style.box;
            reach[0] = @max(reach[0], if (painted or st.overflow_x == .clip) @min(inner[0], a.x +| a.width) else inner[0]);
            reach[1] = @max(reach[1], if (painted or st.overflow_y == .clip) @min(inner[1], a.y +| a.height) else inner[1]);
            return;
        }
    }
    if (box.multicol) |m| {
        // A multi-column container's content as far as its pieces are
        // shown: as far across as its last column's, as far down as the
        // lowest.
        var inner = [2]i32{ x, y };
        reachInside(scroller, box, x, y, &inner);
        for (m.pieces) |p| {
            // Its flow across the page: its pieces' bands across it
            // (since 1.38).
            if (m.across) {
                reach[0] = @max(reach[0], x +| p.bottom +| p.dx);
                reach[1] = @max(reach[1], inner[1] +| p.dy);
                continue;
            }
            reach[0] = @max(reach[0], inner[0] +| p.dx);
            reach[1] = @max(reach[1], y +| p.bottom +| p.dy);
            // A column's box, as wide as its columns are, however little
            // of it its content fills: Chrome 159 counts the column boxes
            // (column-scroll-marker-007; since 1.77). Its piece is half
            // the gap wider each side.
            if (p.height > 0) {
                const half = box.border[left] +| box.padding[left] +| p.dx -| p.left;
                reach[0] = @max(reach[0], x +| p.left +| p.width -| half);
            }
        }
        return;
    }
    reachInside(scroller, box, x, y, reach);
}

/// How much of an inline box's part `f` on a line is white space that
/// hangs: none of it reaches, as in Chrome (since 1.78).
fn hungIn(on: []const box_mod.Fragment, f: box_mod.Fragment) i32 {
    if (f.kind == .text) return 0;
    var hung: i32 = 0;
    for (on) |h| {
        if (h.hangs and h.x >= f.x and h.x +| h.width <= f.x +| f.width) hung +|= h.width;
    }
    return hung;
}

/// The right and bottom edges of a box's lines and children, as they
/// are laid out - not a fieldset's rendered legend where the fieldset
/// scrolls, which is out of the anonymous box it scrolls below it, as
/// Chrome 158 has it (since 1.55).
fn reachInside(scroller: Reach, box: *const Box, x: i32, y: i32, reach: *[2]i32) void {
    if (box.lines) |ls| {
        const cx = x +| box.border[left] +| box.padding[left];
        const cy = y +| box.border[top] +| box.padding[top];
        for (ls.lines) |ln| {
            const on = ls.fragments[ln.first..][0..ln.count];
            for (on) |f| {
                if (f.kind == .out or f.hangs) continue;
                reach[0] = @max(reach[0], cx +| f.x +| f.width -| hungIn(on, f));
                reach[1] = @max(reach[1], cy +| ln.top +| ln.height);
            }
        }
    }
    const scrolled = box.flags.scrolls;
    var child = box.first;
    while (child) |c| : (child = c.next) {
        if (scrolled and c.flags.legend) continue;
        reachChild(scroller, c, x, y, reach);
    }
    // A flex or a grid container's items with their margins (CSS
    // Overflow 3's 2.2, as Chrome has it; since 1.49).
    if (box_mod.holdsItems(box)) {
        child = box.first;
        while (child) |c| : (child = c.next) {
            if (c.out != .none or c.kind == .text or c.kind == .line_break) continue;
            if (c.flags.legend) continue;
            reach[0] = @max(reach[0], x +| c.x +| c.width +| c.margin[right]);
            reach[1] = @max(reach[1], y +| c.y +| c.height +| c.margin[bottom]);
        }
    }
}

/// A child's reach: a box that is not inline at its place, an inline
/// box's own children through it.
fn reachChild(scroller: Reach, c: *const Box, x: i32, y: i32, reach: *[2]i32) void {
    if (c.kind == .text or c.kind == .line_break) return;
    if (c.kind == .@"inline") {
        var g = c.first;
        while (g) |gc| : (g = gc.next) reachChild(scroller, gc, x, y, reach);
        return;
    }
    if (c.out == .fixed) return;
    // A box positioned absolutely whose containing block is outside the
    // box that scrolls is none of its (as Chrome has it; since 1.72) -
    // laid out again in place, where it was put stays.
    if (c.out == .absolute and !position.withinOf(position.containingBlockOf(c), scroller.scroller)) return;
    // What a foreignObject holds is drawn in its svg, a picture, which
    // holds what it draws (since 1.59).
    if (c.foreign != null) return;
    reachOf(scroller, c, x +| c.x, y +| c.y, reach, false);
}

/// How far left what `box` draws reaches, its border box at `x`, of
/// `least`: its border box, and what it holds as `reachOf` counts it -
/// not past a box that scrolls it or cuts it off across, nor what is
/// fixed to the viewport. A multi-column container's content as its
/// flow has it.
pub fn leftmostOf(box: *const Box, x: i32, least: i32) i32 {
    if (box.flags.clamped) return least;
    const most_left = @min(least, x);
    if (box.flags.skipped or box_mod.containOf(box) & css.CSSCN_LAYOUT != 0) return most_left;
    if (box.flags.scrolls) return most_left;
    if (box.flags.clips and (box_mod.containOf(box) & css.CSSCN_PAINT != 0 or box.style.box.overflow_x == .clip)) return most_left;
    // A multi-column container whose flow runs across the page: as far
    // left as its pieces are shown, not as its flow is laid out (since
    // 1.38).
    if (box.multicol) |m| {
        if (m.across) {
            var shown = most_left;
            for (m.pieces) |p| shown = @min(shown, x +| p.top +| p.dx);
            return shown;
        }
    }
    return leftmostInside(box, x, most_left);
}

/// How far left a box's lines and children reach, of `least` - not a
/// fieldset's rendered legend where the fieldset scrolls, which is out
/// of the anonymous box it scrolls below it (`reachInside`, since 1.55).
fn leftmostInside(box: *const Box, x: i32, least: i32) i32 {
    var most_left = least;
    if (box.lines) |ls| {
        const cx = x +| box.border[left] +| box.padding[left];
        for (ls.lines) |ln| {
            for (ls.fragments[ln.first..][0..ln.count]) |f| {
                if (f.kind != .out and !f.hangs) most_left = @min(most_left, cx +| f.x);
            }
        }
    }
    var child = box.first;
    while (child) |c| : (child = c.next) {
        switch (c.kind) {
            .text, .line_break => {},
            .@"inline" => most_left = leftmostInside(c, x, most_left),
            .block, .inline_block => if (c.out != .fixed and c.foreign == null and !(c.flags.legend and box.flags.scrolls)) {
                most_left = leftmostOf(c, x +| c.x, most_left);
                // A flex or a grid container's item with its margin.
                if (c.out == .none and box_mod.holdsItems(box)) most_left = @min(most_left, x +| c.x -| c.margin[left]);
            },
        }
    }
    return most_left;
}

const Children = struct {
    height: i32 = 0,
    top: Strut = .{},
    bottom: Strut = .{},
    through: bool = true,
    /// What the last of them left at its end (`Outcome.annotation_space`).
    annotation_space: i32 = 0,
    /// The last in the flow that holds something - whose margins do not
    /// meet -: where a `text-box-trim` at the end is passed on to
    /// (since 1.71).
    last: ?*Box = null,
    /// The last in the flow whose margins do not meet, or that clearance
    /// put where it is: where a `margin-trim` at the end is passed on to
    /// (since 1.73).
    solid: ?*Box = null,
};

/// Which ends of a block's content its children's margins are trimmed at
/// (`margin-trim`, CSS Box 4 §3, since 1.73), and the child its end is
/// passed on to (`Layout.margins_end_trimmed`).
const MarginTrimmed = struct { start: bool = false, end: bool = false, end_at: ?*const Box = null };

/// The ends a block container trims its children's margins at, as Chrome
/// 159 trims them: its own `margin-trim`'s block ends - an anonymous
/// block, which shares its parent's style, has none -, and its end where
/// that of a block it is the last in-flow child of is passed on to it and
/// its bottom margin collapses with what it holds (`bottom_collapses`).
/// Chrome 159 reads no inline end, and trims none in a flex or grid
/// container, which lay their items out elsewhere.
/// A block's children laid out (`layoutChildren`), its last formatted
/// line's end trimmed where `trim_end` asks (`layoutFresh`'s
/// `text-box-trim`), and the margins at its content's ends trimmed by
/// its `margin-trim` (since 1.73), the end's passed on to its last child
/// in the flow that holds something - guessed, and laid out again where
/// the guess was wrong; the floats, the boxes waiting and the line clamp
/// put back to their marks for that.
fn childrenTrimmed(l: *Layout, box: *Box, children_cb: Containing, top_collapses: bool, bottom_collapses: bool, trim_end: bool, floats_mark: float_mod.Mark, waiting_mark: usize, clamp_start: WebkitClamp) Error!Children {
    const guess = if (trim_end) trimEndGuess(box) else null;
    var trimmed = marginTrimOf(l, box, bottom_collapses);
    if (trimmed.end) trimmed.end_at = trimEndGuess(box);
    var r = try layoutChildren(l, box, children_cb, top_collapses, guess, trimmed);
    if ((trim_end and r.last != guess) or (trimmed.end and r.solid != trimmed.end_at)) {
        l.bfc.reset(floats_mark);
        l.waiting.len = waiting_mark;
        l.webkit_clamp = clamp_start;
        box.first_baseline = null;
        box.last_baseline = null;
        if (trimmed.end) trimmed.end_at = r.solid;
        r = try layoutChildren(l, box, children_cb, top_collapses, if (trim_end) r.last else null, trimmed);
    }
    return r;
}

fn marginTrimOf(l: *const Layout, box: *const Box, bottom_collapses: bool) MarginTrimmed {
    var t = MarginTrimmed{};
    if (!l.margin_trim) return t;
    // A fieldset's content is in an anonymous box of its own (HTML's
    // rendering, 15.3.13), whose style has no `margin-trim`: Chrome 159
    // trims nothing in it (a button's, whose box takes its style, it
    // does).
    if (box.node) |node| {
        if (tree.tagIn(node) == .fieldset) return t;
    }
    if (!box.flags.anonymous) {
        const own = box.style.layout.margin_trim;
        t.start = own.block_start;
        t.end = own.block_end;
    }
    if (l.margins_end_trimmed == box and bottom_collapses) t.end = true;
    return t;
}

/// The child of `parent` the end of its `text-box-trim` is passed on to
/// as its flow is laid out first (`layoutChildren`): its last in the
/// flow - not floated, not positioned absolutely -, which holds something
/// but where it is an anonymous block of nothing about a block put out of
/// an inline box (`aboutSplit`); laid out again only then, not each time,
/// as Blink lays it out again only where the child it trimmed was not the
/// last (1.71's review: 60 columns of paragraphs trimmed laid out 1.7
/// times slower for laying them out twice).
fn trimEndGuess(parent: *const Box) ?*const Box {
    var guess: ?*const Box = null;
    var child = parent.first;
    while (child) |c| : (child = c.next) {
        if (!c.out.floats() and !c.out.absolutely()) guess = c;
    }
    return guess;
}

/// Whether `c`, after `before`, is an anonymous block beside a block put
/// out of an inline box (`Box.split_from`): that inline box's part before
/// it or after it.
fn aboutSplit(c: *const Box, before: ?*const Box) bool {
    if (!c.flags.anonymous or c.kind != .block) return false;
    if (c.next) |n| {
        if (n.split_from != null) return true;
    }
    if (before) |b| {
        if (b.split_from != null) return true;
    }
    return false;
}

/// Which ends of a block's formatted lines `text-box-trim` trims
/// (`trimOf`).
const Trim = struct { start: bool = false, end: bool = false };

/// The ends of a block's first and last formatted lines trimmed to
/// their `text-box-edge` (CSS Inline 3 §4.1, since 1.71): by its own
/// `text-box-trim`, its border and padding no matter - or by a block's
/// it is the first or last in-flow child of (`Containing.trim_start`,
/// `trim_end`), but where its own border or padding on that side comes
/// between, as Chrome 159 has it. A flex or grid container has no
/// lines to trim, nor a table; an anonymous block - which shares its
/// parent's style here - has no `text-box-trim` of its own.
fn trimOf(box: *const Box, cb: Containing) Trim {
    const own = box.style.layout.text_box_trim;
    var t = Trim{};
    if (own != .none and !box.flags.anonymous and !box_mod.isFlexContainer(box) and !box_mod.isGridContainer(box) and box.part == .none) {
        t.start = own == .trim_start or own == .trim_both;
        t.end = own == .trim_end or own == .trim_both;
    }
    if (cb.trim_start and box.border[top] == 0 and box.padding[top] == 0) t.start = true;
    if (cb.trim_end and box.border[bottom] == 0 and box.padding[bottom] == 0) t.end = true;
    return t;
}

/// A box that avoids floats in its formatting context: one that begins
/// one of its own, a table, a picture (CSS 2's 9.5).
fn avoidsFloats(c: *const Box) bool {
    return c.flags.flow_root or c.flags.replaced or c.part == .wrapper;
}

/// The side a box's `clear` names, its containing block running right
/// to left where `rtl`.
pub fn clearOf(c: *const Box, rtl: bool) float_mod.Clear {
    return switch (c.style.layout.clear) {
        .none => .none,
        .left => .left,
        .right => .right,
        .both => .both,
        .inline_start => if (rtl) .right else .left,
        .inline_end => if (rtl) .left else .right,
    };
}

/// A float laid out in the room of its containing block's content box,
/// `inner`, and placed in its formatting context (`putFloat`).
pub fn placeFloat(l: *Layout, c: *Box, inner: Containing, x0: i32, y0: i32, y: i32) Error!void {
    try layoutAtomic(l, c, inner);
    try putFloat(l, c, inner, x0, y0, y);
}

/// A float laid out placed in its formatting context: met at `y` down
/// its containing block's content box `inner`, no higher than what it
/// clears. Its place is set in the border box of the box its place is
/// kept in, whose content box is `x0`, `y0` in; moved where it is
/// positioned relatively.
pub fn putFloat(l: *Layout, c: *Box, inner: Containing, x0: i32, y0: i32, y: i32) Error!void {
    const w = c.margin[left] +| c.width +| c.margin[right];
    const h = c.margin[top] +| c.height +| c.margin[bottom];
    var at_y = inner.bfc_y +| y;
    if (l.bfc.clearance(clearOf(c, inner.rtl))) |low| at_y = @max(at_y, low);
    const side: float_mod.Side = if (c.out == .float_right) .right else .left;
    // Below the initial letters on its side (since 1.72), as Blink
    // places a float (`FindLayoutOpportunityForFloat`).
    if (l.bfc.letterClearance(if (side == .left) .left else .right)) |low| at_y = @max(at_y, low);
    var at = l.bfc.place(side, w, h, at_y, inner.bfc_x, inner.bfc_x +| inner.width);
    // Pushed to the next column of a multi-column container it is in:
    // there (`Box.pushed`; since 1.69).
    if (c.pushed != 0) {
        const to = if (c.pushed > 0) @max(at[1], c.pushed -| c.margin[top]) else at[1] -| c.pushed;
        at = l.bfc.place(side, w, h, to, inner.bfc_x, inner.bfc_x +| inner.width);
    }
    const shape = shape_mod.of(l, c, at[0], at[1], inner.width, frame_mod.outerOf(l, c));
    try l.bfc.add(l.memory, side, at[0], at[1], w, h, shape);
    c.x = x0 +| at[0] -| inner.bfc_x +| c.margin[left];
    c.y = y0 +| at[1] -| inner.bfc_y +| c.margin[top];
    if (c.flags.positioned and c.style.layout.position == .relative) {
        const d = position.relative(l, c, inner.width, inner.insetHeight(), inner.rtl);
        c.x +|= d[0];
        c.y +|= d[1];
    }
}

/// Whether a `display` makes an inline-level box: one a box positioned
/// absolutely had before it was made a block (css.library 1.8's
/// `display_before`) says where it stands (CSS 2's 10.3.7).
pub fn inlineLevel(d: css.Display) bool {
    return d.box == .normal and d.internal == .none and d.outside == .@"inline";
}

/// Where a box positioned absolutely that was inline-level stands among
/// blocks, `y` down the content box: where an empty line there would
/// begin - beside the floats at that height, put along by `text-align`
/// as a line of nothing is -, from the content box's left. Its start
/// side's point: the left of it, or the right in a block read from right
/// to left. As Blink's `CalculateOutOfFlowStaticInlineLevelOffset`.
fn inlineStatic(l: *Layout, parent: *const Box, inner: Containing, y: i32) i32 {
    const at = inner.bfc_y +| y;
    const room = l.bfc.room(at, at, inner.bfc_x, inner.bfc_x +| inner.width, true);
    const w = room.width();
    const rtl = inner.rtl;
    // Blink's `LineOffsetForTextAlign` for a line of nothing.
    const shift: i32 = switch (parent.style.text.text_align) {
        .left, .webkit_left => if (rtl) @min(w, 0) else 0,
        .right, .webkit_right => if (rtl) w else @max(w, 0),
        .center, .webkit_center => if (w > 0) @divTrunc(w, 2) else if (rtl) w else 0,
        .start, .match_parent, .justify => if (rtl) w else 0,
        .end => if (rtl) @min(w, 0) else @max(w, 0),
    };
    return room.left -| inner.bfc_x +| shift;
}

/// A block's block children stacked down its content box, each placed
/// in the block's border box; its floats placed beside them, those
/// positioned absolutely put aside at their static positions. Where
/// floats are, a child is laid out where its margins put it in its
/// formatting context - again, where that was not where it was first
/// thought to be -, one that clears them below them, one that avoids
/// them beside them.
fn layoutChildren(l: *Layout, parent: *Box, inner: Containing, top_collapses: bool, trim_end_at: ?*const Box, trimmed: MarginTrimmed) Error!Children {
    var r = Children{};
    // `margin-trim` at the start (since 1.73): the margins of the
    // children before the first whose margins do not meet - theirs all,
    // what collapses through them - trimmed, that one's top margin too.
    var leading = trimmed.start;
    // At the end: the first of the children after the last whose margins
    // do not meet, which go up to where that one ends.
    var trailing: ?*Box = null;
    // Past that last one (`MarginTrimmed.end_at`): the margins of those
    // after it trimmed as they are laid out.
    var past_end = false;
    // `text-box-trim` passed on (since 1.71): the start to the first
    // child in the flow that holds something, the end to the one
    // `trim_end_at` names - the last, found by a first layout.
    var trim_start = inner.trim_start;
    var y: i32 = 0;
    var pending = Strut{};
    var at_top = top_collapses;
    // A quirky container takes no quirky margin at its start (since
    // 1.74): neither those that collapse through its top nor those
    // before its first child that holds something, as Blink has it.
    const quirky_start = quirkyContainer(l, parent);
    var start_strut = inner.strut;
    if (quirky_start) {
        pending = pending.quirkyStart();
        start_strut = start_strut.quirkyStart();
        r.top = r.top.quirkyStart();
    }
    // Floats placed while the margins at its top are to be settled.
    var adjoining: ?u32 = if (at_top) inner.adjoining else null;
    const x0 = parent.border[left] +| parent.padding[left];
    const y0 = parent.border[top] +| parent.padding[top];
    // What the block before left at its end for the next one's ruby
    // annotations (`Outcome.annotation_space`).
    var annotation_space: i32 = 0;
    // A spanner placed last, nothing in the flow after it yet: and where
    // what was placed before ends - a block whose margins meet where it
    // is (`columns.zig`'s `Box.trailing`).
    var after_span = false;
    // The margins pending are those of a box whose margins meet that
    // clearance put where it is, and of the like after it: they collapse
    // with none past the block's end (CSS 2's 8.3.1), as Chrome 159 keeps
    // them in - a float 1 high, an empty block clearing it and one after
    // with a top margin of 99 make their parent 100 high
    // (margin-collapse-033; since html.library 1.76).
    var held_end = false;
    // Where the margins held so begin: the top of the top margin of the
    // box clearance put where it is - Chrome 159 ends a parent of a float
    // 100 high, an empty block clearing it with margins of 40 and 80 and
    // one after with a bottom margin of 140 at 60 + 140
    // (margin-collapse-clear-012).
    var held_top: i32 = 0;
    var last_end: i32 = 0;
    var child = parent.first;
    var prev_child: ?*const Box = null;
    while (child) |c| : ({
        prev_child = c;
        child = c.next;
    }) {
        // What follows a spanner begins the next column set: its margins
        // collapse with none of the spanner's, as Chrome 159 lays it out
        // (since 1.70).
        if (after_span and (c.out.floats() or (c.out == .none and !(c.flags.spanner and inner.span_width != null)))) {
            y +|= pending.sum();
            pending = .{};
            after_span = false;
        }
        if (c.out.floats()) {
            if (at_top and adjoining == null) adjoining = @intCast(l.bfc.floats.len);
            try placeFloat(l, c, inner, x0, y0, if (at_top) 0 else y +| pending.sum());
            continue;
        }
        if (c.out.absolutely()) {
            const sy = y0 +| if (at_top) 0 else y +| pending.sum();
            // One that was block-level about the block's content box
            // across, by its `justify-self` (since 1.53).
            if (inlineLevel(c.style.layout.display_before)) {
                try position.wait(l, c, parent, x0 +| inlineStatic(l, parent, inner, sy -| y0), sy);
            } else try position.waitInBlock(l, c, parent, x0, sy, inner.width, inner.rtl);
            continue;
        }
        // A spanner across its multi-column container's content box, not
        // a column, below the floats of the column set before it
        // (`columns.zig`).
        const spans = c.flags.spanner and inner.span_width != null;
        const own = if (spans) Containing{
            .width = inner.span_width.?,
            .height = inner.height,
            .rtl = inner.rtl,
            .align_blocks = inner.align_blocks,
            .justify_items = inner.justify_items,
            .bfc_x = inner.span_x,
            .bfc_y = inner.bfc_y,
            .strut = inner.strut,
            .adjoining = inner.adjoining,
        } else inner;
        // Where its border box begins, as far as is known: its own top
        // margin collapsed with those before it - with those at its
        // parent's top, which move its parent, where it is first.
        resolveEdges(l, c, own.percent_basis orelse own.width);
        if (leading or past_end) c.margin[top] = 0;
        const was_top = at_top;
        var before = if (at_top) start_strut else pending;
        before.addQuirky(c.margin[top], marginQuirky(l, c, false));
        var est: i32 = if (at_top) before.sum() -| inner.strut.sum() else y +| before.sum();
        // Clearance: below the floats it clears - below those adjoining
        // its margin, whatever the margin, which would carry them down.
        var cleared = false;
        const clear = if (spans) float_mod.Clear.both else clearOf(c, inner.rtl);
        if (spans) c.trailing = 0;
        // `margin-trim`'s end (since 1.73): the block-end margin of what
        // the column set before a spanner ends with trimmed, as Chrome 159
        // trims it - the start's of what follows one not.
        if (spans and !after_span and trimmed.end and !at_top) {
            if (r.solid) |prev| {
                if (!prev.flags.spanner) prev.margin[bottom] = 0;
            }
            pending = .{};
        }
        if (spans and !after_span) {
            // A spanner below the column set before it - what it holds,
            // the margins at its end, its floats -, its own top margin
            // collapsed with none of them nor with its parent's, as Chrome
            // 159 lays it out (since 1.70): those margins kept on it
            // (`Box.trailing`). One right after another collapses with
            // that one's bottom margin. First in its parent, the margins
            // collapsed above the parent's top too, which end that set
            // (since 1.70's review).
            var edge: i32 = if (at_top) 0 else y +| pending.sum();
            var held: i32 = if (at_top) @min(0, 0 -| inner.strut.sum()) else @max(y, last_end);
            if (l.bfc.clearance(.both)) |low| {
                const carried = if (adjoining) |from| l.bfc.clearanceFrom(.both, from) != null else false;
                const below = if (carried) @max(low -| inner.bfc_y, 0) else low -| inner.bfc_y;
                edge = @max(edge, below);
                held = @max(held, below);
            }
            c.trailing = @max(0, edge -| held);
            est = edge +| c.margin[top];
            cleared = true;
        } else if (clear != .none) {
            if (l.bfc.clearance(clear)) |low| {
                const carried = if (adjoining) |from| l.bfc.clearanceFrom(clear, from) != null else false;
                if (carried) {
                    est = @max(low -| inner.bfc_y, 0);
                    cleared = true;
                } else if (inner.bfc_y +| est < low) {
                    // Its hypothetical place with the top margins of
                    // the first children that collapse through its top
                    // (CSS 2's 9.5.2): below the floats there, no
                    // clearance (`topMarginsWithin`).
                    var hyp = before;
                    topMarginsWithin(c, &hyp);
                    const at_hyp: i32 = if (at_top) hyp.sum() -| inner.strut.sum() else y +| hyp.sum();
                    if (inner.bfc_y +| at_hyp < low) {
                        est = low -| inner.bfc_y;
                        cleared = true;
                    }
                }
            }
        }
        var cb = own;
        cb.trim_start = trim_start;
        cb.trim_end = trim_end_at == c;
        cb.bfc_y = inner.bfc_y +| est;
        cb.strut = if (cleared) .{} else before;
        cb.adjoining = if (was_top and !cleared) adjoining else null;
        cb.annotation_space = annotation_space;
        // Beside the floats where it avoids them: the first place down
        // where its border box fits between them. Floats adjoining its
        // margin come down with it: where it does not fit beside them
        // without it, below them, its margin gone.
        // A flow root below every initial letter (since 1.72), as Blink
        // clears it (`ClearanceOffsetIncludingInitialLetter`).
        if (avoidsFloats(c) and l.bfc.floats.len > 0) {
            if (belowLetters(l, inner.bfc_y +| est)) |low| {
                est = low -| inner.bfc_y;
                cleared = true;
                cb.strut = .{};
                cb.adjoining = null;
                cb.bfc_y = inner.bfc_y +| est;
            }
        }
        if (avoidsFloats(c) and l.bfc.floats.len > 0) {
            var placed = Beside{ .y = est, .room = null };
            // Below the floats adjoining its margin: parted from them by
            // it however far down that is - its margin as far as they
            // reach too -, as Blink parts it (new-fc-separates-from-float;
            // since html.library 1.77).
            var below_adjoining = false;
            if (adjoining != null and !cleared) {
                const here = try besideFloats(l, c, own, 0);
                below_adjoining = here.y != 0;
                if (below_adjoining) placed = here else placed = try besideFloats(l, c, own, est);
            } else {
                placed = try besideFloats(l, c, own, est);
            }
            if (placed.y != est or below_adjoining) {
                cleared = true;
                cb.strut = .{};
                cb.adjoining = null;
            }
            est = placed.y;
            cb.bfc_y = inner.bfc_y +| est;
            cb.room = placed.room;
        }
        const floats_mark = l.bfc.mark();
        const waiting_mark = l.waiting.len;
        // The lines a `-webkit-line-clamp` counted before it.
        const clamp_was = l.webkit_clamp;
        const end_trimmed: ?*const Box = if (trimmed.end and trimmed.end_at == c) c else null;
        l.margins_end_trimmed = end_trimmed;
        var o = try layoutBlock(l, c, cb);
        const lead = leading;
        if (lead) trimStart(c, &o, cleared, &leading);
        if (past_end) trimPast(c, &o);
        // Floats placed inside one its margins collapse through, at the
        // top: adjoining still.
        if (at_top and o.through and !cleared and l.bfc.floats.len > floats_mark.count and adjoining == null) adjoining = @intCast(floats_mark.count);
        // Where it is: its margins collapsed with those before it.
        var at = placeChild(c, o, &r, &pending, &at_top, y, y0, cleared, est);
        if (!at_top) adjoining = null;
        if (!avoidsFloats(c) and !was_top and inner.bfc_y +| at != cb.bfc_y and l.bfc.floats.len > 0) {
            // Not where it was laid out: again where it is, its floats
            // with it, where floats reach there.
            const moved = l.bfc.floats.len > floats_mark.count or
                l.bfc.anyIn(@min(cb.bfc_y, inner.bfc_y +| at), @max(cb.bfc_y, inner.bfc_y +| at) +| c.height);
            if (moved) {
                l.bfc.reset(floats_mark);
                l.waiting.len = waiting_mark;
                l.webkit_clamp = clamp_was;
                cb.bfc_y = inner.bfc_y +| at;
                cb.strut = if (cleared) .{} else pending;
                l.margins_end_trimmed = end_trimmed;
                o = try layoutBlock(l, c, cb);
                if (lead) {
                    var again = true;
                    trimStart(c, &o, cleared, &again);
                }
                if (past_end) trimPast(c, &o);
            }
        }
        // One whose margins meet leaves nothing (Blink's self-collapsing
        // child).
        annotation_space = if (o.through) 0 else o.annotation_space;
        // The first in the flow takes the trim at the start, holding
        // something or not - but an anonymous block of nothing about a
        // block put out of an inline box, which Blink makes no box of
        // (its lines and the block's are one inline formatting context
        // there, whose empty lines are not formatted ones): the next one
        // then. The last likewise.
        if (!o.through or !aboutSplit(c, prev_child)) {
            trim_start = false;
            r.last = c;
        }
        c.x = x0 +| c.margin[left];
        // A spanner from its multi-column container's content box.
        if (spans) c.x +|= inner.span_x -| inner.bfc_x;
        after_span = spans;
        // Margins that meet collapse on with what follows - but where
        // clearance put it below floats, it is where it was put.
        if (o.through and !cleared) {
            last_end = at;
            if (trailing == null) trailing = c;
            // Moved where it is positioned relatively all the same - what
            // it holds positioned absolutely with it -, as Blink moves a
            // self-collapsing child (since 1.74: left where it was).
            if (c.flags.positioned and c.style.layout.position == .relative) {
                const d = position.relative(l, c, inner.width, inner.insetHeight(), inner.rtl);
                c.x +|= d[0];
                c.y +|= d[1];
            }
            continue;
        }
        trailing = null;
        r.solid = c;
        held_end = o.through;
        at = c.y -| y0;
        y = at +| c.height;
        last_end = y;
        // The last in the flow whose margins do not meet, at the end a
        // `margin-trim` trims: its bottom margin trimmed as it is
        // placed, so that the floats after it go where it ends, as
        // Chrome 159 places them; those after it, whose margins all
        // meet, trimmed likewise (`past_end`).
        if (trimmed.end and trimmed.end_at == c) {
            c.margin[bottom] = 0;
            pending = .{};
            past_end = true;
        } else pending = o.bottom;
        if (held_end) {
            held_top = at -| c.margin[top];
            pending.add(c.margin[top]);
            // What follows from where its top margin began, its margins
            // collapsed with the next one's: the clearance covers them
            // (clearance-covers-the-margin-of-a-collapsed-through-block).
            y = @min(y, held_top);
        }
        if (parent.first_baseline == null) {
            if (c.first_baseline) |b| {
                // A list item's marker outside it reaching further above
                // its baseline than the child's first line does: the
                // child pushed down by the difference, as Blink pushes
                // it (`line.markerAbove`, since 1.71) - but not where the
                // child's first line is trimmed (`text-box-trim`), as
                // the item's own is not either.
                const push = if (parent.flags.list_item and !parent.frame.vertical() and !cb.trim_start) (try line.markerAbove(l, parent)) -| b else 0;
                if (push > 0) {
                    c.y +|= push;
                    at +|= push;
                    y +|= push;
                    last_end = y;
                }
                parent.first_baseline = c.y +| b;
            }
        }
        // A scroll container's last baseline its bottom margin edge,
        // as Blink makes an inline block's baseline of one in it
        // (`UseBlockEndMarginEdgeForInlineBlockBaseline`; since 1.56) -
        // none of an orthogonal flow's, nor of a picture, which scrolls
        // nothing: an `<svg>` whose overflow is `hidden` (since 1.59) -,
        // but where the block asks for its last baseline
        // (`baseline-source: last`, since 1.71): that one's own.
        if (c.field == .none and !c.flags.replaced and c.frame.vertical() == parent.frame.vertical() and (box_mod.scrollsAlong(c.style.box.overflow_x) or box_mod.scrollsAlong(c.style.box.overflow_y)) and
            !(l.baseline_source and parent.style.layout.baseline_source == .last and !parent.flags.anonymous))
        {
            parent.last_baseline = c.y +| c.height +| c.margin[bottom];
        } else if (c.last_baseline) |b| parent.last_baseline = c.y +| b;
        // Moved where it is positioned relatively, after all is placed -
        // and with the inline boxes it was put out of (CSS 2's 9.2.1.1).
        if (c.flags.positioned and c.style.layout.position == .relative) {
            const d = position.relative(l, c, inner.width, inner.insetHeight(), inner.rtl);
            c.x +|= d[0];
            c.y +|= d[1];
        }
        var split = c.split_from;
        while (split) |ib| : (split = ib.parent) {
            if (ib.kind != .@"inline") break;
            if (!ib.flags.positioned or ib.style.layout.position != .relative) continue;
            const d = position.relative(l, ib, inner.width, inner.insetHeight(), inner.rtl);
            c.x +|= d[0];
            c.y +|= d[1];
        }
        // No float goes above a block before it.
        l.bfc.below(inner.bfc_y +| at);
    }
    // A spanner last in a block of the flow: its bottom margin collapses
    // with none past the block's end, the next column set beginning
    // below it, as Chrome 159 lays it out (since 1.70's review).
    if (after_span and !parent.flags.multicol) {
        y +|= pending.sum();
        pending = .{};
    }
    if (held_end) {
        y = @max(y, held_top +| pending.sum());
        pending = .{};
    }
    r.height = y;
    r.bottom = pending;
    r.annotation_space = annotation_space;
    if (trimmed.end) trimEnd(&r, trailing, y0);
    return r;
}

/// A child at the start of a block that trims the margins there
/// (`margin-trim`, since 1.73), laid out: its margins that collapse
/// through its top - all of them where they meet - trimmed, and those
/// after it no more where they do not meet, or where clearance put it
/// below floats.
fn trimStart(c: *Box, o: *Outcome, cleared: bool, leading: *bool) void {
    c.margin[top] = 0;
    o.top = .{};
    if (o.through and !cleared) {
        c.margin[bottom] = 0;
        o.bottom = .{};
    } else leading.* = false;
}

/// A child after the last whose margins do not meet, in a block that
/// trims the margins at its end (`margin-trim`, since 1.73), laid out:
/// its margins - all of them meet - trimmed, so that they push no float
/// after it down.
fn trimPast(c: *Box, o: *Outcome) void {
    c.margin[top] = 0;
    c.margin[bottom] = 0;
    o.top = .{};
    o.bottom = .{};
}

/// The end of a block that trims the margins there (`margin-trim`, since
/// 1.73), its children laid out: the margins at its end trimmed - and
/// where all its children's meet, theirs at its top as well, which meet
/// its end too -, and the children after the last whose margins do not
/// meet (from `trailing`) up where that one ends, what they hold with
/// them, as Chrome 159 places them.
fn trimEnd(r: *Children, trailing: ?*Box, y0: i32) void {
    r.bottom = .{};
    if (r.through) r.top = .{};
    var child = trailing;
    while (child) |c| : (child = c.next) {
        if (c.out.floats() or c.out.absolutely()) continue;
        c.y = y0 +| r.height;
        c.margin[top] = 0;
        c.margin[bottom] = 0;
    }
    if (r.solid) |last| last.margin[bottom] = 0;
}

/// Where a child laid out goes down its parent's content box: its
/// margins collapsed with those before it, or below the floats it
/// cleared or avoided (`cleared`, at `est`). Its place is set; the
/// answer is its border box's top in the content box.
fn placeChild(c: *Box, o: Outcome, r: *Children, pending: *Strut, at_top: *bool, y: i32, y0: i32, cleared: bool, est: i32) i32 {
    if (cleared) {
        // Clearance parts it from what is before it and from its parent's
        // top.
        if (at_top.*) at_top.* = false;
        r.through = false;
        c.y = y0 +| est;
        pending.* = .{};
        return est;
    }
    if (o.through) {
        if (at_top.*) {
            r.top.merge(o.top);
            r.top.merge(o.bottom);
            c.y = y0;
        } else {
            var before = pending.*;
            before.merge(o.top);
            c.y = y0 +| y +| before.sum();
            pending.merge(o.top);
            pending.merge(o.bottom);
        }
        return c.y -| y0;
    }
    r.through = false;
    if (at_top.*) {
        r.top.merge(o.top);
        c.y = y0;
        at_top.* = false;
    } else {
        pending.merge(o.top);
        c.y = y0 +| y +| pending.sum();
    }
    return c.y -| y0;
}

/// The bottom of the lowest initial letter in the formatting context
/// where it is below `y`, else null (since 1.72): kept out of
/// `layoutChildren`, whose frame it would grow.
noinline fn belowLetters(l: *const Layout, y: i32) ?i32 {
    const low = l.bfc.letterClearance(.both) orelse return null;
    return if (y < low) low else null;
}

/// Where a box that avoids floats goes: its border box's top in its
/// containing block's content box, and the room across it its border
/// box is put in (null for all of it).
const Beside = struct { y: i32, room: ?[2]i32 };

/// The first place down from `est`, in its containing block's content
/// box `inner`, where a box that avoids floats fits beside them: laid
/// out in the room they leave across its height there - again in less
/// where it is the higher for it -, and moved down to where a float
/// ends where its border box does not fit (Blink's layout
/// opportunities).
fn besideFloats(l: *Layout, c: *Box, inner: Containing, est_in: i32) Error!Beside {
    var est = est_in;
    var high: i32 = seam.unit;
    var tries: usize = 0;
    while (tries < 2 *| l.bfc.floats.len +| 4) : (tries +|= 1) {
        const top_y = inner.bfc_y +| est;
        const band = l.bfc.room(top_y, top_y +| high, inner.bfc_x, inner.bfc_x +| inner.width, false);
        // No float reaches below: all the room there is.
        if (l.bfc.nextEdge(top_y) == null) return .{ .y = est, .room = null };
        var cb = inner;
        cb.bfc_y = top_y;
        cb.room = if (band.intruded) .{ band.left -| inner.bfc_x, band.right -| inner.bfc_x } else null;
        const mark = l.bfc.mark();
        const waiting_mark = l.waiting.len;
        _ = try layoutBlock(l, c, cb);
        l.bfc.reset(mark);
        l.waiting.len = waiting_mark;
        // There where its border box meets no float over its height -
        // one beside its containing block either, where it reaches past
        // it -, is no wider than the room floats leave, and stays within
        // that room on each side they take of its containing block's
        // width, though it be no wide: its margins may reach over the
        // floats, or past the room where none are (Blink's layout
        // opportunities, as Chrome 158 fits one).
        const h = @max(c.height, seam.unit);
        const from = inner.bfc_x +| c.margin[left];
        const r = l.bfc.room(top_y, top_y +| h, inner.bfc_x, inner.bfc_x +| inner.width, false);
        const fits = !l.bfc.overlaps(top_y, top_y +| h, from, from +| c.width) and
            (!r.intruded or c.width <= r.width()) and
            (r.left <= inner.bfc_x or from >= r.left) and
            (r.right >= inner.bfc_x +| inner.width or from +| c.width <= r.right);
        if (fits) return .{ .y = est, .room = cb.room };
        const fills = switch (c.style.box.width.kind) {
            .auto, .stretch => true,
            else => c.style.box.min_width.kind == .stretch or c.style.box.max_width.kind == .stretch,
        };
        if (h > high and (r.left != band.left or r.right != band.right) and (c.width <= r.width() or fills)) {
            // Higher than the band it was laid out for, and less room
            // across that: in that - one as wide as its room is, too, as
            // Chrome 159 narrows it to the room a float lower down leaves
            // (zero-width-floats-positioning; since html.library 1.77),
            // and one whose width `stretch` fills it (css-sizing's
            // stretch/bfc-next-to-float-2; since 1.78 moved down).
            high = h;
            continue;
        }
        est = (l.bfc.nextEdge(top_y) orelse return .{ .y = est, .room = null }) -| inner.bfc_y;
        high = seam.unit;
    }
    return .{ .y = est, .room = null };
}

/// An atomic inline - an inline block - laid out in the room `cb`
/// leaves it: as wide as its content asks unless its width is set.
pub fn layoutAtomic(l: *Layout, box: *Box, cb: Containing) Error!void {
    var shrink = cb;
    shrink.shrink = true;
    shrink.align_blocks = null;
    shrink.justify_items = null;
    // A formatting context of its own: no trim passed into it.
    shrink.trim_start = false;
    shrink.trim_end = false;
    _ = try layoutBlock(l, box, shrink);
}

/// A box's least and greatest content widths (CSS Sizing 3's min- and
/// max-content), its own paddings and borders not counted - an
/// orthogonal flow's its height laid out in its own frame
/// (`frame.crossingSizes`).
pub fn intrinsic(l: *Layout, box: *Box) Error!Sizes {
    frame_mod.note(l, box);
    if (frame_mod.crossing(l, box)) return frame_mod.crossingSizes(l, box);
    // Found before in this layout, measured within the same: as they
    // were (Blink's `MinMaxSizes` cache). A flex item's are asked for
    // its flex base size and again for its least main size, and a flex
    // in a flex asks for those of all it holds at each level - GitHub's
    // flex boxes thirty deep had their text measured nineteen times over.
    // The last two measures' kept: a flex row's item is measured within
    // the height its line stretches it to and without (`flex.rowIntrinsic`),
    // which kept alone would measure a flex in a flex afresh twice at each
    // level of them (since 1.73).
    const key = keyOf(l, box) orelse return measureSizes(l, box);
    if (box.sizes) |kept| {
        if (std.meta.eql(kept.measure, key)) return kept.sizes;
        if (kept.older) |older| {
            if (std.meta.eql(older.measure, key)) return older.sizes;
        }
    }
    const s = try measureSizes(l, box);
    if (box.sizes) |kept| {
        if (kept.older == null) kept.older = l.pool.create(KeptSizes);
        if (kept.older) |older| older.* = .{ .measure = kept.measure, .sizes = kept.sizes };
        kept.measure = key;
        kept.sizes = s;
        return s;
    }
    const kept = l.pool.create(KeptSizes) orelse return s;
    kept.* = .{ .measure = key, .sizes = s };
    box.sizes = kept;
    return s;
}

/// A box's content widths as `intrinsic` found them last (`Box.sizes`),
/// and the measure they were found within (`keyOf`); and those found the
/// time before, within another measure (`older`, its own `older` unused).
pub const KeptSizes = struct {
    measure: Measure,
    sizes: Sizes,
    older: ?*KeptSizes = null,
};

/// What a box's content widths are found within (`Layout.measure`):
/// what the percentages of heights in it are of and a height it is
/// stretched to, which what it holds is measured within, and its own
/// height and basis where it is the box measured (`enter`) - those of
/// another box it does not look at. Null where they are not kept: in a
/// multi-column container's measure, whose spanners add to `spans` as
/// they are measured; in a subgrid's, measured in its grid's tracks; in
/// an orthogonal flow's room (`crossing`); while a MathML box lays out
/// its children, stretched as it asks; on a page that holds vertical
/// boxes, seen in other frames as it is laid out.
fn keyOf(l: *const Layout, box: *const Box) ?Measure {
    if (l.spans != null or l.subgrid != null or l.crossing.box != null or l.vertical or l.math_target.box != null) return null;
    var m = l.measure;
    if (m.box != box) {
        m.box = null;
        m.own_basis = null;
        m.height = null;
    }
    return m;
}

/// A box's least and greatest content widths found afresh (`intrinsic`).
fn measureSizes(l: *Layout, box: *Box) Error!Sizes {
    l.sized +%= 1;
    // A fieldset's rendered legend apart from its content, as Chrome 158
    // sizes them (since 1.55): the wider of the two - the legend no item
    // of a flex box's or a grid's, in no column, beside no float, the
    // scroll bar beside the content alone.
    var legend: ?Sizes = null;
    var s: Sizes = undefined;
    const lg_box = if (!box.flags.replaced and !box_mod.widthContained(box)) legendOf(box) else null;
    if (lg_box) |lg| {
        const before = takeOut(box, lg);
        s = contentSizes(l, box) catch |e| {
            putBack(box, lg, before);
            return e;
        };
        putBack(box, lg, before);
        legend = try contributionOf(l, lg);
    } else s = try contentSizes(l, box);
    // A scroll container's bar beside them: where it always has one, and
    // where it has one as it is laid out at its widest - what it holds
    // reaching past the height it is given (CSS Overflow 3's 3.1).
    if (box.flags.scrolls and !box.flags.replaced) {
        const st = box.style;
        const o = box_mod.usedOverflow(st.box.overflow_x, st.box.overflow_y);
        const gutter = st.layout.scrollbar_gutter;
        const thickness = barThicknessOf(box, true);
        var shown = o[1] == .scroll or (gutter.stable and box_mod.scrollsAlong(o[1]));
        const widest = if (legend) |g| @max(s.max +| thickness, g.max) else s.max +| thickness;
        if (!shown and o[1] == .auto and thickness > 0 and box.part != .wrapper) shown = try barShown(l, box, widest);
        if (shown) {
            const bar = thickness *| @as(i32, if (gutter.both_edges and gutter.stable) 2 else 1);
            s.min +|= bar;
            s.max +|= bar;
        }
    }
    if (legend) |g| return .{ .min = @max(s.min, g.min), .max = @max(s.max, g.max) };
    return s;
}

/// Whether a scroll container whose vertical bar is `auto` shows it
/// laid out `width` wide inside its borders and paddings: laid out so,
/// to be laid out again where it is.
fn barShown(l: *Layout, box: *Box, width: i32) Error!bool {
    const st = box.style;
    // Its height as it is given: as high as what it holds where none is.
    const fixed = struct {
        fn is(size: css.Size) bool {
            return size.kind == .length_percentage and size.value.kind == .length;
        }
    };
    if (!fixed.is(st.box.height) and !fixed.is(st.box.max_height)) return false;
    const floats_mark = l.bfc.mark();
    const waiting_mark = l.waiting.len;
    // Its edges as the layout that measures it resolved them, kept:
    // this one resolves them against no width and takes its inline
    // margins away (`exact`) - its left margin was lost where its least
    // width is its content's (a fieldset's `min-inline-size:
    // min-content`; since 1.55).
    const margin = box.margin;
    const border = box.border;
    const padding = box.padding;
    defer {
        l.bfc.reset(floats_mark);
        l.waiting.len = waiting_mark;
        box.margin = margin;
        box.border = border;
        box.padding = padding;
    }
    resolveEdges(l, box, 0);
    const bp = borderPadding(box, left, right);
    _ = try layoutBlock(l, box, .{ .width = width +| bp, .exact = true });
    const s = box.scroll orelse return false;
    return s.bar_v > 0;
}

fn contentSizes(l: *Layout, box: *Box) Error!Sizes {
    if (box.part == .wrapper) return table.intrinsic(l, box);
    // A ratio's width of a height it is given (CSS Sizing 4's 5.1), no
    // less than its content's least where its least width is `auto`.
    if (ratioOf(box)) |ra| {
        const st = box.style;
        const own: ?i32 = if (l.measure.box == box) l.measure.height else null;
        const fixed_h = fixedLength(st.box.height);
        if (fixed_h != null or own != null) {
            const bp_w = fixedBorderPadding(st, left, right);
            const bp_h = fixedBorderPadding(st, top, bottom);
            const content_h = if (fixed_h) |given| (if (st.box.box_sizing == .border_box) @max(0, given -| bp_h) else given) else own.?;
            const least_h = if (fixedLength(st.box.min_height)) |v| (if (st.box.box_sizing == .border_box) @max(0, v -| bp_h) else v) else 0;
            const most_h = if (fixedLength(st.box.max_height)) |v| (if (st.box.box_sizing == .border_box) @max(0, v -| bp_h) else v) else no_limit;
            var w = ra.widthOf(clampSize(content_h, least_h, @max(least_h, most_h)), bp_w, bp_h);
            if (ratioHoldsContent(box, st.box.min_width)) w = @max(w, (try ownContentSizes(l, box)).min);
            return .{ .min = w, .max = w };
        }
        // Its height the ratio's to make: its content's sizes held in by
        // its least and greatest heights carried over.
        var s = try ownContentSizes(l, box);
        const bp_w = fixedBorderPadding(st, left, right);
        const bp_h = fixedBorderPadding(st, top, bottom);
        const sized = st.box.box_sizing == .border_box;
        const lo = if (fixedLength(st.box.min_height)) |v| ra.widthOf(if (sized) @max(0, v -| bp_h) else v, bp_w, bp_h) else 0;
        const hi = if (fixedLength(st.box.max_height)) |v| @max(lo, ra.widthOf(if (sized) @max(0, v -| bp_h) else v, bp_w, bp_h)) else no_limit;
        s.min = clampSize(s.min, lo, hi);
        s.max = clampSize(s.max, lo, hi);
        return s;
    }
    return ownContentSizes(l, box);
}

/// A height its style gives as a length, or a percentage of `basis`,
/// in 64ths; null for any other.
fn givenHeight(l: *Layout, size: css.Size, basis: ?i32) ?i32 {
    if (fixedLength(size)) |v| return v;
    const b = basis orelse return null;
    if (size.kind != .length_percentage) return null;
    return l.length(size.value, b);
}

/// A width or height its style gives as a length, in 64ths; null for any
/// other.
fn fixedLength(size: css.Size) ?i32 {
    if (size.kind != .length_percentage or size.value.kind != .length) return null;
    return seam.fromPx(size.value.px);
}

/// A box's least and greatest content widths from what it holds.
fn ownContentSizes(l: *Layout, box: *Box) Error!Sizes {
    if (box.part == .wrapper) return table.intrinsic(l, box);
    // Size containment along its width: what `contain-intrinsic-width`
    // gives, what it holds not (CSS Contain 2's 3.3) - a grid's columns
    // as if it had no items where it gives nothing, a multi-column
    // container's as if they held that.
    if (!box.flags.replaced and box_mod.widthContained(box) and !(box_mod.isGridContainer(box) and box.style.containment.intrinsic_width.none)) {
        const w = (if (box.style.containment.intrinsic_width.none) try emptyField(l, box, false) else null) orelse box_mod.intrinsicOf(box, false);
        return columned(l, box, .{ .min = w, .max = w });
    }
    if (math_layout.handles(box)) return math_layout.intrinsic(l, box);
    if (box_mod.isFlexContainer(box)) return flex.intrinsic(l, box);
    if (box_mod.isGridContainer(box)) return grid.intrinsic(l, box);
    if (box.flags.replaced) {
        const st = box.style;
        const own = l.measure.box == box;
        const bp_h = fixedBorderPadding(st, top, bottom);
        var w = replacedSize(l, box, null, if (own) l.measure.own_basis else null, fixedBorderPadding(st, left, right), bp_h)[0];
        // Stretched to a height known: the width its ratio makes of it.
        if (own and st.box.height.kind == .auto) {
            if (l.measure.height) |h| w = throughRatio(l, box, h, true) orelse w;
        }
        // An inline `<svg>` of a ratio and no size of its own, its
        // width and height `auto`: none wide, its `width` attribute's
        // `100%` of nothing, as Chrome 159 measures it
        // (svg-intrinsic-size-004; since html.library 1.76).
        if (st.box.width.kind == .auto and st.box.height.kind == .auto and !(own and l.measure.height != null)) {
            if (box.node) |node| if (tree.isNamed(node, tree.NS_SVG, "svg")) {
                const n = naturalOf(box, &l.styler);
                if (n.ratio != null and n.width == null and n.height == null) w = 0;
            };
        }
        // A percentage width lets it be as narrow as its container
        // (CSS Sizing 3's compressible replaced elements) - not one in
        // a writing mode across its container's, whose width is its
        // block size, a percentage of none known there as `auto`: Chrome
        // 159 makes a `min-content` box hold a vertical canvas of
        // `block-size: 100%` at its natural width
        // (intrinsic-percent-replaced-029; since html.library 1.76).
        const across = box_mod.Frame.of(st.text.writing_mode).vertical() != box.frame.vertical();
        const compressible = !across and (isPercentage(st.box.width) or isPercentage(st.box.max_width));
        return .{ .min = if (compressible) 0 else w, .max = w };
    }
    if (box.field != .none) {
        if (try fieldWidth(l, box)) |w| return .{ .min = w, .max = w };
    }
    if (box.flags.lines) return columned(l, box, try line.intrinsic(l, box));
    var s = Sizes{};
    // A multi-column container's spanners, as wide as its columns
    // together at least: those in the blocks in its flow too.
    var spans = Sizes{};
    const outer_spans = l.spans;
    if (box.flags.multicol) l.spans = &spans;
    defer l.spans = outer_spans;
    // The floats one after another are side by side, as wide as they
    // all are together; a flow root goes beside them, and a block that
    // clears them below (Blink's `ComputeMinMaxSizes`).
    var floats: i32 = 0;
    var child = box.first;
    while (child) |c| : (child = c.next) {
        if (c.out.absolutely()) continue;
        const contribution = try contributionOf(l, c);
        if (c.flags.spanner) {
            if (l.spans) |sp| {
                sp.min = @max(sp.min, contribution.min);
                sp.max = @max(sp.max, contribution.max);
                continue;
            }
        }
        s.min = @max(s.min, contribution.min);
        // One that clears them, a float too, below them.
        if (c.style.layout.clear != .none) floats = 0;
        if (c.out.floats()) {
            floats +|= contribution.max;
            s.max = @max(s.max, floats);
            continue;
        }
        s.max = @max(s.max, contribution.max +| if (avoidsFloats(c)) floats else 0);
    }
    // A list: its options with room for a bar where one may come
    // (`overflow-y: auto`; `scroll`, HTML's sheet's since 1.47, keeps
    // its own as any box does, and there is none to keep room for
    // under `hidden`, as Blink's); a text field of lines sized by its
    // content too, as Blink keeps it.
    const content_sized = box.field == .textarea and contentSized(box.style.box.width);
    const list_bar = box.field == .list and box.style.box.overflow_y == .auto;
    if ((list_bar or content_sized) and box.style.ui.field_sizing != .content) {
        s.min +|= barRoom(box.style);
        s.max +|= barRoom(box.style);
    }
    // A list of `appearance: base-select` (`field-sizing: content`):
    // room for its bar where it holds more rows than its `size`, as
    // Chrome 159 has it (since 1.77) - where its height is its own; one
    // the system sheet gives it (`attr(size)`'s rows) makes room for
    // the bar as any box's does.
    if (box.field == .none and box.pseudo == .none and box.style.box.overflow_y == .auto and box.style.box.height.kind == .auto and baseListOverflows(box)) {
        s.min +|= barRoom(box.style);
        s.max +|= barRoom(box.style);
    }
    const made = columned(l, box, s);
    return .{ .min = @max(made.min, spans.min), .max = @max(made.max, spans.max) };
}

/// A multi-column container's content widths from a column's
/// (`columns.sizesOf`); any other box's as they are.
fn columned(l: *Layout, box: *const Box, s: Sizes) Sizes {
    if (!box.flags.multicol) return s;
    return columns.sizesOf(l, box.style, s);
}

/// The last baseline of a block in a multi-column container's flow
/// where it is once the flow is broken into columns - its lines and
/// boxes moved down at the breaks (`columns.zig`) -, as `layoutChildren`
/// takes it: its last line's, else its last in-flow child's with one, a
/// scroll container's its bottom margin edge. Null for none.
pub fn lastBaselineIn(box: *const Box) ?i32 {
    if (box.lines) |ls| {
        var k = ls.lines.len;
        while (k > 0) {
            k -= 1;
            const ln = ls.lines[k];
            if (ln.height > 0 and ln.count > 0) return box.border[top] +| box.padding[top] +| ln.top +| ln.baseline;
        }
        return box.last_baseline;
    }
    var found: ?i32 = null;
    var child = box.first;
    while (child) |c| : (child = c.next) {
        if (c.kind != .block or c.out != .none or c.flags.spanner) continue;
        if (c.field == .none and !c.flags.replaced and c.frame.vertical() == box.frame.vertical() and (box_mod.scrollsAlong(c.style.box.overflow_x) or box_mod.scrollsAlong(c.style.box.overflow_y))) {
            found = c.y +| c.height +| c.margin[bottom];
        } else if (c.flags.flow_root or c.part != .none or box_mod.holdsItems(c)) {
            if (c.last_baseline) |b| found = c.y +| b;
        } else if (lastBaselineIn(c)) |b| found = c.y +| b;
    }
    return found orelse box.last_baseline;
}

/// What a multi-column container's flow takes (`layoutFlow`): its
/// height from its content box's top, and whether it holds nothing;
/// `trailing` of the height the margins at its end, collapsed, where
/// they add to it (since 1.57).
pub const Flowed = struct { height: i32 = 0, empty: bool = true, trailing: i32 = 0 };

/// A multi-column container's content laid out as one flow in `inner`,
/// as wide as a column (`columns.zig`): its lines, or its children with
/// their margins inside it, as a flow root's.
pub fn layoutFlow(l: *Layout, box: *Box, inner: Containing) Error!Flowed {
    if (box.flags.lines) {
        const r = try line.layout(l, box, inner.width, inner);
        if (!r.nonempty) return .{};
        box.first_baseline = r.first_baseline +| box.border[top] +| box.padding[top];
        box.last_baseline = r.last_baseline +| box.border[top] +| box.padding[top];
        return .{ .height = r.height, .empty = false };
    }
    if (box.first == null) return .{};
    const floats_mark = l.bfc.mark();
    const waiting_mark = l.waiting.len;
    const clamp_start = l.webkit_clamp;
    // Its last formatted line trimmed (`text-box-trim`, since 1.71): the
    // trim passed on to the last child holding something, as
    // `layoutFresh` does (`trimEndGuess`).
    const guess = if (inner.trim_end) trimEndGuess(box) else null;
    // Its `margin-trim` (since 1.73): a flow root's, nothing passed on
    // from outside it; its spanners' margins trimmed as Chrome 159 trims
    // them.
    var trimmed = marginTrimOf(l, box, false);
    if (trimmed.end) trimmed.end_at = trimEndGuess(box);
    var r = try layoutChildren(l, box, inner, false, guess, trimmed);
    if ((inner.trim_end and r.last != guess) or (trimmed.end and r.solid != trimmed.end_at)) {
        l.bfc.reset(floats_mark);
        l.waiting.len = waiting_mark;
        l.webkit_clamp = clamp_start;
        box.first_baseline = null;
        box.last_baseline = null;
        if (trimmed.end) trimmed.end_at = r.solid;
        r = try layoutChildren(l, box, inner, false, if (inner.trim_end) r.last else null, trimmed);
    }
    const end = r.bottom.sum();
    return .{ .height = r.height +| end, .empty = r.through, .trailing = @max(0, end) };
}

/// A field's own width, its content box's (`fields.zig`): `size`
/// characters of a line of text, `cols` of a text field of lines with
/// room for a bar - counted as Blink counts them since 1.35
/// (`fields.fieldLength`) -, 34 of a file field; a select's widest option with
/// the room for its arrow where it has one. Null for one as wide as what it holds - a
/// button, a list (its options, with room for a bar), a field sized by
/// its content (`field-sizing: content`).
fn fieldWidth(l: *Layout, box: *Box) Error!?i32 {
    const node = box.node orelse return null;
    if (box.pseudo != .none or box.flags.replaced) return null;
    const st = box.style;
    if (st.ui.field_sizing == .content or (contentSized(st.box.width) and !fields.ofDate(node))) return null;
    const face = try l.face(st.font);
    const ch = fields.charWidth(face.metrics, face.size);
    return switch (box.field) {
        .text => fields.fieldLength(face.metrics, face.size, @min(fields.textSize(node), 4096), true),
        .textarea => fields.fieldLength(face.metrics, face.size, @min(fields.sizeOf(node, "cols", 20), 4096), false) +| barRoom(st),
        .file => ch *| 34,
        // The room about it none under `appearance: none` (since 1.46).
        .menu => try widestOption(l, node, face, st.text.text_transform) +| if (st.ui.appearance != .none) menuSides(st) else 0,
        else => null,
    };
}

/// A field's own size along its height (`high`) or its width where its
/// size is contained, as if it held nothing, as Chrome 159 sizes one
/// (contain-size-select-*, since 1.77): a select of one line as high
/// as a line and as wide as its arrow's room, a list as high as its
/// `size` empty options, as wide as its bar's room, any other field as
/// its own size makes it. Null for any other box.
fn emptyField(l: *Layout, box: *Box, high: bool) Error!?i32 {
    if (box.pseudo != .none or box.flags.replaced) return null;
    const node = box.node orelse return null;
    const st = box.style;
    const face = try l.face(st.font);
    return switch (box.field) {
        .menu => if (high)
            line.lineHeight(st, face) +| (if (st.ui.appearance != .none) 2 *| fields.menuRoom(box_mod.zoomOf(st)).edge else 0)
        else if (st.ui.appearance != .none) menuSides(st) else 0,
        .list => if (high)
            (face.metrics.ascent +| face.metrics.descent +| seam.unit) *| @as(i32, @intCast(@min(fields.displaySize(node), 4096)))
        else
            barRoom(st),
        .text, .textarea, .file => if (high) try fieldHeight(l, box) else try fieldWidth(l, box),
        else => null,
    };
}

/// A select's room at its start and at its end for its arrow, at its
/// zoom (`fields.menuRoom`, since 1.67).
fn menuSides(st: *const css.Style) i32 {
    const room = fields.menuRoom(box_mod.zoomOf(st));
    return room.start +| room.end;
}

/// The room a field keeps for a bar across: none where it has one
/// always (`overflow-y: scroll`), which its width takes in as any box's.
fn barRoom(st: *const css.Style) i32 {
    return if (st.box.overflow_y == .scroll) 0 else fields.bar_room;
}

/// The widest of a select's options' labels, in its font, its
/// `text-transform` applied, in whole pixels.
fn widestOption(l: *Layout, select: *const tree.Node, face: *const Face, t: css.TextTransform) Error!i32 {
    var widest: i32 = 0;
    var at = fields.firstOption(select);
    while (at) |o| : (at = fields.nextOptionOf(select, o)) {
        var room: [512]u8 = undefined;
        var w = fields.Out{ .buffer = &room };
        fields.labelOf(o, &w);
        var text: []const u8 = room[0..@min(w.len, room.len)];
        var changed: [1536]u8 = undefined;
        if (transform.active(t)) text = transformed(l.unicode_base, t, text, &changed);
        // Each stretch of one level read as it is (1.72).
        if (text.len > 0) widest = @max(widest, line.widthInLevels(l, face.font, text, .{}, false));
    }
    // Whole pixels, up, as Blink keeps it (`MenuListSelectType::
    // UpdateOptionsWidth`'s ceilf; since 1.46).
    return (std.math.divCeil(i32, widest, seam.unit) catch 0) *| seam.unit;
}

/// `text` as `text-transform` writes it, into `out`: a word's first
/// letter in title case for `capitalize`.
fn transformed(unicode_base: *UnicodeBase, t: css.TextTransform, text: []const u8, out: []u8) []const u8 {
    var n: usize = 0;
    var word_start = true;
    var it = (std.unicode.Utf8View.init(text) catch return text).iterator();
    while (it.nextCodepoint()) |c| {
        var into: [3]u32 = undefined;
        for (transform.apply(unicode_base, t, c, word_start and t.kind == .capitalize, false, &into)) |d| {
            if (n +| 4 > out.len) return out[0..n];
            n +|= std.unicode.utf8Encode(@intCast(d), out[n..]) catch 0;
        }
        word_start = c == ' ';
    }
    return out[0..n];
}

/// A field's own content height: a text field of lines' `rows` lines
/// (2 where it names none), a list's `size` options as high as its
/// first - without one as Blink's `ListBoxDefaultItemHeight`, its font's
/// ascent and descent and a pixel (since 1.47). Null for one as high as
/// what it holds.
fn fieldHeight(l: *Layout, box: *Box) Error!?i32 {
    const node = box.node orelse return null;
    if (box.pseudo != .none) return null;
    const st = box.style;
    switch (box.field) {
        .textarea => {
            if (st.ui.field_sizing == .content or contentSized(st.box.height)) return null;
            const face = try l.face(st.font);
            return line.lineHeight(st, face) *| @as(i32, @intCast(@min(fields.sizeOf(node, "rows", 2), 4096)));
        },
        .list => {
            const face = try l.face(st.font);
            const item = firstOptionHeight(box) orelse face.metrics.ascent +| face.metrics.descent +| seam.unit;
            return item *| @as(i32, @intCast(@min(fields.displaySize(node), 4096)));
        },
        else => return null,
    }
}

/// The least size `appearance: base-select`'s button has of the
/// system's sheet along an axis - 24px across, `max(24px, 1lh)` down -,
/// where Chrome 159's is `calc-size(auto, max(size, ...))`, no smaller
/// than its content (since 1.77); null for any other box.
pub fn baseSelectLeast(l: *Layout, box: *Box, across: bool) Error!?i32 {
    const node = box.node orelse return null;
    const st = box.style;
    // `field` none: the builder made it as base-select's boxes, which an
    // older css.library has it not (`Builder.base_select`).
    if (box.field != .none or st.ui.appearance != .base_select or !tree.isHtml(node, .select) or fields.isList(node)) return null;
    if (across) return 24 * seam.unit;
    const face = try l.face(st.font);
    return @max(24 * seam.unit, line.lineHeight(st, face));
}

/// A list of `appearance: base-select`'s own content height (since
/// 1.77), as Chrome 159's: its `size` rows - 4 where it names none -
/// each `max(24px, 1lh)`, whatever its options are.
fn baseListHeight(l: *Layout, box: *Box) Error!?i32 {
    const node = box.node orelse return null;
    const st = box.style;
    if (box.field != .none or st.ui.appearance != .base_select or !tree.isHtml(node, .select) or !fields.isList(node)) return null;
    const face = try l.face(st.font);
    const row = @max(24 * seam.unit, line.lineHeight(st, face));
    return row *| @as(i32, @intCast(@min(fields.displaySize(node), 4096)));
}

/// Whether a list of `appearance: base-select` holds more rows - its
/// options and its groups' labels - than its `size` shows.
fn baseListOverflows(box: *const Box) bool {
    const node = box.node orelse return false;
    if (box.style.ui.appearance != .base_select or !tree.isHtml(node, .select) or !fields.isList(node)) return false;
    const size = fields.displaySize(node);
    var rows: u32 = 0;
    var at = node.first;
    while (at) |n| {
        if (tree.isHtml(n, .option) or tree.isHtml(n, .optgroup) or tree.isHtml(n, .hr)) rows += 1;
        if (rows > size) return true;
        at = if (tree.isHtml(n, .option)) tree.nextSkipping(n, node) else tree.nextInTree(n, node);
    }
    return false;
}

/// Whether a size is one of its content's (`min-content`, `max-content`,
/// `fit-content`): a field so sized is its value's size, not its
/// `size`'s, `cols`' or `rows`', as the browsers have it.
fn contentSized(size: css.Size) bool {
    return switch (size.kind) {
        .min_content, .max_content, .fit_content, .fit_content_of => true,
        else => false,
    };
}

/// The margin box height of the first option in a list, laid out.
fn firstOptionHeight(box: *const Box) ?i32 {
    var child = box.first;
    while (child) |c| : (child = c.next) {
        if (c.node) |n| {
            if (!c.flags.anonymous and tree.isHtml(n, .option)) return c.margin[top] +| c.height +| c.margin[bottom];
        }
        if (firstOptionHeight(c)) |h| return h;
    }
    return null;
}

/// The fields whose content stands in the middle of their height.
fn centresContent(box: *const Box) bool {
    return switch (box.field) {
        .text, .button, .menu, .file => true,
        else => false,
    };
}

/// The heights known as a box's least and greatest widths are found:
/// those of a grid item's area, where the rows' sizes are known (CSS
/// Grid 2's 12.1), and then those it gives what it holds; none
/// elsewhere.
pub const Measure = struct {
    /// What percentages of the heights of the boxes measured next are of.
    basis: ?i32 = null,
    /// The border-box height of the box measured next, stretched to one.
    stretched: ?i32 = null,
    /// The box measured, what its own percentages are of, and its
    /// content height so known.
    box: ?*const Box = null,
    own_basis: ?i32 = null,
    height: ?i32 = null,
};

/// Takes up `box` as the box measured: its height from its style, a
/// percentage of the basis, or the height it is stretched to; that the
/// basis of what it holds.
fn enter(l: *Layout, box: *Box) void {
    enterWith(l, box, fixedBorderPadding(box.style, top, bottom));
}

/// `enter`, its borders and paddings at the top and bottom `bp_h`: those
/// resolved as it is laid out, percentages of its containing block's
/// width among them (`intrinsicOwn`).
fn enterWith(l: *Layout, box: *Box, bp_h: i32) void {
    const m = l.measure;
    l.measure.stretched = null;
    if (box.flags.anonymous) return;
    const st = box.style;
    // Its own height where that is known - a length whatever it is in,
    // a percentage of a basis known -, which what it holds takes
    // percentages of as it is measured (Blink measures within it).
    const content: ?i32 = if (givenHeight(l, st.box.height, m.basis)) |h|
        (if (st.box.box_sizing == .border_box) @max(0, h -| bp_h) else h)
    else if (st.box.height.kind == .auto)
        (if (m.stretched) |h| @max(0, h -| bp_h) else null)
    else
        null;
    // Else in quirks mode its own basis passed on (`passesPercentBasis`).
    const basis = content orelse if (st.box.height.kind == .auto and !box.flags.replaced and passesPercentBasis(l, box)) m.basis else null;
    if (m.basis == null and basis == null) return;
    l.measure = .{ .basis = basis, .box = box, .own_basis = m.basis, .height = content };
}

/// The border-box height `box`'s container gives it (`intrinsicOwn`),
/// where its own is `auto` and what it holds takes percentages of it.
fn ownForced(box: *const Box, cb: Containing) ?i32 {
    const h = cb.forced_height orelse return null;
    if (cb.forced_indefinite or box.style.box.height.kind != .auto) return null;
    return h +| borderPadding(box, top, bottom);
}

/// A block's content height for `height: stretch` (and its least and
/// greatest), as Chrome 159 sizes it (CSS Sizing 4's 6.1, Blink's
/// `ResolveBlockLengthInternal`): its margin box as high as its
/// containing block's content box - its margins at an edge counted
/// nothing where they would adjoin its parent's, that parent no
/// formatting context of its own with no border nor padding there
/// (Blink's `IgnoreMarginsForStretch`) -; null where that height is not
/// known.
fn stretchedHeight(box: *const Box, cb: Containing) ?i32 {
    const room = cb.height orelse return null;
    var ignore = [2]bool{ false, false };
    var up = box.parent;
    // An anonymous block passes on its own parent's.
    while (up) |p| : (up = p.parent) {
        if (!p.flags.anonymous) break;
    }
    if (up) |p| {
        // Not an orthogonal flow's: its height is along its parent's
        // lines, where margins never adjoin (css-sizing's
        // stretch/block-height-007; since 1.78 as a block's).
        if (!p.flags.flow_root and p.kind == .block and p.frame == box.frame) {
            ignore = .{ p.border[top] == 0 and p.padding[top] == 0, p.border[bottom] == 0 and p.padding[bottom] == 0 };
        }
    }
    const bp = borderPadding(box, top, bottom);
    const outer = room -| (if (ignore[0]) 0 else box.margin[top]) -| (if (ignore[1]) 0 else box.margin[bottom]);
    return @max(bp, outer) -| bp;
}

/// Whether an orthogonal flow's margins at the start and the end of its
/// lines, its parent's block's, are counted nothing for its `width:
/// stretch` - as a block's are for `height: stretch` (`stretchedHeight`,
/// Blink's `IgnoreMarginsForStretch`), its parent no formatting context
/// of its own with no border nor padding at that edge (css-sizing's
/// stretch/block-height-007; since html.library 1.78 counted always).
fn crossingIgnores(l: *const Layout, box: *const Box) [2]bool {
    const outer = frame_mod.outerOf(l, box);
    if (box.frame == outer) return .{ false, false };
    var up = box.parent;
    while (up) |p| : (up = p.parent) {
        if (!p.flags.anonymous) break;
    }
    const p = up orelse return .{ false, false };
    if (p.flags.flow_root or p.kind != .block) return .{ false, false };
    const b = frame_mod.turned(i32, frame_mod.physical(i32, p.border, outer), box.frame);
    const pd = frame_mod.turned(i32, frame_mod.physical(i32, p.padding, outer), box.frame);
    return .{ b[left] == 0 and pd[left] == 0, b[right] == 0 and pd[right] == 0 };
}

/// Whether a box is the root or the body of a page in quirks mode, which
/// fill the viewport (the Quirks standard's 3.7, Blink's `IsQuirkyAnd
/// FillsViewport`): neither floated, nor positioned absolutely, nor
/// inline-level.
fn fillsViewport(l: *const Layout, box: *const Box) bool {
    if (!l.quirks or box.kind != .block or box.flags.anonymous or box.pseudo != .none) return false;
    if (box.out != .none) return false;
    const n = box.node orelse return false;
    if (box.flags.root) return tree.isHtml(n, .html);
    const up = box.parent orelse return false;
    return up.flags.root and tree.isHtml(n, .body);
}

/// Whether a box whose height is not known passes on to what it holds
/// what its own height's percentages are of (Blink's `UseParent
/// PercentageResolutionBlockSizeForChildren`): an anonymous block; in
/// quirks mode a block of `height: auto` - not a replaced box, a table
/// or its parts, a box positioned absolutely, a flex or grid container,
/// a block right inside a table cell (`IsTableCellChild`; the Quirks
/// standard's 3.5).
fn passesPercentBasis(l: *const Layout, box: *const Box) bool {
    if (box.flags.replaced or box.part != .none) return false;
    if (box.kind != .block and box.kind != .inline_block) return false;
    if (box.flags.anonymous) return true;
    if (!l.quirks or box.style.box.height.kind != .auto) return false;
    if (box.out.absolutely() or box_mod.isFlexContainer(box) or box_mod.isGridContainer(box)) return false;
    if (box.parent) |up| if (up.part == .cell) return false;
    return true;
}

/// A box's own least and greatest content widths where its heights'
/// percentages are of `basis`, and it is `stretched` that high where that
/// is given: a grid item's in its area.
pub fn intrinsicIn(l: *Layout, box: *Box, basis: ?i32, stretched: ?i32) Error!Sizes {
    const kept = l.measure;
    defer l.measure = kept;
    l.measure = .{ .basis = basis, .stretched = stretched };
    enter(l, box);
    return intrinsic(l, box);
}

/// `intrinsicIn` of a box being laid out, its edges resolved: what it
/// holds takes percentages of its height less its borders and paddings
/// as they are, a `padding-top: 100%` one too - Chrome 159 makes a
/// `width: max-content` box 50 high, 25 of padding, hold a 4:1 canvas
/// `height: 100%` 100 wide (intrinsic-percent-replaced-012; since
/// html.library 1.76).
/// A height it is given by its container (`Containing.forced_height`)
/// is its own as it is measured so, as a `stretched` grid item's: Chrome
/// 159 makes an orthogonal box positioned absolutely, stretched 40 wide
/// by its `justify-self`, as high as a square of `width: 100%` it holds
/// (css-align's stretch-intrinsic-size-htb-vrl; since html.library
/// 1.76).
fn intrinsicOwn(l: *Layout, box: *Box, basis: ?i32, stretched: ?i32) Error!Sizes {
    const kept = l.measure;
    defer l.measure = kept;
    l.measure = .{ .basis = basis, .stretched = stretched };
    enterWith(l, box, borderPadding(box, top, bottom));
    return intrinsic(l, box);
}

/// A box's least and greatest content widths (`intrinsic`) as the box
/// measured within `Layout.measure` (`enter`), as `contributionOf` finds
/// them: what it holds measured within its own height (since 1.73).
pub fn intrinsicEntered(l: *Layout, box: *Box) Error!Sizes {
    const kept = l.measure;
    defer l.measure = kept;
    enter(l, box);
    return intrinsic(l, box);
}

/// What a box adds to its container's least and greatest widths: its
/// margin box at each, a width of its own set in length.
pub fn contributionOf(l: *Layout, box: *Box) Error!Sizes {
    // Where heights' percentages are of a height known, what it holds
    // takes them of its own.
    const kept = l.measure;
    defer l.measure = kept;
    enter(l, box);
    return contributionWithin(l, box);
}

fn contributionWithin(l: *Layout, box: *Box) Error!Sizes {
    if (box.part == .wrapper) {
        const s = if (frame_mod.crossing(l, box)) try frame_mod.crossingSizes(l, box) else try table.intrinsic(l, box);
        const m = if (box.flags.anonymous) 0 else marginsOf(l, box.style);
        return .{ .min = s.min +| m, .max = s.max +| m };
    }
    if (box.flags.anonymous and box.kind == .block) return intrinsic(l, box);
    const st = box.style;
    // Percentages of the padding and the margins - in a calc() too - of
    // nothing, as Chrome 159 resolves them for content sizing
    // (calc-margins-block; since html.library 1.77).
    var outer: i32 = 0;
    const e = st.edges;
    for ([_]usize{ left, right }) |side| {
        outer +|= l.length(e.padding[side], 0);
        if (e.border_style[side] != .none and e.border_style[side] != .hidden) outer +|= seam.fromPx(e.border_width[side]);
    }
    const bp_inner = outer;
    outer +|= marginsOf(l, st);
    var s: Sizes = undefined;
    const w = st.box.width;
    // Its own sizes where a width, or a least or greatest one, asks
    // for what it holds (`min-content` and its like).
    var own: ?Sizes = null;
    if (needsSizes(w) or needsSizes(st.box.max_width) or needsSizes(st.box.min_width)) own = try intrinsic(l, box);
    // A replaced box's keywords of its natural width, both of them -
    // that its percentage width makes it compressible counts at its
    // contribution, not at them: Chrome 159 makes a float hold a canvas
    // 100 wide of `width: 50%; max-width: min-content` 100 wide
    // (replaced-keyword-max-width-contribution; since html.library 1.76).
    const keyed: ?Sizes = if (own) |o| (if (box.flags.replaced) Sizes{ .min = o.max, .max = o.max } else o) else null;
    if (w.kind == .length_percentage and w.value.kind == .length) {
        var v = seam.fromPx(w.value.px);
        if (st.box.box_sizing == .border_box) v = @max(0, v -| bp_inner);
        s = .{ .min = v, .max = v };
    } else if (needsSizes(w)) {
        // `fit-content` of no room at the least, of all at the greatest
        // (CSS Sizing 3's 5.2), as Chrome 159 has its contributions
        // (keyword-sizes-for-intrinsic-contributions; since html.library
        // 1.76).
        const lo = specified(l, box, w, null, bp_inner, keyed, bp_inner) orelse keyed.?.min;
        const hi = specified(l, box, w, null, bp_inner, keyed, keyed.?.max +| bp_inner) orelse keyed.?.max;
        s = .{ .min = lo, .max = hi };
    } else {
        s = own orelse try intrinsic(l, box);
    }
    const most: ?i32 = if (st.box.max_width.kind == .length_percentage and st.box.max_width.value.kind == .length) blk: {
        var v = seam.fromPx(st.box.max_width.value.px);
        if (st.box.box_sizing == .border_box) v = @max(0, v -| bp_inner);
        break :blk v;
    } else if (needsSizes(st.box.max_width)) specified(l, box, st.box.max_width, null, bp_inner, keyed, keyed.?.max +| bp_inner) else null;
    if (most) |v| {
        const v_lo = if (st.box.max_width.kind == .fit_content) keyed.?.min else v;
        s.min = @min(s.min, v_lo);
        s.max = @min(s.max, v);
    }
    // A replaced box's percentage greatest width of nothing at its least
    // (CSS Sizing 3's compressible replaced elements).
    if (box.flags.replaced and isPercentage(st.box.max_width)) s.min = 0;
    const least: ?i32 = if (st.box.min_width.kind == .length_percentage and st.box.min_width.value.kind == .length) blk: {
        var v = seam.fromPx(st.box.min_width.value.px);
        if (st.box.box_sizing == .border_box) v = @max(0, v -| bp_inner);
        break :blk v;
    } else if (st.box.min_width.kind == .length_percentage) blk: {
        // Its percentages of nothing, `calc(160px + 0%)` 160 - as Chrome
        // 159 has a least width's contribution, a replaced box's too (an
        // image's, a canvas's) (css-sizing's intrinsic-percent-non-
        // replaced-001, -004; since html.library 1.78 none with a
        // percentage).
        var v = l.length(st.box.min_width.value, 0);
        if (st.box.box_sizing == .border_box) v = @max(0, v -| bp_inner);
        break :blk v;
    } else if (needsSizes(st.box.min_width)) specified(l, box, st.box.min_width, null, bp_inner, keyed, keyed.?.max +| bp_inner) else null;
    if (least) |v| {
        const v_lo = if (st.box.min_width.kind == .fit_content) keyed.?.min else v;
        s.min = @max(s.min, v_lo);
        s.max = @max(s.max, v);
    }
    return .{ .min = s.min +| outer, .max = s.max +| outer };
}

/// A box's margins across as its content contributions hold them
/// (`contributionOf`): their percentages of nothing.
pub fn marginsOf(l: *Layout, st: *const css.Style) i32 {
    var m: i32 = 0;
    for ([_]usize{ left, right }) |side| {
        const margin = st.edges.margin[side];
        if (margin.kind == .length_percentage) m +|= l.length(margin.value, 0);
    }
    return m;
}

/// A fieldset's rendered legend (`Box.Flags.legend`): one of its
/// children; null for a box that has none. Only a fieldset's children
/// looked through: a box of another element has none.
pub fn legendOf(box: *const Box) ?*Box {
    const n = box.node orelse return null;
    if (!tree.isHtml(n, .fieldset)) return null;
    var c = box.first;
    while (c) |x| : (c = x.next) {
        if (x.flags.legend) return x;
    }
    return null;
}

/// A fieldset's rendered legend laid out (HTML's rendering, 15.3.13, as
/// Chrome 158 lays it out; html.library 1.54), `inner` the fieldset's
/// content box - its scroll bars, laid out as more of its border, not
/// taken off it, `bar_left` wide at its left (since 1.55): they are the
/// anonymous box's below the legend: as wide as its content asks, a
/// formatting context of its own. Across, from the fieldset's border and
/// padding at the left:
/// in the middle where both its inline margins are `auto`, at the
/// fieldset's end where its start margin alone is, at its start where
/// its end margin alone is - none past the start -, else where its
/// `text-align` puts it - `left`, `right`, `center`, an `align`
/// attribute's (`hints.zig`) -, at the fieldset's start for any other.
/// Down, at the top of the fieldset's border box, its own top margin not
/// counted - in the middle of a top border higher than it. Moved where
/// it is positioned relatively. The answer is how far it reaches below
/// that border, its bottom margin with it: as far down as the
/// fieldset's content is pushed. `width` is the content box's with the
/// bars (the copy of `inner` made here, off `layoutFresh`'s frame, r36).
fn layOutLegend(l: *Layout, box: *Box, lg: *Box, inner: Containing, width: i32, bar_left: i32) Error!i32 {
    var cb = inner;
    cb.width = width;
    cb.strut = .{};
    cb.adjoining = null;
    cb.span_width = null;
    cb.room = null;
    cb.bfc_x = 0;
    cb.bfc_y = 0;
    try layoutAtomic(l, lg, cb);
    const st = lg.style;
    const free = width -| lg.margin[left] -| lg.width -| lg.margin[right];
    const start_auto = st.edges.margin[if (inner.rtl) right else left].kind == .auto;
    const end_auto = st.edges.margin[if (inner.rtl) left else right].kind == .auto;
    const at: i32 = if (start_auto and end_auto)
        @divTrunc(@max(0, free), 2)
    else if (start_auto)
        (if (inner.rtl) 0 else @max(0, free))
    else if (end_auto)
        (if (inner.rtl) @max(0, free) else 0)
    else switch (st.text.text_align) {
        .center, .webkit_center => @divTrunc(free, 2),
        .right, .webkit_right => free,
        .left, .webkit_left => 0,
        else => if (inner.rtl) free else 0,
    };
    lg.x = box.border[left] -| bar_left +| box.padding[left] +| at +| lg.margin[left];
    lg.y = legendTop(box, lg);
    const pushed = legendPush(box);
    if (lg.flags.positioned and st.layout.position == .relative) {
        const d = position.relative(l, lg, width, inner.insetHeight(), inner.rtl);
        lg.x +|= d[0];
        lg.y +|= d[1];
    }
    return pushed;
}

/// Where a fieldset's rendered legend `lg` stands down from the top of
/// its border box, not moved where it is positioned relatively: at that
/// top, in the middle of a top border higher than it.
fn legendTop(box: *const Box, lg: *const Box) i32 {
    const b = box.border[top];
    return if (b > lg.height) @divTrunc(b -| lg.height, 2) else 0;
}

/// How far a fieldset's content is pushed below its block-start border
/// by its rendered legend, laid out (`layOutLegend`): how far the legend
/// reaches below that border where it stands, not moved where it is
/// positioned relatively, its bottom margin with it; 0 for a box with
/// none. Where the anonymous box its content is in begins, the
/// containing block of what is positioned in it (`position.zig`).
pub fn legendPush(box: *const Box) i32 {
    const lg = legendOf(box) orelse return 0;
    return @max(0, legendTop(box, lg) +| lg.height +| lg.margin[bottom] -| box.border[top]);
}

/// `child` taken out of `parent`'s children for a while, the answer the
/// child before it, to be put back there (`putBack`); its parent still
/// `parent`.
fn takeOut(parent: *Box, child: *Box) ?*Box {
    var before: ?*Box = null;
    var at = parent.first;
    while (at) |c| : (at = c.next) {
        if (c == child) break;
        before = c;
    }
    if (before) |b| b.next = child.next else parent.first = child.next;
    if (parent.last == child) parent.last = before;
    child.next = null;
    return before;
}

/// A child taken out (`takeOut`) put back after `before`, first where
/// that is null.
fn putBack(parent: *Box, child: *Box, before: ?*Box) void {
    if (before) |b| {
        child.next = b.next;
        b.next = child;
    } else {
        child.next = parent.first;
        parent.first = child;
    }
    if (child.next == null) parent.last = child;
}

/// Whether a box's `align-content` places its content (CSS Box
/// Alignment 3's 5.1, as Chrome 158 has it since its 123; html.library
/// 1.54): a block container's - a block, an inline block, a list item, a
/// caption, an item of a flex box or a grid, one positioned absolutely,
/// a multi-column container -, where it is not `normal`. Not a flex
/// box's or a grid's, which place their own, nor a cell's
/// (`table.zig`, where it stands for `vertical-align`), a field's - a
/// button centres its content whatever it says -, a picture's or a
/// MathML box's; nor an anonymous box's, whose parent's it is.
fn alignsContent(box: *const Box) bool {
    if (box.flags.anonymous or box.flags.replaced or box.flags.skipped) return false;
    if (box.field != .none or box.math != .none) return false;
    if (box.part != .none and box.part != .caption) return false;
    if (box_mod.isFlexContainer(box) or box_mod.isGridContainer(box)) return false;
    return box.style.box.align_content != .normal;
}

/// How far down a block container's content goes for its
/// `align-content`, its content box leaving `free` below its content
/// (less than none where that is the higher), as Chrome 158 puts it
/// (Blink's `ComputeContentAlignment`): `center` half of it, `end`,
/// `flex-end`, `flow-end` all of it; `space-around` and `space-evenly`
/// as `center`, `space-between` and `stretch` as `start`, a baseline
/// none. Safe unless `unsafe` is written: where the content is the
/// higher it stays at the start - `space-around` and `space-evenly`
/// always so. A cell's `vertical-align` is no part of this
/// (`table.zig`).
pub fn contentOffset(st: *const css.Style, free: i32) i32 {
    const unsafe = st.layout.align_content_overflow == .unsafe;
    const room = if (unsafe) free else @max(0, free);
    return switch (st.box.align_content) {
        .center => @divTrunc(room, 2),
        .space_around, .space_evenly => @divTrunc(@max(0, free), 2),
        .end, .flex_end, .flow_end, .last_baseline => room,
        else => 0,
    };
}

/// A block container's content moved down `dy` as a whole - for its
/// `align-content` (`contentOffset`), below a fieldset's legend
/// (`layOutLegend`): its lines and boxes (`shiftContent`), the floats
/// beside its lines, and the static positions of the boxes positioned
/// absolutely met in it, put aside since `waiting_mark`. A fieldset's
/// rendered legend is out of its children while this is done.
fn moveContent(l: *Layout, box: *Box, dy: i32, waiting_mark: usize) void {
    shiftContent(box, dy);
    if (box.lines) |ls| {
        // Its floats, beside its lines.
        for (ls.items) |item| {
            if (item.kind == .out and item.box.out.floats()) item.box.y +|= dy;
        }
    }
    for (l.waiting.items()[waiting_mark..]) |*w| {
        // The column of its own a static position is shown in
        // (`position.Waiting.column`), moved with its pieces (since
        // 1.69's review: a fieldset's legend above them).
        if (w.column) |*col| {
            if (col.multicol == box) col.y +|= dy;
        }
        if (w.container != box) continue;
        w.y +|= dy;
        w.box.y = w.y;
    }
}

/// A block's content moved down `dy`: its lines and the boxes on them,
/// or its block children, its marker and its baselines with them.
pub fn shiftContent(box: *Box, dy: i32) void {
    if (box.lines) |ls| {
        for (ls.lines) |*ln| ln.top +|= dy;
        for (ls.lines) |ln| {
            for (ls.fragments[ln.first..][0..ln.count]) |f| {
                if (f.kind == .atomic) ls.items[f.item].box.y +|= dy;
            }
        }
    } else {
        var c = box.first;
        while (c) |x| : (c = x.next) x.y +|= dy;
    }
    if (box.marker) |m| m.y +|= dy;
    if (box.first_baseline) |*b| b.* +|= dy;
    if (box.last_baseline) |*b| b.* +|= dy;
    // A multi-column container's pieces and rules with its flow.
    if (box.multicol) |m| {
        for (m.pieces) |*p| {
            if (m.across) {
                p.left +|= dy;
                continue;
            }
            p.top +|= dy;
            p.bottom +|= dy;
        }
        for (m.rules) |*r| r.y +|= dy;
    }
}
