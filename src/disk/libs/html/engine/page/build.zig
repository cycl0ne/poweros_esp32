// SPDX-License-Identifier: MIT
//! A page's tree styled and made into boxes, in one walk (the plan's
//! §3.5, steps 1 and 2).
//!
//! **Styling.** Each element is handed to the cascade as the walk enters
//! it, described as `css.Element` has it (`walk.Describer`), with its
//! `style` attribute and its presentational hints (`hints.zig`) as
//! declarations, and left once what it holds is walked. Where the sheets
//! ask about what comes after an element (`:has()`), a first walk over
//! the whole tree - the flat tree, as the second - answers that in each
//! element's marks.
//!
//! **Styled ahead** (since 1.57): where the cascade styles on several
//! tasks (`seam.Settings.workers`, css.library 1.30's `CSSA_Workers`), a
//! page of at least `ahead_least` elements is walked once before: each
//! element described, its declarations parsed and kept (`Kept`) and
//! handed to the cascade with its place in the walk (`css.Element.order`)
//! - `GatherElement`, or the walk that looks ahead's `MarkElement` -,
//! and the cascade styles them all on its workers (`StyleAheadTagList`).
//! The walk that makes boxes then hands each such element by its place
//! and its kept declarations alone, not described again, and the cascade
//! answers what it made. An element not gathered - what an inline
//! `<svg>` holds -, and what is in it, are described and styled in the
//! walk, as without (until 1.61 so was a header cell whose hints asked
//! what it is in, now none do). Where the
//! cascade takes none, stops taking them or styles none ahead, the
//! walk styles every element itself, the kept declarations not parsed
//! again.
//!
//! **Boxes** (CSS Display 3, CSS 2's 9.2): an element gets the box its
//! `display` makes - none for `none`, and none of its own for
//! `contents`, its content going into the box above -; text a box of its
//! own in its parent's style; `<br>` a forced break; `::before` and
//! `::after` the boxes their `content` makes, a list item its marker.
//! A block inside an inline box splits the inline box around it, the
//! parts on either side its continuations. When a block's children are
//! all in, those that are inline beside blocks are wrapped in anonymous
//! blocks, so every block holds either blocks or lines; runs of nothing
//! but collapsible white space there are dropped.
//!
//! **Pictures.** An `<img>` is a replaced element of the picture its
//! `srcset`, `src` and the `<source>`s of its `<picture>` choose
//! (`sources.zig`), fetched and made through the picture seam as the
//! walk enters it (`pictures.zig`), at the density it was chosen at; so
//! are an `<embed>`'s, an `<object>`'s - one whose picture cannot be had
//! shows what it holds -, a `<video>`'s poster, and an element's whose
//! `content` is a picture alone. Generated content and markers show
//! their pictures (`content`, `list-style-image`) as anonymous replaced
//! boxes of what they inherit alone (`plainStyle`); a marker's 7 pixels
//! from the text, as Blink sets it. An `<img>` whose picture cannot be had is shown
//! as HTML's rendering section says (15.4.2): a box of the size the page
//! gives it, where it gives both sides and has no `alt` (or the page is
//! in quirks mode); else its `alt` text, as an element that is not
//! replaced - inline, its `::before` and `::after` made -; else nothing.
//!
//! **An inline `<svg>`** is a replaced element whose picture is what it
//! holds, styled in the page's cascade and written out as an SVG file
//! (`inline_svg.zig`). A `<foreignObject>` it draws (since 1.59) gets a
//! box, the svg box's child - a block that is a flow root and a stacking
//! context whatever its style says (`Foreign`) -, and what it holds is
//! made into boxes in that as anywhere, styled under the SVG elements it
//! is in; an element of SVG's but an `<svg>` there makes none, as Chrome
//! 158 has it, nor in an XML file does a child of it that is not
//! XHTML's. The svg box draws its graphics in stretches between them
//! (`Box.svg_items`).
//!
//! **The first line and the first letter** (CSS Pseudo 4), as Blink
//! has them. A block container's `::first-line` applies to its first
//! formatted line: its own first line, or that of the first block in it
//! where nothing before that block made a line - over that block's
//! style, the outer block's first, as CSS 2's made-up tags have it. Its
//! content that may be on that line gets its style there (`Box.line`):
//! an inline element styled again over its parent's style there, a
//! text its element's, `::before` and `::after` theirs; the layout puts
//! them on the first line it makes (`line.zig`). Markers and inline
//! blocks keep their own. `::first-letter` takes the first letter of the
//! first text of that line, the punctuation before it and the
//! punctuation that is not opening or a dash after it, from one text -
//! a text of punctuation alone where the letter is in the next - into a
//! box of its own, over the style its text has there; of the blocks
//! whose first line it is, the innermost one's with rules for it. An
//! inline block, a picture or a forced break before it, or a block
//! between, and there is none; nor in content that waits for counters.
//!
//! **Shadow trees** (CSS Scoping 1, since 1.52): the walk follows the
//! flat tree (`walk.Walk.initFlat`). A host is entered with its tree's
//! number (`css.Element.shadow_tree`), and once styled its tree is
//! entered (`EnterShadowTree`) and walked in place of its children, then
//! left before the host is; a `<slot>` - `display: contents` - holds
//! the host's children assigned to it, each entered `slotted` in its
//! place among them, or else its own; a child assigned to none makes no
//! box. So counters, quotes and the first line and letter run over what
//! is shown, and text in a slot is in the slot's style.
//!
//! **MathML** (since 1.53): an element of `display: math` makes a math
//! box (`Box.math`) by its name - `<math>` inline an atomic box placed
//! as an inline block, `<mtd>`'s cell one that lays its content out as
//! a row. A box that holds MathML holds its MathML elements alone, each
//! block-level and a formatting context of its own, floating not; its
//! text, other elements and pseudo-elements make no box, as in Chrome -
//! a token holds what it holds as any block does. Their attributes are
//! presentational hints (`hints.mathOf`).
//!
//! **Not yet** (later rows of the plan): a grid is laid out as a block;
//! a replaced element other than a picture is a box of the size its
//! style gives.

const std = @import("std");
const mem = std.mem;
const css = @import("sdk").css;
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const Pool = memory_mod.Pool;
const tree = @import("../tree.zig");
const sources = @import("sources.zig");
const walk = @import("../walk.zig");
const seam = @import("seam.zig");
const box_mod = @import("box.zig");
const scroll_boxes = @import("scroll_boxes.zig");
const custom_bars = @import("custom_bars.zig");
const permission_mod = @import("permission.zig");
const frame_mod = @import("frame.zig");
const position_mod = @import("position.zig");
const hints_mod = @import("hints.zig");
const counters_mod = @import("counters.zig");
const pictures_mod = @import("pictures.zig");
const nested_mod = @import("nested.zig");
const page_mod = @import("page.zig");
const media_mod = @import("media.zig");
const inline_svg = @import("inline_svg.zig");
const svg_filter = @import("svg_filter.zig");
const fields = @import("fields.zig");
const forms_mod = @import("forms.zig");
const top_mod = @import("top.zig");
const restyle = @import("restyle.zig");
const animate = @import("animate.zig");
const ruby = @import("ruby.zig");
const langfont = @import("langfont.zig");
const transform_mod = @import("transform.zig");

/// A box of the top layer, kept until the root's box takes it, last:
/// its `::backdrop` before it, those of the layer in the order shown.
const TopBox = struct {
    box: *Box,
    backdrop: ?*Box,
    order: usize,
};
const UnicodeBase = @import("sdk").interface.unicode.UnicodeBase;
const utf8 = @import("sdk").utility.utf8;

const Box = box_mod.Box;
const Node = tree.Node;
const PointerMap = memory_mod.PointerMap;

pub const Error = memory_mod.PageError;

/// The fewest elements a page has for them to be styled ahead on the
/// cascade's workers (since 1.57): below it the whole styling takes a
/// fraction of a millisecond, and a walk before it is not worth its
/// while - css.library declines fewer than 512 itself.
pub const ahead_least = 512;

/// The pseudo-elements styled ahead with each element: those the walk
/// that makes boxes asks the cascade for (`css.CSSPE_*`'s bits).
pub const ahead_pseudos: u32 = 1 << css.CSSPE_BEFORE | 1 << css.CSSPE_AFTER | 1 << css.CSSPE_MARKER |
    1 << css.CSSPE_SELECTION | 1 << css.CSSPE_TARGET_TEXT | 1 << css.CSSPE_FIRST_LINE | 1 << css.CSSPE_FIRST_LETTER |
    1 << css.CSSPE_BACKDROP | 1 << css.CSSPE_PLACEHOLDER | 1 << css.CSSPE_DETAILS_CONTENT | 1 << css.CSSPE_FILE_SELECTOR_BUTTON;

/// What a walk that gathers kept of an element it handed the cascade
/// (since 1.57): its declarations, parsed once and given back with the builder;
/// its flags as described, `ordered` among them. None (`ordered` not
/// set) for an element passed over.
pub const Kept = struct {
    own: ?*css.Declarations = null,
    hinted: ?*css.Declarations = null,
    flags: css.ElementFlags = .{},
};

/// The deepest boxes nest. An element deeper has no box of its own,
/// what it holds going into the box above, as if it were `display:
/// contents` - as Blink's parser puts elements deeper than 512 beside
/// each other rather than inside -, so laying out never goes deeper.
pub const max_depth = 256;

/// A `<foreignObject>` in this many others - an `<svg>` in each - holds
/// no boxes (since 1.59): the walk that makes them goes no deeper on its
/// stack, about 4 KB more for each.
pub const max_foreign_depth = 2;

/// An element the walk is in.
const Open = struct {
    node: *const Node,
    style: *const css.Style,
    /// Its box; null for one with none of its own.
    box: ?*Box,
    /// The box what it holds goes into.
    into: *Box,
    /// A `<details>`'s: the box of its `::details-content`, what it
    /// holds but its first `<summary>` goes into (`into`), and that
    /// summary, which goes into its own box before it. Shown where the
    /// details is open; else its content is not (`content-visibility:
    /// hidden`, as HTML's §15.5.4 has it).
    content: ?*Box = null,
    summary: ?*const Node = null,
    content_shown: bool = false,
    /// Its `::after`'s style, made as it was entered; and its style on
    /// the first formatted line.
    after: ?*const css.Style = null,
    after_line: ?*const css.Style = null,
    /// The marker of its `::after` where that is a list item
    /// (`::after::marker`, css.library 1.48), asked with it: when the
    /// `::after` is made, the cascade is past the element.
    after_marker: ?*const css.Style = null,
    /// How deep it is among the elements, from 1.
    depth: u32,
    /// Styled in the walk though the page was styled ahead
    /// (`Styled.loose`): so is what it holds (since 1.57).
    loose: bool = false,
    /// A fieldset's: its rendered legend is made (`rendersLegend`; since
    /// 1.55).
    legend: bool = false,
    /// Style containment: how many quotes were open as it was entered,
    /// as many as are open again once it is left (CSS Contain 2's 3.3).
    quotes_kept: ?u32 = null,
    /// Its style on the first formatted line, where that differs: a
    /// block container's for the root inline box of its lines there,
    /// an inline element's its own. Null where nothing it holds can be
    /// on that line.
    line: ?*const css.Style = null,
    /// A block container: its children make its lines, or blocks.
    container: bool = false,
    /// A block container whose first formatted line is not yet made:
    /// nothing that makes a line has gone into it.
    line_open: bool = false,
    /// A block container whose content going in now may be on its first
    /// formatted line: no block has gone in after its first line was
    /// made.
    first_run: bool = false,
    /// A block container whose first formatted line is the one of the
    /// block container it is in, whose first line was not made when it
    /// was entered.
    continues: bool = false,
    /// The `::selection` its text is marked in: its own where a rule
    /// names one, else the one of the element it is in; its
    /// `::target-text` likewise.
    selection: ?*const css.Style = null,
    target_text: ?*const css.Style = null,
    /// It has rules for `::first-line`, for `::first-letter`.
    own_line: bool = false,
    own_letter: bool = false,
    /// A block container whose first letter is yet to be found.
    letter: bool = false,
    /// A `<select>` of `appearance: base-select` (since 1.77): `button`
    /// one shown as its button - its first child `<button>`'s content
    /// (`select_button`), else its chosen option's label, then its
    /// `::picker-icon` (`picker_icon`) -, the rest of what it holds in
    /// its `::picker(select)` (`picker`; nothing while that makes no
    /// box); `list` one of `size` or `multiple`, which shows what it
    /// holds.
    base_select: BaseSelect = .none,
    select_button: ?*const Node = null,
    picker: ?*Box = null,
    picker_icon: ?*const css.Style = null,
    /// In such a select, or it: its options get their `::checkmark`.
    in_base_select: bool = false,
    /// A scroll container's `::scroll-marker-group` and its
    /// `::scroll-button()`s' styles (`scroll_boxes.zig`, since 1.77).
    scroll: scroll_boxes.Opened = .{},
};

/// How a `<select>` of `appearance: base-select` is shown (`Open.
/// base_select`, since 1.77); `none` for any other element.
const BaseSelect = enum(u8) { none, button, list };

/// What a select shown as its button is made of (`Builder.
/// baseSelectOf`).
const BaseParts = struct { button: ?*const Node = null, picker: ?*Box = null, icon: ?*const css.Style = null };

/// Where the search for a first letter is in its text (Blink's
/// `LeadingPunctuationState`): the spaces before it, the punctuation
/// before it - which may go on in the next text -, or past both.
const LetterState = enum { not_started, started, finished };

/// A text of nothing but the punctuation a first letter begins with,
/// whose letter is to come: the first letter is that text's.
const Punctuation = struct {
    run: *Box,
    /// What its first letter inherits from.
    base: *const css.Style,
};

/// A generated text that read a reversed counter before its start was
/// known: written again when the walk is done.
const Waiting = struct {
    run: *Box,
    style: *const css.Style,
    node: *const Node,
    /// The counters as they stood, and the quotes then open.
    counters: []counters_mod.Counter,
    quote_depth: u32,
    /// A marker's number in its list's style, not a `content` list.
    marker: bool,
    /// The items of the `content` list it is written from: those
    /// between pictures.
    from: usize = 0,
    to: usize = std.math.maxInt(usize),
};

/// The options of a `position-try-fallbacks` a box keeps the styles of
/// (`Builder.tryStyles`).
pub const max_tries = 32;

pub const Builder = struct {
    memory: Memory,
    pool: *Pool,
    styler: seam.Styler,
    /// unicode.library (`page.Options.unicode_base`).
    unicode_base: *UnicodeBase,
    cascade: *css.Cascade,
    describer: walk.Describer,
    open: List(Open) = .{},
    counters: counters_mod.Counters,
    /// The boxes that nest: blocks and inline boxes above the one being
    /// filled.
    box_depth: u32 = 0,
    /// Quotes opened and not yet closed, for `open-quote`.
    quote_depth: u32 = 0,
    waiting: List(Waiting) = .{},
    root: ?*Box = null,
    /// What the cascade was made with: it is reset with them after the
    /// first walk.
    settings: *const seam.Settings,
    /// The page's pictures; none, and every picture is missing.
    pictures: ?*pictures_mod.Pictures = null,
    /// The page its frames are of, which makes them (`nested.obtain`,
    /// since 1.75); none, and a frame shows nothing.
    nested_owner: ?*page_mod.Page = null,
    /// The page's index of ids, what an inline `<svg>` names is found by
    /// (since 1.62); none, and the tree is walked for each.
    svg_ids: ?*svg_filter.Ids = null,
    /// What the pointer finds in the last inline `<svg>` written
    /// (`svgDone`, since 1.62): a restyle's, which gives it to the box.
    svg_hit: ?*pictures_mod.SvgHit = null,
    /// The page's films and sounds (`media.zig`, since 1.58): what a
    /// video shows, its poster or its film's picture.
    media: ?*media_mod.Players = null,
    /// What was done to the page's fields; none, and they are as the
    /// page was read.
    forms: ?*const forms_mod.Forms = null,
    /// The page's top layer: the elements whose boxes go to the root's,
    /// last, each after its `::backdrop` (`tops`).
    top: ?*const top_mod.TopLayer = null,
    tops: List(TopBox) = .{},
    /// Where an open select's list goes (`Page.picker_place`).
    picker_place: ?[3]i32 = null,
    /// Whether the styles keep `initial-letter` (`page.Options.
    /// initial_letter`): a `::first-letter` of one is made an initial
    /// letter (`makeLetter`).
    initial_letter: bool = true,
    /// Whether the styles keep `-webkit-box-reflect` (`page.Options.
    /// box_reflect`): a box reflected is a stacking context (since 1.74).
    box_reflect: bool = true,
    /// Whether the styles keep `object-view-box` (`page.Options.
    /// object_view_box`): a box of one shows that part of its picture
    /// (`Box.view_box`, since 1.77).
    object_view_box: bool = false,
    /// Whether the styles keep the geometry properties (`page.Options.
    /// svg_geometry`): an inline svg's shapes written by them (since
    /// 1.79, `inline_svg.Out.geometry`).
    svg_geometry: bool = false,
    /// Whether the styles know `appearance: base-select`'s pseudo-
    /// elements (`page.Options.base_select`): a select of it is drawn
    /// as its content (`baseSelectOf`, since 1.77).
    base_select: bool = true,
    /// Whether the styles know `::permission-icon` (`page.Options.
    /// permission_icon`, since 1.77).
    permission_icon: bool = true,
    /// Whether the styles know `::before::marker` and `::after::marker`
    /// (`page.Options.nested_marker`, since 1.78).
    nested_marker: bool = true,
    /// The `::after::marker` style of the `::after` being made, asked as
    /// its element was entered (`Opened.after_marker`), where
    /// `after_marker_given`; else it is asked as the `::after` is made.
    after_marker: ?*const css.Style = null,
    after_marker_given: bool = false,
    /// Whether the styles know the scroll markers and buttons
    /// (`page.Options.scroll_markers`, since 1.77); where the page found
    /// its buttons' ends and its markers' targets (`scroll_boxes.Marks`),
    /// and the elements they are of kept in `scroll_subjects`.
    scroll_markers: bool = true,
    scroll_marks: ?*const scroll_boxes.Marks = null,
    scroll_subjects: ?*List(scroll_boxes.Subject) = null,
    /// Whether the styles know the scroll bars' parts
    /// (`page.Options.scrollbar_parts`, since 1.79): a scroll
    /// container's, the root's and the body's asked for
    /// (`custom_bars.entered`).
    scrollbar_parts: bool = true,
    /// How many open elements have a scroll marker group: none, and an
    /// element's marker is not looked for up the open ones.
    scroll_groups: u32 = 0,
    /// The marker or button with the focus (`Page.scroll_focus`), and
    /// whether its ring is shown - a key given since the last press.
    scroll_focus: ?scroll_boxes.Focus = null,
    scroll_focus_shown: bool = false,
    /// The marker or button under the pointer and pressed
    /// (`Page.scroll_hover`, `Page.scroll_active`).
    scroll_hover: ?scroll_boxes.Focus = null,
    scroll_active: ?scroll_boxes.Focus = null,
    /// A scroll marker being made: its box goes into its group, away
    /// from the flow of the element it is of, and makes no first line
    /// or letter there.
    aside: bool = false,
    /// Whether the styles keep anchor positioning (`page.Options.
    /// anchors`): a box positioned absolutely keeps the styles of its
    /// `position-try-fallbacks` (`Box.try_styles`).
    anchors: bool = true,
    /// The elements whose `content-visibility: auto` the page has shown
    /// near the view (`Page.near`): what they hold is laid out, what any
    /// other's holds skipped. None, and all are skipped.
    near: ?*const memory_mod.PointerMap(u8) = null,
    /// The styles made for checkboxes and radio buttons the system draws
    /// (`checkStyle`), each by the style it was made of: the page's
    /// (`Page.themed`), given back with its boxes. None, and each is
    /// made again (since 1.57).
    themed: ?*PointerMap(*const css.Style) = null,
    /// Each inline `<svg>`'s `<mask>` met, whether it is styled
    /// `mask-type: luminance` (`Page.mask_types`, since 1.76): what an
    /// HTML box's `mask-image: url(#id)` takes. None, and none is kept.
    mask_types: ?*PointerMap(bool) = null,
    /// The scripts of the elements' languages (`Page.lang_fonts`), which
    /// an inline `<svg>`'s text and units of a font are in (`svgUnits`,
    /// since 1.65). None, and they are in the cascade's families.
    lang_fonts: ?*langfont.Cache = null,
    /// The elements the cascade has entered and not left: the open ones,
    /// and one being entered or left.
    entered: usize = 0,
    /// The words of marks each element keeps for `:has()`; 0 for none.
    mark_words: u32 = 0,
    /// The marks of the walk that looked ahead, each element's
    /// `mark_words` in the order of the walk: the caller's to take
    /// (`Page.style`), else given back with the builder.
    marks: []u32 = &.{},
    /// What each element was styled as, for the page's restyles
    /// (`restyle.zig`); none, and nothing is kept. `record` is the
    /// element's being entered.
    records: ?*restyle.Records = null,
    record: ?*restyle.Record = null,
    /// The page's animations and transitions (`animate.zig`): each
    /// element's kept up as it is styled; none, and none runs. With
    /// `transitions`, its transitions started from its style before -
    /// `old_records`' where the page kept them (`keep`: the cascade
    /// begun again, its styles kept), else on the page's first walk
    /// (`first`) from its starting style -; `motion_started` where one
    /// was.
    motions: ?*animate.Motions = null,
    transitions: bool = false,
    old_records: ?*const restyle.Records = null,
    keep: bool = false,
    first: bool = false,
    motion_started: bool = false,
    /// A restyle for a state changed (`restyle.walkTo`'s `states`): the
    /// transitions of the elements of an inline `<svg>` written again
    /// started from their styles before (since 1.64).
    svg_states: bool = false,
    /// The root element's style, where `records` does not have it - a
    /// restyle's (`svgUnits`, since 1.64).
    root_style: ?*const css.Style = null,
    /// Set from another task where the page's styling is to stop
    /// (`Page.abort`); none, and it goes on.
    abort: ?*const std.atomic.Value(bool) = null,
    /// The search for the first letter, across texts.
    letter_state: LetterState = .not_started,
    punctuation: ?Punctuation = null,
    /// What a walk that gathered kept of each element it handed the
    /// cascade (since 1.57): by its place in the walk (`build`), or by
    /// its node (`kept_nodes`, a restyle's); `gathered` how many the
    /// cascade took. `ahead`: the cascade styled them ahead, and the
    /// walk hands each by its place (`styledKept`).
    kept: List(Kept) = .{},
    kept_nodes: PointerMap(Kept) = .{},
    gathered: usize = 0,
    ahead: bool = false,
    /// How many `<foreignObject>`s what is walked now is in (`foreignOf`,
    /// since 1.59).
    foreign_depth: u32 = 0,

    pub fn init(memory: Memory, pool: *Pool, styler: seam.Styler, unicode_base: *UnicodeBase, cascade: *css.Cascade, settings: *const seam.Settings, html_document: bool) Builder {
        return .{
            .memory = memory,
            .pool = pool,
            .styler = styler,
            .unicode_base = unicode_base,
            .cascade = cascade,
            .settings = settings,
            .describer = .{ .memory = memory, .html_document = html_document },
            .counters = .{ .memory = memory, .styles = .{ .styler = styler, .cascade = cascade } },
        };
    }

    pub fn deinit(b: *Builder) void {
        b.memory.free(u32, b.marks);
        b.describer.deinit();
        b.open.deinit(b.memory);
        b.counters.deinit();
        for (b.waiting.items()) |item| b.memory.free(counters_mod.Counter, item.counters);
        b.waiting.deinit(b.memory);
        b.tops.deinit(b.memory);
        // The kept declarations, which the cascade read until the walk
        // passed their elements.
        for (b.kept.items()) |k| b.dropKept(k);
        b.kept.deinit(b.memory);
        for (b.kept_nodes.room) |entry| {
            if (entry.key != 0) b.dropKept(entry.value);
        }
        b.kept_nodes.deinit(b.memory);
    }

    fn dropKept(b: *Builder, k: Kept) void {
        const s = b.styler;
        if (k.own) |d| s.vtable.disposeDeclarations(s.context, d);
        if (k.hinted) |d| s.vtable.disposeDeclarations(s.context, d);
    }

    /// The tree under `top` - a document's node - styled and made into
    /// boxes: its root element's box, or null where it has none.
    pub fn build(b: *Builder, top: *const Node) Error!?*Box {
        const s = b.styler;
        var words: u32 = 0;
        // A large page's elements handed to the cascade's workers first
        // (since 1.57).
        const gathers = b.settings.workers > 1 and s.vtable.gather != null and s.vtable.styleAhead != null and holdsAtLeast(top, ahead_least);
        var gathered = false;
        const looks_ahead = s.vtable.usesHas(s.context, b.cascade);
        if (looks_ahead) {
            words = s.vtable.markWords(s.context, b.cascade);
            b.mark_words = words;
            const count = try walk.countFlat(b.memory, top);
            b.marks = b.memory.alloc(u32, count * words) orelse return error.OutOfMemory;
            @memset(b.marks, 0);
            if (gathers) try b.kept.reserve(b.memory, count);
            const marks = b.marks;
            var w = try walk.Walk.initFlat(b.memory, top);
            defer w.deinit();
            var order: usize = 0;
            while (try w.next()) |event| switch (event) {
                .enter => |e| {
                    var element = try b.describer.describe(e.node, e.place, marks[order * words ..].ptr);
                    // On a cascade of several workers the walk that looks
                    // ahead gathers as well (css.library 1.30): each
                    // element with its place and its declarations.
                    if (gathers) {
                        if (b.abort) |a| if (a.load(.monotonic)) return error.Aborted;
                        try b.keepDeclared(e.node, &element, @intCast(order), false);
                    }
                    order += 1;
                    if (!s.vtable.mark(s.context, b.cascade, &element)) return error.OutOfMemory;
                },
                .leave => s.vtable.leave(s.context, b.cascade),
                .enter_shadow => if (!s.vtable.enterShadowTree(s.context, b.cascade)) return error.OutOfMemory,
                .leave_shadow => s.vtable.leaveShadowTree(s.context, b.cascade),
                .text => {},
            };
            gathered = gathers;
        } else if (gathers) {
            gathered = try b.gatherAll(top);
        }
        // Styled ahead: the walk begun again as `RestartCascade` begins
        // it. Else begun again for the walk that styles, the styles of
        // the walk before kept where the page keeps them.
        if (gathered) b.ahead = s.vtable.styleAhead.?(s.context, b.cascade, ahead_pseudos) > 0;
        if (!b.ahead and (looks_ahead or b.gathered > 0)) b.begunAgain();

        // The flat tree (`walk.Walk.initFlat`): each shadow tree in place
        // of its host's children, styled by its own sheets.
        var w = try walk.Walk.initFlat(b.memory, top);
        defer w.deinit();
        w.with_text = true;
        var order: usize = 0;
        while (try w.next()) |event| switch (event) {
            .enter => |e| {
                const element_marks: ?[*]u32 = if (words > 0) b.marks[order * words ..].ptr else null;
                order += 1;
                if (!try b.enter(e.node, e.place, element_marks, @intCast(order - 1))) {
                    // No box: what it holds is not walked, and its marks
                    // are passed over.
                    w.skipChildren();
                    order += try walk.countFlat(b.memory, e.node) - 1;
                    s.vtable.leave(s.context, b.cascade);
                    b.entered -= 1;
                }
            },
            .leave => try b.leave(),
            .enter_shadow => if (!s.vtable.enterShadowTree(s.context, b.cascade)) return error.OutOfMemory,
            .leave_shadow => s.vtable.leaveShadowTree(s.context, b.cascade),
            .text => |node| try b.text(node),
        };
        b.counters.finish();
        try b.writeWaiting();
        // What was styled ahead is answered: the cascade's room for it
        // given back (RestartCascade keeps the styles).
        if (b.ahead) if (s.vtable.restart) |restart| restart(s.context, b.cascade);
        return b.root;
    }

    /// A text that read a reversed counter whose start was not known:
    /// kept, with the counters as they stood, to be written again.
    fn wait(b: *Builder, run: *Box, style: *const css.Style, node: *const Node, view: counters_mod.View, quote_depth: u32, marker: bool, from: usize, to: usize) Error!void {
        const kept = b.memory.alloc(counters_mod.Counter, view.list.len) orelse return error.OutOfMemory;
        @memcpy(kept, view.list);
        b.waiting.append(b.memory, .{ .run = run, .style = style, .node = node, .counters = kept, .quote_depth = quote_depth, .marker = marker, .from = from, .to = to }) catch |e| {
            b.memory.free(counters_mod.Counter, kept);
            return e;
        };
    }

    /// The texts that waited, written now that every start is known.
    fn writeWaiting(b: *Builder) Error!void {
        for (b.waiting.items()) |item| {
            var view = counters_mod.View{ .list = item.counters, .starts = b.counters.starts.items(), .styles = &b.counters.styles };
            var quote_depth = item.quote_depth;
            var room: [1024]u8 = undefined;
            var w = counters_mod.Writer{ .buffer = &room, .memory = b.memory };
            defer w.deinit();
            if (item.marker) markerText(item.style, &view, &w) else contentText(item.style, item.node, &view, &quote_depth, &w, item.from, item.to);
            item.run.text = (b.pool.dupeZ(w.written()) orelse return error.OutOfMemory)[0..w.len];
        }
    }

    /// An element's style, and the declarations it was made from, which
    /// the cascade reads while the element is the one entered last - its
    /// pseudo-elements', its first line's -: given back with `drop`.
    pub const Styled = struct {
        style: *const css.Style,
        own: ?*css.Declarations = null,
        hinted: ?*css.Declarations = null,
        /// Styled in the walk though the page was styled ahead - not
        /// gathered, or in one so -: what it holds
        /// is styled in the walk too (since 1.57).
        loose: bool = false,
    };

    pub fn drop(b: *Builder, st: Styled) void {
        const s = b.styler;
        if (st.own) |d| s.vtable.disposeDeclarations(s.context, d);
        if (st.hinted) |d| s.vtable.disposeDeclarations(s.context, d);
    }

    /// An element entered in the cascade and styled: its `style`
    /// attribute's declarations, and as hints HTML's presentational
    /// attributes or SVG's presentation attributes. `element` is the
    /// caller's: the cascade reads it again for the element's first line
    /// while it is the one entered last. `parent`, the style of what it
    /// is in, no hint asks since 1.61 (a header cell's did).
    pub fn styled(b: *Builder, node: *const Node, place: walk.Place, marks: ?[*]u32, element: *css.Element, parent: ?*const css.Style) Error!Styled {
        _ = parent;
        // Stopped where the program asked (`AbortLayout`): before each
        // element styled.
        if (b.abort) |a| if (a.load(.monotonic)) return error.Aborted;
        const s = b.styler;
        element.* = try b.describer.describe(node, place, marks);
        const own = b.ownOf(node);
        errdefer if (own) |d| s.vtable.disposeDeclarations(s.context, d);
        const hinted = b.hintsOf(node);
        errdefer if (hinted) |d| s.vtable.disposeDeclarations(s.context, d);
        element.style = own;
        element.hints = hinted;
        const style = s.vtable.style(s.context, b.cascade, element) orelse return error.OutOfMemory;
        return .{ .style = style, .own = own, .hinted = hinted, .loose = b.ahead };
    }

    /// The declarations of an element's `style` attribute; null for
    /// none.
    fn ownOf(b: *Builder, node: *const Node) ?*css.Declarations {
        if (node.space != tree.NS_HTML and node.space != tree.NS_SVG and node.space != tree.NS_MATHML) return null;
        const declared = tree.attributeValue(node, "style") orelse return null;
        return b.styler.vtable.parseDeclarations(b.styler.context, declared);
    }

    /// An element's hints as declarations: HTML's presentational
    /// attributes, MathML's or SVG's presentation attributes; null for
    /// none.
    fn hintsOf(b: *Builder, node: *const Node) ?*css.Declarations {
        const s = b.styler;
        if (node.space == tree.NS_HTML) {
            var h = hints_mod.Hints{};
            hints_mod.of(node, &h);
            if (h.count > 0) return s.vtable.parseHints(s.context, h.items());
        } else if (node.space == tree.NS_MATHML) {
            var h = hints_mod.Hints{};
            hints_mod.mathOf(node, &h);
            if (h.count > 0) return s.vtable.parseHints(s.context, h.items());
        } else if (node.space == tree.NS_SVG) {
            var room: [inline_svg.max_hints]css.Hint = undefined;
            const count = inline_svg.hintsOf(node, &room);
            if (count > 0) return s.vtable.parseHints(s.context, room[0..count]);
        }
        return null;
    }

    /// An element of a walk that gathers described for the cascade, its
    /// declarations parsed and kept (`kept`, or `kept_nodes` where
    /// `by_node`) and set in `element`, known by `order`: what the walk
    /// after `StyleAheadTagList` hands it by (since 1.57).
    pub fn keepDeclared(b: *Builder, node: *const Node, element: *css.Element, order: u32, by_node: bool) Error!void {
        const own = b.ownOf(node);
        var k = Kept{ .own = own };
        errdefer b.dropKept(k);
        k.hinted = b.hintsOf(node);
        element.style = k.own;
        element.hints = k.hinted;
        element.order = order;
        element.flags.ordered = true;
        k.flags = element.flags;
        if (by_node) return b.kept_nodes.put(b.memory, node, k);
        // Those passed over before it kept as none.
        while (b.kept.len < order) try b.kept.append(b.memory, .{});
        try b.kept.append(b.memory, k);
    }

    /// An element handed to the cascade to be styled ahead
    /// (`GatherElement`): described with `marks`, its declarations kept
    /// (`keepDeclared`); false where the cascade did not take it.
    pub fn gatherOne(b: *Builder, node: *const Node, place: walk.Place, marks: ?[*]u32, order: u32, by_node: bool) Error!bool {
        if (b.abort) |a| if (a.load(.monotonic)) return error.Aborted;
        var element = try b.describer.describe(node, place, marks);
        try b.keepDeclared(node, &element, order, by_node);
        if (!b.styler.vtable.gather.?(b.styler.context, b.cascade, &element)) return false;
        b.gathered += 1;
        return true;
    }

    /// The page's elements handed to the cascade to be styled ahead, in
    /// the order the walk that makes boxes enters them; what an inline
    /// `<svg>` holds not, which is styled as it is drawn
    /// (`inlineSvgOf`). False where the cascade stopped taking them -
    /// the first of them too -: the walk that gathered is ended and the
    /// cascade's begun again (`begunAgain`; no `LeaveElement` for what
    /// is open, as `GatherElement` allows), and each is styled in the
    /// walk.
    fn gatherAll(b: *Builder, top: *const Node) Error!bool {
        const s = b.styler;
        var w = try walk.Walk.initFlat(b.memory, top);
        defer w.deinit();
        var order: usize = 0;
        while (try w.next()) |event| switch (event) {
            .enter => |e| {
                order += 1;
                if (!try b.gatherOne(e.node, e.place, null, @intCast(order - 1), false)) {
                    b.begunAgain();
                    b.gathered = 0;
                    return false;
                }
                if (isReplaced(e.node) and e.node.space == tree.NS_SVG) {
                    w.skipChildren();
                    order += try walk.countFlat(b.memory, e.node) - 1;
                    s.vtable.leave(s.context, b.cascade);
                }
            },
            .leave => s.vtable.leave(s.context, b.cascade),
            .enter_shadow => if (!s.vtable.enterShadowTree(s.context, b.cascade)) return error.OutOfMemory,
            .leave_shadow => s.vtable.leaveShadowTree(s.context, b.cascade),
            .text => {},
        };
        return true;
    }

    /// The cascade's walk begun again for the walk that styles: the
    /// styles of the walk before kept where the page keeps them.
    fn begunAgain(b: *Builder) void {
        const s = b.styler;
        // The counter styles answered are the cascade's until it is put
        // in order again.
        b.counters.styles.forget();
        if (b.keep and s.vtable.restart != null) s.vtable.restart.?(s.context, b.cascade) else s.vtable.reset(s.context, b.cascade, b.settings);
    }

    /// The kept element at `order` in the walk; null for one not
    /// gathered.
    fn keptAt(b: *const Builder, order: u32) ?*const Kept {
        if (order >= b.kept.len) return null;
        const k = &b.kept.items()[order];
        return if (k.flags.ordered) k else null;
    }

    /// An element entered in the cascade and styled as `styled` styles
    /// it, with what a walk that gathered kept of it (`kept`; none, and
    /// it is `styled`): its declarations, not parsed again, and where
    /// the page was styled ahead, it alone handed by its place, as the
    /// cascade answers it - not where it is in one styled in the walk
    /// (`loose`) (since 1.57).
    pub fn styledKept(b: *Builder, node: *const Node, place: walk.Place, marks: ?[*]u32, order: u32, kept: ?*const Kept, loose: bool, element: *css.Element, parent: ?*const css.Style) Error!Styled {
        const k = kept orelse return b.styled(node, place, marks, element, parent);
        if (b.abort) |a| if (a.load(.monotonic)) return error.Aborted;
        const s = b.styler;
        const in_walk = loose or !b.ahead;
        if (in_walk) {
            element.* = try b.describer.describe(node, place, marks);
        } else {
            // What the cascade answers by: its place, its flags, its
            // declarations, times and transitions; its names and its
            // shadow tree as well.
            element.* = .{
                .name = node.name.?,
                .namespace = switch (node.space) {
                    tree.NS_HTML => null,
                    tree.NS_NONE => "",
                    else => node.namespace,
                },
                .flags = k.flags,
                .order = order,
                .marks = marks,
                .shadow_tree = b.describer.treeOf(node),
            };
            if (b.describer.motions) |ms| try ms.describe(b.memory, node, b.describer.time, element);
        }
        element.style = k.own;
        element.hints = k.hinted;
        const style = s.vtable.style(s.context, b.cascade, element) orelse return error.OutOfMemory;
        return .{ .style = style, .loose = b.ahead and in_walk };
    }

    /// The element's animations kept up as it is styled, and its
    /// transitions started from its style before - or, where it had none
    /// shown, from its starting style (CSS Transitions 2 §3.2) - where
    /// its style may transition (`animate.zig`).
    fn moved(b: *Builder, ms: *animate.Motions, node: *const Node, element: *css.Element, style: *const css.Style, parent: ?*const css.Style) Error!void {
        const s = b.styler;
        if (b.transitions) if (s.vtable.startTransitions) |start| {
            const had = if (ms.of(node)) |m| m.transitions != null else false;
            if (had or animate.transitions(style)) {
                var before: ?*const css.Style = null;
                if (b.old_records) |old| {
                    const rec = old.get(node);
                    before = if (rec != null and rec.?.style.box.display.box != .none) rec.?.style else b.startingStyle(element, parent);
                } else if (b.first) before = b.startingStyle(element, parent);
                // A link visited, or no more, since: its colours changed
                // with no transition, as Chrome 159 paints it (since
                // 1.79).
                const flipped = if (b.describer.visited) |v| v.flippedSince(node) else false;
                if (before) |was| if (was != style and !flipped) {
                    if (start(s.context, b.cascade, element, was, style)) b.motion_started = true;
                };
            }
        };
        try ms.styled(b.memory, node, style, b.describer.time, element.transitions);
    }

    /// The element entered last styled for its starting style: as the
    /// `@starting-style` rules have it. Null for the root, and where the
    /// cascade does not answer.
    fn startingStyle(b: *Builder, element: *css.Element, parent: ?*const css.Style) ?*const css.Style {
        const p = parent orelse return null;
        element.flags.starting_style = true;
        defer element.flags.starting_style = false;
        return b.styler.vtable.styleOver(b.styler.context, b.cascade, null, 0, p);
    }

    /// An element entered: styled, and given its box; false where it
    /// has none and what it holds is not walked.
    fn enter(b: *Builder, node: *const Node, place: walk.Place, marks: ?[*]u32, walk_order: u32) Error!bool {
        const s = b.styler;
        var element: css.Element = undefined;
        const open_style = if (b.open.len > 0) b.open.items()[b.open.len - 1].style else null;
        const open_loose = if (b.open.len > 0) b.open.items()[b.open.len - 1].loose else false;
        const entered = try b.styledKept(node, place, marks, walk_order, b.keptAt(walk_order), open_loose, &element, open_style);
        defer b.drop(entered);
        const style = entered.style;
        b.entered += 1;
        if (b.motions) |ms| try b.moved(ms, node, &element, style, open_style);
        b.record = null;
        if (b.records) |records| {
            try records.put(b.memory, node, .{ .order = walk_order, .style = style });
            b.record = records.get(node);
        }
        // The element it is in, by its place in the list: what an
        // `<svg>`'s foreignObjects hold is walked into the list as the
        // svg's box is made, which may move it (`inlineSvgOf`).
        const parent_at: ?usize = if (b.open.len > 0) b.open.len - 1 else null;
        var parent: ?*Open = if (parent_at) |at| &b.open.items()[at] else null;
        // A fieldset's box as Chrome makes it (`fieldsetDisplay`, since
        // 1.55); its rendered legend's blockified (`legendDisplay`).
        const display = if (tree.isHtml(node, .fieldset))
            fieldsetDisplay(style.box.display)
        else if (parent != null and !parent.?.legend and rendersLegend(node, style, parent.?.into))
            legendDisplay(style.box.display)
        else
            style.box.display;
        if (display.box == .none) return false;
        if (parent == null and b.root != null) return false;
        // An `<embed>` with neither `src` nor `type` represents nothing
        // (HTML's §4.8.6): no box, as Chrome 159 makes none (since 1.75).
        if (tree.isHtml(node, .embed) and tree.attribute(node, "src") == null and tree.attribute(node, "type") == null) return false;
        // An element of SVG's but an `<svg>` met here - in what a
        // `<foreignObject>` holds, or in an element of another namespace
        // in an XML document - makes no box, nor does what it holds, as
        // Chrome 158 has it (Blink's `LayoutSVGForeignObject::
        // IsChildAllowed`, `SVGElement::LayoutObjectIsNeeded`; since
        // 1.59): an XML file's `<div>` in a foreignObject without XHTML's
        // namespace is SVG's.
        if (node.space == tree.NS_SVG and !tree.isNamed(node, tree.NS_SVG, "svg")) return false;
        // A column holds nothing that is shown, a column group nothing
        // but columns (CSS 2's 17.2.1).
        if (parent) |p| {
            if (p.box) |pb| {
                if (pb.part == .column) return false;
                if (pb.part == .column_group and display.internal != .table_column) return false;
            }
            // A frameset holds frames and framesets alone, as Blink's
            // `LayoutFrameSet::IsChildAllowed` has it; a `<frame>` makes a
            // box in a frameset alone (since 1.75).
            if (tree.isHtml(p.node, .frameset) and !tree.isHtml(node, .frame) and !tree.isHtml(node, .frameset)) return false;
        }
        if (tree.isHtml(node, .frame) and (parent == null or !tree.isHtml(parent.?.node, .frameset))) return false;
        // A box that holds MathML holds MathML elements alone (Chrome's
        // `LayoutMathMLBlock::IsChildAllowed`): any other element makes
        // no box there, nor does what it holds - but one of `display:
        // contents`, whose children are asked again. An `<mspace>`
        // shows nothing it holds.
        if (parent) |p| {
            if (p.into.math.holdsMath() and node.space != tree.NS_MATHML and display.box != .contents) return false;
            if (p.into.math == .space) return false;
        }
        // What a select of `appearance: base-select` shown as its button
        // holds (since 1.77): its first child `<button>` the button's
        // content, the rest in its picker - nothing while that makes no
        // box.
        if (parent) |p| if (p.base_select == .button) {
            if (p.select_button == node) {
                p.into = p.box.?;
            } else if (p.picker) |list| {
                p.into = list;
            } else return false;
        };
        const depth: u32 = if (parent) |p| p.depth + 1 else 1;
        // Its effective zoom (since 1.62), as css.library 1.33 zoomed
        // its style's lengths by it: css.library 1.37's (since 1.66).
        const zoom: f32 = box_mod.zoomOf(style);
        // Of `display: contents`, which makes no box, none: Blink counts
        // in the boxes (since 1.71).
        if (display.box != .contents) try b.counters.apply(style.generated, depth, display.list_item);
        // Style containment: the counters and quotes in it its own - not
        // where it makes no box (`display: contents`).
        const quotes_kept: ?u32 = if (display.box == .normal and box_mod.containmentOf(style) & css.CSSCN_STYLE != 0) b.quote_depth else null;
        if (quotes_kept != null) try b.counters.contain(depth);

        const tag = tree.tagIn(node);
        // The body's overflow is the viewport's where the root's is
        // visible (CSS Overflow 3's 3.3): it cuts nothing off itself. Not
        // where either is contained (CSS Contain 2's 3).
        const to_viewport = tag == .body and node.space == tree.NS_HTML and b.open.len == 1 and
            parent.?.style.box.overflow_x == .visible and parent.?.style.box.overflow_y == .visible and
            box_mod.containmentOf(parent.?.style) == 0 and box_mod.containmentOf(style) == 0;
        var made: ?*Box = null;
        // What an `<img>` whose picture is missing shows in its place.
        var missing: ?Missing = null;
        var base_kind: BaseSelect = .none;
        if (display.box == .contents or b.box_depth >= max_depth) {
            made = null;
        } else if (tag == .br) {
            made = try b.newBox(.line_break, node, style);
        } else if (tag == .wbr) {
            made = try b.newBox(.text, node, style);
            made.?.text = "\u{200B}";
        } else {
            made = try b.newBox(kindOf(display), node, style);
            const box = made.?;
            box.zoom = zoom;
            // A MathML element of `display: math` (MathML Core's 2.1) is
            // a math box, laid out by `math/layout.zig`: `<math>` inline
            // an atomic box, as an inline block is placed; an `<mtd>`'s
            // cell lays its content out as a row. One in a box that holds
            // MathML is block-level, as Chrome blockifies it.
            if (node.space == tree.NS_MATHML) {
                if (display.inside == .math and display.internal == .none) {
                    box.math = mathOf(node);
                    if (box.kind == .@"inline") box.kind = .inline_block;
                } else if (display.internal == .table_cell and tree.isNamed(node, tree.NS_MATHML, "mtd")) {
                    box.math = .cell;
                }
                if (box.math != .none) box.flags.flow_root = true;
            }
            // What a MathML box holds - block-level, as the cascade
            // blockifies it - lays out what it holds in a formatting
            // context of its own, as Chrome's math children are.
            if (parent != null and parent.?.into.math.holdsMath()) box.flags.flow_root = true;
            // A block in a ruby's context is an inline block (CSS Ruby
            // 1's 2.1, `ruby.zig`); one out of the flow a block again.
            if (box.kind == .block and display.internal == .none and parent != null and ruby.inContext(parent.?.into)) box.kind = .inline_block;
            // An inline box of another writing mode than the box it is
            // in is an inline block (CSS Writing Modes 3's 3.1, as Blink
            // makes it), since 1.39.
            if (box.kind == .@"inline" and display.internal == .none and display.inside == .flow and parent != null and
                parent.?.into.style.text.writing_mode != style.text.writing_mode) box.kind = .inline_block;
            // A fieldset's rendered legend: block-level, a flow root,
            // laid out in its fieldset's block-start border (HTML's
            // rendering, 15.3.13; since 1.54) - its fieldset's first
            // (`Open.legend`, since 1.55).
            if (parent != null and display.internal == .none and display.inside != .table and display.inside != .ruby and display.inside != .math and
                !parent.?.legend and rendersLegend(node, style, parent.?.into))
            {
                if (box.kind == .@"inline" or box.kind == .inline_block) box.kind = .block;
                box.flags.legend = true;
                box.flags.flow_root = true;
                parent.?.legend = true;
            }
            if (box.kind == .inline_block) box.flags.flow_root = true;
            if (box.kind == .block and establishesFlowRoot(style, parent == null, !to_viewport)) box.flags.flow_root = true;
            box.part = partOf(display);
            // A `fieldset` a formatting context of its own, as Chrome has
            // every fieldset (HTML's rendering, 15.3.13): its content
            // below its legend, its floats its own, beside those outside
            // it (since 1.55).
            if (tag == .fieldset and node.space == tree.NS_HTML) box.flags.flow_root = true;
            // A form control is laid out whole, as a replaced element is
            // placed: inline, it is an inline block; of a table's
            // display, one too (`fields.zig`).
            box.field = fields.kindOf(node);
            // A select of `appearance: base-select` is no field: a box
            // of what it shows, as Chrome 159 lays it out (since 1.77).
            if ((box.field == .menu or box.field == .list) and b.base_select and style.ui.appearance == .base_select) {
                base_kind = if (box.field == .menu) .button else .list;
                box.field = .none;
            }
            if (box.field != .none) {
                box.flags.flow_root = true;
                if (box.part != .none) {
                    if (box.part != .table) box.kind = .inline_block;
                    box.part = .none;
                }
                if (box.kind == .@"inline") box.kind = .inline_block;
            }
            // A checkbox and a radio button the system draws: in their
            // style without padding or border (since 1.57).
            if (fields.drawnCheck(box.field, style)) box.style = try b.checkStyle(style);
            var replaced = isReplaced(node) and base_kind == .none and (box.field == .none or fields.isReplaced(box.field));
            if (replaced and node.space == tree.NS_SVG) {
                // An `<svg>`: what it holds styled and drawn as a picture,
                // its drawn foreignObjects boxes of its own (since 1.59).
                box.picture = try b.inlineSvgOf(node, style, marks, walk_order, box, depth, zoom);
                parent = if (parent_at) |at| &b.open.items()[at] else null;
                if (b.record) |r| {
                    r.svg = true;
                    r.foreign = box.first != null;
                }
            } else if (tag == .img) {
                box.picture = try b.pictureOf(node, box, style);
                if (box.picture == null) {
                    // HTML's rendering of a picture that is not there
                    // (15.4.2), as Chrome 158 renders it (`Missing`).
                    const named = tree.attributeValue(node, "src") != null or sources.ofImage(node, .{ .width = b.settings.width, .styler = b.styler, .cascade = b.cascade }) != null;
                    // Blink's `AltText`: the `alt`, else the `title`.
                    const says = tree.attributeValue(node, "alt") orelse tree.attributeValue(node, "title");
                    const ms = missingOf(node, style, named, b.settings.quirks, says);
                    replaced = !ms.fallback and ms.sized;
                    if (ms.fallback) missing = try b.fallbackHost(box, style, ms);
                }
            } else if (tag == .iframe and node.space == tree.NS_HTML) {
                // An iframe's document, laid out and painted in its box
                // (`nested.zig`, since 1.75).
                if (b.nested_owner) |owner| box.nested = try nested_mod.obtain(owner, node, .iframe);
            } else if (tag == .frame and node.space == tree.NS_HTML) {
                // A frameset's frame: the same, in its cell
                // (`frameset.zig`).
                if (b.nested_owner) |owner| box.nested = try nested_mod.obtain(owner, node, .frame);
            } else if (tag == .embed or tag == .object) {
                // An `<embed>` or `<object>` of a picture shows it; one of
                // an HTML document shows it in a frame (since 1.75); an
                // `<object>` whose picture or document cannot be had
                // shows what it holds instead.
                const name = if (tag == .embed) "src" else "data";
                const asked = tree.attributeValue(node, "type");
                const document = if (asked) |t| nested_mod.isDocumentType(t) else false;
                if (!document) box.picture = try b.embeddedOf(node, name, true);
                if (box.picture != null) {
                    replaced = true;
                } else if (b.nested_owner) |owner| {
                    const address = mem.trim(u8, tree.attributeValue(node, name) orelse "", " \t\n\r\x0C");
                    if (document or (asked == null and nested_mod.looksLikeDocument(address))) {
                        if (try nested_mod.obtain(owner, node, if (tag == .embed) .embed else .object)) |f| {
                            if (f.state == .loaded or tag == .embed) {
                                box.nested = f;
                                replaced = true;
                            }
                        }
                    }
                }
            } else if (tag == .video) {
                // A video: its poster until it is played or moved, else
                // its film's picture, where it has those (`media.zig`).
                const player = if (b.media) |ms| ms.of(node) else null;
                if (media_mod.posterShown(player, node)) {
                    box.picture = try b.embeddedOf(node, "poster", false);
                } else if (player) |p| if (p.hasFilm()) {
                    box.picture = &p.film;
                };
                // In picture in picture (since 1.65): its poster, what
                // Chrome's interstitial shows blurred behind its message.
                if (player) |p| p.backdrop = if (p.pip) try b.embeddedOf(node, "poster", false) else null;
            } else if (tag == .input and box.field == .none and node.space == tree.NS_HTML) {
                // An image button: its picture (`src`); where that
                // cannot be had, the fallback content an `<img>` shows,
                // its text its `alt`, else its `value`, else "Submit",
                // as Chrome 158 shows it (since 1.56).
                box.picture = try b.imageButtonOf(node);
                if (box.picture == null) {
                    const says = tree.attributeValue(node, "alt") orelse tree.attributeValue(node, "value") orelse fields.submit_label;
                    const ms = missingOf(node, style, tree.attributeValue(node, "src") != null, b.settings.quirks, says);
                    if (ms.fallback) {
                        replaced = false;
                        missing = try b.fallbackHost(box, style, ms);
                    }
                }
            }
            // An element whose `content` is a picture alone shows it in
            // place of what it holds (CSS Content 3's §1.1).
            const g = style.generated;
            if (g.content == .list and g.content_count == 1 and g.content_items.?[0].kind == .url) {
                if (try b.contentPictureOf(style)) |had| {
                    box.picture = had.picture;
                    box.density = had.density;
                    replaced = true;
                }
            }
            if (replaced) {
                box.flags.replaced = true;
                // A picture is no part of a table: one of an internal
                // table display is inline, as browsers have it, and
                // goes into a cell.
                if (box.part != .none and box.part != .table) box.kind = .inline_block;
                box.part = .none;
                if (box.kind == .@"inline") box.kind = .inline_block;
            }
            box.flags.list_item = display.list_item and box.kind != .@"inline";
            // A permission element (`permission.zig`, since 1.77): an
            // inline block or a block of its own content, with no marker.
            if (permission_mod.kindOf(node) != null and box.part == .none and !box.flags.replaced) {
                if (box.kind == .@"inline") box.kind = .inline_block;
                box.flags.flow_root = true;
                box.flags.list_item = false;
                box.style = try permission_mod.boxStyle(b, style);
            }
            box.flags.root = parent == null;
            box.flags.hidden = style.text.visibility != .visible;
            // A multi-column container lays its content out in columns,
            // a flow root (CSS Multi-column Layout 1's 2) - a button's
            // content too.
            if (box_mod.multicolOf(style, box.kind) and box.part == .none and (box.field == .none or box.field == .button) and !box.flags.replaced) {
                box.flags.multicol = true;
                box.flags.flow_root = true;
            }
        }

        var into: *Box = if (made) |box| box else if (parent) |p| p.into else {
            // A root with no box of its own: nothing is drawn.
            return false;
        };
        // A table's element: its wrapper in the flow, the table box in
        // it, which holds what the element holds.
        var outer: ?*Box = made;
        if (made) |box| {
            if (box.part == .table) outer = try b.wrapperOf(box, box.kind);
        }
        if (outer) |box| {
            const parent_style: ?*const css.Style = if (parent) |p| p.style else null;
            placeOutOfFlow(box, style, parent_style, !to_viewport);
            if (made.? != box) layerFlags(made.?, style, false, true);
            // Reflected (`-webkit-box-reflect`): a stacking context, as
            // Blink has a box with a reflection (since 1.74).
            if (b.box_reflect and style.effects.box_reflect.direction != .none and box.kind != .@"inline") box.flags.stacking = true;
            // Its picture shown through `object-view-box` (since 1.77).
            // Read only where its css.library keeps it (a style of one
            // before 1.47 ends before it).
            box.view_box = b.object_view_box and !style.effects.object_view_box.none;
            // `content-visibility: auto` skips what it holds while it is
            // not near the view (CSS Contain 2's 4.1): where the page has
            // not shown it so.
            if (style.containment.content_visibility == .auto and box.part == .none and
                box_mod.containOf(box) & css.CSSCN_PAINT != 0)
            {
                box.flags.skipped = if (b.near) |n| n.get(node) == null else true;
            }
            const top_order: ?usize = if (parent != null) (if (b.top) |t| t.indexOf(node) else null) else null;
            if (top_order) |order| {
                try b.toTopLayer(box, node, order);
            } else if (parent) |p| {
                // A details's first summary before its content.
                if (p.content != null and p.summary == node) {
                    p.box.?.insertBefore(box, p.content.?);
                } else try b.attach(p.into, box);
                // `column-span: all` on a block in the flow of a
                // multi-column container: across its columns, a flow
                // root (CSS Multi-column Layout 1's 6.1). A fieldset's
                // rendered legend is above its columns, in no flow.
                if (style.columns.span_all and !box.flags.legend and box.kind == .block and box.out == .none and (box.part == .none or box.part == .wrapper)) {
                    // Through the blocks in its flow that begin no
                    // formatting context of their own, and hold no box
                    // positioned `fixed` (as Blink has it).
                    var up = box.parent;
                    while (up) |pb| : (up = pb.parent) {
                        if (pb.flags.multicol) {
                            box.flags.spanner = true;
                            box.flags.flow_root = true;
                            break;
                        }
                        if (pb.kind != .block or pb.out != .none or pb.flags.flow_root or pb.part != .none or pb.flags.replaced) break;
                        if (position_mod.holdsFixed(pb) or box_mod.containOf(pb) != 0) break;
                    }
                }
            } else b.root = box;
            if (parent != null and top_order == null) try b.placed(box);
        }
        // Its children are walked only where they make boxes: not those
        // of a replaced element, a `<br>`, an SVG or MathML root here,
        // nor those of a field that shows its own (`fieldContent`).
        const own_content = if (made) |box| !box.flags.replaced and fields.ownContent(box.field, node) else false;
        // An option in a list with a label shows its label.
        const label: ?[]const u8 = if (made != null and tag == .option and node.space == tree.NS_HTML) listLabel(node) else null;
        // A select whose list is open: its own look, and what it holds
        // walked into its list, in the top layer.
        const picker: ?*Box = if (made != null and made.?.field == .menu and b.forms != null and b.forms.?.picker == node) try b.pickerOf(node, style) else null;
        const permission: ?permission_mod.Kind = if (made) |box| (if (box.part == .none and !box.flags.replaced) permission_mod.kindOf(node) else null) else null;
        const walks_children = if (picker != null) true else if (made) |box| !(box.flags.replaced or box.kind == .line_break or box.kind == .text or own_content or label != null or permission != null) else true;
        if (picker) |list| {
            try b.fieldContent(made.?, node, style);
            made = list;
            into = list;
        }
        const base_parts: BaseParts = if (base_kind == .button) try b.baseSelectOf(node, style) else .{};

        // Its `::scroll-marker`, into the group of the scroll container
        // it is in (since 1.77).
        if (b.scroll_markers and parent != null) try scroll_boxes.markerOf(b, node, &element, made, depth);
        if (!walks_children) {
            if (own_content) try b.fieldContent(made.?, node, style);
            if (permission) |kind| try permission_mod.content(b, made.?, node, kind);
            if (label) |words| try b.labelled(made.?, node, style, words, depth);
            b.counters.leave(depth);
            b.counters.uncontain(depth);
            if (quotes_kept) |q| b.quote_depth = q;
            return false;
        }
        var opened = Open{ .node = node, .style = style, .box = made, .into = into, .depth = depth, .quotes_kept = quotes_kept, .loose = entered.loose };
        opened.base_select = base_kind;
        opened.select_button = base_parts.button;
        opened.picker = base_parts.picker;
        opened.picker_icon = base_parts.icon;
        opened.in_base_select = base_kind != .none or (parent != null and parent.?.in_base_select);
        // The colours its text is marked in: a style only where a rule
        // names `::selection` for it.
        const own_selection = s.vtable.styleOver(s.context, b.cascade, .selection, 0, style);
        const own_target = s.vtable.styleOver(s.context, b.cascade, .target_text, 0, style);
        opened.selection = own_selection orelse if (parent) |p| p.selection else null;
        opened.target_text = own_target orelse if (parent) |p| p.target_text else null;
        if (made != null and isContainer(made.?)) {
            try b.firstsOf(&opened, made.?);
        } else if (made == null or made.?.kind == .@"inline") {
            // What it holds may be on the first line in its style there.
            if (b.lineOfParent()) |parent_line| {
                opened.line = s.vtable.styleOver(s.context, b.cascade, null, 0, parent_line);
                if (made) |box| box.line = opened.line;
            }
        }
        if (made) |box| {
            b.box_depth += if (box.part == .table) 2 else 1;
            if (box.flags.list_item) try b.makeMarker(box, node, null);
            // Its fallbacks' styles, while it is the element entered last
            // (css.library 1.42's `StylePositionTry`, since 1.72).
            if (b.anchors and (box.out == .absolute or box.out == .fixed) and box.style.position.try_count > 0) try b.tryStyles(box);
            if (tag == .details and node.space == tree.NS_HTML and box.kind != .@"inline") try b.detailsContent(&opened, node);
        }
        // Its `::scroll-marker-group`, its columns' markers and its
        // `::scroll-button()`s (since 1.77).
        if (b.scroll_markers) try scroll_boxes.entered(b, &opened.scroll, node, &element, style, made, outer, parent == null);
        // Its bars' parts' styles: a scroll container's, the root's and
        // the body's - the viewport's (since 1.79).
        if (b.scrollbar_parts) if (made) |box| {
            const body_of: ?*Box = if (parent != null and b.open.len == 1 and tag == .body and node.space == tree.NS_HTML) b.open.items()[0].box else null;
            const own = try custom_bars.entered(b, &element, box, parent == null, body_of);
            if (b.record) |r| {
                r.bars_asked = box.flags.scrolls or parent == null or body_of != null;
                r.bars = own;
            }
        };
        // Its pseudo-elements' styles, on the first line too, while it is
        // the element the cascade entered last.
        const before = s.vtable.stylePseudo(s.context, b.cascade, .before);
        const before_line = if (before != null and opened.line != null) s.vtable.styleOver(s.context, b.cascade, .before, 0, opened.line.?) else null;
        opened.after = s.vtable.stylePseudo(s.context, b.cascade, .after);
        opened.after_marker = b.afterMarkerOf(opened.after);
        if (b.record) |r| {
            r.pseudos = true;
            r.before = before;
            r.after = opened.after;
            r.selection = own_selection;
            r.target_text = own_target;
            r.container = opened.container;
            r.own_firsts = opened.own_line or opened.own_letter;
            r.line = opened.line != null;
        }
        if (opened.after != null and opened.line != null) opened.after_line = s.vtable.styleOver(s.context, b.cascade, .after, 0, opened.line.?);
        try b.open.append(b.memory, opened);
        // An option in a select of `appearance: base-select`: its
        // `::checkmark` first, before its `::before` (since 1.77).
        if (made != null and opened.in_base_select and tag == .option and node.space == tree.NS_HTML) {
            if (s.vtable.stylePseudo(s.context, b.cascade, .checkmark)) |st| try b.generate(into, node, st, null, .checkmark, depth);
        }
        if (before) |st| try b.generate(into, node, st, before_line, .before, depth);
        // A select shown as its button with no `<button>` of its own: its
        // chosen option's label.
        if (base_kind == .button and opened.select_button == null) try b.selectLabel(made.?, node, style);
        // A details's content after its `::before`; a group of options
        // in a list its label first.
        if (opened.content) |c| {
            if (c.style.box.display.box != .none) {
                into.append(c);
                try b.placed(c);
            }
        }
        if (tag == .optgroup and node.space == tree.NS_HTML and (inList(node) or b.pickerHolds(node))) try b.groupLabel(into, node, style, opened.in_base_select);
        // An `<img>`'s fallback content, between its `::before` and its
        // `::after`.
        if (missing) |ms| try b.fallbackOf(into, node, style, ms);
        return true;
    }

    /// The box of an `<img>` shown by its fallback content (`Missing`)
    /// made a block of its own: inline, an atomic box, sized by what it
    /// holds where it is not shown as a replaced element. `ms` back.
    fn fallbackHost(b: *Builder, box: *Box, style: *const css.Style, ms: Missing) Error!Missing {
        if (box.kind == .@"inline") {
            box.kind = .inline_block;
            if (!ms.frame) box.style = try b.unsized(style);
        }
        box.flags.flow_root = true;
        return ms;
    }

    /// What an `<img>` whose picture cannot be had shows (`Missing`),
    /// put into `host`, its box, as Blink's shadow tree of it holds it:
    /// in a frame of the size the page gives it where it is shown as a
    /// replaced element, the icon of a broken picture floated to its
    /// start, then its text.
    fn fallbackOf(b: *Builder, host: *Box, node: *const Node, style: *const css.Style, ms: Missing) Error!void {
        var holder = host;
        if (ms.frame) {
            const frame = try b.newBox(.block, null, try b.frameStyle(style, ms.border));
            frame.flags.flow_root = true;
            host.append(frame);
            holder = frame;
        }
        if (ms.icon) {
            const icon_style = try b.iconStyle(style);
            const icon = try b.newBox(.block, null, icon_style);
            icon.flags.replaced = true;
            icon.picture = if (b.pictures) |p| try p.find(broken_icon, null) else null;
            placeOutOfFlow(icon, icon_style, style, true);
            holder.append(icon);
        }
        if (ms.text) |words| {
            const run = try b.newBox(.text, node, style);
            run.flags.anonymous = true;
            run.pseudo = .alt;
            run.text = words;
            if (holder == host) {
                run.line = b.lineOfParent();
                try b.addRun(host, run, run.line orelse style);
            } else holder.append(run);
        }
        if (holder != host) try b.finish(holder);
    }

    /// `style` with no `width`, `height` or `aspect-ratio`: an inline
    /// `<img>`'s, shown by its fallback content as an element that is
    /// not replaced (Blink's `AdjustHostStyle`).
    fn unsized(b: *Builder, style: *const css.Style) Error!*const css.Style {
        const own = b.pool.create(css.Style) orelse return error.OutOfMemory;
        const sizes = b.pool.create(css.Box) orelse return error.OutOfMemory;
        sizes.* = style.box.*;
        sizes.width = .{};
        sizes.height = .{};
        sizes.aspect_ratio = .{};
        own.* = style.*;
        own.box = sizes;
        return own;
    }

    /// `style` as a checkbox or a radio button the system draws has it
    /// (`fields.drawnCheck`): its padding none, its borders - their
    /// widths, styles, colours, corners and picture - as no style sets
    /// them, whatever the page gives it, as Blink's
    /// `LayoutTheme::AdjustCheckboxStyle` resets them. Its box's style:
    /// what every part of the layout reads its edges from, and what it
    /// is drawn and hit in. One for each style the cascade gave, kept by
    /// it in `themed` where there is one (since 1.57).
    pub fn checkStyle(b: *Builder, style: *const css.Style) Error!*const css.Style {
        if (b.themed) |t| if (t.get(style)) |made| return made.*;
        const own = b.pool.create(css.Style) orelse return error.OutOfMemory;
        const edges = b.pool.create(css.Edges) orelse return error.OutOfMemory;
        edges.* = .{ .margin = style.edges.margin };
        own.* = style.*;
        own.edges = edges;
        if (style.effects.border_image.source.kind != .none) {
            const effects = b.pool.create(css.Effects) orelse return error.OutOfMemory;
            effects.* = style.effects.*;
            effects.border_image = .{};
            own.effects = effects;
        }
        if (b.themed) |t| try t.put(b.memory, style, own);
        return own;
    }

    /// The style of the frame an `<img>` shown as a replaced element
    /// without its picture holds what it shows in (Blink's
    /// `alttext-container`): a flow root as wide and high as the page
    /// makes the `<img>`, which cuts off what it holds; with a border and
    /// a padding of a pixel within those, the border silver, where
    /// `border` (`Missing.border`).
    fn frameStyle(b: *Builder, host: *const css.Style, border: bool) Error!*const css.Style {
        const own = b.pool.create(css.Style) orelse return error.OutOfMemory;
        own.* = (try b.plainStyle(host, 0)).*;
        const sizes = b.pool.create(css.Box) orelse return error.OutOfMemory;
        sizes.* = .{
            .display = .{ .outside = .block, .inside = .flow_root },
            .box_sizing = if (border) .border_box else .content_box,
            .width = host.box.width,
            .height = host.box.height,
            .max_width = host.box.max_width,
            .max_height = host.box.max_height,
            .overflow_x = .hidden,
            .overflow_y = .hidden,
            // Its `<img>`'s effective zoom (`box_mod.zoomOf`, 1.66).
            .effective_zoom = box_mod.zoomOf(host),
        };
        own.box = sizes;
        if (border) {
            const edges = b.pool.create(css.Edges) orelse return error.OutOfMemory;
            edges.* = .{};
            const silver = css.Colour{ .argb = 0xFFC0C0C0, .c = .{ 192.0 / 255.0, 192.0 / 255.0, 192.0 / 255.0 } };
            for (0..4) |side| {
                edges.border_width[side] = 1;
                edges.border_style[side] = .solid;
                edges.border_color[side] = silver;
                edges.padding[side] = .{ .px = 1 };
            }
            own.edges = edges;
        }
        return own;
    }

    /// The style of the icon of a broken picture an `<img>` without its
    /// picture shows: 16 pixels square, floated to the start of the
    /// line, as Blink's `alttext-image` is.
    fn iconStyle(b: *Builder, host: *const css.Style) Error!*const css.Style {
        const own = b.pool.create(css.Style) orelse return error.OutOfMemory;
        own.* = (try b.plainStyle(host, 0)).*;
        const sixteen = css.Size{ .kind = .length_percentage, .value = .{ .px = 16 } };
        const sizes = b.pool.create(css.Box) orelse return error.OutOfMemory;
        sizes.* = .{ .display = .{ .outside = .block, .inside = .flow_root }, .width = sixteen, .height = sixteen, .effective_zoom = box_mod.zoomOf(host) };
        own.box = sizes;
        const lay = b.pool.create(css.Layout) orelse return error.OutOfMemory;
        lay.* = own.layout.*;
        lay.float = .inline_start;
        own.layout = lay;
        return own;
    }

    /// The style of what goes into the element entered last on the first
    /// formatted line, where that may be there: its parent's style there.
    fn lineOfParent(b: *const Builder) ?*const css.Style {
        if (b.open.len == 0) return null;
        const top = &b.open.items()[b.open.len - 1];
        const ln = top.line orelse return null;
        const at = b.containerAt(b.open.len - 1) orelse return null;
        return if (b.open.items()[at].first_run) ln else null;
    }

    /// The block container an open element puts its lines into: itself,
    /// or the nearest one it is in.
    fn containerAt(b: *const Builder, index: usize) ?usize {
        var i = index + 1;
        while (i > 0) {
            i -= 1;
            if (b.open.items()[i].container) return i;
        }
        return null;
    }

    /// The block container a continuing one's first line is of: the one
    /// it is in.
    fn outerOf(b: *const Builder, index: usize) ?usize {
        if (!b.open.items()[index].continues or index == 0) return null;
        return b.containerAt(index - 1);
    }

    /// How many levels above the element the cascade entered last the
    /// open element `index` is.
    fn upTo(b: *const Builder, index: usize) u32 {
        return @intCast(b.entered - 1 - index);
    }

    /// A block container entered: its first formatted line's style - the
    /// `::first-line` of each block whose first line is its, the
    /// outermost first, then its own -, and whether its first letter is
    /// to be found.
    fn firstsOf(b: *Builder, opened: *Open, box: *Box) Error!void {
        const s = b.styler;
        opened.container = true;
        opened.line_open = true;
        opened.first_run = true;
        const own_line = s.vtable.styleOver(s.context, b.cascade, .first_line, 0, opened.style);
        opened.own_line = own_line != null;
        opened.own_letter = s.vtable.styleOver(s.context, b.cascade, .first_letter, 0, opened.style) != null;
        const outer: ?usize = if (b.open.len > 0) b.containerAt(b.open.len - 1) else null;
        // A `<foreignObject>`'s first line is its own: it is in an
        // `<svg>`, a picture on the line of the block it is in. A float's
        // and one placed out of the flow too: what ends their first
        // lines ends no other (since 1.78).
        if (box.kind == .block and box.part == .none and box.foreign == null and box.out == .none and outer != null and b.open.items()[outer.?].line_open) opened.continues = true;
        var chain: [max_depth]usize = undefined;
        var n: usize = 0;
        if (opened.continues) {
            var at = outer;
            while (at) |i| {
                if (n == chain.len) break;
                chain[n] = i;
                n += 1;
                at = b.outerOf(i);
            }
        }
        var line: ?*const css.Style = null;
        var base = opened.style;
        var k = n;
        while (k > 0) {
            k -= 1;
            const i = chain[k];
            if (!b.open.items()[i].own_line) continue;
            if (s.vtable.styleOver(s.context, b.cascade, .first_line, b.upTo(i), base)) |over| {
                base = over;
                line = over;
            }
        }
        if (own_line) |own| {
            line = if (line == null) own else s.vtable.styleOver(s.context, b.cascade, .first_line, 0, base) orelse line;
        }
        opened.line = line;
        box.line = line;
        box.flags.first_line_rules = own_line != null;
        box.flags.continues_line = opened.continues;
        opened.letter = opened.own_letter or (opened.continues and b.open.items()[outer.?].letter);
    }

    /// A box put into the element entered last's content: a block after
    /// the first line was made ends the run that line is in; an inline
    /// block, a picture or a forced break makes the line, and takes the
    /// place of a first letter.
    pub fn placed(b: *Builder, box: *Box) Error!void {
        if (b.open.len == 0 or b.aside) return;
        if (box.out != .none) return;
        const at = b.containerAt(b.open.len - 1) orelse return;
        // In an inline-level flex, grid or table container: that one on
        // the line is what its block's first line knows of (since 1.78).
        var up = b.open.len;
        while (up > at + 1) {
            up -= 1;
            // A table's element: its wrapper is on the line.
            if (b.open.items()[up].box) |ob| if ((if (ob.part == .table) ob.parent orelse ob else ob).kind == .inline_block) return;
        }
        const c = &b.open.items()[at];
        if ((box.part != .none or box_mod.holdsItems(box)) and box.kind != .inline_block) {
            // A table, or a part of one, a flex or grid container: no first line
            // or letter of the block it is in goes into it or past it. An
            // inline-level one is an inline block on the line: the text
            // after it still the first line's, as Chrome 159 has it.
            c.first_run = false;
            b.endLetter(at);
            b.formLine(at);
            return;
        }
        switch (box.kind) {
            .block => {
                if (!c.line_open) c.first_run = false;
                // Nothing of a first letter's search goes past a block.
                if (b.punctuation != null) b.endLetter(at);
            },
            .inline_block, .line_break => {
                b.endLetter(at);
                b.formLine(at);
            },
            else => {},
        }
    }

    /// The first formatted line of the block container `index` made, and
    /// of those whose first line is its.
    fn formLine(b: *Builder, index: usize) void {
        var at: ?usize = index;
        while (at) |i| {
            b.open.items()[i].line_open = false;
            at = b.outerOf(i);
        }
    }

    /// The search for the first letter of the block container `index`
    /// and of those whose first line is its ended: found, or not to be.
    fn endLetter(b: *Builder, index: usize) void {
        var at: ?usize = index;
        while (at) |i| {
            b.open.items()[i].letter = false;
            at = b.outerOf(i);
        }
        b.punctuation = null;
        b.letter_state = .not_started;
    }

    /// The block whose `::first-letter` a letter in the block container
    /// `index`'s first line takes: of the blocks whose first line that
    /// is, the innermost with rules for it, its letter still to be
    /// found. Null for none.
    fn letterBlock(b: *const Builder, index: usize) ?usize {
        var at: ?usize = index;
        while (at) |i| {
            const o = &b.open.items()[i];
            if (o.own_letter) return if (o.letter) i else null;
            at = b.outerOf(i);
        }
        return null;
    }

    /// A run of text put into `into`, the content of the element entered
    /// last - or of its `::before` or `::after` -: it makes the first
    /// line where it shows anything, and its first letter is taken where
    /// that is to be found. `base` is what the letter inherits from: the
    /// style of what the run is in, on the first line.
    fn addRun(b: *Builder, into: *Box, run: *Box, base: *const css.Style) Error!void {
        try b.attach(into, run);
        if (b.open.len == 0 or b.aside) return;
        const at = b.containerAt(b.open.len - 1) orelse return;
        const shows = showsText(run);
        if (b.letterBlock(at)) |block| {
            const words = run.text[run.text_from..];
            const length = firstLetterLength(b.unicode_base, words, preservesBreaks(run.style), &b.letter_state);
            if (length > 0 and b.letter_state == .started) {
                // Punctuation alone so far: its letter may be in the next
                // text.
                if (b.punctuation == null) b.punctuation = .{ .run = run, .base = base };
            } else if (length > 0) {
                const p = b.punctuation;
                b.endLetter(at);
                if (p) |found| try b.makeLetter(found.run, found.base, block) else try b.makeLetter(run, base, block);
            } else if (b.letter_state == .finished) {
                b.endLetter(at);
            }
        }
        if (shows) b.formLine(at);
    }

    /// A run's first letter taken into a box of its own, styled by the
    /// `::first-letter` of the open block `block` over `base`.
    fn makeLetter(b: *Builder, run: *Box, base: *const css.Style, block: usize) Error!void {
        const s = b.styler;
        const style = s.vtable.styleOver(s.context, b.cascade, .first_letter, b.upTo(block), base) orelse return;
        var state: LetterState = .not_started;
        const length = firstLetterLength(b.unicode_base, run.text[run.text_from..], preservesBreaks(run.style), &state);
        if (length == 0) return;
        const end: u32 = run.text_from + @as(u32, @intCast(length));
        // One of `initial-letter` an initial letter (since 1.72): an
        // inline block of its own - its text in a font of the size
        // `line.sizeLetter` gives it once its paragraph is known -, as
        // Blink makes only a `::first-letter` one (`IsInitialLetterBox`).
        const initial = b.initial_letter and style.layout.initial_letter.size >= 1 and style.layout.float == .none;
        // A floated one a block, out of the flow, its text its line, as
        // Blink floats it (CSS Pseudo 4's 2.3.1; since 1.78).
        const floated = !initial and style.layout.float != .none;
        const kind: box_mod.Kind = if (initial) .inline_block else if (floated) .block else .@"inline";
        const box = try b.newBox(kind, b.open.items()[block].node, style);
        box.pseudo = .first_letter;
        // The initial letter's text is its one line.
        if (initial or floated) box.flags.lines = true;
        if (floated) {
            placeOutOfFlow(box, style, b.open.items()[block].style, true);
        } else {
            // A stacking context of its own where its style makes one:
            // less opaque, say (CSS Pseudo 4's 3.6 lets it have
            // `opacity`).
            layerFlags(box, style, false, false);
        }
        const letter = try b.newBox(.text, run.node, if (initial) try b.letterTextStyle(style) else style);
        letter.flags.anonymous = true;
        letter.pseudo = run.pseudo;
        letter.selection = run.selection;
        letter.target_text = run.target_text;
        letter.text = run.text[0..end];
        letter.text_from = run.text_from;
        box.append(letter);
        run.text_from = end;
        insertBefore(run, box);
    }

    /// The style an initial letter's text is drawn in (since 1.72): its
    /// box's, in a font of its own whose size is not known yet - less
    /// than 0 until `line.sizeLetter` sizes it -, standing on the
    /// baseline, as Blink's `StyleForInitialLetterText` makes it.
    fn letterTextStyle(b: *Builder, style: *const css.Style) Error!*const css.Style {
        const own = b.pool.create(css.Style) orelse return error.OutOfMemory;
        const font = b.pool.create(css.Font) orelse return error.OutOfMemory;
        const boxed = b.pool.create(css.Box) orelse return error.OutOfMemory;
        own.* = style.*;
        font.* = style.font.*;
        font.size = -1;
        boxed.* = style.box.*;
        boxed.vertical_align = .{};
        own.font = font;
        own.box = boxed;
        return own;
    }

    /// The element last entered left: its `::after` made, its block's
    /// children put in order.
    fn leave(b: *Builder) Error!void {
        const s = b.styler;
        const index = b.open.len - 1;
        // A select of `appearance: base-select` shown as its button: its
        // picker after what its button holds - in the flow where it is
        // not open -, its `::picker-icon` after its `::after` (since
        // 1.77).
        const icon: ?*const css.Style = if (b.open.items()[index].base_select == .button) try b.leaveBaseSelect(index) else null;
        // Its `::after` while it is open still: in its style on the first
        // line where what it holds may be there.
        if (b.open.items()[index].after) |after| {
            const o = b.open.items()[index];
            const on_first = if (b.containerAt(index)) |i| b.open.items()[i].first_run else false;
            // A details's after its content.
            const after_into = if (o.content != null) o.box.? else o.into;
            b.after_marker = o.after_marker;
            b.after_marker_given = true;
            defer b.after_marker_given = false;
            try b.generate(after_into, o.node, after, if (on_first) o.after_line else null, .after, o.depth);
        }
        if (icon) |st| {
            const o = b.open.items()[index];
            try b.generate(o.box.?, o.node, st, null, .picker_icon, o.depth);
        }
        const top = b.open.pop().?;
        if (top.content) |c| {
            if (!top.content_shown) {
                c.first = null;
                c.last = null;
            }
            try b.finish(c);
        }
        // A block whose first line was the one of the block it is in, and
        // made it: what comes after it is past that line.
        // One that made no line - empty, or only blocks without lines -
        // leaves the block it is in without a first formatted line, as
        // CSS Pseudo 4 §2.2 and Chrome have it: no first line or letter
        // of it comes after (since 1.78).
        if (top.continues and b.open.len > 0) {
            if (b.containerAt(b.open.len - 1)) |i| {
                b.open.items()[i].first_run = false;
                if (top.line_open) {
                    b.endLetter(i);
                    b.formLine(i);
                }
            }
        }
        s.vtable.leave(s.context, b.cascade);
        b.entered -= 1;
        if (top.style.box.display.box == .contents) b.counters.leaveContents(top.depth) else b.counters.leave(top.depth);
        b.counters.uncontain(top.depth);
        if (top.quotes_kept) |q| b.quote_depth = q;
        // Its scroll buttons after it, then its marker group where it is
        // `after` (since 1.77).
        if (top.scroll.any()) try scroll_boxes.left(b, &top.scroll, top.node, top.depth, top.box, if (b.open.len > 0) b.open.items()[b.open.len - 1].into else null);
        if (top.box) |box| {
            b.box_depth -= if (box.part == .table) 2 else 1;
            // The top layer last in the root's box.
            if (b.open.len == 0) {
                if (b.root) |root| try b.attachTops(root);
            }
            // Ruby (`ruby.zig`): a base or an annotation out of a ruby
            // gets one as its parent is left; a ruby's content is put in
            // pairs.
            if (ruby.isOrphan(box)) box.parent.?.flags.ruby_orphans = true;
            if (box.kind == .block or box.kind == .inline_block) {
                try b.rubyOf(box);
                try b.finish(box);
                if (box.part == .table) try b.finish(box.parent.?);
            } else if (box.kind == .@"inline") {
                try b.wrapTables(box, .inline_block);
                try b.rubyOf(box);
            }
        }
    }

    /// The ruby in a box being left (`ruby.zig`): anonymous rubies around
    /// the bases and annotations out of a ruby in it, its pairs where it
    /// is a ruby container.
    fn rubyOf(b: *Builder, box: *Box) Error!void {
        if (box.flags.ruby_orphans) try ruby.adopt(b.memory, b.pool, box);
        if (ruby.isContainer(box)) try ruby.form(b.memory, b.pool, box);
    }

    /// A box of the top layer (`top.zig`) kept for the root's box, not
    /// put where its element is: out of the flow whatever its `position`
    /// - against the page where it is not `fixed` -, a stacking context
    /// of its own; its `::backdrop` made before it, `fixed` over the
    /// viewport (CSS Position 4's 3.1).
    fn toTopLayer(b: *Builder, box: *Box, node: *const Node, order: usize) Error!void {
        if (!box.out.absolutely()) {
            box.out = .absolute;
            box.flags.flow_root = true;
            if (box.kind == .inline_block or box.kind == .@"inline") box.kind = .block;
        }
        box.flags.positioned = true;
        box.flags.stacking = true;
        box.flags.top_layer = true;
        var backdrop: ?*Box = null;
        const s = b.styler;
        if (s.vtable.stylePseudo(s.context, b.cascade, .backdrop)) |st| {
            if (st.box.display.box != .none) {
                const d = try b.newBox(.block, node, st);
                d.pseudo = .backdrop;
                placeOutOfFlow(d, st, box.style, true);
                if (!d.out.absolutely()) d.out = .fixed;
                d.flags.flow_root = true;
                d.flags.positioned = true;
                d.flags.stacking = true;
                d.flags.top_layer = true;
                backdrop = d;
            }
        }
        try b.tops.append(b.memory, .{ .box = box, .backdrop = backdrop, .order = order });
    }

    /// An open select's list (`Pseudo.picker`): a box of the library's
    /// own, as a browser's list is no box of the page's, under the
    /// select - at least as wide, at most twenty lines high, scrolled
    /// past that -, in the system's `Field` with a grey frame, above all
    /// the page.
    fn pickerOf(b: *Builder, node: *const Node, select: *const css.Style) Error!*Box {
        const style: *css.Style = @constCast(try b.plainStyle(select, 0));
        const place = b.picker_place orelse [3]i32{ 0, 0, 0 };
        const px = struct {
            fn of(v: f32) css.Size {
                return .{ .kind = .length_percentage, .value = .{ .px = v } };
            }
        }.of;
        const unit: f32 = @floatFromInt(seam.unit);
        const lines: f32 = @max(1, select.font.size * 1.2 + 1) * 20 + 2;
        const box = b.pool.create(css.Box) orelse return error.OutOfMemory;
        box.* = .{
            .display = .{ .outside = .block },
            .box_sizing = .border_box,
            .min_width = px(@as(f32, @floatFromInt(place[2])) / unit),
            .max_height = px(lines),
            .overflow_x = .hidden,
            .overflow_y = .auto,
            .effective_zoom = box_mod.zoomOf(select),
        };
        style.box = box;
        const grey = css.Colour{ .argb = 0xFF767676 };
        const edges = b.pool.create(css.Edges) orelse return error.OutOfMemory;
        edges.* = .{
            .border_width = .{ 1, 1, 1, 1 },
            .border_style = .{ .solid, .solid, .solid, .solid },
            .border_color = .{ grey, grey, grey, grey },
        };
        style.edges = edges;
        const position = b.pool.create(css.Position) orelse return error.OutOfMemory;
        position.* = .{ .inset = .{ px(@as(f32, @floatFromInt(place[1])) / unit), .{}, .{}, px(@as(f32, @floatFromInt(place[0])) / unit) } };
        style.position = position;
        const layout = b.pool.create(css.Layout) orelse return error.OutOfMemory;
        layout.* = .{ .position = .absolute };
        style.layout = layout;
        const s = b.styler;
        const background = b.pool.create(css.Background) orelse return error.OutOfMemory;
        background.* = .{ .color = .{ .argb = s.vtable.systemColour(s.context, b.cascade, select, .field) } };
        style.background = background;
        const list = try b.newBox(.block, node, style);
        list.pseudo = .picker;
        layerFlags(list, style, false, true);
        list.out = .absolute;
        list.flags.flow_root = true;
        list.flags.stacking = true;
        list.flags.top_layer = true;
        try b.tops.append(b.memory, .{ .box = list, .backdrop = null, .order = std.math.maxInt(usize) });
        return list;
    }

    /// A select of `appearance: base-select` shown as its button, as it
    /// is entered (since 1.77): its first child `<button>`, its
    /// `::picker-icon`'s style, and its picker's box - while it is open
    /// the system's list where its `::picker(select)` is not of
    /// `base-select`, else that pseudo-element's box, under the select in
    /// the top layer (anchored as Chrome's `position-area: block-end
    /// span-inline-end`, at least as wide); closed, its box where a rule
    /// shows it, put in the select's flow as it is left.
    fn baseSelectOf(b: *Builder, node: *const Node, select: *const css.Style) Error!BaseParts {
        const s = b.styler;
        var parts = BaseParts{ .button = selectButton(node) };
        parts.icon = s.vtable.stylePseudo(s.context, b.cascade, .picker_icon);
        const open = b.forms != null and b.forms.?.picker == node;
        const own = s.vtable.stylePseudo(s.context, b.cascade, .picker_select) orelse return parts;
        if (open and own.ui.appearance != .base_select) {
            parts.picker = try b.pickerOf(node, select);
            return parts;
        }
        if (own.box.display.box == .none or own.box.display.box == .contents) return parts;
        const style = if (open) try b.openPickerStyle(own) else own;
        const list = try b.newBox(kindOf(style.box.display), node, style);
        list.pseudo = .picker_select;
        list.zoom = box_mod.zoomOf(style);
        if (list.kind == .@"inline") list.kind = .inline_block;
        list.flags.flow_root = true;
        list.flags.hidden = style.text.visibility != .visible;
        if (open) {
            layerFlags(list, style, false, true);
            list.out = .absolute;
            list.flags.stacking = true;
            list.flags.top_layer = true;
            try b.tops.append(b.memory, .{ .box = list, .backdrop = null, .order = std.math.maxInt(usize) });
        } else placeOutOfFlow(list, style, select, true);
        parts.picker = list;
        return parts;
    }

    /// An open picker's style: its own, placed under its select
    /// (`picker_place`) - its block-end side, from its inline-start -
    /// and at least as wide as it (`anchor-size(self-inline)`).
    fn openPickerStyle(b: *Builder, own: *const css.Style) Error!*const css.Style {
        const place = b.picker_place orelse [3]i32{ 0, 0, 0 };
        const unit: f32 = @floatFromInt(seam.unit);
        const px = struct {
            fn of(v: f32) css.Size {
                return .{ .kind = .length_percentage, .value = .{ .px = v } };
            }
        }.of;
        const style = b.pool.create(css.Style) orelse return error.OutOfMemory;
        style.* = own.*;
        const box = b.pool.create(css.Box) orelse return error.OutOfMemory;
        box.* = own.box.*;
        const wide = @as(f32, @floatFromInt(place[2])) / unit;
        if (box.min_width.kind != .length_percentage or box.min_width.value.px < wide) box.min_width = px(wide);
        style.box = box;
        const position = b.pool.create(css.Position) orelse return error.OutOfMemory;
        position.* = own.position.*;
        position.inset = .{ px(@as(f32, @floatFromInt(place[1])) / unit), .{}, .{}, px(@as(f32, @floatFromInt(place[0])) / unit) };
        style.position = position;
        const layout = b.pool.create(css.Layout) orelse return error.OutOfMemory;
        layout.* = own.layout.*;
        layout.position = .absolute;
        style.layout = layout;
        return style;
    }

    /// A select shown as its button with no `<button>` of its own: its
    /// chosen option's label, in its style, as Chrome's fallback shows it
    /// (none for none).
    fn selectLabel(b: *Builder, box: *Box, node: *const Node, style: *const css.Style) Error!void {
        const len = fields.shown(b.forms, node, .menu, "", null);
        if (len == 0) return;
        const room = b.pool.alloc(u8, len) orelse return error.OutOfMemory;
        _ = fields.shown(b.forms, node, .menu, "", room);
        const run = try b.newBox(.text, node, style);
        run.flags.anonymous = true;
        run.pseudo = .value;
        run.text = room;
        try b.addRun(box, run, style);
    }

    /// A select shown as its button being left: what it holds goes
    /// into its box again, its picker into that where it is in the
    /// flow; its `::picker-icon`'s style back.
    fn leaveBaseSelect(b: *Builder, index: usize) Error!?*const css.Style {
        const o = &b.open.items()[index];
        const box = o.box orelse return null;
        o.into = box;
        if (o.picker) |list| {
            if (list.pseudo == .picker_select) {
                if (!list.flags.top_layer) {
                    try b.attach(box, list);
                    try b.placed(list);
                }
                try b.finish(list);
            } else try b.finish(list);
        }
        return b.open.items()[index].picker_icon;
    }

    /// Whether `group` is in a select whose list is open.
    fn pickerHolds(b: *const Builder, group: *const Node) bool {
        const f = b.forms orelse return false;
        const select = fields.groupSelect(group) orelse return false;
        return f.picker == select;
    }

    /// The top layer's boxes put last into the root's, in the order they
    /// were shown.
    fn attachTops(b: *Builder, root: *Box) Error!void {
        std.sort.insertion(TopBox, b.tops.items(), {}, struct {
            fn less(_: void, x: TopBox, y: TopBox) bool {
                return x.order < y.order;
            }
        }.less);
        for (b.tops.items()) |t| {
            if (t.backdrop) |d| root.append(d);
            root.append(t.box);
        }
        b.tops.clear();
    }

    /// An `<img>`'s picture, the one its `srcset` and `src` and the
    /// `<source>`s of its `<picture>` choose (`sources.zig`), its density
    /// put in `box`; null where they name none or it cannot be had.
    /// Drawn as in a dark colour scheme where `style`'s used one is
    /// (since 1.74), as Chrome draws an SVG image there.
    fn pictureOf(b: *Builder, node: *const Node, box: *Box, style: *const css.Style) Error!?*const pictures_mod.Picture {
        const p = b.pictures orelse return null;
        const choice = sources.ofImage(node, .{ .width = b.settings.width, .styler = b.styler, .cascade = b.cascade }) orelse return null;
        box.density = choice.density;
        const scheme = style.text.color_scheme;
        return p.findSchemed(choice.address, null, scheme.dark and (!scheme.light or b.settings.dark));
    }

    /// What CSS's units of the page are worth in the attributes of the
    /// `<svg>` `node` (`inline_svg.Units`, since 1.64): of the root
    /// element's style - `root_style`, else as `records` has it - and
    /// the viewport; since 1.65 each's font in the families of its
    /// language's script, as Chrome has it (`langfont.zig`).
    pub fn svgUnits(b: *const Builder, node: *const Node) inline_svg.Units {
        var top = node;
        while (top.parent) |p| {
            if (p.kind != tree.ELEMENT) break;
            top = p;
        }
        const root: ?*const css.Style = if (b.root_style) |r| r else if (b.records) |records| (if (records.get(top)) |rec| rec.style else null) else null;
        var scripts: [2]langfont.Script = .{ .none, .none };
        if (b.lang_fonts) |c| {
            scripts[0] = c.scriptAt(b.memory, top) catch .none;
            scripts[1] = c.scriptAt(b.memory, node) catch .none;
        }
        return inline_svg.Units.of(root, .{ b.settings.width, b.settings.height }, b.settings.font_hook, scripts);
    }

    /// An `<svg>`'s picture: what it holds styled in the page's cascade
    /// while it is the element entered, written out as an SVG file
    /// (`inline_svg.Svg`) and made from its `data:` address; null without
    /// the picture seam, or where the picture cannot be made. `marks` are
    /// its marks for `:has()`, `order` its place in the walk, `depth` how
    /// deep it is among the elements.
    ///
    /// A `<foreignObject>` it draws (since 1.59) gets a box of its own, a
    /// child of `into`, the svg's box, and what it holds is made into
    /// boxes in that by the walk that makes any element's
    /// (`foreignOf`); the file is written with it empty, and the svg's
    /// box draws the stretches of its graphics between them
    /// (`Box.svg_items`). Without `into` none is made: null where it
    /// draws one. A restyle walks such an svg itself (`restyle.zig`,
    /// since 1.61).
    pub fn inlineSvgOf(b: *Builder, node: *const Node, style: *const css.Style, marks: ?[*]u32, order: u32, into: ?*Box, depth: u32, zoom: f32) Error!?*const pictures_mod.Picture {
        const s = b.styler;
        var svg = try inline_svg.Svg.init(b.memory, node, style, b.settings.languages, zoom);
        defer svg.deinit();
        svg.ids = b.svg_ids;
        svg.out.external = if (b.svg_ids) |i| i.external else null;
        svg.out.units = b.svgUnits(node);
        svg.out.geometry = b.svg_geometry;
        var w = try walk.Walk.initUnder(b.memory, node);
        defer w.deinit();
        w.with_text = true;
        // The elements open, the root's style first; their declarations
        // kept until they are left.
        var styles: List(Styled) = .{};
        defer {
            for (styles.items()[1..]) |st| b.drop(st);
            styles.deinit(b.memory);
        }
        try styles.append(b.memory, .{ .style = style });
        // The boxes of the foreignObjects it draws, in the order met.
        var foreigns: List(*Box) = .{};
        defer foreigns.deinit(b.memory);
        // Each element's place in the walk from the root's.
        var at: usize = 1;
        while (try w.next()) |event| switch (event) {
            .enter_shadow, .leave_shadow => {},
            .enter => |e| {
                const element_marks: ?[*]u32 = if (marks) |m| m + at * b.mark_words else null;
                const here = at;
                at += 1;
                if (!svg.admits(e.node)) {
                    w.skipChildren();
                    // Counted in the flat tree, as the walk of the marks
                    // counted it: a host in a <foreignObject> holds its
                    // shadow tree's elements.
                    at += try walk.countFlat(b.memory, e.node) - 1;
                    continue;
                }
                var element: css.Element = undefined;
                // Its declarations those the walk that looked ahead kept,
                // not parsed again (since 1.79, whose geometry hints most
                // shapes have); styled in this walk.
                const kept_order = order +| @as(u32, @intCast(here));
                const st = try b.styledKept(e.node, e.place, element_marks, kept_order, b.keptAt(kept_order), true, &element, if (b.open.len > 0) b.open.items()[b.open.len - 1].style else null);
                b.entered += 1;
                // Its animations run, as Chrome 159 runs them, a frame
                // writing its svg's file again (`Page.frame`, since 1.62);
                // its transitions too (since 1.64), started where a state
                // changed it - the page styled again whole, its styles
                // before kept, or a restyle's (`svg_states`).
                if (b.describer.motions) |ms| {
                    const changed = b.svg_states or (b.transitions and b.old_records != null);
                    const started = ms.styledInSvg(b.memory, b.styler, b.cascade, e.node, &element, st.style, b.describer.time, changed) catch |err| {
                        b.drop(st);
                        return err;
                    };
                    if (started) b.motion_started = true;
                }
                // Its geometry, for a clip or a `url()` that names it
                // (`svg_clip.Shapes`, since 1.79).
                if (b.svg_geometry) if (b.svg_ids) |ids| if (ids.memory) |memory| {
                    ids.shapes.keep(memory, e.node, st.style) catch |err| {
                        b.drop(st);
                        return err;
                    };
                };
                if (b.mask_types) |types| if (tree.isNamed(e.node, tree.NS_SVG, "mask")) {
                    types.put(b.memory, e.node, st.style.box.mask_type == .luminance) catch |err| {
                        b.drop(st);
                        return err;
                    };
                };
                styles.append(b.memory, st) catch |err| {
                    b.drop(st);
                    return err;
                };
                if (try svg.enter(e.node, st.style, styles.items()[styles.len - 2].style) == .written) continue;
                // A foreignObject it draws: what it holds is walked by the
                // walk that makes boxes, not by this one, and left there.
                const svg_box = into orelse {
                    // A restyle's: what was entered left again.
                    for (styles.items()[1..]) |_| {
                        s.vtable.leave(s.context, b.cascade);
                        b.entered -= 1;
                    }
                    return null;
                };
                w.skipChildren();
                at += try walk.countFlat(b.memory, e.node) - 1;
                const fo = try b.foreignOf(e.node, st, svg_box, svg.ancestors(), element_marks, order +| @as(u32, @intCast(here)), depth +| @as(u32, @intCast(styles.len - 1)));
                try foreigns.append(b.memory, fo);
                b.drop(styles.pop().?);
                try svg.leave(e.node);
            },
            .leave => |n| {
                s.vtable.leave(s.context, b.cascade);
                b.entered -= 1;
                b.drop(styles.pop().?);
                try svg.leave(n);
            },
            .text => |n| try svg.text(n),
        };
        // The svg's record again: what its foreignObjects hold put theirs.
        if (foreigns.len > 0) b.record = if (b.records) |r| r.get(node) else null;
        return b.svgDone(&svg, into, foreigns.items());
    }

    /// An `<svg>`'s file finished as its walk (`inlineSvgOf`) leaves it
    /// (`svg`): its picture, and the items of `into`, its box, where it
    /// draws `foreigns`. Apart from the walk, whose frame is on the
    /// stack again for an svg in a foreignObject.
    noinline fn svgDone(b: *Builder, svg: *inline_svg.Svg, into: ?*Box, foreigns: []const *Box) Error!?*const pictures_mod.Picture {
        const written = try svg.finish();
        if (into) |box| {
            if (written.items.len > 0) box.svg_items = try b.svgItemsOf(written.items, foreigns);
        }
        const p = b.pictures orelse return null;
        // What the pointer finds in it (since 1.62).
        const h = written.hit;
        b.svg_hit = try p.keepHit(svg.root, h.file, h.split, h.close, h.targets);
        if (into) |box| box.svg_hit = b.svg_hit;
        return p.findWritten(written.whole);
    }

    /// What an `<svg>` that draws foreignObjects draws (`Box.svg_items`,
    /// since 1.59), from what its file's walk gave (`items`): each
    /// stretch of its graphics a picture made from its `data:` address -
    /// left out where none can be made -, each foreignObject its box of
    /// `foreigns`, by the order they were met in.
    fn svgItemsOf(b: *Builder, items: []const inline_svg.Svg.Item, foreigns: []const *Box) Error![]const box_mod.SvgItem {
        const out = b.pool.alloc(box_mod.SvgItem, items.len) orelse return error.OutOfMemory;
        // The filter primitives' styles, kept once for all the groups.
        var kept_styles: []const box_mod.SvgAncestor = &.{};
        var n: usize = 0;
        for (items) |item| {
            out[n] = switch (item) {
                .slice => |address| blk: {
                    const p = b.pictures orelse continue;
                    break :blk .{ .slice = (try p.findWritten(address)) orelse continue };
                },
                .foreign => |k| if (k < foreigns.len) .{ .foreign = foreigns[k] } else continue,
                .open => |g| .{ .open = try b.svgGroupOf(g, if (g.foreign < foreigns.len) foreigns[g.foreign] else null, b.pictures, &kept_styles) },
                .close => .close,
            };
            n += 1;
        }
        return out[0..n];
    }

    /// A group of an `<svg>`'s element (`SvgItem.open`, since 1.61) from
    /// what its file's walk gave: its coverage a picture made from its
    /// `data:` address by `pictures` - left out where none can be made -,
    /// `fo` the box of its foreignObject, the filter primitives' styles
    /// kept in the pool once for the svg (`kept`: empty at first, or the
    /// list its items had, kept where it is the same).
    pub fn svgGroupOf(b: *Builder, g: inline_svg.Svg.Group, fo: ?*Box, pictures: ?*pictures_mod.Pictures, kept: *[]const box_mod.SvgAncestor) Error!box_mod.SvgGroup {
        if (!box_mod.sameStyled(kept.*, g.styled)) {
            const room = b.pool.alloc(box_mod.SvgAncestor, g.styled.len) orelse return error.OutOfMemory;
            @memcpy(room, g.styled);
            kept.* = room;
        }
        var out = box_mod.SvgGroup{
            .style = g.style,
            .clips = g.clips,
            .filter = g.filter,
            .foreign_object = g.foreign_object,
            .foreign = fo,
            .depth = g.depth,
            .styled = kept.*,
        };
        if (g.coverage) |address| {
            if (pictures) |p| out.coverage = try p.findWritten(address);
        }
        return out;
    }

    /// A `<foreignObject>` an `<svg>` draws (SVG 2's 13.4, since 1.59),
    /// styled `st` and the element the cascade entered last, `svg` the
    /// svg's box and `chain` the SVG elements between them
    /// (`inline_svg.Svg.ancestors`), as Chrome 158 lays one out: its box
    /// a block that is a flow root and a stacking context whatever its
    /// style says (`foreignStyle`), the svg box's child, what it holds
    /// made into boxes in it by the walk that makes any element's - its
    /// place in the walk `order`, its marks `marks`, `depth` deep among
    /// the elements -, styled in the page's cascade under the SVG
    /// elements it is in, which they inherit from and selectors reach
    /// across. Then left, in the cascade too. One in
    /// `max_foreign_depth` others holds no boxes.
    noinline fn foreignOf(b: *Builder, node: *const Node, st: Styled, svg: *Box, chain: []const box_mod.SvgAncestor, marks: ?[*]u32, order: u32, depth: u32) Error!*Box {
        const s = b.styler;
        const style = st.style;
        const own = try b.foreignStyle(style, svg.style, chain);
        const box = try b.newBox(.block, node, own);
        // Laid out in its svg's user units, which its svg's zoom draws
        // (since 1.62).
        box.zoom = 1;
        layerFlags(box, own, false, true);
        box.flags.flow_root = true;
        box.flags.stacking = true;
        box.flags.hidden = style.text.visibility != .visible;
        box.flags.multicol = box_mod.multicolOf(own, .block);
        // `content-visibility: hidden` skips what it holds (CSS Contain
        // 2's 4).
        box.flags.skipped = style.containment.content_visibility == .hidden and box_mod.containOf(box) & css.CSSCN_PAINT != 0;
        const kept = b.pool.alloc(box_mod.SvgAncestor, chain.len) orelse return error.OutOfMemory;
        @memcpy(kept, chain);
        const f = b.pool.create(box_mod.Foreign) orelse return error.OutOfMemory;
        f.* = .{ .svg = svg, .chain = kept, .geometry = b.svg_geometry };
        box.foreign = f;
        svg.append(box);

        // Entered as an element with a box of its own is, what it holds
        // in a first line and a first letter of its own: none of the
        // block the svg is on goes into it. Its record as an element's
        // with a box, its style its own.
        if (b.records) |records| try records.put(b.memory, node, .{ .order = order, .style = style });
        b.record = null;
        try b.counters.apply(style.generated, depth, false);
        const quotes_kept: ?u32 = if (box_mod.containmentOf(style) & css.CSSCN_STYLE != 0) b.quote_depth else null;
        if (quotes_kept != null) try b.counters.contain(depth);
        var opened = Open{ .node = node, .style = own, .box = box, .into = box, .depth = depth, .quotes_kept = quotes_kept, .loose = st.loose };
        const above: ?*const Open = if (b.open.len > 0) &b.open.items()[b.open.len - 1] else null;
        const own_selection = s.vtable.styleOver(s.context, b.cascade, .selection, 0, style);
        const own_target = s.vtable.styleOver(s.context, b.cascade, .target_text, 0, style);
        opened.selection = own_selection orelse if (above) |a| a.selection else null;
        opened.target_text = own_target orelse if (above) |a| a.target_text else null;
        try b.firstsOf(&opened, box);
        // No `::first-letter` for an element of SVG's (Blink's
        // `Element::CanGeneratePseudoElement`).
        opened.own_letter = false;
        opened.letter = false;
        b.box_depth += 1;
        const before = s.vtable.stylePseudo(s.context, b.cascade, .before);
        const before_line = if (before != null and opened.line != null) s.vtable.styleOver(s.context, b.cascade, .before, 0, opened.line.?) else null;
        opened.after = s.vtable.stylePseudo(s.context, b.cascade, .after);
        opened.after_marker = b.afterMarkerOf(opened.after);
        // What its record says of it as `enter` says it of a block's: what
        // a restyle asks again of it (since 1.61).
        if (b.records) |records| if (records.get(node)) |r| {
            r.pseudos = true;
            r.before = before;
            r.after = opened.after;
            r.selection = own_selection;
            r.target_text = own_target;
            r.container = true;
            r.own_firsts = opened.own_line;
            r.line = opened.line != null;
        };
        if (opened.after != null and opened.line != null) opened.after_line = s.vtable.styleOver(s.context, b.cascade, .after, 0, opened.line.?);
        try b.open.append(b.memory, opened);
        if (before) |pseudo| try b.generate(box, node, pseudo, before_line, .before, depth);

        // The search for the first letter of the block the svg is on is
        // none of its: kept aside.
        const letter_state = b.letter_state;
        const punctuation = b.punctuation;
        b.letter_state = .not_started;
        b.punctuation = null;
        defer {
            b.letter_state = letter_state;
            b.punctuation = punctuation;
        }
        if (b.foreign_depth < max_foreign_depth) {
            b.foreign_depth += 1;
            defer b.foreign_depth -= 1;
            // The flat tree from it, as the walk that makes the page's
            // boxes walks it: what it holds counted in its places.
            var w = try walk.Walk.initFlat(b.memory, node);
            defer w.deinit();
            w.with_text = true;
            var at = order;
            while (try w.next()) |event| switch (event) {
                .enter => |e| {
                    if (e.node == node) continue;
                    at +|= 1;
                    const element_marks: ?[*]u32 = if (marks) |m| m + (at - order) * b.mark_words else null;
                    if (!try b.enter(e.node, e.place, element_marks, at)) {
                        // No box: what it holds is not walked.
                        w.skipChildren();
                        at +|= @intCast(try walk.countFlat(b.memory, e.node) - 1);
                        s.vtable.leave(s.context, b.cascade);
                        b.entered -= 1;
                    }
                },
                .leave => |n| if (n != node) try b.leave(),
                .enter_shadow => if (!s.vtable.enterShadowTree(s.context, b.cascade)) return error.OutOfMemory,
                .leave_shadow => s.vtable.leaveShadowTree(s.context, b.cascade),
                .text => |n| try b.text(n),
            };
        }
        try b.leave();
        return box;
    }

    /// A drawn `<foreignObject>`'s style as its box is laid out and drawn
    /// (since 1.59), as Chrome 158 lays it out: its own `style`, but a
    /// block that is a flow root whatever its `display` - a flex box's or
    /// a grid's children stacked as blocks -, neither positioned nor
    /// floated whatever its `position` and `float`, no size container
    /// whatever its `container-type`; and with the lines
    /// the `text-decoration` of its `<svg>` (`svg`) and of the SVG
    /// elements between (`chain`) draws, which Blink hands down from an
    /// SVG element to what it holds - in the colour, style and thickness
    /// of the innermost of them where it names none of its own.
    pub fn foreignStyle(b: *Builder, style: *const css.Style, svg: *const css.Style, chain: []const box_mod.SvgAncestor) Error!*const css.Style {
        const own = b.pool.create(css.Style) orelse return error.OutOfMemory;
        own.* = style.*;
        const sizes = b.pool.create(css.Box) orelse return error.OutOfMemory;
        sizes.* = style.box.*;
        sizes.display = .{ .outside = .block, .inside = .flow_root };
        var named = decorates(sizes.text_decoration_line);
        var k: usize = chain.len + 1;
        while (k > 0) {
            k -= 1;
            const from = if (k == 0) svg.box else chain[k - 1].style.box;
            if (!decorates(from.text_decoration_line)) continue;
            sizes.text_decoration_line = @bitCast(@as(u8, @bitCast(sizes.text_decoration_line)) | @as(u8, @bitCast(from.text_decoration_line)));
            if (named) continue;
            sizes.text_decoration_style = from.text_decoration_style;
            sizes.text_decoration_color = from.text_decoration_color;
            sizes.text_decoration_thickness = from.text_decoration_thickness;
            named = true;
        }
        own.box = sizes;
        const lay = b.pool.create(css.Layout) orelse return error.OutOfMemory;
        lay.* = style.layout.*;
        lay.position = .static;
        lay.float = .none;
        own.layout = lay;
        // No size container, as no element in an `<svg>` is one (the
        // web-platform-tests' svg-foreignobject-no-size-container).
        if (style.containment.container_type != .normal) {
            const c = b.pool.create(css.Containment) orelse return error.OutOfMemory;
            c.* = style.containment.*;
            c.container_type = .normal;
            own.containment = c;
        }
        return own;
    }

    /// An `<embed>`'s or `<object>`'s picture, from the attribute `name`
    /// - `src`, `data` -, where its `type` is none or a picture's; null
    /// where it names none, or what it names is no picture that can be
    /// had.
    /// `document` for an `<object>`'s or `<embed>`'s: an SVG file's then
    /// fetches what it names in other files (since 1.79).
    fn embeddedOf(b: *Builder, node: *const Node, name: []const u8, document: bool) Error!?*const pictures_mod.Picture {
        const p = b.pictures orelse return null;
        const given = tree.attributeValue(node, name) orelse return null;
        const address = mem.trim(u8, given, " \t\n\r\x0C");
        if (address.len == 0) return null;
        if (tree.attributeValue(node, "type")) |t| {
            if (t.len > 0 and !sources.knownType(t)) return null;
        }
        return if (document) p.findDocument(address) else p.find(address, null);
    }

    fn text(b: *Builder, node: *const Node) Error!void {
        if (b.open.len == 0 or node.length == 0) return;
        const top = &b.open.items()[b.open.len - 1];
        // Text in a select of `appearance: base-select` shown as its
        // button: in its picker (since 1.77), but the system's list,
        // which shows options alone.
        if (top.base_select == .button) {
            const list = top.picker orelse return;
            if (list.pseudo == .picker) return;
            top.into = list;
        }
        // Text in a box that holds MathML is not shown: a token's is.
        if (top.into.math.holdsMath()) return;
        if (top.box) |box| {
            if (box.part == .column or box.part == .column_group) return;
            // A frameset shows its frames alone (since 1.75).
            if (tree.isHtml(top.node, .frameset)) return;
            // A list shows its options and their groups' labels alone,
            // an open select's list too.
            if (box.field == .list or box.pseudo == .picker) return;
            if (top.node.space == tree.NS_HTML and tree.tagIn(top.node) == .optgroup and (inList(top.node) or b.pickerHolds(top.node))) return;
        }
        const box = try b.newBox(.text, node, top.style);
        box.flags.anonymous = true;
        box.text = node.text.?[0..node.length];
        box.selection = top.selection;
        box.target_text = top.target_text;
        const line = b.lineOfParent();
        box.line = line;
        try b.addRun(top.into, box, line orelse top.style);
    }

    pub fn newBox(b: *Builder, kind: box_mod.Kind, node: ?*const Node, style: *const css.Style) Error!*Box {
        const box = b.pool.create(Box) orelse return error.OutOfMemory;
        // Its effective zoom (`Box.zoom`, since 1.62), as its style
        // keeps it (since 1.66): a text's its element's, a
        // pseudo-element's and an anonymous box's their own's.
        box.* = .{ .kind = kind, .node = node, .style = style, .zoom = box_mod.zoomOf(style) };
        return box;
    }

    /// `child` put into `parent`; a block into an inline box splits the
    /// inline boxes it is in around it (CSS 2's 9.2.1.1), the block going
    /// into the block they are in, between their two parts, and what
    /// follows into the second parts.
    pub fn attach(b: *Builder, parent: *Box, child: *Box) Error!void {
        // A part of a table in an inline box goes into an inline table
        // made around it (`wrapTables`).
        if (child.kind != .block or parent.kind != .@"inline" or child.part.tabular() or child.out != .none) {
            parent.append(child);
            return;
        }
        var chain: [max_depth]*Box = undefined;
        var n: usize = 0;
        var at = parent;
        while (at.kind == .@"inline" and n < chain.len) : (at = at.parent.?) {
            chain[n] = at;
            n += 1;
        }
        const container = at;
        container.append(child);
        if (n > 0) child.split_from = chain[0];
        // Seen through the effects of the inline boxes it is put out of -
        // their `opacity`, `filter`, `mix-blend-mode` -, as a layer of
        // its own painted with them.
        for (chain[0..n]) |c| {
            if (box_mod.splitEffects(c.style)) child.flags.stacking = true;
        }
        var into = container;
        var i = n;
        while (i > 0) {
            i -= 1;
            const first_part = chain[i];
            try b.wrapTables(first_part, .inline_block);
            const second = b.pool.create(Box) orelse return error.OutOfMemory;
            second.* = .{ .kind = .@"inline", .node = first_part.node, .style = first_part.style, .zoom = first_part.zoom, .flags = first_part.flags, .pseudo = first_part.pseudo };
            second.flags.split_start = true;
            first_part.flags.split_end = true;
            into.append(second);
            // The open elements whose content went into the first part
            // put theirs into the second from now on.
            for (b.open.items()) |*o| {
                if (o.into == first_part) o.into = second;
                if (o.box == first_part) o.box = second;
            }
            into = second;
        }
    }

    /// A block's children in order: a table's parts out of place wrapped
    /// in anonymous tables, inline ones beside blocks in anonymous
    /// blocks, white space alone between blocks dropped; a block of
    /// inline children alone holds lines. A table's own parts put their
    /// children in order as CSS 2's 17.2.1 does.
    pub fn finish(b: *Builder, box: *Box) Error!void {
        switch (box.part) {
            .table => return b.fixTable(box),
            .row_group => return b.fixRows(box),
            .row => return b.fixCells(box),
            // A wrapper holds its table and its captions, in order.
            .wrapper, .column_group, .column => return,
            else => {},
        }
        try b.wrapTables(box, .block);
        if (box_mod.holdsItems(box)) return b.wrapFlexText(box);
        return b.blockChildren(box);
    }

    /// A block's children, its table's parts wrapped already: those of
    /// inline children alone hold lines; else each run of inline ones
    /// among blocks in an anonymous block.
    fn blockChildren(b: *Builder, box: *Box) Error!void {
        var blocks = false;
        var inlines = false;
        var child = box.first;
        while (child) |c| : (child = c.next) {
            if (inFlowBlock(c)) blocks = true else inlines = true;
        }
        if (!blocks) {
            // A marker inside makes a line of its own in an empty item.
            box.flags.lines = inlines or box.marker != null and !box.flags.marker_outside;
            return;
        }
        if (!inlines) return b.markerLine(box);
        // Rebuilt: each run of inline children in an anonymous block, the
        // boxes out of the flow among them with them, as Blink keeps them
        // (`GetInlineRun`); a run of white space alone goes, the boxes
        // out of the flow in it staying where they are.
        var at = box.first;
        box.first = null;
        box.last = null;
        while (at) |c| {
            if (inFlowBlock(c)) {
                at = c.next;
                box.append(c);
                continue;
            }
            const run_start = c;
            var run_end = c;
            var only_space = isCollapsibleSpace(c) or c.out != .none;
            while (run_end.next) |n| {
                if (inFlowBlock(n)) break;
                only_space = only_space and (isCollapsibleSpace(n) or n.out != .none);
                run_end = n;
            }
            at = run_end.next;
            if (only_space) {
                var kept: ?*Box = run_start;
                const end = run_end.next;
                while (kept != end) {
                    const k = kept.?;
                    kept = k.next;
                    if (k.out != .none) box.append(k);
                }
                continue;
            }
            const anonymous = try b.newBox(.block, null, box.style);
            anonymous.flags.anonymous = true;
            anonymous.flags.lines = true;
            // The run the first formatted line is in.
            if (box.line != null and runHasLine(run_start, run_end.next)) anonymous.line = box.line;
            var item: ?*Box = run_start;
            const stop = run_end.next;
            while (item != stop) {
                const it = item.?;
                item = it.next;
                anonymous.append(it);
            }
            box.append(anonymous);
        }
        try b.markerLine(box);
    }

    /// A list item whose marker is inside and that holds blocks (since
    /// 1.71): its marker in the first line of the text before its first
    /// block - the anonymous block that holds it -, else on a line of its
    /// own before that block, as Blink puts it; before, it was not shown.
    fn markerLine(b: *Builder, box: *Box) Error!void {
        const marker = box.marker orelse return;
        if (box.flags.marker_outside) return;
        var first = box.first;
        while (first) |f| : (first = f.next) {
            if (inFlowBlock(f)) break;
        }
        const holder = if (first) |f| (if (f.flags.anonymous and f.flags.lines and f.node == null) f else null) else null;
        const into = holder orelse blk: {
            const anonymous = try b.newBox(.block, null, box.style);
            anonymous.flags.anonymous = true;
            anonymous.flags.lines = true;
            if (first) |f| box.insertBefore(anonymous, f) else box.append(anonymous);
            break :blk anonymous;
        };
        into.marker = marker;
        box.marker = null;
    }

    /// A flex container's children (CSS Flexbox 1's 4), and a grid
    /// container's (CSS Grid 2's 6.1): each run of text among them in an
    /// anonymous block, an item of its own, a run of white space alone
    /// dropped; its other children are blocks already, its items and
    /// those positioned absolutely. A `-webkit-box`'s children are not
    /// made blocks (css.library 1.28): a run of its inline-level ones -
    /// text, inline boxes, inline blocks, pictures, breaks - goes in
    /// one anonymous block, as Blink puts them (since 1.55); one that
    /// floats or is positioned absolutely ends it.
    fn wrapFlexText(b: *Builder, box: *Box) Error!void {
        const legacy = box.style.layout.webkit_box;
        var at = box.first;
        box.first = null;
        box.last = null;
        while (at) |c| {
            if (itemAlone(c, legacy)) {
                at = c.next;
                box.append(c);
                continue;
            }
            const run_start = c;
            var run_end = c;
            // White space alone is not shown, kept or not (CSS Flexbox's
            // 4, CSS Grid's 6.1).
            var only_space = isSpaceText(c);
            var blocks = c.kind == .block;
            while (run_end.next) |n| {
                if (itemAlone(n, legacy)) break;
                only_space = only_space and isSpaceText(n);
                if (n.kind == .block) blocks = true;
                run_end = n;
            }
            at = run_end.next;
            if (only_space) continue;
            const anonymous = try b.newBox(.block, null, box.style);
            anonymous.flags.anonymous = true;
            anonymous.flags.flow_root = true;
            var item: ?*Box = run_start;
            const stop = run_end.next;
            while (item != stop) {
                const it = item.?;
                item = it.next;
                anonymous.append(it);
            }
            // A `-webkit-box`'s run of blocks and lines: each run of its
            // inline ones among them in an anonymous block of its own.
            if (blocks) try b.blockChildren(anonymous) else anonymous.flags.lines = true;
            box.append(anonymous);
        }
    }

    /// An anonymous part of a table, in the style of what it is in, of
    /// which only what is inherited counts.
    fn anonymousPart(b: *Builder, part: box_mod.Part, style: *const css.Style) Error!*Box {
        const box = try b.newBox(.block, null, style);
        box.part = part;
        box.flags.anonymous = true;
        box.flags.flow_root = true;
        return box;
    }

    /// The wrapper of a table box `table` - an element's, or an
    /// anonymous one -, of the kind `kind`: around it, and later its
    /// captions too.
    fn wrapperOf(b: *Builder, table: *Box, kind: box_mod.Kind) Error!*Box {
        const wrapper = try b.newBox(kind, table.node, table.style);
        wrapper.part = .wrapper;
        wrapper.flags = table.flags;
        wrapper.flags.flow_root = true;
        wrapper.pseudo = table.pseudo;
        table.kind = .block;
        table.flags.root = false;
        table.flags.list_item = false;
        wrapper.append(table);
        return wrapper;
    }

    /// Runs of a table's parts out of place in `box` - cells, rows, row
    /// groups, columns, captions in what is not the part that holds
    /// them -, each wrapped in an anonymous table (CSS 2's 17.2.1, its
    /// rule 3): a table box in a wrapper of the kind `kind`, block-level
    /// in a block container, inline-level in an inline box.
    fn wrapTables(b: *Builder, box: *Box, kind: box_mod.Kind) Error!void {
        var any = false;
        var c = box.first;
        while (c) |x| : (c = x.next) {
            if (x.part.tabular()) {
                any = true;
                break;
            }
        }
        if (!any) return;
        dropSpaces(box, false);
        var at = box.first;
        box.first = null;
        box.last = null;
        while (at) |x| {
            if (!x.part.tabular()) {
                at = x.next;
                box.append(x);
                continue;
            }
            const table = try b.anonymousPart(.table, box.style);
            const wrapper = try b.wrapperOf(table, kind);
            var y: ?*Box = x;
            while (y) |z| {
                if (!z.part.tabular()) break;
                y = z.next;
                table.append(z);
            }
            at = y;
            box.append(wrapper);
            try b.fixTable(table);
        }
    }

    /// A table box's children put in order: white space between its parts
    /// dropped; its captions moved out into its wrapper, before it or
    /// after it as their `caption-side` says; each run of what is not a
    /// row group, a column or a column group - rows, cells, anything
    /// else - in an anonymous row group.
    fn fixTable(b: *Builder, table: *Box) Error!void {
        dropSpaces(table, true);
        const wrapper = table.parent.?;
        var at = table.first;
        table.first = null;
        table.last = null;
        while (at) |x| {
            switch (x.part) {
                .caption => {
                    at = x.next;
                    if (x.style.layout.caption_side == .bottom) wrapper.append(x) else insertBefore(table, x);
                },
                .row_group, .column_group, .column => {
                    at = x.next;
                    table.append(x);
                },
                else => {
                    const group = try b.anonymousPart(.row_group, table.style);
                    var y: ?*Box = x;
                    while (y) |z| {
                        if (z.part == .caption or z.part == .row_group or z.part == .column_group or z.part == .column) break;
                        y = z.next;
                        group.append(z);
                    }
                    at = y;
                    table.append(group);
                    try b.fixRows(group);
                },
            }
        }
    }

    /// A row group's children: each run of what is not a row in an
    /// anonymous row.
    fn fixRows(b: *Builder, group: *Box) Error!void {
        dropSpaces(group, true);
        var at = group.first;
        group.first = null;
        group.last = null;
        while (at) |x| {
            if (x.part == .row) {
                at = x.next;
                group.append(x);
                continue;
            }
            const row = try b.anonymousPart(.row, group.style);
            var y: ?*Box = x;
            while (y) |z| {
                if (z.part == .row) break;
                y = z.next;
                row.append(z);
            }
            at = y;
            group.append(row);
            try b.fixCells(row);
        }
    }

    /// A row's children: each run of what is not a cell in an anonymous
    /// cell, a block container.
    fn fixCells(b: *Builder, row: *Box) Error!void {
        dropSpaces(row, true);
        var at = row.first;
        row.first = null;
        row.last = null;
        while (at) |x| {
            if (x.part == .cell) {
                at = x.next;
                row.append(x);
                continue;
            }
            const cell = try b.anonymousPart(.cell, row.style);
            var y: ?*Box = x;
            while (y) |z| {
                if (z.part == .cell) break;
                y = z.next;
                cell.append(z);
            }
            at = y;
            row.append(cell);
            try b.finish(cell);
        }
    }

    /// The styles of the options of a box's `position-try-fallbacks`, its
    /// element entered last (`seam`'s `stylePositionTry`): what the
    /// layout tries where the box overflows (`anchor.zig`); an option no
    /// rule makes a style of left out, as Chrome passes it over. At most
    /// `max_tries`.
    fn tryStyles(b: *Builder, box: *Box) Error!void {
        const ask = b.styler.vtable.stylePositionTry orelse return;
        const count = @min(box.style.position.try_count, max_tries);
        const list = b.pool.alloc(*const css.Style, count) orelse return error.OutOfMemory;
        var n: usize = 0;
        for (0..count) |i| {
            const st = ask(b.styler.context, b.cascade, box.style, @intCast(i)) orelse continue;
            list[n] = st;
            n += 1;
        }
        box.try_styles = list[0..n];
    }

    /// A list item's marker: its `::marker`'s content where it has one,
    /// else the counter in the item's `list-style-type`.
    /// A `::before` or `::after` that is a list item has its marker
    /// in `nested` (`nestedMarkerStyle`).
    fn makeMarker(b: *Builder, item: *Box, node: *const Node, nested: ?*const css.Style) Error!void {
        const s = b.styler;
        const own = nested orelse s.vtable.stylePseudo(s.context, b.cascade, .marker);
        if (nested == null) if (b.record) |r| {
            r.marked = true;
            r.marker = own;
        };
        item.flags.marker_outside = item.style.list.list_style_position == .outside;
        const style = if (item.flags.marker_outside) try b.outsideSpaces(own orelse item.style) else own orelse item.style;
        // A marker of any length, as Chrome writes it (since 1.71): one
        // longer than this in the builder's memory.
        var room: [128]u8 = undefined;
        var w = counters_mod.Writer{ .buffer = &room, .memory = b.memory };
        defer w.deinit();
        var view = b.counters.view();
        const quote_depth = b.quote_depth;
        // `list-style-image`'s picture where it can be had, in place of
        // the counter: set off from the text by 7 pixels, as Blink sets
        // it, inside by a margin.
        if (style.generated.content == .normal) {
            if (try b.markerPicture(style)) |chosen| {
                const marker = try b.newBox(.@"inline", node, style);
                marker.pseudo = .marker;
                // Its item's zoom, its own `::marker`'s too (since 1.62).
                marker.zoom = if (own) |st| box_mod.zoomOf(st) else item.zoom;
                const shown = try b.newBox(.inline_block, node, try b.plainStyle(style, if (item.flags.marker_outside) 0 else 7));
                shown.zoom = marker.zoom;
                shown.flags.anonymous = true;
                shown.flags.replaced = true;
                shown.pseudo = .marker;
                shown.picture = chosen.picture;
                shown.density = chosen.density;
                marker.append(shown);
                item.marker = marker;
                return;
            }
        }
        if (style.generated.content == .list and contentImage(style, firstPicture(style) orelse std.math.maxInt(usize)) != null) {
            return b.markerOfContent(item, node, style);
        }
        switch (style.generated.content) {
            .none => return,
            .list => contentText(style, node, &view, &b.quote_depth, &w, 0, std.math.maxInt(usize)),
            .normal => markerText(style, &view, &w),
        }
        if (w.len == 0) return;
        const marker = try b.newBox(.@"inline", node, style);
        marker.pseudo = .marker;
        const t = style.list.list_style_type;
        marker.flags.symbol_marker = style.generated.content == .normal and t.kind == .counter_style and
            counters_mod.symbolMarker(view.styles, mem.span(t.name));
        const run = try b.newBox(.text, node, style);
        run.flags.anonymous = true;
        run.text = (b.pool.dupeZ(w.written()) orelse return error.OutOfMemory)[0..w.len];
        // An outside marker's text in its `text-transform`, laid out by
        // itself (`line.placeMarker`), as an inside one's is in its
        // line (since 1.78).
        if (item.flags.marker_outside and transform_mod.active(style.text.text_transform)) run.text = try b.transformed(run.text, style.text.text_transform);
        marker.append(run);
        if (view.waits) try b.wait(run, style, node, view, quote_depth, style.generated.content == .normal, 0, std.math.maxInt(usize));
        item.marker = marker;
    }

    /// `source` in text transform `t` (`transform.apply`): `capitalize`'s
    /// title case at the start of each word - after white space -, as
    /// it is as it was where it would be longer than a marker is.
    fn transformed(b: *Builder, source: []const u8, t: css.TextTransform) Error![]const u8 {
        var room: [512]u8 = undefined;
        var n: usize = 0;
        var at: usize = 0;
        var word_start = true;
        while (at < source.len) {
            const char = utf8.next(source, &at);
            var into: [3]u32 = undefined;
            for (transform_mod.apply(b.unicode_base, t, char, word_start, false, &into)) |out| {
                if (n + 4 > room.len) return source;
                var bytes: [4]u8 = undefined;
                const len = utf8.encode(out, &bytes);
                @memcpy(room[n..][0..len], bytes[0..len]);
                n += len;
            }
            word_start = char == ' ' or char == '\t';
        }
        return (b.pool.dupeZ(room[0..n]) orelse return error.OutOfMemory)[0..n];
    }

    /// The `::after::marker` style of an element's `::after` of style
    /// `after`, while the cascade is on the element: null where it is
    /// none, no list item, or the styles do not know it.
    fn afterMarkerOf(b: *Builder, after: ?*const css.Style) ?*const css.Style {
        const st = after orelse return null;
        if (!b.nested_marker or !st.box.display.list_item) return null;
        const s = b.styler;
        return s.vtable.stylePseudo(s.context, b.cascade, .after_marker);
    }

    /// The marker of a `::before` or `::after` (`which`) that is a list
    /// item (`display: list-item`), `parent` its style: as the cascade
    /// styles `::before::marker` and `::after::marker` (css.library
    /// 1.48: the page's rules that name them, over the system's, which
    /// gives them `::marker`'s look - `::marker` alone does not style
    /// them), as Chrome 159 does (since 1.78). With an older
    /// css.library, a child's of `parent` that no rule styles, with the
    /// system's `::marker` rule.
    fn nestedMarkerStyle(b: *Builder, parent: *const css.Style, which: box_mod.Pseudo) Error!*const css.Style {
        if (b.nested_marker and (which == .before or which == .after)) {
            const s = b.styler;
            const asked = if (which == .after and b.after_marker_given)
                b.after_marker
            else
                s.vtable.stylePseudo(s.context, b.cascade, if (which == .before) .before_marker else .after_marker);
            if (asked) |st| return st;
        }
        const plain = try b.plainStyle(parent, 0);
        const marker_font = b.pool.create(css.Font) orelse return error.OutOfMemory;
        marker_font.* = plain.font.*;
        marker_font.variant_numeric = .{ .tabular_nums = true };
        const marker_text = b.pool.create(css.Text) orelse return error.OutOfMemory;
        marker_text.* = plain.text.*;
        marker_text.text_transform = .{};
        const own_box = b.pool.create(css.Box) orelse return error.OutOfMemory;
        own_box.* = plain.box.*;
        own_box.unicode_bidi = .isolate;
        const style = b.pool.create(css.Style) orelse return error.OutOfMemory;
        style.* = plain.*;
        style.font = marker_font;
        style.text = marker_text;
        style.box = own_box;
        return style;
    }

    /// An outside marker's style: its white space kept and its text not
    /// wrapped, whatever its own `white-space` - an inside one's its
    /// own, inherited from its item -, as Chrome 159 has it (since
    /// 1.78).
    pub fn outsideSpaces(b: *Builder, style: *const css.Style) Error!*const css.Style {
        const t = style.text;
        if (t.white_space_collapse == .preserve and t.text_wrap_mode == .nowrap) return style;
        const kept = b.pool.create(css.Text) orelse return error.OutOfMemory;
        kept.* = t.*;
        kept.white_space_collapse = .preserve;
        kept.text_wrap_mode = .nowrap;
        const copy = b.pool.create(css.Style) orelse return error.OutOfMemory;
        copy.* = style.*;
        copy.text = kept;
        return copy;
    }

    /// Whether `style` is `outsideSpaces` of `was`: one restyled the
    /// same of what `was` is now (`restyle.restyledOf`).
    pub fn spacesOf(style: *const css.Style, was: *const css.Style) bool {
        if (style == was) return true;
        inline for (std.meta.fields(css.Style)) |f| {
            if (comptime std.mem.eql(u8, f.name, "text")) continue;
            if (!std.meta.eql(@field(style.*, f.name), @field(was.*, f.name))) return false;
        }
        var kept = was.text.*;
        kept.white_space_collapse = .preserve;
        kept.text_wrap_mode = .nowrap;
        return std.meta.eql(kept, style.text.*);
    }

    /// A marker whose `content` has pictures: its text and its pictures,
    /// each picture an anonymous replaced box.
    fn markerOfContent(b: *Builder, item: *Box, node: *const Node, style: *const css.Style) Error!void {
        const marker = try b.newBox(.@"inline", node, style);
        marker.pseudo = .marker;
        marker.zoom = if (style != item.style) box_mod.zoomOf(style) else item.zoom;
        const g = style.generated;
        var from: usize = 0;
        for (0..g.content_count + 1) |i| {
            if (i < g.content_count and g.content_items.?[i].kind != .url) continue;
            var room: [128]u8 = undefined;
            var w = counters_mod.Writer{ .buffer = &room, .memory = b.memory };
            defer w.deinit();
            var view = b.counters.view();
            const quote_depth = b.quote_depth;
            contentText(style, node, &view, &b.quote_depth, &w, from, i);
            if (w.len > 0) {
                const run = try b.newBox(.text, node, style);
                run.flags.anonymous = true;
                run.text = (b.pool.dupeZ(w.written()) orelse return error.OutOfMemory)[0..w.len];
                marker.append(run);
                if (view.waits) try b.wait(run, style, node, view, quote_depth, false, from, i);
            }
            if (i == g.content_count) break;
            from = i + 1;
            if (try b.pictureOfItem(style, i)) |had| {
                const shown = try b.newBox(.inline_block, node, try b.plainStyle(style, 0));
                shown.zoom = marker.zoom;
                shown.flags.anonymous = true;
                shown.flags.replaced = true;
                shown.pseudo = .marker;
                shown.picture = had.picture;
                shown.density = had.density;
                marker.append(shown);
            }
        }
        if (marker.first == null) return;
        item.marker = marker;
    }

    /// A marker's picture, `list-style-image`'s - `image-set()`'s choice
    /// -, and its density; null where it names none or it cannot be had.
    /// A gradient is not yet a marker.
    fn markerPicture(b: *Builder, style: *const css.Style) Error!?struct { picture: *const pictures_mod.Picture, density: f32 } {
        const p = b.pictures orelse return null;
        var image = style.effects.list_style_image;
        if (image.kind == .none) {
            const address = style.list.list_style_image orelse return null;
            image = .{ .kind = .url, .url = address };
        }
        const chosen = sources.ofImageSet(image) orelse return null;
        if (chosen.image.kind != .url) return null;
        const address = mem.span(chosen.image.url orelse return null);
        if (address.len == 0) return null;
        const sheet: ?[]const u8 = if (chosen.image.base) |s| mem.span(s) else null;
        const had = try p.find(address, sheet) orelse return null;
        return .{ .picture = had, .density = chosen.density };
    }

    /// The picture of an element whose `content` is one alone, and its
    /// density; null where it cannot be had.
    fn contentPictureOf(b: *Builder, style: *const css.Style) Error!?Had {
        return b.pictureOfItem(style, 0);
    }

    /// A picture had, and the density it is had at.
    const Had = struct { picture: *const pictures_mod.Picture, density: f32 };

    /// The picture of item `i` of a `content` list, and its density;
    /// null where it is none or cannot be had.
    fn pictureOfItem(b: *Builder, style: *const css.Style, i: usize) Error!?Had {
        const chosen = contentImage(style, i) orelse return null;
        const p = b.pictures orelse return null;
        const address = mem.span(chosen.image.url orelse return null);
        if (address.len == 0) return null;
        const sheet: ?[]const u8 = if (chosen.image.base) |s| mem.span(s) else null;
        const had = try p.find(address, sheet) orelse return null;
        return .{ .picture = had, .density = chosen.density };
    }

    /// What `parent` passes on and nothing else, shown inline: the style
    /// of an anonymous picture in generated content or a marker (CSS 2's
    /// 9.2.1.1: an anonymous box inherits; its other properties have
    /// their initial values), with a margin of `end` pixels at its end.
    /// A field's own content (`fields.zig`), as a browser's shadow tree
    /// holds it: a block of the text it shows - its value, or its
    /// placeholder in `::placeholder`'s style; a select's chosen
    /// option's label; an input button's label; a file field's button
    /// and what it chose -, a line where it shows nothing.
    fn fieldContent(b: *Builder, box: *Box, node: *const Node, style: *const css.Style) Error!void {
        const s = b.styler;
        const f = box.field;
        var text_style = style;
        var pseudo: box_mod.Pseudo = .value;
        var shown: []const u8 = "";
        var value: List(u8) = .{};
        defer value.deinit(b.memory);
        if (f == .text or f == .textarea) try forms_mod.shownValue(b.forms, node, &value, b.memory);
        var len = fields.shown(b.forms, node, f, value.items(), null);
        if (len > 0) {
            const room = b.pool.alloc(u8, len) orelse return error.OutOfMemory;
            _ = fields.shown(b.forms, node, f, value.items(), room);
            shown = room;
        } else if (fields.placeholderOf(node, f)) |p| {
            len = fields.placeholderText(p, f, null);
            const room = b.pool.alloc(u8, len) orelse return error.OutOfMemory;
            _ = fields.placeholderText(p, f, room);
            shown = room;
            if (s.vtable.stylePseudo(s.context, b.cascade, .placeholder)) |st| text_style = try b.fieldWays(st, box.style);
            pseudo = .placeholder;
        }
        const inner = try b.newBox(.block, node, try b.innerStyle(text_style, f));
        inner.flags.anonymous = true;
        inner.flags.field_inner = true;
        inner.pseudo = pseudo;
        box.append(inner);
        if (f == .file) try b.fileButton(inner, node);
        const run = try b.newBox(.text, node, inner.style);
        run.flags.anonymous = true;
        run.pseudo = pseudo;
        // A zero-width space for nothing: a line all the same.
        run.text = if (f == .file) try b.filesLabel(node) else if (shown.len > 0) shown else "\u{200B}";
        inner.append(run);
        try b.finish(inner);
        try b.finish(box);
    }

    /// A `::placeholder` style with the field's ways - `writing-mode`,
    /// `direction`, `text-orientation` -, which its own rules do not
    /// change (CSS Pseudo 4's 4.3).
    fn fieldWays(b: *Builder, st: *const css.Style, field: *const css.Style) Error!*const css.Style {
        const t = st.text;
        const f = field.text;
        if (t.direction == f.direction and t.writing_mode == f.writing_mode and t.text_orientation == f.text_orientation) return st;
        const own = b.pool.create(css.Text) orelse return error.OutOfMemory;
        own.* = t.*;
        own.direction = f.direction;
        own.writing_mode = f.writing_mode;
        own.text_orientation = f.text_orientation;
        const style = b.pool.create(css.Style) orelse return error.OutOfMemory;
        style.* = st.*;
        style.text = own;
        return style;
    }

    /// What a file field says of its files: the name of one, how many
    /// of several, that it has none (Blink's English words).
    fn filesLabel(b: *Builder, node: *const Node) Error![]const u8 {
        const names = mem.trim(u8, forms_mod.changed(b.forms, node) orelse "", "\n");
        if (names.len == 0) return fields.no_file_label;
        const count = mem.count(u8, names, "\n") + 1;
        if (count == 1) {
            // The name past its path.
            const cut = mem.lastIndexOfAny(u8, names, "/:") orelse return names;
            return names[cut + 1 ..];
        }
        var room: [32]u8 = undefined;
        const words = std.fmt.bufPrint(&room, "{d} files", .{count}) catch return fields.no_file_label;
        const kept = b.pool.alloc(u8, words.len) orelse return error.OutOfMemory;
        @memcpy(kept, words);
        return kept;
    }

    /// The style of a field's inner block: the field's text in it, its
    /// white space kept and on one line but in a text field of lines
    /// (Blink's inner editor's `white-space: pre`), a select's room for
    /// its arrow at its end and a little at its start, above and below.
    fn innerStyle(b: *Builder, parent: *const css.Style, f: box_mod.Field) Error!*const css.Style {
        const style: *css.Style = @constCast(try b.plainStyle(parent, 0));
        if (f != .textarea) {
            const own = b.pool.create(css.Text) orelse return error.OutOfMemory;
            own.* = parent.text.*;
            own.white_space_collapse = .preserve;
            own.text_wrap_mode = .nowrap;
            style.text = own;
        } else if (parent.text.white_space_collapse == .collapse or parent.text.white_space_collapse == .preserve_breaks) {
            // A text field of lines keeps its spaces whatever its
            // `white-space` (HTML's §15.5.15).
            const own = b.pool.create(css.Text) orelse return error.OutOfMemory;
            own.* = parent.text.*;
            own.white_space_collapse = .preserve;
            style.text = own;
        }
        // A line of text's line at least `normal` high (HTML's
        // rendering of text entry widgets): a smaller one is taken as
        // `normal`, as near as the font's size tells - `normal` is about
        // 1.15 of it in the system's fonts.
        if (f == .text) {
            const lh = parent.font.line_height;
            const small = switch (lh.kind) {
                .normal => false,
                .number => lh.value < 1.15,
                .length => lh.value < parent.font.size * 1.15,
            };
            if (small) {
                const font = b.pool.create(css.Font) orelse return error.OutOfMemory;
                font.* = parent.font.*;
                font.line_height = .{};
                style.font = font;
            }
        }
        if (f == .menu) {
            // Cut off at its edges.
            const box = b.pool.create(css.Box) orelse return error.OutOfMemory;
            box.* = .{ .overflow_x = .clip, .overflow_y = .clip, .effective_zoom = box_mod.zoomOf(parent) };
            style.box = box;
            const edges = b.pool.create(css.Edges) orelse return error.OutOfMemory;
            edges.* = .{};
            // Where it looks as the system draws it - none of it under
            // `appearance: none`, as Blink's `MenuListInternalPadding`
            // (since 1.46) -:
            if (parent.ui.appearance != .none) {
                // its line `normal` whatever its `line-height` (Blink's
                // `LayoutThemeDefault::AdjustMenuListStyle`, since 1.46);
                if (parent.font.line_height.kind != .normal) {
                    const font = b.pool.create(css.Font) orelse return error.OutOfMemory;
                    font.* = parent.font.*;
                    font.line_height = .{};
                    style.font = font;
                }
                // its room, seen along its lines - down its column in a
                // vertical writing mode (since 1.32) -, put onto the
                // physical sides,
                const rtl = parent.text.direction == .rtl;
                // zoomed as Blink zooms it (`fields.menuRoom`, since
                // 1.67),
                var room: [4]css.LengthPercentage = edges.padding;
                const menu = fields.menuRoom(box_mod.zoomOf(parent));
                room[if (rtl) 1 else 3] = .{ .kind = .length, .px = fields.px(menu.start) };
                room[if (rtl) 3 else 1] = .{ .kind = .length, .px = fields.px(menu.end) };
                // and a pixel above and below (Blink's
                // `PopupInternalPadding`).
                room[0] = .{ .kind = .length, .px = fields.px(menu.edge) };
                room[2] = .{ .kind = .length, .px = fields.px(menu.edge) };
                edges.padding = frame_mod.physical(css.LengthPercentage, room, box_mod.Frame.of(parent.text.writing_mode));
            }
            style.edges = edges;
        }
        return style;
    }

    /// A file field's button (`::file-selector-button`), into its inner
    /// block: a button of the words that ask for a file.
    fn fileButton(b: *Builder, inner: *Box, node: *const Node) Error!void {
        const s = b.styler;
        const st = s.vtable.stylePseudo(s.context, b.cascade, .file_selector_button) orelse return;
        if (st.box.display.box == .none) return;
        const button = try b.newBox(.inline_block, node, st);
        button.flags.flow_root = true;
        button.pseudo = .file_selector_button;
        button.field = .button;
        inner.append(button);
        const label = try b.newBox(.block, node, try b.innerStyle(st, .button));
        label.flags.anonymous = true;
        label.pseudo = .file_selector_button;
        button.append(label);
        const run = try b.newBox(.text, node, label.style);
        run.flags.anonymous = true;
        run.pseudo = .file_selector_button;
        run.text = fields.file_button_label;
        label.append(run);
        try b.finish(label);
        try b.finish(button);
    }

    /// A details's `::details-content`, made as it is entered: what it
    /// holds but its first summary goes into it - none of it shown where
    /// the details is not open -; with `display: contents`, into the
    /// details itself, and with `none` nowhere.
    fn detailsContent(b: *Builder, opened: *Open, node: *const Node) Error!void {
        const s = b.styler;
        const st = s.vtable.stylePseudo(s.context, b.cascade, .details_content) orelse return;
        const display = st.box.display;
        if (display.box == .contents) return;
        const kind = kindOf(display);
        const content = try b.newBox(if (kind == .@"inline" or kind == .text) .block else kind, node, st);
        content.pseudo = .details_content;
        // Its `align-content` moves what it holds as a whole, in a
        // formatting context of its own (`establishesFlowRoot`).
        if (content.kind == .block and st.box.align_content != .normal) content.flags.flow_root = true;
        content.flags.hidden = st.text.visibility != .visible;
        opened.content = content;
        opened.summary = firstSummary(node);
        opened.content_shown = display.box != .none and tree.attribute(node, "open") != null;
        opened.into = content;
    }

    /// An option of a list that has a label: its `::before`, the label,
    /// its `::after`, in place of what it holds.
    fn labelled(b: *Builder, box: *Box, node: *const Node, style: *const css.Style, words: []const u8, depth: u32) Error!void {
        const s = b.styler;
        if (s.vtable.stylePseudo(s.context, b.cascade, .before)) |st| try b.generate(box, node, st, null, .before, depth);
        const run = try b.newBox(.text, node, style);
        run.flags.anonymous = true;
        run.pseudo = .value;
        run.text = words;
        box.append(run);
        if (s.vtable.stylePseudo(s.context, b.cascade, .after)) |st| try b.generate(box, node, st, null, .after, depth);
        try b.finish(box);
    }

    /// An image button's picture: the one its `src` names.
    fn imageButtonOf(b: *Builder, node: *const Node) Error!?*const pictures_mod.Picture {
        const p = b.pictures orelse return null;
        const given = tree.attributeValue(node, "src") orelse return null;
        const address = mem.trim(u8, given, " \t\n\r\x0C");
        if (address.len == 0) return null;
        return p.find(address, null);
    }

    /// A group of options' label, as a list shows it: its `label`, in its
    /// style, before its options.
    fn groupLabel(b: *Builder, into: *Box, node: *const Node, style: *const css.Style, base: bool) Error!void {
        const label = tree.attributeValue(node, "label") orelse return;
        if (label.len == 0) return;
        const run = try b.newBox(.text, node, style);
        run.flags.anonymous = true;
        run.pseudo = .value;
        run.text = label;
        if (!base) return b.addRun(into, run, style);
        // In a select of `appearance: base-select` a block of its own,
        // `padding-inline: 0.5em`, as Chrome 159's legend of it is (since
        // 1.77).
        const own = b.pool.create(css.Style) orelse return error.OutOfMemory;
        own.* = (try b.plainStyle(style, 0)).*;
        const sizes = b.pool.create(css.Box) orelse return error.OutOfMemory;
        sizes.* = .{ .display = .{ .outside = .block, .inside = .flow }, .effective_zoom = box_mod.zoomOf(style) };
        own.box = sizes;
        const edges = b.pool.create(css.Edges) orelse return error.OutOfMemory;
        edges.* = .{};
        edges.padding[1] = .{ .px = style.font.size * 0.5 };
        edges.padding[3] = .{ .px = style.font.size * 0.5 };
        own.edges = edges;
        const holder = try b.newBox(.block, null, own);
        holder.flags.lines = true;
        holder.append(run);
        into.append(holder);
    }

    pub fn plainStyle(b: *Builder, parent: *const css.Style, end: f32) Error!*const css.Style {
        const style = b.pool.create(css.Style) orelse return error.OutOfMemory;
        const effects = b.pool.create(css.Effects) orelse return error.OutOfMemory;
        effects.* = .{
            .image_orientation_none = parent.effects.image_orientation_none,
            .list_style_image = parent.effects.list_style_image,
        };
        style.* = .{
            .font = parent.font,
            .text = parent.text,
            .list = parent.list,
            .painting = parent.painting,
            .custom = parent.custom,
            .box = try b.plainBox(parent),
            .edges = &plain_edges,
            .position = &plain_position,
            .background = &plain_background,
            .shape = &plain_shape,
            .generated = &plain_generated,
            .layout = &plain_layout,
            .effects = effects,
            .ui = try b.inheritedUi(parent.ui),
        };
        if (end != 0) {
            const edges = b.pool.create(css.Edges) orelse return error.OutOfMemory;
            edges.* = .{};
            const side: usize = if (parent.text.direction == .rtl) 3 else 1;
            edges.margin[side] = .{ .kind = .length_percentage, .value = .{ .px = end } };
            style.edges = edges;
        }
        return style;
    }

    /// The box group of a box no rule styles in `parent`: the initial
    /// one, but its effective zoom, the parent's (since 1.66).
    fn plainBox(b: *Builder, parent: *const css.Style) Error!*const css.Box {
        const zoom = box_mod.zoomOf(parent);
        if (zoom == 1) return &plain_box;
        const own = b.pool.create(css.Box) orelse return error.OutOfMemory;
        own.* = .{ .effective_zoom = zoom };
        return own;
    }

    /// The UI group as a child box that no rule styles has it: what is
    /// inherited of it - `accent-color`, `caret-color`, `caret-shape`,
    /// `caret-animation`, `interactivity`, `cursor` - as the parent's,
    /// the rest initial.
    fn inheritedUi(b: *Builder, parent: *const css.UI) Error!*const css.UI {
        const kept: css.UI = .{
            .accent_color_auto = parent.accent_color_auto,
            .accent_color = parent.accent_color,
            .caret_color_auto = parent.caret_color_auto,
            .caret_color = parent.caret_color,
            .caret_text_auto = parent.caret_text_auto,
            .caret_text = parent.caret_text,
            .caret_shape = parent.caret_shape,
            .caret_animation = parent.caret_animation,
            .interactivity = parent.interactivity,
            .cursor = parent.cursor,
            .cursor_image_count = parent.cursor_image_count,
            .cursor_images = parent.cursor_images,
        };
        if (std.meta.eql(kept, css.UI{})) return &css.no_ui;
        const ui = b.pool.create(css.UI) orelse return error.OutOfMemory;
        ui.* = kept;
        return ui;
    }

    /// `::before` or `::after`: a box of the content its style makes,
    /// into `into` - in `line` on the first formatted line, where it may
    /// be there.
    fn generate(b: *Builder, into: *Box, node: *const Node, style: *const css.Style, line: ?*const css.Style, which: box_mod.Pseudo, depth: u32) Error!void {
        _ = try b.generated(into, node, style, line, which, depth);
    }

    /// As `generate`: the box made, null for none.
    pub fn generated(b: *Builder, into: *Box, node: *const Node, style: *const css.Style, line: ?*const css.Style, which: box_mod.Pseudo, depth: u32) Error!?*Box {
        if (style.generated.content != .list) return null;
        // A box that holds MathML shows no pseudo-element, which is no
        // MathML element: a token does.
        if (into.math.holdsMath()) return null;
        const display = style.box.display;
        if (display.box == .none) return null;
        // One that is a list item counts `list-item` on (since 1.78).
        try b.counters.apply(style.generated, depth + 1, display.list_item and display.box != .contents);
        // A counter `::before` makes counts on in what follows it, the
        // element's children, as Blink counts (since 1.71).
        defer if (which != .before) b.counters.leave(depth);
        const box = try b.newBox(if (display.box == .contents) .@"inline" else kindOf(display), node, style);
        box.pseudo = which;
        // A list item: its marker (`nestedMarkerStyle`, since 1.78).
        if (display.list_item and display.box != .contents and box.kind != .@"inline") {
            box.flags.list_item = true;
            try b.makeMarker(box, node, try b.nestedMarkerStyle(style, which));
        }
        box.line = line;
        if (box.kind == .inline_block) box.flags.flow_root = true;
        // A formatting context of its own where an element's would be
        // (`establishesFlowRoot`): `display: flow-root`, one that
        // scrolls, one whose `align-content` is not `normal` - its
        // content moved as a whole (`flow.alignsContent`), beside
        // floats. An empty `flow-root` one no box its margins collapse
        // through, as Chrome 159 has it (since 1.78).
        if (box.kind == .block and display.box != .contents and establishesFlowRoot(style, false, true)) box.flags.flow_root = true;
        if (display.box != .contents) box.part = partOf(display);
        if (box.part != .none) box.flags.flow_root = true;
        const outer = if (box.part == .table) try b.wrapperOf(box, box.kind) else box;
        placeOutOfFlow(outer, style, into.style, true);
        if (outer != box) layerFlags(box, style, false, true);
        try b.attach(into, outer);
        try b.placed(outer);
        // Its text, and the pictures between (`url()`, `image-set()`).
        const g = style.generated;
        const count: usize = if (g.content_items != null) g.content_count else 0;
        var from: usize = 0;
        for (0..count) |i| {
            if (g.content_items.?[i].kind != .url) continue;
            try b.contentRun(box, node, style, line, which, from, i);
            try b.contentPicture(box, node, style, which, i);
            from = i + 1;
        }
        try b.contentRun(box, node, style, line, which, from, count);
        if (box.kind == .block or box.kind == .inline_block) try b.finish(box);
        if (outer != box) try b.finish(outer);
        return outer;
    }

    /// The text of the items `from` to `to` of a `content` list, into
    /// `box`; none where they write nothing.
    fn contentRun(b: *Builder, box: *Box, node: *const Node, style: *const css.Style, line: ?*const css.Style, which: box_mod.Pseudo, from: usize, to: usize) Error!void {
        // Generated content of any length, as Chrome writes it (since
        // 1.71): one longer than this in the builder's memory.
        var room: [1024]u8 = undefined;
        var w = counters_mod.Writer{ .buffer = &room, .memory = b.memory };
        defer w.deinit();
        var view = b.counters.view();
        const quote_depth = b.quote_depth;
        contentText(style, node, &view, &b.quote_depth, &w, from, to);
        if (w.len == 0) return;
        const run = try b.newBox(.text, node, style);
        run.flags.anonymous = true;
        run.text = (b.pool.dupeZ(w.written()) orelse return error.OutOfMemory)[0..w.len];
        run.pseudo = which;
        run.line = line;
        if (view.waits) {
            // Written again once the counters are known: it makes the
            // first line, and no first letter is taken out of it or
            // after it.
            box.append(run);
            try b.wait(run, style, node, view, quote_depth, false, from, to);
            if (!b.aside) if (b.containerAt(b.open.len - 1)) |at| {
                b.endLetter(at);
                b.formLine(at);
            };
        } else if (box.kind == .@"inline") {
            try b.addRun(box, run, line orelse style);
        } else {
            box.append(run);
        }
    }

    /// The picture of item `i` of a `content` list, into `box`: an
    /// anonymous replaced box of it, inline; nothing where it cannot be
    /// had. A gradient is not yet one.
    fn contentPicture(b: *Builder, box: *Box, node: *const Node, style: *const css.Style, which: box_mod.Pseudo, i: usize) Error!void {
        const chosen = contentImage(style, i) orelse return;
        const p = b.pictures orelse return;
        const address = mem.span(chosen.image.url orelse return);
        if (address.len == 0) return;
        const sheet: ?[]const u8 = if (chosen.image.base) |s| mem.span(s) else null;
        const had = try p.find(address, sheet) orelse return;
        const shown = try b.newBox(.inline_block, node, try b.plainStyle(style, 0));
        shown.zoom = box.zoom;
        shown.flags.anonymous = true;
        shown.flags.replaced = true;
        shown.pseudo = which;
        shown.picture = had;
        shown.density = chosen.density;
        try b.attach(box, shown);
        try b.placed(shown);
    }
};

/// What a `content` list says, as text, of its items `from` to `to`:
/// strings, attributes, counters in `view` and quotes, `quote_depth` the
/// quotes open; its pictures are boxes of their own.
fn contentText(style: *const css.Style, node: *const Node, view: *counters_mod.View, quote_depth: *u32, w: *counters_mod.Writer, from: usize, to: usize) void {
    const g = style.generated;
    const items = g.content_items orelse return;
    const end = @min(to, g.content_count);
    if (from >= end) return;
    view.flow = style.text;
    for (items[from..end]) |item| switch (item.kind) {
        .string => w.write(mem.span(item.text)),
        .attr => if (tree.attributeValue(node, mem.span(item.text))) |v| w.write(v),
        .counter => view.write(mem.span(item.text), mem.span(item.style), w),
        .counters => view.writeAll(mem.span(item.text), mem.span(item.style), mem.span(item.separator), w),
        .open_quote => {
            w.write(quoteOf(style, quote_depth.*, true));
            quote_depth.* += 1;
        },
        .close_quote => {
            if (quote_depth.* == 0) continue;
            quote_depth.* -= 1;
            w.write(quoteOf(style, quote_depth.*, false));
        },
        .no_open_quote => quote_depth.* += 1,
        .no_close_quote => quote_depth.* -|= 1,
        .url => {},
    };
}

/// The picture of item `i` of a `content` list - `image-set()`'s
/// choice - and its density; null where the item is no address.
fn contentImage(style: *const css.Style, i: usize) ?sources.Chosen {
    const e = style.effects;
    const images = e.content_images orelse return null;
    if (i >= e.content_image_count) return null;
    const chosen = sources.ofImageSet(images[i]) orelse return null;
    if (chosen.image.kind != .url) return null;
    return chosen;
}

/// The first item of a `content` list that is a picture; null for none.
fn firstPicture(style: *const css.Style) ?usize {
    const g = style.generated;
    const items = g.content_items orelse return null;
    for (items[0..g.content_count], 0..) |item, i| {
        if (item.kind == .url) return i;
    }
    return null;
}

/// The initial values of the groups an anonymous box does not inherit
/// (`plainStyle`).
pub const plain_box = css.Box{};
pub const plain_edges = css.Edges{};
pub const plain_position = css.Position{};
pub const plain_background = css.Background{};
pub const plain_shape = css.Shape{};
pub const plain_generated = css.Generated{};
pub const plain_layout = css.Layout{};

/// A list item's marker where its `content` is `normal`: the string of
/// its `list-style-type`, or `list-item` in that counter style.
fn markerText(style: *const css.Style, view: *counters_mod.View, w: *counters_mod.Writer) void {
    const kind = style.list.list_style_type.kind;
    if (kind == .none) return;
    const name = mem.span(style.list.list_style_type.name);
    if (kind == .string) return w.write(name);
    counters_mod.marker(view.styles, name, view.value("list-item"), style.text, w);
}

/// The part of a table a `display` makes.
pub fn partOf(display: css.Display) box_mod.Part {
    return switch (display.internal) {
        .table_row_group, .table_header_group, .table_footer_group => .row_group,
        .table_row => .row,
        .table_cell => .cell,
        .table_column_group => .column_group,
        .table_column => .column,
        .table_caption => .caption,
        .none => if (display.inside == .table) .table else .none,
        else => .none,
    };
}

/// White space alone that is no content of a table's (CSS Tables 3's
/// 3.9.1), dropped from `box`'s children: in a table's own part - a
/// table box, a row group, a row (`tabular`) - between its parts or at
/// its ends, elsewhere between two parts of a table. In a table's own
/// part white space kept by `white-space` goes too, as Blink gives text
/// of white space alone no box there (`CanHaveWhitespaceChildren`;
/// since 1.73).
fn dropSpaces(box: *Box, tabular: bool) void {
    var before: ?*Box = null;
    var at = box.first;
    while (at) |x| {
        if (!droppableSpace(x, tabular)) {
            before = x;
            at = x.next;
            continue;
        }
        // A run of white space, and what is after it.
        var end = x;
        while (end.next) |n| {
            if (!droppableSpace(n, tabular)) break;
            end = n;
        }
        const after = end.next;
        const from_ok = if (before) |p| p.part.tabular() else tabular;
        const to_ok = if (after) |n| n.part.tabular() else tabular;
        if (from_ok and to_ok) {
            if (before) |p| p.next = after else box.first = after;
            if (after == null) box.last = before;
        } else {
            before = end;
        }
        at = after;
    }
}

fn droppableSpace(box: *const Box, tabular: bool) bool {
    return if (tabular) isSpaceText(box) else isCollapsibleSpace(box);
}

/// The box a `display` makes.
pub fn kindOf(display: css.Display) box_mod.Kind {
    switch (display.internal) {
        .none => {},
        // A ruby's bases and annotations are inline boxes as they are
        // made; `ruby.zig` pairs them as their ruby is left.
        .ruby_base, .ruby_text, .ruby_base_container, .ruby_text_container => return .@"inline",
        else => return .block,
    }
    return switch (display.outside) {
        .block, .run_in => .block,
        .@"inline" => switch (display.inside) {
            .flow, .ruby, .math => .@"inline",
            else => .inline_block,
        },
    };
}

/// How a MathML element's math box lays out what it holds, by its name
/// (MathML Core's 3): an element MathML does not know is laid out as an
/// `<mrow>`, as Chrome makes it a `MathMLRowElement`.
fn mathOf(node: *const Node) box_mod.Math {
    const names = [_]struct { []const u8, box_mod.Math }{
        .{ "mi", .token },       .{ "mn", .token },                   .{ "mo", .token },
        .{ "mtext", .token },    .{ "ms", .token },                   .{ "mspace", .space },
        .{ "mfrac", .fraction }, .{ "msqrt", .sqrt },                 .{ "mroot", .root },
        .{ "mpadded", .padded }, .{ "msub", .sub },                   .{ "msup", .sup },
        .{ "msubsup", .subsup }, .{ "mmultiscripts", .multiscripts }, .{ "munder", .under },
        .{ "mover", .over },     .{ "munderover", .underover },
    };
    const name = tree.nameOf(node);
    for (names) |n| {
        if (mem.eql(u8, n[0], name)) return n[1];
    }
    return .row;
}

/// Whether a flex or grid container's child is an item alone, no part
/// of a run (`wrapFlexText`): a block; in a `-webkit-box` (`legacy`)
/// not an anonymous table its table parts make, nor a block that split
/// an inline box - both stay in the run they are in, as Blink keeps
/// them (since 1.55).
fn itemAlone(c: *const Box, legacy: bool) bool {
    if (c.kind != .block) return false;
    if (!legacy) return true;
    return !(c.flags.anonymous and c.part == .wrapper) and c.split_from == null;
}

/// An in-flow block-level box: one a block's children are stacked as,
/// not a box out of the flow.
fn inFlowBlock(box: *const Box) bool {
    return box.kind == .block and box.out == .none;
}

/// Where a box goes out of the flow (CSS 2's 9.3, CSS Logical 1's sides
/// of `float`), and what its style makes of it beside: positioned, a
/// stacking context, a box that cuts off and scrolls what it holds. A
/// box out of the flow is a flow root. `parent` is the style of the box
/// it goes into, whose direction says which side a logical one is; none
/// for the root, which stays in the flow. `overflows`: its overflow is
/// its own, not the viewport's.
pub fn placeOutOfFlow(box: *Box, style: *const css.Style, parent: ?*const css.Style, overflows: bool) void {
    const root = parent == null;
    layerFlags(box, style, root, overflows);
    if (root) return;
    // A box of a 3D rendering context positioned, or whose back is not
    // drawn, is a plane of its own, turned or not: a stacking context
    // (as Blink has it).
    const holder = parent.?;
    const flat_inline = holder.box.display.outside == .@"inline" and holder.box.display.inside == .flow;
    if (holder.effects.transform_style == .preserve_3d and !flat_inline and (box.flags.positioned or style.effects.backface_visibility == .hidden)) box.flags.stacking = true;
    // Only an element's box: a run of text, a break, is never out.
    if (box.kind != .block and box.kind != .inline_block) return;
    const l = style.layout;
    const rtl = parent.?.text.direction == .rtl;
    box.out = switch (l.position) {
        .absolute => .absolute,
        .fixed => .fixed,
        else => switch (l.float) {
            .none => .none,
            .left => .float_left,
            .right => .float_right,
            .inline_start => if (rtl) .float_right else .float_left,
            .inline_end => if (rtl) .float_left else .float_right,
        },
    };
    // A flex or grid container's child in the flow is an item: it floats
    // not, it lays out what it holds as a flow root, and its `z-index`
    // makes a stacking context, positioned or not (CSS Flexbox 1's 4,
    // 4.3; CSS Grid 2's 6.1, 6.4). A `-webkit-box`'s inline-level child
    // is none: it goes in a line of the anonymous item its run makes
    // (since 1.55).
    const d = parent.?.box.display;
    const legacy_inline = parent.?.layout.webkit_box and box.kind != .block;
    if (d.box == .normal and (d.inside == .flex or d.inside == .grid) and !box.out.absolutely() and !legacy_inline) {
        box.out = .none;
        box.flags.flow_root = true;
        if (!l.z_index_auto) box.flags.stacking = true;
        // And so does `will-change: z-index`, as a `z-index` would
        // (CSS Will Change 1's 3; Chrome 159, 1.72).
        if (willChangeNames(style, "z-index")) box.flags.stacking = true;
    }
    // A math box's child floats not either: it is in its row (MathML
    // Core's 2.1, since 1.53); `<math>` itself may.
    if (d.box == .normal and d.inside == .math and !box.out.absolutely()) box.out = .none;
    if (box.out != .none) {
        box.flags.flow_root = true;
        // An atomic inline taken out of the flow is a block (CSS 2's 9.7).
        if (box.kind == .inline_block) box.kind = .block;
    }
    // Layout and paint containment make a formatting context of its own
    // (CSS Contain 2's 3.2, 3.4), and so does a size container.
    if (box.kind == .block and (box_mod.layoutContained(box) or box_mod.sizeContainer(box))) box.flags.flow_root = true;
    // `content-visibility: hidden` skips what it holds (CSS Contain 2's
    // 4): a box it contains - not a table's.
    box.flags.skipped = style.containment.content_visibility == .hidden and box.part == .none and
        box_mod.containOf(box) & css.CSSCN_PAINT != 0;
}

/// Whether `will-change` names the property `name` (1.72).
pub fn willChangeNames(style: *const css.Style, name: []const u8) bool {
    const names = std.mem.span(style.layout.will_change.names orelse return false);
    var words = std.mem.tokenizeAny(u8, names, ", ");
    while (words.next()) |word| {
        if (std.ascii.eqlIgnoreCase(word, name)) return true;
    }
    return false;
}

/// What a box's style makes of it beside its place: positioned; a
/// stacking context (CSS Position 3's 4, CSS 2's 9.9.1, and what makes
/// one besides - opacity, a transform, a filter, `isolation`, a blend,
/// `will-change`); what is inside it cut off at its edges, and scrolled
/// (CSS Overflow 3), the root's overflow being the viewport's - and the
/// body's, where it is taken there (`overflows` false). Layout and paint
/// containment make a stacking context; paint containment cuts off what
/// it holds as `overflow: clip` does (CSS Contain 2's 3.2, 3.4).
pub fn layerFlags(box: *Box, style: *const css.Style, root: bool, overflows: bool) void {
    const l = style.layout;
    const b = style.box;
    if (box.kind == .text or box.kind == .line_break) return;
    const contained = box_mod.containOf(box);
    box.flags.positioned = l.position != .static;
    box.flags.stacking = root or
        (box.flags.positioned and !l.z_index_auto) or
        l.position == .fixed or l.position == .sticky or
        b.opacity < 1 or b.transform_count > 0 or b.filter_count > 0 or
        !style.effects.translate.none or !style.effects.rotate.none or !style.effects.scale.none or
        // CSS Transforms 2's 9 and 10: a `perspective` and
        // `preserve-3d` make one too, of a box that may be turned.
        box.kind != .@"inline" and (!style.effects.perspective.none or style.effects.transform_style == .preserve_3d) or
        style.effects.offset_path.kind != .none or style.effects.backdrop_filter_count > 0 or style.effects.clip_path.kind != .none or
        style.effects.mask_image_count > 0 and style.effects.mask_images.?[0].kind != .none or
        b.isolation == .isolate or b.mix_blend_mode != .normal or
        b.clip_path != null or b.mask_image != null or
        l.will_change.stacking or contained & (css.CSSCN_LAYOUT | css.CSSCN_PAINT) != 0 or
        // `will-change` naming `position`, which made fixed or sticky
        // makes one, or `z-index` of a box positioned, where it would
        // (CSS Will Change 1's 3; Chrome 159, 1.72).
        willChangeNames(style, "position") or (box.flags.positioned and willChangeNames(style, "z-index"));
    if (root or !overflows) return;
    // Overflow is a block container's or an inline block's - not a
    // table's rows', row groups' or columns', as Chrome 158 has it (CSS
    // Overflow 3's 3; html.library 1.61).
    if (box.kind == .@"inline" or box.flags.replaced) return;
    // Nor a frameset's, which neither clips nor scrolls (Blink's
    // `LayoutFrameSet`; since 1.75).
    if (box.node) |n| if (tree.isHtml(n, .frameset)) return;
    switch (box.part) {
        .row, .row_group, .column, .column_group => return,
        else => {},
    }
    const o = box_mod.usedOverflow(b.overflow_x, b.overflow_y);
    box.flags.clips = o[0] != .visible or o[1] != .visible or contained & css.CSSCN_PAINT != 0;
    box.flags.scrolls = box_mod.scrollsAlong(o[0]) or box_mod.scrollsAlong(o[1]);
}

/// Whether an element's box is its fieldset's rendered legend (HTML's
/// rendering, 15.3.13): a `<legend>` that is a child of a `<fieldset>`
/// whose box holds it - a block or an inline block, a flex box or a
/// grid too (since 1.55; `fieldsetDisplay`), not a field; through
/// elements that make no box (`display: contents`) -, neither floated
/// nor positioned absolutely, `into` its fieldset's box (one that is a
/// table, a ruby or MathML is none, as its builder has it). The first
/// such legend only (`Open.legend`). Laid out in its fieldset's
/// block-start border, not in its flow (`flow.layOutLegend`); since
/// 1.54.
fn rendersLegend(node: *const Node, style: *const css.Style, into: *const Box) bool {
    if (!tree.isHtml(node, .legend)) return false;
    const up = into.node orelse return false;
    if (!tree.isHtml(up, .fieldset)) return false;
    if (into.flags.anonymous or into.flags.replaced or into.part != .none or into.field != .none) return false;
    if (into.kind != .block and into.kind != .inline_block) return false;
    return style.layout.float == .none and style.layout.position != .absolute and style.layout.position != .fixed;
}

/// The display a fieldset's box is made by, as Chrome 158 makes it
/// (HTML's rendering, 15.3.13; since 1.55): a flex box or a grid as its
/// own says - the anonymous box its content is in is that, its rendered
/// legend no item (`flow.layOutLegend`) -; else an inline block where
/// it is inline-level - `inline`, `inline-table`, `ruby`, the `math`
/// Chrome computes `inline` -, else a flow root - `table`, a table's
/// parts, `list-item` (without a marker), `ruby` blocks -; `none` and
/// `contents` as they are.
fn fieldsetDisplay(d: css.Display) css.Display {
    if (d.box != .normal) return d;
    if (d.internal == .none and (d.inside == .flex or d.inside == .grid)) return .{ .outside = d.outside, .inside = d.inside, .box = d.box };
    const inline_level = d.internal == .none and d.outside == .@"inline";
    return .{ .outside = if (inline_level) .@"inline" else .block, .inside = .flow_root, .box = d.box };
}

/// The display a fieldset's rendered legend's box is made by, as Chrome
/// 158 makes it (HTML's rendering, 15.3.13; since 1.55): blockified - a
/// table's or a ruby's part a block, an inline-level box a block-level
/// one of the same inside (`inline` a block, `inline-block` a block, an
/// inline table a table, an inline flex box or grid one that is a
/// block, `ruby` a block that is a ruby) -; `none` and `contents` as
/// they are.
fn legendDisplay(d: css.Display) css.Display {
    if (d.box != .normal) return d;
    var out = d;
    if (d.internal != .none) return .{ .outside = .block, .inside = .flow, .list_item = d.list_item, .box = d.box };
    out.outside = .block;
    if (out.inside == .flow_root) out.inside = .flow;
    return out;
}

/// A block that begins a block formatting context: the root, a flow
/// root, a table, a flex box, a grid, one whose `align-content` is not
/// `normal` (CSS Box Alignment 3's 5.1, as Chrome 158 has it: its
/// children's margins kept in, its floats its own, beside those outside
/// it; since 1.54), one whose overflow scrolls - `clip` makes none (CSS
/// Overflow 3's 3.1) -, where it is its own (`overflows`).
fn establishesFlowRoot(style: *const css.Style, root: bool, overflows: bool) bool {
    if (root) return true;
    const d = style.box.display;
    if (d.inside != .flow) return true;
    if (d.internal != .none) return true;
    if (style.box.align_content != .normal) return true;
    if (!overflows) return false;
    return box_mod.scrollsAlong(style.box.overflow_x) or box_mod.scrollsAlong(style.box.overflow_y);
}

/// A details's first summary child: the one it shows above its content.
fn firstSummary(node: *const Node) ?*const Node {
    var child = node.first;
    while (child) |c| : (child = c.next) {
        if (tree.isHtml(c, .summary)) return c;
    }
    return null;
}

/// An option's label where it shows it in place of its text: an option
/// of a list, or of a group in one, whose `label` is not empty.
fn listLabel(option: *const Node) ?[]const u8 {
    const label = tree.attributeValue(option, "label") orelse return null;
    if (label.len == 0) return null;
    const select = fields.optionSelect(option) orelse return null;
    return if (fields.isList(select)) label else null;
}

/// A select's first child element where it is a `<button>`: what its
/// button shows where its appearance is `base-select` (since 1.77).
fn selectButton(select: *const Node) ?*const Node {
    var at = select.first;
    while (at) |n| : (at = n.next) {
        if (n.kind != tree.ELEMENT) continue;
        return if (tree.isHtml(n, .button)) n else null;
    }
    return null;
}

/// A group of options in a select shown as a list.
fn inList(group: *const Node) bool {
    const select = fields.groupSelect(group) orelse return false;
    return fields.isList(select);
}

/// The elements whose content is not laid out as boxes.
/// What an `<img>` whose picture cannot be had shows, as Chrome 158
/// shows it (since 1.56; HTML's rendering, 15.4.2). One that names no
/// picture and has no text to say is a replaced element with none - of
/// the size the page gives it, drawn as a light grey line around its
/// content box (`paint.zig`), nothing where it is given no size. Any
/// other shows Blink's fallback content: a replaced element where the
/// page gives it a size and it has no `alt` (any in quirks mode) - a
/// frame of that size, with a silver border and the icon of a broken
/// picture in it where neither side given in pixels is less than 18,
/// then its text -; else, as an element that is not replaced, the icon
/// where it says something or names a picture, then its text - its
/// `alt`, its `title` where it has none.
pub const Missing = struct {
    /// Shown by its fallback content; else a replaced element without
    /// its picture, where `sized`.
    fallback: bool = false,
    /// Given a width and a height, or one with an `aspect-ratio`.
    sized: bool = false,
    /// Shown as a replaced element: in a frame of the size it is given.
    frame: bool = false,
    /// The frame's border shown.
    border: bool = false,
    /// The icon of a broken picture shown.
    icon: bool = false,
    /// What it says.
    text: ?[]const u8 = null,
};

/// What the `<img>` `node`, in `style`, shows where its picture cannot
/// be had (`Missing`): `named` where it names a picture, `says` its text
/// (Blink's `AltText`).
fn missingOf(node: *const Node, style: *const css.Style, named: bool, quirks: bool, says: ?[]const u8) Missing {
    const bx = style.box;
    const alt = tree.attributeValue(node, "alt");
    const both = bx.width.kind != .auto and bx.height.kind != .auto;
    const one = bx.width.kind != .auto or bx.height.kind != .auto;
    // A ratio given - `auto` with one too, as the `width` and `height`
    // attributes give it.
    const ratio = bx.aspect_ratio.width > 0 and bx.aspect_ratio.height > 0;
    var ms = Missing{ .sized = both or (ratio and one) };
    ms.text = if (says) |words| (if (words.len > 0) words else null) else null;
    if (!named and ms.text == null) return ms;
    ms.fallback = true;
    ms.frame = ms.sized and (alt == null or alt.?.len == 0 or quirks);
    if (ms.frame) {
        const small = smallerThanIcon(bx.width) or smallerThanIcon(bx.height);
        ms.border = !small;
        ms.icon = !small;
    } else {
        // It shows nothing where it says nothing - where it names a
        // picture, where its text is empty (Blink's
        // `ImageRepresentsNothing`).
        const src = tree.attributeValue(node, "src") orelse "";
        ms.icon = if (src.len > 0) !(says != null and says.?.len == 0) else ms.text != null;
    }
    return ms;
}

/// Whether a side given in pixels is too small for the icon of a broken
/// picture and its frame: less than 18 pixels (Blink's
/// `ImageSmallerThanAltImage`).
fn smallerThanIcon(size: css.Size) bool {
    if (size.kind != .length_percentage) return false;
    const v = size.value;
    if (v.kind != .length or v.expression != null) return false;
    return v.px < 18;
}

/// The icon of a broken picture Chrome 158 shows for an `<img>` without
/// its picture, 16 pixels square: Chromium's `broken_image.png`, its
/// pixels as Chrome draws them, read off its drawings on white and on
/// black (artwork of The Chromium Authors, BSD-licensed: see
/// THIRD_PARTY_NOTICES.md).
pub const broken_icon = "data:image/png;base64," ++
    "iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAYAAAAf8/9hAAACOUlEQVR42o2S3U9S" ++
    "YRzHn6tq/RP+G9hFbN3XXc2yzYvmuuu2WRcuZNhSkzeRBA8IF61aMMBWWBOyqbwI" ++
    "yJsSIAgiaCWiICCQ385zCoaLGt/tc/E8z/l89zvnPESv16Nb1Gq1kBBygbRHp9Mj" ++
    "kcrhqHz2H37iw8InWgCGYfSsdrFVMDenQzCaxdZeHdFsZxL7NZjefYTL5UIsFodG" ++
    "o/3Mqpe4Aq1WC8/GLoLpGryJU2x/q4OmWjvj1pRwqgqDeYEroMnlcmyJZpvVLxOG" ++
    "0cAd3kUgdYps/rfcniArh1jeGN9DIpG0kEqloC6ZnWW4AvquneJPVuGJlRDPVrFf" ++
    "qCNfbOCw1MDe92NQl6hUarhDGfgSVTijJx1xx07Y8zI7TQXhdAWRTBXRVAHUJTMz" ++
    "KjiDO/BsVbASKXWFK1aGP34I6hKl8gUcgR2sxctY3ih2BZ0qkm0kub+gUExj1Z+G" ++
    "K1rGl1CRYyl0DFvwACZvCBZvBLbAj9bZH2ytezA1pcAKW+BgR7P7C7CsRTG+OI1b" ++
    "r3joM/Ry3DfdhHLpNazeDOzrR5pzN1Emk2PZl8bqZgkvHQ48tg61xHb6DVdx13ht" ++
    "uOnJ5fIe6hKpVMYWpGBe9+GR9WFHmXLbwBtoyps58D1f86AuEYulsDr9ENkF6Dfy" ++
    "/yH38pvyg/l7A6O2p3BHDkBdMjkpxhPzEAbnb3SU77y90tOU+4y8Ybo3aLmOicVx" ++
    "TIifg4hEoxgZEf6FQCBMtn8rdq0594xQiGdjY/gFxkXOFl5WHvkAAAAASUVORK5C" ++
    "YII=";

/// Whether the tree under `top` holds at least `least` elements, its
/// shadow trees' not counted: counted no further.
pub fn holdsAtLeast(top: *const Node, least: usize) bool {
    var count: usize = 0;
    var at: ?*const Node = top;
    while (at) |n| : (at = tree.nextInTree(n, top)) {
        if (n.kind != tree.ELEMENT) continue;
        count += 1;
        if (count >= least) return true;
    }
    return false;
}

/// Whether `text-decoration-line` draws a line: under, over or through.
fn decorates(lines: css.DecorationLine) bool {
    return lines.underline or lines.overline or lines.line_through;
}

fn isReplaced(node: *const Node) bool {
    if (node.space == tree.NS_SVG) return tree.isNamed(node, tree.NS_SVG, "svg");
    return switch (tree.tagIn(node)) {
        .img, .video, .canvas, .iframe, .frame, .embed, .audio, .input, .select, .textarea, .meter, .progress => true,
        else => false,
    };
}

/// Whether a box is text of nothing but white space that collapses.
fn isCollapsibleSpace(box: *const Box) bool {
    if (box.style.text.white_space_collapse != .collapse) return false;
    return isSpaceText(box);
}

/// A text of white space alone, which `white-space` acts on.
fn isSpaceText(box: *const Box) bool {
    if (box.kind != .text or box.pseudo != .none) return false;
    for (box.text[box.text_from..]) |c| switch (c) {
        ' ', '\t', '\n', '\r', '\x0C' => {},
        else => return false,
    };
    return true;
}

/// A block container: a block, or an inline block, whose children are
/// laid out in it - not a picture's.
fn isContainer(box: *const Box) bool {
    if (box.flags.replaced) return false;
    if (box.kind != .block and box.kind != .inline_block) return false;
    const inside = box.style.box.display.inside;
    return inside == .flow or inside == .flow_root;
}

/// Whether a run of text shows anything a line is made for: more than
/// white space that collapses away.
fn showsText(run: *const Box) bool {
    const text = run.text[run.text_from..];
    if (text.len == 0) return false;
    if (run.style.text.white_space_collapse != .collapse) return true;
    for (text) |c| switch (c) {
        ' ', '\t', '\n', '\r', '\x0C' => {},
        else => return true,
    };
    return false;
}

/// Whether text in `style` keeps its line feeds.
fn preservesBreaks(style: *const css.Style) bool {
    return switch (style.text.white_space_collapse) {
        .collapse => false,
        else => true,
    };
}

/// Whether any text from `first` up to `stop`, or in them, has a style
/// of the first formatted line.
fn runHasLine(first: *Box, stop: ?*Box) bool {
    var at: ?*Box = first;
    while (at != stop) {
        const box = at.?;
        if (box.line != null) return true;
        if (box.first) |child| {
            if (runHasLine(child, null)) return true;
        }
        at = box.next;
    }
    return false;
}

/// `box` put before `next` among its parent's children.
fn insertBefore(next: *Box, box: *Box) void {
    const parent = next.parent.?;
    box.parent = parent;
    box.next = next;
    if (parent.first == next) {
        parent.first = box;
        return;
    }
    var at = parent.first.?;
    while (at.next != next) at = at.next.?;
    at.next = box;
}

/// How much of `text` its first letter takes, as Blink takes it
/// (`FirstLetterLength`, CSS Pseudo 4's 2.2): the spaces before it, the
/// punctuation before it and any typographic space between that, one
/// cluster, and the punctuation after it that is not opening or a dash,
/// with the typographic space between that is no word separator. 0
/// where it has none - spaces alone, or what follows the punctuation is
/// a space. `state` goes on from text to text: punctuation alone
/// leaves it `started`, the letter it is in the next text.
fn firstLetterLength(unicode_base: *UnicodeBase, text: []const u8, preserve_breaks: bool, state: *LetterState) usize {
    var length: usize = 0;
    if (text.len == 0) return 0;
    if (state.* == .not_started) {
        while (length < text.len and isLetterSpace(text, length, preserve_breaks)) length += charLength(text, length);
        if (length == text.len) return 0;
    }
    while (length < text.len) {
        const char = charAt(text, length);
        const class = unicode_base.CharClass(char);
        const punctuation = class == .punctuation or class == .dash or class == .open;
        const space = state.* == .started and class == .space and char != 0x3000;
        if (!punctuation and !space) break;
        length = unicode_base.ClusterEnd(text.ptr, text.len, length);
        state.* = .started;
    }
    if (length == text.len and state.* == .started) return length;
    state.* = .finished;
    if (isLetterSpace(text, length, preserve_breaks) or text[length] == '\n' or text[length] == '\r') return 0;
    length = unicode_base.ClusterEnd(text.ptr, text.len, length);
    var with_space = length;
    while (with_space < text.len) {
        const char = charAt(text, with_space);
        const class = unicode_base.CharClass(char);
        if (class == .space and !isWordSeparator(char) and char != 0x3000) {
            with_space = unicode_base.ClusterEnd(text.ptr, text.len, with_space);
        } else if (class == .punctuation) {
            with_space = unicode_base.ClusterEnd(text.ptr, text.len, with_space);
            length = with_space;
        } else break;
    }
    return length;
}

/// Blink's spaces before a first letter: white space - a line feed kept
/// not -, and the no-break space.
fn isLetterSpace(text: []const u8, at: usize, preserve_breaks: bool) bool {
    const char = charAt(text, at);
    return switch (char) {
        ' ', '\t', 0x0C, 0xA0 => true,
        '\n', '\r' => !preserve_breaks,
        else => false,
    };
}

/// The spaces CSS Text calls word separators, which do not go with a
/// first letter after it.
fn isWordSeparator(char: u32) bool {
    return switch (char) {
        0x20, 0xA0, 0x1361, 0x10100, 0x10101, 0x1039F, 0x1091F => true,
        else => false,
    };
}

fn charAt(text: []const u8, at: usize) u32 {
    return utf8.read(text[at..]).char;
}

fn charLength(text: []const u8, at: usize) usize {
    return @max(1, utf8.read(text[at..]).length);
}

/// The quote of a level, as `quotes` gives it: its own list, or for
/// `auto` the English ones.
fn quoteOf(style: *const css.Style, depth: u32, open: bool) []const u8 {
    const q = style.text.quotes;
    switch (q.kind) {
        .none => return "",
        .list => {
            const strings = q.strings orelse return "";
            const pairs = q.count / 2;
            if (pairs == 0) return "";
            const level = @min(depth, pairs - 1);
            return mem.span(strings[level * 2 + @intFromBool(!open)]);
        },
        else => {
            const auto = [_][]const u8{ "\u{201C}", "\u{201D}", "\u{2018}", "\u{2019}" };
            const level: usize = @min(depth, 1);
            return auto[level * 2 + @intFromBool(!open)];
        },
    }
}

test "the first letter: the punctuation around it, from text to text" {
    const testing = std.testing;
    const unicode_base = @import("../tests/_unicode.zig").base();
    const Case = struct { text: []const u8, length: usize, state: LetterState = .finished };
    const cases = [_]Case{
        .{ .text = "Hello", .length = 1 },
        // The spaces before it go with it, a line feed too where it
        // collapses.
        .{ .text = "  \nHello", .length = 4 },
        .{ .text = "\"(Quoted)", .length = 3 },
        // After it, punctuation that is not opening or a dash.
        .{ .text = "W. Shakespeare", .length = 2 },
        .{ .text = "x) y", .length = 2 },
        .{ .text = "T-shirt", .length = 1 },
        .{ .text = "x(y", .length = 1 },
        .{ .text = "-x", .length = 2 },
        // Typographic space between it and punctuation, but not a word's.
        .{ .text = "x\u{2009}.", .length = 5 },
        .{ .text = "x .", .length = 1 },
        // Before it any space but the ideographic one.
        .{ .text = "\u{AB} B", .length = 4 },
        // Punctuation alone: its letter is in the next text.
        .{ .text = "\u{BB} ", .length = 3, .state = .started },
        // None: spaces alone, or a space after the punctuation's end.
        .{ .text = "   ", .length = 0, .state = .not_started },
        .{ .text = "\u{BB}\n", .length = 0 },
        .{ .text = "", .length = 0, .state = .not_started },
    };
    for (cases) |case| {
        var state: LetterState = .not_started;
        try testing.expectEqual(case.length, firstLetterLength(unicode_base, case.text, false, &state));
        try testing.expectEqual(case.state, state);
    }
    // A kept line feed is no space before it.
    var state: LetterState = .not_started;
    try testing.expectEqual(@as(usize, 0), firstLetterLength(unicode_base, "\nx", true, &state));
    // Punctuation from a text before, its letter in this one.
    state = .started;
    try testing.expectEqual(@as(usize, 1), firstLetterLength(unicode_base, "Before", false, &state));
}
