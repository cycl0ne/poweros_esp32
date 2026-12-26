// SPDX-License-Identifier: MIT
//! A block's inline content laid out in lines (CSS 2's 9.4.2 and 10.8,
//! CSS Text 3, CSS Inline 3).
//!
//! **The content** is gathered into one text and a list of items
//! (`collect`): each run of text a range of the text, each inline box
//! its beginning and its end, each inline block a U+FFFC in the text
//! and an item, each `<br>` a forced break. White space is collapsed as
//! it goes, as CSS Text's `white-space-collapse` says, across the edges
//! of inline boxes: a space after a space is dropped, and so is one at
//! the start of a line; a line feed is a space, or, where breaks are
//! kept, a forced break. Its characters are written then as
//! `text-transform` asks (`transform.zig`): the lines break, are measured
//! and drawn as they are written. Where a character came to more
//! characters, or to one of another length, an anchor keeps where it was
//! (`box.Anchor`), so that a place in the lines is found in the source
//! again (`sourceOf`) and what was marked is copied as the source has it
//! (`Walk`).
//!
//! **Breaking.** The text's soft wrap opportunities are Unicode's (UAX
//! #14, utility's `lineBreaks`, tailored by `line-break`, `word-break`
//! and `hyphens`), none inside text that does not wrap; each inline
//! block has one before and after it. Each is as the text before it
//! has it, by its own box's style: CSS Text 3 leaves open which box's
//! decides between two, and the browsers take the one before
//! (`breaksOf`). The content is cut into units at
//! them, each measured once through the text seam - its last letter
//! and its spaces kerned with what is next to them in its item where
//! the font's measures are kerned ones, as Chrome shapes an item whole
//! (`spaceKerning`) -, and lines are filled
//! as far as they go: a unit that does not fit goes to the next line
//! with what follows it, unless nothing before it on the line could be
//! broken from it, when it overflows. A space at the end of a line hangs
//! and is not counted - but where spaces are kept and lines do not wrap
//! (`pre`), or kept to break (`break-spaces`). A soft hyphen is a place a line may break, unless
//! `hyphens` is `none`; a line broken there ends with a hyphen in the
//! soft hyphen's style, `hyphenate-character`'s - `auto` is `-`: the
//! browsers take U+2010 where the font has one, which the Go fonts do
//! not and Liberation draws as wide -, and breaks there only where the
//! hyphen leaves it in its room, if it has a place that does. A soft
//! hyphen nowhere else shows (CSS Text 3's 5.4). A line that overflows
//! so, with nowhere to break, breaks inside its word where the text lets
//! a word break (`overflow-wrap: anywhere` or `break-word`, `word-break:
//! break-word`): after the last cluster that fits whose text lets it, or
//! after the first where none fits, so a line holds a cluster at least
//! (`wordBreakOf`); `anywhere`'s breaks count for the least width too,
//! `break-word`'s do not.
//!
//! **A tab**, where white space is kept, is a unit of its own, as wide
//! as it takes to reach its next stop from where it stands on its line
//! (`Tab`, CSS Text 3's 4.2): the stops are every `tab-size` - spaces of
//! the block's font with the block's letter and word spacing, or a
//! length - from the start of the block's content, before the line is
//! put at its side, and a tab that would come nearer its stop than half
//! a `0` goes on to the next. Its width is worked out where the lines
//! are broken, the least and greatest widths are measured, and the line
//! is built; it hangs at a line's end as a space does, and is drawn as
//! nothing but the room it takes.
//!
//! **A line** is then measured exactly - the part of each text on it in
//! one piece, as graphics will draw it -, put at its side by
//! `text-align` - a justified line by the word spacing graphics adds -,
//! its first line moved by `text-indent`, and given its height: each
//! inline box's ascent and descent with half its leading on each side,
//! as Blink rounds them, put on the baseline `vertical-align` sets it
//! at, the block's own font and line height (the strut) among them. A
//! line of nothing that takes room - no text, no inline block, no break,
//! no inline box with margins, borders or paddings - has no height.
//!
//! **`text-wrap-style`**: `balance` and `pretty` break the greedy lines
//! again where they score better, as Blink breaks them (`wrapStyled`,
//! `wrap.zig`): `balance` a block's first paragraph of two to six lines
//! to lines as even as they can be, `pretty` a paragraph's last four
//! where the last would hold one short word.
//!
//! **The first formatted line** (`::first-line`): a block whose boxes
//! have a style there (`Box.line`, made by `build.zig`) has its content
//! put in twice - first all of it in those styles, for where that line
//! ends, then again: up to there in them, the rest in the boxes' own
//! (`Content.first`). An inline box open across that end is measured
//! again in its own style for the lines after it (`Later`), and the
//! first line ends where it ended the first time, inside a word where
//! that was broken (`first_end`). Its height takes the block's font in
//! its style there (`root_first`). Neither `balance` nor `pretty` breaks
//! such a block's lines again, and its least and greatest widths are
//! those of its own styles.
//!
//! **Bidirectional text** (CSS Writing Modes 3's 2.4, UAX #9): where
//! the block or an inline box in it reads from right to left, or its
//! text has a character that may, the content is put to the text seam's
//! bidirectional algorithm with the controls `unicode-bidi` asks for,
//! and each character gets its level (`resolveLevels`). A unit is of
//! one level, so a run of text on a line is too, measured and drawn in
//! its direction. Each line is then put in the order it is drawn in as
//! Blink puts it (`reorder`): an inline box's part at the level of what
//! follows it, the white space at the line's end at the paragraph's,
//! the stretches reversed from the highest level down; an inline box
//! cut into a part for each stretch of the line that holds its content
//! together, its left side on the leftmost and its right on the
//! rightmost (CSS 2's 8.6). A line is put at its side, and its indent
//! at its start side, by its paragraph's direction: the block's, or
//! each paragraph's own by its first letter of a direction where the
//! block's `unicode-bidi` is `plaintext`.
//!
//! **A language's hyphenation** (`hyphens: auto`, CSS Text 3's 5.4) is
//! the host's (`seam.Hyphenation`), for the language of the text - the
//! `lang` of the nearest element over it, else the document's
//! `content-language` -, and breaks a word as Chrome does
//! (`hyphenationOf`): only the one that overflows its line, at its last
//! place where what is before it on the line and the hyphen fit, though
//! it would fit whole on the next line. A word is the text between two
//! soft wrap opportunities, read past the spaces and the punctuation
//! that opens or quotes before it and the punctuation after it
//! (`pointsOf`); one of fewer letters than `hyphenate-limit-chars` asks
//! (5 for `auto`) is not broken, nor in English one that begins with a
//! capital as it is shown, and a hyphen leaves at least two letters
//! before it and three after it, or as many more as that asks. Each
//! text item's part of a word is hyphenated on its own, read from the
//! item's start, and broken inside the item, never where two meet; the
//! rest of a word broken begins the next line, and is hyphenated there
//! as a word of its own. Where no place fits, the word goes to the next
//! line - or, where the line has nowhere else to break, it breaks at its
//! first place, past its room, unless its text lets a word break
//! anywhere (`overflow-wrap`), which it does then. The paragraph's last
//! word is broken only where it begins its line or its text item, or
//! nothing but spaces stands before it. The line ends with the hyphen a
//! soft hyphen would show, and each piece of a word between all its
//! places, with its hyphen, counts for the least width.
//!
//! **MathML** (since 1.53): a math box is an atomic inline whose
//! baseline is its own (`math/layout.zig`), not its last line's; a
//! token's text is laid out here as a line, and `math-auto` writes an
//! `<mi>`'s one letter in its italic (`transform.zig`).
//!
//! Not yet: the quirks of line height.

const std = @import("std");
const mem = std.mem;
const css = @import("sdk").css;
const unicode = @import("sdk").unicode;
const UnicodeBase = @import("sdk").interface.unicode.UnicodeBase;
const utf8 = @import("sdk").utility.utf8;
const memory_mod = @import("../memory.zig");
const List = memory_mod.List;
const seam = @import("seam.zig");
const pictures_mod = @import("pictures.zig");
const box_mod = @import("box.zig");
const flow = @import("flow.zig");
const counters = @import("counters.zig");
const transform = @import("transform.zig");
const wrap = @import("wrap.zig");
const position = @import("position.zig");
const ruby = @import("ruby.zig");
const trim = @import("trim.zig");
const justify_mod = @import("justify.zig");
const emphasis = @import("emphasis.zig");
const letter_mod = @import("letter.zig");
const tree = @import("../tree.zig");
const flat = @import("../flat.zig");
const states = @import("../states.zig");

const Box = box_mod.Box;
const Face = box_mod.Face;
const Item = box_mod.Item;
const Layout = flow.Layout;
const Error = flow.Error;
const top = box_mod.top;
const right = box_mod.right;
const bottom = box_mod.bottom;
const left = box_mod.left;

const line_shaping = @import("line/shaping.zig");
pub const Joins = line_shaping.Joins;
pub const joinsOf = line_shaping.joinsOf;
pub const Around = line_shaping.Around;
pub const widthInLevels = line_shaping.widthInLevels;
pub const Walk = line_shaping.Walk;
pub const sourceOf = line_shaping.sourceOf;
pub const boxedAnnotation = line_shaping.boxedAnnotation;
pub const emSides = line_shaping.emSides;
pub const markEm = line_shaping.markEm;
pub const wholeUp = line_shaping.wholeUp;
pub const lineHeight = line_shaping.lineHeight;
const verticalOf = line_shaping.verticalOf;
pub const orientationIn = line_shaping.orientationIn;
pub const combinedIn = line_shaping.combinedIn;
pub const combinedFragment = line_shaping.combinedFragment;
const verticalLed = line_shaping.verticalLed;
const AutoSpace = line_shaping.AutoSpace;
const line_collect = @import("line/collect.zig");
pub const Unit = line_collect.Unit;
const Tab = line_collect.Tab;
const Pen = line_collect.Pen;
const hangAfter = line_collect.hangAfter;
const line_breaking = @import("line/breaking.zig");
pub const spacingOf = line_breaking.spacingOf;
const wraps = line_breaking.wraps;
const wordBreakingOf = line_breaking.wordBreakingOf;
const unitsOf = line_breaking.unitsOf;
const Span = line_breaking.Span;
const Indent = line_breaking.Indent;
const formatsFirst = line_breaking.formatsFirst;
const pastForced = line_breaking.pastForced;
const endFirstHyphenated = line_breaking.endFirstHyphenated;
const endsForced = line_breaking.endsForced;
const breakLines = line_breaking.breakLines;
const takes = line_breaking.takes;
const Points = line_breaking.Points;
const wordAround = line_breaking.wordAround;
const pointsOf = line_breaking.pointsOf;
const hyphenationOf = line_breaking.hyphenationOf;
const wordBreakOf = line_breaking.wordBreakOf;
const splitUnit = line_breaking.splitUnit;
const splitHyphenated = line_breaking.splitHyphenated;
const wrapStyled = line_breaking.wrapStyled;
const Fitting = line_breaking.Fitting;
const Fit = line_breaking.Fit;
const line_placing = @import("line/placing.zig");
const buildLine = line_placing.buildLine;
const alignLine = line_placing.alignLine;
const lineRtl = line_placing.lineRtl;
const takesRoom = line_placing.takesRoom;
pub const edgesOf = line_placing.edgesOf;
const trimEnds = line_placing.trimEnds;
const ignoreRoom = line_placing.ignoreRoom;
const heightOf = line_placing.heightOf;

pub const Result = struct {
    height: i32 = 0,
    /// A line takes room.
    nonempty: bool = false,
    first_baseline: i32 = 0,
    last_baseline: i32 = 0,
    /// After the last line, as Blink keeps it for what follows
    /// (`BlockEndAnnotationSpace`, since 1.63): the room its content
    /// leaves at its line box's end where positive, how far its ruby
    /// annotations reach past that end where negative (`Room`).
    end_space: i32 = 0,
};

/// How a line's ruby annotations reach past its line box - the box its
/// content without them makes -, and the room its content leaves in that
/// box, at its block-start end and at its block-end end, in 64ths: what
/// Blink lays a line out by beside the room the line before it, or the
/// paddings and margins above its block, leave (`ComputeAnnotationOverflow`,
/// `SetAnnotationOverflow`, since 1.63). `over` and `under` are how far
/// the line, as laid out, reaches past its line box at the two ends;
/// `space_over` and `space_under` the room its text's em boxes, its
/// inline blocks and its annotations leave in it there - none where an
/// annotation reaches past it. All 0 on a line laid out as before.
pub const Room = struct {
    over: i32 = 0,
    under: i32 = 0,
    space_over: i32 = 0,
    space_under: i32 = 0,
};

/// A line placed down a block from `y`, its line box where Blink puts it
/// (`InlineLayoutAlgorithm::SetAnnotationOverflow`, since 1.63): its
/// annotations' reach past its block-start end, `room.over`, taken out of
/// the room before it - `space`, what the line before it left, or for a
/// block's first line its padding and the margins collapsed above it
/// (`flow.Containing.annotation_space`) -, where that is room; where
/// that line's annotations reached past its end (`space` negative), the
/// line up into them as far as its own text leaves room. `space` is then
/// what this line leaves the next; where the next line goes from is
/// answered.
fn placeLine(ln: *box_mod.Line, room: Room, y: i32, space: *i32) i32 {
    var shift = room.over;
    if (space.* < 0 and room.space_over > 0) shift = -@min(room.space_over, -space.*);
    if (room.over > 0 and space.* > 0) shift = @max(0, room.over -| space.*);
    ln.top = y +| shift -| room.over;
    space.* = if (room.under > 0) -room.under else room.space_under;
    return ln.top +| ln.height;
}

pub const none: u32 = std.math.maxInt(u32);

/// An inline box open where the first line's content ended: its
/// measures and font past that line.
pub const Later = struct {
    item: u32,
    v: Vertical,
    face: *const Face,
};

/// How an item sits on the line: its ascent and descent with their
/// leading, and its baseline's distance below the block's.
pub const Vertical = struct {
    /// The inline box it is in (an `open` item's index), or `none` for
    /// the block's own.
    parent: u32 = none,
    ascent: i32 = 0,
    descent: i32 = 0,
    shift: i32 = 0,
    /// The font's own ascent and descent: an inline box's content area.
    font_ascent: i32 = 0,
    font_descent: i32 = 0,
    /// `vertical-align: top` or `bottom`: put on the line's edge once
    /// its height is known.
    edge: enum(u2) { no, top, bottom } = .no,
    /// How far its emphasis marks' band took its ascent and its descent
    /// past its line's (`verticalIn`): none of the line box Blink makes,
    /// the marks reaching past it as an annotation does (`Room`, since
    /// 1.63).
    marks: [2]i32 = .{ 0, 0 },
};

/// A paragraph of a block's content: from its first item to the next
/// one's, at its level of the bidirectional algorithm.
const Paragraph = struct { first: u32, level: u8 };

/// The controls a box's `unicode-bidi` puts around its content for the
/// bidirectional algorithm (CSS Writing Modes 3's 2.4.2).
pub const Controls = struct { enter: []const u8 = "", exit: []const u8 = "" };

const lre = "\u{202A}";
const rle = "\u{202B}";
pub const pdf = "\u{202C}";
pub const lro = "\u{202D}";
pub const rlo = "\u{202E}";
const lri = "\u{2066}";
const rli = "\u{2067}";
const fsi = "\u{2068}";
const pdi = "\u{2069}";

/// An inline box's controls, by its `unicode-bidi` and `direction`, as
/// Blink puts them in: `isolate-override` an isolate that is first
/// strong around an override.
pub fn controlsOf(st: *const css.Style) Controls {
    const rtl = st.text.direction == .rtl;
    return switch (st.box.unicode_bidi) {
        .normal => .{},
        .embed => .{ .enter = if (rtl) rle else lre, .exit = pdf },
        .bidi_override => .{ .enter = if (rtl) rlo else lro, .exit = pdf },
        .isolate => .{ .enter = if (rtl) rli else lri, .exit = pdi },
        .plaintext => .{ .enter = fsi, .exit = pdi },
        .isolate_override => if (rtl) .{ .enter = fsi ++ rlo, .exit = pdf ++ pdi } else .{ .enter = fsi ++ lro, .exit = pdf ++ pdi },
    };
}

/// A block's inline content gathered.
pub const Content = struct {
    l: *Layout,
    block: *Box,
    inner: flow.Containing,
    text: List(u8) = .{},
    items: List(Item) = .{},
    vertical: List(Vertical) = .{},
    /// For the least and greatest widths: inline blocks not laid out,
    /// their contributions in `least`.
    sizing: bool = false,
    least: List(i32) = .{},
    /// The last character put in was a space that collapses, or nothing
    /// has been: a collapsible space now is dropped.
    after_space: bool = true,
    /// The open inline boxes: their `open` items.
    stack: List(u32) = .{},
    root: Vertical = .{},
    block_face: *const Face = undefined,
    /// The characters `text-transform` wrote otherwise.
    anchors: List(box_mod.Anchor) = .{},
    /// Where in the text the words go on from: after the last forced
    /// break.
    word_start: u32 = 0,
    /// What the lines show past the text: the hyphens of lines broken at
    /// soft hyphens, put after it in `Lines.text`.
    after: List(u8) = .{},
    /// A word was broken inside to fit (`splitUnit`): its lines are not
    /// broken again for `text-wrap-style`.
    split: bool = false,
    /// Text in it is in `hyphens: auto` and the layout has hyphenation:
    /// a word that overflows its line may be broken with a hyphen
    /// (`hyphenationOf`).
    auto_hyphens: bool = false,
    /// Putting in the content of the block's first formatted line: each
    /// box in its style there (`Box.line`), where it has one - until the
    /// item `switch_item` is to come and the text has reached
    /// `switch_at`, where a first putting in of it all in those styles
    /// found that line to end.
    first: bool = false,
    switch_item: u32 = none,
    switch_at: u32 = 0,
    /// The first item in the box's own styles, once the first line's
    /// content is in.
    switched_item: u32 = none,
    /// The root inline box's measures on the first line.
    root_first: Vertical = .{},
    /// The inline boxes open where the first line's content ended, their
    /// measures past it in their own styles.
    later: List(Later) = .{},
    /// The unit the first line ends before, where it ends inside what
    /// would not break there: its end found by a first putting in.
    first_end: u32 = none,
    /// Where in the text a `ς` stands that `lowercase` wrote for a
    /// capital sigma with no letter after it in its box's text: the text
    /// that follows says whether its word ended there (`settleSigma`).
    sigma: ?u32 = null,
    /// A float is in the content.
    has_floats: bool = false,
    /// How far down an initial letter before it puts the content's
    /// first line (`layout`, since 1.72).
    letter_clear: i32 = 0,
    /// The item of the initial letter the content begins with
    /// (`letter.zig`, since 1.72), or `none`: it counts nothing toward
    /// its line's height, and is put where its size and sink put it
    /// once that line is placed (`placeLetter`).
    letter: u32 = none,
    /// The block's inside marker where Blink sets it as a symbol
    /// (`insideSymbol`): asked once, so that the text of no such marker
    /// costs a test of this alone (since 1.71).
    symbol: ?Symbol = null,
    /// The lines are put in the order they are drawn in (`reorder`):
    /// the block or an inline box in it reads from right to left, or a
    /// text in it is not all at level 0 (`resolveLevels`).
    bidi: bool = false,
    /// The levels of the bidirectional algorithm (UAX #9) where `bidi`:
    /// of each byte of the text, and of each item - a box out of the
    /// flow's U+FFFC, a forced break's line feed.
    levels: List(u8) = .{},
    item_levels: List(u8) = .{},
    /// The seam told the levels: else every level is 0, and only the
    /// block's direction says which way its text reads.
    levels_found: bool = false,
    /// The paragraphs - the content to a forced break, and after the
    /// last -, each by its first item, with its level.
    paragraphs: List(Paragraph) = .{},
    /// Ruby: a ruby's annotation is in the content (`addAnnotation`).
    ruby: bool = false,
    /// Text in it draws emphasis marks: its lines are measured for what
    /// reaches past their line boxes (`Room`, since 1.63).
    marked: bool = false,
    /// `text-spacing-trim` (since 1.66): the text items of one fullwidth
    /// bracket or dot each, which may be drawn half as wide
    /// (`trimmedChar`), in the order of the items.
    trims: List(Trimmed) = .{},
    /// Ruby: the columns whose annotations hang as `ruby-overhang:
    /// spaces` has it (`ruby.fit`, since 1.67), by `Unit.hang_of`.
    hangs: List(ruby.Hang) = .{},
    /// `text-autospace` (since 1.73): where a space is put between an
    /// ideograph and a letter or numeral beside it (`findAutospaces`),
    /// in the order of the text.
    autospaces: List(AutoSpace) = .{},
    /// The block lays its lines out in a vertical frame: its text is set
    /// down columns (row 17's part C2, since 1.29), measured along them
    /// (`columnOf`) and its lines' measures split about the line it
    /// stands on as its orientation splits them (`verticalIn`). In a
    /// `vertical-lr` block the lines are turned over once laid out, their
    /// over side at the block's end (`flipped`, `flipLine`).
    column: bool = false,
    flipped: bool = false,
    /// A text in a column is set across as one upright unit
    /// (`text-combine-upright`, since 1.34): an em long however wide its
    /// text is (`combinedLength`), no line broken inside it, its white
    /// space hanging nowhere.
    combines: bool = false,
    /// Put in again at a scale for `text-fit` (`Fit`, since 1.73): the
    /// styles its boxes' content is put in, their fonts scaled.
    fitting: ?*Fitting = null,

    const findAutospaces = line_shaping.findAutospaces;
    pub const autospaceIn = line_shaping.autospaceIn;
    pub const autospaceEnding = line_shaping.autospaceEnding;
    pub const autospaceAhead = line_shaping.autospaceAhead;
    pub const autospaceCut = line_shaping.autospaceCut;
    const resolveLevels = line_shaping.resolveLevels;
    pub const levelAt = line_shaping.levelAt;
    pub const wrapsBetween = line_shaping.wrapsBetween;
    pub const levelEnd = line_shaping.levelEnd;
    pub const itemLevel = line_shaping.itemLevel;
    pub const paragraphLevel = line_shaping.paragraphLevel;
    pub const widthOf = line_shaping.widthOf;
    pub const widthWith = line_shaping.widthWith;
    pub const bareWidth = line_shaping.bareWidth;
    pub const aroundAt = line_shaping.aroundAt;
    pub const aroundIn = line_shaping.aroundIn;
    pub const shownLevel = line_shaping.shownLevel;
    pub const shapedAlone = line_shaping.shapedAlone;
    pub const shapedBefore = line_shaping.shapedBefore;
    pub const shapedAfter = line_shaping.shapedAfter;
    pub const hanBefore = line_shaping.hanBefore;
    pub const hanAfter = line_shaping.hanAfter;
    pub const textItemAt = line_shaping.textItemAt;
    pub const shapedAlike = line_shaping.shapedAlike;
    pub const scriptless = line_shaping.scriptless;
    pub const trimPlain = line_shaping.trimPlain;
    pub const joinsAt = line_shaping.joinsAt;
    pub const partsAt = line_shaping.partsAt;
    pub const wordWidth = line_shaping.wordWidth;
    pub const spacesTakenOut = line_shaping.spacesTakenOut;
    pub const spacesWidth = line_shaping.spacesWidth;
    pub const runAfter = line_shaping.runAfter;
    pub const edgeKerning = line_shaping.edgeKerning;
    pub const spaceKerning = line_shaping.spaceKerning;
    pub const spaceScriptDiffers = line_shaping.spaceScriptDiffers;
    pub const scriptOf = line_shaping.scriptOf;
    pub const scriptCut = line_shaping.scriptCut;
    pub const lengthOf = line_shaping.lengthOf;
    pub const pieceAround = line_shaping.pieceAround;
    pub const pieceLength = line_shaping.pieceLength;
    const insideSymbol = line_shaping.insideSymbol;
    pub const symbolLength = line_shaping.symbolLength;
    pub const combined = line_shaping.combined;
    pub const menuLine = line_shaping.menuLine;
    pub const fallbackReach = line_shaping.fallbackReach;
    pub const emReach = line_shaping.emReach;
    pub const baseEm = line_shaping.baseEm;

    pub const columnOf = line_collect.columnOf;
    pub const standsDown = line_collect.standsDown;
    pub const verticalIn = line_collect.verticalIn;
    const markerReach = line_collect.markerReach;
    pub const textEdges = line_collect.textEdges;
    pub const endFirst = line_collect.endFirst;
    pub const laterOf = line_collect.laterOf;
    pub const verticalAt = line_collect.verticalAt;
    pub const within = line_collect.within;
    pub const unitesInto = line_collect.unitesInto;
    pub const reachSwitch = line_collect.reachSwitch;
    pub const parentIndex = line_collect.parentIndex;
    pub const parentVertical = line_collect.parentVertical;
    pub const addItem = line_collect.addItem;
    pub const collect = line_collect.collect;
    pub const collectOne = line_collect.collectOne;
    pub const addAnnotation = line_collect.addAnnotation;
    pub const addOut = line_collect.addOut;
    pub const boxVertical = line_collect.boxVertical;
    pub const parentFace = line_collect.parentFace;
    pub const textVertical = line_collect.textVertical;
    pub const addText = line_collect.addText;
    pub const putFeedSpace = line_collect.putFeedSpace;
    const leastOfClusters = line_collect.leastOfClusters;
    const leastOfPoints = line_collect.leastOfPoints;
    pub const settleSigma = line_collect.settleSigma;
    pub const transforms = line_collect.transforms;
    pub const endsWord = line_collect.endsWord;
    pub const putTransformed = line_collect.putTransformed;
    pub const putChars = line_collect.putChars;
    pub const putSelector = line_collect.putSelector;
    pub const putKept = line_collect.putKept;
    pub const Run = line_collect.Run;
    pub const Trimmed = line_collect.Trimmed;
    pub const endRun = line_collect.endRun;
    pub const trimmedChar = line_collect.trimmedChar;
    pub const trimmedPut = line_collect.trimmedPut;
    pub const classBeside = line_collect.classBeside;
    const trimBeside = line_collect.trimBeside;
    pub const startDelta = line_collect.startDelta;
    pub const setEdge = line_collect.setEdge;
    pub const tabAt = line_collect.tabAt;
    pub const firstContent = line_collect.firstContent;
    pub const giveAfter = line_collect.giveAfter;
    pub const trimLine = line_collect.trimLine;

    pub fn deinit(c: *Content) void {
        const m = c.l.memory;
        c.text.deinit(m);
        c.items.deinit(m);
        c.vertical.deinit(m);
        c.least.deinit(m);
        c.stack.deinit(m);
        c.anchors.deinit(m);
        c.after.deinit(m);
        c.later.deinit(m);
        c.levels.deinit(m);
        c.item_levels.deinit(m);
        c.paragraphs.deinit(m);
        c.trims.deinit(m);
        c.hangs.deinit(m);
        c.autospaces.deinit(m);
    }

    /// The style a box's content is put in now: its first line's while
    /// that is being put in.
    pub fn styleOf(c: *const Content, b: *const Box) *const css.Style {
        if (c.first) {
            if (b.line) |ln| return c.fitStyle(ln);
        }
        return c.fitStyle(b.style);
    }

    /// `st`, or where the content is put in at a scale for `text-fit`
    /// (`fitting`) a copy of it with its font that many times as large,
    /// made once; `st` itself where there is not the memory.
    pub fn fitStyle(c: *const Content, st: *const css.Style) *const css.Style {
        const f = c.fitting orelse return st;
        for (f.styles.items()) |x| {
            if (x.from == st) return x.to;
        }
        const font = c.l.fittedFont(st.font, f.scale) catch return st;
        const made = c.l.pool.create(css.Style) orelse return st;
        made.* = st.*;
        made.font = font;
        f.styles.append(c.l.memory, .{ .from = st, .to = made }) catch {};
        return made;
    }

    /// The block's font and its root inline box's measures, in its first
    /// line's style while that is being put in, and its content put in.
    pub fn begin(c: *Content) Error!void {
        c.column = c.block.frame.vertical();
        c.flipped = c.block.frame == .lr;
        const st = c.styleOf(c.block);
        c.block_face = try c.l.face(st.font);
        c.root = c.verticalIn(st, c.block_face, c.block.node);
        c.root_first = c.root;
        if (c.block.marker) |marker| {
            if (!c.block.flags.marker_outside) {
                c.symbol = c.insideSymbol(marker);
                try c.collectOne(marker);
            }
        }
        try c.collect(c.block);
        if (c.first) try c.endFirst();
        try c.resolveLevels();
        try c.trimBeside();
        try c.findAutospaces();
    }

    /// `around` of the piece from `start` to `end` without a side of
    /// characters no text shows alone (`aroundAt`).
    pub fn seen(c: *const Content, start: u32, end: u32, around: Around) Around {
        const text = c.text.items();
        var kept = around;
        if (unseen(text[start - around.before .. start])) kept.before = 0;
        if (unseen(text[end .. end + around.after])) kept.after = 0;
        return kept;
    }

    /// Whether `text` is of characters no text shows alone - none, too.
    fn unseen(text: []const u8) bool {
        var at: usize = 0;
        while (at < text.len) {
            if (!justify_mod.ignorable(utf8.next(text, &at))) return false;
        }
        return true;
    }
};

/// A block's inline content laid out in lines `width` wide: beside the
/// floats of its formatting context where they reach its lines, or
/// where floats are in it (`layoutAround`).
pub fn layout(l: *Layout, block: *Box, width: i32, inner: flow.Containing) Error!Result {
    const styled_first = block.line != null;
    var c = Content{ .l = l, .block = block, .inner = inner, .first = styled_first };
    defer c.deinit();
    const floats_mark = l.bfc.mark();
    try c.begin();

    var units: List(Unit) = .{};
    defer units.deinit(l.memory);
    try unitsOf(&c, &units);
    const indent_style = block.style.text.text_indent;
    const indent = Indent{ .amount = l.length(indent_style.value, width), .hanging = indent_style.hanging, .each_line = indent_style.each_line, .formats_first = formatsFirst(block) };
    var spans: List(Span) = .{};
    defer spans.deinit(l.memory);
    try breakLines(&c, &units, width, indent, &spans);
    if (styled_first and spans.len > 1) {
        // All of it was put in in the first line's styles, for where
        // that line ends: put in again, the rest in the boxes' own.
        try restyleFirst(&c, &units, &spans, width, indent, floats_mark);
    }
    for (c.items.items()) |item| {
        if (item.kind == .text and item.style.text.text_emphasis_style.shape != .none) c.marked = true;
    }
    // A paragraph that begins with an initial letter below the initial
    // letters before it, one that clears below those on the sides it
    // clears, as Blink begins its lines (since 1.72).
    if (l.bfc.floats.len > 0) {
        const which: @import("float.zig").Clear = if (c.letter != none) .both else flow.clearOf(block, inner.rtl);
        if (l.bfc.letterClearance(which)) |low| c.letter_clear = @max(0, low -| inner.bfc_y);
    }
    const around = c.has_floats or c.letter != none or c.letter_clear > 0 or l.bfc.nextEdge(inner.bfc_y) != null;
    if (!styled_first and !around) try wrapStyled(&c, &units, &spans, width, indent);

    // What the lines leave: in the page's pool.
    const out = l.pool.create(box_mod.Lines) orelse return error.OutOfMemory;
    out.* = .{};
    out.items = l.pool.alloc(Item, c.items.len) orelse return error.OutOfMemory;
    @memcpy(out.items, c.items.items());
    var lines: List(box_mod.Line) = .{};
    defer lines.deinit(l.memory);
    var fragments: List(box_mod.Fragment) = .{};
    defer fragments.deinit(l.memory);

    var result = Result{};
    var open_boxes: List(u32) = .{};
    defer open_boxes.deinit(l.memory);
    var y: i32 = 0;
    // `text-fit` (since 1.73): each line's scale, and the content put in
    // at it (`Fit`).
    var fit: ?*Fit = null;
    defer if (fit) |f| Fit.destroy(l, f);
    if (around) {
        y = try layoutAround(&c, &units, width, indent, &lines, &fragments, &open_boxes, &result, styled_first);
    } else {
        if (Fit.applies(l, &c)) fit = try Fit.make(&c, units.items(), spans.items(), width, styled_first);
        // The room above the line, or how far what is above reaches
        // into it (`placeLine`).
        var space = inner.annotation_space;
        // The line was begun by a soft wrap (`Content.startDelta`).
        var soft = false;
        for (spans.items(), 0..) |span, index| {
            const last_line = index + 1 == spans.len;
            const forced = endsForced(&c, units.items(), span.end);
            var ln = box_mod.Line{ .top = y, .first = @intCast(fragments.len), .rtl = lineRtl(&c, units.items()[span.first..span.end]) };
            c.trimLine(units.items()[span.first..span.end], width, span.indent, soft);
            soft = !forced;
            // A line its content goes on from shows the hyphen of a soft
            // hyphen it ends at.
            const used = try buildLine(l, &c, units.items()[span.first..span.end], &fragments, &open_boxes, span.indent, width, !last_line and !forced);
            try alignLine(l, &c, block, &fragments, ln.first, width, used, last_line or forced, ln.rtl);
            ln.count = @as(u32, @intCast(fragments.len)) - ln.first;
            const frags = fragments.items()[ln.first..];
            const on_first = styled_first and index == 0;
            if (on_first) {
                for (frags) |*f| f.first_line = true;
            } else if (styled_first and c.ruby) ruby.offFirstLine(c.items.items(), frags);
            var room = Room{};
            const taken = heightOf(&c, units.items()[span.first..span.end], frags, &ln, on_first, if (result.nonempty) 0 else try c.markerReach(), &room);
            if (taken and (inner.trim_start or inner.trim_end)) {
                const trim_start = inner.trim_start and !result.nonempty;
                const trim_end = inner.trim_end and !takesRoom(&c, units.items()[span.end..]);
                if (trim_start or trim_end) _ = try trimEnds(&c, &ln, frags, on_first, trim_start, trim_end);
                ignoreRoom(&room, trim_start, trim_end);
            }
            if (taken) {
                y = placeLine(&ln, room, y, &space);
                if (!result.nonempty) result.first_baseline = ln.top + ln.baseline;
                result.nonempty = true;
                result.last_baseline = ln.top +| ln.baseline;
            }
            try lines.append(l.memory, ln);
            // Each line built in the content put in at its scale, in
            // place of the block's own (`Fit.next`).
            if (fit) |f| try f.next(&c, ln.first, styled_first, index + 1, out, lines.items(), fragments.items());
        }
        result.end_space = space;
    }
    // An initial letter's own lines as its text's ink makes them (since
    // 1.72).
    if (letter_mod.isLetter(l, block)) y = try shapeLetterLines(&c, lines.items(), fragments.items(), &result);
    // The faces the lines gave the brackets and dots of
    // `text-spacing-trim` (`Content.trimLine`).
    // A block `text-fit` fits gave them with its last line (`Fit.next`).
    if (fit == null) for (c.trims.items()) |t| {
        out.items[t.item].face = c.items.items()[t.item].face;
    };
    out.lines = l.pool.alloc(box_mod.Line, lines.len) orelse return error.OutOfMemory;
    @memcpy(out.lines, lines.items());
    out.fragments = l.pool.alloc(box_mod.Fragment, fragments.len) orelse return error.OutOfMemory;
    @memcpy(out.fragments, fragments.items());
    // The text, the hyphens the lines show after it, and the
    // `text-overflow` string they may end with where its line breaks
    // are spaces.
    try c.text.appendSlice(l.memory, c.after.items());
    if (overflowString(block)) |mark| out.mark = try spacedMark(l, &c.text, mark);
    const length = c.text.len;
    out.text = (l.pool.dupeZ(c.text.items()) orelse return error.OutOfMemory)[0..length];
    if (c.anchors.len > 0) {
        const anchors = l.pool.alloc(box_mod.Anchor, c.anchors.len) orelse return error.OutOfMemory;
        @memcpy(anchors, c.anchors.items());
        out.anchors = anchors;
    }
    block.lines = out;
    result.height = y;
    // Ruby: the annotations as wide as their columns.
    if (c.ruby) try ruby.place(l, out);

    // The boxes positioned relatively moved, what is in them with them.
    shiftRelative(&c, out);
    // Inline blocks placed in the block's border box; the boxes
    // positioned absolutely put aside where they stand.
    const x0 = block.border[left] +| block.padding[left];
    const y0 = block.border[top] +| block.padding[top];
    const only_out = onlyOutOfFlow(out.items, out.fragments);
    for (out.lines) |ln| {
        const frags = out.fragments[ln.first..][0..ln.count];
        for (frags, 0..) |f, index| {
            const b = out.items[f.item].box;
            switch (f.kind) {
                .atomic => {
                    b.x = x0 +| f.x;
                    b.y = y0 +| ln.top +| f.y;
                },
                .out => if (b.out.absolutely()) {
                    // Each put about its static position by its
                    // `justify-self` (since 1.53).
                    if (flow.inlineLevel(b.style.layout.display_before)) {
                        // In the direction of the text it stands in; at
                        // the point alone on its line, as Chrome puts it;
                        // down in its line - not in a block of nothing in
                        // the flow.
                        const rtl = if (c.levels_found) c.itemLevel(f.item) & 1 != 0 else inner.rtl;
                        try position.waitOnLine(l, b, block, x0 + f.x, y0 + ln.top + f.y, rtl, !emptyLine(frags), if (only_out) null else ln.height);
                    } else if (only_out) {
                        // Among nothing in the flow, as in a block of
                        // blocks: about the block's content box across.
                        const d = relativeAround(&c, b, block);
                        try position.waitInBlock(l, b, block, x0 + d[0], y0 + ln.top + d[1], width, inner.rtl);
                    } else {
                        // One that was block-level stands where the next
                        // line would begin, past no float: below this
                        // one where something in the flow comes before
                        // it on it (Blink's `PlaceOutOfFlowObjects`).
                        // Down in a room as high as the line from there,
                        // as Chrome puts it.
                        const d = relativeAround(&c, b, block);
                        const sx = (if (inner.rtl) x0 + width else x0) + d[0];
                        const below = flowBefore(frags, out.items, index);
                        try position.waitOnLine(l, b, block, sx, y0 + ln.top + d[1] + if (below) ln.height else 0, inner.rtl, true, ln.height);
                    }
                },
                else => {},
            }
        }
    }
    return result;
}

/// Whether a block's content is nothing but boxes out of the flow - and
/// white space that collapsed away -: Blink lays such a block out as
/// one of blocks, not of lines.
fn onlyOutOfFlow(items: []const box_mod.Item, frags: []const box_mod.Fragment) bool {
    for (items) |it| {
        if (it.kind != .out and it.kind != .text) return false;
    }
    for (frags) |f| {
        if (f.kind == .text and f.width != 0) return false;
    }
    return true;
}

/// Whether a line holds nothing that takes room: only boxes out of the
/// flow, and inline boxes and texts of no width (Blink's empty line).
fn emptyLine(frags: []const box_mod.Fragment) bool {
    for (frags) |f| {
        if (f.kind != .out and f.width != 0) return false;
    }
    return true;
}

/// Whether something in the flow stands before the fragment at `index`
/// of a line, which makes the line one of a height (CSS 2's 9.4.2):
/// text, an inline block, the start side of an inline box with a
/// margin, a border or padding, or an inline box that ends before it -
/// an empty one too, as Chrome 158 has it.
fn flowBefore(frags: []const box_mod.Fragment, items: []const Item, index: usize) bool {
    const met = frags[index].item;
    for (frags[0..index]) |f| {
        switch (f.kind) {
            .text => if (f.end > f.start) return true,
            .atomic => return true,
            .box => {
                const b = items[f.item].box;
                const start_side: usize = if (b.style.text.direction == .rtl) right else left;
                if (f.has_start and hasEdge(b, start_side)) return true;
                if (f.has_end) {
                    for (items[f.item +| 1..@max(f.item +| 1, met)]) |it| {
                        if (it.kind == .close and it.box == b) return true;
                    }
                }
            },
            .out => {},
        }
    }
    return false;
}

/// Whether a box has a margin, a border or padding on a side.
pub fn hasEdge(b: *const Box, side: usize) bool {
    return b.margin[side] != 0 or b.border[side] != 0 or b.padding[side] != 0;
}

/// The inline boxes and inline blocks positioned relatively moved by
/// their insets (CSS 2's 9.4.3), and what is on the lines inside them
/// with them: the items from one's start to its end.
fn shiftRelative(c: *Content, out: *box_mod.Lines) void {
    const l = c.l;
    for (out.items, 0..) |item, index| {
        if (item.kind != .open and item.kind != .atomic) continue;
        const b = item.box;
        if (!b.flags.positioned or b.style.layout.position != .relative) continue;
        const d = position.relative(l, b, c.inner.width, c.inner.height, c.inner.rtl);
        if (d[0] == 0 and d[1] == 0) continue;
        var last: usize = index;
        if (item.kind == .open) {
            var k = index + 1;
            while (k < out.items.len) : (k += 1) {
                if (out.items[k].kind == .close and out.items[k].box == b) {
                    last = k;
                    break;
                }
            }
        }
        for (out.fragments) |*f| {
            if (f.item < index or f.item > last) continue;
            // A float inside, placed already, moved itself - the room
            // it takes from the lines where it was -; one positioned
            // absolutely - or fixed - has its static position moved with
            // it, as Blink moves both (1.74).
            if (f.kind == .out and out.items[f.item].box.out.floats()) {
                const fl = out.items[f.item].box;
                fl.x +|= d[0];
                fl.y +|= d[1];
                continue;
            }
            f.x += d[0];
            f.y += d[1];
        }
    }
}

/// How far the inline boxes positioned relatively that a box out of the
/// flow stands in, up to its block, move it (`shiftRelative`): a
/// block-level one's static position moved with them, as Blink moves it
/// (1.74).
fn relativeAround(c: *Content, b: *const Box, block: *const Box) [2]i32 {
    var d: [2]i32 = .{ 0, 0 };
    var up = b.parent;
    while (up) |p| : (up = p.parent) {
        if (p == block or p.kind != .@"inline") break;
        if (!p.flags.positioned or p.style.layout.position != .relative) continue;
        const r = position.relative(c.l, p, c.inner.width, c.inner.height, c.inner.rtl);
        d[0] +|= r[0];
        d[1] +|= r[1];
    }
    return d;
}

/// Where a line from unit `start`, `available` wide and `line_indent`
/// in, ends, broken as `breakLines` breaks a line: the unit after its
/// last. A float met on the way first, not placed yet, while what is
/// before it fits - `float`, and `x` how far that reaches -, stops it:
/// once it is placed, or put off to below the line, the line is broken
/// again.
const One = struct { end: u32, float: u32 = none, x: i32 = 0 };

fn breakOne(c: *Content, units: *List(Unit), start: u32, available: i32, line_indent: i32, soft: bool) Error!One {
    const items = c.items.items();
    var x: i32 = line_indent;
    var pen: Pen = .{};
    var hang: i32 = 0;
    // What its last closing bracket may give back (`giveAfter`).
    var give: i32 = 0;
    var candidate: u32 = none;
    var i: u32 = start;
    while (i < units.len) : (i += 1) {
        // The first line ends where its content in its own styles ended
        // it.
        if (i == c.first_end and start == 0 and i > 0) return .{ .end = i };
        const u = units.items()[i];
        const item = items[u.item];
        if (item.kind == .out and !u.placed and item.box.out.floats() and x - hang <= available) {
            return .{ .end = i, .float = i, .x = x - hang };
        }
        if (i > start and u.break_before and takes(units.items(), i, x - hang, available, candidate, start)) candidate = i;
        const w = pen.width(c, units.items(), i, x) +| c.startDelta(units.items(), start, i, soft);
        x += w;
        hang = hangAfter(u, w, hang);
        give = c.giveAfter(u, give);
        if (u.forced) return .{ .end = pastForced(c, units.items(), i) };
        if (x - hang - give > available) {
            if (try hyphenationOf(c, units.items(), start, line_indent, i, available, candidate)) |h| {
                try splitHyphenated(c, units, h);
                return .{ .end = h.unit + 1 };
            }
        }
        if (x - hang - give > available and candidate != none and candidate > start) return .{ .end = candidate };
        if (x - hang - give > available) {
            // Too wide, with nowhere to break: inside a word, where its
            // text lets it break.
            const b = try wordBreakOf(c, units.items()[0 .. i + 1], start, line_indent, available) orelse continue;
            if (b.at < units.items()[b.unit].end) try splitUnit(c, units, b);
            return .{ .end = line_breaking.pastClosing(c, units.items(), b.unit + 1) };
        }
    }
    return .{ .end = @intCast(units.len) };
}

/// The lines beside floats, one at a time (CSS 2's 9.5): each in the
/// room the floats leave across it - over its strut's height first, and
/// over its own where it is the higher and has less room there -,
/// moved down to where a float ends where its content does not fit
/// beside them; put at its side in that room. A float met on a line is
/// placed at its top where it fits beside what is before it on the
/// line - or nothing is -, and the line broken again in the room left;
/// else, and after one put off so, below the line (Blink's). The height
/// the lines take is answered.
fn layoutAround(c: *Content, units: *List(Unit), width: i32, indent: Indent, lines: *List(box_mod.Line), fragments: *List(box_mod.Fragment), open_boxes: *List(u32), result: *Result, styled_first: bool) Error!i32 {
    const l = c.l;
    const m = l.memory;
    const inner = c.inner;
    const block = c.block;
    const items = c.items.items();
    const x0 = block.border[left] + block.padding[left];
    const y0 = block.border[top] + block.padding[top];
    var y: i32 = c.letter_clear;
    var start: u32 = 0;
    var line_indent = indent.of(true);
    // The initial letter is placed (`placeLetter`).
    var letter_placed = c.letter == none;
    // The line was begun by a soft wrap (`Content.startDelta`).
    var soft = false;
    // The floats met on a line: placed at its top, or put off to below
    // it.
    var placed: List(u32) = .{};
    defer placed.deinit(m);
    var put_off: List(u32) = .{};
    defer put_off.deinit(m);
    var open_before: List(u32) = .{};
    defer open_before.deinit(m);
    const strut: i32 = @max(@max(c.root.ascent + c.root.descent, c.root_first.ascent + c.root_first.descent), seam.unit);
    // The room above the line, or how far what is above reaches into it
    // (`placeLine`).
    var space = inner.annotation_space;
    defer result.end_space = space;
    // The line that holds the initial letter is laid out in room as high
    // as the letter's (Blink's `LineInfo::ComputeTotalBlockSize`).
    const letter_high: i32 = if (letter_placed) 0 else try letterExtent(c);
    var index: usize = 0;
    while (start < units.len) : (index += 1) {
        var high: i32 = if (letter_placed) strut else @max(strut, letter_high);
        var tries: usize = 0;
        // The tries a pixel lower beside a shape, the try the last of
        // them was, and the height the line was laid out at before this
        // one beside a shape.
        var steps: usize = 0;
        var tries_from: usize = 0;
        var high_before: ?i32 = null;
        var floats_mark = l.bfc.mark();
        // The floats before the line's (`text-box-trim`).
        const line_mark = floats_mark;
        placed.len = 0;
        put_off.len = 0;
        open_before.len = 0;
        try open_before.appendSlice(m, open_boxes.items());
        const after_mark = c.after.len;
        const fragments_mark = fragments.len;
        while (true) : (tries += 1) {
            const top_y = inner.bfc_y +| y;
            const room = l.bfc.room(top_y, top_y +| high, inner.bfc_x, inner.bfc_x +| width, true);
            const available = room.width();
            const one = try breakOne(c, units, start, available, line_indent, soft);
            if (one.float != none) {
                const u = &units.items()[one.float];
                u.placed = true;
                const b = items[u.item].box;
                const w = b.margin[left] + b.width + b.margin[right];
                if (put_off.len == 0 and one.x <= line_indent and placed.len == 0) {
                    // Before all on the line: placed for good, wherever
                    // the line goes then.
                    try flow.putFloat(l, b, inner, x0, y0, y);
                    floats_mark = l.bfc.mark();
                } else if (put_off.len == 0 and (one.x <= line_indent or one.x + w <= available)) {
                    try flow.putFloat(l, b, inner, x0, y0, y);
                    try placed.append(m, one.float);
                } else {
                    try put_off.append(m, one.float);
                }
                continue;
            }
            const end = one.end;
            const last_line = end == units.len;
            const forced = endsForced(c, units.items(), end);
            var ln = box_mod.Line{ .top = y, .first = @intCast(fragments.len), .rtl = lineRtl(c, units.items()[start..end]) };
            c.trimLine(units.items()[start..end], available, line_indent, soft);
            const used = try buildLine(l, c, units.items()[start..end], fragments, open_boxes, line_indent, available, !last_line and !forced);
            ln.count = @as(u32, @intCast(fragments.len)) - ln.first;
            const frags = fragments.items()[ln.first..];
            const on_first = styled_first and index == 0;
            var stands = Room{};
            const taken = heightOf(c, units.items()[start..end], frags, &ln, on_first, if (result.nonempty) 0 else try c.markerReach(), &stands);
            // Where it does not fit: lower, or in less room.
            var lower: ?i32 = null;
            var higher: ?i32 = null;
            if (taken and tries - tries_from < 2 * l.bfc.floats.len + 8) {
                // Lower only past the floats there before the line: those
                // it placed go down with it (Blink's layout opportunities,
                // the last taken overflowing) - and only where the block
                // wraps its lines: one that does not overflows beside them.
                const prior = l.bfc.asAt(floats_mark);
                const before = prior.room(top_y, top_y +| high, inner.bfc_x, inner.bfc_x +| width, true);
                if (used > available and before.intruded and wraps(block.style)) {
                    if (prior.nextEdge(top_y)) |edge| lower = edge - inner.bfc_y;
                    // Beside a float's shape a pixel lower at a time, as
                    // Blink tries each place of the line there (since
                    // 1.73).
                    if (lower != null and steps < 1 << 16 and prior.shapedAt(top_y)) {
                        lower = @min(lower.?, y +| seam.unit);
                        steps += 1;
                        tries_from = tries + 1;
                    }
                } else if (ln.height != high) {
                    const across = l.bfc.room(top_y, top_y +| ln.height, inner.bfc_x, inner.bfc_x +| width, true);
                    if (ln.height > high and across.width() < available and used > across.width()) higher = ln.height;
                    // Beside a shape the room is the line's whole
                    // height's: the line laid out again at its height
                    // where the room is otherwise, but for one that
                    // goes back and forth between two heights, which
                    // only gets less (Blink's `use_new_size`).
                    if (across.shaped or room.shaped) {
                        const new_width = across.width();
                        const use_new = if (high_before == ln.height) new_width < available else new_width != available;
                        if (use_new) {
                            high_before = high;
                            higher = ln.height;
                        }
                    }
                }
            }
            if (lower != null or higher != null) {
                fragments.len = fragments_mark;
                open_boxes.len = 0;
                try open_boxes.appendSlice(m, open_before.items());
                c.after.len = after_mark;
                l.bfc.reset(floats_mark);
                for (placed.items()) |k| units.items()[k].placed = false;
                for (put_off.items()) |k| units.items()[k].placed = false;
                placed.len = 0;
                put_off.len = 0;
                if (lower) |to| {
                    y = to;
                    high = if (letter_placed) strut else @max(strut, letter_high);
                    high_before = null;
                } else {
                    high = higher.?;
                }
                continue;
            }
            try alignLine(l, c, block, fragments, ln.first, available, used, last_line or forced, ln.rtl);
            ln.count = @as(u32, @intCast(fragments.len)) - ln.first;
            const shift = room.left - inner.bfc_x;
            if (room.intruded) ln.end_inset = @max(0, (inner.bfc_x +| width) -| room.right);
            for (fragments.items()[ln.first..]) |*f| {
                f.x += shift;
                if (on_first) f.first_line = true;
            }
            // Ruby: annotations past the first line out of its style.
            if (styled_first and !on_first and c.ruby) ruby.offFirstLine(c.items.items(), fragments.items()[ln.first..]);
            if (taken and (inner.trim_start or inner.trim_end)) {
                const trim_start = inner.trim_start and !result.nonempty;
                const trim_end = inner.trim_end and !takesRoom(c, units.items()[end..]);
                const cut = if (trim_start or trim_end) try trimEnds(c, &ln, fragments.items()[ln.first..], on_first, trim_start, trim_end) else 0;
                ignoreRoom(&stands, trim_start, trim_end);
                if (cut != 0 and l.bfc.floats.len > line_mark.count) {
                    // The floats placed at the line's top: shown gone up
                    // with what it holds, as Blink moves the line up -
                    // what they keep the rest from where they were
                    // placed, as Chrome 159 has it (a flow root after
                    // them beside them).
                    for (units.items()[start..end], start..) |u, k| {
                        const b = items[u.item].box;
                        if (!u.placed or items[u.item].kind != .out or !b.out.floats()) continue;
                        if (std.mem.indexOfScalar(u32, put_off.items(), @intCast(k)) != null) continue;
                        b.y -|= cut;
                    }
                }
            }
            if (taken) {
                const y_was = y;
                y = placeLine(&ln, stands, y, &space);
                if (!letter_placed and holds(fragments.items()[ln.first..][0..ln.count], c.letter)) {
                    y = try placeLetter(c, &ln, fragments.items()[ln.first..][0..ln.count], on_first or index == 0, y_was, stands.over, y);
                    letter_placed = true;
                }
                if (!result.nonempty) result.first_baseline = ln.top + ln.baseline;
                result.nonempty = true;
                result.last_baseline = ln.top + ln.baseline;
                // No float goes above a line before it.
                l.bfc.below(top_y);
            }
            try lines.append(m, ln);
            // The floats put off, and those met past what did not fit:
            // below it.
            for (units.items()[start..end], start..) |*u, k| {
                if (u.placed or items[u.item].kind != .out or !items[u.item].box.out.floats()) continue;
                u.placed = true;
                try put_off.append(m, @intCast(k));
            }
            for (put_off.items()) |k| try flow.putFloat(l, items[units.items()[k].item].box, inner, x0, y0, y);
            // A forced break that clears: the next line below the floats.
            // What its annotations reached past it the clearance takes
            // in, as far as it goes (Blink's `ClearanceAfterLine`, since
            // 1.63).
            if (forced) {
                const br = items[units.items()[end - 1].item].box;
                if (l.bfc.clearance(flow.clearOf(br, inner.rtl))) |low| {
                    const to = low - inner.bfc_y;
                    if (space < 0) {
                        const cleared: i32 = @max(0, to -| (y +| space));
                        space = @min(0, space +| cleared);
                    }
                    y = @max(y, to);
                }
            }
            start = end;
            line_indent = indent.of(forced and indent.each_line);
            soft = !forced;
            break;
        }
    }
    return y;
}

/// Whether a line's fragments hold the item `item`'s.
fn holds(frags: []const box_mod.Fragment, item: u32) bool {
    for (frags) |f| {
        if (f.item == item and f.kind == .atomic) return true;
    }
    return false;
}

/// The initial letter on the line `ln` just placed from `y_was` down to
/// `y`, its annotations reaching `over` above its line box, put where
/// its size and sink put it (Blink's `PostPlaceInitialLetterBox`, since
/// 1.72): the line and those after down by the letter's `adjust` - or
/// as far as its annotations moved it, where that is further -, the
/// letter at its offset from where the line was - below annotations
/// that reach further down than its adjust (`LineInfo::Compute
/// InitialLetterBoxBlockStartAdjustment`) -, and its room - its margin
/// box across, from the line's top, or its own where that is above, to
/// its margin box's bottom, or its sink's - added to the formatting
/// context for the lines after to wrap around. Answers where the next
/// line goes from.
fn placeLetter(c: *Content, ln: *box_mod.Line, frags: []box_mod.Fragment, first: bool, y_was: i32, over: i32, y: i32) Error!i32 {
    const l = c.l;
    const items = c.items.items();
    for (frags) |*f| {
        if (f.kind != .atomic or f.item != c.letter) continue;
        const b = items[f.item].box;
        const para = if (first) c.block.line orelse c.block.style else c.block.style;
        const para_face = try l.face(para.font);
        var p = letter_mod.place(l, b, para, para_face, c.column, c.flipped);
        // How far the annotations moved the line box, and how far the
        // line goes down for both.
        const annotated = ln.top +| over -| y_was;
        const moved = if (annotated < 0) annotated +| p.adjust else @max(annotated, p.adjust);
        const extra = moved -| annotated;
        ln.top +|= extra;
        if (annotated > 0) p.offset +|= @max(annotated -| p.adjust, 0) else if (annotated < 0) p.offset +|= @min(p.adjust +| annotated, 0);
        f.y = y_was +| p.offset +| b.margin[top] -| ln.top;
        const reach = letterRoom(b, p);
        const y0 = c.inner.bfc_y +| y_was +| reach[0];
        const y1 = c.inner.bfc_y +| y_was +| reach[1];
        const bx = c.inner.bfc_x +| f.x;
        const x0 = bx -| b.margin[left];
        const x1 = bx +| b.width +| b.margin[right];
        try l.bfc.addLetter(l.memory, if (c.inner.rtl) .right else .left, x0, y0, x1, y1);
        return y +| extra;
    }
    return y;
}

/// Where an initial letter placed `p` takes room down from its line's
/// top: from there, or its margin box's top where that is above, to its
/// margin box's bottom - or its sink's, where that is lower (Blink's
/// `CreateExclusionSpaceForInitialLetterBox`).
fn letterRoom(b: *const Box, p: letter_mod.Placed) [2]i32 {
    const offset = p.offset +| b.margin[top];
    var high = b.height;
    if (p.sink_end != 0) high = @max(high, p.sink_end -| offset);
    return .{ @min(p.offset, 0), p.offset +| b.margin[top] +| high +| b.margin[bottom] };
}

/// How high the room of the content's initial letter is
/// (`letterRoom`).
fn letterExtent(c: *Content) Error!i32 {
    const b = c.items.items()[c.letter].box;
    const para = c.block.line orelse c.block.style;
    const p = letter_mod.place(c.l, b, para, try c.l.face(para.font), c.column, c.flipped);
    const reach = letterRoom(b, p);
    return @max(0, reach[1] -| reach[0]);
}

/// How wide an initial letter's text makes its box (Blink's
/// `CalculateInitialLetterBoxInlineSize`): the ink of each of its runs
/// between tabs (`letter.inkOf`), and each tab as wide as it is where
/// it stands - where white space is kept, a tab is an item of its own
/// there, measured by its width.
fn letterWidth(c: *Content) Error!i32 {
    var total: i32 = 0;
    var x: i32 = 0;
    for (c.items.items()) |item| {
        if (item.kind != .text) continue;
        const face = item.face orelse continue;
        var text = c.text.items()[item.start..item.end];
        while (text.len > 0) {
            const cut = mem.indexOfScalar(u8, text, '\t') orelse text.len;
            const run = text[0..cut];
            if (run.len > 0) {
                const i = letter_mod.inkOf(c.l, face, run, 0);
                if (i.found) total +|= i.width();
                x +|= c.l.fonts.width(face.font, run, .{});
            }
            if (cut < text.len) {
                const w = (try letterTab(c)).width(x);
                total +|= w;
                x +|= w;
                text = text[cut + 1 ..];
            } else break;
        }
    }
    return total;
}

/// The tabs of an initial letter's text: of its paragraph's
/// `tab-size` and font - the block whose lines it is in, on its first
/// line -, as Chrome 159 sets them, whatever the letter's own.
fn letterTab(c: *Content) Error!Tab {
    var para: *const Box = c.block;
    while (para.parent) |p| {
        para = p;
        if (p.kind != .@"inline") break;
    }
    const style = para.line orelse para.style;
    const face = try c.l.face(style.font);
    const ts = style.text.tab_size;
    const size = if (ts.is_length) seam.fromPx(ts.value) else blk: {
        const spacing = spacingOf(c.l, style);
        const space = face.metrics.space + spacing.letter + spacing.word;
        break :blk seam.fromPx(ts.value * @as(f32, @floatFromInt(space)) / @as(f32, @floatFromInt(seam.unit)));
    };
    const m = face.metrics;
    const zero = if (m.zero > 0) m.zero else m.space;
    return .{ .size = size, .min = @divTrunc(zero, 2), .hangs = false };
}

/// An initial letter's own lines as its text's ink makes them (Blink's
/// `AdjustInitialLetterInTextPosition`, since 1.72): each as high as
/// its text's ink, its baseline as far down as that reaches above the
/// text's - down a column of text upright or mixed, half way -, each
/// text from where the one before ends, back by how far its ink is in
/// from its start, a tab as wide as it is. Answers how high they are.
fn shapeLetterLines(c: *Content, lines: []box_mod.Line, fragments: []box_mod.Fragment, result: *Result) Error!i32 {
    const items = c.items.items();
    const central = c.column and c.block.style.text.text_orientation != .sideways and c.block.style.text.writing_mode != .sideways_rl and c.block.style.text.writing_mode != .sideways_lr;
    var y: i32 = 0;
    for (lines, 0..) |*ln, index| {
        var above: i32 = 0;
        var below: i32 = 0;
        var found = false;
        const frags = fragments[ln.first..][0..ln.count];
        // From its start: past its indent where that is on the left.
        var pen: i32 = if (index == 0 and c.block.style.text.direction != .rtl and formatsFirst(c.block)) c.l.length(c.block.style.text.text_indent.value, 0) else 0;
        // In the order they stand in from the left.
        var order: [16]u32 = undefined;
        var count: usize = 0;
        for (frags, 0..) |f, k| {
            if (f.kind != .text or count == order.len) continue;
            var at = count;
            while (at > 0 and frags[order[at - 1]].x > f.x) : (at -= 1) order[at] = order[at - 1];
            order[at] = @intCast(k);
            count += 1;
        }
        for (order[0..count]) |k| {
            const f = &frags[k];
            const at = pen;
            if (f.tab) {
                f.width = (try letterTab(c)).width(at);
                f.x = at;
                pen = at +| f.width;
                continue;
            }
            const face = items[f.item].face orelse continue;
            const own = letter_mod.inkOf(c.l, face, c.text.items()[f.start..f.end], 0);
            if (!own.found) continue;
            f.x = at -| own.left;
            pen = at +| own.width();
            above = if (found) @max(above, own.above) else own.above;
            below = if (found) @max(below, own.below) else own.below;
            found = true;
        }
        if (found) {
            const high = above +| below;
            const ascent = if (central) @divFloor(high, 2) else above;
            for (frags) |*f| {
                if (f.kind == .text) f.y = f.y -| ln.baseline +| ascent;
            }
            ln.height = high;
            ln.baseline = ascent;
        }
        ln.top = y;
        y +|= ln.height;
        if (index == 0) result.first_baseline = ln.top +| ln.baseline;
        result.last_baseline = ln.top +| ln.baseline;
    }
    return y;
}

/// A block's least and greatest widths: its widest unit that cannot be
/// broken, and its widest line broken only where it must be.
pub fn intrinsic(l: *Layout, block: *Box) Error!flow.Sizes {
    var c = Content{ .l = l, .block = block, .inner = .{ .width = 0 }, .sizing = true };
    defer c.deinit();
    try c.begin();
    // An initial letter as wide as its text's ink and its indent (Blink's
    // `CalculateInitialLetterBoxInlineSize`, since 1.72).
    if (letter_mod.isLetter(l, block)) {
        const w = (try letterWidth(&c)) +| l.length(block.style.text.text_indent.value, 0);
        return .{ .min = w, .max = w };
    }
    var units: List(Unit) = .{};
    defer units.deinit(l.memory);
    try unitsOf(&c, &units);
    var s = flow.Sizes{};
    var run: i32 = 0;
    var run_hang: i32 = 0;
    // The hyphen the run shows where a line breaks after it.
    var run_hyphen: i32 = 0;
    var line_width: i32 = 0;
    // Where the tabs and ruby columns of the run and of the line stand
    // (`Pen`).
    var run_pen: Pen = .{};
    var line_pen: Pen = .{};
    var line_hang: i32 = 0;
    // What of that hangs away from the greatest width: spaces not kept.
    var line_gone: i32 = 0;
    // What of it the floats met on it take.
    var line_floats: i32 = 0;
    const indent_style = block.style.text.text_indent;
    const indent = Indent{ .amount = l.length(indent_style.value, 0), .hanging = indent_style.hanging, .each_line = indent_style.each_line, .formats_first = formatsFirst(block) };
    line_width = indent.of(true);
    // The places the word looked at may break at with a hyphen
    // (`hyphens: auto`), and the unit it ends before.
    var points: Points = .{};
    var word_end: u32 = 0;
    // Where the line of the greatest width began: its opening bracket
    // of `text-spacing-trim` as wide as there (`Content.startDelta`).
    var line_first: u32 = 0;
    // Where the run began, and whether a soft wrap began it: one that
    // starts a line of the block's own - its first, or one after a
    // forced break - has its opening bracket as wide as there too, as
    // Chrome 159 measures it; one after a soft wrap as wide as in the
    // text (since 1.70). Such a run is as far in as the block's
    // `text-indent` sets its line, as Chrome 159 counts it (since 1.70).
    var run_first: u32 = 0;
    var run_soft = false;
    run = indent.of(true);
    for (units.items(), 0..) |unit, index| {
        // Ideographic spaces at its end count, as Chrome counts them.
        var u = unit;
        if (u.ideographic) u.hang = 0;
        const out = c.items.items()[u.item];
        if (out.kind == .out) {
            // A float beside the line it is met on: its least width
            // alone, its greatest on the line (Blink's).
            if (out.box.out.floats()) {
                s.min = @max(s.min, u.least);
                // One that clears them goes below those before it.
                if (out.box.style.layout.clear != .none) {
                    s.max = @max(s.max, line_width);
                    line_width -|= line_floats;
                    line_floats = 0;
                }
                line_width +|= out.width;
                line_floats +|= out.width;
            }
            continue;
        }
        // Beside a ruby's edge, perhaps none (`ruby.gluedForLeast`).
        const edged = u.edge or (index > 0 and units.items()[index - 1].edge);
        if (u.break_before and !(edged and ruby.gluedForLeast(c.text.items(), c.items.items(), units.items(), index))) {
            s.min = @max(s.min, run -| run_hang +| run_hyphen);
            run = 0;
            run_hang = 0;
            run_pen = .{};
            run_first = @intCast(index);
            run_soft = !c.firstContent(units.items(), line_first, run_first);
        }
        run_hyphen = u.hyphen;
        const item = c.items.items()[u.item];
        const k: u32 = @intCast(index);
        if (c.auto_hyphens and item.kind == .text and k >= word_end) {
            const word = wordAround(units.items(), 0, k);
            word_end = word[1];
            _ = pointsOf(&c, units.items(), word[0], word[1], null, &points);
        }
        // Where the run's tabs and ruby columns stand (`Pen`).
        const at = run_pen.width(&c, units.items(), k, run);
        if (u.tab == null and item.kind == .text and wordBreakingOf(item.style) == .anywhere and !c.combined(item)) {
            // Each of its clusters may end a line.
            run = c.leastOfClusters(u, run, &s.min);
            run_hang = u.hang;
        } else if (c.auto_hyphens and points.inside(k)) {
            // Each piece of its word, with its hyphen, may end a line.
            run = c.leastOfPoints(u, k, &points, run, &s.min);
            run_hang = u.hang;
        } else {
            // A tab as wide as its stop makes it: on a line of its own
            // run for the least width, on its line for the greatest -
            // and a ruby column beside tabs as they make it.
            const least = (if (u.tab != null or u.hang_of != none) at else u.least) +| if (run_soft) 0 else c.startDelta(units.items(), run_first, k, false);
            run +|= least;
            // What hangs before a forced break hangs at its line's end
            // (since 1.76): `X <span style="white-space: pre-line">`
            // and its line feed is as wide as the `X`.
            if (!u.forced) run_hang = hangAfter(u, least, run_hang);
        }
        // The end of a text that does not wrap, where the block's words
        // break anywhere: a soft wrap for the least width, as Blink has
        // the boundaries of such boxes (since 1.76).
        if (wordBreakingOf(block.style) == .anywhere and line_breaking.nowrapBoundary(&c, units.items(), index)) {
            s.min = @max(s.min, run -| run_hang);
            run = 0;
            run_hang = 0;
            run_pen = .{};
            run_first = k + 1;
            run_soft = true;
        }
        const w = line_pen.width(&c, units.items(), k, line_width) +| c.startDelta(units.items(), line_first, k, false);
        line_width +|= w;
        if (!u.forced) {
            line_hang = hangAfter(u, w, line_hang);
            line_gone = if (u.kept and !u.edge) 0 else if (u.edge) line_gone else line_hang;
        }
        if (u.forced) {
            line_first = k + 1;
            run_first = k + 1;
            run_soft = false;
            s.max = @max(s.max, line_width -| line_gone);
            line_width = indent.of(indent.each_line);
            line_pen = .{};
            run_pen = .{};
            line_hang = 0;
            line_gone = 0;
            line_floats = 0;
            s.min = @max(s.min, run -| run_hang);
            run = indent.of(indent.each_line);
        }
    }
    s.min = @max(s.min, run -| run_hang);
    s.max = @max(s.max, line_width -| line_gone);
    s.max = @max(s.max, s.min);
    return s;
}

/// A marker Blink draws as a symbol of its own rather than its text
/// (`ListMarker::IsPredefinedSymbolMarker`, since 1.71): a bullet of
/// `disc`, `circle` or `square`, a triangle of `disclosure-open` or
/// `-closed`.
pub const Symbol = enum { bullet, disclosure };

/// The symbol `marker` is drawn as: a marker the builder found a symbol
/// (`Flags.symbol_marker`) - a bullet of those styles, else a triangle,
/// of the two styles or one that extends one -; null for any other.
pub fn symbolOf(marker: *const Box) ?Symbol {
    if (!marker.flags.symbol_marker) return null;
    const name = mem.span(marker.style.list.list_style_type.name);
    for ([_][]const u8{ "disc", "circle", "square" }) |n| {
        if (mem.eql(u8, name, n)) return .bullet;
    }
    return .disclosure;
}

/// How long Blink makes a symbol marker's text along its line
/// (`ListMarker::WidthOfSymbol`, since 1.71): a bullet's
/// (⌊2/3 ascent⌋ + 1) / 2 + 2 pixels, its font's ascent in whole pixels;
/// a triangle's 0.66 of the font's size; nothing at a size of 0.
pub fn symbolWidth(symbol: Symbol, face: *const Face) i32 {
    if (face.size <= 0) return 0;
    return switch (symbol) {
        .bullet => (@divTrunc(@divTrunc(@divTrunc(face.metrics.ascent, seam.unit) * 2, 3) + 1, 2) + 2) * seam.unit,
        .disclosure => @divTrunc(face.size * 66, 100),
    };
}

/// How far a list item's marker outside it reaches above the baseline
/// it is set on: a picture - `list-style-image`'s, or the `::marker`'s
/// `content` - its height, as `placeMarker` sizes it (since 1.62); a
/// text the ascent of the line Blink lays it out on (since 1.71) - its
/// own font's in its line height, and where that is `normal` those of
/// the fallbacks its text is drawn in, each in its own line, as a
/// line counts them (`Content.fallbackReach`). Where it reaches lower
/// than the item's first line's baseline, Blink pushes the content down
/// (`UnpositionedListMarker::AddToBox`): the first line where it is the
/// item's own (`Content.markerReach`), the child the line is in where it
/// is a block's (`flow.zig`), as an Armenian marker in Noto Sans
/// Armenian, a CJK one in Noto Sans CJK, a marker of a larger font
/// does. 0 without one.
pub fn markerAbove(l: *Layout, item: *const Box) Error!i32 {
    if (!item.flags.marker_outside) return 0;
    const marker = item.marker orelse return 0;
    const run = marker.first orelse return 0;
    if (run.picture) |picture| {
        const em = seam.fromPx(run.style.font.size);
        const size = pictures_mod.concrete(picture.naturalAt(run.style.effects.image_orientation_none, run.density / run.zoom), null, null, .{ em, em });
        return size[1];
    }
    const style = marker.style;
    const face = try l.face(style.font);
    var reach = verticalOf(l, style, face).ascent;
    if (style.font.line_height.kind != .normal) return reach;
    const text = run.text;
    for (text) |byte| {
        if (byte >= 0x80) break;
    } else return reach;
    var lines: [8]seam.Fonts.Line = undefined;
    const n = l.fonts.fallbacks(face.font, text, &lines);
    for (lines[0..n]) |line| {
        const m = seam.Metrics{ .ascent = line.ascent, .descent = line.descent, .line_gap = line.line_gap };
        reach = @max(reach, verticalLed(m.normalLineHeight(), m.ascent, m.descent).ascent);
    }
    return reach;
}

/// The line a list item that holds no line, and no block with one, has
/// for its marker outside it (since 1.71): its baseline, as far down as
/// its strut's ascent or the marker's (`markerAbove`), whichever is
/// further, and its height, that and the strut's descent - as Chrome 159
/// makes such an item as high as a line of its own with the marker on
/// it: 23 pixels for a decimal marker at 20 pixels in Liberation Serif,
/// 26 for an Armenian one in Noto Sans Armenian. Null without a marker
/// outside it, or in a vertical block.
pub fn emptyMarkerLine(l: *Layout, item: *const Box) Error!?[2]i32 {
    if (!item.flags.marker_outside or item.marker == null or item.frame.vertical()) return null;
    const strut = verticalOf(l, item.style, try l.face(item.style.font));
    const baseline = @max(strut.ascent, try markerAbove(l, item));
    return .{ baseline, baseline +| strut.descent };
}

/// A list item's marker outside it: beside its first line, at the
/// item's start side, the symbols of `disc` and its like set off as
/// Blink sets them.
pub fn placeMarker(l: *Layout, item: *Box) Error!void {
    const marker = item.marker orelse return;
    if (!item.flags.marker_outside) return;
    const run = marker.first orelse return;
    const content_start = item.border[left] + item.padding[left];
    if (run.picture) |picture| {
        // A picture - `list-style-image`'s, or the marker's `content` -:
        // its natural size, its bottom on the first line's baseline;
        // `list-style-image`'s 7 pixels from the text, as Blink sets it.
        // A drawn picture without a size an em square by default (CSS
        // Lists 3's 3.1).
        const em = seam.fromPx(run.style.font.size);
        const size = pictures_mod.concrete(picture.naturalAt(run.style.effects.image_orientation_none, run.density / run.zoom), null, null, .{ em, em });
        run.x = 0;
        run.y = 0;
        run.width = size[0];
        run.height = size[1];
        marker.width = size[0];
        marker.height = size[1];
        const offset = size[0] + if (marker.style.generated.content == .normal) 7 * seam.unit else 0;
        marker.x = if (item.style.text.direction == .rtl) item.width - item.border[right] - item.padding[right] + offset - size[0] else content_start - offset;
        // Without a line of its own, on the baseline of the empty line
        // the marker makes, its strut's - lowered as a line is where the
        // picture reaches higher (`Content.markerReach`, since 1.62).
        const baseline = item.first_baseline orelse blk: {
            const strut = try l.face(item.style.font);
            break :blk item.border[top] + item.padding[top] + @max(verticalOf(l, item.style, strut).ascent, size[1]);
        };
        marker.y = baseline - size[1];
        marker.first_baseline = size[1];
        return;
    }
    const face = try l.face(marker.style.font);
    const spacing = spacingOf(l, marker.style);
    // In a block of columns, set down its column (since 1.29): its line
    // split as the item's lines are, its baseline from its block-start
    // side - the under side's reach in a `vertical-lr` one, whose lines
    // are turned over (`flipLine`).
    const column: ?seam.Orientation = if (item.frame.vertical()) orientationIn(item.style.text.writing_mode, marker.style) else null;
    // A symbol as long as Blink makes it (`symbolWidth`, since 1.71), not
    // its character's advance.
    const shape = symbolOf(marker);
    const w = if (shape) |s| symbolWidth(s, face) else markerWidth(l, marker.style, face, run.text, spacing, column);
    const sides: [2]i32 = if (column) |o| o.sides(&face.metrics) else .{ face.metrics.ascent, face.metrics.descent };
    const a = face.metrics.ascent;
    // Blink sets a bullet ⌊2/3 ascent⌋ + 8 pixels before the text, a
    // triangle its square's side and 8 pixels (`InlineMarginsForOutside`;
    // 18.55 pixels at 16 pixels, since 1.71).
    const offset: i32 = if (shape) |s| switch (s) {
        .bullet => (@divTrunc(@divTrunc(a, seam.unit) * 2, 3) + 8) * seam.unit,
        .disclosure => w + 8 * seam.unit,
    } else w;
    marker.width = w;
    marker.height = sides[0] + sides[1];
    marker.x = if (item.style.text.direction == .rtl) item.width - item.border[right] - item.padding[right] + offset - w else content_start - offset;
    const before = if (item.frame == .lr) sides[1] else sides[0];
    const baseline = item.first_baseline orelse (item.border[top] + item.padding[top] + before);
    marker.y = baseline - before;
    marker.first_baseline = before;
}

/// The tabs of an outside marker's text: a line of its own, as Blink
/// lays the marker out - `tab-size` spaces of its own font, from its
/// start (since 1.78).
pub fn markerTab(l: *Layout, style: *const css.Style, face: *const box_mod.Face) Tab {
    const ts = style.text.tab_size;
    const size = if (ts.is_length) seam.fromPx(ts.value) else blk: {
        const spacing = spacingOf(l, style);
        const space = face.metrics.space + spacing.letter + spacing.word;
        break :blk seam.fromPx(ts.value * @as(f32, @floatFromInt(space)) / @as(f32, @floatFromInt(seam.unit)));
    };
    const m = face.metrics;
    const zero = if (m.zero > 0) m.zero else m.space;
    return .{ .size = size, .min = @divTrunc(zero, 2), .hangs = false };
}

/// How wide an outside marker's text across is - how long down a
/// column set as `column` says -: its pieces between tabs as the
/// bidirectional algorithm reads them (`widthInLevels`), each tab to
/// its stop (`markerTab`, since 1.78).
pub fn markerWidth(l: *Layout, style: *const css.Style, face: *const box_mod.Face, text: []const u8, spacing: seam.Spacing, column: ?seam.Orientation) i32 {
    if (mem.indexOfScalar(u8, text, '\t') == null) return markerPiece(l, style, face, text, spacing, column);
    const tab = markerTab(l, style, face);
    var total: i32 = 0;
    var it = mem.splitScalar(u8, text, '\t');
    var first = true;
    while (it.next()) |piece| {
        if (!first) total +|= tab.width(total);
        first = false;
        if (piece.len > 0) total +|= markerPiece(l, style, face, piece, spacing, column);
    }
    return total;
}

/// How long a piece of a marker's text is (`markerWidth`).
pub fn markerPiece(l: *Layout, style: *const css.Style, face: *const box_mod.Face, piece: []const u8, spacing: seam.Spacing, column: ?seam.Orientation) i32 {
    if (column) |o| return l.fonts.columnLength(face.font, piece, spacing, o, false);
    return widthInLevels(l, face.font, piece, spacing, style.text.direction == .rtl);
}

/// The string `block`'s `text-overflow` may end its lines with - its own,
/// or its parent's for an anonymous block - where it is one (as
/// `paint/text.textOverflowOf` takes it); null otherwise.
pub fn overflowString(block: *const Box) ?[]const u8 {
    const owner = if (block.flags.anonymous) (block.parent orelse return null) else block;
    const lay = owner.style.layout;
    const end = if (lay.text_overflow_pair) lay.text_overflow[if (owner.style.text.direction == .rtl) 0 else 1] else lay.text_overflow[0];
    if (end.kind != .string) return null;
    return mem.span(end.string orelse return null);
}

/// `c` put in again after its first line: that line in its own styles,
/// the rest in the boxes', and broken into lines again. Not inlined,
/// keeping `layout`'s frame small - the content made anew is as big as
/// `c`.
noinline fn restyleFirst(c: *Content, units: *List(Unit), spans: *List(Span), width: i32, indent: Indent, floats_mark: @import("float.zig").Mark) Error!void {
    const l = c.l;
    const next = units.items()[spans.items()[1].first];
    // Broken inside a word with a hyphen (`hyphenationOf`).
    const hyphenated = next.inside and units.items()[spans.items()[1].first - 1].hyphen > 0;
    const block = c.block;
    const inner = c.inner;
    c.deinit();
    c.* = .{ .l = l, .block = block, .inner = inner, .first = true, .switch_item = next.item, .switch_at = next.start };
    l.bfc.reset(floats_mark);
    try c.begin();
    units.len = 0;
    try unitsOf(c, units);
    for (units.items(), 0..) |u, k| {
        if (u.item >= c.switched_item) {
            c.first_end = @intCast(k);
            break;
        }
    }
    // It ends with its hyphen again, in its own style there.
    if (hyphenated and c.first_end != none) endFirstHyphenated(c, units.items());
    spans.len = 0;
    try breakLines(c, units, width, indent, spans);
}

/// `mark`, a `text-overflow` string, put after `text` with each run of
/// line breaks a space, and where it is there - zeros where `mark` has
/// none and is shown as it is. Not inlined, keeping `layout`'s frame
/// small.
noinline fn spacedMark(l: *Layout, text: *List(u8), mark: []const u8) Error![2]u32 {
    if (mem.indexOfAny(u8, mark, "\n\r\x0B\x0C\xC2\xE2") == null) return .{ 0, 0 };
    const start: u32 = @intCast(text.len);
    var i: usize = 0;
    var changed = false;
    while (i < mark.len) {
        var n = lineBreakAt(mark, i);
        if (n == 0) {
            try text.append(l.memory, mark[i]);
            i += 1;
            continue;
        }
        while (n != 0) {
            i += n;
            n = lineBreakAt(mark, i);
        }
        try text.append(l.memory, ' ');
        changed = true;
    }
    if (!changed) {
        text.len = start;
        return .{ 0, 0 };
    }
    return .{ start, @intCast(text.len) };
}

/// The length of the line break `text` has at `i`, or 0: a line feed,
/// carriage return, form feed, line tabulation, next line (U+0085), or
/// line or paragraph separator (U+2028, U+2029) - what a `text-overflow`
/// string shows as one space for each run of them, as Chrome does.
pub fn lineBreakAt(text: []const u8, i: usize) usize {
    if (i >= text.len) return 0;
    return switch (text[i]) {
        '\n', '\r', 0x0B, 0x0C => 1,
        0xC2 => if (i + 1 < text.len and text[i + 1] == 0x85) 2 else 0,
        0xE2 => if (i + 2 < text.len and text[i + 1] == 0x80 and (text[i + 2] == 0xA8 or text[i + 2] == 0xA9)) 3 else 0,
        else => 0,
    };
}
