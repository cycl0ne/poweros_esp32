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
const Room = struct {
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

const none: u32 = std.math.maxInt(u32);

/// An inline box open where the first line's content ended: its
/// measures and font past that line.
const Later = struct {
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
const Controls = struct { enter: []const u8 = "", exit: []const u8 = "" };

const lre = "\u{202A}";
const rle = "\u{202B}";
const pdf = "\u{202C}";
const lro = "\u{202D}";
const rlo = "\u{202E}";
const lri = "\u{2066}";
const rli = "\u{2067}";
const fsi = "\u{2068}";
const pdi = "\u{2069}";

/// An inline box's controls, by its `unicode-bidi` and `direction`, as
/// Blink puts them in: `isolate-override` an isolate that is first
/// strong around an override.
fn controlsOf(st: *const css.Style) Controls {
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
const Content = struct {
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

    fn deinit(c: *Content) void {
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
    fn styleOf(c: *const Content, b: *const Box) *const css.Style {
        if (c.first) {
            if (b.line) |ln| return c.fitStyle(ln);
        }
        return c.fitStyle(b.style);
    }

    /// `st`, or where the content is put in at a scale for `text-fit`
    /// (`fitting`) a copy of it with its font that many times as large,
    /// made once; `st` itself where there is not the memory.
    fn fitStyle(c: *const Content, st: *const css.Style) *const css.Style {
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
    fn begin(c: *Content) Error!void {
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

    /// The places of the text where `text-autospace: normal` puts a
    /// space (CSS Text 4's 6.4), as Blink's `InlineNode::
    /// ApplyTextAutoSpace` finds them: between an ideograph and a letter
    /// or numeral (`autospaceClass`) side by side in text items of
    /// `normal` - across the edges of inline boxes, not across an inline
    /// block, a forced break, a box out of the flow, a text set upright
    /// down a column or combined across it. The space is an eighth of
    /// the font size of the character before it (Blink's ideographic
    /// advance where the face has its own `水`, an em in the CJK faces),
    /// put after that character (`autospaceIn`), and none at the end of
    /// a line, as Chrome 159 lays it out.
    fn findAutospaces(c: *Content) Error!void {
        c.autospaces.clear();
        if (!c.l.text_autospace) return;
        const text = c.text.items();
        var last: AutospaceClass = .other;
        var amount: i32 = 0;
        // Where the character before began.
        var before: usize = 0;
        for (c.items.items()) |item| {
            switch (item.kind) {
                .open, .close => continue,
                .text => {},
                else => {
                    last = .other;
                    continue;
                },
            }
            if (item.end == item.start) continue;
            const st = item.style;
            if (st.text.text_autospace != .normal or c.standsDown(st) or c.combined(item)) {
                last = .other;
                continue;
            }
            // Chinese: its punctuation of `zhPunctuation` as letters.
            var chinese: ?bool = null;
            var i: usize = item.start;
            while (i < item.end) {
                const r = utf8.read(text[i..item.end]);
                i += @max(r.length, 1);
                var class = autospaceClass(c.l.unicode_base, r.char);
                // A mark is of the character it is on: no space before
                // it, the one after it as after that character.
                if (class == .mark) continue;
                if (class == .other and zhPunctuation(r.char)) {
                    if (chinese == null) chinese = isChinese(languageOf(c.l, item.box));
                    if (chinese.?) class = .letter;
                }
                const at = i - @max(r.length, 1);
                if ((class == .ideograph and last == .letter) or (class == .letter and last == .ideograph)) {
                    // After a run read from right to left, before the
                    // character of the run after it.
                    const ahead = c.levels_found and c.levelAt(@intCast(before)) & 1 != 0 and c.levelAt(@intCast(before)) != c.levelAt(@intCast(at));
                    try c.autospaces.append(c.l.memory, .{ .at = @intCast(at), .amount = amount, .ahead = ahead });
                }
                before = at;
                last = class;
                amount = @intFromFloat(@round(st.font.size * @as(f32, seam.unit) / 8));
            }
        }
    }

    /// The width `text-autospace` puts in the text from `start` to `end`
    /// (`findAutospaces`): after each of its characters a space follows,
    /// its last's too - and before each, its first's too, that follows a
    /// run read from right to left (`AutoSpace.ahead`).
    fn autospaceIn(c: *const Content, start: u32, end: u32) i32 {
        const all = c.autospaces.items();
        if (all.len == 0 or end <= start) return 0;
        var k = if (start > 0) autospaceAfter(all, start - 1) else 0;
        var sum: i32 = 0;
        while (k < all.len and all[k].at <= end) : (k += 1) {
            const a = all[k];
            if (if (a.ahead) a.at < end else a.at > start) sum +|= a.amount;
        }
        return sum;
    }

    /// The space `text-autospace` puts after the character before `at`
    /// (not `AutoSpace.ahead`): none at a line's end; 0 for none.
    fn autospaceEnding(c: *const Content, at: u32) i32 {
        const all = c.autospaces.items();
        if (all.len == 0 or at == 0) return 0;
        const k = autospaceAfter(all, at - 1);
        return if (k < all.len and all[k].at == at and !all[k].ahead) all[k].amount else 0;
    }

    /// The space `text-autospace` puts before the character at `at`
    /// after a run read from right to left (`AutoSpace.ahead`): a piece
    /// of text begun there is drawn after it (`buildLine`); 0 for none.
    fn autospaceAhead(c: *const Content, at: u32) i32 {
        const all = c.autospaces.items();
        if (all.len == 0 or at == 0) return 0;
        const k = autospaceAfter(all, at - 1);
        return if (k < all.len and all[k].at == at and all[k].ahead) all[k].amount else 0;
    }

    /// The first place of `findAutospaces` after `start` and before
    /// `limit`, where a piece of text drawn ends (`build`); else null.
    fn autospaceCut(c: *const Content, start: u32, limit: u32) ?u32 {
        const all = c.autospaces.items();
        if (all.len == 0) return null;
        const k = autospaceAfter(all, start);
        return if (k < all.len and all[k].at < limit) all[k].at else null;
    }

    /// The levels of the bidirectional algorithm of the block's text,
    /// where anything in it may be read from right to left: the block
    /// or an inline box in it does, or it has a character from U+0580
    /// on. The text is put to the seam with the controls CSS Writing
    /// Modes 3's 2.4.2 puts in for `unicode-bidi`, as Blink puts them in
    /// (`EnterInline`, `EnterBlock`), a U+FFFC for each box out of the
    /// flow as for an inline block, and a line feed for each forced
    /// break, a paragraph's end, with the embeddings, overrides and
    /// isolates open across it ended before it and begun again after.
    /// The block's `direction` is the level of its paragraphs, or each
    /// is at its first letter's of a direction where its `unicode-bidi`
    /// is `plaintext`. Where the seam has no levels the text is all at
    /// level 0 and only the paragraphs at the block's.
    fn resolveLevels(c: *Content) Error!void {
        const m = c.l.memory;
        const items = c.items.items();
        const text = c.text.items();
        const block_style = c.block.style;
        // Upright in a column, every character is a strong one read from
        // left to right (CSS Writing Modes 3's 5.1, since 1.29).
        if (c.columnOf(block_style) == .upright) return;
        const block_rtl = block_style.text.direction == .rtl;
        var rtl_box = false;
        for (items) |item| {
            if (item.kind == .open and item.box.style.text.direction == .rtl) rtl_box = true;
        }
        var wanted = block_rtl or rtl_box;
        if (!wanted) {
            for (text) |byte| {
                if (byte >= 0xD6) {
                    wanted = true;
                    break;
                }
            }
        }
        if (!wanted) return;

        // The text the algorithm reads, and where each item is in it.
        var bidi: List(u8) = .{};
        defer bidi.deinit(m);
        const at = m.alloc(u32, items.len) orelse return error.OutOfMemory;
        defer m.free(u32, at);
        var open: List(Controls) = .{};
        defer open.deinit(m);
        const block_controls: Controls = switch (block_style.box.unicode_bidi) {
            .bidi_override, .isolate_override => if (block_rtl) .{ .enter = rlo, .exit = pdf } else .{ .enter = lro, .exit = pdf },
            else => .{},
        };
        try bidi.appendSlice(m, block_controls.enter);
        for (items, 0..) |item, i| {
            at[i] = @intCast(bidi.len);
            switch (item.kind) {
                .open => {
                    const controls = controlsOf(item.box.style);
                    try bidi.appendSlice(m, controls.enter);
                    try open.append(m, controls);
                },
                .close => {
                    const controls = open.pop() orelse Controls{};
                    try bidi.appendSlice(m, controls.exit);
                },
                .text, .atomic => try bidi.appendSlice(m, text[item.start..item.end]),
                .out => try bidi.appendSlice(m, "\u{FFFC}"),
                .line_break => {
                    var k = open.len;
                    while (k > 0) {
                        k -= 1;
                        try bidi.appendSlice(m, open.items()[k].exit);
                    }
                    try bidi.appendSlice(m, block_controls.exit);
                    at[i] = @intCast(bidi.len);
                    try bidi.append(m, '\n');
                    try bidi.appendSlice(m, block_controls.enter);
                    for (open.items()) |controls| try bidi.appendSlice(m, controls.enter);
                },
            }
        }
        try bidi.appendSlice(m, block_controls.exit);
        // Each paragraph ends with a separator, the last too: its level
        // is the paragraph's (L1).
        try bidi.append(m, '\n');

        const levels = m.alloc(u8, bidi.len) orelse return error.OutOfMemory;
        defer m.free(u8, levels);
        const base: seam.Base = if (block_style.box.unicode_bidi == .plaintext) .first_strong else if (block_rtl) .right_to_left else .left_to_right;
        const found = c.l.fonts.levels(bidi.items(), base, levels);
        if (found) takeNextLevels(bidi.items(), levels) else @memset(levels, 0);
        c.levels_found = found;
        const paragraph_level: u8 = @intFromBool(block_rtl);

        try c.levels.reserve(m, text.len);
        c.levels.len = text.len;
        @memset(c.levels.items(), 0);
        try c.item_levels.reserve(m, items.len);
        c.item_levels.len = items.len;
        var nonzero = false;
        var first: u32 = 0;
        for (items, 0..) |item, i| {
            const level = levels[at[i]];
            c.item_levels.items()[i] = level;
            switch (item.kind) {
                .text, .atomic => @memcpy(c.levels.items()[item.start..item.end], levels[at[i]..][0 .. item.end - item.start]),
                .line_break => {
                    try c.paragraphs.append(m, .{ .first = first, .level = if (found) level else paragraph_level });
                    first = @intCast(i + 1);
                },
                else => {},
            }
        }
        try c.paragraphs.append(m, .{ .first = first, .level = if (found) levels[bidi.len - 1] else paragraph_level });
        for (c.levels.items()) |level| nonzero = nonzero or level != 0;
        for (c.item_levels.items()) |level| nonzero = nonzero or level != 0;
        for (c.paragraphs.items()) |p| nonzero = nonzero or p.level != 0;
        c.bidi = nonzero or rtl_box;
    }

    /// The level of the byte at `at` of the text: 0 where the lines keep
    /// the content's order.
    fn levelAt(c: *const Content, at: u32) u8 {
        if (!c.bidi or at >= c.levels.len) return 0;
        return c.levels.items()[at];
    }

    /// Whether a line may break between the characters of items `a` and
    /// `b`: as the nearest box both are in wraps (CSS Text 3's 5.1).
    fn wrapsBetween(c: *const Content, a: u32, b: u32) bool {
        const vs = c.vertical.items();
        var x = vs[a].parent;
        var y = vs[b].parent;
        var dx: u32 = 0;
        var dy: u32 = 0;
        var at = x;
        while (at != none) : (at = vs[at].parent) dx += 1;
        at = y;
        while (at != none) : (at = vs[at].parent) dy += 1;
        while (dx > dy) : (dx -= 1) x = vs[x].parent;
        while (dy > dx) : (dy -= 1) y = vs[y].parent;
        while (x != y) {
            x = vs[x].parent;
            y = vs[y].parent;
        }
        return wraps(if (x == none) c.block.style else c.items.items()[x].style);
    }

    /// Where the level that the byte at `at` has ends, before `end`.
    fn levelEnd(c: *const Content, at: u32, end: u32) u32 {
        if (!c.bidi) return end;
        const levels = c.levels.items();
        var e = at + 1;
        while (e < end and levels[e] == levels[at]) e += 1;
        return e;
    }

    /// The level of item `item`: its U+FFFC's, its line feed's, a
    /// text's first byte's.
    fn itemLevel(c: *const Content, item: u32) u8 {
        if (!c.bidi or item >= c.item_levels.len) return 0;
        return c.item_levels.items()[item];
    }

    /// The level of the paragraph item `item` is in: the block's
    /// `direction` where the lines keep the content's order.
    fn paragraphLevel(c: *const Content, item: u32) u8 {
        const ps = c.paragraphs.items();
        if (ps.len == 0) return @intFromBool(c.block.style.text.direction == .rtl);
        var k = ps.len;
        while (k > 1 and ps[k - 1].first > item) k -= 1;
        return ps[k - 1].level;
    }

    /// How far the text from `start` to `end` of text item `item`, one
    /// level's, moves the point, read in that level's direction: down
    /// its column in a block of columns. Shaped with the letters of its
    /// word beside it in the run it is shaped in (`aroundAt`), and with
    /// the letters it joins beside it joined (`joinsAt`; since 1.57) -
    /// down a column too, since 1.69.
    fn widthOf(c: *const Content, item: Item, start: u32, end: u32, spacing: seam.Spacing) i32 {
        return c.widthWith(item, start, end, spacing, c.aroundAt(start, end));
    }

    /// `widthOf` with the text `around` the piece it is shaped with: a
    /// side shaped so joins by it, the other with a zero width joiner
    /// where its letters join; where the seam shapes no text with what
    /// is around it, every side that joins with a joiner (since 1.57).
    /// Down a column the same, set as the column sets it
    /// (`seam.Fonts.lengthAround`, since 1.69).
    /// With `text-autospace`'s spaces in it (`autospaceIn`, since 1.73).
    fn widthWith(c: *const Content, item: Item, start: u32, end: u32, spacing: seam.Spacing, around: Around) i32 {
        return c.bareWidth(item, start, end, spacing, around) +| c.autospaceIn(start, end);
    }

    fn bareWidth(c: *const Content, item: Item, start: u32, end: u32, spacing: seam.Spacing, around: Around) i32 {
        if (c.symbolLength(item, start, end)) |length| return length;
        if (c.combined(item)) return combinedLength(item, start, end);
        const rtl = c.levelAt(start) & 1 != 0;
        const text = c.text.items();
        const font = item.face.?.font;
        const column = c.columnOf(item.style);
        const joins = c.joinsAt(start, end);
        if (around.any()) {
            const rest = Joins{ .before = joins.before and around.before == 0, .after = joins.after and around.after == 0 };
            if (shapedWidth(c.l, font, item.face.?.metrics.kerned, text[start - around.before .. start], text[start..end], text[end .. end + around.after], rest, spacing, column, rtl)) |width| return width;
        }
        if (joins.before or joins.after) return joinedWidth(c.l, font, text[start..end], joins, spacing, column, rtl);
        return c.l.fonts.lengthIn(font, text[start..end], spacing, column, rtl);
    }

    /// The bytes of the text before the piece from `start` to `end` and
    /// after it that it is shaped with (`Around`, since 1.57): where it
    /// begins a text item, the letters of its word at the end of the
    /// texts before it that are shaped in one run with it - and where it
    /// ends one, at the start of those after it -, as many as
    /// `most_around` characters. Blink shapes the texts of one font,
    /// spacing and direction together while what is between them is an
    /// inline box's edge with no margin, border or padding, aligned on
    /// the baseline and set apart for nothing bidirectional
    /// (`breaksShaping`): `ال<span>سل</span>ام` kerned and joined as
    /// `السلام`, `A<span>V</span>` kerned. A space ends the letters
    /// taken; none are taken across levels. Down a column too (since
    /// 1.69), from texts that stand as it does (`shapedAlike`), as Blink
    /// shapes vertical text: `国<span>：</span>` shaped as Han, in
    /// simplified Chinese its upright colon, Mongolian letters joined
    /// across a span; before, each item down a column was shaped by
    /// itself. A side of
    /// characters no text shows alone (`ignorable`) - a soft hyphen a
    /// line ends at, a joiner in a span of its own - is none (since
    /// 1.68): it joins nothing, and the piece is joined by it as
    /// `joinsAt` tells; before it, a shaper that takes them out, with no
    /// glyph before them, would give the piece's first glyph their
    /// cluster, as HarfBuzz does, and the glyph count as theirs.
    fn aroundAt(c: *const Content, start: u32, end: u32) Around {
        if (start >= end) return .{};
        return c.seen(start, end, .{ .before = c.shapedBefore(start), .after = c.shapedAfter(end) });
    }

    /// `around` of the piece from `start` to `end` without a side of
    /// characters no text shows alone (`aroundAt`).
    fn seen(c: *const Content, start: u32, end: u32, around: Around) Around {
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

    /// `aroundAt` within a line's text, from `from` to `to`: no letters of
    /// the lines before and after it, which a line's ends cut.
    fn aroundIn(c: *const Content, start: u32, end: u32, from: u32, to: u32) Around {
        var around = c.aroundAt(start, end);
        around.before = @intCast(@min(around.before, start -| from));
        around.after = @intCast(@min(around.after, to -| end));
        return c.seen(start, end, around);
    }

    /// The bidi level of the first or the last character from byte
    /// `from` to `to` that the bidirectional algorithm does not take out
    /// (`takenOut`) - the one a piece's text beside it is shaped with
    /// where it is of that level, as Blink shapes a run of one level: an
    /// override's start at a text's end has the level of the text after
    /// it (`takeNextLevels`), which is not shaped with the text before
    /// it (`a&#x202E;l&#x202D;<span>c</span>`). Null where all are
    /// embeddings' and overrides' starts and ends: a piece that shows
    /// nothing - an override's start alone, as `::before { content:
    /// "\202E" }` makes one - is shaped with nothing beside it, as the
    /// shaper gives what it takes out to the glyph beside it, which
    /// would be drawn twice. Where all are taken out but not all of
    /// those - a soft hyphen alone, a hyphen where a line ends at it -,
    /// the level of the first or last of them.
    fn shownLevel(c: *const Content, from: u32, to: u32, which: enum { first, last }) ?u8 {
        const text = c.text.items();
        const end = @min(to, @as(u32, @intCast(text.len)));
        if (from >= end) return null;
        switch (which) {
            .first => {
                var at: usize = from;
                var shows = false;
                while (at < end) {
                    const char_at: u32 = @intCast(at);
                    const char = utf8.next(text[0..end], &at);
                    if (!takenOut(char)) return c.levelAt(char_at);
                    if (!embedding(char)) shows = true;
                }
                return if (shows) c.levelAt(from) else null;
            },
            .last => {
                var at: u32 = end;
                var shows: ?u32 = null;
                while (at > from) {
                    const last = utf8.readLast(text[from..at]);
                    at -= @intCast(last.length);
                    if (!takenOut(last.char)) return c.levelAt(at);
                    if (shows == null and !embedding(last.char)) shows = at;
                }
                return if (shows) |one| c.levelAt(one) else null;
            },
        }
    }

    /// Whether text item `it` is shaped by itself, with no letters of the
    /// texts beside it (`aroundAt`): down a column of `text-orientation:
    /// mixed`, where Blink shapes each inline box's text apart - with
    /// the text about it as context, so that its letters still join
    /// (`joinsAt`), but neither kerned nor ligated with it: `A<span>V
    /// </span>A` down a column as long as `AVA` unkerned in Chrome 159,
    /// `AV<span>A</span>` as `AV` kerned and `A`, where turned sideways
    /// (`sideways`, `sideways-rl`) it is kerned as across (1.72). Not one
    /// of no script (`scriptless`), shaped after its ideograph for its
    /// script's forms.
    fn shapedAlone(c: *const Content, it: Item) bool {
        const o = c.columnOf(it.style) orelse return false;
        return o == .mixed and !c.scriptless(it);
    }

    /// How many bytes before byte `at`, which a text item begins at, the
    /// piece beginning there is shaped with (`aroundAt`).
    fn shapedBefore(c: *const Content, at: u32) u8 {
        const text = c.text.items();
        if (at == 0 or at >= text.len or isSpace(text[at])) return 0;
        const items = c.items.items();
        const k = c.textItemAt(at, .starting) orelse return 0;
        if (c.shapedAlone(items[k])) return 0;
        const level = c.shownLevel(at, c.items.items()[k].end, .first) orelse return 0;
        var from = at;
        var taken: u32 = 0;
        var j = k;
        while (j > 0) {
            j -= 1;
            const it = items[j];
            switch (it.kind) {
                .open => if (breaksShaping(it.box, .start)) break,
                .close => if (breaksShaping(it.box, .end)) break,
                .text => {
                    if (it.end == it.start) continue;
                    if (it.end != from) break;
                    if (!c.shapedAlike(it, items[k])) {
                        if (from == at and c.scriptless(items[k])) from = c.hanBefore(at, level);
                        break;
                    }
                    while (from > it.start and taken < most_around) {
                        const last = utf8.readLast(text[it.start..from]);
                        const char_at: u32 = from - @as(u32, @intCast(last.length));
                        if (last.char < 0x80 and isSpace(@intCast(last.char))) return @intCast(at - from);
                        if (c.levelAt(char_at) != level) return @intCast(at - from);
                        from = char_at;
                        taken += 1;
                    }
                    if (from > it.start) break;
                },
                else => break,
            }
        }
        return @intCast(at - from);
    }

    /// How many bytes after byte `at`, which a text item ends at, the
    /// piece ending there is shaped with (`aroundAt`).
    fn shapedAfter(c: *const Content, at: u32) u8 {
        const text = c.text.items();
        if (at == 0 or at >= text.len) return 0;
        // A piece that ends in a space is shaped with the one character
        // after it, which the space kerns with (`edgeKerning`), and one
        // that ends in a letter with the one space after it but for one
        // taken out at the end (`spacesTakenOut`): Blink shapes the run
        // whole across the edges of inline boxes (`<span>FIRST</span> `
        // kerned as `FIRST `).
        const spaced = isSpace(text[at - 1]);
        if (spaced and text[at - 1] != ' ') return 0;
        const items = c.items.items();
        const k = c.textItemAt(at, .ending) orelse return 0;
        if (spaced) {
            // Not where the space is of the script before it and what
            // follows of another (`spaceScriptDiffers`, 1.72).
            var next: usize = at;
            if (c.spaceScriptDiffers(at - 1, utf8.next(text, &next))) return 0;
        }
        if (c.shapedAlone(items[k])) return 0;
        const level = c.shownLevel(c.items.items()[k].start, at, .last) orelse return 0;
        var to = at;
        var taken: u32 = 0;
        var j = k + 1;
        while (j < items.len) : (j += 1) {
            const it = items[j];
            switch (it.kind) {
                .open => if (breaksShaping(it.box, .start)) break,
                .close => if (breaksShaping(it.box, .end)) break,
                .text => {
                    if (it.end == it.start) continue;
                    if (it.start != to) break;
                    if (!c.shapedAlike(it, items[k])) {
                        if (to == at and c.scriptless(items[k])) to = c.hanAfter(at, level);
                        break;
                    }
                    while (to < it.end and taken < most_around) {
                        var next: usize = to;
                        const char = utf8.next(text[0..it.end], &next);
                        if (c.levelAt(to) != level) return @intCast(to - at);
                        if (char < 0x80 and isSpace(@intCast(char))) {
                            const kerns = !spaced and char == ' ' and taken == 0 and !c.spacesTakenOut(it, to);
                            return @intCast((if (kerns) next else to) - at);
                        }
                        to = @intCast(next);
                        taken += 1;
                        if (spaced) return @intCast(to - at);
                    }
                    if (to < it.end) break;
                },
                else => break,
            }
        }
        return @intCast(to - at);
    }

    /// Where the ideograph, kana or hangul nearest before byte `at` of
    /// the text begins, with nothing but fullwidth punctuation between
    /// (`seam.Fonts.scriptlessChar`) - at most `most_around` characters,
    /// all of `level` -, which a text of no script at `at` is shaped
    /// after (`scriptless`); `at` where there is none. Blink gives a
    /// character of no script the script of the text before it in the
    /// whole paragraph, across inline boxes and the texts in other
    /// faces between: `国<b>）</b>’` shapes the quote as Han, in
    /// simplified Chinese its corner bracket down a column, as the one
    /// in `国）’` (since 1.69; before, only an ideograph just before it).
    fn hanBefore(c: *const Content, at: u32, level: u8) u32 {
        const text = c.text.items();
        var from = at;
        var taken: u32 = 0;
        while (from > 0 and taken < most_around) : (taken += 1) {
            const last = utf8.readLast(text[0..from]);
            const char_at: u32 = from - @as(u32, @intCast(last.length));
            if (c.levelAt(char_at) != level) return at;
            if (ofHan(last.char)) return char_at;
            if (!seam.Fonts.scriptlessChar(last.char)) return at;
            from = char_at;
        }
        return at;
    }

    /// Where the ideograph, kana or hangul nearest after byte `at` ends,
    /// with nothing but fullwidth punctuation between (`hanBefore`);
    /// `at` where there is none.
    fn hanAfter(c: *const Content, at: u32, level: u8) u32 {
        const text = c.text.items();
        var to: usize = at;
        var taken: u32 = 0;
        while (to < text.len and taken < most_around) : (taken += 1) {
            if (c.levelAt(@intCast(to)) != level) return at;
            var next = to;
            const char = utf8.next(text, &next);
            if (ofHan(char)) return @intCast(next);
            if (!seam.Fonts.scriptlessChar(char)) return at;
            to = next;
        }
        return at;
    }

    /// The text item, of some bytes, that begins at byte `at` - or ends
    /// there.
    fn textItemAt(c: *const Content, at: u32, side: enum { starting, ending }) ?u32 {
        const items = c.items.items();
        // The first item that ends at `at` or after it: the items are in
        // the order of the text.
        var lo: usize = 0;
        var hi: usize = items.len;
        while (lo < hi) {
            const mid = lo + (hi - lo) / 2;
            if (items[mid].end < at) lo = mid + 1 else hi = mid;
        }
        var i = lo;
        while (i < items.len and items[i].start <= at) : (i += 1) {
            const item = items[i];
            if (item.kind != .text or item.end == item.start) continue;
            if (if (side == .starting) item.start == at else item.end == at) return @intCast(i);
        }
        return null;
    }

    /// Whether two text items are shaped in one run (`aroundAt`): in one
    /// face, with the same letter and word spacing, neither set upright
    /// as one. A bracket or dot `text-spacing-trim` set apart is of the
    /// run of its face before it was (`trimPlain`; since 1.67), halved
    /// or whole, as Blink shapes the run with `halt` on it alone: a
    /// fullwidth colon shaped as Han beside its ideographs, in the
    /// language's forms. Down a column, two set in one orientation
    /// (`text-orientation`), as Blink's font for vertical text is of its
    /// orientation (since 1.69).
    fn shapedAlike(c: *const Content, a: Item, b: Item) bool {
        if (c.combined(a) or c.combined(b)) return false;
        if (a.face != b.face and c.trimPlain(a) != c.trimPlain(b)) return false;
        if (c.column and c.columnOf(a.style) != c.columnOf(b.style)) return false;
        const sa = spacingOf(c.l, a.style);
        const sb = spacingOf(c.l, b.style);
        return sa.letter == sb.letter and sa.word == sb.word;
    }

    /// Whether a text item is of fullwidth punctuation alone - the
    /// brackets, dots and colons of CJK text -, which is of no script:
    /// it is shaped with the one ideograph, kana or hangul beside it in
    /// another face (`shapedBefore`, `shapedAfter`; since 1.67), so it
    /// is shaped as that script, in the language's forms - as Blink
    /// shapes each text in the script the paragraph's text around it
    /// gives it: a colon in a `<span>` of its own in simplified
    /// Chinese at the left of its square.
    fn scriptless(c: *const Content, it: Item) bool {
        if (it.kind != .text or it.end == it.start) return false;
        return seam.Fonts.scriptless(c.text.items()[it.start..it.end]);
    }

    /// The face a text item is in apart from `text-spacing-trim`: a
    /// bracket's or dot's of `trims` its plain one, which it is halved
    /// from (since 1.67); any other's its own.
    fn trimPlain(c: *const Content, it: Item) ?*const Face {
        const trims = c.trims.items();
        if (trims.len == 0) return it.face;
        const items = c.items.items();
        // The trims are in the order of their items, so of their text.
        var lo: usize = 0;
        var hi: usize = trims.len;
        while (lo < hi) {
            const mid = lo + (hi - lo) / 2;
            if (items[trims[mid].item].start < it.start) lo = mid + 1 else hi = mid;
        }
        if (lo < trims.len and items[trims[lo].item].start == it.start and items[trims[lo].item].end == it.end) return trims[lo].plain;
        return it.face;
    }

    /// The letters the text from `start` to `end` joins beside it
    /// (`joinsOf`) - down columns too since 1.69, as Blink shapes a
    /// text with the text beside it in its context there as across:
    /// Mongolian letters joined across a span in italics.
    fn joinsAt(c: *const Content, start: u32, end: u32) Joins {
        var joins = joinsOf(c.l.unicode_base, c.text.items(), start, end);
        if (joins.before and c.partsAt(start)) joins.before = false;
        if (joins.after and c.partsAt(end)) joins.after = false;
        return joins;
    }

    /// Whether the letters on either side of byte `at` of the text are
    /// kept apart, not joined (`joinsAt`), as Chrome sets them (since
    /// 1.57): by a forced break - a line feed in Blink's text -, or an
    /// inline box set apart for the bidirectional algorithm beginning or
    /// ending there - `unicode-bidi: isolate`, `isolate-override` or
    /// `plaintext`, a `<bdi>`, an element with `dir`. A float or a box
    /// positioned absolutely between them keeps them joined, as in
    /// Chrome; an inline block is a U+FFFC in the text, which joins
    /// nothing.
    fn partsAt(c: *const Content, at: u32) bool {
        const items = c.items.items();
        // The first item that ends at `at` or after it: the items are
        // in the order of the text.
        var lo: usize = 0;
        var hi: usize = items.len;
        while (lo < hi) {
            const mid = lo + (hi - lo) / 2;
            if (items[mid].end < at) lo = mid + 1 else hi = mid;
        }
        var i = lo;
        while (i < items.len and items[i].start <= at) : (i += 1) {
            const item = items[i];
            if (item.start != at) continue;
            switch (item.kind) {
                .line_break => return true,
                .open, .close => switch (item.box.style.box.unicode_bidi) {
                    .isolate, .isolate_override, .plaintext => return true,
                    else => {},
                },
                .text, .atomic, .out => {},
            }
        }
        return false;
    }

    /// How far the word from `start` to `word_end` of text item `item`
    /// moves the point, with its spaces after it up to `end`: kerned
    /// with the first of them (`spaceKerning`), at a line's end too where
    /// they hang - Chrome counts a glyph's kerning in its advance (`xx
    /// AAAA` fits 61.36 pixels of Liberation Sans, its `A` and space 0.88
    /// closer).
    fn wordWidth(c: *const Content, item: Item, start: u32, word_end: u32, end: u32, spacing: seam.Spacing) i32 {
        // A word that begins with spaces of the script before them -
        // where the level changes after another script - shaped apart
        // from them, as its fragment is (`scriptCut`, 1.72).
        if (start < word_end and c.text.items()[start] == ' ') {
            if (c.scriptCut(item, start, word_end)) |cut| {
                if (cut == start + 1 or mem.allEqual(u8, c.text.items()[start .. cut - 1], ' ')) {
                    return c.widthOf(item, start, cut, spacing) + c.wordWidth(item, cut, word_end, end, spacing);
                }
            }
        }
        const word = c.widthOf(item, start, word_end, spacing);
        if (word_end == start or word_end == end) return word;
        if (c.spacesTakenOut(item, word_end)) return word;
        return word + c.spaceKerning(item, word_end, .left);
    }

    /// Whether the spaces of text item `item` from byte `at` on are the
    /// last of the block's text, or of its line before a forced break -
    /// nothing after them but boxes ending, boxes out of the flow and
    /// spaces - and collapse: Blink takes such spaces out of the text
    /// before it shapes it (`NGInlineItemsBuilder`'s trailing
    /// collapsible space), so the word before them is not kerned with
    /// them - ` PA ` floated as wide as `PA` in Liberation Sans, where
    /// the spaces a line wraps at hang and are shaped with it.
    fn spacesTakenOut(c: *const Content, item: Item, at: u32) bool {
        const collapse = item.style.text.white_space_collapse;
        if (collapse != .collapse and collapse != .preserve_breaks) return false;
        const text = c.text.items();
        if (item.end > text.len or at > item.end) return false;
        for (text[at..item.end]) |char| switch (char) {
            ' ', '\t' => {},
            '\n' => if (collapse == .preserve_breaks) return true,
            else => return false,
        };
        const items = c.items.items();
        const k = c.textItemAt(item.start, .starting) orelse return false;
        for (items[k + 1 ..]) |next| switch (next.kind) {
            .close, .out => {},
            .line_break => return true,
            .text => for (text[next.start..next.end]) |char| switch (char) {
                ' ', '\t' => {},
                '\n' => if (next.style.text.white_space_collapse == .preserve_breaks) return true,
                else => return false,
            },
            else => return false,
        };
        return true;
    }

    /// How far the spaces from `word_end` to `end` of text item `item`
    /// move the point: each its font's space with the spacing - as they
    /// stand down a column -, the last kerned with what goes on after it
    /// (`spaceKerning`).
    fn spacesWidth(c: *const Content, item: Item, word_end: u32, end: u32, spacing: seam.Spacing) i32 {
        if (end == word_end) return 0;
        if (c.symbolLength(item, word_end, end)) |length| return length;
        if (c.column) return c.widthOf(item, word_end, end, spacing);
        const spaces: i32 = @intCast(end - word_end);
        const edge = if (end == item.end) c.edgeKerning(item) else 0;
        return spaces * (item.face.?.metrics.space + spacing.letter + spacing.word) + c.spaceKerning(item, end - 1, .right) + edge;
    }

    /// The text item shaped in one run with the text item `k` after it,
    /// across the edges of inline boxes that do not break a run
    /// (`shapedAfter`): the one starting where it ends; null for none.
    fn runAfter(c: *const Content, k: u32) ?u32 {
        const items = c.items.items();
        const own = items[k];
        var j: usize = k + 1;
        while (j < items.len) : (j += 1) {
            const it = items[j];
            switch (it.kind) {
                .open => if (breaksShaping(it.box, .start)) return null,
                .close => if (breaksShaping(it.box, .end)) return null,
                .text => {
                    if (it.end == it.start) continue;
                    if (it.start != own.end or !c.shapedAlike(it, own)) return null;
                    return @intCast(j);
                },
                else => return null,
            }
        }
        return null;
    }

    /// The kerning of the space text item `item` ends with with the
    /// first character of the text item after it in the run
    /// (`runAfter`), as `spaceKerning` has it inside an item and as the
    /// piece is shaped with it (`shapedAfter`) - Blink shapes the run
    /// whole, across the edges of inline boxes (` <span>Second` as
    /// ` Second`). None where there is no such item, and where that
    /// begins with a space too or the item does not end with one.
    fn edgeKerning(c: *const Content, item: Item) i32 {
        if (!item.face.?.metrics.kerned or c.column or c.combined(item) or item.end <= item.start) return 0;
        const k = c.textItemAt(item.start, .starting) orelse return 0;
        const next = c.items.items()[c.runAfter(k) orelse return 0];
        const text = c.text.items();
        const last = utf8.readLast(text[item.start..item.end]);
        const from: u32 = item.end - @as(u32, @intCast(last.length));
        var after: usize = next.start;
        const first = utf8.next(text[0..next.end], &after);
        const to: u32 = @intCast(after);
        if (last.char != ' ' or first == ' ' or isSpace(text[next.start])) return 0;
        if (c.levelAt(from) != c.levelAt(to - 1)) return 0;
        if (c.spaceScriptDiffers(from, first)) return 0;
        const unspaced: seam.Spacing = .{};
        // The two together and each alone, none shaped with what is
        // beside them: the space alone is shaped with the character
        // after it (`shapedAfter`), which took the kerning out of both
        // sides (`Y<span>A </span>Y` 0.72 pixels wider than Chrome's in
        // 40 pixels of Liberation Sans), and the two together with what
        // follows them, which counted its kerning twice (1.72).
        const alone: Around = .{};
        return c.widthWith(item, from, to, unspaced, alone) - c.widthWith(item, from, item.end, unspaced, alone) - c.widthWith(next, next.start, to, unspaced, alone);
    }

    /// The kerning of the space at `space` in text item `item` with the
    /// character on its `side` in the item, of its level: the two read
    /// apart less the two read together, as a browser shapes an item
    /// whole (Chrome: `die Ausleihzah-` in 179.66 pixels of Liberation
    /// Sans, not 180.55, its space before `A` 0.88 narrower). 0 where the
    /// font's measures are not kerned ones (`Metrics.kerned`), down a
    /// column of text set upright (`text-orientation: upright`), in text
    /// set upright as one. Down a column of text turned sideways - Latin
    /// in one of `mixed` - as across (1.72): Chrome 159 kerns `Y ` before
    /// a span there as `Y A`.
    fn spaceKerning(c: *const Content, item: Item, space: u32, side: enum { left, right }) i32 {
        if (!item.face.?.metrics.kerned or c.columnOf(item.style) == .upright or c.combined(item)) return 0;
        const text = c.text.items();
        var from = space;
        var to = space + 1;
        switch (side) {
            .left => {
                if (space <= item.start) return 0;
                from = space - 1;
                while (from > item.start and text[from] & 0xC0 == 0x80) from -= 1;
            },
            .right => {
                if (to >= item.end) return 0;
                const next = text[to];
                if (next == ' ' or next == '\t' or next == '\n') return 0;
                const size: u32 = std.unicode.utf8ByteSequenceLength(next) catch 1;
                to = @min(to + size, item.end);
                var after: usize = space + 1;
                if (c.spaceScriptDiffers(space, utf8.next(text[0..to], &after))) return 0;
            },
        }
        if (c.levelAt(from) != c.levelAt(to - 1)) return 0;
        const unspaced: seam.Spacing = .{};
        // Kept with the layout for the bytes it was measured from and
        // how, which make it (`flow.Layout.keptMeasure`): a page of
        // words measures most of its pairs once, not each word's three
        // times more (1.72).
        const pieces = [3][2]u32{ .{ from, to }, if (side == .left) .{ from, space } else .{ space + 1, to }, .{ space, space + 1 } };
        var key: [48]u8 = undefined;
        var key_len: usize = 0;
        var lo: u32 = from;
        var hi: u32 = to;
        var arounds: [3]Around = undefined;
        // Pieces inside the item, none at its edges, are shaped with
        // nothing around them (`aroundAt`), as no item begins or ends
        // inside another.
        const inside = from > item.start and to < item.end;
        for (pieces, 0..) |piece, i| {
            arounds[i] = if (inside) .{} else c.aroundAt(piece[0], piece[1]);
            lo = @min(lo, piece[0] - arounds[i].before);
            hi = @max(hi, piece[1] + arounds[i].after);
        }
        const how: u8 = @intFromBool(side == .left);
        if (hi - lo <= key.len - 16) {
            for (pieces, arounds) |piece, around| {
                const joins = c.joinsAt(piece[0], piece[1]);
                key[key_len..][0..5].* = .{ @intCast(piece[0] - lo), @intCast(piece[1] - lo), around.before, around.after, @as(u8, @intFromBool(joins.before)) | @as(u8, @intFromBool(joins.after)) << 1 | (c.levelAt(piece[0]) & 1) << 2 };
                key_len += 5;
            }
            key[key_len] = if (c.columnOf(item.style)) |o| @intFromEnum(o) + 1 else 0;
            key_len += 1;
            @memcpy(key[key_len..][0 .. hi - lo], text[lo..hi]);
            key_len += hi - lo;
            if (c.l.keptMeasure(item.face.?, key[0..key_len], how)) |kern| return kern;
        } else key_len = 0;
        const other = c.widthWith(item, pieces[1][0], pieces[1][1], unspaced, arounds[1]);
        const kern = c.widthWith(item, from, to, unspaced, arounds[0]) - other - c.widthWith(item, space, space + 1, unspaced, arounds[2]);
        if (key_len > 0) c.l.keepMeasure(item.face.?, key[0..key_len], how, kern);
        return kern;
    }

    /// Whether the space at `space` is of another script than the
    /// character `after` it: Blink gives a space the script of the text
    /// before it (`ScriptRunIterator`) and shapes it in that run, not
    /// with what follows - `ם T` not kerned as ` T`, Chrome 159 0.73
    /// pixels wider in 40 pixels of Liberation Sans (1.72). Not where
    /// nothing before it has a script, nor before a character of none;
    /// Han and kana go together.
    fn spaceScriptDiffers(c: *const Content, space: u32, after: u32) bool {
        const next = c.scriptOf(after);
        if (next == unicode.SCRIPT_COMMON or next == unicode.SCRIPT_INHERITED) return false;
        const text = c.text.items();
        var at: usize = space;
        var looked: u32 = 0;
        while (at > 0 and looked < most_script_back) : (looked += 1) {
            const last = utf8.readLast(text[0..at]);
            at -= last.length;
            const own = c.scriptOf(last.char);
            if (own == unicode.SCRIPT_COMMON or own == unicode.SCRIPT_INHERITED) continue;
            return own != next and !(ideographic(own) and ideographic(next));
        }
        return false;
    }

    /// The script of `char` (`unicode.CharScript`): an ASCII letter's
    /// Latin and the rest of ASCII common, as Unicode has them, without
    /// asking the library - a page of words asks for most of its spaces.
    fn scriptOf(c: *const Content, char: u32) u32 {
        if (char < 0x80) return if (std.ascii.isAlphabetic(@intCast(char))) script_latin else unicode.SCRIPT_COMMON;
        return c.l.unicode_base.CharScript(char, unicode.UNICODE_SCRIPT);
    }

    /// The place after the first space from `from` to `to` of text item
    /// `item` - not its last byte - that is of another script than what
    /// follows it (`spaceScriptDiffers`); null for none, and where the
    /// item's font's measures are not kerned ones, the space shaped
    /// with it then changing nothing.
    fn scriptCut(c: *const Content, item: Item, from: u32, to: u32) ?u32 {
        if (!item.face.?.metrics.kerned or c.column or to <= from + 1) return null;
        const text = c.text.items();
        var at = from;
        while (at + 1 < to) : (at += 1) {
            if (text[at] != ' ') continue;
            const next = text[at + 1];
            if (next == ' ' or next == '\t' or next == '\n') continue;
            // Letters of Latin on both sides are of one script.
            const before: u8 = if (at > 0) text[at - 1] else ' ';
            if (next < 0x80 and before < 0x80 and std.ascii.isAlphanumeric(before)) continue;
            var after: usize = at + 1;
            if (c.spaceScriptDiffers(at, utf8.next(text[0..to], &after))) return at + 1;
        }
        return null;
    }

    /// How far `text` in text item `item`'s font moves the point, read
    /// as `rtl` says: down its column in a block of columns.
    fn lengthOf(c: *const Content, item: Item, text: []const u8, spacing: seam.Spacing, rtl: bool) i32 {
        if (c.column) return c.l.fonts.lengthIn(item.face.?.font, text, spacing, c.columnOf(item.style), rtl);
        return c.l.fonts.widthRead(item.face.?.font, text, spacing, rtl);
    }

    /// The text beside the piece from `start` to `end` of text fragment
    /// `f` that it is shaped with where a justified line cuts the
    /// fragment there (`justify`, since 1.67): at the fragment's ends
    /// what the fragment is shaped with (`aroundIn`), else as many as
    /// `most_around` characters of its text beside the piece and of
    /// that - no space among them, none on a side the piece has a space
    /// at; down columns too since 1.69 -, as the whole fragment was shaped: a
    /// fullwidth colon cut from the ideographs before it still shaped
    /// as Han, in its language's forms, as Blink shapes a line before
    /// it justifies it. A side of characters no text shows alone is
    /// none (`seen`).
    fn pieceAround(c: *const Content, f: box_mod.Fragment, start: u32, end: u32) Around {
        if (start >= end) return .{};
        const text = c.text.items();
        var around: Around = .{ .before = f.around_before, .after = f.around_after };
        if (start > f.start) {
            const low = f.start - f.around_before;
            var from = start;
            var taken: u32 = 0;
            if (!isSpace(text[start])) while (from > low and taken < most_around) {
                const last = utf8.readLast(text[low..from]);
                if (last.char < 0x80 and isSpace(@intCast(last.char))) break;
                from -= @intCast(last.length);
                taken += 1;
            };
            around.before = @intCast(@min(start - from, std.math.maxInt(u8)));
        }
        if (end < f.end) {
            const high = f.end + f.around_after;
            var to = end;
            var taken: u32 = 0;
            if (!isSpace(text[end - 1])) while (to < high and taken < most_around) {
                var next: usize = to;
                const char = utf8.next(text[0..high], &next);
                if (char < 0x80 and isSpace(@intCast(char))) break;
                to = @intCast(next);
                taken += 1;
            };
            around.after = @intCast(@min(to - end, std.math.maxInt(u8)));
        }
        return c.seen(start, end, around);
    }

    /// How wide the piece from `start` to `end` of text fragment `f` is
    /// with `spacing`, shaped with the text beside it (`pieceAround`) as
    /// it is drawn - down its column in a block of columns.
    fn pieceLength(c: *const Content, item: Item, f: box_mod.Fragment, start: u32, end: u32, spacing: seam.Spacing) i32 {
        if (c.symbolLength(item, start, end)) |length| return length;
        const text = c.text.items();
        const around = c.pieceAround(f, start, end);
        if (around.any() and !c.combined(item)) {
            if (c.l.fonts.lengthAround(item.face.?.font, text[start - around.before .. start], text[start..end], text[end .. end + around.after], spacing, c.columnOf(item.style), f.rtl())) |w| return w;
        }
        return c.lengthOf(item, text[start..end], spacing, f.rtl());
    }

    /// The block's own marker `b` where it is inside and Blink sets it
    /// as a symbol (`symbolOf`, since 1.71): which symbol.
    fn insideSymbol(c: *const Content, b: *const Box) ?Symbol {
        const marker = c.block.marker orelse return null;
        if (b != marker or c.block.flags.marker_outside) return null;
        // `list-style-image`'s picture in its place is set off as a
        // picture is (`Builder.makeMarker`).
        const run = b.first orelse return null;
        if (run.kind != .text) return null;
        return symbolOf(b);
    }

    /// The length of the piece from `start` to `end` of a text item of
    /// an inside marker Blink sets as a symbol (`insideSymbol`): the
    /// symbol's width (`symbolWidth`) for its first character, which is
    /// the symbol, nothing for the suffix's space after it - as Blink
    /// measures the marker's whole text (`LineBreaker`, since 1.71);
    /// null for any other text.
    inline fn symbolLength(c: *const Content, item: Item, start: u32, end: u32) ?i32 {
        const symbol = c.symbol orelse return null;
        if (item.kind != .text or item.box.parent != c.block.marker) return null;
        if (start > item.start or end <= item.start) return 0;
        return symbolWidth(symbol, item.face.?);
    }

    /// Whether text item `item` is set across as one upright unit
    /// (`combinedIn`, since 1.34).
    fn combined(c: *const Content, item: Item) bool {
        return c.combines and item.kind == .text and combinedIn(c.block.style.text.writing_mode, item.style);
    }

    /// Whether `style` is the line's own in a select's inner block, its
    /// `line-height` `normal`: as high as its font's ascent and descent
    /// without the gap the font asks between lines, as Chrome's select's
    /// line is, whatever it looks like (measured in Liberation Sans and
    /// Serif from 13.33 to 40 pixels: a pixel less than a block's from
    /// 16; since 1.46).
    fn menuLine(c: *const Content, style: *const css.Style) bool {
        if (style != c.block.style or !c.block.flags.field_inner or style.font.line_height.kind != .normal) return false;
        const field = c.block.parent orelse return false;
        return field.field == .menu;
    }

    /// How far the fonts other than its own that the text from `start`
    /// to `end` of text item `item` is drawn in reach above the line it
    /// stands on and below it, each with the leading its own line asks
    /// (`seam.Fonts.fallbacks`): what a line counts of them where the
    /// item's `line-height` is `normal`, as Blink unites the fonts a text
    /// is drawn in into its box's (`InlineBoxState::AccumulateUsedFonts`,
    /// since 1.57) - in a block of columns, each font's line split as
    /// its orientation splits it (`verticalIn`). Null where it is drawn
    /// in its own font alone, which a text of ASCII is taken to be, or
    /// its line height is not `normal`.
    ///
    /// A text `text-fit` scales counts its own font too: its line, with
    /// its leading split, at the size the text was laid out at, scaled
    /// (`Face.fit_from`) - Blink's shape result is of that size, the
    /// half of the leading above down to a whole pixel there (since
    /// 1.73): its line box that much higher than its strut alone.
    fn fallbackReach(c: *const Content, item: Item, start: u32, end: u32) ?[2]i32 {
        if (item.kind != .text or item.style.font.line_height.kind != .normal or c.menuLine(item.style)) return null;
        const face = item.face orelse return null;
        var reach: [2]i32 = .{ std.math.minInt(i32), std.math.minInt(i32) };
        if (face.fit_from) |base| if (c.columnOf(item.style) == null) {
            const v = verticalLed(base.metrics.normalLineHeight(), base.metrics.ascent, base.metrics.descent);
            const s: f64 = face.fit;
            reach = .{ @intFromFloat(@round(@as(f64, @floatFromInt(v.ascent)) * s)), @intFromFloat(@round(@as(f64, @floatFromInt(v.descent)) * s)) };
        };
        const own: ?[2]i32 = if (reach[0] == std.math.minInt(i32)) null else reach;
        const text = c.text.items()[@min(start, c.text.len)..@min(end, c.text.len)];
        for (text) |byte| {
            if (byte >= 0x80) break;
        } else return own;
        var lines: [8]seam.Fonts.Line = undefined;
        const n = c.l.fonts.fallbacks(face.font, text, &lines);
        if (n == 0) return own;
        for (lines[0..n]) |line| {
            const m = seam.Metrics{ .ascent = line.ascent, .descent = line.descent, .line_gap = line.line_gap };
            const sides: [2]i32 = if (c.columnOf(item.style)) |o| o.sides(&m) else .{ m.ascent, m.descent };
            const v = verticalLed(m.normalLineHeight(), sides[0], sides[1]);
            reach = .{ @max(reach[0], v.ascent), @max(reach[1], v.descent) };
        }
        return reach;
    }

    /// How far the em boxes of the fonts the text from `start` to `end`
    /// of text item `item` is drawn in reach above the line it stands on
    /// and below it, as Blink measures a ruby's base and annotation by
    /// them (`ComputeEmHeight`), whatever its line height: those of its
    /// own font, where any of its characters is in it, and of the
    /// fallbacks the rest is drawn in (`seam.Fonts.fallbacks`), each
    /// split as its typographic line splits it (`Metrics.emBox`) - about
    /// the central baseline in a column of mixed or upright text, half
    /// and half -, each side up to a whole pixel and no further than its
    /// own font's content area reaches there. Since 1.62.
    pub fn emReach(c: *const Content, item: Item, start: u32, end: u32) [2]i32 {
        const face = item.face orelse return .{ 0, 0 };
        const text = c.text.items()[@min(start, c.text.len)..@min(end, c.text.len)];
        return emSides(c.l.fonts, face, text, c.columnOf(item.style));
    }

    /// How far the em boxes of the text of the base of the ruby column
    /// whose `open` item is `column` - the items put in after it - reach
    /// from the block's baseline, up and down (`emReach`): what Blink
    /// sets the column's annotations on (`RubyBlockPositionCalculator`);
    /// the column's own font's em box where the base holds no text.
    /// Since 1.62.
    fn baseEm(c: *const Content, column: u32) [2]i32 {
        const items = c.items.items();
        const verticals = c.vertical.items();
        var reach: ?[2]i32 = null;
        for (items[column + 1 ..], verticals[column + 1 ..]) |item, v| {
            if (item.kind != .text or item.end <= item.start) continue;
            const em = c.emReach(item, item.start, item.end);
            const at: [2]i32 = .{ em[0] - v.shift, em[1] + v.shift };
            reach = if (reach) |r| .{ @max(r[0], at[0]), @max(r[1], at[1]) } else at;
        }
        if (reach) |r| return r;
        const cv = verticals[column];
        const face = items[column].face orelse return .{ cv.font_ascent - cv.shift, cv.font_descent + cv.shift };
        const own: [2]i32 = if (c.columnOf(items[column].style)) |o| o.sides(&face.metrics) else .{ face.metrics.ascent, face.metrics.descent };
        const box = face.metrics.emBox(face.size);
        return .{ @min(box[0], own[0]) - cv.shift, @min(box[1], own[1]) + cv.shift };
    }

    /// How a text in `style` stands in the block's columns; null where
    /// its lines run across.
    fn columnOf(c: *const Content, style: *const css.Style) ?seam.Orientation {
        if (!c.column) return null;
        return orientationIn(c.block.style.text.writing_mode, style);
    }

    /// Whether a text in `style` stands upright down a column - mixed or
    /// upright -, which `text-spacing-trim` sorts and halves as Blink's
    /// vertical flow does (`vhal`); turned sideways it is as across
    /// (since 1.67).
    fn standsDown(c: *const Content, style: *const css.Style) bool {
        const o = c.columnOf(style) orelse return false;
        return o.central();
    }

    /// A box's ascent and descent with its leading (`verticalOf`): in a
    /// block of columns, its font's line split about the line its text
    /// stands on as its orientation splits it - the central baseline for
    /// mixed and upright text (`seam.Orientation.sides`). Its emphasis
    /// marks' band beside its font's line in it (`node` its box's), as
    /// a ruby's annotation is (since 1.33) - since 1.62 beside its
    /// font's em box (`emSides`), as Blink grows a line for them.
    fn verticalIn(c: *const Content, style: *const css.Style, face: *const Face, node: ?*const tree.Node) Vertical {
        var v = if (c.columnOf(style)) |o| blk: {
            const sides = o.sides(&face.metrics);
            break :blk verticalAbout(style, face, sides[0], sides[1]);
        } else if (c.menuLine(style)) verticalLed(face.metrics.ascent + face.metrics.descent, face.metrics.ascent, face.metrics.descent) else verticalOf(c.l, style, face);
        if (emphasis.markOf(c.l.unicode_base, style) != null) {
            const band = emphasis.room(style);
            const em = emSides(c.l.fonts, face, "", c.columnOf(style));
            if (emphasis.overSide(style, c.block.style.text.writing_mode, node)) {
                v.marks[0] = @max(0, em[0] + band - v.ascent);
                v.ascent += v.marks[0];
            } else {
                v.marks[1] = @max(0, em[1] + band - v.descent);
                v.descent += v.marks[1];
            }
        }
        return v;
    }

    /// How far the block's marker outside it reaches above its first
    /// line's baseline (`markerAbove`); 0 without one, or in a column of
    /// a vertical block.
    fn markerReach(c: *const Content) Error!i32 {
        if (c.column or c.block.flags.ruby_annotation) return 0;
        return markerAbove(c.l, c.block);
    }

    /// How far the root inline box's `text-box-edge` is from the line's
    /// baseline toward its over side and its under side (CSS Inline 3
    /// §4.2, since 1.71), on the first line in its style there: `text`
    /// the font's ascent and descent - about the middle line in a column
    /// set upright -, `cap` and `ex` the heights of a capital and of an x
    /// on the nearest 64th, as Blink takes them, `alphabetic` the baseline
    /// itself - in a column too, where they stand as across (`edgesOf`).
    fn textEdges(c: *const Content, first: bool) Error![2]i32 {
        // At the scale `text-fit` put the content in at (since 1.73).
        const style = c.fitStyle(if (first) (c.block.line orelse c.block.style) else c.block.style);
        const root = if (first) c.root_first else c.root;
        const edge = style.text.text_box_edge;
        if (!c.column and (edge.auto or edge.over == .text)) return edgesOf(edge, null, root.font_ascent, root.font_descent, false);
        return edgesOf(edge, &(try c.l.face(style.font)).metrics, root.font_ascent, root.font_descent, c.column);
    }

    /// The first line's content in: from here on the boxes' own styles,
    /// the inline boxes open here measured again in theirs, each against
    /// the one it is in.
    fn endFirst(c: *Content) Error!void {
        c.first = false;
        c.switched_item = @intCast(c.items.len);
        c.root_first = c.root;
        const block_style = c.styleOf(c.block);
        c.block_face = try c.l.face(block_style.font);
        c.root = c.verticalIn(block_style, c.block_face, c.block.node);
        for (c.stack.items(), 0..) |k, depth| {
            const b = c.items.items()[k].box;
            const own = c.styleOf(b);
            const face = try c.l.face(own.font);
            const parent: Vertical = if (depth == 0) c.root else c.later.items()[depth - 1].v;
            const parent_face = if (depth == 0) c.block_face else c.later.items()[depth - 1].face;
            var v = c.verticalIn(own, face, b.node);
            v.parent = if (depth == 0) none else c.stack.items()[depth - 1];
            if (b.flags.ruby_column) {
                v.shift = parent.shift;
            } else placeVertically(c.l, &v, own, &parent, parent_face);
            try c.later.append(c.l.memory, .{ .item = k, .v = v, .face = face });
        }
    }

    /// An inline box open where the first line's content ended, past
    /// that line: null for any other item.
    fn laterOf(c: *const Content, item: u32) ?*const Later {
        for (c.later.items()) |*x| {
            if (x.item == item) return x;
        }
        return null;
    }

    /// How item `index` sits on a line, the first or a later one.
    fn verticalAt(c: *const Content, index: u32, first: bool) Vertical {
        if (index == none) return if (first) c.root_first else c.root;
        if (!first) {
            if (c.laterOf(index)) |x| return x.v;
        }
        return c.vertical.items()[index];
    }

    /// Whether item `index` is in the inline box `box` (an `open` item's
    /// index; every item is in `none`, the block's own).
    fn within(c: *const Content, index: u32, box: u32, first: bool) bool {
        var up = c.verticalAt(index, first).parent;
        var depth: usize = 0;
        while (depth < 256) : (depth += 1) {
            if (up == box) return true;
            if (up == none) return false;
            up = c.verticalAt(up, first).parent;
        }
        return false;
    }

    /// Whether what item `index`, in the inline box `box`, gives the line
    /// is part of `box`'s height before `box` ends: not where a box at the
    /// top or the bottom is between them - its height waits for the
    /// nearest such box round it, or the line's (Blink's pending
    /// descendants, `ApplyBaselineShift`) -, unless `box` is that or the
    /// block's own (since 1.73).
    fn unitesInto(c: *const Content, index: u32, box: u32, first: bool) bool {
        if (box == none or c.verticalAt(box, first).edge != .no) return true;
        var up = index;
        var depth: usize = 0;
        while (up != box and up != none and depth < 256) : (depth += 1) {
            const v = c.verticalAt(up, first);
            if (v.edge != .no) return false;
            up = v.parent;
        }
        return true;
    }

    /// Before an item is put in: the first line's content ends here
    /// where it ended the first time.
    fn reachSwitch(c: *Content) Error!void {
        if (c.first and c.items.len >= c.switch_item and c.text.len >= c.switch_at) try c.endFirst();
    }

    fn parentIndex(c: *const Content) u32 {
        return if (c.stack.len > 0) c.stack.items()[c.stack.len - 1] else none;
    }

    fn parentVertical(c: *const Content) *const Vertical {
        const p = c.parentIndex();
        if (p == none) return &c.root;
        if (c.laterOf(p)) |x| return &x.v;
        return &c.vertical.items()[p];
    }

    fn addItem(c: *Content, item: Item, v: Vertical) Error!u32 {
        const m = c.l.memory;
        try c.items.append(m, item);
        try c.vertical.append(m, v);
        try c.least.append(m, item.width);
        return @intCast(c.items.len - 1);
    }

    /// The inline content of `parent`, in order.
    fn collect(c: *Content, parent: *Box) Error!void {
        var child = parent.first;
        while (child) |b| : (child = b.next) try c.collectOne(b);
    }

    fn collectOne(c: *Content, b: *Box) Error!void {
        if (b.out != .none) return c.addOut(b);
        switch (b.kind) {
            .text => try c.addText(b),
            .line_break => {
                try c.reachSwitch();
                var v = c.textVertical();
                v.parent = c.parentIndex();
                // In quirks mode its own line height where it gives the
                // line one (`Texted`): its box's font led as it says
                // (Blink's `EnsureTextMetrics` of its style; since 1.73).
                if (c.l.line_quirks) {
                    const st = c.fitStyle(b.style);
                    const face = try c.l.face(st.font);
                    const own = verticalLed(lineHeight(st, face), v.font_ascent, v.font_descent);
                    v.ascent = own.ascent;
                    v.descent = own.descent;
                }
                const at: u32 = @intCast(c.text.len);
                _ = try c.addItem(.{ .kind = .line_break, .box = b, .style = b.style, .start = at, .end = at }, v);
                c.after_space = true;
                c.word_start = at;
                c.sigma = null;
            },
            .@"inline" => {
                try c.reachSwitch();
                flow.resolveEdges(c.l, b, c.inner.width);
                const st = c.styleOf(b);
                const face = try c.l.face(st.font);
                const v = try c.boxVertical(st, face, b.node, b.flags.ruby_column);
                const at: u32 = @intCast(c.text.len);
                // Its start side is its right where it reads from right
                // to left.
                const rtl = b.style.text.direction == .rtl;
                const start_side: usize = if (rtl) right else left;
                const end_side: usize = if (rtl) left else right;
                // An inside marker set as a symbol: set off as Blink sets
                // it (`ListMarker::InlineMarginsForInside`, since 1.71) -
                // a bullet a pixel back and an em before the text, a
                // disclosure triangle 0.4 of an em before it.
                if (c.symbol) |symbol| if (b == c.block.marker) {
                    b.margin[start_side] = if (symbol == .bullet) -seam.unit else 0;
                    b.margin[end_side] = if (symbol == .bullet) face.size else @divTrunc(face.size * 2, 5);
                };
                const start = b.margin[start_side] + b.border[start_side] + b.padding[start_side];
                const index = try c.addItem(.{ .kind = .open, .box = b, .style = st, .start = at, .end = at, .face = face, .width = start }, v);
                try c.stack.append(c.l.memory, index);
                try c.collect(b);
                _ = c.stack.pop();
                // It ends past the first line in its own style.
                try c.reachSwitch();
                const end_style = c.styleOf(b);
                const end_face = if (end_style == st) face else try c.l.face(end_style.font);
                const end_v = if (end_style == st) v else try c.boxVertical(end_style, end_face, b.node, b.flags.ruby_column);
                const end_at: u32 = @intCast(c.text.len);
                const end = b.margin[end_side] +| b.border[end_side] +| b.padding[end_side];
                _ = try c.addItem(.{ .kind = .close, .box = b, .style = end_style, .start = end_at, .end = end_at, .face = end_face, .width = end }, end_v);
            },
            // Ruby: an annotation (`ruby.zig`).
            .inline_block => if (b.flags.ruby_annotation) try c.addAnnotation(b) else {
                try c.reachSwitch();
                // An initial letter, its text's font sized the first
                // time (since 1.72).
                const initial = letter_mod.isLetter(c.l, b);
                if (initial) try letter_mod.size(c.l, b, c.block);
                const at: u32 = @intCast(c.text.len);
                try c.text.appendSlice(c.l.memory, "\u{FFFC}");
                c.sigma = null;
                var width: i32 = 0;
                var least: i32 = 0;
                var v = Vertical{ .parent = c.parentIndex() };
                if (c.sizing) {
                    const s = try flow.contributionOf(c.l, b);
                    width = s.max;
                    least = s.min;
                } else {
                    try flow.layoutAtomic(c.l, b, c.inner);
                    width = b.margin[left] +| b.width +| b.margin[right];
                    least = width;
                    const outer = b.margin[top] +| b.height +| b.margin[bottom];
                    // Its baseline: its last line's, else its bottom
                    // margin edge - a flex or grid container's first (CSS
                    // Flexbox 1's 8.5, CSS Grid 2's 10.8), whatever its
                    // overflow, a table's its first row's (CSS 2's
                    // 10.8.1), and a MathML box's its own (since 1.53).
                    // The edge where it is a scroll container: `clip`
                    // cuts off as `visible` places, as Blink has it
                    // (`IsOverflowVisibleOrClip`, since 1.56).
                    const field_baseline = fieldBaseline(b);
                    // `baseline-source` (CSS Inline 3 §5.3, since 1.71):
                    // `first` and `last` its first or last baseline,
                    // whatever box it is, a scroll container too, as
                    // Chrome 159 aligns it - a text field of lines its
                    // first line's for `first`, its bottom margin edge
                    // still for `last` -; none of a picture, another
                    // field.
                    const source: css.BaselineSource = if (c.l.baseline_source and !b.flags.replaced and (b.field == .none or (b.field == .textarea and b.style.layout.baseline_source == .first)) and b.math == .none) b.style.layout.baseline_source else .auto;
                    // A scroll container's no lower than its bottom
                    // margin edge, as Blink clamps it.
                    const scrolls = b.field == .textarea or !placesAll(b.style.box.overflow_x) or !placesAll(b.style.box.overflow_y);
                    const baseline: i32 = if (source == .first)
                        (if (b.first_baseline) |fb| (if (scrolls) @min(outer, b.margin[top] +| fb) else b.margin[top] +| fb) else outer)
                    else if (source == .last)
                        (if (b.last_baseline) |lb| (if (scrolls) @min(outer, b.margin[top] +| lb) else b.margin[top] +| lb) else outer)
                    else if (box_mod.holdsItems(b) or b.part == .wrapper or b.math != .none)
                        (if (b.first_baseline) |fb| b.margin[top] + fb else outer)
                    else if (field_baseline != null)
                        b.margin[top] + field_baseline.?
                    else if (b.last_baseline != null and placesAll(b.style.box.overflow_x) and placesAll(b.style.box.overflow_y) and !b.flags.replaced) b.margin[top] +| b.last_baseline.? else outer;
                    // One with none of its own, down a column whose
                    // baseline is the central one: that line through its
                    // middle, the larger half toward the over side, as
                    // Blink makes one up (`BaselineMetrics`). A line of a
                    // `vertical-lr` block is turned over once laid out
                    // (`flipLine`): a baseline of its content is then as
                    // far from its over side as it was from its
                    // block-start side.
                    const central = c.column and (c.columnOf(c.block.style) orelse seam.Orientation.sideways).central();
                    v.ascent = if (baseline == outer and central)
                        outer - @divTrunc(outer, 2)
                    else if (((b.field == .checkbox or b.field == .radio) and b.style.ui.appearance != .none) or (b.field == .range and !c.column))
                        // A checkbox's or a radio button's drawn as the
                        // system draws it, and a range's: its border
                        // box's under side, as Blink has them - across
                        // (since 1.35) and down a column read sideways
                        // (since 1.32).
                        (if (c.flipped) b.margin[bottom] else b.margin[top]) + b.height
                    else if (c.flipped and baseline != outer) outer - baseline else baseline;
                    v.descent = outer - v.ascent;
                    v.font_ascent = v.ascent;
                    v.font_descent = v.descent;
                    const parent = c.parentVertical().*;
                    placeVertically(c.l, &v, b.style, &parent, c.parentFace());
                    // Ruby: an inter-character annotation beside its base.
                    if (b.flags.ruby_inter and v.parent != none) v = ruby.interVertical(c.vertical.items(), v.parent, b, outer);
                }
                const index = try c.addItem(.{ .kind = .atomic, .box = b, .style = b.style, .start = at, .end = @intCast(c.text.len), .width = width }, v);
                c.least.items()[index] = least;
                // An initial letter is opaque to the white space about it:
                // a space after it at the block's start goes, as Blink
                // collapses it (`AppendOpaque`).
                if (!initial) c.after_space = false;
                if (initial and c.letter == none) c.letter = index;
            },
            .block => {},
        }
    }

    /// Ruby: an annotation of the column it ends (`ruby.zig`), an atomic
    /// item laid out apart, over or under the column's base, that takes
    /// no room along the line and no place in its text; its width kept
    /// as its least, for `ruby.fit`.
    fn addAnnotation(c: *Content, b: *Box) Error!void {
        try c.reachSwitch();
        c.ruby = true;
        const at: u32 = @intCast(c.text.len);
        var width: i32 = 0;
        var v = Vertical{ .parent = c.parentIndex() };
        // One of `visibility: collapse` takes no room at all.
        const collapsed = b.style.text.visibility == .collapse;
        if (c.sizing) {
            if (!collapsed) width = (try flow.contributionOf(c.l, b)).max;
        } else {
            try flow.layoutAtomic(c.l, b, c.inner);
            if (!collapsed) width = b.margin[left] + b.width + b.margin[right];
            const outer = if (collapsed) 0 else ruby.outerOf(b);
            if (v.parent != none) {
                const under = ruby.isUnder(b, c.first);
                v = ruby.vertical(c.items.items(), c.vertical.items(), v.parent, b, outer, under, c.baseEm(v.parent));
                // Flush with its level's in the ruby's other columns.
                ruby.alignLevel(c.items.items(), c.vertical.items(), &v, b, under);
                // The annotations of later levels in the bases it spans
                // out past it, its base's emphasis marks on its side too.
                ruby.stackOutside(c.items.items(), c.vertical.items(), v, b, under);
                ruby.growForMarks(c.l.unicode_base, c.items.items(), c.vertical.items(), v, under, c.block.style.text.writing_mode);
            }
        }
        const index = try c.addItem(.{ .kind = .atomic, .box = b, .style = b.style, .start = at, .end = at }, v);
        c.least.items()[index] = width;
    }

    /// A box out of the flow where it stands: an item that takes no
    /// room. A float is laid out here, as wide as its content asks in
    /// the block's room - for the least and greatest widths, its own
    /// are kept: the least as the item's least, the greatest as its
    /// width -; one positioned absolutely once its containing block is.
    /// White space collapses across it.
    fn addOut(c: *Content, b: *Box) Error!void {
        try c.reachSwitch();
        const at: u32 = @intCast(c.text.len);
        var width: i32 = 0;
        var least: i32 = 0;
        if (b.out.floats()) {
            c.has_floats = true;
            if (c.sizing) {
                const s = try flow.contributionOf(c.l, b);
                width = s.max;
                least = s.min;
            } else {
                try flow.layoutAtomic(c.l, b, c.inner);
            }
        }
        const index = try c.addItem(.{ .kind = .out, .box = b, .style = b.style, .start = at, .end = at, .width = width }, .{ .parent = c.parentIndex() });
        c.least.items()[index] = least;
    }

    /// An inline box's measures in `st`, placed against the box it is in
    /// - a ruby column (`column`) on its baseline: the anonymous box
    /// Blink puts in a ruby, whose `vertical-align` is the ruby's alone
    /// (since 1.63).
    fn boxVertical(c: *const Content, st: *const css.Style, face: *const Face, node: ?*const tree.Node, column: bool) Error!Vertical {
        const parent = c.parentVertical().*;
        var v = c.verticalIn(st, face, node);
        v.parent = c.parentIndex();
        if (column) {
            v.shift = parent.shift;
        } else placeVertically(c.l, &v, st, &parent, c.parentFace());
        return v;
    }

    /// The font of the inline box things are put in now: the block's
    /// for its root inline box.
    fn parentFace(c: *const Content) *const Face {
        const p = c.parentIndex();
        if (p == none) return c.block_face;
        if (c.laterOf(p)) |x| return x.face;
        return c.items.items()[p].face.?;
    }

    /// How text in the innermost open box sits: on that box's baseline.
    fn textVertical(c: *const Content) Vertical {
        const p = c.parentVertical();
        return .{ .ascent = p.ascent, .descent = p.descent, .shift = p.shift, .font_ascent = p.font_ascent, .font_descent = p.font_descent };
    }

    /// A run of text, its white space collapsed and its characters
    /// transformed as its style says; a line feed kept is a forced break
    /// between two runs. A text combined (`combinedIn`, since 1.34) is
    /// one run: its white space that collapses goes at either end - in an
    /// inline box, one space kept where nothing else is, the unit an em
    /// long still, as Blink keeps it -, and a line feed or a tab kept is
    /// a space in it.
    fn addText(c: *Content, b: *Box) Error!void {
        const m = c.l.memory;
        var st = c.styleOf(b);
        var face = try c.l.face(st.font);
        const collapse = b.style.text.white_space_collapse;
        var t = st.text.text_transform;
        var transforming = transforms(t, b);
        var v = c.textVertical();
        v.parent = c.parentIndex();
        var start: u32 = @intCast(c.text.len);
        const combining = c.column and combinedIn(c.block.style.text.writing_mode, st);
        const trims = combining and (collapse == .collapse or collapse == .preserve_breaks);
        if (combining) c.combines = true;
        if (trims) c.after_space = true;
        var run = Run{ .source = b.text_from, .after_space = c.after_space };
        const text = b.text;
        c.settleSigma(text[b.text_from..]);
        // The letters `capitalize` puts in title case, in order.
        var capitals: List(u32) = .{};
        defer capitals.deinit(m);
        if (t.kind == .capitalize) try transform.capitals(m, c.l.unicode_base, c.text.items()[c.word_start..], text, &capitals);
        var next_capital: usize = 0;
        while (next_capital < capitals.len and capitals.items()[next_capital] < b.text_from) next_capital += 1;
        // The rules of case of its language (since 1.73).
        const tailoring = if (transforming) transform.tailoringOf(languageOf(c.l, b)) else .none;
        var title_i_end: usize = 0;
        var i: usize = b.text_from;
        while (i < text.len) {
            if (c.first and c.items.len == c.switch_item and c.text.len >= c.switch_at) {
                // The first line ends here: the rest in the box's own
                // style.
                try c.endRun(b, st, face, v, start, run);
                try c.endFirst();
                st = c.styleOf(b);
                face = try c.l.face(st.font);
                t = st.text.text_transform;
                transforming = transforms(t, b);
                v = c.textVertical();
                v.parent = c.parentIndex();
                start = @intCast(c.text.len);
                run = .{ .source = @intCast(i), .after_space = c.after_space };
                capitals.len = 0;
                next_capital = 0;
                if (t.kind == .capitalize) try transform.capitals(m, c.l.unicode_base, c.text.items()[c.word_start..], text, &capitals);
                while (next_capital < capitals.len and capitals.items()[next_capital] < i) next_capital += 1;
            }
            const ch = text[i];
            if (ignoredIn(collapse, ch)) {
                // Blink's control item that is not shaped: no room,
                // nothing drawn (since 1.62).
                i += 1;
                continue;
            }
            if (!spaceIn(collapse, ch)) {
                const before_space = c.after_space;
                c.after_space = false;
                if (!transforming and !combining and trim.mayBegin(ch)) {
                    if (try c.trimmedChar(b, st, face, v, &start, &run, i, before_space)) |length| {
                        i += length;
                        continue;
                    }
                }
                const presents = mayPresent(st.font.variant_emoji, ch);
                if (!transforming and !presents) {
                    try c.text.append(m, ch);
                    i += 1;
                    continue;
                }
                const read = utf8.read(text[i..]);
                const length = @max(1, read.length);
                const written: u32 = @intCast(c.text.len);
                if (transforming) {
                    const title = next_capital < capitals.len and capitals.items()[next_capital] == i;
                    if (title) next_capital += 1;
                    const final = t.kind == .lowercase and read.char == capital_sigma and c.endsWord(text[i + length ..]);
                    // Its word may go on in the next box's text.
                    if (final and onlyIgnorable(c.l.unicode_base, text[i + length ..])) c.sigma = @intCast(c.text.len);
                    if (tailoring == .none) {
                        try c.putTransformed(t, text[i..][0..length], read.char, title, final, i);
                    } else {
                        var chars: [3]u32 = undefined;
                        const out = transform.applyIn(c.l.unicode_base, t, tailoring, text, i, read.char, title, final, i == title_i_end and i > 0, &chars);
                        if (title and (read.char == 'i' or read.char == 'I')) title_i_end = i + out.length;
                        if (out.length != length) {
                            // The marks after it went into it.
                            try c.putChars(text[i..][0..out.length], none, out.chars, i);
                            i += out.length;
                            continue;
                        }
                        try c.putChars(text[i..][0..length], read.char, out.chars, i);
                    }
                    // A fullwidth bracket or dot `full-width` made, set
                    // apart as one written so is (since 1.70).
                    if (!combining and !presents and try c.trimmedPut(b, st, face, v, &start, &run, i, length, written, before_space)) {
                        i += length;
                        continue;
                    }
                } else try c.text.appendSlice(m, text[i..][0..length]);
                if (presents) try c.putSelector(st.font.variant_emoji, text, i, length, read.char, written);
                i += length;
                continue;
            }
            i += 1;
            switch (collapse) {
                .collapse => {
                    if (c.after_space) continue;
                    try c.text.append(m, ' ');
                    c.after_space = true;
                },
                .preserve_breaks => {
                    if (ch == '\n' and combining) {
                        if (c.after_space) continue;
                        try c.putFeedSpace(i - 1);
                        c.after_space = true;
                        continue;
                    }
                    if (ch == '\n') {
                        // The spaces before a kept break go.
                        while (c.text.len > start and c.text.items()[c.text.len - 1] == ' ') c.text.len -= 1;
                        try c.endRun(b, st, face, v, start, run);
                        const at: u32 = @intCast(c.text.len);
                        _ = try c.addItem(.{ .kind = .line_break, .box = b, .style = st, .start = at, .end = at }, v);
                        start = at;
                        c.word_start = at;
                        c.after_space = true;
                        run = .{ .source = @intCast(i), .after_space = true };
                        continue;
                    }
                    if (c.after_space) continue;
                    try c.text.append(m, ' ');
                    c.after_space = true;
                },
                .preserve, .break_spaces => {
                    if (combining) {
                        if (ch == '\n') try c.putFeedSpace(i - 1) else try c.putKept(t, ' ', i - 1);
                        c.after_space = false;
                        continue;
                    }
                    if (ch == '\n') {
                        try c.endRun(b, st, face, v, start, run);
                        const at: u32 = @intCast(c.text.len);
                        _ = try c.addItem(.{ .kind = .line_break, .box = b, .style = st, .start = at, .end = at }, v);
                        start = at;
                        c.word_start = at;
                        // A collapsible space after it is at a line's
                        // start: dropped, as after a `<br>` (since 1.73).
                        c.after_space = true;
                        run = .{ .source = @intCast(i), .after_space = false };
                        continue;
                    }
                    try c.putKept(t, ch, i - 1);
                    c.after_space = false;
                },
                .preserve_spaces => {
                    try c.putKept(t, ' ', i - 1);
                    c.after_space = false;
                },
            }
        }
        if (trims) {
            while (c.text.len > start and c.text.items()[c.text.len - 1] == ' ') c.text.len -= 1;
            const in_inline = if (b.parent) |up| up.kind == .@"inline" else false;
            if (c.text.len == start and b.text_from < text.len and in_inline) try c.text.append(m, ' ');
        }
        // What follows a text combined collapses on its own.
        if (combining) c.after_space = false;
        try c.endRun(b, st, face, v, start, run);
    }

    /// A line feed kept in a text combined, at `source` in its box's
    /// text: a space, an anchor holding where it came from (`Walk` ends a
    /// run at a line feed).
    fn putFeedSpace(c: *Content, source: usize) Error!void {
        const m = c.l.memory;
        const at: u32 = @intCast(c.text.len);
        try c.text.append(m, ' ');
        try c.anchors.append(m, .{ .source = @intCast(source), .source_end = @intCast(source + 1), .start = at, .end = at + 1 });
    }

    /// For the least width: a text unit `u` whose clusters may each end a
    /// line (`overflow-wrap: anywhere`), after a run `run` wide that
    /// nothing ends before it. The widest piece goes into `least`; the
    /// answer is the run after it, its spaces.
    fn leastOfClusters(c: *Content, u: Unit, run: i32, least: *i32) i32 {
        const l = c.l;
        const text = c.text.items();
        const item = c.items.items()[u.item];
        const spacing = spacingOf(l, item.style);
        var word_end = u.end;
        word_end = hangStart(text, item, u.start, word_end);
        var before = run;
        var at: usize = u.start;
        while (at < word_end) {
            const next = c.l.unicode_base.ClusterEnd(text.ptr, word_end, at);
            least.* = @max(least.*, before +| c.widthOf(item, @intCast(at), @intCast(next), spacing));
            before = 0;
            at = next;
        }
        return if (word_end == u.start) run +| u.hang else u.hang;
    }

    /// For the least width: a text unit `u`, unit `k`, its word broken
    /// at `points` inside it with a hyphen (`hyphens: auto`), after a run
    /// `run` wide that nothing ends before it. The widest piece, its
    /// hyphen with it, goes into `least`; the answer is the run after the
    /// last place, its spaces.
    fn leastOfPoints(c: *Content, u: Unit, k: u32, points: *const Points, run: i32, least: *i32) i32 {
        const text = c.text.items();
        const item = c.items.items()[u.item];
        const spacing = spacingOf(c.l, item.style);
        const hyphen = c.lengthOf(item, hyphenOf(item.style), spacing, false);
        var before = run;
        var at = u.start;
        for (points.at[0..points.count], points.unit[0..points.count]) |place, unit| {
            if (unit != k) continue;
            least.* = @max(least.*, before +| c.widthOf(item, at, place, spacing) +| hyphen);
            before = 0;
            at = place;
        }
        var word_end = u.end;
        word_end = hangStart(text, item, at, word_end);
        return c.wordWidth(item, at, word_end, u.end, spacing) +| u.hang;
    }

    /// What a box's `text` begins with decides of a `ς` before it
    /// (`sigma`): a letter goes on with its word, so it is a `σ` after
    /// all; anything else but what a word's case reads past ends the
    /// word. A text of nothing but that leaves it to the text after.
    fn settleSigma(c: *Content, text: []const u8) void {
        const at = c.sigma orelse return;
        var i: usize = 0;
        while (i < text.len) {
            const char = utf8.next(text, &i);
            if (c.l.unicode_base.IsCaseIgnorable(char)) continue;
            c.sigma = null;
            if (!c.l.unicode_base.IsCased(char)) return;
            // `ς` and `σ`, U+03C2 and U+03C3, differ in their last byte.
            const bytes = c.text.items()[at..][0..2];
            if (bytes[0] == 0xCF and bytes[1] == 0x82) bytes[1] = 0x83;
            return;
        }
    }

    /// Whether `t` changes a character of `b`'s text: `math-auto` only
    /// a text of one character it has an italic for (since 1.53).
    fn transforms(t: css.TextTransform, b: *const Box) bool {
        return transform.active(t) or (t.kind == .math_auto and transform.mathAuto(b.text) != null);
    }

    /// Whether a capital sigma before `after` ends the word the block's
    /// text has open (unicode.library's `IsFinalSigma`).
    fn endsWord(c: *Content, after: []const u8) bool {
        const before = c.text.items()[c.word_start..];
        return c.l.unicode_base.IsFinalSigma(before.ptr, before.len, after.ptr, after.len);
    }

    /// A character of a box's text, `bytes` at `source` in it, written as
    /// `t` transforms it - `title` and `final` as `transform.apply` takes
    /// them; where that is not one character of its own length, an anchor
    /// keeps where it went.
    fn putTransformed(c: *Content, t: css.TextTransform, bytes: []const u8, char: u32, title: bool, final: bool, source: usize) Error!void {
        var chars: [3]u32 = undefined;
        const out = transform.apply(c.l.unicode_base, t, char, title, final, &chars);
        return c.putChars(bytes, char, out, source);
    }

    /// A character of a box's text, `bytes` at `source` in it, written as
    /// `out`; where that is not one character of its own length, an
    /// anchor keeps where it went.
    fn putChars(c: *Content, bytes: []const u8, char: u32, out: []const u32, source: usize) Error!void {
        const m = c.l.memory;
        if (out.len == 1 and out[0] == char) return c.text.appendSlice(m, bytes);
        const start: u32 = @intCast(c.text.len);
        var encoded: [12]u8 = undefined;
        var length: usize = 0;
        for (out) |o| length += utf8.encode(o, encoded[length..][0..4]);
        try c.text.appendSlice(m, encoded[0..length]);
        if (out.len != 1 or length != bytes.len) {
            try c.anchors.append(m, .{ .source = @intCast(source), .source_end = @intCast(source + bytes.len), .start = start, .end = @intCast(c.text.len) });
        }
    }

    /// `font-variant-emoji` (css.library 1.30): behind an emoji the text
    /// wrote as `char`, `length` bytes at `source` in `text` and from
    /// `written` in the block's, the variation selector its value asks
    /// for (`selectorFor`) - an anchor keeps where both came from.
    /// Where `text-transform` made it another character, none.
    fn putSelector(c: *Content, shown: css.VariantEmoji, text: []const u8, source: usize, length: usize, char: u32, written: u32) Error!void {
        const m = c.l.memory;
        if (!std.mem.eql(u8, c.text.items()[written..], text[source..][0..length])) return;
        const selector = selectorFor(c.l.unicode_base, shown, text, source, length, char) orelse return;
        var bytes: [4]u8 = undefined;
        try c.text.appendSlice(m, bytes[0..utf8.encode(selector, &bytes)]);
        try c.anchors.append(m, .{ .source = @intCast(source), .source_end = @intCast(source + length), .start = written, .end = @intCast(c.text.len) });
    }

    /// White space kept, the byte `ch` at `source`: a space in full width
    /// where `t` asks for it, which only kept white space is written in.
    fn putKept(c: *Content, t: css.TextTransform, ch: u8, source: usize) Error!void {
        if (t.full_width and ch == ' ') return c.putTransformed(t, " ", ' ', false, false, source);
        try c.text.append(c.l.memory, ch);
    }

    /// Where a run began in its box's text, and the collapsing then.
    const Run = struct { source: u32, after_space: bool };

    /// A fullwidth bracket or dot of `text-spacing-trim` (`trims`): its
    /// text item, its class - `open`, `close` or `dot` -, its value, its
    /// font group's face and the one of its `halt` forms, whether the
    /// character beside it drops its half (`trimBeside`), and how wide
    /// it is whole and halved (`unitsOf`).
    const Trimmed = struct {
        item: u32,
        class: trim.Class,
        value: css.TextSpacingTrim,
        plain: *const Face,
        halted: *const Face,
        beside: bool = false,
        whole: i32 = 0,
        half: i32 = 0,
    };

    fn endRun(c: *Content, b: *Box, st: *const css.Style, face: *const Face, v: Vertical, start: u32, run: Run) Error!void {
        const end: u32 = @intCast(c.text.len);
        if (end == start) return;
        _ = try c.addItem(.{ .kind = .text, .box = b, .style = st, .start = start, .end = end, .face = face, .source = run.source, .after_space = run.after_space }, v);
    }

    /// `text-spacing-trim` (`trim.zig`, since 1.66): the character at
    /// byte `i` of `b`'s text put in as a text item of its own where it
    /// is a fullwidth bracket or dot that its font draws half as wide in
    /// its `halt` form and `st`'s value may drop its half - the run
    /// before it ended (`start`, `run`), the next begun after it; how
    /// many bytes it took, else null. Down a column, since 1.67, one
    /// standing upright in its `vhal` form, sorted by its glyphs set for
    /// the column (`standsDown`), as Blink's vertical flow has it.
    fn trimmedChar(c: *Content, b: *Box, st: *const css.Style, face: *const Face, v: Vertical, start: *u32, run: *Run, i: usize, before_space: bool) Error!?usize {
        const value = trim.valueOf(st);
        if (value == .space_all) return null;
        const read = utf8.read(b.text[i..]);
        if (read.broken or trim.candidateIndex(read.char) == null) return null;
        const down = c.standsDown(st);
        if (!try c.l.trimmable(st.font, read.char, c.columnOf(st))) return null;
        const class = (try c.l.hanKerning(st.font, down)).classOf(read.char);
        if (class != .open and class != .close and class != .dot) return null;
        const halted = try c.l.variant(st.font, if (down) .vertical_halt else .halt);
        const m = c.l.memory;
        try c.endRun(b, st, face, v, start.*, run.*);
        const at: u32 = @intCast(c.text.len);
        try c.text.appendSlice(m, b.text[i..][0..read.length]);
        const k = try c.addItem(.{ .kind = .text, .box = b, .style = st, .start = at, .end = @intCast(c.text.len), .face = face, .source = @intCast(i), .after_space = before_space }, v);
        try c.trims.append(m, .{ .item = k, .class = class, .value = value, .plain = face, .halted = halted });
        start.* = @intCast(c.text.len);
        run.* = .{ .source = @intCast(i + read.length), .after_space = false };
        return read.length;
    }

    /// `trimmedChar` for a character text-transform put at `written`
    /// in the text, from the `length` bytes at `i` of `b`'s text: the
    /// one `full-width` makes of a `(` or a `.` set apart as a fullwidth
    /// bracket or dot written so is, as Blink trims the text it shapes,
    /// transformed (since 1.70; 1.66 to 1.69 dropped no half of a
    /// transformed text's). False, the text as it was, for any other.
    fn trimmedPut(c: *Content, b: *Box, st: *const css.Style, face: *const Face, v: Vertical, start: *u32, run: *Run, i: usize, length: usize, written: usize, before_space: bool) Error!bool {
        const put = c.text.items()[written..];
        const read = utf8.read(put);
        if (read.broken or read.length != put.len or trim.candidateIndex(read.char) == null) return false;
        const value = trim.valueOf(st);
        if (value == .space_all) return false;
        const down = c.standsDown(st);
        if (!try c.l.trimmable(st.font, read.char, c.columnOf(st))) return false;
        const class = (try c.l.hanKerning(st.font, down)).classOf(read.char);
        if (class != .open and class != .close and class != .dot) return false;
        const halted = try c.l.variant(st.font, if (down) .vertical_halt else .halt);
        const m = c.l.memory;
        var bytes: [4]u8 = undefined;
        @memcpy(bytes[0..put.len], put);
        const n = put.len;
        c.text.len = @intCast(written);
        try c.endRun(b, st, face, v, start.*, run.*);
        const at: u32 = @intCast(c.text.len);
        try c.text.appendSlice(m, bytes[0..n]);
        const k = try c.addItem(.{ .kind = .text, .box = b, .style = st, .start = at, .end = @intCast(c.text.len), .face = face, .source = @intCast(i), .after_space = before_space }, v);
        try c.trims.append(m, .{ .item = k, .class = class, .value = value, .plain = face, .halted = halted });
        start.* = @intCast(c.text.len);
        run.* = .{ .source = @intCast(i + length), .after_space = false };
        return true;
    }

    /// The class (`trim.Class`) of the character beside text item `k`:
    /// before its first, or after its last - in the text items beside
    /// it across the edges of inline boxes; none at a forced break, an
    /// inline block, a box out of the flow, the block's start or end.
    fn classBeside(c: *Content, k: u32, side: enum { before, after }) Error!trim.Class {
        const text = c.text.items();
        var j = k;
        while (true) {
            if (side == .before) {
                if (j == 0) return .other;
                j -= 1;
            } else {
                j += 1;
                if (j >= c.items.len) return .other;
            }
            const it = c.items.items()[j];
            switch (it.kind) {
                .open, .close => continue,
                .text => {
                    if (it.end == it.start) continue;
                    const piece = text[it.start..it.end];
                    const char = if (side == .before) utf8.readLast(piece).char else utf8.read(piece).char;
                    const data = (try c.l.hanKerning(it.style.font, c.standsDown(it.style))).*;
                    return data.classOf(char);
                },
                else => return .other,
            }
        }
    }

    /// Each of `trims` drawn half as wide where the character beside it
    /// asks (`trim.opensAfter`, `trim.closesBefore`), else whole - till
    /// its line's start or end says otherwise (`trimLine`).
    fn trimBeside(c: *Content) Error!void {
        for (c.trims.items()) |*t| {
            t.beside = switch (t.class) {
                .open => trim.opensAfter(try c.classBeside(t.item, .before)),
                else => trim.closesBefore(try c.classBeside(t.item, .after)),
            };
            c.items.items()[t.item].face = if (t.beside) t.halted else t.plain;
        }
    }

    /// How much wider unit `i` is at the start of a line - begun at unit
    /// `line_start`, by a soft wrap where `soft` - than it is in the text:
    /// an opening bracket of `trims` its value drops the half of there
    /// (`trim.startTrimmed`), or keeps whole where the character before
    /// it dropped it. 0 for any other, and past the line's first content.
    fn startDelta(c: *const Content, units: []const Unit, line_start: u32, i: u32, soft: bool) i32 {
        const u = units[i];
        if (u.trimmed == none) return 0;
        const t = c.trims.items()[u.trimmed];
        if (t.class != .open or !c.firstContent(units, line_start, i)) return 0;
        const now = if (t.beside) t.half else t.whole;
        const there = if (trim.startTrimmed(t.value, soft)) t.half else t.whole;
        return there - now;
    }

    /// A ruby column's edge `u` as wide as the line's walk set it
    /// (`Pen`, since 1.67): its padding there, for `ruby.spread` and the
    /// paint.
    fn setEdge(c: *Content, u: Unit, w: i32) void {
        const it = &c.items.items()[u.item];
        it.width = w;
        const rtl = it.box.style.text.direction == .rtl;
        it.box.padding[if ((it.kind == .open) != rtl) left else right] = w;
    }

    /// The tab at `at` in the text, of a run of the line's units up to
    /// `last`, `walked` the next the pen comes to: its width where it
    /// stands, at `x`, the pen on past it.
    fn tabAt(c: *const Content, pen: *Pen, units: []const Unit, walked: *usize, last: usize, at: u32, x: i32) i32 {
        if (walked.* <= last and units[walked.*].start == at and units[walked.*].tab != null) {
            walked.* += 1;
            return pen.width(c, units, @intCast(walked.* - 1), x);
        }
        // Not a unit of its own: a tab as wide as its stop makes it.
        const item = c.items.items()[units[last].item];
        return tabOf(c, item.style).width(x);
    }

    /// Whether nothing comes before unit `i` on a line begun at unit
    /// `line_start` but the edges of inline boxes, boxes out of the flow
    /// and empty texts.
    fn firstContent(c: *const Content, units: []const Unit, line_start: u32, i: u32) bool {
        const items = c.items.items();
        var j = line_start;
        while (j < i) : (j += 1) {
            switch (items[units[j].item].kind) {
                .open, .close, .out => {},
                .text => if (units[j].end > units[j].start) return false,
                else => return false,
            }
        }
        return true;
    }

    /// What a line that ends with unit `u` may give back to fit, where it
    /// might give `before` after the unit before: the blank half of a
    /// closing bracket of `trims` not dropped beside what follows it, its
    /// value letting it go (`trim.endTrimmed`); past an inline box's
    /// edge, a box out of the flow or spaces that hang, what it might
    /// before.
    fn giveAfter(c: *const Content, u: Unit, before: i32) i32 {
        if (c.trims.len == 0) return 0;
        const item = c.items.items()[u.item];
        if (u.edge or item.kind == .out) return before;
        if (item.kind == .text and (u.end == u.start or (u.hang > 0 and u.hang == u.width))) return before;
        if (u.trimmed == none) return 0;
        const t = c.trims.items()[u.trimmed];
        if (t.class != .close or t.beside or !trim.endTrimmed(t.value)) return 0;
        return t.whole - t.half;
    }

    /// The faces of the brackets and dots of `trims` on a line of
    /// `units`, `available` wide from `indent`, begun by a soft wrap where
    /// `soft`: each as the characters beside it ask (`trimBeside`), but
    /// an opening bracket that begins it as its value says there
    /// (`startDelta`), and a closing bracket that ends it half as wide
    /// where the line would not fit else (`giveAfter`) - as Blink's line
    /// breaker sets them.
    fn trimLine(c: *Content, units: []const Unit, available: i32, indent: i32, soft: bool) void {
        if (c.trims.len == 0) return;
        const items = c.items.items();
        var x: i32 = indent;
        var pen: Pen = .{};
        var hang: i32 = 0;
        var give: i32 = 0;
        var giver: ?u32 = null;
        var opener: ?u32 = null;
        for (units, 0..) |u, k| {
            const index: u32 = @intCast(k);
            const delta = c.startDelta(units, 0, index, soft);
            if (u.trimmed != none) {
                const t = c.trims.items()[u.trimmed];
                items[t.item].face = if (t.beside) t.halted else t.plain;
                if (t.class == .open and c.firstContent(units, 0, index)) opener = u.trimmed;
            }
            const w = pen.width(c, units, index, x) +| delta;
            x +|= w;
            hang = hangAfter(u, w, hang);
            give = c.giveAfter(u, give);
            if (give == 0) giver = null else if (u.trimmed != none) giver = u.trimmed;
        }
        if (opener) |o| {
            const t = c.trims.items()[o];
            items[t.item].face = if (trim.startTrimmed(t.value, soft)) t.halted else t.plain;
        }
        if (giver) |g| {
            if (x -| hang > available) {
                const t = c.trims.items()[g];
                items[t.item].face = t.halted;
            }
        }
    }
};

/// Where what hangs at the end of the unit or run from `at` to `end` of
/// text item `item` begins: its spaces, and its ideographic spaces
/// (U+3000), which Blink hangs as other space separators with the
/// spaces and tabs after them (`IsHangingSpace`, since 1.67) - but not
/// where white space collapses and the run of white space they are in
/// begins with a space: Blink ends the line after that space, and the
/// ideographic spaces begin the next as its content.
fn hangStart(text: []const u8, item: Item, at: u32, end: u32) u32 {
    const w = hangingFrom(text, at, end);
    if (item.style.text.white_space_collapse == .preserve) return w;
    const run = hangingFrom(text, item.start, end);
    if (run < end and text[run] != ' ' and text[run] != '\t') return w;
    var e = end;
    while (e > at and (text[e - 1] == ' ' or text[e - 1] == '\t')) e -= 1;
    return e;
}

/// Where the spaces, tabs and ideographic spaces at the end of
/// `text[from..end]` begin.
fn hangingFrom(text: []const u8, from: u32, end: u32) u32 {
    var at = end;
    while (at > from) {
        if (text[at - 1] == ' ' or text[at - 1] == '\t') {
            at -= 1;
        } else if (at >= from + 3 and mem.eql(u8, text[at - 3 .. at], ideographic_space)) {
            at -= 3;
        } else break;
    }
    return at;
}

const ideographic_space = "\u{3000}";

/// Whether `text` is spaces only.
fn allBlank(text: []const u8) bool {
    for (text) |ch| {
        if (ch != ' ') return false;
    }
    return true;
}

fn isSpace(ch: u8) bool {
    return ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r' or ch == '\x0C';
}

/// Whether `ch` is white space to a text whose white space is set as
/// `collapse`: a form feed is no white space where white space
/// collapses, but a character of its own - drawn as one the font lacks
/// -, as Blink keeps it (since 1.62).
fn spaceIn(collapse: css.WhiteSpaceCollapse, ch: u8) bool {
    if (ch == '\x0C' and (collapse == .collapse or collapse == .preserve_breaks)) return false;
    return isSpace(ch);
}

/// Whether `ch` is left out of a text whose white space is set as
/// `collapse`: a carriage return and a form feed where spaces are kept,
/// which Blink neither shapes nor draws (`ShouldIgnore`, since 1.62).
fn ignoredIn(collapse: css.WhiteSpaceCollapse, ch: u8) bool {
    return (ch == '\r' or ch == '\x0C') and (collapse == .preserve or collapse == .break_spaces);
}

/// Which sides of a piece of a block's text join the letters beside it
/// (`joinsOf`): its first letter the one before it, its last the one
/// after it. Since 1.57.
pub const Joins = struct { before: bool = false, after: bool = false };

/// How many characters a piece's neighbour is looked for past the marks
/// and controls that join nothing themselves.
const most_passed = 8;

/// Whether the piece from `start` to `end` of a block's `text` joins
/// the letters beside it, in a script whose letters join (Arabic,
/// Syriac, N'Ko, Mongolian and the like, unicode.library's
/// `CharJoining`): its first letter - past the marks and controls,
/// which are passed over - one that joins what is before it, and the
/// nearest letter before it one that joins what is after it; and so at
/// its end. As Chrome shapes each piece of a text with the whole text
/// as its context (HarfBuzz's), whatever cuts it - an inline box's edge,
/// even one with padding or of another font, `::first-letter`, a line
/// broken inside a word, at a soft hyphen too -, the piece is measured
/// and drawn with a zero width joiner on each side it joins (CSS Text
/// 3's 7.3): it takes no room and gives the letters there their joined
/// forms. A space, an inline block's U+FFFC or a line feed between
/// joins nothing. Since 1.57.
pub fn joinsOf(unicode_base: *UnicodeBase, text: []const u8, start: u32, end: u32) Joins {
    if (start >= end or end > text.len) return .{};
    var joins: Joins = .{};
    // A character of ASCII joins nothing: Latin text asks nothing.
    if (start > 0 and text[start] >= 0x80 and text[start - 1] >= 0x80) {
        const first = solidAfter(unicode_base, text[start..end]);
        const before = solidBefore(unicode_base, text[0..start]);
        joins.before = joinsBack(first) and joinsOn(before);
    }
    if (end < text.len and text[end - 1] >= 0x80 and text[end] >= 0x80) {
        const last = solidBefore(unicode_base, text[start..end]);
        const after = solidAfter(unicode_base, text[end..]);
        joins.after = joinsOn(last) and joinsBack(after);
    }
    return joins;
}

/// The joining type of the first character of `text` that is not passed
/// over (`UNICODE_JOIN_TRANSPARENT`); none where there is none near.
fn solidAfter(unicode_base: *UnicodeBase, text: []const u8) u32 {
    var at: usize = 0;
    var seen: usize = 0;
    while (at < text.len and seen < most_passed) : (seen += 1) {
        const char = utf8.next(text, &at);
        if (isolate(char)) return unicode.UNICODE_JOIN_NONE;
        const kind = unicode_base.CharJoining(char);
        if (kind != unicode.UNICODE_JOIN_TRANSPARENT) return kind;
    }
    return unicode.UNICODE_JOIN_NONE;
}

/// An isolate's start or its end (U+2066 to U+2069): what is on its
/// two sides is not joined, though Unicode passes over it as a format
/// character - as Chrome sets it.
fn isolate(char: u32) bool {
    return char >= 0x2066 and char <= 0x2069;
}

/// The joining type of the last character of `text` that is not passed
/// over; none where there is none near.
fn solidBefore(unicode_base: *UnicodeBase, text: []const u8) u32 {
    var end = text.len;
    var seen: usize = 0;
    while (end > 0 and seen < most_passed) : (seen += 1) {
        const last = utf8.readLast(text[0..end]);
        end -= last.length;
        if (isolate(last.char)) return unicode.UNICODE_JOIN_NONE;
        const kind = unicode_base.CharJoining(last.char);
        if (kind != unicode.UNICODE_JOIN_TRANSPARENT) return kind;
    }
    return unicode.UNICODE_JOIN_NONE;
}

/// A character of this joining type joins the one before it.
fn joinsBack(kind: u32) bool {
    return switch (kind) {
        unicode.UNICODE_JOIN_RIGHT, unicode.UNICODE_JOIN_DUAL, unicode.UNICODE_JOIN_CAUSING, unicode.UNICODE_JOIN_ALAPH, unicode.UNICODE_JOIN_DALATH_RISH => true,
        else => false,
    };
}

/// A character of this joining type joins the one after it.
fn joinsOn(kind: u32) bool {
    return switch (kind) {
        unicode.UNICODE_JOIN_LEFT, unicode.UNICODE_JOIN_DUAL, unicode.UNICODE_JOIN_CAUSING => true,
        else => false,
    };
}

/// The bytes of a block's text before a piece of it and after it that
/// it is shaped with (`Content.aroundAt`, since 1.57).
pub const Around = struct {
    before: u8 = 0,
    after: u8 = 0,

    pub fn any(a: Around) bool {
        return a.before != 0 or a.after != 0;
    }
};

/// How far `text`, a text of its own - a marker's, an option's label -,
/// moves the point in `font`: each stretch of one bidirectional level
/// measured read as that level is, as Blink shapes the text and the
/// painter draws a marker's (`paint.Painter.markerRuns`) - an Arabic
/// `ال` in a list read from left to right shaped from the right, joined,
/// not turned as an override's (1.72). `rtl` its own direction; as one
/// text where the seam gives no levels.
pub fn widthInLevels(l: *Layout, font: *anyopaque, text: []const u8, spacing: seam.Spacing, rtl: bool) i32 {
    if (!rtl) {
        for (text) |ch| {
            if (ch >= 0x80) break;
        } else return l.fonts.width(font, text, spacing);
    }
    var levels: [256]u8 = undefined;
    if (text.len > levels.len or !l.fonts.levels(text, if (rtl) .right_to_left else .left_to_right, levels[0..text.len])) return l.fonts.widthRead(font, text, spacing, rtl);
    // UAX #9's L1: the white space that ends it at its own level.
    var end = text.len;
    while (end > 0 and (text[end - 1] == ' ' or text[end - 1] == '\t')) : (end -= 1) levels[end - 1] = @intFromBool(rtl);
    var total: i32 = 0;
    var at: usize = 0;
    while (at < text.len) {
        var e = at + 1;
        while (e < text.len and levels[e] == levels[at]) e += 1;
        total +|= l.fonts.widthRead(font, text[at..e], spacing, levels[at] & 1 != 0);
        at = e;
    }
    return total;
}

/// How many characters before a space are looked through for its script
/// (`Content.spaceScriptDiffers`).
const most_script_back = 64;

/// Latin's four letters, `Latn` (`Content.scriptOf`).
const script_latin: u32 = 0x4C61_746E;

/// Whether `script` is Han, Hiragana or Katakana, which Blink shapes in
/// one run.
fn ideographic(script: u32) bool {
    return script == 0x48616E69 or script == 0x48697261 or script == 0x4B616E61;
}

/// The most characters of the texts beside a piece it is shaped with
/// (`Around`): what a font's kerning, joining and ligatures look at.
const most_around = 8;

/// Whether an inline box's edge on `side` - the side its text starts
/// on, or ends on - cuts a run of shaping, as Blink's
/// `ShouldBreakShapingBeforeBox` and `...AfterBox` have it (CSS Text 3's
/// 7.3): a margin, a border or padding there, a `vertical-align` other
/// than `baseline`, or the box set apart for the bidirectional
/// algorithm (`unicode-bidi`), which puts a control in Blink's text.
fn breaksShaping(b: *const Box, side: enum { start, end }) bool {
    const rtl = b.style.text.direction == .rtl;
    const at: usize = if ((side == .start) != rtl) left else right;
    return hasEdge(b, at) or b.style.box.vertical_align.kind != .baseline or b.style.box.unicode_bidi != .normal;
}

/// How far `text` moves the point in `font` shaped with `before` and
/// `after` it (`seam.Fonts.lengthAround`) - down a column set as
/// `column` says where there is one (since 1.69) -, and with the zero
/// width joiners `joins` asks for on its other sides (`joinsOf`); null
/// where the seam shapes no text with what is around it.
fn shapedWidth(l: *Layout, font: *anyopaque, kerned: bool, before: []const u8, text: []const u8, after: []const u8, joins: Joins, spacing: seam.Spacing, column: ?seam.Orientation, rtl: bool) ?i32 {
    // Kept with the layout for its bytes and how they were shaped
    // (`flow.Layout.keptMeasure`): a piece beside an inline box's edge
    // measured once, not again as each line, each width tried and each
    // layout after the first measures it (1.72).
    var key: [64]u8 = undefined;
    var key_len: usize = 0;
    const how = shaped_width_how;
    if (spacing.letter == 0 and spacing.word == 0 and before.len + text.len + after.len + 4 <= key.len) {
        key[0..4].* = .{ @intCast(before.len), @intCast(text.len), @as(u8, @intFromBool(joins.before)) | @as(u8, @intFromBool(joins.after)) << 1 | @as(u8, @intFromBool(rtl)) << 2, if (column) |o| @intFromEnum(o) + 1 else 0 };
        key_len = 4;
        for ([_][]const u8{ before, text, after }) |part| {
            @memcpy(key[key_len..][0..part.len], part);
            key_len += part.len;
        }
        if (l.keptMeasure(font, key[0..key_len], how)) |width| return width;
    }
    const width = if (kerned and pairKerned(before, text, after, joins, column, rtl))
        l.fonts.lengthIn(font, text, spacing, column, rtl) + pairKerning(l, font, text[text.len - 1], after[0])
    else width: {
        var room: [256]u8 = undefined;
        var owned = false;
        const joined = if (joins.before or joins.after) box_mod.joinedText(l.memory, text, joins.before, joins.after, &room, &owned) orelse text else text;
        defer if (owned) l.memory.free(u8, @constCast(joined));
        break :width l.fonts.lengthAround(font, before, joined, after, spacing, column, rtl) orelse return null;
    };
    if (key_len > 0) l.keepMeasure(font, key[0..key_len], how, width);
    return width;
}

/// Whether `text` shaped with `before` and `after` it is as wide as
/// alone with the kerning of its last character and the one after it
/// (`pairKerning`), in a font whose measures are kerned ones
/// (`seam.Metrics.kerned`): nothing before it and one character after
/// it, both ASCII and one a space - two letters may join in a ligature,
/// `of<span>f</span>` its `ff` -, read from left to right along a line,
/// nothing joined. A space
/// and the letter beside it across an inline box's edge
/// (`Content.shapedAfter`) kern as a pair and no more - Liberation
/// Sans's `fluff <span>Tower</span>`, its space before `T` -, so the
/// piece is not shaped again with what follows it on each line and
/// width a layout tries, its width alone and the pair's kept by the
/// seam (1.72).
fn pairKerned(before: []const u8, text: []const u8, after: []const u8, joins: Joins, column: ?seam.Orientation, rtl: bool) bool {
    if (before.len != 0 or after.len != 1 or text.len == 0 or joins.before or joins.after or column != null or rtl) return false;
    const last = text[text.len - 1];
    return after[0] < 0x80 and last < 0x80 and (after[0] == ' ' or last == ' ');
}

/// The kerning of ASCII characters `first` and `second` in `font`, the
/// two together less each alone, unspaced; kept with the layout
/// (`flow.Layout.keptMeasure`).
fn pairKerning(l: *Layout, font: *anyopaque, first: u8, second: u8) i32 {
    const pair = [2]u8{ first, second };
    if (l.keptMeasure(font, &pair, pair_kerning_how)) |kern| return kern;
    const unspaced: seam.Spacing = .{};
    const kern = l.fonts.width(font, &pair, unspaced) - l.fonts.width(font, pair[0..1], unspaced) - l.fonts.width(font, pair[1..2], unspaced);
    l.keepMeasure(font, &pair, pair_kerning_how, kern);
    return kern;
}

/// The measure `pairKerning` keeps (`flow.Measured.how`).
const pair_kerning_how = 3;

/// The measure `shapedWidth` keeps (`flow.Measured.how`), beside the
/// kernings of spaces' sides 0 and 1.
const shaped_width_how = 2;

/// How far `text` moves the point in `font` with the zero width joiners
/// `joins` asks for beside it (`joinsOf`) - down a column set as
/// `column` says where there is one (since 1.69); as it is alone where
/// there is not the memory.
fn joinedWidth(l: *Layout, font: *anyopaque, text: []const u8, joins: Joins, spacing: seam.Spacing, column: ?seam.Orientation, rtl: bool) i32 {
    var room: [256]u8 = undefined;
    var owned = false;
    const joined = box_mod.joinedText(l.memory, text, joins.before, joins.after, &room, &owned) orelse return l.fonts.lengthIn(font, text, spacing, column, rtl);
    defer if (owned) l.memory.free(u8, joined);
    return l.fonts.lengthIn(font, joined, spacing, column, rtl);
}

/// The capital sigma, which `lowercase` lowers to `ς` at a word's end.
const capital_sigma: u32 = 0x3A3;

/// Whether a character of a text in `font-variant-emoji: shown`
/// that begins with the byte `ch` may be an emoji `selectorFor` gives a
/// selector: none with `normal` and `unicode`, any but ASCII with
/// `text`, and a keycap's digit, `#` and `*` too with `emoji`.
fn mayPresent(shown: css.VariantEmoji, ch: u8) bool {
    return switch (shown) {
        .text => ch >= 0x80,
        .emoji => ch >= 0x80 or ch == '#' or ch == '*' or (ch >= '0' and ch <= '9'),
        .normal, .unicode => false,
    };
}

/// The variation selector `font-variant-emoji: shown` puts behind the
/// emoji `char`, `length` bytes at `at` in `text`, as Chrome draws it:
/// U+FE0E (its text) behind one drawn as a picture by default with
/// `text`, U+FE0F (its picture) behind one drawn as text by default -
/// a heart, a digit, `©` - with `emoji`. graphics.library draws one
/// with no selector as Unicode has it by default, so `unicode` asks for
/// none, as `normal`. None either where a selector stands behind it
/// already, or where it is part of a sequence that is drawn as a whole:
/// a flag's regional indicators, what a joiner (U+200D) stands before
/// or behind, a pictograph before a skin tone or tag characters.
fn selectorFor(unicode_base: *UnicodeBase, shown: css.VariantEmoji, text: []const u8, at: usize, length: usize, char: u32) ?u32 {
    const selector: u32 = switch (unicode_base.CharEmoji(char)) {
        .picture, .toned_picture => if (shown == .text) 0xFE0E else return null,
        .text, .toned_text => if (shown == .emoji) 0xFE0F else return null,
        .none, .tone => return null,
    };
    if (char >= 0x1F1E6 and char <= 0x1F1FF) return null;
    if (at >= 3 and std.mem.eql(u8, text[at - 3 .. at], "\u{200D}")) return null;
    if (at + length < text.len) {
        const next = utf8.read(text[at + length ..]).char;
        if (next == 0xFE0E or next == 0xFE0F or next == 0x200D or (next >= 0xE0020 and next <= 0xE007F) or
            unicode_base.CharEmoji(next) == .tone) return null;
    }
    return selector;
}

/// Whether `text` holds nothing but what a word's case reads past
/// (unicode.library's `IsCaseIgnorable`).
fn onlyIgnorable(unicode_base: *UnicodeBase, text: []const u8) bool {
    var at: usize = 0;
    while (at < text.len) {
        if (!unicode_base.IsCaseIgnorable(utf8.next(text, &at))) return false;
    }
    return true;
}

/// A walk through a text item's source beside the block's text it came
/// to: its white space collapsed again from where the item began, as
/// `addText` collapsed it, and a character `text-transform` wrote
/// otherwise taken whole, as its anchor says.
pub const Walk = struct {
    src: []const u8,
    collapse: css.WhiteSpaceCollapse,
    /// The anchors from the first at or after the item's start.
    anchors: []const box_mod.Anchor,
    /// The item's end in the block's text.
    end: u32,
    /// The next byte of the source, the byte of the block's text it
    /// comes to, and whether a space that collapses was put in last.
    i: usize,
    out: u32,
    after: bool,

    pub fn of(anchors: []const box_mod.Anchor, item: *const Item) Walk {
        var low: usize = 0;
        var high: usize = anchors.len;
        while (low < high) {
            const middle = low + (high - low) / 2;
            if (anchors[middle].start < item.start) low = middle + 1 else high = middle;
        }
        return .{
            .src = item.box.text,
            .collapse = item.style.text.white_space_collapse,
            .anchors = anchors[low..],
            .end = item.end,
            .i = item.source,
            .out = item.start,
            .after = item.after_space,
        };
    }

    /// A byte of the source, a character an anchor holds, or a white
    /// space, and what it came to in the block's text - nothing for a
    /// space that collapsed.
    pub const Step = struct {
        from: usize,
        to: usize,
        start: u32,
        end: u32,
        /// White space, as it was collapsed or kept.
        space: bool,
        /// A character `text-transform` wrote otherwise.
        anchored: bool = false,
    };

    /// The next step; null at the item's end: its end in the block's
    /// text, a line feed kept, or the end of its source.
    pub fn next(w: *Walk) ?Step {
        if (w.i >= w.src.len or w.out >= w.end) return null;
        const from = w.i;
        const start = w.out;
        if (w.anchors.len > 0 and w.anchors[0].source == from and w.anchors[0].start == start) {
            const a = w.anchors[0];
            w.anchors = w.anchors[1..];
            w.i = a.source_end;
            w.out = a.end;
            w.after = false;
            return .{ .from = from, .to = w.i, .start = start, .end = w.out, .space = isSpace(w.src[from]), .anchored = true };
        }
        const ch = w.src[from];
        if (ignoredIn(w.collapse, ch)) {
            w.i += 1;
            return .{ .from = from, .to = w.i, .start = start, .end = w.out, .space = true };
        }
        if (!spaceIn(w.collapse, ch)) {
            w.i += 1;
            w.out += 1;
            w.after = false;
            return .{ .from = from, .to = w.i, .start = start, .end = w.out, .space = false };
        }
        switch (w.collapse) {
            .collapse, .preserve_breaks => {
                if (w.collapse == .preserve_breaks and ch == '\n') return null;
                if (!w.after) {
                    w.out += 1;
                    w.after = true;
                }
            },
            .preserve, .break_spaces => {
                if (ch == '\n') return null;
                w.out += 1;
            },
            .preserve_spaces => w.out += 1,
        }
        w.i += 1;
        return .{ .from = from, .to = w.i, .start = start, .end = w.out, .space = true };
    }
};

/// The byte of its box's text that the place `at` of a text item's text
/// - a byte of the block's text, from `item.start` to `item.end` - came
/// from; a place inside the characters a transformed one came to is
/// that one's start. `anchors` are the block's.
pub fn sourceOf(anchors: []const box_mod.Anchor, item: *const Item, at: u32) u32 {
    var w = Walk.of(anchors, item);
    while (w.out < at) {
        const step = w.next() orelse break;
        if (step.end > at) return @intCast(step.from);
    }
    // Past the spaces that went, to the character the place is at.
    if (w.collapse == .collapse or w.collapse == .preserve_breaks) {
        while (w.i < w.src.len and w.after and spaceIn(w.collapse, w.src[w.i]) and w.src[w.i] != '\n') w.i += 1;
    }
    return @intCast(w.i);
}

/// Whether a ruby annotation (`Flags.ruby_annotation`) has a padding, a
/// border or a margin on the sides its lines are stacked to: its line
/// then as high as its font's content area (`heightOf`), as Blink then
/// takes its box's height for its own (`AnnotationBoxBlockAxisMargins`).
/// Since 1.62.
pub fn boxedAnnotation(b: *const Box) bool {
    return b.padding[top] != 0 or b.padding[bottom] != 0 or b.border[top] != 0 or b.border[bottom] != 0 or b.margin[top] != 0 or b.margin[bottom] != 0;
}

/// How far the em boxes of `text` set in `face` reach from its
/// baseline, over and under - down a column as `orientation` turns it,
/// about the central line for upright text -, in 64ths: those of the
/// fonts its glyphs come from (the face's own where it has one of
/// them, the fallbacks' - `seam.Fonts.fallbacks` - for the rest), each
/// side up to a whole pixel but no further than the face's own line
/// reaches. What Blink sets a ruby's annotations on and its emphasis
/// marks beside (`ComputeEmHeight`, `AdjustTextOverUnderOffsetsForEmHeight`).
/// Since 1.62.
pub fn emSides(fonts: seam.Fonts, face: *const Face, text: []const u8, orientation: ?seam.Orientation) [2]i32 {
    const size = face.size;
    const central = if (orientation) |o| o.central() else false;
    const own: [2]i32 = if (orientation) |o| o.sides(&face.metrics) else .{ face.metrics.ascent, face.metrics.descent };
    const half: [2]i32 = .{ size - @divTrunc(size, 2), @divTrunc(size, 2) };
    var ascii = true;
    for (text) |byte| {
        if (byte >= 0x80) ascii = false;
    }
    var used = false;
    var em: [2]i32 = .{ 0, 0 };
    if (ascii or fonts.vtable.glyph == null or ownGlyphIn(fonts, face.font, text)) {
        used = true;
        em = if (central) half else face.metrics.emBox(size);
    }
    if (!ascii) {
        var lines: [8]seam.Fonts.Line = undefined;
        const n = fonts.fallbacks(face.font, text, &lines);
        for (lines[0..n]) |line| {
            const m = seam.Metrics{ .ascent = line.ascent, .descent = line.descent, .em_ascent = line.em_ascent };
            const box = if (central) half else m.emBox(size);
            em = if (used) .{ @max(em[0], box[0]), @max(em[1], box[1]) } else box;
            used = true;
        }
    }
    if (!used) em = if (central) half else face.metrics.emBox(size);
    return .{ @min(wholeUp(em[0]), own[0]), @min(wholeUp(em[1]), own[1]) };
}

/// The em box of the font emphasis mark `mark` is drawn in, over and
/// under its baseline, in 64ths not rounded: `face`'s own -
/// the text's font at half its size - where it has the mark's glyph, else
/// the first fallback's that has (Blink's `EmphasisMarkAscent` and
/// `EmphasisMarkDescent`, a normalized typo ascent and descent); its
/// middle where `central`. Since 1.62.
pub fn markEm(fonts: seam.Fonts, face: *const Face, mark: []const u8, central: bool) [2]i32 {
    const size = face.size;
    if (central) return .{ size - @divTrunc(size, 2), @divTrunc(size, 2) };
    var ascii = true;
    for (mark) |byte| {
        if (byte >= 0x80) ascii = false;
    }
    if (ascii or fonts.vtable.glyph == null or ownGlyphIn(fonts, face.font, mark)) return face.metrics.emBox(size);
    var lines: [8]seam.Fonts.Line = undefined;
    const n = fonts.fallbacks(face.font, mark, &lines);
    if (n == 0) return face.metrics.emBox(size);
    const m = seam.Metrics{ .ascent = lines[0].ascent, .descent = lines[0].descent, .em_ascent = lines[0].em_ascent };
    return m.emBox(size);
}

/// `v` (64ths) up to a whole pixel.
pub fn wholeUp(v: i32) i32 {
    return @divFloor(v + seam.unit - 1, seam.unit) * seam.unit;
}

/// Whether any character of `text` (UTF-8) is in `font`
/// (`seam.Fonts.glyph`): whether the font is one the text is drawn in,
/// not its fallbacks alone (`emSides`).
fn ownGlyphIn(fonts: seam.Fonts, font: *anyopaque, text: []const u8) bool {
    var at: usize = 0;
    while (at < text.len) {
        const r = utf8.read(text[at..]);
        at += r.length;
        // The separators are the font's space (truetypeshaping 1.16).
        if (r.char == 0x2028 or r.char == 0x2029) return true;
        if (fonts.glyph(font, r.char) != 0) return true;
    }
    return false;
}

/// Whether an overflow is no scroll container's: `visible` or `clip`.
fn placesAll(o: css.Overflow) bool {
    return o == .visible or o == .clip;
}

/// A field's baseline, whatever its overflow: its first line's - a line
/// of text's, a select's, a button's, as Blink has them. A text field of
/// lines and a list, which scroll, have the bottom of their margin box.
/// Since 1.67 as Chrome 159 has them: a button of no line the bottom of
/// its content box, as Blink makes one up for a flex container with
/// none; a colour field its swatch's bottom (`colourBaseline`).
fn fieldBaseline(b: *const Box) ?i32 {
    return switch (b.field) {
        .text, .menu, .file => b.first_baseline,
        .button => b.first_baseline orelse b.height -| b.border[bottom] -| b.padding[bottom],
        .color => colourBaseline(b),
        else => null,
    };
}

/// A colour field's baseline, where Chrome 159 has it: at the bottom of
/// its swatch, which Blink's sheet sets in a wrapper as high as the
/// field's content box, 4 pixels above and below it (each times the
/// zoom), the swatch filling what is left, no less than its frame's
/// two lines; a wrapper higher than the content box in the middle of
/// it.
fn colourBaseline(b: *const Box) i32 {
    const z: f32 = if (b.zoom > 0 and std.math.isFinite(b.zoom)) b.zoom else 1;
    const room: i32 = @intFromFloat(@min(@round(4 * z * seam.unit), 1e6));
    const frame: i32 = @intFromFloat(@min(@max(@floor(z), 1) * seam.unit, 1e6));
    const content_top = b.border[top] +| b.padding[top];
    const content: i32 = @max(0, b.height -| content_top -| b.border[bottom] -| b.padding[bottom]);
    const wrapper: i32 = @max(content, 2 * room);
    const swatch: i32 = @max(wrapper - 2 * room, 2 * frame);
    return content_top +| @divFloor(content - wrapper, 2) +| room +| swatch;
}

/// The used line height of a box in `face`: `normal` the font's own,
/// a number times the font's size, a length as it is.
pub fn lineHeight(style: *const css.Style, face: *const Face) i32 {
    const lh = style.font.line_height;
    return switch (lh.kind) {
        .normal => if (face.normal > 0) face.normal else face.metrics.normalLineHeight(),
        .number => seam.fromPx(lh.value * style.font.size),
        .length => seam.fromPx(lh.value),
    };
}

/// A box's ascent and descent with its leading, half above and half
/// below, the half above down to a whole pixel, as Blink splits it
/// (`CalculateLeadingSpace`).
fn verticalOf(l: *Layout, style: *const css.Style, face: *const Face) Vertical {
    _ = l;
    return verticalAbout(style, face, face.metrics.ascent, face.metrics.descent);
}

/// How a text in `style` stands in a column of a block whose writing
/// mode is `mode`, a vertical one (CSS Writing Modes 3's 5.1): as its
/// `text-orientation` says, all of it turned in `sideways-rl` and
/// `sideways-lr`. Since 1.29.
pub fn orientationIn(mode: css.WritingMode, style: *const css.Style) seam.Orientation {
    // Text combined stands as one upright unit (since 1.34).
    if (combinedIn(mode, style)) return .upright;
    return switch (mode) {
        .sideways_rl => .sideways,
        .sideways_lr => .sideways_left,
        .horizontal_tb, .vertical_rl, .vertical_lr => switch (style.text.text_orientation) {
            .mixed => .mixed,
            .upright => .upright,
            .sideways => .sideways,
        },
    };
}

/// Whether `char` is an ideograph, a kana or a hangul: of the scripts
/// fullwidth punctuation beside it is shaped in (`Content.scriptless`,
/// since 1.67).
fn ofHan(char: u32) bool {
    return (char >= 0x3040 and char <= 0x30FA) or (char >= 0x30FC and char <= 0x30FF) or
        (char >= 0x3400 and char <= 0x4DBF) or (char >= 0x4E00 and char <= 0x9FFF) or
        (char >= 0xF900 and char <= 0xFAFF) or (char >= 0xAC00 and char <= 0xD7AF) or
        (char >= 0x1100 and char <= 0x11FF) or (char >= 0x20000 and char <= 0x3FFFF);
}

/// Whether a text in `style` is set across as one upright unit an em
/// long in a column of a block whose writing mode is `mode`
/// (`text-combine-upright: all`, CSS Writing Modes 3's 9.1): in
/// `vertical-rl` and `vertical-lr`; the sideways modes and lines across
/// set no text so. Since 1.34.
pub fn combinedIn(mode: css.WritingMode, style: *const css.Style) bool {
    return style.text.text_combine_upright == .all and (mode == .vertical_rl or mode == .vertical_lr);
}

/// The length down its column of the text from `start` to `end` of a
/// text item combined (`combinedIn`): the em for all of it, a part its
/// share by bytes. Its letter and word spacing count for nothing, as
/// the layout rules of CSS Writing Modes 3's 9.1 have it.
fn combinedLength(item: Item, start: u32, end: u32) i32 {
    const whole = item.end - item.start;
    if (end <= start or whole == 0) return 0;
    const em: i64 = item.face.?.size;
    return @intCast(@divTrunc(em * (end - start), whole));
}

/// Whether a text fragment of `item` is a text combined (`combinedIn`)
/// once its line is put back in its column (`frame.linesBack`): it
/// stands upright, as a text that asks to be combined stands only where
/// it is. Since 1.34.
pub fn combinedFragment(item: *const Item, f: box_mod.Fragment) bool {
    return f.column == @intFromEnum(seam.Orientation.upright) and item.style.text.text_combine_upright == .all;
}

/// `verticalOf` with the font's line split into `a` above the line its
/// text stands on and `d` below it.
fn verticalAbout(style: *const css.Style, face: *const Face, a: i32, d: i32) Vertical {
    return verticalLed(lineHeight(style, face), a, d);
}

/// A line `height` high about a font's `a` above and `d` below.
fn verticalLed(height: i32, a: i32, d: i32) Vertical {
    const lead = height - (a + d);
    const above = @divFloor(@divTrunc(lead, 2), seam.unit) * seam.unit;
    return .{ .ascent = a + above, .descent = d + (lead - above), .font_ascent = a, .font_descent = d };
}

/// Where `vertical-align` puts a box's baseline against its parent's.
fn placeVertically(l: *Layout, v: *Vertical, style: *const css.Style, parent: *const Vertical, parent_face: *const Face) void {
    const va = style.box.vertical_align;
    const size = parent_face.size;
    const x_height = parent_face.metrics.x_height;
    v.shift = parent.shift + switch (va.kind) {
        .baseline => 0,
        .sub => @divTrunc(size, 5) + seam.unit,
        .super => -(@divTrunc(size, 3) + seam.unit),
        .text_top => -parent.font_ascent + v.ascent,
        .text_bottom => parent.font_descent - v.descent,
        .middle => -@divTrunc(x_height, 2) - @divTrunc(v.descent - v.ascent, 2),
        .length => -l.length(va.value, v.ascent + v.descent),
        .top, .bottom => 0,
    };
    v.edge = switch (va.kind) {
        .top => .top,
        .bottom => .bottom,
        else => .no,
    };
}

/// A space `text-autospace` puts before the character at `at` of the
/// content's text, after the one before it (`Content.findAutospaces`):
/// `amount` wide (64ths). Where the one before is in a run read from
/// right to left and the one at `at` is not of it (`ahead`), the space
/// goes before the run after it, as Blink puts it at the start of the
/// next item where the one before is not left to right
/// (`TextAutoSpace::InsertSpaceBefore`): drawn on that run's side.
const AutoSpace = struct { at: u32, amount: i32, ahead: bool = false };

/// What `text-autospace` puts a space between (CSS Text 4's 6.4.1), as
/// Blink's `TextAutoSpace::GetType` sorts a character: an ideograph -
/// of the Han script, or one of U+3041 to U+30FF and U+31C0 to U+31FF
/// that is no punctuation -; a letter, a mark or a decimal digit that
/// is not fullwidth; or another.
/// A mark (`mark`) is of the character before it.
const AutospaceClass = enum { ideograph, letter, mark, other };

/// The punctuation Chrome 159 spaces as letters in a text of Chinese
/// (`lang="zh"`): `! # % & , . : ; ? @ \ §` - not `" ' * /`, a bracket,
/// `·` or `…` -, as measured there.
fn zhPunctuation(char: u32) bool {
    return switch (char) {
        '!', '#', '%', '&', ',', '.', ':', ';', '?', '@', '\\', 0xA7 => true,
        else => false,
    };
}

/// Whether a language (`languageOf`) is Chinese: `zh`, or `zh-` and more.
fn isChinese(language: ?[]const u8) bool {
    const lang = language orelse return false;
    if (lang.len < 2 or std.ascii.toLower(lang[0]) != 'z' or std.ascii.toLower(lang[1]) != 'h') return false;
    return lang.len == 2 or lang[2] == '-' or lang[2] == '_';
}

fn autospaceClass(unicode_base: *UnicodeBase, char: u32) AutospaceClass {
    if (char < 0x80) {
        const ch: u8 = @intCast(char);
        return if (std.ascii.isAlphanumeric(ch)) .letter else .other;
    }
    const class = unicode_base.CharClass(char);
    const punctuation = class == .punctuation or class == .dash or class == .open;
    if (((char >= 0x3041 and char <= 0x30FF) or (char >= 0x31C0 and char <= 0x31FF)) and !punctuation) return .ideograph;
    const han: u32 = @as(u32, 'H') << 24 | @as(u32, 'a') << 16 | @as(u32, 'n') << 8 | 'i';
    if (unicode_base.CharScript(char, unicode.UNICODE_SCRIPT) == han) return .ideograph;
    if (class == .mark) return .mark;
    const letter = switch (class) {
        .upper, .lower, .title, .letter, .digit => true,
        else => false,
    };
    // Fullwidth (East Asian Width F): the ideographic space and the
    // forms of U+FF01 to U+FF60 and U+FFE0 to U+FFE6.
    const fullwidth = char == 0x3000 or (char >= 0xFF01 and char <= 0xFF60) or (char >= 0xFFE0 and char <= 0xFFE6);
    return if (letter and !fullwidth) .letter else .other;
}

/// The first of `all` (in order) after `start`.
fn autospaceAfter(all: []const AutoSpace, start: u32) usize {
    var low: usize = 0;
    var high: usize = all.len;
    while (low < high) {
        const mid = (low + high) / 2;
        if (all[mid].at <= start) low = mid + 1 else high = mid;
    }
    return low;
}

/// A piece the content is cut into for breaking: an edge, an inline
/// block, a forced break, or text from one soft wrap opportunity to
/// the next within one item.
pub const Unit = struct {
    item: u32,
    start: u32 = 0,
    end: u32 = 0,
    width: i32 = 0,
    /// Its least width, for the least of the block (an inline block's).
    least: i32 = 0,
    /// What hangs at its end if a line breaks after it: its spaces.
    hang: i32 = 0,
    /// Those spaces are kept (`pre-wrap`, `pre`): at the end of a line
    /// not broken they hang only where it would overflow, and count in
    /// its greatest width (CSS Text 3's 4.1.3).
    kept: bool = false,
    /// A line may break before it.
    break_before: bool = false,
    /// It is the rest of a word broken inside to fit, with a hyphen
    /// (`hyphenationOf`) or where its text lets a word break
    /// (`splitUnit`): a line breaks before it, but its word began
    /// before it.
    inside: bool = false,
    forced: bool = false,
    /// A tab kept: its width is where it stands on its line makes it
    /// (`widthAt`), and `width`, `least` and `hang` are not read.
    tab: ?Tab = null,
    /// What a line that ends after it adds: the hyphen it ends with,
    /// where its text ends with a soft hyphen or its word was broken
    /// there with a hyphen - or the text before a box it closes.
    hyphen: i32 = 0,
    /// An inline box's start or end: what hangs before it at a line's
    /// end hangs past it (`hangAfter`). A box out of the flow too.
    edge: bool = false,
    /// A float's: placed, or put off to below its line, as its line was
    /// broken (`layoutAround`).
    placed: bool = false,
    /// Its text is a bracket or dot of `text-spacing-trim`: its place in
    /// `Content.trims`, else `none` (since 1.66).
    trimmed: u32 = none,
    /// The start or end of a ruby column whose annotation hangs as
    /// `ruby-overhang: spaces` has it: its place in `Content.hangs`,
    /// else `none` (since 1.67; `Pen`).
    hang_of: u32 = none,
    /// What hangs at its end has ideographic spaces (`hangingFrom`):
    /// Chrome counts it in the block's least and greatest widths (since
    /// 1.67).
    ideographic: bool = false,
};

/// The soft hyphen, U+00AD, in UTF-8.
const soft_hyphen = "\u{AD}";

/// The hyphen a line broken at a soft hyphen in `style` ends with:
/// `hyphenate-character`'s, `-` for `auto`.
fn hyphenOf(style: *const css.Style) []const u8 {
    return if (style.text.hyphenate_character) |h| mem.span(h) else "-";
}

/// A tab where white space is kept (CSS Text 3's 4.2): as wide as it
/// takes to reach the next of its stops, every `size` from the start of
/// the block's content box, and not nearer than `min` to it, else to
/// the stop after.
const Tab = struct {
    size: i32,
    min: i32,
    /// It hangs at the end of a line, as a space does.
    hangs: bool,

    fn width(t: Tab, x: i32) i32 {
        if (t.size <= 0) return 0;
        var w = t.size - @mod(x, t.size);
        if (w < t.min) w += t.size;
        return w;
    }
};

/// The tabs of text in `style`: `tab-size` spaces of the block's font,
/// each with the block's letter and word spacing, or a length; none
/// nearer its stop than half a `0` of the block's font (CSS Text 4's
/// 4.1.2), each of a run of them too - as Blink has it since its
/// `TabStopThresholdCh` (stable after Chrome 159, whose threshold is
/// half a space: tab-stop-threshold-007 tells them apart), from the
/// block's font (`FontForTab`) since 1.67, the text's own before.
fn tabOf(c: *const Content, style: *const css.Style) Tab {
    const ts = style.text.tab_size;
    const size = if (ts.is_length) seam.fromPx(ts.value) else blk: {
        const spacing = spacingOf(c.l, c.block.style);
        const space = c.block_face.metrics.space + spacing.letter + spacing.word;
        break :blk seam.fromPx(ts.value * @as(f32, @floatFromInt(space)) / @as(f32, @floatFromInt(seam.unit)));
    };
    const m = c.block_face.metrics;
    const zero = if (m.zero > 0) m.zero else m.space;
    return .{ .size = size, .min = @divTrunc(zero, 2), .hangs = spacesHang(style) };
}

/// Whether the spaces and tabs at the end of a line in `style` hang:
/// not where they are kept as they are - `break-spaces`, and `pre`,
/// whose lines do not wrap and which overflow with them, as Chrome has
/// it (CSS Text 3's 4.1.3; since 1.49).
fn spacesHang(style: *const css.Style) bool {
    const t = style.text;
    return switch (t.white_space_collapse) {
        .break_spaces => false,
        .preserve => t.text_wrap_mode == .wrap,
        else => true,
    };
}

/// A walk along a line's units from its start (since 1.67): each
/// measured where it stands, `x` from the start of the block's content
/// - a tab to its stop -, and the edges of a ruby column of
/// `ruby-overhang: spaces` beside tabs set as Blink's line breaker sets
/// them when it comes to them (`ruby.Hang`): its start by the tabs of
/// the white space just walked (`ruby.hangBefore`), its end by those
/// after it, which Blink measures from where the column would end were
/// its annotation not to hang over them, and pulls back then
/// (`ruby.hangAfter`). Each unit of the line is walked once, in order.
const Pen = struct {
    /// How wide the tabs of the white space just walked were - before
    /// the edges of inline boxes walked since, where `cut`: past them
    /// only a column's start hangs over it.
    tabs: i32 = 0,
    cut: bool = false,
    /// The last column closed on the line, and how far its annotation
    /// hung past it (Blink's `end_overhang`).
    close: u32 = none,
    hung: i32 = 0,
    /// The column closed whose annotation hangs over the tabs after
    /// it, and where it would have ended had it not.
    over: u32 = none,
    unhung: i32 = 0,

    /// Unit `i`'s width at `x`, the walk on past it.
    fn width(p: *Pen, c: *const Content, units: []const Unit, i: u32, x: i32) i32 {
        const u = units[i];
        if (c.hangs.len == 0) return if (u.tab) |t| t.width(x) else u.width;
        const items = c.items.items();
        const item = items[u.item];
        switch (item.kind) {
            .open, .close => {
                if (!item.box.flags.ruby_column) {
                    p.cut = true;
                    return u.width;
                }
                var w = u.width;
                if (item.kind == .close) {
                    p.close = i;
                    p.hung = 0;
                    p.over = none;
                }
                if (u.hang_of != none) {
                    const h = c.hangs.items()[u.hang_of];
                    const measure = RubyMeasure{ .c = c };
                    if (item.kind == .open) {
                        if (h.measured_start) {
                            const past = if (p.close != none and ruby.columnBefore(items, units, i) == p.close) p.hung else 0;
                            w = h.start - ruby.hangBefore(c.text.items(), items, units, i, h, p.tabs, past, measure);
                        }
                    } else if (h.measured_end) {
                        p.unhung = x +| h.end;
                        p.hung = ruby.hangAfter(c.text.items(), items, units, i, h, p.unhung, none, measure).hang;
                        p.over = i;
                        w = h.end - p.hung;
                    } else p.hung = h.hang_end;
                }
                p.tabs = 0;
                p.cut = false;
                return w;
            },
            .text => {
                if (u.tab) |t| {
                    var at = x;
                    if (p.over != none) {
                        const h = c.hangs.items()[units[p.over].hang_of];
                        if (ruby.hangAfter(c.text.items(), items, units, p.over, h, p.unhung, i, RubyMeasure{ .c = c }).at) |a| at = a else p.over = none;
                    }
                    const w = t.width(at);
                    if (p.cut) p.tabs = 0;
                    p.tabs +|= w;
                    p.cut = false;
                    return w;
                }
                if (u.end == u.start or !ruby.allSpaces(c.text.items()[u.start..u.end])) {
                    p.tabs = 0;
                    if (u.end > u.start) p.over = none;
                } else if (p.cut) p.tabs = 0;
                p.cut = false;
                return u.width;
            },
            else => {
                p.tabs = 0;
                p.cut = false;
                p.over = none;
                return u.width;
            },
        }
    }
};

/// What hangs at the end of a line that ends with `u`, `width` wide,
/// where `before` hung at the end of the unit before: a tab, and spaces
/// with nothing else in their unit, hang with what hung before them;
/// past an inline box's start or end, its padding, border and margin
/// counted, what hung before it hangs still.
fn hangAfter(u: Unit, width: i32, before: i32) i32 {
    if (u.edge) return before;
    if (u.tab) |t| return if (t.hangs) before +| width else 0;
    if (u.hang > 0 and u.hang == u.width) return before +| u.hang;
    return u.hang;
}

pub fn spacingOf(l: *Layout, style: *const css.Style) seam.Spacing {
    const t = style.text;
    const size = seam.fromPx(style.font.size);
    return .{
        .letter = if (t.letter_spacing.normal) 0 else l.length(t.letter_spacing.value, size),
        .word = l.length(t.word_spacing, size),
    };
}

/// The soft wrap opportunities `breaks` without those inside a text
/// combined (`combinedIn`, since 1.34): a unit no line breaks in. Those
/// at its ends are its characters', as Blink breaks lines there.
fn keepCombined(c: *const Content, breaks: *List(u32)) void {
    const items = c.items.items();
    const found = breaks.items();
    var kept: usize = 0;
    // The first item that ends past the opportunity looked at.
    var k: usize = 0;
    for (found) |at| {
        while (k < items.len and items[k].end <= at) k += 1;
        var inside = false;
        var j = k;
        while (j < items.len and items[j].start < at) : (j += 1) {
            if (c.combined(items[j])) inside = true;
        }
        if (inside) continue;
        found[kept] = at;
        kept += 1;
    }
    breaks.len = kept;
}

/// The soft wrap opportunities of the block's text, in order: each where
/// the text item the character before it is in lets it break, by its
/// box's `line-break`, `word-break` and `hyphens` - the block's for an
/// inline block's character. Unicode's rules read the whole text in each
/// tailoring the items ask for, one in most blocks.
fn breaksOf(c: *Content, breaks: *List(u32)) Error!void {
    try unicodeBreaks(c, breaks);
    // `break-spaces`: one after every space too, between two as well
    // (CSS Text 3's 5.1) - and after every ideographic space, as Blink
    // breaks there (since 1.67).
    const m = c.l.memory;
    const text = c.text.items();
    var spaces: List(u32) = .{};
    defer spaces.deinit(m);
    for (c.items.items()) |item| {
        if (item.kind != .text) continue;
        // White space kept in a box that does not wrap, after a space:
        // one there too, which the space's box gives where it wraps -
        // the line breaking rules run spaces together, Blink ends the
        // run at the box (`X <span style="white-space: pre">\t</span>`).
        if (!wraps(item.style) and item.start > 0 and item.start < item.end and vanishes(text[item.start]) and vanishes(text[item.start - 1])) try spaces.append(m, item.start);
        if (item.style.text.white_space_collapse != .break_spaces) continue;
        var at = item.start;
        while (at < item.end) : (at += 1) {
            if (text[at] == ' ' and at + 1 < text.len) try spaces.append(m, at + 1);
            if (at + 3 <= item.end and at + 3 < text.len and mem.eql(u8, text[at .. at + 3], ideographic_space)) try spaces.append(m, at + 3);
        }
    }
    if (spaces.len == 0) return;
    var merged: List(u32) = .{};
    defer merged.deinit(m);
    const found = breaks.items();
    const more = spaces.items();
    var i: usize = 0;
    var j: usize = 0;
    while (i < found.len or j < more.len) {
        const next = if (j == more.len or (i < found.len and found[i] <= more[j])) found[i] else more[j];
        if (i < found.len and found[i] == next) i += 1;
        if (j < more.len and more[j] == next) j += 1;
        try merged.append(m, next);
    }
    breaks.len = 0;
    for (merged.items()) |at| try breaks.append(m, at);
}

/// The soft wrap opportunities UAX 14 finds, each character's by its
/// own box's tailoring.
fn unicodeBreaks(c: *Content, breaks: *List(u32)) Error!void {
    const m = c.l.memory;
    const unicode_base = c.l.unicode_base;
    var place: unicode.LineBreak = undefined;
    const text = c.text.items();
    const items = c.items.items();
    // The tailorings asked for, the block's first; each text item's
    // worked out once (its language looked for up the tree).
    var tailorings: [tailoring_count]unicode.LineTailoring = undefined;
    tailorings[0] = tailoringOf(c.l, c.block, c.block.style);
    var count: usize = 1;
    const of_item = m.alloc(u8, items.len) orelse return error.OutOfMemory;
    defer m.free(u8, of_item);
    for (items, of_item) |item, *index| {
        index.* = if (item.kind == .text) tailoringIndex(&tailorings, &count, tailoringOf(c.l, item.box, item.style)) else 0;
    }
    if (count == 1) {
        var breaker: unicode.LineBreaker = .{ .text = text, .tailoring = tailorings[0] };
        while (unicode_base.NextLineBreak(&breaker, &place)) {
            if (place.at >= text.len) break;
            try breaks.append(m, @intCast(place.at));
        }
        return;
    }
    // Whose tailoring each byte's character has.
    const which = m.alloc(u8, text.len) orelse return error.OutOfMemory;
    defer m.free(u8, which);
    @memset(which, 0);
    for (items, of_item) |item, index| {
        if (item.kind == .text) @memset(which[item.start..item.end], index);
    }
    const allowed = m.alloc(bool, text.len) orelse return error.OutOfMemory;
    defer m.free(bool, allowed);
    @memset(allowed, false);
    for (tailorings[0..count], 0..) |t, index| {
        var breaker: unicode.LineBreaker = .{ .text = text, .tailoring = t };
        while (unicode_base.NextLineBreak(&breaker, &place)) {
            if (place.at >= text.len) break;
            if (place.at > 0 and which[place.at - 1] == index) allowed[place.at] = true;
        }
    }
    for (allowed, 0..) |yes, at| {
        if (yes) try breaks.append(m, @intCast(at));
    }
}

/// As many line break tailorings as there are: each strictness with each
/// `word-break`, soft hyphens breaking or not, tailored for Chinese and
/// Japanese or not.
const tailoring_count = @typeInfo(@FieldType(unicode.LineTailoring, "strictness")).@"enum".fields.len *
    @typeInfo(@FieldType(unicode.LineTailoring, "word_break")).@"enum".fields.len * 2 * 2;

/// Where `t` is in `list`, put at its end if it is not yet there.
fn tailoringIndex(list: *[tailoring_count]unicode.LineTailoring, count: *usize, t: unicode.LineTailoring) u8 {
    for (list[0..count.*], 0..) |known, i| {
        if (std.meta.eql(known, t)) return @intCast(i);
    }
    list[count.*] = t;
    count.* += 1;
    return @intCast(count.* - 1);
}

/// The line break tailoring of box `b`'s text in `style`: its
/// `line-break`, `word-break` and `hyphens`, and its language as Chrome
/// asks ICU's rules for one - the language's primary subtag, read as ICU
/// reads a locale (`ja-JP`, `zh_TW`, `ZH`, `zho`; not ` zh` or
/// `zh.utf8`). Chinese is tailored for (`cjk`) with `line-break: auto`,
/// `normal` and `loose`; Japanese and Korean with `normal` and `loose`
/// only: `auto` asks ICU for a language's default rules, which for
/// Japanese are those of no language, and for Korean a file Chrome's ICU
/// lacks, so the default language's. Korean broken strictly asks for
/// that file too, and is broken normally.
fn tailoringOf(l: *Layout, b: *const Box, style: *const css.Style) unicode.LineTailoring {
    const t = style.text;
    var strictness: unicode.LineStrictness = switch (t.line_break) {
        .strict => .strict,
        .loose => .loose,
        .anywhere => .anywhere,
        .auto, .normal => .normal,
    };
    var cjk = false;
    if (t.line_break != .anywhere) {
        const language = languageOf(l, b) orelse "";
        const primary = language[0 .. mem.indexOfAny(u8, language, "-_") orelse language.len];
        const same = std.ascii.eqlIgnoreCase;
        if (same(primary, "zh") or same(primary, "zho")) {
            cjk = true;
        } else if (same(primary, "ja") or same(primary, "jpn") or same(primary, "ko") or same(primary, "kor")) {
            cjk = t.line_break == .normal or t.line_break == .loose;
            if (t.line_break == .strict and (same(primary, "ko") or same(primary, "kor"))) strictness = .normal;
        }
    }
    return .{
        .strictness = strictness,
        .word_break = switch (t.word_break) {
            .break_all => .break_all,
            .keep_all => .keep_all,
            else => .normal,
        },
        .soft_hyphens = t.hyphens != .none,
        .cjk = cjk,
    };
}

/// Whether text in `style` may wrap.
fn wraps(style: *const css.Style) bool {
    return style.text.text_wrap_mode == .wrap;
}

/// How text in `style` lets a word break where a line has nowhere else
/// to: `overflow-wrap`, and `word-break: break-word`, which is
/// `anywhere`; not at all where the text does not wrap.
const WordBreaking = enum { no, break_word, anywhere };

fn wordBreakingOf(style: *const css.Style) WordBreaking {
    const t = style.text;
    if (!wraps(style)) return .no;
    if (t.word_break == .break_word or t.overflow_wrap == .anywhere) return .anywhere;
    if (t.overflow_wrap == .break_word) return .break_word;
    return .no;
}

/// The content cut into units, each measured.
fn unitsOf(c: *Content, units: *List(Unit)) Error!void {
    const l = c.l;
    const m = l.memory;
    const text = c.text.items();
    // The soft wrap opportunities, in order.
    var breaks: List(u32) = .{};
    defer breaks.deinit(m);
    try breaksOf(c, &breaks);
    if (c.combines) keepCombined(c, &breaks);
    // Those inside text that does not wrap dropped: a line may break
    // between two characters only where both may wrap - an inline
    // block's by the box it is in.
    const items = c.items.items();
    const may_wrap = m.alloc(bool, text.len) orelse return error.OutOfMemory;
    defer m.free(bool, may_wrap);
    @memset(may_wrap, wraps(c.block.style));
    for (items, 0..) |item, index| {
        const style = switch (item.kind) {
            .text => item.style,
            .atomic => blk: {
                const parent = c.vertical.items()[index].parent;
                break :blk if (parent == none) c.block.style else items[parent].style;
            },
            else => continue,
        };
        @memset(may_wrap[item.start..item.end], wraps(style));
    }
    // A wrap opportunity after a space is the space's box's to give
    // (CSS Text 3's 5.1): before a box that does not wrap too. One between
    // two letters is the nearest box's they are both in: a line breaks
    // between two boxes that do not wrap in one that does.
    const owner = m.alloc(u32, text.len) orelse return error.OutOfMemory;
    defer m.free(u32, owner);
    @memset(owner, none);
    for (items, 0..) |item, index| switch (item.kind) {
        .text, .atomic => @memset(owner[item.start..item.end], @intCast(index)),
        else => {},
    };
    var kept: usize = 0;
    for (breaks.items()) |at| {
        if (at == 0) continue;
        if (vanishes(text[at - 1])) {
            if (!may_wrap[at - 1]) continue;
        } else if (owner[at - 1] == owner[at] or owner[at - 1] == none or owner[at] == none) {
            if (!may_wrap[at - 1] or !may_wrap[at]) continue;
        } else if (!c.wrapsBetween(owner[at - 1], owner[at])) continue;
        breaks.items()[kept] = at;
        kept += 1;
    }
    breaks.len = kept;

    var next_break: usize = 0;
    var next_trim: usize = 0;
    var claimed: u32 = none;
    // The unit after an inline block may begin a line.
    var force_next = false;
    for (items, 0..) |item, index| {
        const i: u32 = @intCast(index);
        switch (item.kind) {
            // Ruby: an annotation is no place a line breaks, and takes no
            // room (`ruby.fit`).
            .atomic => if (item.box.flags.ruby_annotation) {
                try units.append(m, .{ .item = i, .start = item.start, .end = item.end, .least = c.least.items()[index], .edge = true });
                continue;
            },
            else => {},
        }
        switch (item.kind) {
            .open, .atomic => {
                var u = Unit{ .item = i, .start = item.start, .end = item.end, .width = item.width, .least = c.least.items()[index], .edge = item.kind == .open };
                while (next_break < breaks.len and breaks.items()[next_break] < item.start) next_break += 1;
                if (next_break < breaks.len and breaks.items()[next_break] == item.start and claimed != item.start) {
                    u.break_before = true;
                    claimed = item.start;
                }
                if (item.kind == .atomic and may_wrap[item.start] and item.start > 0 and claimed != item.start) {
                    // Always a soft wrap opportunity beside an inline
                    // block (CSS Text 3's 5.1), where it may wrap.
                    u.break_before = true;
                    claimed = item.start;
                }
                if (force_next and claimed != item.start) {
                    u.break_before = true;
                    claimed = item.start;
                }
                force_next = item.kind == .atomic and may_wrap[item.start];
                try units.append(m, u);
            },
            // A line that ends after a box closed on a soft hyphen ends
            // with its hyphen still.
            .close => try units.append(m, .{ .item = i, .start = item.start, .end = item.end, .width = item.width, .least = item.width, .hyphen = if (units.len > 0) units.items()[units.len - 1].hyphen else 0, .edge = true }),
            .line_break => {
                force_next = false;
                try units.append(m, .{ .item = i, .start = item.start, .end = item.end, .forced = true });
            },
            // Taking no room, and no place a line breaks.
            .out => try units.append(m, .{ .item = i, .start = item.start, .end = item.end, .least = c.least.items()[index], .edge = true }),
            .text => {
                if (item.style.text.hyphens == .auto and l.hyphenation != null) c.auto_hyphens = true;
                const spacing = spacingOf(l, item.style);
                var tab: ?Tab = null;
                var at = item.start;
                // A bracket or dot of `text-spacing-trim` alone in it:
                // how wide it is whole and halved (since 1.66).
                var trimmed: u32 = none;
                while (next_trim < c.trims.len and c.trims.items()[next_trim].item < i) next_trim += 1;
                if (next_trim < c.trims.len and c.trims.items()[next_trim].item == i) {
                    trimmed = @intCast(next_trim);
                    const t = &c.trims.items()[next_trim];
                    var it = item;
                    it.face = t.plain;
                    t.whole = c.widthOf(it, item.start, item.end, spacing);
                    it.face = t.halted;
                    t.half = c.widthOf(it, item.start, item.end, spacing);
                }
                while (at < item.end) {
                    while (next_break < breaks.len and breaks.items()[next_break] < at) next_break += 1;
                    var u = Unit{ .item = i, .start = at, .trimmed = trimmed };
                    if (next_break < breaks.len and breaks.items()[next_break] == at and claimed != at) {
                        u.break_before = true;
                        claimed = at;
                    }
                    if (force_next and claimed != at) {
                        u.break_before = true;
                        claimed = at;
                    }
                    force_next = false;
                    var end = item.end;
                    var n = next_break;
                    while (n < breaks.len and breaks.items()[n] <= at) n += 1;
                    if (n < breaks.len and breaks.items()[n] < end) end = breaks.items()[n];
                    // A unit is of one level: another begins where it
                    // changes, which is no place a line breaks for that.
                    end = c.levelEnd(at, end);
                    // A tab kept is a unit of its own.
                    if (text[at] == '\t') {
                        if (tab == null) tab = tabOf(c, item.style);
                        u.end = at + 1;
                        u.tab = tab;
                        try units.append(m, u);
                        at += 1;
                        continue;
                    }
                    if (mem.indexOfScalarPos(u8, text[0..end], at, '\t')) |t| end = @intCast(t);
                    u.end = end;
                    // Its trailing spaces hang.
                    var word_end = end;
                    const hangs = spacesHang(item.style) and !c.combined(item);
                    if (hangs) {
                        word_end = hangStart(text, item, at, word_end);
                    }
                    const word = c.wordWidth(item, at, word_end, end, spacing);
                    u.ideographic = !allBlank(text[word_end..end]);
                    u.hang = if (u.ideographic) c.widthOf(item, word_end, end, spacing) else c.spacesWidth(item, word_end, end, spacing);
                    // A space `text-autospace` puts after it hangs too:
                    // none at the end of a line (since 1.73).
                    u.kept = item.style.text.white_space_collapse == .preserve;
                    u.width = word + u.hang;
                    if (word_end == end and end > at) u.hang +|= c.autospaceEnding(end);
                    u.least = u.width;
                    if (item.style.text.hyphens != .none and mem.endsWith(u8, text[at..end], soft_hyphen)) {
                        u.hyphen = c.lengthOf(item, hyphenOf(item.style), spacing, false);
                    }
                    try units.append(m, u);
                    at = end;
                }
            },
        }
    }
    // Ruby: each column one piece, as wide as it is laid out.
    c.hangs.len = 0;
    if (c.ruby) try ruby.fit(m, text, c.items.items(), units.items(), c.least.items(), &c.hangs, RubyMeasure{ .c = c });
}

/// What `ruby.fit` measures with: a piece of a text item, from `start`
/// to `end`, as wide as the item lays it out, with its spacing.
const RubyMeasure = struct {
    c: *const Content,

    /// A tab's width where it stands, `x` from the start of the block's
    /// content.
    pub fn tab(_: RubyMeasure, u: Unit, x: i32) i32 {
        return u.tab.?.width(x);
    }

    pub fn width(m: RubyMeasure, item: u32, start: u32, end: u32) i32 {
        const it = m.c.items.items()[item];
        return m.c.widthOf(it, start, end, spacingOf(m.c.l, it.style));
    }
};

/// The lines: each a range of units, and how far in it begins.
const Span = struct { first: u32, end: u32, indent: i32 };

/// `text-indent`: how far in, and which lines it moves - the first, and
/// each after a forced break too (`each-line`), or all others
/// (`hanging`).
const Indent = struct {
    amount: i32 = 0,
    hanging: bool = false,
    each_line: bool = false,
    /// Its block's first line is the first formatted line of an element
    /// (`formatsFirst`).
    formats_first: bool = true,

    fn of(in: Indent, first: bool) i32 {
        return if ((first and in.formats_first) != in.hanging) in.amount else 0;
    }
};

/// Whether `block`'s first line is the first formatted line of an
/// element, which `text-indent` indents: not where it is an anonymous
/// block after something else in a block container, as Blink asks
/// (`CanContainFirstFormattedLine`; since 1.73) - an anonymous flex or
/// grid item is indented still -, under `each-line` too, as Chrome 159
/// has it (WPT's text-indent-each-line-after-block-level-box asks
/// otherwise).
fn formatsFirst(block: *const Box) bool {
    if (!block.flags.anonymous or block.node != null or block.pseudo != .none) return true;
    const up = block.parent orelse return true;
    const inside = up.style.box.display.inside;
    if (inside != .flow and inside != .flow_root) return true;
    return up.first == block;
}

/// Where a line that ends at the forced break `units[i]` ends: past the
/// ends of the boxes closed right after it, which Blink keeps on it -
/// no box goes on to the next line with nothing of it there.
fn pastForced(c: *const Content, units: []const Unit, i: u32) u32 {
    const items = c.items.items();
    var e = i + 1;
    while (e < units.len and items[units[e].item].kind == .close) e += 1;
    return e;
}

/// The first line, which a first putting in found to end inside a word
/// broken with a hyphen, ending so again: its last text's unit with the
/// hyphen in that text's style.
fn endFirstHyphenated(c: *Content, units: []Unit) void {
    const items = c.items.items();
    var k = c.first_end;
    while (k > 0) {
        k -= 1;
        const item = items[units[k].item];
        if (item.kind != .text) continue;
        units[k].hyphen = c.lengthOf(item, hyphenOf(item.style), spacingOf(c.l, item.style), false);
        return;
    }
}

/// Whether the line that ends before `units[end]` ends at a forced
/// break, the ends of boxes after it or not.
fn endsForced(c: *const Content, units: []const Unit, end: u32) bool {
    const items = c.items.items();
    var k = end;
    while (k > 0 and items[units[k - 1].item].kind == .close) k -= 1;
    return k > 0 and units[k - 1].forced;
}

fn breakLines(c: *Content, units: *List(Unit), available: i32, indent: Indent, spans: *List(Span)) Error!void {
    const l = c.l;
    var line_start: u32 = 0;
    var first = true;
    var line_indent = indent.of(true);
    var x: i32 = line_indent;
    // Where the line's tabs and ruby columns stand (`Pen`).
    var pen: Pen = .{};
    // What hangs at the line's end if it ends here, and what its last
    // closing bracket may give back (`giveAfter`, since 1.66).
    var hang: i32 = 0;
    var give: i32 = 0;
    // The line was begun by a soft wrap (`startDelta`).
    var soft = false;
    var candidate: u32 = none;
    var i: u32 = 0;
    while (i < units.len) : (i += 1) {
        if (i == c.first_end and line_start == 0 and i > 0) {
            // The first line ends where its content in its own styles
            // ended it.
            try spans.append(l.memory, .{ .first = 0, .end = i, .indent = line_indent });
            line_start = i;
            first = false;
            line_indent = indent.of(false);
            x = line_indent;
            pen = .{};
            hang = 0;
            give = 0;
            soft = true;
            candidate = none;
        }
        const u = units.items()[i];
        if (i > line_start and u.break_before and takes(units.items(), i, x - hang, available, candidate, line_start)) candidate = i;
        const w = pen.width(c, units.items(), i, x) +| c.startDelta(units.items(), line_start, i, soft);
        x +|= w;
        hang = hangAfter(u, w, hang);
        give = c.giveAfter(u, give);
        if (u.forced) {
            const end = pastForced(c, units.items(), i);
            try spans.append(l.memory, .{ .first = line_start, .end = end, .indent = line_indent });
            line_start = end;
            i = end - 1;
            first = indent.each_line;
            line_indent = indent.of(first);
            x = line_indent;
            pen = .{};
            hang = 0;
            give = 0;
            soft = false;
            candidate = none;
            continue;
        }
        while (x -| hang -| give > available) {
            // The word that overflows broken with a hyphen where it may
            // be, else the line at its last place to break.
            var end = candidate;
            if (try hyphenationOf(c, units.items(), line_start, line_indent, i, available, candidate)) |h| {
                try splitHyphenated(c, units, h);
                if (h.unit <= i) i += 1;
                end = h.unit + 1;
                // Broken past the unit that overflowed: on after it.
                if (end > i + 1) i = end - 1;
            } else if (candidate == none or candidate <= line_start) break;
            try spans.append(l.memory, .{ .first = line_start, .end = end, .indent = line_indent });
            line_start = end;
            first = false;
            line_indent = indent.of(false);
            candidate = none;
            soft = true;
            // The units moved to the new line, its tabs where they stand
            // now.
            x = line_indent;
            pen = .{};
            hang = 0;
            give = 0;
            var j = line_start;
            while (j <= i) : (j += 1) {
                const uj = units.items()[j];
                if (j > line_start and uj.break_before and takes(units.items(), j, x - hang, available, candidate, line_start)) candidate = j;
                const wj = pen.width(c, units.items(), j, x) +| c.startDelta(units.items(), line_start, j, soft);
                x +|= wj;
                hang = hangAfter(uj, wj, hang);
                give = c.giveAfter(uj, give);
            }
        }
        // Too wide still, with nowhere to break: inside a word, where its
        // text lets it break.
        if (x -| hang -| give > available) {
            const b = try wordBreakOf(c, units.items()[0 .. i + 1], line_start, line_indent, available) orelse continue;
            if (b.at < units.items()[b.unit].end) try splitUnit(c, units, b);
            const end = b.unit + 1;
            try spans.append(l.memory, .{ .first = line_start, .end = end, .indent = line_indent });
            line_start = end;
            first = false;
            line_indent = indent.of(false);
            candidate = none;
            x = line_indent;
            pen = .{};
            hang = 0;
            give = 0;
            soft = true;
            // On from the rest of the word, on the next line.
            i = end - 1;
        }
    }
    if (line_start < units.len) try spans.append(l.memory, .{ .first = line_start, .end = @intCast(units.len), .indent = line_indent });
}

/// Whether a line breaks before unit `i` rather than where it would
/// have, `used` wide up to it: unless the hyphen a soft hyphen before it
/// shows there takes it past its room, and it has another place.
fn takes(units: []const Unit, i: u32, used: i32, available: i32, candidate: u32, line_start: u32) bool {
    const hyphen = units[i - 1].hyphen;
    if (hyphen == 0 or used + hyphen <= available) return true;
    return candidate == none or candidate <= line_start;
}

/// The most places a word is broken at with a hyphen, and the most bytes
/// of a word that is: one of 64 letters, each of four bytes at most.
const most_points = 64;
const most_word = 4 * 64;

/// The places a word may break at with a hyphen (`pointsOf`), in order:
/// where in the text each is, and the unit it is inside.
const Points = struct {
    at: [most_points]u32 = undefined,
    unit: [most_points]u32 = undefined,
    count: usize = 0,

    /// Whether one is inside unit `unit`.
    fn inside(p: *const Points, unit: u32) bool {
        for (p.unit[0..p.count]) |k| {
            if (k == unit) return true;
        }
        return false;
    }
};

/// The units of the word unit `i` is in, on a line from unit
/// `line_start`: from the last that begins a word - a line may break
/// before it, and it is not the rest of one broken inside -, that
/// follows a forced break or begins the line, to the next that begins a
/// word or is a forced break.
fn wordAround(units: []const Unit, line_start: u32, i: u32) [2]u32 {
    var first = i;
    while (first > line_start) : (first -= 1) {
        const u = units[first];
        if ((u.break_before and !u.inside) or units[first - 1].forced) break;
    }
    var end = i + 1;
    while (end < units.len) : (end += 1) {
        const u = units[end];
        if ((u.break_before and !u.inside) or u.forced) break;
    }
    return .{ first, end };
}

/// The language of box `b`'s text, as Blink takes a style's locale: the
/// `lang` - in XML `xml:lang` - of the nearest element over it that has
/// one, else the document's own (`documentLanguage`); null where there
/// is none. An empty `lang` is no language.
///
/// The answer is kept for the element the walk up begins at
/// (`Layout.languages`), as each of its texts asks it again - each line
/// breaking item, each word hyphenated -; what is kept is let go as the
/// boxes are made again, when the document's own is looked for anew.
fn languageOf(l: *Layout, b: *const Box) ?[]const u8 {
    var box: ?*const Box = b;
    const start = while (box) |at| : (box = at.parent) {
        if (at.node) |n| break n;
    } else return null;
    // The element the walk up the flat tree begins at - a text's
    // parent -, which its texts share.
    var element: ?*const tree.Node = start;
    while (element) |n| : (element = flat.parentOf(n)) {
        if (n.kind == tree.ELEMENT) break;
    }
    if (!l.language_found) {
        // The boxes made again: what was kept may be stale. The
        // document's own language looked for now, which marks them made.
        l.languages = @splat(.{});
        l.languages_next = 0;
        var document = start;
        while (flat.parentOf(document)) |p| document = p;
        _ = documentLanguage(l, document);
    }
    const key = element orelse start;
    for (l.languages) |known| {
        if (known.node == key) return known.language;
    }
    // Up the flat tree, as a style's locale is inherited.
    var node: ?*const tree.Node = key;
    var document = key;
    const found: ?[]const u8 = while (node) |n| : (node = flat.parentOf(n)) {
        document = n;
        if (n.kind != tree.ELEMENT) continue;
        if (states.languageOf(n)) |lang| break mem.span(lang);
    } else documentLanguage(l, document);
    l.languages[l.languages_next] = .{ .node = key, .language = found };
    l.languages_next = (l.languages_next + 1) % @as(u8, l.languages.len);
    return found;
}

/// The document's own language, HTML's pragma-set default language
/// (4.2.5.3): the `content` of its last `<meta
/// http-equiv="content-language">` - its first run of what is not white
/// space -, one that holds a comma passed over; none where it is longer
/// than a tag is kept. Looked for once the boxes are made
/// (`Layout.language`), `document` the document's node.
fn documentLanguage(l: *Layout, document: *const tree.Node) ?[]const u8 {
    if (!l.language_found) {
        l.language_found = true;
        l.language_length = 0;
        const white = " \t\n\r\x0C";
        var at: ?*const tree.Node = document;
        while (at) |n| : (at = tree.nextInTree(n, document)) {
            if (!tree.isHtml(n, .meta)) continue;
            const equiv = tree.attributeValue(n, "http-equiv") orelse continue;
            if (!std.ascii.eqlIgnoreCase(equiv, "content-language")) continue;
            const content = tree.attributeValue(n, "content") orelse continue;
            if (mem.indexOfScalar(u8, content, ',') != null) continue;
            const from = mem.trimStart(u8, content, white);
            const tag = from[0 .. mem.indexOfAny(u8, from, white) orelse from.len];
            if (tag.len == 0) continue;
            l.language_length = if (tag.len <= l.language.len) @intCast(tag.len) else 0;
            @memcpy(l.language[0..l.language_length], tag[0..l.language_length]);
        }
    }
    if (l.language_length == 0) return null;
    return l.language[0..l.language_length];
}

/// Whether a word to be hyphenated is read past `char` before it: a
/// space, or punctuation that opens or quotes - UAX #14's OP and QU, as
/// Blink reads past them (`ShouldSkipLeadingChar`).
fn skippedBefore(unicode_base: *UnicodeBase, char: u32) bool {
    return switch (char) {
        ' ', '\t', '\n', 0xA0 => true,
        '"', '\'', 0xA1, 0xAB, 0xBB, 0xBF, 0x2018, 0x2019, 0x201B...0x201D, 0x201F, 0x2039, 0x203A => true,
        0x275B...0x2760, 0x2E00...0x2E0D, 0x2E1C, 0x2E1D, 0x2E20, 0x2E21, 0x1F676...0x1F678 => true,
        else => unicode_base.CharClass(char) == .open,
    };
}

/// Whether one is read past `char` after it: a space, punctuation or a
/// control (Blink's `ShouldSkipTrailingChar`).
fn skippedAfter(unicode_base: *UnicodeBase, char: u32) bool {
    return switch (unicode_base.CharClass(char)) {
        .space, .punctuation, .dash, .open, .control => true,
        else => false,
    };
}

/// Where the line a word is broken on begins, in the text, and whether
/// the word is its paragraph's last (`lastWord`): what `pointsOf` asks
/// of a word broken as a line is (`hyphenationOf`), not of one measured
/// for the least width.
const OnLine = struct { from: u32, last: bool };

/// The places the word of units `first` to `end` may break at with a
/// hyphen by its language's hyphenation (`hyphens: auto`), into `into`,
/// as Chrome finds them: each text item's part of it on its own - Blink
/// breaks a word in the item that overflows -, the word read from that
/// part's start, or the word's where that is later, to the word's end.
/// The word is read past the spaces and the punctuation that opens or
/// quotes before it and the spaces, punctuation and controls after it;
/// one of fewer letters than `hyphenate-limit-chars` asks (5 for `auto`)
/// has none, nor in English one that begins with a capital, nor where
/// any letter may end a line (`word-break: break-all`, `line-break:
/// anywhere`); a hyphen leaves at least as many letters before and after
/// it as that asks, and never fewer than two before and three after
/// (Chrome's patterns' own). The item's style says whether it is
/// hyphenated, in which language and by which limits; a place counts
/// inside a unit of the item, not at its edges. On a line (`on`), the
/// paragraph's last word is not hyphenated where it begins neither the
/// line nor its item and something but spaces stands before it in the
/// block (Blink's `ShouldHyphenate`). False where there is none.
fn pointsOf(c: *Content, units: []const Unit, first: u32, end: u32, on: ?OnLine, into: *Points) bool {
    into.count = 0;
    const items = c.items.items();
    const text = c.text.items();
    const word_start = units[first].start;
    const word_end = units[end - 1].end;
    var k = first;
    while (k < end) {
        const index = units[k].item;
        var e = k + 1;
        while (e < end and units[e].item == index) e += 1;
        defer k = e;
        const item = items[index];
        if (item.kind != .text) continue;
        const start = @max(word_start, item.start);
        if (on) |line| {
            if (line.last and start > line.from and start > item.start and !onlySpaces(text[0..start])) continue;
        }
        partPoints(c, units, k, e, start, word_end, into);
    }
    return into.count > 0;
}

/// The places of `pointsOf` inside the units `first` to `end` of one
/// text item, its word read from `start` to `stop` in the text.
fn partPoints(c: *Content, units: []const Unit, first: u32, end: u32, start: u32, stop: u32, into: *Points) void {
    const hyphenation = c.l.hyphenation orelse return;
    const unicode_base = c.l.unicode_base;
    const text = c.text.items();
    const item = c.items.items()[units[first].item];
    const t = item.style.text;
    if (t.hyphens != .auto or !wraps(item.style) or t.word_break == .break_all or t.line_break == .anywhere) return;
    const language = languageOf(c.l, item.box) orelse return;
    if (language.len == 0) return;
    var from = start;
    var to = stop;
    while (from < to) {
        const read = utf8.read(text[from..to]);
        if (!skippedBefore(unicode_base, read.char)) break;
        from += @intCast(read.length);
    }
    while (to > from) {
        const read = utf8.readLast(text[from..to]);
        if (!skippedAfter(unicode_base, read.char)) break;
        to -= @intCast(read.length);
    }
    const word = text[from..to];
    if (word.len == 0 or word.len > most_word) return;
    var letters: u32 = 0;
    var capital = false;
    var i: usize = 0;
    while (i < word.len) : (letters += 1) {
        const char = utf8.next(word, &i);
        if (letters == 0) capital = unicode_base.CharClass(char) == .upper;
    }
    const limits = t.hyphenate_limit_chars;
    if (letters < if (limits.word == 0) 5 else limits.word) return;
    if (capital and std.ascii.startsWithIgnoreCase(language, "en")) return;
    const before: u32 = @max(2, limits.before);
    const after: u32 = @max(3, limits.after);
    var found: [most_word]u8 = undefined;
    if (hyphenation.hyphenate(language, word, found[0..word.len], before, after) == 0) return;
    var k = first;
    for (found[0..word.len], 0..) |yes, offset| {
        if (yes == 0) continue;
        const at: u32 = from + @as(u32, @intCast(offset));
        while (k < end and units[k].end <= at) k += 1;
        if (k == end or into.count == most_points) return;
        const u = units[k];
        if (u.start >= at or u.tab != null or c.combined(item)) continue;
        into.at[into.count] = at;
        into.unit[into.count] = k;
        into.count += 1;
    }
}

/// Whether the word that ends before unit `end` is its paragraph's last,
/// as Blink tells it (`ShouldHyphenate`): after it nothing but white
/// space, forced breaks, the edges of inline boxes and boxes out of the
/// flow - an inline block is a word after it.
fn lastWord(c: *const Content, units: []const Unit, end: u32) bool {
    const items = c.items.items();
    const text = c.text.items();
    for (units[end..]) |u| {
        switch (items[u.item].kind) {
            .text => if (mem.trim(u8, text[u.start..u.end], " \t\n").len > 0) return false,
            .atomic => return false,
            else => {},
        }
    }
    return true;
}

/// A place inside a word a line breaks at with a hyphen: in unit `unit`,
/// at `at` in the text, the unit `width` wide up to it; the hyphen it
/// ends with `hyphen` wide.
const Hyphenated = struct {
    unit: u32,
    at: u32,
    width: i32,
    hyphen: i32,
};

/// Where a line from unit `line_start`, `line_indent` in, that
/// overflows its room with unit `i`, breaks inside the word that
/// overflows it by its language's hyphenation (`pointsOf`), as Chrome
/// breaks it: at the word's last place where what is before it on the
/// line and its hyphen - the style's of the text it is in - fit, though
/// the word would fit whole on the next line. The word begins no
/// earlier than the line: the rest of one broken on the line before is
/// hyphenated as a word of its own. Where no place fits and the line has
/// nowhere else to break - no `candidate` - at its first, past the room,
/// unless its text lets a word break (`overflow-wrap`), which breaks it
/// then without a hyphen. Null where the word is not broken so.
fn hyphenationOf(c: *Content, units: []const Unit, line_start: u32, line_indent: i32, i: u32, available: i32, candidate: u32) Error!?Hyphenated {
    if (!c.auto_hyphens) return null;
    const items = c.items.items();
    const word = wordAround(units, line_start, i);
    var points: Points = .{};
    const on = OnLine{ .from = units[line_start].start, .last = lastWord(c, units, word[1]) };
    if (!pointsOf(c, units, word[0], word[1], on, &points)) return null;
    var p: usize = 0;
    var fitting: ?Hyphenated = null;
    var first: ?Hyphenated = null;
    var x = line_indent;
    var pen: Pen = .{};
    var k = line_start;
    find: while (k < word[1] and p < points.count) : (k += 1) {
        const u = units[k];
        while (p < points.count and points.unit[p] == k) : (p += 1) {
            const item = items[u.item];
            const spacing = spacingOf(c.l, item.style);
            const h = Hyphenated{
                .unit = k,
                .at = points.at[p],
                .width = c.widthOf(item, u.start, points.at[p], spacing),
                .hyphen = c.lengthOf(item, hyphenOf(item.style), spacing, false),
            };
            if (first == null) first = h;
            // Each place on is wider.
            if (x + h.width + h.hyphen > available) break :find;
            fitting = h;
        }
        x += pen.width(c, units, k, x);
    }
    if (fitting) |h| return h;
    if (candidate != none and candidate > line_start) return null;
    const h = first orelse return null;
    if (wordBreakingOf(items[units[h.unit].item].style) != .no) return null;
    return h;
}

/// A place inside a word a line may break at: the end of a cluster of
/// unit `unit`'s, at `at` in the text, the unit `width` wide up to it.
const WordBreak = struct {
    unit: u32,
    at: u32,
    width: i32,
};

/// Where a line from unit `line_start`, overflowing its room with
/// nowhere to break, breaks inside a word: after the last cluster that
/// fits of text that lets a word break - so that the place is the end of
/// a unit when all of it fits -, or after the first of them where none
/// fits. Null where no text on the line lets a word break.
fn wordBreakOf(c: *Content, units: []const Unit, line_start: u32, line_indent: i32, available: i32) Error!?WordBreak {
    const l = c.l;
    const text = c.text.items();
    const items = c.items.items();
    var last: ?WordBreak = null;
    var first: ?WordBreak = null;
    var x = line_indent;
    var pen: Pen = .{};
    var j = line_start;
    while (j < units.len) : (j += 1) {
        const u = units[j];
        const w = pen.width(c, units, j, x);
        const start_x = x;
        x +|= w;
        const item = items[u.item];
        if (item.kind != .text or u.tab != null or wordBreakingOf(item.style) == .no or c.combined(item)) continue;
        // Its clusters, up to the spaces at its end.
        var word_end = u.end;
        word_end = hangStart(text, item, u.start, word_end);
        if (word_end == u.start) continue;
        const spacing = spacingOf(l, item.style);
        if (first == null) {
            const at: u32 = @intCast(c.l.unicode_base.ClusterEnd(text.ptr, word_end, u.start));
            first = if (at == word_end)
                .{ .unit = j, .at = u.end, .width = w }
            else
                .{ .unit = j, .at = at, .width = c.widthOf(item, u.start, at, spacing) };
        }
        if (start_x + w - u.hang <= available) {
            last = .{ .unit = j, .at = u.end, .width = w };
            continue;
        }
        // The last of its clusters that fits, found by halves; nothing
        // after it fits.
        var ends: List(u32) = .{};
        defer ends.deinit(l.memory);
        var at: usize = u.start;
        while (at < word_end) {
            at = c.l.unicode_base.ClusterEnd(text.ptr, word_end, at);
            try ends.append(l.memory, @intCast(at));
        }
        var low: usize = 0;
        var high: usize = ends.len;
        var fitted: i32 = 0;
        while (low < high) {
            const middle = low + (high - low) / 2;
            const width = c.widthOf(item, u.start, ends.items()[middle], spacing);
            if (start_x + width <= available) {
                low = middle + 1;
                fitted = width;
            } else {
                high = middle;
            }
        }
        if (low > 0) last = .{ .unit = j, .at = ends.items()[low - 1], .width = fitted };
        break;
    }
    return last orelse first;
}

/// The unit a word breaks inside cut there (`b`): the part before ends
/// its line, the rest - with the spaces after the word - begins the
/// next.
fn splitUnit(c: *Content, units: *List(Unit), b: WordBreak) Error!void {
    try cutUnit(c, units, b.unit, b.at, b.width);
    c.split = true;
}

/// The unit a word breaks inside with a hyphen cut there (`h`, from
/// `hyphenationOf`): the part before ends its line with the hyphen. The
/// place is one where the lines may be broken again for
/// `text-wrap-style`.
fn splitHyphenated(c: *Content, units: *List(Unit), h: Hyphenated) Error!void {
    try cutUnit(c, units, h.unit, h.at, h.width);
    units.items()[h.unit].hyphen = h.hyphen;
}

/// Unit `unit` cut at `at` in the text, the part before `width` wide:
/// that part ends there, the rest - with the spaces after the word and
/// what the unit's end adds - begins inside the word, a line breaking
/// before it.
fn cutUnit(c: *Content, units: *List(Unit), unit: u32, at: u32, width: i32) Error!void {
    const l = c.l;
    const text = c.text.items();
    const u = units.items()[unit];
    const item = c.items.items()[u.item];
    var word_end = u.end;
    word_end = hangStart(text, item, at, word_end);
    var rest = u;
    rest.start = at;
    rest.break_before = true;
    rest.inside = true;
    // `text-autospace`'s space at its end counted once, in its hang
    // (since 1.73); the one at the cut hangs off the piece before.
    const spaced = if (word_end == u.end and u.end > at) c.autospaceEnding(u.end) else 0;
    rest.width = c.wordWidth(item, at, word_end, u.end, spacingOf(l, item.style)) + u.hang - spaced;
    rest.least = rest.width;
    var before = u;
    before.end = at;
    before.width = width;
    before.least = width;
    before.hang = c.autospaceEnding(at);
    before.hyphen = 0;
    units.items()[unit] = before;
    try units.insert(l.memory, unit + 1, rest);
    // The unit the first line ends before is one on.
    if (c.first_end != none and unit < c.first_end) c.first_end += 1;
}

/// `text-wrap-style`'s `balance` and `pretty`: the greedy lines of
/// `spans` broken again where they score better (`wrap.zig`), as Blink
/// breaks them. A paragraph runs to a forced break. For `pretty` its
/// last four lines, where the last is one word shorter than a third of
/// its room, or the two before it end with hyphens. For `balance` the
/// block's first paragraph, of two to six lines; where too few places
/// to break at give no score and the block has no forced break, its
/// lines are broken in the narrowest room, to a pixel, that keeps them
/// as many (`bisect`). In a block a clamp cuts (`line-clamp`), `balance`
/// balances the lines it keeps among themselves, and `pretty` keeps them
/// greedy.
fn wrapStyled(c: *Content, units: *List(Unit), spans: *List(Span), width: i32, indent: Indent) Error!void {
    const style = c.block.style;
    const how = style.text.text_wrap_style;
    if (how != .balance and how != .pretty) return;
    if (!wraps(style) or c.split) return;
    // A block whose lines are clamped, where the clamp cuts them: its
    // `pretty` lines kept greedy; for `balance` the lines the clamp
    // keeps balanced among themselves, as Blink balances them - what
    // the greedy lines hold, the ellipsis after it not counted. Where
    // they all fit in it, nothing is cut, and they are broken as any
    // are.
    var shown = spans.len;
    if (flow.clampOf(style)) |most_lines| {
        if (spans.len > most_lines) {
            if (how == .pretty) return;
            shown = most_lines;
        }
    }
    var first: usize = 0;
    var line: usize = 0;
    while (line < shown) : (line += 1) {
        const all = spans.items();
        const ends = line + 1 == shown or endsForced(c, units.items(), all[line].end);
        if (!ends) continue;
        const count = line + 1 - first;
        if (how == .pretty) {
            const from = line + 1 - @min(count, wrap.most_optimal);
            if (shouldPretty(c, units.items(), all[from .. line + 1], width)) _ = try rebreak(c, units.items(), all[from .. line + 1], width, .pretty);
        } else {
            if (count >= 2 and count <= wrap.most_balanced and !try rebreak(c, units.items(), all[first .. line + 1], width, .balance)) {
                if (shown == spans.len and !hasForced(units.items())) try bisect(c, units, spans, width, indent, count);
            }
            return;
        }
        first = line + 1;
    }
}

/// Whether `pretty` scores the last lines of a paragraph: the last is
/// a single word shorter than a third of its room, or the two before it
/// end with hyphens (Blink's `ShouldOptimize`).
fn shouldPretty(c: *const Content, units: []const Unit, lines: []const Span, width: i32) bool {
    if (lines.len < 2) return false;
    const last = lines[lines.len - 1];
    var x: i32 = last.indent;
    var pen: Pen = .{};
    var hang: i32 = 0;
    var inside = false;
    for (units[last.first..last.end], last.first..) |u, i| {
        if (i > last.first and u.break_before) inside = true;
        const w = pen.width(c, units, @intCast(i), x);
        x += w;
        hang = hangAfter(u, w, hang);
    }
    const used = x - last.indent - hang;
    if (!inside and used * 3 < width - last.indent) return true;
    if (lines.len >= 3) {
        const a = lines[lines.len - 2];
        const b = lines[lines.len - 3];
        if (units[a.end - 1].hyphen > 0 and units[b.end - 1].hyphen > 0) return true;
    }
    return false;
}

fn hasForced(units: []const Unit) bool {
    for (units) |u| {
        if (u.forced) return true;
    }
    return false;
}

fn px(value: i32) f32 {
    return @as(f32, @floatFromInt(value)) / @as(f32, @floatFromInt(seam.unit));
}

/// The lines `lines` of one paragraph broken again where `wrap` scores
/// them best, in place; false where it found nothing better. The places
/// are where its lines could break, along it as if it were one line; a
/// tab's width is where it stands, which that cannot know, so a
/// paragraph with tabs keeps its lines.
fn rebreak(c: *Content, units: []const Unit, lines: []Span, width: i32, mode: wrap.Mode) Error!bool {
    const m = c.l.memory;
    const from = lines[0].first;
    const to = lines[lines.len - 1].end;
    for (units[from..to]) |u| {
        if (u.tab != null) return false;
    }
    const most = to - from + 1;
    const candidates = m.alloc(wrap.Candidate, most) orelse return error.OutOfMemory;
    defer m.free(wrap.Candidate, candidates);
    const where = m.alloc(u32, most) orelse return error.OutOfMemory;
    defer m.free(u32, where);
    const rooms = m.alloc(f32, lines.len) orelse return error.OutOfMemory;
    defer m.free(f32, rooms);
    for (lines, rooms) |line, *room| room.* = px(width - line.indent);
    const style = c.block.style;
    const options = wrap.Options{
        .mode = mode,
        .justified = style.text.text_align == .justify,
        .font_size = style.font.size,
        .width = px(width),
        .rooms = rooms,
    };
    const hyphen_penalty = wrap.hyphenPenalty(options);
    candidates[0] = .{ .no_break = 0, .if_break = 0 };
    where[0] = from;
    var count: usize = 1;
    var x: i32 = 0;
    var hang: i32 = 0;
    for (units[from..to], from..) |u, i| {
        if (i > from and u.break_before) {
            const hyphen = units[i - 1].hyphen;
            candidates[count] = .{
                .no_break = px(x),
                .if_break = px(x - hang + hyphen),
                .penalty = if (hyphen > 0) hyphen_penalty else 0,
                .hyphenated = hyphen > 0,
            };
            where[count] = @intCast(i);
            count += 1;
        }
        x += u.width;
        hang = hangAfter(u, u.width, hang);
    }
    candidates[count] = .{ .no_break = px(x), .if_break = px(x - hang) };
    where[count] = to;
    count += 1;
    const ends = m.alloc(u32, lines.len) orelse return error.OutOfMemory;
    defer m.free(u32, ends);
    if (!try wrap.optimize(m, candidates[0..count], options, lines.len, ends)) return false;
    var start = from;
    for (lines, ends) |*line, end| {
        line.first = start;
        line.end = where[end];
        start = line.end;
    }
    return true;
}

/// Blink's other way to `balance`: the narrowest room, to a pixel, in
/// which the block's `count` lines stay as many, sought by halves from
/// four fifths of their mean width up; the lines broken there, laid out
/// in the whole room still.
fn bisect(c: *Content, units: *List(Unit), spans: *List(Span), width: i32, indent: Indent, count: usize) Error!void {
    const m = c.l.memory;
    var sum: i32 = 0;
    for (spans.items()) |line| {
        var x: i32 = line.indent;
        var pen: Pen = .{};
        var hang: i32 = 0;
        for (units.items()[line.first..line.end], line.first..) |u, i| {
            const w = pen.width(c, units.items(), @intCast(i), x);
            x += w;
            hang = hangAfter(u, w, hang);
        }
        sum += x - line.indent - hang;
    }
    var lower: i32 = @divTrunc(@divTrunc(sum, @as(i32, @intCast(count))) * 8 + 5, 10);
    var upper: i32 = width;
    var trial: List(Span) = .{};
    defer trial.deinit(m);
    var copy: List(Unit) = .{};
    defer copy.deinit(m);
    while (lower + seam.unit < upper) {
        const middle = @divTrunc(upper + lower, 2);
        copy.len = 0;
        try copy.appendSlice(m, units.items());
        trial.len = 0;
        const was = c.split;
        try breakLines(c, &copy, middle, indent, &trial);
        c.split = was;
        if (trial.len <= count) upper = middle else lower = middle;
    }
    if (upper >= width) return;
    spans.len = 0;
    try breakLines(c, units, upper, indent, spans);
}

/// `text-fit` (CSS Text 5's 9.1, since 1.73): the content of a block put
/// in again at a scale - each style its boxes' content is put in made
/// again with its font `scale` times as large (`Content.fitStyle`), all
/// else as it is: lengths computed (`em` too), a line height given as a
/// length, as Blink leaves them unscaled.
const Fitting = struct {
    scale: f32,
    styles: List(FitStyle) = .{},
};
const FitStyle = struct { from: *const css.Style, to: *const css.Style };

/// The content of a block put in again at a scale (`Fit.contentAt`):
/// whether it came to the same items as the block's own, which it is
/// laid out in place of where it did.
const Alt = struct {
    c: Content,
    fitting: Fitting,
    same: bool = false,
};

/// A piece of text on a line built at another scale (`Fit`): its
/// fragment, and the style and the face its item had there.
const FitMark = struct { fragment: u32, style: *const css.Style, face: ?*const Face };

/// How `text-fit` grows or shrinks a block's lines to fill its width, as
/// Chrome 159 does (Blink's `MeasurePerBlockScale` and `LineFitter`):
/// the lines broken at the fonts' own sizes, then each line's text
/// scaled - its inline boxes' margins, borders and padding, its inline
/// blocks, its fixed letter and word spacing as they are - so that the
/// line is as wide as the block: `consistent` all lines by the least
/// scale any line takes (one within 2 pixels of the width taking none),
/// `per-line-all` each line by its own, `per-line` each but the last; a
/// `grow` only up, a `shrink` only down, a percentage the most it may
/// go. Chrome draws a line's text scaled as it paints it; here its
/// content is put in again with its fonts at the scale (`Fitting`) and
/// the line built in that - its height from the scaled fonts, a line
/// height of a length not scaled - and the items of each line given the
/// styles and faces they were built in (`apply`). Not in a block with a
/// float, an initial letter or ruby in it, as Blink has it.
const Fit = struct {
    /// Each line's scale; none where no line is fitted.
    scales: List(f32) = .{},
    /// The content put in at the last scale asked for.
    alt: ?*Alt = null,
    marks: List(FitMark) = .{},
    /// The content the line being built is built in (`begin`), swapped
    /// into the block's.
    current: ?*Content = null,

    /// Line `index` built in the content put in at its scale, in place
    /// of the block's own (`swapMeasures`), till `end`. Out of `layout`,
    /// whose frame stays small.
    fn begin(fit: *Fit, c: *Content, styled_first: bool, index: usize) Error!void {
        const l = c.l;
        fit.current = null;
        const scale = fit.scaleOf(index);
        if (scale == 1) return;
        const alt = try fit.contentAt(l, c, styled_first, scale) orelse return;
        swapMeasures(c, alt);
        fit.current = alt;
    }

    /// The line `begin` began, its fragments `frags` from `first`:
    /// marked, and the block's content swapped back.
    fn end(fit: *Fit, c: *Content, frags: []const box_mod.Fragment, first: u32) Error!void {
        const l = c.l;
        const alt = fit.current orelse return;
        fit.current = null;
        defer swapMeasures(c, alt);
        try fit.mark(l, c, frags, first);
    }

    /// The scales of the lines of `c` (`measure`), kept off `layout`'s
    /// stack; null where none is fitted.
    noinline fn make(c: *Content, units: []const Unit, spans: []const Span, width: i32, styled_first: bool) Error!?*Fit {
        const l = c.l;
        const fit = l.memory.create(Fit) orelse return error.OutOfMemory;
        fit.* = .{};
        errdefer destroy(l, fit);
        try fit.measure(c, units, spans, width);
        if (fit.scales.len == 0) {
            destroy(l, fit);
            return null;
        }
        try fit.begin(c, styled_first, 0);
        return fit;
    }

    /// The line built ended (`end`), its fragments from `first`, and
    /// line `index` begun (`begin`) - after the last, the text of the
    /// lines put in `out` in the styles and faces they were built in
    /// (`apply`), the faces `text-spacing-trim` gave first as `layout`
    /// gives them for a block not fitted: one call a line, `layout`'s
    /// frame kept small.
    noinline fn next(fit: *Fit, c: *Content, first: u32, styled_first: bool, index: usize, out: *box_mod.Lines, lines: []const box_mod.Line, fragments: []box_mod.Fragment) Error!void {
        try fit.end(c, fragments[first..], first);
        if (index < fit.scales.len) return fit.begin(c, styled_first, index);
        for (c.trims.items()) |t| out.items[t.item].face = c.items.items()[t.item].face;
        try fit.apply(c, out, lines, fragments);
    }

    noinline fn destroy(l: *Layout, fit: *Fit) void {
        fit.deinit(l);
        l.memory.destroy(Fit, fit);
    }

    noinline fn deinit(fit: *Fit, l: *Layout) void {
        fit.drop(l);
        fit.scales.deinit(l.memory);
        fit.marks.deinit(l.memory);
    }

    noinline fn drop(fit: *Fit, l: *Layout) void {
        const a = fit.alt orelse return;
        a.c.deinit();
        a.fitting.styles.deinit(l.memory);
        l.memory.destroy(Alt, a);
        fit.alt = null;
    }

    fn scaleOf(fit: *const Fit, line: usize) f32 {
        return if (line < fit.scales.len) fit.scales.items()[line] else 1;
    }

    /// Whether `text-fit` fits the lines of the content `c`.
    fn applies(l: *const Layout, c: *const Content) bool {
        if (!l.text_fit or c.block.style.text.text_fit.kind == .none) return false;
        return !c.sizing and !c.has_floats and c.letter == none and !c.ruby;
    }

    /// The scale of each line of `spans`, from the lines built at the
    /// fonts' own sizes (`buildLine`, its fragments let go).
    fn measure(fit: *Fit, c: *Content, units: []const Unit, spans: []const Span, width: i32) Error!void {
        const l = c.l;
        const m = l.memory;
        // Each line's width, how much of it is text that scales, and
        // whether it ends its paragraph - the block's last line, or one
        // a forced break ends (Blink's `LineInfo::IsLastLine`).
        var measured: List([3]i32) = .{};
        defer measured.deinit(m);
        {
            var scratch: List(box_mod.Fragment) = .{};
            defer scratch.deinit(m);
            var open: List(u32) = .{};
            defer open.deinit(m);
            const after = c.after.len;
            defer c.after.len = after;
            var soft = false;
            for (spans, 0..) |span, index| {
                const last_line = index + 1 == spans.len;
                const forced = endsForced(c, units, span.end);
                const on = units[span.first..span.end];
                c.trimLine(on, width, span.indent, soft);
                soft = !forced;
                scratch.len = 0;
                const used = try buildLine(l, c, on, &scratch, &open, span.indent, width, !last_line and !forced);
                try measured.append(m, .{ used, flexibleOf(l, c, scratch.items()), @intFromBool(last_line or forced) });
            }
        }
        const tf = c.block.style.text.text_fit;
        const grow = tf.kind == .grow;
        const limit: ?f32 = if (tf.limit > 0) tf.limit / 100 else null;
        // Blink's epsilon: two device pixels.
        const epsilon = 2 * seam.unit;
        if (tf.method == .consistent) {
            var least = std.math.inf(f32);
            for (measured.items()) |u| {
                const remaining = width - u[0];
                if (remaining > -epsilon and remaining < epsilon) continue;
                if (u[1] <= 0 or remaining + u[1] <= 0) continue;
                least = @min(least, @as(f32, @floatFromInt(remaining + u[1])) / @as(f32, @floatFromInt(u[1])));
            }
            if (!std.math.isFinite(least)) return;
            const s = restrictFit(least, grow, limit);
            if (s == 1 or (s < 1 and grow) or (s > 1 and !grow)) return;
            for (measured.items()) |_| try fit.scales.append(m, s);
            return;
        }
        var any = false;
        for (measured.items()) |u| {
            const diff = width - u[0];
            var s: f32 = 1;
            const near = diff > -epsilon and diff < epsilon;
            const wrong_way = (diff > 0 and !grow) or (diff < 0 and grow);
            // `per-line` keeps a paragraph's last line as it is - before
            // a forced break too, as Blink's `LineFitter::MeasureScale`.
            const last_kept = tf.method == .per_line and u[2] != 0;
            if (!near and !wrong_way and !last_kept and u[1] > 0) {
                s = restrictFit(@as(f32, @floatFromInt(width - (u[0] - u[1]))) / @as(f32, @floatFromInt(u[1])), grow, limit);
            }
            if (!(s > 0) or !std.math.isFinite(s)) s = 1;
            if (s != 1) any = true;
            try fit.scales.append(m, s);
        }
        if (!any) fit.scales.len = 0;
    }

    /// The content of `c`'s block put in again at `scale`, kept for the
    /// lines after; null where it did not come to the same items.
    noinline fn contentAt(fit: *Fit, l: *Layout, c: *const Content, styled_first: bool, scale: f32) Error!?*Content {
        if (fit.alt) |a| {
            if (a.fitting.scale == scale) return if (a.same) &a.c else null;
            fit.drop(l);
        }
        const a = l.memory.create(Alt) orelse return error.OutOfMemory;
        a.* = .{ .c = .{ .l = l, .block = c.block, .inner = c.inner, .first = styled_first, .switch_item = c.switch_item, .switch_at = c.switch_at }, .fitting = .{ .scale = scale } };
        a.c.fitting = &a.fitting;
        fit.alt = a;
        try a.c.begin();
        a.same = sameItems(c, &a.c);
        return if (a.same) &a.c else null;
    }

    /// Notes the styles and faces of the text of a line built in the
    /// content put in at its scale.
    noinline fn mark(fit: *Fit, l: *Layout, c: *const Content, frags: []const box_mod.Fragment, first: u32) Error!void {
        const items = c.items.items();
        for (frags, 0..) |f, k| {
            if (f.kind != .text) continue;
            const item = items[f.item];
            try fit.marks.append(l.memory, .{ .fragment = first + @as(u32, @intCast(k)), .style = item.style, .face = item.face });
        }
    }

    /// The items of the lines given the styles and faces their text was
    /// built in (`marks`): a text item whose pieces are on lines of other
    /// scales cut where each such line begins, each part an item of its
    /// own - its source and white space walked to where it begins
    /// (`Walk`) -, in the order of the content; the fragments pointed at
    /// the items as they are now.
    fn apply(fit: *Fit, c: *const Content, out: *box_mod.Lines, lines: []const box_mod.Line, fragments: []box_mod.Fragment) Error!void {
        if (fit.marks.len == 0) return;
        const l = c.l;
        const text_length = c.text.len;
        const anchors = c.anchors.items();
        const m = l.memory;
        const old = out.items;
        const mark_of = m.alloc(u32, fragments.len) orelse return error.OutOfMemory;
        defer m.free(u32, mark_of);
        @memset(mark_of, none);
        for (fit.marks.items(), 0..) |mk, k| mark_of[mk.fragment] = @intCast(k);
        const line_of = m.alloc(u32, fragments.len) orelse return error.OutOfMemory;
        defer m.free(u32, line_of);
        @memset(line_of, 0);
        for (lines, 0..) |ln, k| @memset(line_of[ln.first..][0..ln.count], @intCast(k));
        // Each item's text fragments in the order of the lines.
        const from = m.alloc(u32, old.len + 1) orelse return error.OutOfMemory;
        defer m.free(u32, from);
        @memset(from, 0);
        for (fragments) |f| {
            if (f.kind == .text) from[f.item + 1] += 1;
        }
        for (1..from.len) |k| from[k] += from[k - 1];
        const order = m.alloc(u32, from[old.len]) orelse return error.OutOfMemory;
        defer m.free(u32, order);
        {
            const fill = m.alloc(u32, old.len) orelse return error.OutOfMemory;
            defer m.free(u32, fill);
            @memcpy(fill, from[0..old.len]);
            for (fragments, 0..) |f, k| {
                if (f.kind != .text) continue;
                order[fill[f.item]] = @intCast(k);
                fill[f.item] += 1;
            }
        }
        const moved = m.alloc(u32, old.len) orelse return error.OutOfMemory;
        defer m.free(u32, moved);
        var made: List(Item) = .{};
        defer made.deinit(m);
        const Piece = struct { line: u32, start: u32, mark: u32 };
        var pieces: List(Piece) = .{};
        defer pieces.deinit(m);
        const marks = fit.marks.items();
        for (old, 0..) |item, index| {
            moved[index] = @intCast(made.len);
            const own = order[from[index]..from[index + 1]];
            if (item.kind != .text or own.len == 0) {
                try made.append(m, item);
                continue;
            }
            pieces.len = 0;
            for (own) |k| {
                const f = fragments[k];
                const start: u32 = if (f.start >= text_length) std.math.maxInt(u32) else f.start;
                if (pieces.len > 0) {
                    const last = &pieces.items()[pieces.len - 1];
                    if (last.line == line_of[k] or sameMark(marks, last.mark, mark_of[k])) {
                        if (last.line == line_of[k]) last.start = @min(last.start, start);
                        continue;
                    }
                }
                try pieces.append(m, .{ .line = line_of[k], .start = start, .mark = mark_of[k] });
            }
            // A part begins where its first line's text does, after the
            // part before it.
            var kept: usize = 1;
            for (pieces.items()[1..]) |p| {
                const floor = if (kept == 1) item.start else pieces.items()[kept - 1].start;
                if (p.start == std.math.maxInt(u32) or p.start <= floor or p.start >= item.end) continue;
                pieces.items()[kept] = p;
                kept += 1;
            }
            pieces.len = kept;
            var walk = Walk.of(anchors, &item);
            for (pieces.items(), 0..) |p, k| {
                var part = item;
                if (k > 0) {
                    part.start = p.start;
                    while (walk.out < p.start) _ = walk.next() orelse break;
                    part.source = @intCast(walk.i);
                    part.after_space = walk.after;
                }
                if (k + 1 < pieces.len) part.end = pieces.items()[k + 1].start;
                if (p.mark != none) {
                    part.style = marks[p.mark].style;
                    part.face = marks[p.mark].face;
                }
                try made.append(m, part);
            }
            // Its fragments of the part of their line.
            for (own) |k| {
                var p: usize = 0;
                while (p + 1 < pieces.len and pieces.items()[p + 1].line <= line_of[k]) p += 1;
                fragments[k].item = moved[index] + @as(u32, @intCast(p));
            }
        }
        for (fragments) |*f| {
            if (f.kind != .text) f.item = moved[f.item];
        }
        const items = l.pool.alloc(Item, made.len) orelse return error.OutOfMemory;
        @memcpy(items, made.items());
        out.items = items;
    }

    fn sameMark(marks: []const FitMark, a: u32, b: u32) bool {
        if (a == b) return true;
        if (a == none or b == none) return false;
        return marks[a].style == marks[b].style and marks[a].face == marks[b].face;
    }
};

/// A scale kept within `text-fit`'s limit, a factor (Blink's
/// `RestrictScale`): a growth no more than it, a shrink no less.
fn restrictFit(scale: f32, grow: bool, limit: ?f32) f32 {
    const most = limit orelse return scale;
    return if (grow) @min(scale, @max(most, 1)) else @max(scale, @min(most, 1));
}

/// Whether the content put in again at a scale came to the same items
/// as the block's own.
fn sameItems(a: *const Content, b: *const Content) bool {
    if (!mem.eql(u8, a.text.items(), b.text.items()) or a.items.len != b.items.len) return false;
    if (a.vertical.len != b.vertical.len or a.later.len != b.later.len or a.trims.len != b.trims.len or a.autospaces.len != b.autospaces.len) return false;
    for (a.items.items(), b.items.items()) |x, y| {
        if (x.kind != y.kind or x.box != y.box or x.start != y.start or x.end != y.end) return false;
    }
    return true;
}

/// What of a line's text `text-fit` scales (Blink's flexible size): its
/// text's widths, the fixed letter and word spacing in them left out -
/// but not what hangs, its tabs and its hyphen.
fn flexibleOf(l: *Layout, c: *const Content, frags: []const box_mod.Fragment) i32 {
    const items = c.items.items();
    var sum: i32 = 0;
    for (frags) |f| {
        if (f.kind != .text or f.hangs or f.tab or f.hyphen) continue;
        const item = items[f.item];
        const t = item.style.text;
        const letter: i32 = if (!t.letter_spacing.normal and t.letter_spacing.value.kind == .length) seam.fromPx(t.letter_spacing.value.px) else 0;
        const word: i32 = if (t.word_spacing.kind == .length) seam.fromPx(t.word_spacing.px) else 0;
        if (letter == 0 and word == 0) {
            sum +|= f.width;
            continue;
        }
        var spacing = spacingOf(l, item.style);
        spacing.letter -= letter;
        spacing.word -= word;
        sum +|= c.widthWith(item, f.start, f.end, spacing, .{ .before = f.around_before, .after = f.around_after });
    }
    return sum;
}

/// The measures of a block's content and those of its content put in at
/// a scale changed over, the one laid out in the other's place
/// (`Fit`): its items, how they sit, its root inline box, the brackets
/// of `text-spacing-trim`, the spaces of `text-autospace`, its scale.
noinline fn swapMeasures(a: *Content, b: *Content) void {
    mem.swap(List(Item), &a.items, &b.items);
    mem.swap(List(Vertical), &a.vertical, &b.vertical);
    mem.swap(Vertical, &a.root, &b.root);
    mem.swap(Vertical, &a.root_first, &b.root_first);
    mem.swap(List(Later), &a.later, &b.later);
    mem.swap(*const Face, &a.block_face, &b.block_face);
    mem.swap(List(Content.Trimmed), &a.trims, &b.trims);
    mem.swap(List(AutoSpace), &a.autospaces, &b.autospaces);
    mem.swap(?*Fitting, &a.fitting, &b.fitting);
}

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
        const next = units.items()[spans.items()[1].first];
        // Broken inside a word with a hyphen (`hyphenationOf`).
        const hyphenated = next.inside and units.items()[spans.items()[1].first - 1].hyphen > 0;
        c.deinit();
        c = .{ .l = l, .block = block, .inner = inner, .first = true, .switch_item = next.item, .switch_at = next.start };
        l.bfc.reset(floats_mark);
        try c.begin();
        units.len = 0;
        try unitsOf(&c, &units);
        for (units.items(), 0..) |u, k| {
            if (u.item >= c.switched_item) {
                c.first_end = @intCast(k);
                break;
            }
        }
        // It ends with its hyphen again, in its own style there.
        if (hyphenated and c.first_end != none) endFirstHyphenated(&c, units.items());
        spans.len = 0;
        try breakLines(&c, &units, width, indent, &spans);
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
    // The text, the hyphens the lines show after it.
    const length = c.text.len + c.after.len;
    try c.text.appendSlice(l.memory, c.after.items());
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
                        try position.waitInBlock(l, b, block, x0, y0 + ln.top, width, inner.rtl);
                    } else {
                        // One that was block-level stands where the next
                        // line would begin, past no float: below this
                        // one where something in the flow comes before
                        // it on it (Blink's `PlaceOutOfFlowObjects`).
                        // Down in a room as high as the line from there,
                        // as Chrome puts it.
                        const sx = if (inner.rtl) x0 + width else x0;
                        const below = flowBefore(frags, out.items, index);
                        try position.waitOnLine(l, b, block, sx, y0 + ln.top + if (below) ln.height else 0, inner.rtl, true, ln.height);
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
fn hasEdge(b: *const Box, side: usize) bool {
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
            // A float inside keeps its own place.
            if (f.kind == .out) continue;
            f.x += d[0];
            f.y += d[1];
        }
    }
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
            return .{ .end = b.unit + 1 };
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

/// Whether a line broken after `ch` loses it: a space, a tab.
fn vanishes(ch: u8) bool {
    return ch == ' ' or ch == '\t';
}

/// One line's fragments, from x 0 (`indent` in), in the order of the
/// content: its text in one piece for each run of one level, its inline
/// boxes' parts, its inline blocks. `open_boxes` carries the inline
/// boxes a line ends inside to the next. A line of bidirectional text is
/// then put in the order it is drawn in (`reorder`). Answers how far the
/// line reaches.
fn buildLine(l: *Layout, c: *Content, units: []const Unit, fragments: *List(box_mod.Fragment), open_boxes: *List(u32), indent: i32, available: i32, hyphenate: bool) Error!i32 {
    const m = l.memory;
    const text = c.text.items();
    const items = c.items.items();
    const line_first: u32 = @intCast(fragments.len);
    var x: i32 = indent;
    // Where its tabs and ruby columns stand (`Pen`).
    var pen: Pen = .{};
    // The boxes open from the line before begin here, without their
    // start side.
    var starts: List(struct { item: u32, fragment: u32 }) = .{};
    defer starts.deinit(m);
    // Each box's part and the fragment after the last of its content.
    var ranges: List(Range) = .{};
    defer ranges.deinit(m);
    // The bidi controls the boxes begun and ended here put in the line.
    var controls: List(Control) = .{};
    defer controls.deinit(m);
    for (open_boxes.items()) |k| {
        try fragments.append(m, .{ .kind = .box, .item = k, .x = x, .has_start = false, .left_edge = false });
        try starts.append(m, .{ .item = k, .fragment = @intCast(fragments.len - 1) });
    }
    // How wide what hangs at its end is (`Fragment.hangs`), and whether
    // it is white space kept, hanging only as far as it overflows on a
    // paragraph's last line (`conditional`).
    var hung: i32 = 0;
    var conditional = false;
    // The last unit of text, whose trailing spaces go at the line's end.
    var last_text: usize = units.len;
    // The line's text, which its pieces are shaped within (`aroundIn`).
    var line_from: u32 = std.math.maxInt(u32);
    var line_to: u32 = 0;
    for (units, 0..) |u, i| {
        if (items[u.item].kind == .text) {
            last_text = i;
            line_from = @min(line_from, u.start);
            line_to = @max(line_to, u.end);
        }
        if (items[u.item].kind == .atomic) last_text = units.len;
    }
    var i: usize = 0;
    while (i < units.len) {
        const u = units[i];
        const item = items[u.item];
        switch (item.kind) {
            .open => {
                const b = item.box;
                try fragments.append(m, .{ .kind = .box, .item = u.item, .x = x +| b.margin[left] });
                try starts.append(m, .{ .item = u.item, .fragment = @intCast(fragments.len - 1) });
                if (c.bidi and controlsOf(b.style).enter.len > 0) try controls.append(m, .{ .before = @as(u32, @intCast(fragments.len)) - line_first, .level = c.itemLevel(u.item) });
                try open_boxes.append(m, u.item);
                const w = pen.width(c, units, @intCast(i), x);
                if (u.hang_of != none) c.setEdge(u, w);
                x +|= w;
                i += 1;
            },
            .close => {
                const b = item.box;
                const w = pen.width(c, units, @intCast(i), x);
                if (u.hang_of != none) c.setEdge(u, w);
                x +|= w;
                if (c.bidi and controlsOf(b.style).exit.len > 0) try controls.append(m, .{ .before = @as(u32, @intCast(fragments.len)) - line_first, .level = c.itemLevel(u.item) });
                // The part ends at its end side's border edge.
                var s = starts.len;
                const open_index = openOf(c, u.item);
                while (s > 0) {
                    s -= 1;
                    if (starts.items()[s].item == open_index) {
                        const fragment = starts.items()[s].fragment;
                        const f = &fragments.items()[fragment];
                        f.width = x -| b.margin[right] -| f.x;
                        try ranges.append(m, .{ .box = fragment - line_first, .end = @as(u32, @intCast(fragments.len)) - line_first });
                        _ = starts.orderedRemove(s);
                        break;
                    }
                }
                var o = open_boxes.len;
                while (o > 0) {
                    o -= 1;
                    if (open_boxes.items()[o] == open_index) {
                        _ = open_boxes.orderedRemove(o);
                        break;
                    }
                }
                i += 1;
            },
            .atomic => {
                const b = item.box;
                try fragments.append(m, .{ .kind = .atomic, .item = u.item, .x = x +| b.margin[left], .width = b.width, .height = b.height });
                x +|= pen.width(c, units, @intCast(i), x);
                i += 1;
            },
            .line_break => {
                _ = pen.width(c, units, @intCast(i), x);
                i += 1;
            },
            .out => {
                try fragments.append(m, .{ .kind = .out, .item = u.item, .x = x });
                _ = pen.width(c, units, @intCast(i), x);
                i += 1;
            },
            .text => {
                // The units of this run on the line, in one piece - but
                // for each tab, a piece as wide as its stop makes it.
                const level = c.levelAt(u.start);
                var j = i;
                while (j + 1 < units.len and units[j + 1].item == u.item and c.levelAt(units[j + 1].start) == level) j += 1;
                const start = u.start;
                var end = units[j].end;
                // White space kept that hangs: drawn past the line's end.
                var hang_end = end;
                if (j == last_text) {
                    // White space at the end of the line hangs: what
                    // collapses left out, its ideographic spaces drawn.
                    const kept = item.style.text.white_space_collapse == .preserve;
                    if (spacesHang(item.style) and !c.combined(item)) {
                        while (end > start and (text[end - 1] == ' ' or text[end - 1] == '\t')) end -= 1;
                        if (!kept) hang_end = end;
                        end = hangStart(text, item, start, end);
                    } else if (!kept) hang_end = end;
                    conditional = kept and !hyphenate;
                }
                const spacing = spacingOf(l, item.style);
                // The run's units, walked by the pen as its pieces come
                // to them: a tab measured where it stands.
                var walked = i;
                // A run of nothing but what hangs keeps a place in the
                // line, for a place found there.
                if (start == end and hang_end == end) try fragments.append(m, .{ .kind = .text, .item = u.item, .x = x, .start = start, .end = end, .level = level });
                var piece = start;
                while (piece < end) {
                    const tab_found: u32 = if (mem.indexOfScalarPos(u8, text[0..end], piece, '\t')) |t| @intCast(t) else end;
                    // A space of the script before it shaped in that
                    // script's run, apart from what follows of another,
                    // as Blink shapes it (`scriptCut`, 1.72): a piece
                    // ends after it, as at a tab.
                    // And where `text-autospace` puts a space (since
                    // 1.73): the piece drawn with it after its end.
                    const script_cut = c.scriptCut(item, piece, tab_found);
                    const cut = c.autospaceCut(piece, script_cut orelse tab_found) orelse script_cut;
                    const tab_at = cut orelse tab_found;
                    while (walked <= j and units[walked].start < tab_at) : (walked += 1) _ = pen.width(c, units, @intCast(walked), x);
                    // A space of `text-autospace` before the piece, after
                    // a run read from right to left (`autospaceAhead`):
                    // room of its own before it, with no glyph.
                    const lead = c.autospaceAhead(piece);
                    if (lead > 0 and tab_at > piece) {
                        try fragments.append(m, .{ .kind = .text, .item = u.item, .x = x, .width = lead, .start = piece, .end = piece, .tab = true, .level = level });
                        x +|= lead;
                    }
                    if (cut != null) {
                        const around = c.aroundIn(piece, tab_at, line_from, line_to);
                        const w = c.widthWith(item, piece, tab_at, spacing, around) -| (if (tab_at > piece) lead else 0);
                        const joins = c.joinsAt(piece, tab_at);
                        try fragments.append(m, .{ .kind = .text, .item = u.item, .x = x, .width = w, .start = piece, .end = tab_at, .level = level, .join_before = joins.before, .join_after = joins.after, .around_before = around.before, .around_after = around.after });
                        x +|= w;
                        piece = tab_at;
                        continue;
                    }
                    if (tab_at > piece) {
                        const around = c.aroundIn(piece, tab_at, line_from, line_to);
                        // None of `text-autospace` at the line's end.
                        const unspaced = if (j == last_text and tab_at == end) c.autospaceEnding(end) else 0;
                        const w = c.widthWith(item, piece, tab_at, spacing, around) -| unspaced -| lead;
                        const joins = c.joinsAt(piece, tab_at);
                        try fragments.append(m, .{ .kind = .text, .item = u.item, .x = x, .width = w, .start = piece, .end = tab_at, .level = level, .join_before = joins.before, .join_after = joins.after, .around_before = around.before, .around_after = around.after });
                        x +|= w;
                    }
                    if (tab_at == end) break;
                    while (walked <= j and units[walked].start < tab_at) : (walked += 1) _ = pen.width(c, units, @intCast(walked), x);
                    const w = c.tabAt(&pen, units, &walked, j, tab_at, x);
                    try fragments.append(m, .{ .kind = .text, .item = u.item, .x = x, .width = w, .start = tab_at, .end = tab_at + 1, .tab = true, .level = c.levelAt(tab_at) });
                    x +|= w;
                    piece = tab_at + 1;
                }
                // What hangs after it, its spaces and tabs as they are.
                piece = end;
                while (piece < hang_end) {
                    const tab_at: u32 = if (mem.indexOfScalarPos(u8, text[0..hang_end], piece, '\t')) |t| @intCast(t) else hang_end;
                    while (walked <= j and units[walked].start < tab_at) : (walked += 1) _ = pen.width(c, units, @intCast(walked), x);
                    if (tab_at > piece) {
                        const w = c.widthOf(item, piece, tab_at, spacing);
                        try fragments.append(m, .{ .kind = .text, .item = u.item, .x = x, .width = w, .start = piece, .end = tab_at, .level = level, .hangs = true });
                        x +|= w;
                        hung += w;
                    }
                    if (tab_at == hang_end) break;
                    while (walked <= j and units[walked].start < tab_at) : (walked += 1) _ = pen.width(c, units, @intCast(walked), x);
                    const w = c.tabAt(&pen, units, &walked, j, tab_at, x);
                    try fragments.append(m, .{ .kind = .text, .item = u.item, .x = x, .width = w, .start = tab_at, .end = tab_at + 1, .tab = true, .level = c.levelAt(tab_at), .hangs = true });
                    x +|= w;
                    hung += w;
                    piece = tab_at + 1;
                }
                // The line broken at a soft hyphen: its hyphen, in the
                // text's font, after the block's text.
                if (hyphenate and j == last_text and units[j].hyphen > 0) {
                    const hyphen = hyphenOf(item.style);
                    const at: u32 = @intCast(c.text.len + c.after.len);
                    try c.after.appendSlice(m, hyphen);
                    try fragments.append(m, .{ .kind = .text, .item = u.item, .x = x, .width = units[j].hyphen, .start = at, .end = at + @as(u32, @intCast(hyphen.len)), .hyphen = true, .level = level });
                    x +|= units[j].hyphen;
                }
                while (walked <= j) : (walked += 1) _ = pen.width(c, units, @intCast(walked), x);
                i = j + 1;
            },
        }
    }
    // The boxes the line ends inside end here, without their end side.
    for (starts.items()) |s| {
        const f = &fragments.items()[s.fragment];
        f.width = x -| f.x;
        f.has_end = false;
        f.right_edge = false;
        try ranges.append(m, .{ .box = s.fragment - line_first, .end = @as(u32, @intCast(fragments.len)) - line_first });
    }
    const at = if (units.len > 0) units[0].item else 0;
    const para = c.paragraphLevel(at);
    const used = if (c.bidi) try reorder(l, c, fragments, line_first, ranges.items(), controls.items(), indent, para) else x;
    // Ruby: each column's base and annotations spread across it.
    if (c.ruby) try ruby.spread(l, text, items, c.least.items(), fragments, line_first);
    // White space kept at the end of a paragraph's last line, or of one a
    // forced break ends, hangs only as far as it overflows (Blink's
    // conditional hang, since 1.67).
    if (conditional and hung > 0) hung = @max(0, @min(hung, used - available));
    // What hangs at its end past it: at its left where it reads from
    // right to left, where it is put in order (L1).
    if (hung > 0 and c.bidi and para & 1 != 0) {
        for (fragments.items()[line_first..]) |*f| f.x -= hung;
    }
    return used - hung;
}

/// An inline box's part on a line being built: its fragment, and the
/// one after the last of what is in it in the order of the content -
/// from the line's first.
const Range = struct { box: u32, end: u32 };

/// A bidi control a box's start or end puts in a line (`controlsOf`):
/// before the line's fragment `before` in the order of the content, at
/// its own level - as Blink puts one in a line, a placeholder of its
/// level, so an isolate's start and end keep what is in it apart from
/// what is around it when the line is put in order.
const Control = struct { before: u32, level: u8 };

/// A part of an inline box on a line put in the order it is drawn in:
/// the stretch of the line it takes (`from` to before `to`, in that
/// order), whether it has the box's left side and its right, and where
/// it reaches from and to, its margins with it.
const Part = struct { range: u32, from: u32, to: u32, left_edge: bool = false, right_edge: bool = false, x: i32 = 0, x_end: i32 = 0 };

/// A box's part takes the level of what follows it (`reorder`).
const opaque_level: u8 = 0xFF;

/// A line of bidirectional text put in the order it is drawn in, from
/// the fragments of `fragments` from `first` built in the order of the
/// content, as Blink's `BidiReorder` puts a line's items (UAX #9's L1
/// and L2): each at its level - an inline box's part, which takes none,
/// at that of what follows it, or the paragraph's `para` at the line's
/// end -, with the bidi controls its boxes put in it (`controls`) at
/// theirs, the white space that ends the line at the paragraph's, then
/// from the highest level down to the lowest odd one each stretch at
/// that level or above reversed. They are placed from the left in that
/// order, the indent at the paragraph's start side. An inline box takes
/// a part for each stretch of the line that holds what is in it
/// together (Blink's `UpdateAfterReorder`): its left side's margin,
/// border and padding on the leftmost, where it has them on this line,
/// and its right side's on the rightmost (CSS 2's 8.6). The fragments
/// stay in the order of the content, each where it is drawn now; the
/// parts of a box past its first are put after them. Answers how far
/// the line reaches.
fn reorder(l: *Layout, c: *Content, fragments: *List(box_mod.Fragment), first: u32, ranges: []const Range, controls: []const Control, indent: i32, para: u8) Error!i32 {
    const m = l.memory;
    const items = c.items.items();
    const text = c.text.items();
    const n = fragments.len - first;
    const rtl_line = para & 1 != 0;
    if (n == 0) return indent;
    // The fragments and the controls in the order of the content - a
    // control as `n` and up -, put in the order they are drawn in; then
    // the fragments alone in that order.
    const total = n + controls.len;
    const room = m.alloc(u32, total + n) orelse return error.OutOfMemory;
    defer m.free(u32, room);
    const seq = room[0..total];
    const order = room[total..][0..n];
    const levels = m.alloc(u8, total) orelse return error.OutOfMemory;
    defer m.free(u8, levels);
    {
        var s: usize = 0;
        var j: usize = 0;
        for (0..n) |k| {
            while (j < controls.len and controls[j].before <= k) : (j += 1) {
                seq[s] = @intCast(n + j);
                s += 1;
            }
            seq[s] = @intCast(k);
            s += 1;
        }
        while (j < controls.len) : (j += 1) {
            seq[s] = @intCast(n + j);
            s += 1;
        }
    }
    {
        const frags = fragments.items()[first..];
        for (frags, levels[0..n]) |f, *level| {
            level.* = switch (f.kind) {
                .text => f.level,
                // Ruby: an annotation, of no text, at its base's end's.
                .atomic => c.levelAt(if (items[f.item].start == items[f.item].end) items[f.item].start -| 1 else items[f.item].start),
                .out => c.itemLevel(f.item),
                .box => opaque_level,
            };
        }
        for (controls, levels[n..]) |control, *level| level.* = control.level;
        // L1: the white space that ends the line, at the paragraph's.
        var k = n;
        while (k > 0) {
            k -= 1;
            const f = frags[k];
            if (f.kind == .box or f.kind == .out) continue;
            if (f.kind != .text or f.hyphen or !onlySpaces(text[f.start..f.end])) break;
            levels[k] = para;
        }
        // A box's part at the level of what follows it.
        var next = para;
        var s = total;
        while (s > 0) {
            s -= 1;
            if (levels[seq[s]] == opaque_level) levels[seq[s]] = next else next = levels[seq[s]];
        }
    }
    // L2.
    var highest: u8 = 0;
    var least: u8 = opaque_level;
    for (levels) |level| {
        highest = @max(highest, level);
        least = @min(least, level);
    }
    var level = highest;
    while (level >= (least | 1)) : (level -= 1) {
        var k: usize = 0;
        while (k < total) {
            if (levels[seq[k]] < level) {
                k += 1;
                continue;
            }
            var e = k;
            while (e < total and levels[seq[e]] >= level) e += 1;
            mem.reverse(u32, seq[k..e]);
            k = e;
        }
    }
    {
        var o: usize = 0;
        for (seq) |e| {
            if (e >= n) continue;
            order[o] = e;
            o += 1;
        }
    }

    // The boxes' parts, in the order the boxes begin in the content:
    // one in another after it.
    var parts: List(Part) = .{};
    defer parts.deinit(m);
    var sorted: List(Range) = .{};
    defer sorted.deinit(m);
    try sorted.appendSlice(m, ranges);
    try memory_mod.sortStable(Range, m, sorted.items(), {}, struct {
        fn less(_: void, a: Range, b: Range) bool {
            return a.box < b.box;
        }
    }.less);
    for (sorted.items(), 0..) |r, ri| {
        const f = fragments.items()[first + r.box];
        const b = items[f.item].box;
        const rtl_box = b.style.text.direction == .rtl;
        // Its sides on this line: its start side where it begins here,
        // its end side where it ends.
        const left_side = if (rtl_box) f.has_end else f.has_start;
        const right_side = if (rtl_box) f.has_start else f.has_end;
        const from_part = parts.len;
        var p: u32 = 0;
        while (p < n) {
            const k = order[p];
            if (k < r.box or k >= r.end) {
                p += 1;
                continue;
            }
            var e = p;
            while (e < n and order[e] >= r.box and order[e] < r.end) e += 1;
            try parts.append(m, .{ .range = @intCast(ri), .from = p, .to = e });
            p = e;
        }
        if (parts.len > from_part) {
            parts.items()[from_part].left_edge = left_side;
            parts.items()[parts.len - 1].right_edge = right_side;
        }
    }

    // Placed from the left.
    var x: i32 = if (rtl_line) 0 else indent;
    const ps = parts.items();
    for (order, 0..) |k, p| {
        // The parts that begin here, the outer first.
        for (ps) |*part| {
            if (part.from != p) continue;
            part.x = x;
            if (part.left_edge) x +|= sideOf(items[fragments.items()[first + sorted.items()[part.range].box].item].box, left);
        }
        const f = &fragments.items()[first + k];
        switch (f.kind) {
            .text => {
                f.x = x;
                x +|= f.width;
            },
            .atomic => {
                const b = items[f.item].box;
                f.x = x +| b.margin[left];
                // Its margin box, or no room for a ruby's annotation.
                x +|= items[f.item].width;
            },
            .out => f.x = x,
            .box => {},
        }
        // The parts that end here, the inner first.
        var q = ps.len;
        while (q > 0) {
            q -= 1;
            const part = &ps[q];
            if (part.to != p + 1) continue;
            if (part.right_edge) x +|= sideOf(items[fragments.items()[first + sorted.items()[part.range].box].item].box, right);
            part.x_end = x;
        }
    }
    // Each box's first part its fragment; the others put right after it,
    // from the left, so each is painted before what is in the box, and
    // its background's pictures go on from the part left of it.
    // The parts are in the order of their boxes, each box's from the
    // left.
    var placed: List(struct { index: u32, fragment: box_mod.Fragment }) = .{};
    defer placed.deinit(m);
    for (ps) |part| {
        const index = first + sorted.items()[part.range].box;
        var f = fragments.items()[index];
        const b = items[f.item].box;
        f.x = part.x +| (if (part.left_edge) b.margin[left] else 0);
        f.width = part.x_end -| (if (part.right_edge) b.margin[right] else 0) -| f.x;
        f.left_edge = part.left_edge;
        f.right_edge = part.right_edge;
        try placed.append(m, .{ .index = index, .fragment = f });
    }
    // From the last, so where each goes is not moved by those put in
    // after it.
    var e = placed.len;
    while (e > 0) {
        e -= 1;
        const one = placed.items()[e];
        if (e == 0 or placed.items()[e - 1].index != one.index) {
            fragments.items()[one.index] = one.fragment;
        } else {
            try fragments.insert(m, one.index + 1, one.fragment);
        }
    }
    return if (rtl_line) x + indent else x;
}

/// The room an inline box's margin, border and padding take on a side.
fn sideOf(b: *const Box, side: usize) i32 {
    return b.margin[side] + b.border[side] + b.padding[side];
}

/// Whether a text is all spaces and tabs, or nothing.
fn onlySpaces(bytes: []const u8) bool {
    for (bytes) |ch| {
        if (ch != ' ' and ch != '\t') return false;
    }
    return true;
}

/// The `open` item of a `close` one.
fn openOf(c: *const Content, close: u32) u32 {
    const items = c.items.items();
    const b = items[close].box;
    var k = close;
    while (k > 0) {
        k -= 1;
        if (items[k].kind == .open and items[k].box == b) return k;
    }
    return close;
}

/// A line put at its side by `text-align`; a justified one spread at
/// its opportunities (`justify`), or put at its start where it has none.
/// One too long for its room is put at its start. Its start is its
/// right where it reads from right to left (`rtl`): where its paragraph
/// does. The line's fragments are those of `fragments` from `first`,
/// as many more as justifying cut.
fn alignLine(l: *Layout, c: *Content, block: *Box, fragments: *List(box_mod.Fragment), first: u32, width: i32, used: i32, last: bool, rtl: bool) Error!void {
    const t = block.style.text;
    var how: css.TextAlign = t.text_align;
    if (last and t.text_align_last != .auto) {
        how = switch (t.text_align_last) {
            .start => .start,
            .end => .end,
            .left => .left,
            .right => .right,
            .center => .center,
            .justify => .justify,
            .match_parent => .match_parent,
            .auto => unreachable,
        };
    } else if (last and how == .justify) {
        how = .start;
    }
    const room = width -| used;
    if (how == .justify and room > 0 and try justify(l, c, fragments, first, room, rtl)) return;
    var shift: i32 = switch (how) {
        .left, .webkit_left => 0,
        .right, .webkit_right => room,
        .center, .webkit_center => @divTrunc(room, 2),
        .start, .match_parent, .justify => if (rtl) room else 0,
        .end => if (rtl) 0 else room,
    };
    if (room < 0) shift = if (rtl) room else 0;
    if (shift == 0) return;
    for (fragments.items()[first..]) |*f| f.x += shift;
}

/// What a fragment of a justified line is to `justify`: text whose
/// characters it walks, one character standing for it (an inline
/// block's, a text combined's, a tab), or nothing - with the
/// `text-justify` of its text (`justify.valueOf`).
const Justified = union(enum) {
    text: css.TextJustify,
    char: struct { char: u32, value: css.TextJustify = .auto },
    none,
};

/// What fragment `f` is to `justify`, `shorter` the item ranges of the
/// ruby columns on the line whose annotations are wider than their
/// bases: Blink counts such a column as an inline block, and an
/// annotation not at all. A space kept that hangs takes no part (since
/// 1.67). Each text - and inline block - is widened as its own
/// `text-justify` says, not the block's, as Blink widens each item of a
/// line (since 1.68).
fn justifiedOf(c: *const Content, f: box_mod.Fragment, shorter: []const [2]u32) Justified {
    const items = c.items.items();
    for (shorter) |r| {
        if (f.item > r[0] and f.item < r[1]) return if (f.kind == .text or f.kind == .atomic) .{ .char = .{ .char = justify_mod.object, .value = justify_mod.valueOf(items[f.item].style, c.l.text_justify) } } else .none;
    }
    return switch (f.kind) {
        .text => {
            if (f.hangs) return .none;
            const value = justify_mod.valueOf(items[f.item].style, c.l.text_justify);
            // A soft hyphen's hyphen is kept after the block's text, not
            // in it (`buildLine`): a character of no opportunity, as
            // Blink's hyphen is.
            if (f.hyphen) return .{ .char = .{ .char = 0x2010, .value = value } };
            if (f.tab) return .{ .char = .{ .char = '\t', .value = value } };
            if (c.combined(items[f.item])) return .{ .char = .{ .char = justify_mod.combined, .value = value } };
            return .{ .text = value };
        },
        .atomic => if (items[f.item].box.flags.ruby_annotation) .none else .{ .char = .{ .char = justify_mod.object, .value = justify_mod.valueOf(items[f.item].style, c.l.text_justify) } },
        else => .none,
    };
}

/// The typographic character units (clusters) of a text fragment as
/// `justify` walks them, each by its first character and whether that
/// is a letter of a cursive script (`justify.isCursive`): from its
/// start, or from its end where `backward` - as Blink's
/// `ShapeResultSpacing` meets them where it widens a line, a fragment
/// read from right to left from its end, as it is drawn; as Blink's
/// `CountOpportunities` counts them, any from the line's end where the
/// line reads from right to left (since 1.68; before, character by
/// character from each one's start).
const JustifyUnits = struct {
    unicode_base: *UnicodeBase,
    text: []const u8,
    start: u32,
    end: u32,
    at: u32,
    backward: bool,

    const Step = struct { from: u32, to: u32, char: u32, cursive: bool };

    fn init(c: *const Content, f: box_mod.Fragment, backward: bool) JustifyUnits {
        return .{
            .unicode_base = c.l.unicode_base,
            .text = c.text.items(),
            .start = f.start,
            .end = f.end,
            .at = if (backward) f.end else f.start,
            .backward = backward,
        };
    }

    fn next(u: *JustifyUnits) ?Step {
        var from: u32 = undefined;
        var to: u32 = undefined;
        if (u.backward) {
            if (u.at <= u.start) return null;
            to = u.at;
            from = @intCast(@max(u.start, @min(u.at - 1, u.unicode_base.ClusterStart(u.text.ptr, u.end, u.at - 1))));
            u.at = from;
        } else {
            if (u.at >= u.end) return null;
            from = u.at;
            to = @intCast(@min(u.end, @max(u.at + 1, u.unicode_base.ClusterEnd(u.text.ptr, u.end, u.at))));
            u.at = to;
        }
        var i: usize = from;
        const char = utf8.next(u.text[0..to], &i);
        const cursive = justify_mod.mayBeCursive(char) and justify_mod.isCursive(u.unicode_base.CharScript(char, unicode.UNICODE_SCRIPT));
        return .{ .from = from, .to = to, .char = char, .cursive = cursive };
    }
};

/// A place a justified line widens inside a text fragment, at a CJK
/// character's side: at `at` in the text, `width` wide; at the
/// fragment's start, `lead`, it moves its text along.
const Gap = struct { at: u32, width: i32 };

/// The room left on a line given out at its opportunities as Chrome
/// 159 gives it (`justify.zig`, Blink's `ApplyJustification`; since
/// 1.67, before at its spaces only), each text by its own
/// `text-justify` (since 1.68): for `auto` after its spaces and tabs,
/// before and after its CJK ideographs and symbols; for `inter-word`
/// after its spaces; for `inter-character` before and after each
/// character but a cursive script's; none after the line's last
/// character - each the same share, the last what is left. A text's
/// spaces widen by the word spacing graphics adds
/// (`Fragment.word_spacing`) where each takes one share; a text that
/// widens elsewhere is cut into pieces there, each as wide as its text
/// and what widens after it - what widens before a character the piece
/// before it, or moving the text where it begins it -, a text read from
/// right to left from its end, as it is drawn (`cutRtl`); a tab is
/// wider.
/// What a fragment grew moves those right of it and widens the parts of
/// the inline boxes round it, on a line put in the order it is drawn in
/// too. A text combined (since 1.34) is a CJK character, an inline
/// block - and a ruby column whose annotation is wider than its base -
/// nothing that widens. The opportunities are counted in the order of
/// the line's text, from its end where it reads from right to left
/// (`rtl`), and given out in the order of its texts, each in the order
/// it is drawn in, as Blink counts and gives them (since 1.68): an
/// inline block of `inter-character` may move along by one before it.
/// False where the line has nothing to widen.
fn justify(l: *Layout, c: *Content, fragments: *List(box_mod.Fragment), first: u32, room: i32, rtl: bool) Error!bool {
    const m = l.memory;
    const items = c.items.items();
    const n = fragments.len - first;
    // The ruby columns whose annotations are wider than their bases.
    var shorter: List([2]u32) = .{};
    defer shorter.deinit(m);
    for (fragments.items()[first..]) |f| {
        if (f.kind != .box) continue;
        const b = items[f.item].box;
        if (!b.flags.ruby_column or (b.padding[left] == 0 and b.padding[right] == 0)) continue;
        var close = f.item + 1;
        while (close < items.len and !(items[close].kind == .close and items[close].box == b)) close += 1;
        try shorter.append(m, .{ f.item, close });
    }
    // How many opportunities, counted as Blink counts them
    // (`SetupJustificationOpportunity`): in the order of the line's
    // content - from its end, each text's units too, where the line
    // reads from right to left -, the one after the last taken off.
    var count: u32 = 0;
    {
        var ctx = justify_mod.Context{};
        const frags = fragments.items()[first..];
        for (0..n) |i| {
            const f = frags[if (rtl) n - 1 - i else i];
            switch (justifiedOf(c, f, shorter.items())) {
                .none => {},
                .char => |one| {
                    const sides = ctx.check(one.char, one.value, false);
                    count += @as(u32, @intFromBool(sides.before)) + @intFromBool(sides.after);
                },
                .text => |value| {
                    var units = JustifyUnits.init(c, f, rtl);
                    while (units.next()) |u| {
                        const sides = ctx.check(u.char, value, u.cursive);
                        count += @as(u32, @intFromBool(sides.before)) + @intFromBool(sides.after);
                    }
                },
            }
        }
        if (ctx.after and count > 0) count -= 1;
    }
    if (count == 0) return false;
    const each = @divTrunc(room, @as(i32, @intCast(count)));
    const rest = room - each * @as(i32, @intCast(count));
    // Each fragment: how much it grows, how far its text moves along
    // where it begins with a gap, the word spacing its spaces get, its
    // gaps (`Gap`) from `gaps_from`, and what widens past its right
    // where it is read from right to left and begins with a gap.
    const scratch = m.alloc(i32, 7 * n) orelse return error.OutOfMemory;
    defer m.free(i32, scratch);
    const grow = scratch[0..n];
    const lead = scratch[n .. 2 * n];
    const word = scratch[2 * n .. 3 * n];
    const gaps_from = scratch[3 * n .. 4 * n];
    const gaps_to = scratch[4 * n .. 5 * n];
    const moved = scratch[5 * n .. 6 * n];
    const trail = scratch[6 * n .. 7 * n];
    @memset(scratch, 0);
    var gaps: List(Gap) = .{};
    defer gaps.deinit(m);
    var cut = false;
    {
        // Given out as Blink's `JustifyResults` gives them: the line's
        // fragments in the order of its content, a text read from right
        // to left from its end - none past the count, which an
        // opportunity met in another order than counted may leave.
        var ctx = justify_mod.Context{};
        var k: u32 = 0;
        for (fragments.items()[first..], 0..) |f, j| {
            gaps_from[j] = @intCast(gaps.len);
            gaps_to[j] = @intCast(gaps.len);
            switch (justifiedOf(c, f, shorter.items())) {
                .none => {},
                .char => |one| {
                    const sides = ctx.check(one.char, one.value, false);
                    if (sides.before and k < count) ctx.took();
                    var before: i32 = 0;
                    var after: i32 = 0;
                    if (sides.before) before = share(&k, count, each, rest);
                    if (sides.after) after = share(&k, count, each, rest);
                    // An inline block moves along by what widens
                    // before it, as Blink's `spacing_before` moves it.
                    lead[j] = before;
                    grow[j] = before + after;
                },
                .text => |value| {
                    // Its spaces widen by word spacing where each takes
                    // one share after it; with `inter-character` one may
                    // take two, and it is cut there as anywhere else - and
                    // where one takes none, met past the count, beside
                    // one that takes a share: walked again so.
                    const was = ctx;
                    const was_k = k;
                    var by_word = value != .inter_character;
                    while (true) {
                        var spaces: u32 = 0;
                        var unshared = false;
                        var units = JustifyUnits.init(c, f, f.rtl());
                        while (units.next()) |u| {
                            const sides = ctx.check(u.char, value, u.cursive);
                            if (sides.before and k < count) ctx.took();
                            // Before a character is its left, its start
                            // where it is read from left to right.
                            const before_at = if (f.rtl()) u.to else u.from;
                            const after_at = if (f.rtl()) u.from else u.to;
                            if (sides.before) try widen(m, &gaps, f, before_at, share(&k, count, each, rest), &lead[j], &trail[j]);
                            if (sides.after) {
                                const w = share(&k, count, each, rest);
                                if (by_word and justify_mod.isSpace(u.char)) {
                                    if (w != 0) spaces += 1 else unshared = true;
                                } else {
                                    try widen(m, &gaps, f, after_at, w, &lead[j], &trail[j]);
                                }
                            }
                        }
                        if (by_word and unshared and spaces > 0) {
                            ctx = was;
                            k = was_k;
                            gaps.len = @intCast(gaps_from[j]);
                            lead[j] = 0;
                            trail[j] = 0;
                            by_word = false;
                            continue;
                        }
                        if (spaces > 0) word[j] = each;
                        break;
                    }
                    gaps_to[j] = @intCast(gaps.len);
                    // Read from right to left, they were met from its
                    // end: in the order of its text.
                    if (f.rtl()) std.mem.reverse(Gap, gaps.items()[@intCast(gaps_from[j])..@intCast(gaps_to[j])]);
                    if (gaps_to[j] > gaps_from[j]) cut = true;
                },
            }
        }
    }
    // How wide each text is now.
    for (fragments.items()[first..], 0..) |f, j| {
        if (f.kind != .text or f.hangs or f.tab or c.combined(items[f.item])) continue;
        if (word[j] == 0 and gaps_to[j] == gaps_from[j] and lead[j] == 0 and trail[j] == 0) continue;
        const item = items[f.item];
        var spacing = spacingOf(l, item.style);
        spacing.word += word[j];
        var width: i32 = lead[j];
        var piece = f.start;
        for (gaps.items()[@intCast(gaps_from[j])..@intCast(gaps_to[j])]) |g| {
            width += c.pieceLength(item, f, piece, g.at, spacing) + g.width;
            piece = g.at;
        }
        width += c.pieceLength(item, f, piece, f.end, spacing);
        grow[j] = width + trail[j] - f.width;
    }
    // What moves each fragment along: what grew left of it; what widens
    // a box's part: what grew in it.
    const frags = fragments.items()[first..];
    for (frags, 0..) |f, j| {
        for (frags, 0..) |o, i| {
            if (i == j or grow[i] == 0) continue;
            if (o.x +| o.width <= f.x) moved[j] +|= grow[i];
        }
    }
    for (frags, 0..) |*f, j| {
        if (f.kind == .box) {
            var within: i32 = 0;
            for (frags, 0..) |o, i| {
                if (i == j or grow[i] == 0) continue;
                if (o.x >= f.x and o.x +| o.width <= f.x +| f.width and o.x +| o.width > f.x) within +|= grow[i];
            }
            f.width +|= within;
        }
    }
    if (!cut) {
        for (frags, 0..) |*f, j| {
            f.x += moved[j];
            if (f.kind == .atomic) f.x += lead[j];
            if (f.kind != .text or f.hangs) continue;
            if (f.tab) {
                f.width += grow[j];
                continue;
            }
            f.word_spacing = word[j];
            if (c.combined(items[f.item])) {
                f.x += lead[j];
                continue;
            }
            f.x += lead[j];
            f.width += grow[j] - lead[j] - trail[j];
        }
        return true;
    }
    // The texts cut at their gaps, in their place on the line.
    var out: List(box_mod.Fragment) = .{};
    defer out.deinit(m);
    for (frags, 0..) |f, j| {
        var g = f;
        g.x += moved[j];
        if (f.kind == .atomic) g.x += lead[j];
        if (f.kind != .text or f.hangs) {
            try out.append(m, g);
            continue;
        }
        if (f.tab) {
            g.width += grow[j];
            try out.append(m, g);
            continue;
        }
        g.word_spacing = word[j];
        g.x += lead[j];
        if (c.combined(items[f.item])) {
            try out.append(m, g);
            continue;
        }
        const own = gaps.items()[@intCast(gaps_from[j])..@intCast(gaps_to[j])];
        if (own.len == 0) {
            g.width += grow[j] - lead[j] - trail[j];
            try out.append(m, g);
            continue;
        }
        const item = items[f.item];
        var spacing = spacingOf(l, item.style);
        spacing.word += word[j];
        if (f.rtl()) {
            try cutRtl(c, &out, g, f, item, own, spacing);
            continue;
        }
        var piece = f.start;
        var x = g.x;
        for (own, 0..) |gap, index| {
            var p = g;
            p.start = piece;
            p.end = gap.at;
            p.x = x;
            p.width = c.pieceLength(item, f, piece, gap.at, spacing) + gap.width;
            // Shaped with the text beside it as the whole was
            // (`pieceAround`). A gap at its end the last piece's: none
            // empty after it.
            const around = c.pieceAround(f, piece, gap.at);
            p.around_before = around.before;
            p.around_after = around.after;
            if (gap.at < f.end) p.join_after = false;
            if (index > 0) p.join_before = false;
            try out.append(m, p);
            x += p.width;
            piece = gap.at;
        }
        if (piece == f.end) continue;
        var p = g;
        p.start = piece;
        p.x = x;
        p.width = c.pieceLength(item, f, piece, f.end, spacing);
        p.join_before = false;
        p.around_before = c.pieceAround(f, piece, f.end).before;
        try out.append(m, p);
    }
    fragments.len = first;
    try fragments.appendSlice(m, out.items());
    return true;
}

/// A text read from right to left cut at its gaps (`own`, in the order
/// of its text) into `out`: each piece with the gap at its end in the
/// text - at its left, as its text is drawn from its right -, put from
/// the left from the text's last piece on.
fn cutRtl(c: *const Content, out: *List(box_mod.Fragment), g: box_mod.Fragment, f: box_mod.Fragment, item: Item, own: []const Gap, spacing: seam.Spacing) Error!void {
    var x = g.x;
    var k = own.len + 1;
    while (k > 0) {
        k -= 1;
        const piece_start = if (k > 0) own[k - 1].at else f.start;
        const piece_end = if (k < own.len) own[k].at else f.end;
        if (piece_start >= piece_end) continue;
        var p = g;
        p.start = piece_start;
        p.end = piece_end;
        p.x = x;
        p.width = c.pieceLength(item, f, piece_start, piece_end, spacing) + (if (k < own.len) own[k].width else 0);
        // Shaped with the text beside it as the whole was
        // (`pieceAround`).
        const around = c.pieceAround(f, piece_start, piece_end);
        p.around_before = around.before;
        p.around_after = around.after;
        if (piece_end < f.end) p.join_after = false;
        if (piece_start > f.start) p.join_before = false;
        try out.append(c.l.memory, p);
        x += p.width;
    }
}

/// What widens at `at` in text fragment `f`, `width` wide: where its
/// text begins, moving it along where it is read from left to right
/// (`lead`), past its right else (`trail`); a gap inside it elsewhere.
fn widen(m: memory_mod.Memory, gaps: *List(Gap), f: box_mod.Fragment, at: u32, width: i32, lead: *i32, trail: *i32) Error!void {
    if (at == f.start) {
        if (f.rtl()) trail.* += width else lead.* += width;
    } else if (width != 0) {
        try gaps.append(m, .{ .at = at, .width = width });
    }
}

/// The share of opportunity `k.*` of `count`, `k` on past it: `each`,
/// the last what is left too, none past the last.
fn share(k: *u32, count: u32, each: i32, rest: i32) i32 {
    defer k.* += 1;
    if (k.* >= count) return 0;
    return if (k.* + 1 == count) each + rest else each;
}

/// Whether a line of `units` reads from right to left: its paragraph
/// does.
fn lineRtl(c: *const Content, units: []const Unit) bool {
    if (!c.bidi) return c.block.style.text.direction == .rtl;
    return c.paragraphLevel(if (units.len > 0) units[0].item else 0) & 1 != 0;
}

/// Each character of the text `bidi` that the bidirectional algorithm
/// takes out (X9) at the level of the one after it, as ICU's
/// `adjustWSLevels` puts them and so Blink, where the annex's 5.2 has
/// the one before it: an override begun at the start of an inline box's
/// text is drawn with that text, not apart from it. One in the white
/// space before a separator keeps the paragraph's level (L1), as the
/// separator and that white space have it.
fn takeNextLevels(bidi: []const u8, levels: []u8) void {
    var end = bidi.len;
    var next: ?u8 = null;
    while (end > 0) {
        const last = utf8.readLast(bidi[0..end]);
        const start = end - last.length;
        if (next) |level| {
            if (takenOut(last.char)) @memset(levels[start..end], level);
        }
        next = levels[start];
        end = start;
    }
}

/// Whether `char` starts or ends an embedding or an override, which the
/// bidirectional algorithm takes out (X9) and which shows nothing.
fn embedding(char: u32) bool {
    return char >= 0x202A and char <= 0x202E;
}

/// Whether the bidirectional algorithm takes `char` out (X9): an
/// embedding's or override's start or their end, or a boundary neutral
/// (Bidi_Class BN in Unicode 16's DerivedBidiClass.txt).
fn takenOut(char: u32) bool {
    return switch (char) {
        0x202A...0x202E => true,
        0x0...0x8, 0xE...0x1B, 0x7F...0x84, 0x86...0x9F, 0xAD, 0x180E, 0x200B...0x200D, 0x2060...0x2065, 0x206A...0x206F, 0xFDD0...0xFDEF, 0xFEFF, 0xFFF0...0xFFF8, 0x1BCA0...0x1BCA3, 0x1D173...0x1D17A, 0xE0000...0xE00FF, 0xE01F0...0xE0FFF => true,
        // The last two code points of each plane.
        else => char & 0xFFFE == 0xFFFE and char <= 0x10FFFF,
    };
}

/// A line's height and baseline from what is on it; false for a line
/// that takes no room. `marker`: how far an outside marker - its
/// picture, or its text's line since 1.71 - reaches above the first
/// line's baseline (`Content.markerReach`).
/// `room`: how its annotations reach past its line box and the room its
/// content leaves in it (`Room`), on a page that holds a ruby annotation
/// (`flow.Layout.annotations`); left as it is on others.
/// Whether a line of `units` takes room: it holds text, an inline block,
/// a forced break, or an inline box with a margin, border or padding
/// across - not only boxes out of the flow and inline boxes of nothing.
fn takesRoom(c: *const Content, units: []const Unit) bool {
    const items = c.items.items();
    for (units) |u| {
        const item = items[u.item];
        switch (item.kind) {
            .text, .atomic, .line_break => return true,
            .out => {},
            .open, .close => {
                const b = item.box;
                // In quirks and limited-quirks mode a margin alone makes
                // no line (Blink's `IsInlineBoxStartEmpty`, since 1.73).
                const quirks = c.l.line_quirks;
                if ((if (quirks) 0 else b.margin[left]) +| b.border[left] +| b.padding[left] != 0 or
                    (if (quirks) 0 else b.margin[right]) +| b.border[right] +| b.padding[right] != 0) return true;
            },
        }
    }
    return false;
}

/// How far `text-box-edge` `edge` is from the baseline toward the over
/// side and the under side, for a font of `metrics` - its `ascent` and
/// `descent` as the line has them - (`Content.textEdges`): `text` those,
/// `cap` and `ex` the heights on the nearest 64th, `alphabetic` the
/// baseline. In a column (`column`) they stand where they stand across,
/// against the font's alphabetic baseline - not the middle line a column
/// set upright has for its baseline, `text` half the font's height each
/// way from that, on the 64th -, as Chrome 159 trims a vertical line
/// (1.71's review).
pub fn edgesOf(edge: css.TextBoxEdge, metrics: ?*const seam.Metrics, ascent: i32, descent: i32, column: bool) [2]i32 {
    var edges = [2]i32{ ascent, descent };
    // How far under the line's baseline the font's alphabetic one is: in
    // a column set about its middle line (its sides not the font's,
    // `seam.Orientation.sides`), the font's ascent less half its height.
    var shift: i32 = 0;
    if (column) {
        if (metrics) |m| {
            if (ascent != m.ascent or descent != m.descent) {
                const half = @divTrunc(m.ascent +| m.descent, 2);
                edges = .{ half, m.ascent +| m.descent -| half };
                shift = m.ascent -| half;
            }
        }
    }
    if (edge.auto) return edges;
    if (metrics) |m| {
        const height = switch (edge.over) {
            .text => 0,
            .cap => m.cap_edge,
            .ex => m.ex_edge,
        };
        if (height > 0) edges[0] = height -| shift;
    }
    if (edge.under == .alphabetic) edges[1] = shift;
    return edges;
}

/// An inline box's content area trimmed by its own `text-box-trim` (CSS
/// Inline 3 §4.1, since 1.71) to its `text-box-edge`, on each line it is
/// on: its background, its border, where it is - the line not, as Blink
/// sizes an inline box's fragment. On a line turned over (`flipped`) its
/// block-start is the under side.
fn trimBox(c: *const Content, item: *const box_mod.Item, v: Vertical, f: *box_mod.Fragment) void {
    const own = item.style.layout.text_box_trim;
    const face = item.face orelse return;
    const edges = edgesOf(item.style.text.text_box_edge, &face.metrics, v.font_ascent, v.font_descent, c.column);
    const starts = own == .trim_start or own == .trim_both;
    const ends = own == .trim_end or own == .trim_both;
    const over: i32 = if (if (c.flipped) ends else starts) v.font_ascent -| edges[0] else 0;
    const under: i32 = if (if (c.flipped) starts else ends) v.font_descent -| edges[1] else 0;
    f.y +|= over;
    f.height -|= over +| under;
}

/// A line that takes room trimmed as `text-box-trim` trims it (CSS
/// Inline 3 §4.1, since 1.71), as Blink trims a line box
/// (`InlineLayoutAlgorithm`'s `text-box-trim`): at its block-start side
/// where `start` - the block's first formatted line -, at its block-end
/// side where `end` - its last -, to its root inline box's `text-box-edge`
/// there: what it holds keeps its place against the baseline, the line
/// box ends at the edge - less high, or higher where the edge is past its
/// line height. A line turned over (`flipped`) has its under side at its
/// block-start. What it cut at the start: how far the line's floats go
/// up with it.
fn trimEnds(c: *Content, ln: *box_mod.Line, frags: []box_mod.Fragment, first: bool, start: bool, end: bool) Error!i32 {
    const edges = try c.textEdges(first);
    const at_start = if (c.flipped) edges[1] else edges[0];
    const at_end = if (c.flipped) edges[0] else edges[1];
    var cut: i32 = 0;
    if (start) {
        cut = ln.baseline -| at_start;
        ln.height -|= cut;
        ln.baseline -|= cut;
        for (frags) |*f| {
            if (f.kind != .out) f.y -|= cut;
        }
    }
    if (end) ln.height = ln.baseline +| at_end;
    return cut;
}

/// A trimmed line's annotations reaching past it at a trimmed end taking
/// no room there, as Chrome 159 lays them out.
fn ignoreRoom(room: *Room, start: bool, end: bool) void {
    if (start) {
        room.over = 0;
        room.space_over = 0;
    }
    if (end) {
        room.under = 0;
        room.space_under = 0;
    }
}

fn heightOf(c: *Content, units: []const Unit, frags: []box_mod.Fragment, ln: *box_mod.Line, first: bool, marker: i32, room: *Room) bool {
    const items = c.items.items();
    const root = if (first) c.root_first else c.root;
    const taken = takesRoom(c, units);
    if (!taken) {
        ln.height = 0;
        ln.baseline = 0;
        ln.annotation_room = 0;
        for (frags) |*f| f.y = 0;
        return false;
    }
    // A ruby annotation's line as high as the em boxes of its text and
    // its atomic boxes reach, its line heights and its inline boxes
    // counting nothing; one with a padding, a border or a margin above or
    // below as high as its own font's content area - as Blink sizes one
    // by its em boxes, or by its box where it has those (`emReach`,
    // `AnnotationBoxBlockAxisMargins`, since 1.62).
    const annotation = c.block.flags.ruby_annotation;
    const boxed = annotation and boxedAnnotation(c.block);
    // In quirks and limited-quirks mode the block's strut counts only on
    // a line with text or a forced break of the block's own - or of a
    // list item -, an inline box's only where it has those on the line or
    // a border or a padding at a side it has there (`Texted`; Blink's
    // `LineHeightMode::kQuirk`).
    const quirky = c.l.line_quirks and !annotation and !c.block.flags.list_item;
    const texts: Texted = if (quirky) .of(c, frags, units, first) else .{};
    const strut_counts = !quirky or texts.counts(c, none, null);
    // Without the strut the line reaches nothing yet - not 0, which a
    // `<br>` of a negative leading would not go below (Blink's empty
    // metrics).
    const unreached = Edges.nothing;
    var above: i32 = if (boxed) root.font_ascent else if (annotation) 0 else if (!strut_counts) unreached else root.ascent;
    var below: i32 = if (boxed) root.font_descent else if (annotation) 0 else if (!strut_counts) unreached else root.descent;
    var edge_height: i32 = 0;
    // The same without the ruby annotations (`Line.annotation_room`).
    var plain_above = above;
    var plain_below = below;
    // And without the emphasis marks' bands either: Blink's line box
    // (`Room`).
    var box_above = above -| if (boxed or annotation or !strut_counts) 0 else root.marks[0];
    var box_below = below -| if (boxed or annotation or !strut_counts) 0 else root.marks[1];
    // Ruby: the annotations of all the rubies on the line in rows, each
    // moved out by what `annotationRows` leaves in its fragment's `y`.
    const rows = c.ruby;
    if (rows) annotationRows(c, frags, first);
    // The inline boxes at the top or the bottom, each as high as it and
    // what is in it reach about its baseline (`Edges`); a picture there
    // as high as it is (`Edges.of`).
    var edges: Edges = .{};
    for (frags) |f| {
        if (f.kind != .box or annotation) continue;
        const v = c.verticalAt(f.item, first);
        if (v.edge == .no) continue;
        // In quirks mode an inline box's own height only as `Texted`
        // counts it.
        edges.add(f.item, v, !(quirky and !texts.counts(c, f.item, &f)));
    }
    for (frags) |f| {
        var v = c.verticalAt(f.item, first);
        if (rows and f.kind == .atomic and items[f.item].box.flags.ruby_annotation) rise(&v, f.y);
        if (f.kind == .out) continue;
        // An initial letter counts nothing (`placeLetter`), as Blink
        // leaves it out of the line's metrics (`PlaceInitialLetterBox`).
        if (f.kind == .atomic and f.item == c.letter) continue;
        if (annotation and (f.kind == .box or (boxed and f.kind == .text))) continue;
        if (f.kind == .text) {
            // The fallback fonts its text is drawn in, counted with its
            // box's own font where its line height is `normal` (1.57).
            const reach = if (annotation) c.emReach(items[f.item], f.start, f.end) else c.fallbackReach(items[f.item], f.start, f.end) orelse continue;
            const parent = c.verticalAt(v.parent, first);
            if (edges.len > 0 or parent.edge != .no) {
                if (edges.within(c, v.parent, first)) |e| {
                    e.reach(reach[0] -| parent.shift, reach[1] +| parent.shift);
                    continue;
                }
            }
            above = @max(above, reach[0] -| parent.shift);
            below = @max(below, reach[1] +| parent.shift);
            plain_above = @max(plain_above, reach[0] -| parent.shift);
            plain_below = @max(plain_below, reach[1] +| parent.shift);
            box_above = @max(box_above, reach[0] -| parent.shift);
            box_below = @max(box_below, reach[1] +| parent.shift);
            continue;
        }
        if (quirky and f.kind == .box and !texts.counts(c, f.item, &f)) {
            // But one at its parent's text top or bottom is a point of
            // no height there (Blink's pending empty metrics made
            // `FontHeight()` and moved; since 1.73).
            const kind = items[f.item].box.style.box.vertical_align.kind;
            if (kind != .text_top and kind != .text_bottom) continue;
            const at = if (kind == .text_top) v.ascent -| v.shift else -(v.descent +| v.shift);
            v.ascent = at;
            v.descent = -at;
            v.shift = 0;
            v.marks = .{ 0, 0 };
        }
        if (v.edge != .no) continue;
        if (edges.len > 0) {
            if (edges.within(c, v.parent, first)) |e| {
                e.reach(v.ascent -| v.shift, v.descent +| v.shift);
                continue;
            }
        }
        above = @max(above, v.ascent -| v.shift);
        below = @max(below, v.descent +| v.shift);
        if (f.kind == .atomic and items[f.item].box.flags.ruby_annotation) continue;
        plain_above = @max(plain_above, v.ascent -| v.shift);
        plain_below = @max(plain_below, v.descent +| v.shift);
        box_above = @max(box_above, v.ascent -| v.marks[0] -| v.shift);
        box_below = @max(box_below, v.descent -| v.marks[1] +| v.shift);
    }
    // In quirks mode the `<br>`s that give the line a height (`Texted`).
    for (texts.breaks[0..texts.breaks_len]) |index| {
        const v = c.verticalAt(index, first);
        // One in a box at the top or the bottom part of that box's height.
        if (edges.len > 0) {
            if (edges.within(c, v.parent, first)) |e| {
                e.reach(v.ascent -| v.shift, v.descent +| v.shift);
                continue;
            }
        }
        above = @max(above, v.ascent -| v.shift);
        below = @max(below, v.descent +| v.shift);
        plain_above = @max(plain_above, v.ascent -| v.shift);
        plain_below = @max(plain_below, v.descent +| v.shift);
        box_above = @max(box_above, v.ascent -| v.shift);
        box_below = @max(box_below, v.descent +| v.shift);
    }
    // What reaches nothing yet, nothing.
    inline for (.{ &above, &below, &plain_above, &plain_below, &box_above, &box_below }) |v| {
        if (v.* <= unreached / 2) v.* = 0;
    }
    // An outside marker's picture on the first line, its bottom on the
    // baseline: the line as high as it reaches, as Blink lays the
    // marker out in the line (since 1.62); a text marker's line as far
    // above the baseline as its ascent (since 1.71).
    above = @max(above, marker);
    plain_above = @max(plain_above, marker);
    box_above = @max(box_above, marker);
    for (frags) |f| {
        const e = edges.of(c, f, first, annotation) orelse continue;
        edge_height = @max(edge_height, e.height());
    }
    if (quirky) {
        // In quirks mode an inline box that gives the line no height
        // itself (`Texted`) but holds another box or a picture there is
        // as high as its line height for those at the top or the bottom
        // to align against - Blink's box fragments in its
        // `MetricsForTopAndBottomAlign` (since 1.73).
        var tops = false;
        var bottoms = false;
        for (frags) |f| {
            const e = edges.of(c, f, first, annotation) orelse continue;
            if (e.at == .top) tops = true;
            if (e.at == .bottom) bottoms = true;
        }
        for (frags) |f| {
            if (!tops and !bottoms) break;
            if (f.kind != .box or texts.counts(c, f.item, &f)) continue;
            const v = c.verticalAt(f.item, first);
            if (v.edge != .no or edges.within(c, v.parent, first) != null) continue;
            const parent_of = for (frags) |g| {
                if ((g.kind == .box or g.kind == .atomic) and c.verticalAt(g.item, first).parent == f.item) break true;
            } else false;
            if (!parent_of) continue;
            if (tops) above = @max(above, v.ascent -| v.shift);
            if (bottoms) below = @max(below, v.descent +| v.shift);
        }
    }
    if (edge_height > 0) {
        // The boxes at the top or bottom, in order, each against what
        // the line reaches so far, as Blink aligns them
        // (`ApplyBaselineShift`): one at the top taller than that
        // reaches further down, the rest keeping to the top; one at the
        // bottom further up, the rest keeping to the bottom.
        for (frags) |f| {
            const e = edges.of(c, f, first, annotation) orelse continue;
            const height = e.height();
            switch (e.at) {
                .no => {},
                .top => below = @max(below, height -| above),
                .bottom => above = @max(above, height -| below),
            }
        }
    }
    ln.height = above +| below;
    ln.annotation_room = @max(0, ln.height -| @max(plain_above +| plain_below, edge_height));
    ln.baseline = above;
    for (frags) |*f| {
        const item = items[f.item];
        var v = c.verticalAt(f.item, first);
        if (rows and f.kind == .atomic and item.box.flags.ruby_annotation) rise(&v, f.y);
        var shift = v.shift;
        // A box at the top or the bottom where all it holds reaches to
        // there; what is in it moved with it (since 1.73).
        if (v.edge != .no and f.kind != .text) {
            if (edges.of(c, f.*, first, annotation)) |e| shift = e.placed(above, below);
        }
        const moved = if (edges.len > 0 and (f.kind == .text or v.edge == .no)) edges.moveOf(c, v.parent, first, above, below) else 0;
        if (f.kind != .text) shift +|= moved;
        switch (f.kind) {
            .text => {
                const parent = c.verticalAt(v.parent, first);
                f.y = above +| parent.shift +| moved;
            },
            .box => {
                const b = item.box;
                f.y = above +| shift -| v.font_ascent -| b.padding[top] -| b.border[top];
                f.height = v.font_ascent +| v.font_descent +| b.padding[top] +| b.padding[bottom] +| b.border[top] +| b.border[bottom];
                if (c.l.text_box and item.style.layout.text_box_trim != .none and !b.flags.anonymous) trimBox(c, &item, v, f);
            },
            .atomic => {
                const b = item.box;
                f.y = above +| shift -| v.ascent +| b.margin[top];
            },
            // Where a box out of the flow would have been: the line's top.
            .out => f.y = 0,
        }
    }
    if (!annotation and edge_height == 0 and (c.ruby or c.marked or c.l.annotations)) {
        room.* = roomOf(c, frags, ln, first, above -| box_above, above +| box_below);
        if (c.flipped) room.* = .{ .over = room.under, .under = room.over, .space_over = room.space_under, .space_under = room.space_over };
    }
    if (c.flipped) flipLine(items, frags, ln);
    return true;
}

/// The boxes a line's text and forced breaks are in, for quirks mode's
/// line heights (`heightOf`): the first few - all of them counted where
/// there are more, as outside quirks mode.
const Texted = struct {
    boxes: [32]u32 = undefined,
    len: usize = 0,
    all: bool = false,
    /// The line's `<br>`s that give it a height of their own (`of`).
    breaks: [4]u32 = undefined,
    breaks_len: usize = 0,

    fn of(c: *const Content, frags: []const box_mod.Fragment, units: []const Unit, first: bool) Texted {
        var t: Texted = .{};
        for (frags) |f| {
            if (f.kind != .text or f.end <= f.start) continue;
            t.add(c.verticalAt(f.item, first).parent);
        }
        // A `<br>` gives a height of its own line height (`collectOne`)
        // where nothing before it on the line in its box - text, an
        // atomic box, an inline box with a border or a padding - has
        // given that box one (Blink's control items, since 1.73).
        const items = c.items.items();
        for (units, 0..) |u, k| {
            if (items[u.item].kind != .line_break) continue;
            const parent = c.verticalAt(u.item, first).parent;
            const sized = t.all or std.mem.indexOfScalar(u32, t.boxes[0..t.len], parent) != null or for (units[0..k]) |e| {
                const item = items[e.item];
                const gives = switch (item.kind) {
                    .text => e.end > e.start,
                    .atomic => true,
                    .open => item.box.border[left] != 0 or item.box.padding[left] != 0,
                    else => false,
                };
                if (gives and (e.item == parent or c.within(e.item, parent, first)) and c.unitesInto(e.item, parent, first)) break true;
            } else false;
            if (!sized and t.breaks_len < t.breaks.len) {
                t.breaks[t.breaks_len] = u.item;
                t.breaks_len += 1;
            }
        }
        return t;
    }

    fn add(t: *Texted, parent: u32) void {
        if (t.all or std.mem.indexOfScalar(u32, t.boxes[0..t.len], parent) != null) return;
        if (t.len == t.boxes.len) {
            t.all = true;
            return;
        }
        t.boxes[t.len] = parent;
        t.len += 1;
    }

    /// Whether the box of item `index` - the block's own for `none` -
    /// counts towards the line's height: it has text on the line, or an
    /// inline box, its part `frag`, a border or a padding at a side that
    /// part has - not a margin (Blink's empty items in quirks mode,
    /// `IsInlineBoxStartEmpty`).
    fn counts(t: *const Texted, c: *const Content, index: u32, frag: ?*const box_mod.Fragment) bool {
        if (t.all) return true;
        if (index != none) {
            const b = c.items.items()[index].box;
            const f = frag orelse return true;
            if (f.left_edge and (b.border[left] != 0 or b.padding[left] != 0)) return true;
            if (f.right_edge and (b.border[right] != 0 or b.padding[right] != 0)) return true;
        }
        return std.mem.indexOfScalar(u32, t.boxes[0..t.len], index) != null;
    }
};

/// A line's boxes at the top or the bottom (`vertical-align`), for
/// `heightOf`: each as high as it and what it holds reach about its
/// baseline - the boxes and text in it, but those in a box at the top
/// or the bottom in it, which is one of its own -, as Blink unites a
/// box's children's metrics into it and aligns it by them
/// (`ApplyBaselineShift`; since 1.73). The first few; what is in more
/// counts as it sits.
const Edges = struct {
    const Edge = struct {
        item: u32,
        at: @FieldType(Vertical, "edge"),
        /// Its baseline's distance below the block's as it sat.
        shift: i32,
        ascent: i32,
        descent: i32,

        /// What is in it reaching `a` above the block's baseline and `d`
        /// below, as it sat.
        fn reach(e: *Edge, a: i32, d: i32) void {
            e.ascent = @max(e.ascent, a +| e.shift);
            e.descent = @max(e.descent, d -| e.shift);
        }

        /// Its baseline's distance below the block's once put at the top
        /// or the bottom of a line reaching `above` and `below`.
        fn placed(e: *const Edge, above: i32, below: i32) i32 {
            return if (e.at == .top) counted(e.ascent) -| above else below -| counted(e.descent);
        }

        fn height(e: *const Edge) i32 {
            return counted(e.ascent) +| counted(e.descent);
        }

        /// A reach that counts nothing yet as none.
        fn counted(v: i32) i32 {
            return if (v <= nothing / 2) 0 else v;
        }
    };

    /// A box's height that counts not yet.
    const nothing: i32 = std.math.minInt(i32) / 4;

    boxes: [16]Edge = undefined,
    len: usize = 0,

    fn add(es: *Edges, item: u32, v: Vertical, counts: bool) void {
        if (es.len == es.boxes.len or es.find(item) != null) return;
        es.boxes[es.len] = .{ .item = item, .at = v.edge, .shift = v.shift, .ascent = if (counts) v.ascent else nothing, .descent = if (counts) v.descent else nothing };
        es.len += 1;
    }

    /// The box at the top or the bottom fragment `f` is of, where it is
    /// one: an inline box as `add` took it up - as high as it alone
    /// where more than `boxes` holds are on the line -, a picture as
    /// high as it is; none for an annotation's inline box nor the
    /// initial letter.
    fn of(es: *Edges, c: *const Content, f: box_mod.Fragment, first: bool, annotation: bool) ?Edge {
        if (f.kind != .box and f.kind != .atomic) return null;
        if (annotation and f.kind == .box) return null;
        if (f.kind == .atomic and f.item == c.letter) return null;
        const v = c.verticalAt(f.item, first);
        if (v.edge == .no) return null;
        if (f.kind == .box) {
            if (es.find(f.item)) |e| return e.*;
        }
        return .{ .item = f.item, .at = v.edge, .shift = v.shift, .ascent = v.ascent, .descent = v.descent };
    }

    fn find(es: *Edges, item: u32) ?*Edge {
        for (es.boxes[0..es.len]) |*e| {
            if (e.item == item) return e;
        }
        return null;
    }

    /// The box at the top or the bottom nearest round what is in the
    /// inline box `index` (or is it): one of the line's, put in where
    /// it has no part of its own on it.
    fn within(es: *Edges, c: *const Content, index: u32, first: bool) ?*Edge {
        var up = index;
        var depth: usize = 0;
        while (up != none and depth < 256) : (depth += 1) {
            const v = c.verticalAt(up, first);
            if (v.edge != .no) {
                if (es.find(up)) |e| return e;
                es.add(up, v, true);
                return es.find(up);
            }
            up = v.parent;
        }
        return null;
    }

    /// How far what is in the inline box `index` moves with the box at
    /// the top or the bottom nearest round it; 0 in none.
    fn moveOf(es: *Edges, c: *const Content, index: u32, first: bool, above: i32, below: i32) i32 {
        const e = es.within(c, index, first) orelse return 0;
        return e.placed(above, below) -| e.shift;
    }
};

/// An item sitting as `v` moved up by `by` (down where negative).
fn rise(v: *Vertical, by: i32) void {
    v.ascent +|= by;
    v.descent -|= by;
}

/// How a line laid out in `heightOf` stands in its line box, from `top`
/// to `bottom` down from the line's top - the box its content without
/// the ruby annotations makes - as Blink measures it
/// (`ComputeAnnotationOverflow`, since 1.63): how far its annotations
/// reach past the box over and under, and what its content leaves of it
/// there - its text by the em boxes of its fonts (`emReach`; past them
/// on a side its emphasis marks go, by their band), its inline blocks
/// and its annotations by their margin boxes, its inline boxes counting
/// nothing; where that is less than its font's size high, as if it
/// held that much in the middle of the line box.
fn roomOf(c: *const Content, frags: []const box_mod.Fragment, ln: *const box_mod.Line, first: bool, top_at: i32, bottom_at: i32) Room {
    const items = c.items.items();
    var over = ln.baseline;
    var under = ln.baseline;
    for (frags) |f| {
        const item = items[f.item];
        switch (f.kind) {
            .text => {
                if (item.kind != .text or f.end <= f.start) continue;
                var em = c.emReach(item, f.start, f.end);
                if (emphasis.markOf(c.l.unicode_base, item.style) != null) {
                    if (emphasis.overSide(item.style, c.block.style.text.writing_mode, item.box.node)) {
                        em[0] +|= emphasis.room(item.style);
                    } else em[1] +|= emphasis.room(item.style);
                }
                over = @min(over, f.y -| em[0]);
                under = @max(under, f.y +| em[1]);
            },
            .atomic => {
                const b = item.box;
                over = @min(over, f.y -| b.margin[top]);
                under = @max(under, f.y +| b.height +| b.margin[bottom]);
            },
            else => {},
        }
    }
    const style = if (first) (c.block.line orelse c.block.style) else c.block.style;
    const size = seam.fromPx(style.font.size);
    if (under -| over < size) {
        const half = @max(0, @divTrunc(bottom_at -| top_at -| size, 2));
        over = top_at +| half;
        under = bottom_at -| half;
    }
    return .{
        .over = top_at,
        .under = @max(0, ln.height -| bottom_at),
        .space_over = @max(0, over -| top_at),
        .space_under = @max(0, bottom_at -| under),
    };
}

/// The ruby annotations of a line in rows across all the rubies on it,
/// as Blink lays them out (`RubyBlockPositionCalculator`, since 1.63):
/// each annotation of a ruby with no other inside its base on its side
/// in the first row, one over those - an annotation of a ruby whose base
/// holds another, of a later level in its column (`Flags.ruby_level`),
/// or stacked out past a spanning one (`ruby.outside`) - in the row past
/// theirs. A row's annotations share a baseline, as far out from the
/// block's as the farthest of them sat (`ruby.vertical`), or the row
/// before it reaches, and as the deepest of them goes in from its
/// baseline: the less deep ones out from their bases. How far each moves
/// up - down for one under - is left in its fragment's `y`, for
/// `heightOf` to set it there. Lines down a column too, as Chrome 159
/// sets them (since 1.64).
fn annotationRows(c: *const Content, frags: []box_mod.Fragment, first: bool) void {
    const items = c.items.items();
    // A row's place before the annotation's move is known: its fragment's
    // `y` is `unplaced` and the row.
    const unplaced: i32 = std.math.minInt(i32);
    var deepest: i32 = 0;
    for (frags) |*f| {
        if (f.kind != .atomic or !items[f.item].box.flags.ruby_annotation) continue;
        const v = c.verticalAt(f.item, first);
        f.y = if (v.parent == none or v.edge != .no) 0 else unplaced + 1;
        if (f.y != 0) deepest = 1;
    }
    if (deepest == 0) return;
    // The rows: each past those inside it, as long as one moves - a few
    // times over for annotations of rubies in rubies.
    var pass: u32 = 0;
    var moved = true;
    while (moved and pass < 8) : (pass += 1) {
        moved = false;
        for (frags) |*a| {
            if (a.kind != .atomic or a.y <= unplaced or a.y >= 0) continue;
            const ab = items[a.item].box;
            const va = c.verticalAt(a.item, first);
            const under = ruby.isUnder(ab, first);
            for (frags) |*x| {
                if (x == a or x.kind != .atomic or x.y <= unplaced or x.y >= 0) continue;
                // In its column: its base, and the annotations before it.
                if (x.item <= va.parent or x.item >= a.item) continue;
                const xb = items[x.item].box;
                if (ruby.isUnder(xb, first) != under) continue;
                if (ruby.outside(xb, ab, under)) {
                    if (x.y <= a.y) {
                        x.y = a.y + 1;
                        moved = true;
                    }
                } else if (a.y <= x.y) {
                    a.y = x.y + 1;
                    moved = true;
                }
                deepest = @max(deepest, @max(a.y, x.y) - unplaced);
            }
        }
    }
    for ([_]bool{ false, true }) |under| {
        // How far out the row before reaches from the block's baseline.
        var reach: ?i32 = null;
        var row: i32 = 1;
        while (row <= deepest) : (row += 1) {
            var inner: i32 = reach orelse std.math.minInt(i32);
            var deep: i32 = 0;
            var any = false;
            for (frags) |f| {
                if (f.kind != .atomic or f.y != unplaced + row) continue;
                const b = items[f.item].box;
                if (ruby.isUnder(b, first) != under) continue;
                const v = c.verticalAt(f.item, first);
                inner = @max(inner, ruby.innerOf(v, under));
                deep = @max(deep, depthOf(b, v, under));
                any = true;
            }
            if (!any) continue;
            const baseline = inner +| deep;
            var out = baseline;
            for (frags) |*f| {
                if (f.kind != .atomic or f.y != unplaced + row) continue;
                const b = items[f.item].box;
                if (ruby.isUnder(b, first) != under) continue;
                const v = c.verticalAt(f.item, first);
                const d = depthOf(b, v, under);
                const by: i32 = @max(0, baseline -| d -| ruby.innerOf(v, under));
                f.y = if (under) -by else by;
                out = @max(out, baseline +| (v.ascent +| v.descent -| d));
            }
            reach = out;
        }
    }
    // Any left unplaced (none should be) stays where it was.
    for (frags) |*f| {
        if (f.kind == .atomic and items[f.item].box.flags.ruby_annotation and f.y > unplaced and f.y <= unplaced +| deepest) f.y = 0;
    }
}

/// How far an annotation `b`, sitting as `v`, goes in from its own
/// baseline toward its base: down to its margin box's bottom over the
/// base, up to its top under it.
fn depthOf(b: *const Box, v: Vertical, under: bool) i32 {
    const outer = v.ascent +| v.descent;
    const baseline = @min(outer, b.margin[top] +| (b.first_baseline orelse b.height));
    return if (under) baseline else outer -| baseline;
}

/// A line of a `vertical-lr` block, laid out with its over side at the
/// top of the turned frame - its block-start side, the left -, turned
/// over within its height: the over side of a column is its right
/// (CSS Writing Modes 3's 4.1), the block's end here. Its baseline is
/// then as far from its block-start side as its under side reaches.
/// What is out of the flow stays at the line's start. Since 1.29.
fn flipLine(items: []const Item, frags: []box_mod.Fragment, ln: *box_mod.Line) void {
    const h = ln.height;
    ln.baseline = h -| ln.baseline;
    for (frags) |*f| switch (f.kind) {
        .text => f.y = h -| f.y,
        .box => f.y = h -| f.y -| f.height,
        .atomic => {
            const b = items[f.item].box;
            const outer = b.margin[top] +| b.height +| b.margin[bottom];
            f.y = h -| f.y -| outer +| 2 *| b.margin[top];
        },
        .out => {},
    };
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
            run_hang = hangAfter(u, least, run_hang);
        }
        const w = line_pen.width(&c, units.items(), k, line_width) +| c.startDelta(units.items(), line_first, k, false);
        line_width +|= w;
        line_hang = hangAfter(u, w, line_hang);
        line_gone = if (u.kept and !u.edge) 0 else if (u.edge) line_gone else line_hang;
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
    const w = if (shape) |s| symbolWidth(s, face) else if (column) |o| l.fonts.columnLength(face.font, run.text, spacing, o, false) else widthInLevels(l, face.font, run.text, spacing, marker.style.text.direction == .rtl);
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
