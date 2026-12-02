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

const css = @import("sdk").css;
const tree = @import("../tree.zig");
const seam = @import("seam.zig");
const pictures = @import("pictures.zig");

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

/// What a box made for an element and not of its own content is: a
/// pseudo-element's, or `alt` - the text an `<img>` shows where its
/// picture cannot be had.
pub const Pseudo = enum(u8) { none, before, after, marker, alt };

pub const Flags = packed struct(u16) {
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
    _: u6 = 0,
};

/// Four sides, physical: top, right, bottom, left.
pub const Sides = [4]i32;
pub const top = 0;
pub const right = 1;
pub const bottom = 2;
pub const left = 3;

pub const Box = struct {
    kind: Kind,
    flags: Flags = .{},
    pseudo: Pseudo = .none,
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
    /// A list item's marker, an inline box of its text, outside the
    /// children: laid out beside the item's first line, or as the first
    /// of its inline content where it is inside.
    marker: ?*Box = null,
    /// A replaced element's picture: an `<img>`'s, where it was had.
    picture: ?*const pictures.Picture = null,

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

    pub fn append(parent: *Box, child: *Box) void {
        child.parent = parent;
        child.next = null;
        if (parent.last) |l| l.next = child else parent.first = child;
        parent.last = child;
    }

    pub fn isBlockLevel(box: *const Box) bool {
        return box.kind == .block;
    }

    pub fn isInlineLevel(box: *const Box) bool {
        return box.kind != .block;
    }

    /// The width of its content box.
    pub fn contentWidth(box: *const Box) i32 {
        return box.width - box.border[left] - box.border[right] - box.padding[left] - box.padding[right];
    }

    pub fn contentHeight(box: *const Box) i32 {
        return box.height - box.border[top] - box.border[bottom] - box.padding[top] - box.padding[bottom];
    }
};

/// A font as the layout keeps it: the seam's, and its measures.
pub const Face = struct {
    font: *anyopaque,
    metrics: seam.Metrics,
    /// The em, in 64ths.
    size: i32,
};

/// The lines of a block whose children are inline, and the text they
/// are cut from: the text of all its inline content, white space
/// collapsed as CSS Text says, one string (`text`), each item of the
/// content a range of it or a mark in it.
pub const Lines = struct {
    text: []const u8 = "",
    items: []Item = &.{},
    lines: []Line = &.{},
    fragments: []Fragment = &.{},
    /// The characters `text-transform` made other than one character of
    /// their own length, in the order of the text.
    anchors: []const Anchor = &.{},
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
};

pub const Item = struct {
    kind: ItemKind,
    box: *Box,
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
    top: i32 = 0,
    height: i32 = 0,
    baseline: i32 = 0,
    /// Its fragments: `count` from `first`.
    first: u32 = 0,
    count: u32 = 0,
};

pub const FragmentKind = enum(u8) {
    /// A piece of text: `start` to `end` of the text.
    text,
    /// The part of an inline box on the line: its border box there.
    box,
    /// An atomic box placed: its border box.
    atomic,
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
    /// A box's part has its start side here, and its end side.
    has_start: bool = true,
    has_end: bool = true,
    /// A text's piece that is a tab kept: the room it takes, with no
    /// glyph drawn.
    tab: bool = false,
};
