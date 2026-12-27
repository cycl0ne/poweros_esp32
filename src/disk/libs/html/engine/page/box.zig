// SPDX-License-Identifier: MIT
//! The boxes a styled tree is made into, and what laying them out
//! leaves on them (CSS 2's visual formatting model, CSS Display 3).
//!
//! **A box** is an element's, a run of text's, a pseudo-element's, or
//! an anonymous one CSS makes: a block around inline content that has
//! blocks beside it. Each holds its children as a list, in the order of
//! the tree, and the style it is laid out by - an anonymous box its
//! parent's, of which it takes only what is inherited.
//!
//! **What layout leaves** is in the box: a block-level or atomic box its
//! border box, relative to the border box of the box it is in, and its
//! margins, borders and paddings worked out; a block whose children are
//! inline its lines (`Lines`), each a list of fragments - a piece of
//! text, the part of an inline box on that line, an atomic box placed.
//! All in 64ths of a pixel (`seam.unit`), physical: x to the right, y
//! down. The layout itself counts in the flow's own directions, inline
//! and block, and puts them onto the physical ones as it stores them.
//! A MathML box (`Box.math`, since 1.53) keeps its baseline in
//! `first_baseline` and what it draws besides its children's text - a
//! fraction's bar, a radical's sign, a stretched operator - in `marks`.

const std = @import("std");
const css = @import("sdk").css;
const vector = @import("sdk").vector;
const tree = @import("../tree.zig");
const seam = @import("seam.zig");
const pictures = @import("pictures.zig");
const math_marks = @import("math/marks.zig");
const utf8 = @import("sdk").utility.utf8;
const Memory = @import("../memory.zig").Memory;

pub const Node = tree.Node;

pub const Kind = enum(u8) {
    /// A block-level box: an element's whose outside is block, or an
    /// anonymous one around inline content.
    block,
    /// An atomic inline-level box: an element's whose outside is inline
    /// and inside a flow root (`inline-block`). Laid out as a block,
    /// placed on a line as one piece.
    inline_block,
    /// An inline box: what it holds is on the lines of the block it is
    /// in.
    @"inline",
    /// A run of text: a text node's, or a pseudo-element's content.
    text,
    /// A forced break of the line: `<br>`.
    line_break,
};

/// A box's part in a table (CSS 2's 17.2, CSS Tables 3): what lays it
/// out and paints it. A table element makes two boxes: its wrapper, the
/// box in the flow - its margins, its place - around its captions and
/// its table box, which has its borders, paddings and background and
/// holds the grid. Both have the element's style, each taking its own
/// properties of it.
pub const Part = enum(u8) {
    none,
    wrapper,
    table,
    row_group,
    row,
    cell,
    column_group,
    column,
    caption,

    /// A part of a table's own inside it: what goes into a table box,
    /// a row group, a row (CSS Tables 3's internal table boxes).
    pub fn internal(p: Part) bool {
        return switch (p) {
            .row_group, .row, .cell, .column_group, .column => true,
            else => false,
        };
    }

    /// A box a table holds where its parent is not one: a proper table
    /// child, a row or a cell out of place.
    pub fn tabular(p: Part) bool {
        return p.internal() or p == .caption;
    }
};

/// What a box made for an element and not of its own content is: a
/// pseudo-element's, or `alt` - the text an `<img>` shows where its
/// picture cannot be had. A first letter's box is around a text's
/// first letter, which is the text's own.
/// What a box is made for besides its element: `::before` and the like,
/// an `<img>`'s alternative text; since row 10 a field's value, its
/// placeholder (`::placeholder`), a file field's button
/// (`::file-selector-button`) and what a `<details>` shows below its
/// summary (`::details-content`).
/// `picker`: a select's list, open (`ActivateNode`) - the box of its
/// options, the library's own as a browser's is. Since 1.77 a select of
/// `appearance: base-select`'s `::picker(select)` (`picker_select`),
/// `::picker-icon` and its options' `::checkmark`, and a permission
/// element's `::permission-icon`; a scroll container's
/// `::scroll-marker-group` and `::scroll-button()`s, an element's
/// `::scroll-marker` and a multi-column scroll container's
/// `::column::scroll-marker`s (`scroll_boxes.zig`).
pub const Pseudo = enum(u8) {
    none,
    before,
    after,
    marker,
    alt,
    first_letter,
    value,
    placeholder,
    file_selector_button,
    details_content,
    backdrop,
    picker,
    picker_select,
    picker_icon,
    checkmark,
    permission_icon,
    scroll_marker,
    scroll_marker_group,
    scroll_button_block_start,
    scroll_button_inline_start,
    scroll_button_inline_end,
    scroll_button_block_end,
    column_scroll_marker,

    /// One of a scroll container's four `::scroll-button()`s.
    pub fn scrollButton(p: Pseudo) bool {
        return @intFromEnum(p) >= @intFromEnum(Pseudo.scroll_button_block_start) and @intFromEnum(p) <= @intFromEnum(Pseudo.scroll_button_block_end);
    }

    /// A scroll marker or button: what a press on scrolls its scroller
    /// (`scroll_boxes.press`).
    pub fn scrollPressed(p: Pseudo) bool {
        return p == .scroll_marker or p == .column_scroll_marker or p.scrollButton();
    }
};

/// What kind of form control a box is (HTML's §4.10, its rendering
/// §15.3.10 and §15.5): a line of text (`text`), a text field of lines
/// (`textarea`), a button - an `<input>`'s or a `<button>` -, a select
/// shown as its chosen option with a list to open (`menu`) or as a list
/// (`list`), a file field, and the fields drawn whole, replaced:
/// checkboxes, radio buttons, ranges, colours, meters and progress
/// bars. `none` for any other box.
pub const Field = enum(u8) { none, text, textarea, button, menu, list, file, checkbox, radio, range, color, meter, progress };

/// How a MathML element's box lays out what it holds (MathML Core's 3,
/// `math/layout.zig`, since 1.53): the box of an element of the MathML
/// namespace whose display is `math` (`block math`, `inline math`), or
/// an `<mtd>`'s cell. `row` is an `<mrow>`'s and its kin's - `<math>`,
/// `<mstyle>`, `<merror>`, `<mphantom>`, `<maction>`, `<semantics>`,
/// `<menclose>`, an element MathML does not know -; `token` an `<mi>`'s,
/// `<mn>`'s, `<mo>`'s, `<mtext>`'s or `<ms>`'s, whose content is laid out
/// in a line; `sqrt` and `padded` lay their children out as a row first,
/// as `cell` does in its cell. A fraction, a radical with an index or a
/// scripted element with children of a number it cannot take is laid out
/// as a row. `none` for any other box.
pub const Math = enum(u8) {
    none,
    row,
    token,
    space,
    fraction,
    sqrt,
    root,
    padded,
    sub,
    sup,
    subsup,
    multiscripts,
    under,
    over,
    underover,
    cell,

    /// A box that holds MathML children laid out by it: not a token,
    /// whose content is CSS's.
    pub fn holdsMath(m: Math) bool {
        return m != .none and m != .token;
    }
};

pub const Flags = packed struct(u32) {
    /// Made by CSS around inline content, or for text: it has no
    /// element of its own, and of its style only what is inherited
    /// counts.
    anonymous: bool = false,
    /// Its children are inline: it holds lines.
    lines: bool = false,
    /// It begins a block formatting context: margins inside it do not
    /// collapse with its own.
    flow_root: bool = false,
    /// A list item: it has a marker.
    list_item: bool = false,
    /// The marker is outside the item's lines.
    marker_outside: bool = false,
    /// The root element's box.
    root: bool = false,
    /// Laid out but not drawn (`visibility: hidden`).
    hidden: bool = false,
    /// The part of an inline box after a block inside it, or before
    /// one: its start side - margin, border, padding - is the first
    /// part's, its end side the last part's (CSS 2's 9.2.1.1).
    split_start: bool = false,
    split_end: bool = false,
    /// A replaced element's: its content is not boxes (a picture, a
    /// field), only its size counts.
    replaced: bool = false,
    /// A block container with rules for `::first-line` of its own: its
    /// `line` is the style of that line's box of its own, and decorates
    /// the line.
    first_line_rules: bool = false,
    /// A block whose first formatted line is that of the block it is
    /// in: that block's `::first-line` decorates it too.
    continues_line: bool = false,
    /// Its `position` is not `static`: it is offset by its insets, and
    /// it is the containing block of the boxes positioned absolutely
    /// inside it.
    positioned: bool = false,
    /// It makes a stacking context (CSS 2's 9.9.1, CSS Position 3's 4):
    /// what is inside it is painted with it, in the order of its own
    /// `z-index`es.
    stacking: bool = false,
    /// Its `overflow` is not `visible` along a side: what it holds is cut
    /// off at its padding box - at `overflow-clip-margin` past it for
    /// `clip`.
    clips: bool = false,
    /// A scroll container: `hidden`, `scroll` or `auto` along a side.
    /// What it holds may be scrolled within it (`scroll`).
    scrolls: bool = false,
    /// After the last line a `line-clamp` keeps: laid out, but neither
    /// drawn nor found, nor anything in it.
    clamped: bool = false,
    /// A `line-clamp` container, with lines past where it clamps them or
    /// not: what floats in it is cut off where its content ends.
    clamps: bool = false,
    /// A field's inner block (`fields.zig`): anonymous, but with paddings
    /// of its own, which its style holds - a select's room for its arrow.
    field_inner: bool = false,
    /// In the page's top layer (`top.zig`): a modal dialog, a popover
    /// showing or the `::backdrop` of one, a child of the root's box,
    /// drawn above all else in the order shown.
    top_layer: bool = false,
    /// Its contents skipped (`content-visibility: hidden`, and `auto`
    /// where it is not near the view, CSS Contain 2's 4): it is laid out
    /// as size containment makes it, what it holds neither laid out, nor
    /// drawn, nor found.
    skipped: bool = false,
    /// A multi-column container (CSS Multi-column Layout 1): a block
    /// container whose `column-count` or `column-width` is not `auto`,
    /// a flow root, its content laid out in columns (`columns.zig`).
    multicol: bool = false,
    /// A box of `column-span: all` in the flow of a multi-column
    /// container, its child: across all its columns, between the
    /// column sets before and after it; a flow root.
    spanner: bool = false,
    /// A ruby pair (CSS Ruby 1, `ruby.zig`): an anonymous inline box in
    /// its ruby's style around a base and the annotations paired with
    /// it, laid out on its line as one piece.
    ruby_column: bool = false,
    /// A ruby annotation in a pair: an atomic box laid out apart, over or
    /// under its base, that takes no room along the line.
    ruby_annotation: bool = false,
    /// It holds a ruby's base or annotation out of a ruby, which gets one
    /// as the builder leaves it (`ruby.adopt`).
    ruby_orphans: bool = false,
    /// Positioned absolutely, its containing block's content in another
    /// frame than one of the boxes between them lays its own out in
    /// (`frame.zig`): laid out in its containing block's frame, its
    /// place kept from that block's border box till the page is put
    /// onto the physical frame.
    placed_across: bool = false,
    /// A ruby annotation's level in its segment, from 0 at the base out
    /// - 3 for the fourth and those past it -: annotations on one side
    /// are stacked out from the base in this order, a spanning one's
    /// among those of the bases it spans (since 1.39).
    ruby_level: u2 = 0,
    /// A ruby annotation of `ruby-position: inter-character` in a
    /// horizontal ruby (CSS Ruby 1's 3.2): an inline block set down a
    /// column right of its base, on the line as the base is (since
    /// 1.39).
    ruby_inter: bool = false,
    /// A fieldset's rendered legend (HTML's rendering, 15.3.13): laid out
    /// by its fieldset in its block-start border, not in its flow
    /// (`flow.layOutLegend`, since 1.54).
    legend: bool = false,
    /// A list item's marker Blink paints as a symbol, a shape rather
    /// than its text (`line.symbolOf`): of `content: normal`, its counter
    /// style a `css.CounterStyle.symbol_marker` (since 1.71).
    symbol_marker: bool = false,
};

/// Whether a box and what it holds lay out the same whatever height
/// percentages are of (`Box.heights`): `free` where nothing in them
/// takes one, `taken` where something may, `unknown` not yet asked.
pub const Heights = enum(u8) { unknown, free, taken };

/// A box out of the flow (CSS 2's 9.3, 9.5 and 9.6): floated to a side
/// of its containing block, or positioned absolutely - in the box it is
/// positioned in, or in the viewport.
pub const Out = enum(u8) {
    none,
    float_left,
    float_right,
    absolute,
    fixed,

    pub fn floats(o: Out) bool {
        return o == .float_left or o == .float_right;
    }

    pub fn absolutely(o: Out) bool {
        return o == .absolute or o == .fixed;
    }
};

/// Whether a box lays out its children as a flex container (CSS Flexbox
/// 1's 3): an element's block or inline block whose display is `flex`,
/// not a picture's - nor an anonymous box in the style of one.
pub fn isFlexContainer(box: *const Box) bool {
    if (box.flags.replaced or box.flags.anonymous or box.part != .none) return false;
    if (box.kind != .block and box.kind != .inline_block) return false;
    const d = box.style.box.display;
    return d.box == .normal and d.inside == .flex;
}

/// Whether a box lays out its children as a grid container (CSS Grid
/// 2's 5): an element's block or inline block whose display is `grid`,
/// not a picture's - nor an anonymous box in the style of one.
pub fn isGridContainer(box: *const Box) bool {
    if (box.flags.replaced or box.flags.anonymous or box.part != .none) return false;
    if (box.kind != .block and box.kind != .inline_block) return false;
    const d = box.style.box.display;
    return d.box == .normal and d.inside == .grid;
}

/// Whether a box's children are its items: a flex or a grid container's.
pub fn holdsItems(box: *const Box) bool {
    return isFlexContainer(box) or isGridContainer(box);
}

/// Where a flex or grid container `box` makes up a baseline for an item
/// `item` that has none, from the item's border box's top in the frame
/// they are laid out in: its bottom - the line-under edge, its top (the
/// block-start edge) in `vertical-lr` (since 1.75) -, or where the
/// container sets its text down a column on its middle line
/// (`text-orientation` `mixed` or `upright` in a vertical frame) its
/// middle, the central baseline, as Blink makes one up
/// (`FirstBaselineOrSynthesize`). Since 1.38.
pub fn madeUpBaseline(box: *const Box, item: *const Box) i32 {
    const tx = box.style.text;
    const central = box.frame.vertical() and tx.text_orientation != .sideways and
        (tx.writing_mode == .vertical_rl or tx.writing_mode == .vertical_lr);
    if (central) return @divTrunc(item.height, 2);
    return if (tx.writing_mode == .vertical_lr) 0 else item.height;
}

/// A box whose style makes it a multi-column container, `kind` its kind:
/// a block container - not a flex or grid container, a table's part, a
/// picture - whose `column-count` or `column-width` is not `auto` (CSS
/// Multi-column Layout 1's 2), or its `column-height` (Multi-column
/// Layout 2, as Chrome 159 makes one: since 1.63).
pub fn multicolOf(style: *const css.Style, kind: Kind) bool {
    if (kind != .block and kind != .inline_block) return false;
    const c = style.columns;
    if (c.count == 0 and c.width_auto and c.height_auto) return false;
    const d = style.box.display;
    return d.internal == .none and (d.inside == .flow or d.inside == .flow_root);
}

/// The effective zoom of a box in `style` (`Box.zoom`): its element's
/// `zoom` times its parent's on up to the root, 1 in an `<svg>`'s
/// drawing, as css.library 1.37 keeps it (`css.Box.effective_zoom`,
/// since 1.66; before, the builder multiplied it down the elements it
/// was in). A style of an older css.library - 0 there, its struct's
/// padding - is taken at its own `zoom`.
pub fn zoomOf(style: *const css.Style) f32 {
    const z = style.box.effective_zoom;
    return if (z > 0 and std.math.isFinite(z)) z else style.box.zoom;
}

/// The kinds of containment an element's style asks for (CSS Contain 2's
/// 3, as `css.CSSCN_*`): `contain`'s, a container's (`container-type`:
/// size or inline-size containment and style - not layout, which CSS
/// Conditional 5 no longer asks for, as Blink has it) and those of
/// `content-visibility` (layout, style and paint; `hidden` size too) -
/// whatever box it makes.
pub fn containmentOf(style: *const css.Style) u32 {
    const c = style.containment;
    var bits = c.contain;
    switch (c.container_type) {
        .normal => {},
        .size => bits |= css.CSSCN_SIZE | css.CSSCN_STYLE,
        .inline_size => bits |= css.CSSCN_INLINE_SIZE | css.CSSCN_STYLE,
    }
    switch (c.content_visibility) {
        .visible => {},
        .auto => bits |= css.CSSCN_LAYOUT | css.CSSCN_STYLE | css.CSSCN_PAINT,
        .hidden => bits |= css.CSSCN_SIZE | css.CSSCN_LAYOUT | css.CSSCN_STYLE | css.CSSCN_PAINT,
    }
    return bits;
}

/// The containment a box has (CSS Contain 2's 3): its element's, where
/// it applies. None of size, layout and paint applies to a box that is
/// not its element's principal box - a run of text, an anonymous box -,
/// nor to an inline box that is not atomic, nor to ruby's boxes inside
/// it, nor to a table's internal boxes - but a cell's layout and paint
/// -; size containment not to a table, its wrapper or its box, but to
/// its caption. Style containment applies to all (the walk keeps an
/// element's counters and quotes in it, `counters.zig`). A box whose
/// contents are skipped has size containment too (`content-visibility:
/// auto` far from the view).
pub fn containOf(box: *const Box) u32 {
    const bits = containmentOf(box.style) | @as(u32, if (box.flags.skipped) css.CSSCN_SIZE else 0);
    if (bits & ~css.CSSCN_STYLE == 0) return bits;
    if (box.flags.anonymous or box.kind == .text or box.kind == .line_break or box.kind == .@"inline") return bits & css.CSSCN_STYLE;
    switch (box.style.box.display.internal) {
        .ruby_base, .ruby_text, .ruby_base_container, .ruby_text_container => return bits & css.CSSCN_STYLE,
        else => {},
    }
    var kept = bits;
    if (box.part != .none and box.part != .caption) kept &= ~(css.CSSCN_SIZE | css.CSSCN_INLINE_SIZE);
    if (box.part.internal() and box.part != .cell) kept &= ~(css.CSSCN_LAYOUT | css.CSSCN_PAINT);
    return kept;
}

/// A box whose size is contained along its width (size or inline-size
/// containment): its content counts for nothing in it but what
/// `contain-intrinsic-width` says.
pub fn widthContained(box: *const Box) bool {
    return containOf(box) & (css.CSSCN_SIZE | css.CSSCN_INLINE_SIZE) != 0;
}

/// A box whose size is contained along its height: size containment.
pub fn heightContained(box: *const Box) bool {
    return containOf(box) & css.CSSCN_SIZE != 0;
}

/// A box whose layout is contained, or its painting: a formatting
/// context of its own, a stacking context, the containing block of what
/// is positioned in it, absolutely or fixed.
pub fn layoutContained(box: *const Box) bool {
    return containOf(box) & (css.CSSCN_LAYOUT | css.CSSCN_PAINT) != 0;
}

/// A size container (`container-type` not `normal`) where its size may
/// be contained: a formatting context of its own (CSS Conditional 5's
/// 2.1).
pub fn sizeContainer(box: *const Box) bool {
    return box.style.containment.container_type != .normal and containOf(box) & (css.CSSCN_SIZE | css.CSSCN_INLINE_SIZE) != 0;
}

/// The width or height `contain-intrinsic-*` gives a box whose size is
/// contained, in 64ths: its length, or nothing.
pub fn intrinsicOf(box: *const Box, height: bool) i32 {
    const c = box.style.containment;
    const size = if (height) c.intrinsic_height else c.intrinsic_width;
    if (size.none) return 0;
    return seam.fromPx(size.length);
}

/// Whether an inline box has effects a block put out of it (CSS 2's
/// 9.2.1.1) is painted with: `opacity`, `filter`, `mix-blend-mode`.
pub fn splitEffects(style: *const css.Style) bool {
    const b = style.box;
    return b.opacity < 1 or b.filter_count > 0 or b.mix_blend_mode != .normal;
}

/// `overflow-x` and `overflow-y` as they are used: where one scrolls, a
/// `visible` beside it is `auto` and a `clip` `hidden` (CSS Overflow 3's
/// 3.1).
pub fn usedOverflow(x: css.Overflow, y: css.Overflow) [2]css.Overflow {
    var o = [2]css.Overflow{ x, y };
    if (scrollsAlong(x) or scrollsAlong(y)) {
        for (&o) |*v| {
            if (v.* == .visible) v.* = .auto;
            if (v.* == .clip) v.* = .hidden;
        }
    }
    return o;
}

/// A side along which a box may be scrolled.
pub fn scrollsAlong(o: css.Overflow) bool {
    return o == .hidden or o == .scroll or o == .auto;
}

/// A scroll container's state: where it is scrolled to and how far its
/// content reaches, in 64ths. Its scroll bars are inside its border,
/// at its right (left, right to left) and its bottom, between its
/// padding box and its border.
pub const Scroll = struct {
    /// How far its content is scrolled: to the left and up.
    x: i32 = 0,
    y: i32 = 0,
    /// Its scrollable overflow: how far what it holds reaches from the
    /// top left of its padding box, its end padding counted.
    width: i32 = 0,
    height: i32 = 0,
    /// Where a scroll bar is shown, how thick it is; 0 for none.
    bar_v: i32 = 0,
    bar_h: i32 = 0,
    /// The vertical bar is at its left: it runs right to left.
    bar_left: bool = false,
    /// It may be scrolled along a side: `hidden`, `scroll` or `auto`
    /// there.
    along_x: bool = false,
    along_y: bool = false,
    /// How far what it holds was moved right for its scroll origin to be
    /// at its right, a `vertical-rl` scroller's (`frame.scrollBack`) or
    /// a horizontal one's reading right to left (since 1.49):
    /// where it was scrolled to is kept from there across layouts
    /// (`Page.kept`, since 1.38).
    lead: i32 = 0,
    /// How far what it holds was moved down for its scroll origin to be
    /// at its bottom, a flex box's whose content starts there
    /// (`flex.scrollFlips`, since 1.55): where it was scrolled to is
    /// kept from there across layouts, as Chrome 158 keeps it when what
    /// it holds grows or shrinks.
    lead_down: i32 = 0,
    /// The part of its bars under the pointer and the one pressed
    /// (`HTMLHP_*`, `SetBarState`, since 1.49); 0 for none. Its arrows
    /// and its thumb are drawn as the one pressed is (`paint.drawBar`).
    hovered: u32 = 0,
    pressed: u32 = 0,
    /// Where the track is the part hovered or pressed, which of its
    /// pieces (`custom_bars.Piece`): before the thumb or after it, as
    /// Blink's `kBackTrackPart` and `kForwardTrackPart` (since 1.79).
    hovered_piece: u8 = 0,
    pressed_piece: u8 = 0,

    /// The most it may be scrolled to, its padding box `width` by
    /// `height` less its bars.
    pub fn most(s: *const Scroll, width: i32, height: i32) [2]i32 {
        return .{ @max(0, s.width - width), @max(0, s.height - height) };
    }
};

/// Four sides, physical: top, right, bottom, left.
pub const Sides = [4]i32;
pub const top = 0;
pub const right = 1;
pub const bottom = 2;
pub const left = 3;

/// How a writing mode's directions lie on the physical ones, as far as
/// laying out blocks goes (CSS Writing Modes 3's 2, row 17): the frame a
/// box lays its content out in. In a vertical one, the layout counts as
/// it does across, in the frame turned - x along the lines from their
/// line-left end, y along the blocks from the block-start side - and
/// what it leaves is put onto the physical frame once the page is laid
/// out (`frame.zig`).
pub const Frame = enum(u8) {
    horizontal,
    /// `vertical-rl` and `sideways-rl`: lines down, line-left at the
    /// top; blocks from the right to the left.
    rl,
    /// `vertical-lr`: lines down; blocks from the left to the right.
    lr,
    /// `sideways-lr`: lines up, line-left at the bottom; blocks from the
    /// left to the right.
    lr_up,

    pub fn of(mode: css.WritingMode) Frame {
        return switch (mode) {
            .horizontal_tb => .horizontal,
            .vertical_rl, .sideways_rl => .rl,
            .vertical_lr => .lr,
            .sideways_lr => .lr_up,
        };
    }

    pub fn vertical(f: Frame) bool {
        return f != .horizontal;
    }
};

pub const Box = struct {
    kind: Kind,
    flags: Flags = .{},
    pseudo: Pseudo = .none,
    part: Part = .none,
    /// The form control it is, since row 10.
    field: Field = .none,
    /// How it lays out what it holds where it is a MathML box (since
    /// 1.53).
    math: Math = .none,
    /// The frame it lays its content out in: set as a page whose
    /// writing mode is vertical is laid out (`frame.zig`), horizontal
    /// in any other.
    frame: Frame = .horizontal,
    /// The element it is the box of; for text its text node; for a
    /// pseudo-element its element; null for an anonymous block.
    node: ?*const Node = null,
    style: *const css.Style,
    parent: ?*Box = null,
    first: ?*Box = null,
    last: ?*Box = null,
    next: ?*Box = null,
    /// A run of text's characters as the tree has them, before white
    /// space is collapsed; the content a pseudo-element makes.
    text: []const u8 = "",
    /// Where in `text` the box's own begins: past a first letter taken
    /// out of it into a box of its own (`::first-letter`), or what was
    /// before that letter. Places in the text are counted from the
    /// start of `text` still.
    text_from: u32 = 0,
    /// Its style on the block's first formatted line, where that differs
    /// (`::first-line`, CSS Pseudo 4's 2.1): a block's for the root
    /// inline box of its first line, an inline box's or a text's for
    /// its part there. Null where it does not differ, or nothing of it
    /// can be on that line.
    line: ?*const css.Style = null,
    /// Text's colours where it is marked (`MarkPage`): the `::selection`
    /// of the nearest element above it that has one; null for the
    /// system's.
    selection: ?*const css.Style = null,
    /// Text's colours where a fragment's text found is marked
    /// (`TargetText`): the `::target-text` of the nearest element above
    /// it that has one; null for the system's `Mark` and `MarkText`.
    target_text: ?*const css.Style = null,
    /// A list item's marker, an inline box of its text, outside the
    /// children: laid out beside the item's first line, or as the first
    /// of its inline content where it is inside.
    marker: ?*Box = null,
    /// A replaced element's picture: an `<img>`'s, an `<embed>`'s or an
    /// `<object>`'s, or the one `content` names, where it was had.
    picture: ?*const pictures.Picture = null,
    /// The pixels of its file to a CSS pixel it is had at (`srcset`'s,
    /// `image-set()`'s): its natural size is its file's divided by it.
    density: f32 = 1,
    /// Its style's `object-view-box` is not `none`, and its css.library
    /// keeps it (`page.Options.object_view_box`): a replaced element
    /// shows that part of its picture, as large as it is natural
    /// (`pictures.viewBox`, its `calc()`s worked out by the layout's
    /// styler; since 1.77).
    view_box: bool = false,
    /// A replaced element's frame: the document an `<iframe>`, an
    /// `<object>`, an `<embed>` or a `<frame>` shows, laid out and
    /// painted as a page of its own in its content box (`nested.zig`,
    /// since 1.75).
    nested: ?*@import("nested.zig").Frame = null,
    /// Its element's effective zoom (CSS Viewport 1's 5, since 1.62):
    /// its `zoom` times its parent's, on up to the root. Its style's
    /// lengths are zoomed already (css.library 1.33); what is not of its
    /// style - a picture's natural size, the 300 by 150 a replaced
    /// element is without one, an inline svg's user units - is
    /// multiplied by it, as Chrome 159 lays them out.
    zoom: f32 = 1,
    /// Floated, or positioned absolutely: out of the flow.
    out: Out = .none,
    /// A block put out of inline boxes (CSS 2's 9.2.1.1): the innermost
    /// of them, its part before the block - moved where they are
    /// positioned relatively, the block with them.
    split_from: ?*Box = null,

    // --- what layout leaves ---

    /// The border box: where it is in the border box of the box it is
    /// in, and how large.
    x: i32 = 0,
    y: i32 = 0,
    width: i32 = 0,
    height: i32 = 0,
    margin: Sides = .{ 0, 0, 0, 0 },
    border: Sides = .{ 0, 0, 0, 0 },
    padding: Sides = .{ 0, 0, 0, 0 },
    /// A block's lines.
    lines: ?*Lines = null,
    /// Where its first line's baseline is from the top of its border
    /// box, and its last's; null without a line.
    first_baseline: ?i32 = null,
    last_baseline: ?i32 = null,
    /// An orthogonal flow's first and last baselines, which it has none
    /// of across its parent's lines (`frame.layoutFramed`): from its
    /// border box's block-start side, in its own frame - what a column
    /// flex container's items align by (since 1.73).
    own_baselines: [2]?i32 = .{ null, null },
    /// What a MathML box draws besides its text and its CSS paint: bars,
    /// glyphs of an operator stretched (`math/marks.zig`, since 1.53).
    marks: []const math_marks.Mark = &.{},
    /// A table box's grid as laid out (`table.zig`); a cell's place in
    /// it.
    grid: ?*Grid = null,
    cell: Cell = .{},
    /// A scroll container's state, kept across layouts by its element
    /// (`Page.scrolls`).
    scroll: ?*Scroll = null,
    /// A box positioned `sticky`: how it is held in its scroll
    /// container as that is scrolled (`Sticky`).
    sticky: ?*Sticky = null,
    /// A block whose lines a `line-clamp` cuts: how many of them are
    /// shown, and what ends the last of those (`block-ellipsis`), null
    /// for nothing.
    clamp_lines: u32 = std.math.maxInt(u32),
    clamp_ellipsis: ?[]const u8 = null,
    /// A block whose line `-webkit-line-clamp` clamps at, as Chrome 158
    /// does (`flow.WebkitClamp`): that line, counted from 1, ends with
    /// `clamp_ellipsis`, and all its lines are shown (since 1.56).
    clamp_mark: u32 = std.math.maxInt(u32),
    /// A flex or grid item's last layout, given again where it is laid
    /// out once more within the same before anything in it is laid out
    /// otherwise (`flow.layoutBlock`); in the layout's pool.
    laid: ?*@import("flow.zig").Laid = null,
    /// Its least and greatest content widths as this layout found them
    /// last, and what they were found within (`flow.intrinsic`); in the
    /// layout's pool.
    sizes: ?*@import("flow.zig").KeptSizes = null,
    /// Whether it, or anything in it, takes a percentage of a height or
    /// fills one (`flow.heightsFree`): found the first time it is asked.
    heights: Heights = .unknown,
    /// A ruby annotation grown to its font's content area (`ruby.zig`'s
    /// `toContentArea`): by how much on its over side and its under
    /// side, which its emphasis marks' reach leaves out, as the
    /// annotations stacked past it do (since 1.64).
    grown: [2]i32 = .{ 0, 0 },
    /// A float the columns of a multi-column container push whole to
    /// the next column, as that container is laid out again: where its
    /// border box's top is placed - down that container's border box,
    /// the formatting context it is in -, or, below zero, how much
    /// further down than the flow puts it - in a formatting context in
    /// that one's flow -, as Blink lays it out in the next fragmentainer,
    /// the flow beside it not shunning it in the column before
    /// (`columns.Pusher.pushFloat`, `flow.putFloat`; since 1.69); 0 for
    /// any other, and once the container is laid out.
    pushed: i32 = 0,
    /// A spanner (`column-span: all`): how far its top margin edge is
    /// below where what the column set before it holds ends - the
    /// margins at the end of that set's flow, which collapse with none of
    /// its own (`flow.zig`) -: the columns are balanced with them, but
    /// they need not fit a column, as Chrome 159 truncates them at the
    /// end of one (`columns.Set.endsOf`; since 1.70). 0 for any other.
    trailing: i32 = 0,
    /// A multi-column container's columns as laid out (`columns.zig`):
    /// where the pieces of its flow are shown, and its rules; null where
    /// it holds nothing.
    multicol: ?*Multicol = null,
    /// A grid, flex or multi-column container's gap decorations as laid
    /// out (`gaps.zig`, since 1.72): in its border box, in the order they
    /// are painted; in the layout's pool.
    gap_rules: []GapRule = &.{},
    /// A drawn `<foreignObject>`'s box (since 1.59): where it is in the
    /// `<svg>` it is drawn in (`Foreign`); null for any other box.
    foreign: ?*Foreign = null,
    /// An `<svg>`'s replaced box that holds drawn `<foreignObject>`s
    /// (since 1.59): what it draws, in SVG's order (`SvgItem`) - in
    /// place of `picture`, which is its whole file then, its natural
    /// size. Empty for any other box.
    svg_items: []const SvgItem = &.{},
    /// An inline `<svg>`'s replaced box (since 1.62): its graphics as
    /// the pointer finds them, kept by the page's pictures while a box
    /// has it (`pictures.SvgHit`); null for any other box.
    svg_hit: ?*pictures.SvgHit = null,
    /// A box positioned absolutely: the styles of its
    /// `position-try-fallbacks`' options (`build.tryStyles`, since 1.72),
    /// which the layout tries in turn where it overflows (`anchor.zig`).
    try_styles: []const *const css.Style = &.{},
    /// A scroll container's bars' parts' styles where an author rule
    /// names its `::-webkit-scrollbar` (`custom_bars.entered`, since
    /// 1.79): its bars drawn, laid out and found as Blink's
    /// `CustomScrollbar`; the root's the viewport's. Null for the
    /// system's bars.
    custom_bars: ?*const @import("custom_bars.zig").Custom = null,
    /// Where it is in the tree, as the layout that asked for an anchor
    /// last counted the boxes (`anchor.Map`).
    order: u32 = 0,
    /// Not drawn, nor anything in it: its `position-visibility` hides it
    /// (`anchor.zig`, since 1.72).
    anchor_hidden: bool = false,

    pub fn append(parent: *Box, child: *Box) void {
        child.parent = parent;
        child.next = null;
        if (parent.last) |l| l.next = child else parent.first = child;
        parent.last = child;
    }

    /// `child` put in after `after`; at the end where `after` is not
    /// one of its children.
    pub fn insertAfter(parent: *Box, child: *Box, after: *Box) void {
        if (after.parent != parent) return parent.append(child);
        child.parent = parent;
        child.next = after.next;
        after.next = child;
        if (parent.last == after) parent.last = child;
    }

    /// `child` put in before `before`; at the end where `before` is not
    /// one of its children.
    pub fn insertBefore(parent: *Box, child: *Box, before: *Box) void {
        if (before.parent != parent) return parent.append(child);
        child.parent = parent;
        child.next = before;
        if (parent.first == before) {
            parent.first = child;
            return;
        }
        var at = parent.first;
        while (at) |c| : (at = c.next) {
            if (c.next == before) {
                c.next = child;
                return;
            }
        }
    }

    pub fn isBlockLevel(box: *const Box) bool {
        return box.kind == .block;
    }

    pub fn isInlineLevel(box: *const Box) bool {
        return box.kind != .block;
    }

    /// The width of its content box.
    pub fn contentWidth(box: *const Box) i32 {
        return box.width -| box.border[left] -| box.border[right] -| box.padding[left] -| box.padding[right];
    }

    pub fn contentHeight(box: *const Box) i32 {
        return box.height -| box.border[top] -| box.border[bottom] -| box.padding[top] -| box.padding[bottom];
    }

    /// A scroll container's scrollport: its padding box less its bars,
    /// x, y, width and height from the top left of its border box - a
    /// fieldset's below its rendered legend, the anonymous box its
    /// content is in, which Chrome 158 scrolls (`legendCut`; since
    /// 1.55) -; the padding box for any other box.
    pub fn scrollport(box: *const Box) [4]i32 {
        var x = box.border[left];
        var y = box.border[top];
        var w = box.width - box.border[left] - box.border[right];
        var h = box.height - box.border[top] - box.border[bottom];
        if (box.scroll) |s| {
            if (s.bar_left) x += s.bar_v;
            w -= s.bar_v;
            h -= s.bar_h;
            if (legendCut(box)) |cut| switch (cut.side) {
                top => {
                    y +|= cut.depth;
                    h -|= cut.depth;
                },
                right => w -|= cut.depth,
                left => {
                    x +|= cut.depth;
                    w -|= cut.depth;
                },
                else => {},
            };
        }
        return .{ x, y, @max(0, w), @max(0, h) };
    }
};

/// A drawn `<foreignObject>` (SVG 2's 13.4, since 1.59), as Chrome 158
/// draws one: its box a block box, a flow root, a stacking context and
/// the containing block of what is positioned absolutely or fixed in
/// it, laid out as a block flow whatever its `display`, its border box
/// its `width` by `height` in user units whatever its `box-sizing`, its
/// `position`, `float` and margins of no effect. It is a child of the
/// replaced box of the `<svg>` it is drawn in (`svg`), the only kind of
/// child such a box has, placed at that box's content box's corner and
/// drawn from there through `matrix`; its `transform` is in `matrix`,
/// not had again from its style. Its box's style is the element's, but
/// for what it is laid out as - a flow root, static, not floated, no
/// size container - and the `text-decoration` lines of its svg and of
/// the SVG elements between, which Chrome draws on what it holds
/// (`build.foreignStyle`); the element's record keeps the element's own.
pub const Foreign = struct {
    /// The `<svg>` element's replaced box it is drawn in, its parent.
    svg: *Box,
    /// The SVG elements between that `<svg>` and the `<foreignObject>`,
    /// outermost first, as they were styled: what places it
    /// (`svg_space.place`). In the builder's pool.
    chain: []const SvgAncestor = &.{},
    /// From its own space - CSS pixels, its border box's top left corner
    /// at 0, 0, as its content is laid out - to the svg's content box, in
    /// pixels from that box's top left corner: the svg's `viewBox` and
    /// `preserveAspectRatio`, each nested `<svg>`'s viewport, the
    /// transforms of the elements it is in and its own, then its `x`
    /// and `y`. Set as it is laid out.
    matrix: vector.Matrix = .{},
    /// The viewports past its own border box that cut it off - each
    /// nested `<svg>`'s whose `overflow` is not visible -, outermost
    /// first; not the outer svg's content box, which its box's style
    /// cuts off. Set as it is laid out, in the layout's pool.
    clips: []const SvgClip = &.{},
    /// The styles its box was given as the page was styled again
    /// (`restyle.zig`, since 1.61), and what each was made of: given
    /// again where its element, its svg and `chain` are styled as they
    /// were for one, a pointer going back and forth over it not making
    /// one each time. In the builder's pool.
    made: [2]ForeignMade = .{ .{}, .{} },
    /// Whether its style has the geometry properties (`Builder.
    /// svg_geometry`, since 1.79): its `x` and `y` are its style's
    /// (`svg_space.place`).
    geometry: bool = false,
};

/// A drawn `<foreignObject>`'s box's style (`Foreign.made`) and what it
/// was made of: its element's own style, its svg's, the SVG elements
/// between as they were styled (since 1.61).
pub const ForeignMade = struct {
    style: ?*const css.Style = null,
    own: ?*const css.Style = null,
    svg: ?*const css.Style = null,
    chain: []const SvgAncestor = &.{},
};

/// An SVG element a `<foreignObject>` is in, as it was styled.
pub const SvgAncestor = struct {
    node: *const Node,
    style: *const css.Style,
};

/// A rectangle a drawn `<foreignObject>` is cut off at: `rect` - x, y,
/// width, height - in its own coordinates, put into the svg's content
/// box, in pixels from its top left corner, by `matrix`.
pub const SvgClip = struct {
    matrix: vector.Matrix,
    rect: [4]f32,
};

/// What an `<svg>` that holds drawn `<foreignObject>`s draws, one after
/// the other (since 1.59): stretches of its graphics, its
/// foreignObjects' boxes between them, and around those of them an
/// element of it holds, that element's group effects.
pub const SvgItem = union(enum) {
    /// The SVG file with only the graphics of one stretch of its
    /// document order drawn - between two foreignObjects, or before the
    /// first or after the last of them, or where a group of `open`
    /// begins or ends -, drawn as the svg's picture is, in its content
    /// box; a stretch that draws nothing has none.
    slice: *const pictures.Picture,
    /// A drawn `<foreignObject>`'s box, one of the svg's children.
    foreign: *Box,
    /// An SVG element that holds a foreignObject, and is less opaque,
    /// blended (`mix-blend-mode`) or isolated, or clipped, masked or
    /// filtered as the page draws it - or such a foreignObject (since
    /// 1.61): what follows up to its `close` drawn as one group with
    /// those, as a box's is (`SvgGroup`). The slices have none of them
    /// for it.
    open: SvgGroup,
    close,
};

/// An SVG element's group effects the page draws around what it draws
/// of it (`SvgItem.open`; `inline_svg.Svg.Group`).
pub const SvgGroup = struct {
    /// The element's own style.
    style: *const css.Style,
    /// What of it shows where it clips or masks, or its filter's region
    /// cuts it: a picture drawn as the svg's is, its alpha the mask of
    /// the group. Null for none.
    coverage: ?*const pictures.Picture = null,
    /// The coverage is its clip alone: what the pointer finds in what it
    /// draws is cut by it too.
    clips: bool = false,
    /// Its `filter` list is run by the page, a `<filter>` as its
    /// primitives (`svg_filter`).
    filter: bool = false,
    /// A foreignObject's own: its box draws its opacity, blending and
    /// isolation, and its filter functions.
    foreign_object: bool = false,
    /// A foreignObject's box it is or holds, and the element's place
    /// among the SVG elements that one is in (`Foreign.chain`): where
    /// its user space is (`svg_space.userSpace`). Null: none made.
    foreign: ?*Box = null,
    depth: u32 = 0,
    /// The filter primitives walked, as they were styled. In the
    /// builder's pool.
    styled: []const SvgAncestor = &.{},
};

/// The filter primitives' styles the groups of an svg's items keep
/// (`SvgGroup.styled`, one list for them all); empty for none.
pub fn styledOf(items: []const SvgItem) []const SvgAncestor {
    for (items) |item| switch (item) {
        .open => |g| return g.styled,
        else => {},
    };
    return &.{};
}

/// Whether two lists of styled elements name the same elements styled
/// the same.
pub fn sameStyled(a: []const SvgAncestor, b: []const SvgAncestor) bool {
    if (a.len != b.len) return false;
    for (a, b) |x, y| {
        if (x.node != y.node or x.style != y.style) return false;
    }
    return true;
}

/// Where a fieldset's content is cut off below its rendered legend
/// (`Flags.legend`), as Chrome 158 puts it in an anonymous box there:
/// the physical side its block-start border is on - the top, the right
/// in `vertical-rl` and `sideways-rl`, the left in `vertical-lr` and
/// `sideways-lr` - and how far past that border the legend reaches where
/// it stands - in the middle of a border thicker than it -, its margin
/// after it with it (`flow.legendPush`, on the sides the layout is
/// settled on); null for a box that is no fieldset or has no rendered
/// legend. Since 1.55.
pub const LegendCut = struct { side: usize, depth: i32 };

pub fn legendCut(box: *const Box) ?LegendCut {
    const n = box.node orelse return null;
    if (!tree.isHtml(n, .fieldset)) return null;
    var c = box.first;
    const lg = while (c) |x| : (c = x.next) {
        if (x.flags.legend) break x;
    } else return null;
    const side: usize, const size: i32, const margin: i32 = switch (box.style.text.writing_mode) {
        .horizontal_tb => .{ top, lg.height, lg.margin[bottom] },
        .vertical_rl, .sideways_rl => .{ right, lg.width, lg.margin[left] },
        .vertical_lr, .sideways_lr => .{ left, lg.width, lg.margin[right] },
    };
    const b = box.border[side];
    const at: i32 = if (b > size) @divTrunc(b -| size, 2) else 0;
    return .{ .side = side, .depth = @max(0, at +| size +| margin -| b) };
}

/// A font as the layout keeps it: the seam's, and its measures.
pub const Face = struct {
    font: *anyopaque,
    metrics: seam.Metrics,
    /// The em, in 64ths.
    size: i32,
    /// `line-height: normal` where it is not its metrics' (64ths; 0 for
    /// theirs): a face `text-fit` scales its font's at the size it was
    /// laid out at, scaled (`flow.Layout.face`, since 1.73).
    normal: i32 = 0,
    /// For such a face: the face it scales, and by how much.
    fit_from: ?*const Face = null,
    fit: f32 = 1,
    /// The features it was opened with, where they are not its font
    /// group's own (`flow.Layout.variant`): kept while it is open, as the
    /// seam may read them as long. Since 1.34.
    features: []css.FeatureSetting = &.{},
};

/// The lines of a block whose children are inline, and the text they
/// are cut from: the text of all its inline content, white space
/// collapsed as CSS Text says, one string (`text`), each item of the
/// content a range of it or a mark in it.
/// A multi-column container's content as it is shown (`Box.multicol`):
/// laid out as one flow as wide as a column, then cut into pieces - its
/// columns, and the boxes spanning them - each shown moved to its place.
pub const Multicol = struct {
    pieces: []Piece = &.{},
    rules: []Rule = &.{},
    /// Its flow runs across the page, its pieces bands of it from left
    /// to right - from right to left where `back` -: a container laid out
    /// in a vertical frame, put back (`frame.settle`, since 1.38).
    across: bool = false,
    back: bool = false,
    /// A column of it is higher than its columns are: what cannot break
    /// in it - a fieldset's rendered legend - shown past it whole, the
    /// next column beginning below it (since 1.55). What is positioned
    /// absolutely in its flow is then broken by the columns' height
    /// alone (`Piece.height`), as Chrome 158 breaks it.
    overflows: bool = false,
    /// The stretches of the boxes broken across its columns that are
    /// none of them (`Gap`, since 1.56).
    gaps: []Gap = &.{},
    /// The boxes in its flow positioned relatively and how far down that
    /// moves them (`Rel`), by their address: its flow broken where they
    /// are without it, as Blink fragments a flow before it offsets what
    /// is in it - each shown in the piece of the flow it is in so, moved
    /// from there (`relDown`; since 1.71's review).
    rel: []Rel = &.{},
    /// The tables' header and footer row groups shown again in its
    /// columns (`Repeat`, since 1.74).
    repeats: []Repeat = &.{},

    /// Where along its flow a box from (`x`, `y`) in its border box,
    /// `width` wide, begins: its top - where the flow runs across, its
    /// left, or its right where the flow runs right to left.
    pub fn startOf(m: *const Multicol, x: i32, y: i32, width: i32) i32 {
        if (!m.across) return y;
        return if (m.back) x +| @max(width, 1) - 1 else x;
    }

    /// Whether a piece's band of the flow, the first reaching back and
    /// the last on without end, holds anything of what reaches from `a`
    /// to `b` along it.
    pub fn bandHolds(m: *const Multicol, i: usize, a: i32, b: i32) bool {
        const far = std.math.maxInt(i32);
        const p = m.pieces[i];
        const first = i == 0;
        const last = i + 1 == m.pieces.len;
        const lo = if ((if (m.back) last else first)) -far else p.top;
        const hi = if ((if (m.back) first else last)) far else p.bottom;
        return a < hi and b > lo;
    }
};

/// A box positioned relatively in a multi-column container's flow - not
/// in one in that flow, which has its own - and how far down its offset,
/// and those of the inline boxes it was put out of, move it
/// (`Multicol.rel`, `columns.zig`'s `unshift`).
pub const Rel = struct { box: *const Box, dy: i32 };

/// How far down the boxes positioned relatively in the flow of the
/// multi-column container `container`, whose columns are `m` - `b` and
/// those around it below `container` -, move `b` from where the flow
/// put it (`Multicol.rel`): what is taken off where it is to find the
/// piece of the flow it is shown in (`shiftOf`), as Chrome 159 shows
/// it in the column the flow put it in, moved from there (since 1.71's
/// review). 0 where its flow runs across.
pub fn relDown(m: *const Multicol, container: *const Box, b: *const Box) i32 {
    if (m.rel.len == 0 or m.across) return 0;
    var dy: i32 = 0;
    var at: ?*const Box = b;
    while (at) |a| : (at = a.parent) {
        if (a == container) break;
        if (!a.flags.positioned and a.split_from == null) continue;
        var lo: usize = 0;
        var hi: usize = m.rel.len;
        while (lo < hi) {
            const mid = lo + (hi - lo) / 2;
            const r = m.rel[mid];
            if (r.box == a) {
                dy +|= r.dy;
                break;
            }
            if (@intFromPtr(r.box) < @intFromPtr(a)) lo = mid + 1 else hi = mid;
        }
    }
    return dy;
}

/// A stretch of a multi-column container's flow, from `top` to `bottom`
/// down its border box, inside a box broken across its columns that is
/// none of it: from where what it holds ends, at a break before its
/// block-end border and padding, to the next column's top - the strut
/// the break puts in it -, as Chrome 158's fragment of the box ends
/// where its content does there (since 1.56). Neither painted nor in
/// the box's rectangle.
pub const Gap = struct { box: *const Box, top: i32, bottom: i32 };

/// A table's header or footer row group shown again in a column of a
/// multi-column container that breaks the table (`Multicol.repeats`):
/// its border box's top `y` down the container's flow there, as Chrome
/// 159 repeats a `table-header-group` or `table-footer-group` that
/// avoids breaks inside (`break-inside: avoid`) in each fragment of its
/// table (`columns.zig`'s `Pusher`; since 1.74) - in no piece, above
/// them all, where its table's first break decided not to.
pub const Repeat = struct { box: *const Box, y: i32 };

/// A piece of a multi-column container's flow, from `top` to `bottom`
/// down its border box - across it, from its left, where the flow runs
/// across (`Multicol.across`) -: shown moved across by `dx` and down by
/// `dy`, a column's from `left` - in its border box too - `width` across
/// - down, where the flow runs across -, a spanner's across its content
/// box.
pub const Piece = struct {
    top: i32,
    bottom: i32,
    dx: i32,
    dy: i32,
    left: i32,
    width: i32,
    /// A column's: how high the columns of its set are, and how far
    /// across the next column is shown - what is positioned absolutely
    /// is broken by these alone where a column is higher
    /// (`Multicol.overflows`; since 1.55). 0 for a spanner, and where
    /// the flow runs across.
    height: i32 = 0,
    step: i32 = 0,
};

/// A column rule (`column-rule`) between two columns: its rectangle in
/// the container's border box.
pub const Rule = struct { x: i32, y: i32, width: i32, height: i32 };

/// A row of a multi-column container's columns as laid out, for the
/// rules in its gaps (`gaps.ofMulticol`, since 1.72): from `y` down,
/// `height` high, in the column set `set`; `count` columns `width` wide
/// a `gap` apart across `room` from `x0` - from its right where `rtl` -,
/// the first `used` of them holding its flow; `given`: its
/// `column-count` is not `auto`; `continues`: a multi-column container
/// it is in breaks it, its columns going on in the next row - no gap
/// between them.
pub const ColumnRow = struct {
    y: i32,
    height: i32,
    set: u32,
    used: u32,
    count: u32,
    given: bool,
    x0: i32,
    room: i32,
    width: i32,
    gap: i32,
    rtl: bool,
    continues: bool = false,
};

/// A rule in a gap of a grid, flex or multi-column container (CSS Gap
/// Decorations 1, `gaps.zig`; since 1.72): its rectangle in the
/// container's border box, its style and colour, and whether it runs
/// `down` the page - its width then across it.
pub const GapRule = struct {
    x: i32,
    y: i32,
    width: i32,
    height: i32,
    style: css.BorderStyle,
    colour: css.Colour,
    down: bool,
    /// How far its gap reaches beyond it across it, before and after:
    /// what a break of the flow splits, or comes right after, which
    /// takes a rule across the flow away (`columns.breakGapRules`). 0
    /// for a frame turned.
    gap_before: i32 = 0,
    gap_after: i32 = 0,
};

/// The piece a place (`x`, `y`) in a multi-column container's flow is
/// in - `y` down it, or `x` across it where it runs across
/// (`Multicol.across`); the first or the last where it is before or after
/// them all -, as how far it is shown moved: across and down.
pub fn shiftOf(m: *const Multicol, x: i32, y: i32) [2]i32 {
    if (m.pieces.len == 0) return .{ 0, 0 };
    const at = if (m.across) x else y;
    for (m.pieces) |p| {
        if (if (m.back) at >= p.top else at < p.bottom) return .{ p.dx, p.dy };
    }
    const last = m.pieces[m.pieces.len - 1];
    return .{ last.dx, last.dy };
}

/// Where a box of no height at (`x`, `y`) in a multi-column container's
/// flow is shown (`shiftOf`), as Chrome 159 places one at a break - as
/// it is shown there (`EmptyAt`, `columns.emptyShown`): in a column that
/// holds nothing else, at its top - the break taken before it -; else at
/// the end of the column that ends there, not at the top of the next, as
/// Blink keeps what ends no lower than a column's end in it - not in a
/// spanner's piece that begins there (since 1.70).
pub fn shiftOfEmpty(m: *const Multicol, x: i32, y: i32, at: EmptyAt) [2]i32 {
    if (m.across or m.pieces.len == 0) return shiftOf(m, x, y);
    const p = m.pieces[pieceOfEmpty(m, y, at)];
    return .{ p.dx, p.dy };
}

/// Where a box of no height is shown where a column ends (`shiftOfEmpty`;
/// since 1.70's review): at its `end`; at the top of the `next` - a
/// column that begins there, else the piece after it -; or in the piece
/// its place is `in`, a spanner's for one in a spanner.
pub const EmptyAt = enum { end, next, in };

/// The piece a box of no height at `y` down a multi-column container's
/// flow - which runs down it - is shown in (`shiftOfEmpty`), by its
/// place in the pieces: what `paint.zig` paints its outline in (since
/// 1.70's review).
pub fn pieceOfEmpty(m: *const Multicol, y: i32, at: EmptyAt) usize {
    switch (at) {
        .end => {
            for (m.pieces, 0..) |p, i| {
                if (p.height > 0 and p.top == y and p.bottom == y) return i;
            }
            for (m.pieces, 0..) |p, i| {
                if (p.height > 0 and p.top < y and p.bottom == y) return i;
            }
        },
        .next => for (m.pieces, 0..) |p, i| {
            if (p.height > 0 and p.top == y) return i;
        },
        .in => {},
    }
    return pieceAt(m, y);
}

/// The piece `y` down a multi-column container's flow - which runs down
/// it - is in (`shiftOf`), by its place in the pieces.
fn pieceAt(m: *const Multicol, y: i32) usize {
    for (m.pieces, 0..) |p, i| {
        if (y < p.bottom) return i;
    }
    return m.pieces.len -| 1;
}

/// Whether the part of a box from `a` to `b` down a multi-column
/// container's flow is none of the piece `p` though it reaches over it:
/// a spanner's, which a box that holds the spanner has no fragment of,
/// as Chrome 159 joins its fragments (since 1.70).
pub fn passesOver(p: Piece, a: i32, b: i32) bool {
    return p.height == 0 and (a < p.top or b > p.bottom);
}

/// The piece a point shown at (`x`, `y`) in a multi-column container's
/// border box is in, or the nearest, as how far it is shown moved: what
/// is subtracted to have where in the flow it is. Of those whose band
/// it is in along the flow - the first reaching back and the last on
/// without end, as they are painted (`paint.bandOf`) -, where there are
/// any (since 1.56): not a later piece's for a point above the
/// container, as Chrome 158 finds none of its fragments there.
pub fn shiftAt(m: *const Multicol, x: i32, y: i32) [2]i32 {
    var best: ?Piece = null;
    var best_far: i64 = std.math.maxInt(i64);
    // Along the flow and across it.
    const a = if (m.across) x else y;
    const c = if (m.across) y else x;
    for (m.pieces, 0..) |p, i| {
        const o = if (m.across) p.dx else p.dy;
        const first = i == 0;
        const last = i + 1 == m.pieces.len;
        const lo = if (if (m.back) last else first) std.math.minInt(i32) else p.top +| o;
        const hi = if (if (m.back) first else last) std.math.maxInt(i32) else p.bottom +| o;
        if (a < lo or a >= hi or p.bottom <= p.top) continue;
        const far: i64 = if (c < p.left) p.left -| c else if (c >= p.left +| p.width) c -| (p.left +| p.width) +| 1 else 0;
        if (far < best_far) {
            best_far = far;
            best = p;
        }
    }
    if (best) |p| return .{ p.dx, p.dy };
    for (m.pieces) |p| {
        const t = p.top +| (if (m.across) p.dx else p.dy);
        const b = p.bottom +| (if (m.across) p.dx else p.dy);
        const far_y: i64 = if (a < t) t -| a else if (a >= b) a -| b +| 1 else 0;
        const far_x: i64 = if (c < p.left) p.left -| c else if (c >= p.left +| p.width) c -| (p.left +| p.width) +| 1 else 0;
        const far = far_x + far_y * 4;
        if (far < best_far) {
            best_far = far;
            best = p;
        }
    }
    const p = best orelse return .{ 0, 0 };
    return .{ p.dx, p.dy };
}

pub const Lines = struct {
    /// The block's text, and after it the hyphens its lines broken at
    /// soft hyphens end with (`Fragment.hyphen`).
    text: []const u8 = "",
    items: []Item = &.{},
    lines: []Line = &.{},
    fragments: []Fragment = &.{},
    /// The characters `text-transform` made other than one character of
    /// their own length, in the order of the text.
    anchors: []const Anchor = &.{},
    /// Where in `text` its `text-overflow` string is, its line breaks
    /// spaces (`line.overflowString`); empty for none such (since 1.76).
    mark: [2]u32 = .{ 0, 0 },
    /// The frame its lines were laid out in, once they are put back
    /// (`frame.zig`): a vertical one for lines set down columns (row
    /// 17's part C2, since 1.29).
    frame: Frame = .horizontal,
};

/// A character of a text's source that `text-transform` put in the
/// block's text as more characters, or as one of another length: `ß`
/// as `SS`, `a` as `ａ`. From `source` to `source_end` in its box's text,
/// from `start` to `end` in the block's.
pub const Anchor = struct {
    source: u32,
    source_end: u32,
    start: u32,
    end: u32,
};

pub const ItemKind = enum(u8) {
    /// A run of text in one box's font: `start` to `end` of the text.
    text,
    /// An inline box begins, and ends.
    open,
    close,
    /// An atomic box: an inline block.
    atomic,
    /// A forced break.
    line_break,
    /// A box out of the flow where it stands in the content: a float,
    /// placed beside the lines, or one positioned absolutely, whose
    /// static position is where it stands. It takes no room on the line.
    out,
};

pub const Item = struct {
    kind: ItemKind,
    box: *Box,
    /// The style it was laid out in: its box's, or the box's `line` on
    /// a block's first formatted line.
    style: *const css.Style,
    start: u32 = 0,
    end: u32 = 0,
    face: ?*const Face = null,
    /// What it takes across besides its text: an inline box's margin,
    /// border and padding on the side it begins or ends at; an atomic
    /// box's margin box.
    width: i32 = 0,
    /// A text's: the byte of its box's text it begins at, and whether a
    /// space before it had been put in, so that its white space can be
    /// collapsed again to find where a place in it came from.
    source: u32 = 0,
    after_space: bool = false,
};

pub const Line = struct {
    /// The line box's top, from the top of the block's content box, its
    /// height, and its baseline from its top.
    ///
    /// In a block whose frame is vertical, once put back (`frame.zig`):
    /// the line box runs down the whole content box - `top` 0, `height`
    /// the content box's -, `x` and `width` are where it is across it,
    /// and `baseline` is where across it its baseline is - the column's
    /// middle line, or the turned alphabetic baseline of a sideways one
    /// -, from the content box's left (since 1.29). Its fragments'
    /// places are from the content box's top left.
    top: i32 = 0,
    height: i32 = 0,
    baseline: i32 = 0,
    x: i32 = 0,
    width: i32 = 0,
    /// Its fragments: `count` from `first`.
    first: u32 = 0,
    count: u32 = 0,
    /// It reads from right to left - its paragraph does: its start is
    /// its right, and a mark `text-overflow` or `block-ellipsis` ends it
    /// with goes at its left.
    rtl: bool = false,
    /// How much of its height its ruby annotations add, where they reach
    /// past what else is on it: what Blink leaves out of a line box's
    /// size, as a cue's step is measured (`cues.zig`). Since 1.61.
    annotation_room: i32 = 0,
    /// How far floats beside it keep its room from the content box's
    /// right, across: where `text-overflow` and `block-ellipsis` cut it
    /// (`paint.cutIn`, since 1.76).
    end_inset: i32 = 0,
};

/// The zero width joiner a piece of text whose letters join the text
/// beside it (`Fragment.join_before`, `join_after`) is measured and
/// drawn with on that side: it takes no room, and gives the letters
/// there their joined forms (since 1.57).
pub const zwj = "\u{200D}";

/// `text` with a zero width joiner before it where `before`, and where
/// `after` after its last character but the controls it ends with - a
/// soft hyphen, a mark of direction, which make clusters of their own -
/// so that the joiner is of the cluster of the letter it joins and is
/// shaped in that letter's font: into `room` where it fits, else into
/// memory of `memory`'s (`owned` set then); null without the memory.
/// Since 1.57.
pub fn joinedText(memory: Memory, text: []const u8, before: bool, after: bool, room: []u8, owned: *bool) ?[]u8 {
    owned.* = false;
    const length = text.len + (if (before) zwj.len else 0) + (if (after) zwj.len else 0);
    const out = if (length <= room.len) room[0..length] else memory.alloc(u8, length) orelse return null;
    owned.* = length > room.len;
    // Where the joiner after goes: before the controls at the end.
    var tail = text.len;
    if (after) {
        while (tail > 0) {
            const last = utf8.readLast(text[0..tail]);
            if (!endControl(last.char)) break;
            tail -= last.length;
        }
    }
    var at: usize = 0;
    if (before) {
        @memcpy(out[0..zwj.len], zwj);
        at = zwj.len;
    }
    @memcpy(out[at..][0..tail], text[0..tail]);
    at += tail;
    if (after) {
        @memcpy(out[at..][0..zwj.len], zwj);
        at += zwj.len;
    }
    @memcpy(out[at..][0 .. text.len - tail], text[tail..]);
    return out;
}

/// A format character a cluster of its own is made of, that a text may
/// end with after the letter a joiner goes after (`joinedText`): the
/// soft hyphen, the zero width space, the marks and controls of
/// direction, the word joiner and its kin, the byte order mark.
fn endControl(char: u32) bool {
    return switch (char) {
        0xAD, 0x200B, 0x200E, 0x200F, 0x202A...0x202E, 0x2060...0x2064, 0x2066...0x2069, 0xFEFF => true,
        else => false,
    };
}

pub const FragmentKind = enum(u8) {
    /// A piece of text: `start` to `end` of the text.
    text,
    /// The part of an inline box on the line: its border box there.
    box,
    /// An atomic box placed: its border box.
    atomic,
    /// Where a box out of the flow stands on the line (`ItemKind.out`):
    /// `x` and `y` the top left of where it would have been, its own
    /// place elsewhere.
    out,
};

pub const Fragment = struct {
    kind: FragmentKind,
    item: u32,
    /// From the left of the block's content box and the top of the
    /// line: a text's left and its baseline; a box's border box's left
    /// and top.
    x: i32 = 0,
    y: i32 = 0,
    width: i32 = 0,
    height: i32 = 0,
    start: u32 = 0,
    end: u32 = 0,
    /// The word spacing a justified line adds to the text's own, in
    /// 64ths.
    word_spacing: i32 = 0,
    /// A box's part: the box begins on this line, and ends on it.
    has_start: bool = true,
    has_end: bool = true,
    /// A box's part has the margin, border and padding of the box's left
    /// side, and of its right side (CSS 2's 8.6): an inline box from left
    /// to right has its start side - its left - on the line it begins
    /// on and its end side on the line it ends on, one from right to
    /// left its start side, its right, where it begins; and a box that
    /// bidi cuts into parts on a line has its left side on the leftmost
    /// of them and its right on the rightmost.
    left_edge: bool = true,
    right_edge: bool = true,
    /// A piece of text's level of the bidirectional algorithm: odd for
    /// text read, and drawn, from right to left.
    level: u8 = 0,
    /// A text's piece that is a tab kept: the room it takes, with no
    /// glyph drawn.
    tab: bool = false,
    /// The hyphen a line broken at a soft hyphen ends with, its text
    /// after the block's own: of its item, but no part of its source.
    hyphen: bool = false,
    /// Spaces and tabs kept that hang at the end of a line (`pre-wrap`):
    /// drawn past its end, its inline boxes round them, but not counted
    /// in how far it reaches, nor in what it overflows, nor spread by a
    /// justified line (CSS Text 3's 4.1.3, as Chrome has it; since
    /// 1.49).
    hangs: bool = false,
    /// On the block's first formatted line, its boxes in their `line`
    /// styles.
    first_line: bool = false,
    /// A piece of text whose first letter joins the letter before it,
    /// and whose last joins the one after it, in a script whose letters
    /// join (`line.joinsOf`): measured and drawn with a zero width
    /// joiner on that side, so its letters keep their joined forms where
    /// an inline box's edge, a line's end or `::first-letter` cuts a
    /// word (since 1.57).
    join_before: bool = false,
    join_after: bool = false,
    /// How many bytes of the block's text before a piece of text and
    /// after it, on its line, it is shaped with (`line.Around`): the
    /// letters of its word in the texts beside it that one run of
    /// shaping takes in, as Blink shapes a run of text that an inline
    /// box's edge cuts - kerned and joined across the edge. A side shaped
    /// so needs no joiner (since 1.57).
    around_before: u8 = 0,
    around_after: u8 = 0,
    /// A text set down a column (row 17's part C2, since 1.29): the
    /// `seam.Orientation` it is set in, once its block's lines are put
    /// back (`frame.zig`); 0 for a text across. Its `x` and `width` are
    /// then the strip it takes across the column - its font's line,
    /// split about the line it stands on as the orientation splits it
    /// (`seam.Orientation.sides`) -, and `y` and `height` where it runs
    /// down the column.
    column: u8 = 0,

    /// A piece of text read from right to left.
    pub fn rtl(f: Fragment) bool {
        return f.level & 1 != 0;
    }

    /// How a text set down a column stands in it; null for one across.
    pub fn orientation(f: Fragment) ?seam.Orientation {
        return if (f.column == 0) null else @enumFromInt(f.column);
    }
};

/// How a box positioned `sticky` is held as its scroll container is
/// scrolled (CSS Position 3's 3.4): where it is in the container's
/// content, in 64ths from the top left of the container's padding box
/// with nothing scrolled, how far it may move each way before the box
/// it is in stops it, and the insets that hold it - null for `auto`.
pub const Sticky = struct {
    /// The scroll container, or null for the viewport.
    scroller: ?*const Box = null,
    /// In a box positioned `fixed` to the viewport, which its scrolling
    /// moves not: held as at no scroll (since 1.75).
    fixed: bool = false,
    x: i32 = 0,
    y: i32 = 0,
    width: i32 = 0,
    height: i32 = 0,
    /// Its containing block's content box, in the same 64ths.
    cb_x: i32 = 0,
    cb_y: i32 = 0,
    cb_width: i32 = 0,
    cb_height: i32 = 0,
    inset: [4]?i32 = .{ null, null, null, null },
};

/// Where a cell is in its table's grid, and how far it spans.
pub const Cell = struct {
    row: u32 = 0,
    column: u32 = 0,
    rows: u32 = 1,
    columns: u32 = 1,
    /// In a table whose borders collapse: its borders the halves of
    /// those on its edges, `border`.
    collapsed: bool = false,
    /// It is not shown: it begins in a collapsed row, or all its
    /// columns are collapsed.
    gone: bool = false,
    /// It spans collapsed rows or columns, and what reaches past what is
    /// left of it is cut off.
    clipped: bool = false,
    border: Sides = .{ 0, 0, 0, 0 },
    /// How far its `vertical-align` (`middle`, `bottom`) put what it
    /// holds down in it: taken back where the columns break its row, as
    /// Chrome 158 aligns nothing in a row it breaks (since 1.57).
    aligned: i32 = 0,
};

/// How the columns break a table at the line between two rows
/// (`Grid.parted`; since 1.57): not there, there, or there with a cell
/// spanning rows across it - its collapsed borders then not painted
/// again atop the next piece, as Chrome 158 paints a row it takes for
/// broken.
pub const Parted = enum(u8) { no, yes, spanned };

/// A border as the collapsing border model has it: its width in 64ths,
/// its style and its colour, 0xAARRGGBB.
pub const Border = struct {
    width: i32 = 0,
    style: css.BorderStyle = .none,
    colour: u32 = 0,
    /// Where the box it came from is in the order the borders were
    /// collapsed in - the cells in order, then the rows, the row groups,
    /// the columns, the column groups, the table -: of the edges as
    /// wide and as alike that meet, those of the lowest cover the joint
    /// (since 1.55). The edges are painted as Blink paints them: row by
    /// row, each edge down before the edge across beside it
    /// (`paint.collapsedBorders`).
    order: u32 = 0,
};

/// A table box's grid as laid out, in 64ths: where each column begins
/// across the table box's border box and how wide it is, where each row
/// begins down it and how high it is; with collapsed borders, the
/// border that won on each edge of the grid.
pub const Grid = struct {
    columns: u32 = 0,
    rows: u32 = 0,
    column_x: []i32 = &.{},
    column_width: []i32 = &.{},
    row_y: []i32 = &.{},
    row_height: []i32 = &.{},
    /// Each column's column box and column group box, where it has them.
    column_box: []?*Box = &.{},
    column_group: []?*Box = &.{},
    /// Each row's box, as laid out - none once the grid is turned onto
    /// the physical frame (`frame.zig`): where the columns break the
    /// table, its rows are found again where they were pushed
    /// (`columns.zig`; since 1.57).
    row_box: []?*Box = &.{},
    /// Where the columns break the table between two rows: `parted[r]`
    /// the line above row `r` (since 1.57), none where it is not broken.
    parted: []Parted = &.{},
    /// The borders collapsed: `across[r * columns + c]` the one above
    /// row `r` in column `c` (`rows + 1` rows of them), `down[r *
    /// (columns + 1) + c]` the one left of column `c` in row `r`.
    collapsed: bool = false,
    across: []Border = &.{},
    down: []Border = &.{},
};
