// SPDX-License-Identifier: MIT
//! A page: a document styled, made into boxes, laid out for a viewport
//! and painted into a display list (the plan's §3.5) - what
//! html.library's page calls are made of.
//!
//! **Its style sheets**, in the cascade's order: the system's (the HTML
//! standard's rendering rules, `look.zig`, those for quirks mode where
//! the document is in it, and for a page with no look of its own the
//! system's look for documents where the program asks for it), the
//! user's, and the page's own - each `<style>`, and each `<link
//! rel="stylesheet">` the program's hook fetches - in the order of the
//! tree; those in a shadow tree in shadow-including tree order, each
//! read as its tree's (`CSSA_Tree`), which it styles alone - the trees
//! numbered from 1 as they are met (`trees`).
//!
//! **Its pictures**, each fetched and made once through the picture
//! seam - an `<img>`'s as its box is made, a background's as it is
//! painted -, and kept until the page is destroyed (`pictures.zig`). A
//! `url()` is read against the address of the sheet it is written in:
//! a `<link>`'s, where the fetch hook found it; the page's own, and its
//! `<base>`, for a `<style>`, a `style` attribute and a hint.
//!
//! **Laid out again** for another viewport: styled again first, since
//! media queries and the viewport's units may say something else; for
//! the same one, only laid out.
//!
//! **MathML** (since 1.53): its user-agent sheet (`look.mathml`) is
//! added after HTML's and SVG's for a page that holds MathML - when it
//! is made, or when it is first styled holding some, as Chrome adds its
//! own as it first meets a MathML element.

const std = @import("std");
const mem = std.mem;
const ascii = std.ascii;
const css = @import("sdk").css;
const sdk_html = @import("sdk").html;
const vector = @import("sdk").vector;
const UnicodeBase = @import("sdk").interface.unicode.UnicodeBase;
const caption_prefs = @import("sdk").prefs.captions;
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const Pool = memory_mod.Pool;
const tree = @import("../tree.zig");
const states = @import("../states.zig");
const seam = @import("seam.zig");
const box_mod = @import("box.zig");
const build_mod = @import("build.zig");
const flow = @import("flow.zig");
const paint = @import("paint.zig");
const custom_bars = @import("custom_bars.zig");
const fx_mod = @import("fx.zig");
const space_mod = @import("space.zig");
const forms_mod = @import("forms.zig");
const submit_mod = @import("submit.zig");
const top_mod = @import("top.zig");
pub const scrolling = @import("scrolling.zig");
const scroll_boxes = @import("scroll_boxes.zig");
const visited_mod = @import("visited.zig");
/// How a page asks which of its links were visited (`Options.visited`,
/// since 1.78).
pub const VisitedAsk = visited_mod.Ask;
pub const fragment = @import("fragment.zig");
const act = @import("act.zig");
const look = @import("look.zig");
const line = @import("line.zig");
const pictures_mod = @import("pictures.zig");
const inline_svg = @import("inline_svg.zig");
const svg_filter = @import("svg_filter.zig");
const external_mod = @import("external.zig");
const media_mod = @import("media.zig");
const cues_mod = @import("cues.zig");
const walk = @import("../walk.zig");
const flat = @import("../flat.zig");
const position = @import("position.zig");
const columns_mod = @import("columns.zig");
const restyle = @import("restyle.zig");
const langfont = @import("langfont.zig");
const animate_mod = @import("animate.zig");
const timelines = @import("timelines.zig");
pub const damage_mod = @import("damage.zig");
/// The documents its frames show (since 1.75).
pub const nested = @import("nested.zig");
const imagemap = @import("imagemap.zig");
const marquee_mod = @import("marquee.zig");
/// A document's `<meta http-equiv=refresh>` (since 1.75).
pub const refresh = @import("refresh.zig");

const Box = box_mod.Box;
const Node = tree.Node;

pub const Error = memory_mod.PageError;

/// The system's look for documents (`Options.system`).
pub const System = look.System;

/// What fetches what a page names: a style sheet's bytes from its
/// address as the page writes it, read against the page's own and
/// against `base`, the page's `<base href>` where it has one; null where
/// they cannot be had. `release` gives the bytes back. `resolve` reads
/// an address as `fetch` does, into `into` with a NUL after it: where
/// the sheet is, which its `url()`s are read against; null where it
/// cannot be read or does not fit.
/// What reads the files a file field holds (`Options.files`).
pub const Files = submit_mod.Files;

pub const Fetch = struct {
    context: *anyopaque,
    fetch: *const fn (context: *anyopaque, address: []const u8, base: ?[]const u8) ?[]const u8,
    release: *const fn (context: *anyopaque, bytes: []const u8) void,
    resolve: *const fn (context: *anyopaque, address: []const u8, base: ?[]const u8, into: []u8) ?[:0]const u8,
};

/// The longest address of a sheet a page keeps with it; a longer one's
/// `url()`s are read against the page's.
pub const most_address = 2048;

pub const Options = struct {
    styler: seam.Styler,
    fonts: seam.Fonts,
    /// unicode.library: what a character is, where a text's clusters,
    /// words and lines break, its full case.
    unicode_base: *UnicodeBase,
    /// The screen: its ground, DPI, `medium`, palette; the viewport is
    /// `layOut`'s.
    settings: seam.Settings = .{},
    /// A style sheet of the user's, between the system's and the page's.
    user_sheet: ?[]const u8 = null,
    /// The user's settings of captions (`sdk.prefs.captions`, since
    /// 1.66): over what the page's `::cue` rules give its cues, as
    /// Chrome's caption settings are (`cues.zig`); null for none.
    captions: ?caption_prefs.Settings = null,
    /// The system's look for documents, for a page with no look of its
    /// own (decision B); null for the standard's defaults on every page.
    system: ?look.System = null,
    fetch: ?Fetch = null,
    /// What fetches and makes the pictures the page names; none, and
    /// every picture is missing.
    pictures: ?seam.Pictures = null,
    /// What reads the files a file field holds, for a form sent with
    /// them; none, and they are sent empty.
    files: ?submit_mod.Files = null,
    /// What tells the time, in nanoseconds, for `Page.took`; none, and
    /// nothing is timed.
    clock: ?*const fn () u64 = null,
    /// What tells the page's time, in seconds, for its animations and
    /// transitions (`animate.zig`); none, and it stands still at 0.
    seconds: ?seam.Seconds = null,
    /// What measures the paths boxes are moved along (`offset-path`);
    /// none, and they are moved along a ray alone.
    paths: ?seam.Paths = null,
    /// What judges a field's value by its `pattern`; none, and no
    /// `pattern` is a constraint.
    patterns: ?seam.Patterns = null,
    /// Where a word of text in `hyphens: auto` may break with a hyphen;
    /// none, and it breaks only where it has a soft hyphen, as in
    /// `manual`.
    hyphenation: ?seam.Hyphenation = null,
    /// What fetches, makes and plays the films and sounds its `<video>`
    /// and `<audio>` elements name (since 1.58); none, and none is
    /// played: posters and controls are shown standing.
    media: ?seam.Media = null,
    /// What the program does for the media elements' controls that the
    /// page cannot - picture in picture, a download, the settings of
    /// captions - (since 1.65); none, and those rows do nothing.
    media_hooks: ?seam.MediaHooks = null,
    /// Whether the styles keep `text-justify` (css.library 1.39 and
    /// later, since 1.68); false for an older one, whose `css.Text` has
    /// its padding there: every justified line widens as `auto` has it.
    text_justify: bool = true,
    /// Whether the styles keep `text-box-trim` and `text-box-edge`
    /// (css.library 1.41 and later, since 1.71); false for an older one,
    /// whose structs end before them: no line is trimmed.
    text_box: bool = true,
    /// Whether the styles keep `baseline-source` (css.library 1.41 and
    /// later, since 1.71); false for an older one: an inline block is
    /// aligned by the baseline `auto` gives it.
    baseline_source: bool = true,
    /// Whether the styles keep `initial-letter` (css.library 1.42 and
    /// later, since 1.72); false for an older one, whose `css.Layout`
    /// ends before it: a `::first-letter` is an inline box as before.
    initial_letter: bool = true,
    /// Whether the styles keep anchor positioning (css.library 1.42 and
    /// later, since 1.72: `css.Position.anchor_name` on, `CalcValueWith`,
    /// `StylePositionTry`); false for an older one, whose `css.Position`
    /// ends before them: nothing is placed by an anchor.
    anchors: bool = true,
    /// Whether the styles keep `clip` (css.library 1.42 and later, since
    /// 1.72); false for an older one, whose `css.Effects` ends before
    /// it: no box is clipped by one.
    clip_rect: bool = true,
    /// Whether the styles keep gap decorations (css.library 1.42 and
    /// later, since 1.72: `css.Style.gaps`); false for an older one: a
    /// multi-column container's column rule alone is drawn.
    gaps: bool = true,
    /// Whether the styles keep `margin-trim` (css.library 1.43 and
    /// later, since 1.73); false for an older one, whose `css.Layout`
    /// ends before it: no margin is trimmed.
    margin_trim: bool = true,
    /// Whether the styles keep `corner-shape` (css.library 1.43 and
    /// later, since 1.73); false for an older one, whose `css.Edges`
    /// ends before it: every corner is round.
    corner_shape: bool = true,
    /// Whether the styles keep `text-decoration-inset` (css.library 1.43
    /// and later, since 1.73); false for an older one, whose `css.Box`
    /// ends before it: no decoration line is inset.
    decoration_inset: bool = true,
    /// Whether the styles keep `text-autospace` (css.library 1.43 and
    /// later, since 1.73); false for an older one, whose `css.Text` ends
    /// before it: no space is put between ideographs and letters.
    text_autospace: bool = true,
    /// Whether the styles keep `text-fit` (css.library 1.43 and later,
    /// since 1.73); false for an older one, whose `css.Text` ends before
    /// it: no line is grown or shrunk to fit.
    text_fit: bool = true,
    /// Whether the styles keep `border-shape` (css.library 1.43 and
    /// later, since 1.73); false for an older one, whose `css.Effects`
    /// ends before it: no border is shaped.
    border_shape: bool = true,
    /// Whether `background-clip` reads `border-area` (css.library 1.43
    /// and later, since 1.73); false for an older one: no background is
    /// clipped to its border's area.
    border_area: bool = true,
    /// Whether the styles keep `flex-wrap: balance` and `flex-line-count`
    /// (css.library 1.43 and later, since 1.73); false for an older one,
    /// whose `css.Layout` ends before them: every flex line is filled
    /// greedily.
    flex_balance: bool = true,
    /// Whether the styles keep the user agent's quirky margins
    /// (`css.Layout.margin_quirk`, css.library 1.44 and later, since
    /// 1.74); false for an older one, which reads no `__qem`: no margin
    /// is passed over.
    margin_quirk: bool = true,
    /// Whether the styles keep `-webkit-text-security` (`css.Text.
    /// text_security`, css.library 1.44 and later, since 1.74); false for
    /// an older one, whose `css.Text` ends before it: no text is masked.
    text_security: bool = true,
    /// Whether the styles keep `-webkit-box-reflect` (`css.Effects.
    /// box_reflect`, css.library 1.44 and later, since 1.74); false for
    /// an older one, whose `css.Effects` ends before it: no box is
    /// reflected.
    box_reflect: bool = true,
    /// Whether the styles keep `object-view-box` (`css.Effects.
    /// object_view_box`, css.library 1.47 and later, since 1.77); false
    /// for an older one, whose `css.Effects` ends before it: every
    /// picture shows whole.
    object_view_box: bool = true,
    /// Whether the styles know `appearance: base-select`'s pseudo-
    /// elements (`css.Pseudo.picker_select`, `picker_icon`, `checkmark`,
    /// css.library 1.47 and later, since 1.77); false for an older one,
    /// whose `css.Pseudo` ends before them: every `<select>` is drawn as
    /// `auto`.
    base_select: bool = true,
    /// Whether the styles know `::permission-icon` (`css.Pseudo.
    /// permission_icon`, css.library 1.47 and later, since 1.77); false
    /// for an older one: a permission element's icon as the system's
    /// sheet styles it.
    permission_icon: bool = true,
    /// Whether the styles know the scroll markers and buttons
    /// (`css.Pseudo.scroll_marker` and the rest, `ElementState.
    /// target_current`, css.library 1.47 and later, since 1.77); false
    /// for an older one, whose enums and structs end before them: no
    /// box gets markers or buttons (`scroll_boxes.zig`).
    scroll_markers: bool = true,
    /// A frame's page (`nested.zig`, since 1.75): what its addresses are
    /// read against - its document's own address, read against its
    /// page's, or for a `srcdoc` document its page's `<base>` -, its own
    /// `<base>` read against it; null for a page a program made, whose
    /// addresses the fetch hook reads against its own address.
    address: ?[]const u8 = null,
    /// Whether the styles keep `frame-sizing` (`css.Layout.frame_sizing`,
    /// css.library 1.45 and later, since 1.75); false for an older one,
    /// whose `css.Layout` ends before it: no frame is sized by its
    /// content.
    frame_sizing: bool = true,
    /// Whether the styles keep both pictures of a `-webkit-cross-fade()`
    /// (`css.ImageKind.cross_fade`, css.library 1.45 and later, since
    /// 1.75); false for an older one, which keeps the picture it shows
    /// more of.
    cross_fade: bool = true,
    /// Whether the styles keep SVG 2's geometry properties (`css.Shape.
    /// x` ... `d`, css.library 1.49 and later, since 1.79); false for an
    /// older one, whose `css.Shape` ends before them: an inline svg's
    /// shapes are drawn by their attributes alone.
    svg_geometry: bool = true,
    /// The document Chrome makes of a picture shown in a frame
    /// (`nested.madeOf`, since 1.79): its picture fetches what it names
    /// in other files - an SVG document's -, as a page's never does
    /// (`pictures.Pictures.fetches`).
    picture_document: bool = false,
    /// Whether the styles know the scroll bars' parts (`css.Pseudo.
    /// webkit_scrollbar` ... `webkit_resizer`, `ElementState.bar_*`,
    /// css.library 1.49 and later, since 1.79); false for an older one,
    /// whose enums end before them: every bar is the system's
    /// (`custom_bars.zig`).
    scrollbar_parts: bool = true,
    /// Whether the styles' filters are of this `css.Filter`, with the
    /// address of the sheet each was written in (`css.Filter.base`,
    /// css.library 1.49 and later, since 1.79), and of the sheet each
    /// box's `clip-path` was (`css.Box.clip_path_base`); false for an
    /// older one, whose filters and boxes end before them: read as it
    /// lays them out (`css_lists`), each address against the page's.
    filter_base: bool = true,
    /// A frame's page (`nested.zig`, since 1.75): the system's sheets of
    /// HTML and SVG as the page a program made read them, used as they
    /// are - not read again for each frame - and not given back with it.
    ua_sheets: ?[2]*css.Sheet = null,
    /// Which links the program's user visited (`page/visited.zig`, since
    /// 1.78): asked for each link's address as the page is styled; none,
    /// and only a link to an empty address is (`:visited`).
    visited: ?visited_mod.Ask = null,
    /// Whether the styles know `::before::marker` and `::after::marker`
    /// (`css.Pseudo.before_marker`, css.library 1.48 and later, since
    /// 1.78); false for an older one: such a marker is styled by the
    /// system's `::marker` rule alone.
    nested_marker: bool = true,
};

/// What a state given an element did to what is drawn (`setState`):
/// nothing, where no style changed with it; the page painted again,
/// where only what is drawn changed; laid out again.
pub const Redrawn = enum { nothing, painted, laid_out };

pub const Page = struct {
    memory: Memory,
    document: *const sdk_html.Document,
    options: Options,
    cascade: ?*css.Cascade = null,
    sheets: List(*css.Sheet) = .{},
    /// MathML's sheet is among `sheets` (`look.mathml`, 1.53): read with
    /// the others where the page held MathML, else added when it first
    /// does (`style`).
    mathml_sheet: bool = false,
    /// The sheet of the user's settings of captions among `sheets`
    /// (`cues.captionSheet`): for a page with media, an empty one where
    /// it has none (since 1.67).
    caption_sheet: ?*css.Sheet = null,
    /// The user's settings of captions read again (`prefsChanged`, since
    /// 1.67), put in the page's sheets as it is next styled; and whether
    /// there are such.
    captions_asked: ?caption_prefs.Settings = null,
    captions_changed: bool = false,
    /// Its shadow trees by their roots, numbered from 1 in
    /// shadow-including tree order as their sheets were read: what each
    /// host is styled with (`walk.Describer.trees`).
    trees: walk.Trees = .{},
    /// The boxes: made again when the page is styled again.
    boxes: Pool,
    /// What layout leaves: given back before each layout.
    results: Pool,
    layout: flow.Layout,
    /// Set from another task while the page's layouts are to stop
    /// (`AbortLayout`): styling stops before an element, layout before a
    /// block, with `error.Aborted`.
    abort: std.atomic.Value(bool) = .init(false),
    root: ?*Box = null,
    display: List(paint.Item) = .{},
    /// What its display list's effects need beyond an item.
    fx: fx_mod.Store = .{},
    /// What the display list draws bound to the viewport - a box `fixed`
    /// to it or `sticky` in it, a background fixed to it -, and whether
    /// that may be drawn apart from the rest and laid over it
    /// (`paint.layersOf`, `DrawPageTagList`'s layers): set as the list
    /// is made.
    layers: paint.Layers = .{},
    /// What `paint.layersOf` reads the list with: here, not on the stack
    /// of the program laying the page out (since 1.61).
    layers_room: paint.LayersRoom = .{},
    /// Whether the last layout was finished: false before the first, and
    /// after one that ran out of memory, whose boxes are not to be asked.
    laid: bool = false,
    /// Its size, in 64ths: the viewport's at least, and as far as its
    /// content reaches.
    width: i32 = 0,
    height: i32 = 0,
    /// The first `<base>`'s `href`: what its addresses are read against.
    base: ?[]const u8 = null,
    /// Shown in the system's look: its sheet read, and `medium` the
    /// system's document font's.
    in_system_look: bool = false,
    /// The pictures it names, kept for its life.
    pictures: pictures_mod.Pictures,
    /// Its elements by their ids, an inline `<svg>`'s references and
    /// filters found by (since 1.62).
    svg_ids: svg_filter.Ids = .{},
    /// The SVG documents of other files its `url()`s name, kept for its
    /// life (`external.zig`, since 1.79).
    external: external_mod.Documents = .{},
    /// Its media elements' players (`media.zig`, since 1.58), kept for
    /// its life.
    media: media_mod.Players = .{},
    /// Its videos' text tracks and the cues shown over them
    /// (`cues.zig`, since 1.58).
    cues: cues_mod.Overlays = .{},
    /// The states its program gave its elements (`setState`).
    user: walk.UserStates = .{},
    /// A key was given since the last press (Blink's "had keyboard
    /// event"): the focus is shown wherever it is (since 1.42).
    keyboard_used: bool = false,
    /// The box whose resizer is held (`ResizeNode`, since 1.44): its
    /// element, where the press was and its border box's size then, in
    /// 64ths, and whether its resizer is on the left.
    resizing: ?Resizing = null,
    /// What was done to its fields: their values, checkedness, options,
    /// the caret.
    forms: forms_mod.Forms,
    /// What the last press or key left for the program: a form to send,
    /// a link to follow, a file field that wants files.
    pending: submit_mod.Pending = .{},
    /// Its top layer: the modal dialogs and popovers showing.
    top: top_mod.TopLayer = .{},
    /// Where the list of the select whose list is open goes: under the
    /// select's border box, at least as wide - left, top and width, in
    /// 64ths on the page.
    picker_place: ?[3]i32 = null,
    /// Laid out again for the list's place: no more than once.
    placing: bool = false,
    /// The viewport it was last laid out for, in pixels; null before
    /// the first time.
    viewport: ?[2]u32 = null,
    /// The frames it holds - its iframes', objects' and embeds'
    /// documents, made into pages of their own - by their elements, kept
    /// for its life (`nested.zig`, since 1.75).
    nested: nested.Frames = .{},
    /// The frame it is the page of; null for a page a program made.
    holder: ?*nested.Frame = null,
    /// How many of its first sheets are its page a program made's
    /// (`Options.ua_sheets`), not to be given back with it.
    borrowed_sheets: usize = 0,
    /// Its `<base>` read against its own address (`Options.address`),
    /// the page's memory's; empty for none.
    own_base: []u8 = &.{},
    /// Laid out again for its frames' natural sizes (`nested.measure`):
    /// not once more inside that.
    frames_resized: bool = false,
    /// The page's time its first `<marquee>` was laid out at: what each
    /// moves from (`marquee.zig`, since 1.75); null before.
    marquee_epoch: ?f64 = null,
    /// It has marquees that move (`marqueeFrame`).
    marquees: bool = false,
    /// What is marked: two places in the order of the page; and the runs
    /// of the display list's text it covers, in the list's order.
    mark: ?[2]sdk_html.Place = null,
    marks: List(Mark) = .{},
    /// The text a URL's text directives name, found (`TargetText`): each
    /// range in the order of the page; and the runs it covers, marked
    /// `::target-text`, in the list's order.
    targets: List(fragment.Range) = .{},
    target_marks: List(Mark) = .{},
    /// The parts painted as one, in the order they are painted, and the
    /// links each is painted within (`paint.Unit`): what `hit` looks
    /// through, the last painted first.
    units: List(paint.Unit) = .{},
    unit_links: List(paint.Link) = .{},
    /// Where its boxes that scroll were scrolled to, by their elements:
    /// kept across layouts, each held to how far its box may be scrolled
    /// in the next (`scrollNode`) - across from its scroll origin, which
    /// is at the right of a `vertical-rl` one (`box.Scroll.lead`, since
    /// 1.38), and down from it, at the bottom of a flex box whose content
    /// starts there (`box.Scroll.lead_down`, since 1.55).
    kept: List(Kept) = .{},
    /// How far the viewport is scrolled, in 64ths: what a box `fixed` to
    /// it keeps to, and one `sticky` in it (`scrollNode` with no node).
    view: [2]i32 = .{ 0, 0 },
    /// How far its last layout moved it right (`flow.Layout.lead`): the
    /// view moves with it.
    lead: i32 = 0,
    /// How long the last layout took to style the page and make its
    /// boxes, to lay them out, and to paint them, in `Options.clock`'s
    /// nanoseconds: what htmlcompare's `--memory` prints.
    took: [3]u64 = .{ 0, 0, 0 },
    /// What each element was styled as, by the last time the page was
    /// styled and since by `setState` (`restyle.zig`), and the marks
    /// for `:has()` of that walk, `mark_words` for each element.
    records: restyle.Records = .{},
    /// The inline `<svg>`s' `<mask>`s, whether each is styled
    /// `mask-type: luminance` (`Builder.mask_types`, since 1.76).
    mask_types: memory_mod.PointerMap(bool) = .{},
    /// The size containers as the last layout laid them out (CSS
    /// Conditional 5's container queries): each one's content box in
    /// pixels, which what it holds is styled with (`queryContainers`).
    containers: walk.ContainerSizes = .{},
    /// The elements whose `content-visibility: auto` was shown near the
    /// view, or held the focus or the target (CSS Contain 2's 4.1): what
    /// they hold is laid out from then on (`revealNear`).
    near: memory_mod.PointerMap(u8) = .{},
    /// The elements the last walk made scroll markers or buttons of, and
    /// what the page found of them laid out (`scroll_boxes.zig`, since
    /// 1.77): which buttons are disabled, which markers current. A
    /// scroll that changed those styles the page again as it is laid
    /// out next (`scroll_restyle`).
    scroll_subjects: List(scroll_boxes.Subject) = .{},
    scroll_marks: scroll_boxes.Marks = .{},
    scroll_restyle: bool = false,
    /// Which of its links were visited, as the program answered since
    /// the page was last styled anew (`page/visited.zig`, since 1.78).
    visited: visited_mod.Visited = .{},
    /// An answer of those changed as they were asked again
    /// (`visitedAgain`, since 1.78): styled again as it is laid out next.
    visited_changed: bool = false,
    /// The scroll marker or button with the focus, none of the elements
    /// then having it; the element Tab goes on from where nothing has
    /// it - a marker's target, once it was pressed (`act.zig`, since
    /// 1.77).
    scroll_focus: ?scroll_boxes.Focus = null,
    tab_from: ?*const Node = null,
    /// The button that lost the focus by being disabled: Tab goes on
    /// from its place, as Chrome 159's does.
    tab_ghost: ?scroll_boxes.Focus = null,
    /// The marker or button the last `HitPage` found (`hitDeep`), and
    /// the ones `:hover` and `:active` were given to with its element:
    /// theirs, as Chrome 159 matches `::scroll-marker:hover`.
    hit_scroll: ?scroll_boxes.Focus = null,
    /// Which of a track's pieces the last hit on a bar drawn by its
    /// parts' styles found (`custom_bars.Piece`), for the `:hover` and
    /// `:active` `setBarState` gives the track next (since 1.79).
    hit_piece: u8 = 0,
    scroll_hover: ?scroll_boxes.Focus = null,
    scroll_active: ?scroll_boxes.Focus = null,
    /// The styles made for checkboxes and radio buttons the system draws
    /// (`Builder.checkStyle`), each by the style the cascade gave: in
    /// `boxes`, forgotten with them (since 1.57).
    themed: memory_mod.PointerMap(*const css.Style) = .{},
    /// The styles made for the boxes in Japanese, Korean or Chinese,
    /// whose generic families are the script's own (`langfont.zig`): in
    /// `boxes`, forgotten with them (since 1.64).
    lang_fonts: langfont.Cache = .{},
    /// The document's own language as its cascade is told it
    /// (`seam.Settings.document_language`, since 1.66): found again each
    /// time it is styled, kept here as long as the cascade; empty for
    /// none.
    document_language: [64:0]u8 = @splat(0),
    /// A part with `content-visibility: auto` is skipped.
    lazy: bool = false,
    /// A part skipped came near the view since the page was laid out
    /// (`scrollNode`): `layOutAsked` at the size it has lays it out.
    stale: bool = false,
    /// The document's count of changes (`tree.Doc.changes`) when it was
    /// styled: another, and `layOutAsked` styles it again (since 1.77).
    styled_changes: u32 = 0,
    /// A scroll moved an animation on a scroll or view timeline since
    /// the page was laid out (`scrollNode`): `layOutAsked` at the size
    /// it has styles it again (1.14).
    timelines_moved: bool = false,
    /// A frame for the timelines a layout moved is being made: the
    /// layouts it makes do not make another.
    following: bool = false,
    has_marks: []u32 = &.{},
    mark_words: u32 = 0,
    /// What the last `setState` that changed a state did to what is
    /// drawn, or the last `animate`.
    redrawn: Redrawn = .nothing,
    /// Where what is drawn changed, the last time the page was painted
    /// again without a layout (`repaint`): the items of the boxes given
    /// new styles before and after compared (`damage.ofBoxes`), or the
    /// lists whole. All of it after a layout.
    changed: damage_mod.Changed = .all,
    /// The boxes the last restyle gave new styles or pictures
    /// (`restyle.zig`): what alone may draw otherwise when the page is
    /// painted again.
    restyled: List(*const Box) = .{},
    /// Of those, the boxes whose own style changed, not their lines'
    /// items' alone.
    restyled_own: List(*const Box) = .{},
    /// Whether each of those changed in its opacity and its transform
    /// alone (`restyle.movesOnly`): what their own groups do is set in
    /// the display list as it is, the page not painted again.
    restyled_moves: bool = false,
    /// The groups the last repaint set as they are (`moved`), each with
    /// what it did before; none where the page was painted again.
    moves: Moves = .{},
    /// The last repaint set the groups that move alone, each as it is
    /// (`moved`), and drew nothing else otherwise: what scrolls with the
    /// page and what is bound to the viewport draw as they did.
    moved_apart: bool = false,
    /// Of the groups that move, as far as each swept (`fx.Group.swept`),
    /// by its box: kept as the page is painted again.
    swept: [paint.Layers.most_moving]Swept = undefined,
    swept_count: usize = 0,
    /// Counts the changes to what the page draws but for its groups that
    /// move as they move: painted, marked. What is kept of a drawing is
    /// of the count it was made at.
    drawing: u32 = 0,
    /// The boxes and the items of lines of each element, as the first
    /// restyle after a layout found them (`restyle.Owned`); given back
    /// as the page is laid out.
    owned: restyle.Owned = .{},
    /// The caret as the page was painted last (`caretOf`), and the box
    /// whose background the canvas took: where either is another now,
    /// what was drawn and what is drawn are compared whole.
    painted_caret: ?paint.Caret = null,
    canvas_from: ?*const Box = null,
    /// The display list and effects before the last `repaint`, kept for
    /// the next to paint into - a page hovered over is painted again
    /// often, and memory of its own each time costs more than comparing
    /// the lists does -; given back as the page is laid out.
    spare: List(paint.Item) = .{},
    spare_fx: fx_mod.Store = .{},
    /// Its time, in seconds, as `Options.seconds` told it last, and its
    /// elements' animations and transitions (`animate.zig`).
    time: f64 = 0,
    motions: animate_mod.Motions = .{},
    /// Frames painted again since the page was styled whole: the
    /// cascade keeps their styles till then.
    frames: u32 = 0,
    /// The next walk of the whole page keeps the styles of the last -
    /// the cascade begun again, not reset -, so that each element's
    /// transitions start from its style before (a state changed it).
    keep_styles: bool = false,
    /// Styled at least once: an element first styled after that starts
    /// its transitions from its starting style only where the page kept
    /// its styles.
    styled_once: bool = false,
    /// A transition was started since the last frame: one is shown at
    /// once, from where it starts.
    motion_started: bool = false,

    pub fn create(memory: Memory, document: *const sdk_html.Document, options: Options) Error!*Page {
        const page = memory.create(Page) orelse return error.OutOfMemory;
        page.* = .{
            .memory = memory,
            .document = document,
            .options = options,
            .boxes = Pool.init(memory),
            .results = Pool.init(memory),
            .layout = undefined,
            .pictures = .{ .memory = memory, .seam = options.pictures, .fetches = options.picture_document },
            .forms = forms_mod.Forms.init(memory),
        };
        page.forms.patterns = options.patterns;
        page.layout = .{ .memory = memory, .pool = &page.results, .fonts = options.fonts, .unicode_base = options.unicode_base, .styler = options.styler, .hyphenation = options.hyphenation, .text_justify = options.text_justify, .text_box = options.text_box, .baseline_source = options.baseline_source, .initial_letter = options.initial_letter, .anchors = options.anchors, .clip_rect = options.clip_rect, .gaps = options.gaps, .margin_trim = options.margin_trim, .corner_shape = options.corner_shape, .decoration_inset = options.decoration_inset, .text_autospace = options.text_autospace, .text_fit = options.text_fit, .border_shape = options.border_shape, .border_area = options.border_area, .flex_balance = options.flex_balance, .margin_quirk = options.margin_quirk, .text_security = options.text_security, .box_reflect = options.box_reflect, .cross_fade = options.cross_fade, .quirks = document.quirks == sdk_html.HTMLQ_QUIRKS, .line_quirks = document.quirks != sdk_html.HTMLQ_NONE, .abort = &page.abort };
        page.layout.pictures = &page.pictures;
        page.layout.svg_ids = &page.svg_ids;
        errdefer page.destroy();
        try page.readSheets();
        return page;
    }

    pub fn destroy(page: *Page) void {
        const s = page.options.styler;
        // A film in picture in picture: the program's window closed
        // first, before anything of the page goes - the program may be
        // drawing it on its own task till its hook returns (since 1.65).
        media_mod.leaveAll(page);
        // Its frames' pages first: they were made with its seams.
        page.nested.deinit(page.memory);
        page.memory.free(u8, page.own_base);
        page.layout.deinit();
        page.display.deinit(page.memory);
        page.fx.deinit(page.memory);
        page.spare.deinit(page.memory);
        page.spare_fx.deinit(page.memory);
        page.restyled.deinit(page.memory);
        page.restyled_own.deinit(page.memory);
        page.owned.deinit(page.memory);
        page.marks.deinit(page.memory);
        page.targets.deinit(page.memory);
        page.target_marks.deinit(page.memory);
        page.units.deinit(page.memory);
        page.unit_links.deinit(page.memory);
        page.kept.deinit(page.memory);
        page.motions.deinit(page.memory, s, page.cascade);
        page.records.deinit(page.memory);
        page.mask_types.deinit(page.memory);
        page.containers.deinit(page.memory);
        page.near.deinit(page.memory);
        page.scroll_subjects.deinit(page.memory);
        page.scroll_marks.deinit(page.memory);
        page.visited.deinit(page.memory);
        page.themed.deinit(page.memory);
        page.lang_fonts.deinit(page.memory);
        page.memory.free(u32, page.has_marks);
        page.forms.deinit();
        page.pending.deinit(page.memory);
        page.top.deinit(page.memory);
        page.boxes.deinit();
        page.results.deinit();
        page.pictures.deinit();
        page.svg_ids.deinit();
        page.external.deinit();
        page.cues.deinit();
        page.media.deinit(page.memory, page.options.media);
        if (page.cascade) |c| s.vtable.disposeCascade(s.context, c);
        for (page.sheets.items()[page.borrowed_sheets..]) |sheet| s.vtable.disposeSheet(s.context, sheet);
        page.sheets.deinit(page.memory);
        page.trees.deinit(page.memory);
        page.memory.destroy(Page, page);
    }

    /// A sheet read: `address` where it was fetched from, null for one
    /// whose `url()`s are read against the page's address and `<base>`;
    /// `in_tree` the shadow tree it is in, 0 for the document's.
    fn addSheet(page: *Page, bytes: []const u8, origin: css.Origin, address: ?[*:0]const u8, media: ?[]const u8, in_tree: u32) Error!void {
        const s = page.options.styler;
        const sheet = s.vtable.parseSheet(s.context, bytes, origin, address, media, in_tree) orelse return error.OutOfMemory;
        page.sheets.append(page.memory, sheet) catch |e| {
            s.vtable.disposeSheet(s.context, sheet);
            return e;
        };
    }

    /// The system's sheets, the user's, and the page's in the order of
    /// its tree - those of its shadow trees too, in shadow-including tree
    /// order, each tree numbered from 1 as it is met (`trees`).
    fn readSheets(page: *Page) Error!void {
        if (page.options.ua_sheets) |two| {
            try page.sheets.appendSlice(page.memory, &two);
            page.borrowed_sheets = 2;
        } else {
            try page.addSheet(look.standard, .user_agent, null, null, 0);
            try page.addSheet(look.svg, .user_agent, null, null, 0);
        }
        // MathML's sheet only for a page that holds MathML (1.53): its
        // rules match nothing else, and most of them would otherwise be
        // tried on every element of every page, filed under no name.
        if (holdsMathml(page.document.node)) {
            try page.addSheet(look.mathml, .user_agent, null, null, 0);
            page.mathml_sheet = true;
        }
        if (page.document.quirks == sdk_html.HTMLQ_QUIRKS) {
            try page.addSheet(look.quirks, .user_agent, null, null, 0);
            // Blink's quirky margins (since 1.74), where css.library
            // reads them.
            if (page.options.margin_quirk) try page.addSheet(look.margin_quirks, .user_agent, null, null, 0);
        }
        const top = page.document.node;
        var sheet_text: List(u8) = .{};
        defer sheet_text.deinit(page.memory);
        if (page.options.system) |system| {
            if (!look.ownLook(top)) {
                try look.writeSystem(page.memory, &sheet_text, system);
                try page.addSheet(sheet_text.items(), .user_agent, null, null, 0);
                page.in_system_look = true;
            }
        }
        if (page.options.user_sheet) |user| try page.addSheet(user, .user, null, null, 0);
        // The user's settings of captions; a page with media has their
        // sheet, empty where there are none, for new ones to go in
        // (`prefsChanged`, 1.67).
        if (page.options.captions != null or page.options.media != null) {
            var caption_sheet: [cues_mod.caption_sheet_most]u8 = undefined;
            const rules = if (page.options.captions) |*settings| cues_mod.captionSheet(settings, &caption_sheet) else "";
            try page.addSheet(rules, .user, null, null, 0);
            page.caption_sheet = page.sheets.items()[page.sheets.len - 1];
        }
        var at = top.first;
        while (at) |n| : (at = tree.nextInTree(n, top)) {
            if (tree.isHtml(n, .base) and page.base == null) page.base = tree.attributeValue(n, "href");
        }
        // A frame's page: its `<base>` read against its own address, and
        // that address where it has none (since 1.75).
        if (page.options.address) |own| try page.baseFrom(own);
        _ = try walk.numberTrees(page.memory, top, &page.trees);
        var walked: ?*const Node = top.first;
        while (walked) |n| : (walked = walk.nextIncludingShadows(n, top)) {
            if (n.kind != tree.ELEMENT) continue;
            const is_style = tree.isHtml(n, .style) or tree.isNamed(n, tree.NS_SVG, "style");
            if (!is_style and !tree.isHtml(n, .link)) continue;
            // The shadow tree the element is in: its sheet's.
            const in_tree: u32 = if (flat.treeHost(n)) |host| page.trees.get(host.shadow.?).?.* else 0;
            if (is_style) {
                if (tree.attributeValue(n, "type")) |t| {
                    if (t.len > 0 and !ascii.eqlIgnoreCase(t, "text/css")) continue;
                }
                sheet_text.clear();
                var child = n.first;
                while (child) |c| : (child = c.next) {
                    if (c.kind == tree.TEXT) try sheet_text.appendSlice(page.memory, c.text.?[0..c.length]);
                }
                try page.addSheet(sheet_text.items(), .author, null, tree.attributeValue(n, "media"), in_tree);
            } else try page.linkSheet(n, in_tree);
        }
    }

    /// MathML's sheet for a page that came to hold MathML after its sheets
    /// were read - a `<math>` taken out and put back, one moved in from
    /// another tree -, as Chrome adds its own when it first meets a
    /// MathML element (`EnsureDefaultStyleSheetsForElement`): in its
    /// place after HTML's and SVG's, the cascade made again with it.
    fn addMathmlSheet(page: *Page) Error!void {
        const s = page.options.styler;
        const sheet = s.vtable.parseSheet(s.context, look.mathml, .user_agent, null, null, 0) orelse return error.OutOfMemory;
        page.sheets.insert(page.memory, @min(2, page.sheets.len), sheet) catch |e| {
            s.vtable.disposeSheet(s.context, sheet);
            return e;
        };
        page.mathml_sheet = true;
        if (page.cascade) |c| {
            s.vtable.disposeCascade(s.context, c);
            page.cascade = null;
        }
    }

    /// The user's settings of captions read again (`PagePrefsChanged`,
    /// since 1.67): where they are not those the page has - or was last
    /// given -, kept for the next time it is styled (`style`), which
    /// puts them over its cues; `layOutAsked` styles it then, as
    /// Chrome 159 restyles its captions when its settings change. False
    /// where they are the same, or the page has no media - no sheet of
    /// them (`caption_sheet`).
    pub fn prefsChanged(page: *Page, captions: ?caption_prefs.Settings) bool {
        if (page.caption_sheet == null) return false;
        const now = if (page.captions_changed) page.captions_asked else page.options.captions;
        if (std.meta.eql(now, captions)) return false;
        page.captions_asked = captions;
        page.captions_changed = true;
        return true;
    }

    /// The program asked again about the links it answered for
    /// (`PagePrefsChanged`, since 1.78), its frames' too: true where an
    /// answer changed, or one did before and the page was not styled
    /// since - its next `layOutAsked` styles it again then, and lays
    /// out again each frame whose answers changed (`nested.layOutAt`).
    pub fn visitedAgain(page: *Page) bool {
        if (page.visited.askAgain(page.memory) catch true) page.visited_changed = true;
        for (page.nested.list.items()) |f| if (f.page) |inner| {
            if (inner.visitedAgain()) page.visited_changed = true;
        };
        return page.visited_changed;
    }

    /// The settings `prefsChanged` kept put in the page's sheets in
    /// place of the old ones', as the page is styled: the cascade made
    /// again with them (as `addMathmlSheet`), the cue windows' colour
    /// (`cues.windowOf`) theirs.
    fn takeCaptions(page: *Page) Error!void {
        const old = page.caption_sheet orelse return;
        const at = mem.indexOfScalar(*css.Sheet, page.sheets.items(), old) orelse return;
        const captions = page.captions_asked;
        var room: [cues_mod.caption_sheet_most]u8 = undefined;
        const rules = if (captions) |*settings| cues_mod.captionSheet(settings, &room) else "";
        const s = page.options.styler;
        const sheet = s.vtable.parseSheet(s.context, rules, .user, null, null, 0) orelse return error.OutOfMemory;
        if (page.cascade) |c| {
            s.vtable.disposeCascade(s.context, c);
            page.cascade = null;
        }
        page.sheets.items()[at] = sheet;
        s.vtable.disposeSheet(s.context, old);
        page.caption_sheet = sheet;
        page.options.captions = captions;
        page.captions_changed = false;
    }

    /// The SVG documents of other files its `url()`s name, read
    /// against its `<base>` now (since 1.79); null where it has no
    /// fetch.
    pub fn externalDocuments(page: *Page) ?*external_mod.Documents {
        const f = page.options.fetch orelse return null;
        page.external.memory = page.memory;
        page.external.fetch = f;
        page.external.base = page.base;
        return &page.external;
    }

    /// A frame's page's `base`: its `<base href>` read against `own`, its
    /// own address, through the fetch hook; `own` where it has none, or
    /// it cannot be read.
    fn baseFrom(page: *Page, own: []const u8) Error!void {
        var room: [most_address]u8 = undefined;
        const read: []const u8 = blk: {
            const href = page.base orelse break :blk own;
            const f = page.options.fetch orelse break :blk own;
            break :blk f.resolve(f.context, href, own, &room) orelse own;
        };
        const kept = page.memory.alloc(u8, read.len) orelse return error.OutOfMemory;
        @memcpy(kept, read);
        page.memory.free(u8, page.own_base);
        page.own_base = kept;
        page.base = kept;
    }

    /// A `<link rel="stylesheet">`'s sheet, through the fetch hook; one
    /// that cannot be fetched is passed over.
    fn linkSheet(page: *Page, n: *const Node, in_tree: u32) Error!void {
        const f = page.options.fetch orelse return;
        const rel = tree.attributeValue(n, "rel") orelse return;
        var stylesheet = false;
        var alternate = false;
        var words = mem.tokenizeAny(u8, rel, " \t\n\r\x0C");
        while (words.next()) |w| {
            if (ascii.eqlIgnoreCase(w, "stylesheet")) stylesheet = true;
            if (ascii.eqlIgnoreCase(w, "alternate")) alternate = true;
        }
        if (!stylesheet or alternate) return;
        if (tree.attributeValue(n, "type")) |t| {
            if (t.len > 0 and !ascii.eqlIgnoreCase(t, "text/css")) return;
        }
        const href = tree.attributeValue(n, "href") orelse return;
        if (href.len == 0) return;
        const bytes = f.fetch(f.context, href, page.base) orelse return;
        defer f.release(f.context, bytes);
        var room: [most_address]u8 = undefined;
        const address = f.resolve(f.context, href, page.base, &room);
        try page.addSheet(bytes, .author, if (address) |a| a.ptr else null, tree.attributeValue(n, "media"), in_tree);
    }

    /// Styled for a viewport `width` by `height` pixels: the cascade
    /// made, or reset, and the boxes made again.
    fn style(page: *Page, width: u32, height: u32) Error!void {
        const s = page.options.styler;
        var settings = page.options.settings;
        settings.width = @floatFromInt(width);
        settings.height = @floatFromInt(height);
        settings.quirks = page.document.quirks == sdk_html.HTMLQ_QUIRKS;
        // The document's own language, for `:lang()` and the script its
        // fonts are measured in (since 1.66); one too long for the room
        // is none.
        page.document_language = @splat(0);
        if (langfont.pragmaLanguage(page.document.node)) |tag| if (tag.len < page.document_language.len) {
            @memcpy(page.document_language[0..tag.len], tag);
            settings.document_language = &page.document_language;
        };
        if (page.in_system_look) {
            const system = page.options.system.?;
            settings.font_size = system.font_size;
            settings.monospace_size = system.monospace_size;
        }
        // The fonts were opened for the styles about to be given back.
        page.layout.deinit();
        page.layout.faces = .{};
        page.layout.face_list = .{};
        page.layout.variants = .{};
        page.root = null;
        page.boxes.deinit();
        page.themed.clear();
        page.lang_fonts.clear();
        page.results.deinit();
        // MathML met for the first time: its sheet added (1.53).
        if (!page.mathml_sheet and holdsMathml(page.document.node)) try page.addMathmlSheet();
        // The user's settings of captions read again (1.67).
        if (page.captions_changed) try page.takeCaptions();
        // The styles of the last walk kept where a state changed the
        // page: what its elements' transitions start from.
        const keep = page.keep_styles and page.cascade != null and s.vtable.restart != null and page.styled_once;
        page.keep_styles = false;
        // What the cues were laid out in is given back with the boxes.
        page.cues.restyled(keep);
        if (page.cascade) |c| {
            if (keep) s.vtable.restart.?(s.context, c) else s.vtable.reset(s.context, c, &settings);
        } else {
            const c = s.vtable.createCascade(s.context, &settings) orelse return error.OutOfMemory;
            page.cascade = c;
            for (page.sheets.items()) |sheet| {
                if (!s.vtable.addSheet(s.context, c, sheet)) return error.OutOfMemory;
            }
        }
        // Its media elements given their players, the first time.
        try media_mod.gather(page);
        var b = build_mod.Builder.init(page.memory, &page.boxes, s, page.options.unicode_base, page.cascade.?, &settings, page.document.flags & sdk_html.HTMLDF_XML == 0);
        defer b.deinit();
        b.abort = &page.abort;
        b.initial_letter = page.options.initial_letter;
        b.box_reflect = page.options.box_reflect;
        b.object_view_box = page.options.object_view_box;
        b.svg_geometry = page.options.svg_geometry;
        b.base_select = page.options.base_select;
        b.permission_icon = page.options.permission_icon;
        b.scroll_markers = page.options.scroll_markers;
        b.scrollbar_parts = page.options.scrollbar_parts;
        page.scroll_subjects.clear();
        b.scroll_subjects = &page.scroll_subjects;
        b.scroll_marks = &page.scroll_marks;
        b.describer.scroll_marks = &page.scroll_marks;
        // The program asked anew which links were visited (since 1.78).
        page.visited.forget();
        page.visited_changed = false;
        page.visited.ask = page.options.visited;
        page.visited.base = page.base orelse page.options.address;
        b.describer.visited = &page.visited;
        b.nested_marker = page.options.nested_marker;
        b.scroll_focus = page.scroll_focus;
        b.scroll_focus_shown = page.keyboard_used;
        b.scroll_hover = page.scroll_hover;
        b.scroll_active = page.scroll_active;
        b.anchors = page.options.anchors;
        b.media = &page.media;
        b.describer.media = &page.media;
        b.describer.user = page.user;
        b.describer.trees = &page.trees;
        b.describer.forms = &page.forms;
        b.forms = &page.forms;
        b.describer.top = &page.top;
        b.top = &page.top;
        b.describer.containers = &page.containers;
        b.near = &page.near;
        b.themed = &page.themed;
        b.lang_fonts = &page.lang_fonts;
        b.picker_place = page.picker_place;
        page.pictures.base = page.base;
        b.pictures = &page.pictures;
        b.nested_owner = page;
        // The ids as the tree has them now (since 1.62).
        page.svg_ids.forget(page.memory);
        page.svg_ids.external = page.externalDocuments();
        page.svg_ids.wide_filters = page.options.filter_base;
        b.svg_ids = &page.svg_ids;
        page.mask_types.clear();
        b.mask_types = &page.mask_types;
        page.svg_ids.shapes.clear();
        // The elements' records as they were, for their transitions.
        var old_records = page.records;
        page.records = .{};
        defer old_records.deinit(page.memory);
        b.records = &page.records;
        page.time = page.clockNow();
        b.describer.motions = &page.motions;
        b.describer.time = page.time;
        b.motions = &page.motions;
        b.transitions = true;
        b.keep = keep;
        b.old_records = if (keep) &old_records else null;
        b.first = !page.styled_once;
        page.motions.begin();
        page.root = try b.build(page.document.node);
        // New boxes: whether one's writing mode is vertical is met again
        // as they are laid out (`layOutRoot`), and the document's
        // language looked for again.
        page.layout.vertical = false;
        page.layout.language_found = false;
        page.styled_once = true;
        page.visited.settled();
        if (b.motion_started) page.motion_started = true;
        try page.motions.sweep(page.memory, s, page.cascade);
        page.memory.free(u32, page.has_marks);
        page.has_marks = b.marks;
        page.mark_words = b.mark_words;
        b.marks = &.{};
    }

    /// Styled - the document may have changed since the last time -,
    /// laid out for a viewport `width` by `height` pixels, and painted.
    pub fn layOut(page: *Page, width: u32, height: u32) Error!void {
        return page.layOutAs(width, height, true);
    }

    /// `LayoutPage`'s: as `layOut`, but where the page was laid out at
    /// that size already and only parts skipped came near the view since
    /// (`stale`), its boxes laid out again as they are, not styled.
    pub fn layOutAsked(page: *Page, width: u32, height: u32) Error!void {
        // The user's settings of captions changed (1.67): styled again.
        if (page.captions_changed) return page.layOutAs(width, height, true);
        // A link visited, or no more, since it was styled (since 1.78):
        // styled again, as Chrome restyles a link its history changes.
        if (page.visited_changed) return page.layOutAs(width, height, true);
        // A program changed the document - an attribute, a node - since
        // it was styled (since 1.77): styled again, as a stale page is
        // not.
        if (tree.Doc.of(page.document).changes != page.styled_changes) return page.layOutAs(width, height, true);
        // A scroll changed its scroll buttons' or markers' states (since
        // 1.77): styled again.
        if (page.scroll_restyle) {
            page.scroll_restyle = false;
            return page.layOutAs(width, height, true);
        }
        const same = if (page.viewport) |v| v[0] == width and v[1] == height else false;
        // Only timelines moved by a scroll: what they animate styled
        // again, painted again where only what is drawn changed.
        if (same and !page.stale and page.timelines_moved and page.laid and page.root != null) {
            page.timelines_moved = false;
            return page.followFrame();
        }
        return page.layOutAs(width, height, !(same and page.stale and page.laid and page.root != null));
    }

    /// Whether the page is stale (`PageStale`): a part skipped came near
    /// the view, or a scroll moved a timeline.
    pub fn isStale(page: *const Page) bool {
        return page.laid and (page.stale or page.timelines_moved);
    }

    /// A frame for the animations whose timelines moved, unless one is
    /// being made: the layout it may make does not make another.
    fn followFrame(page: *Page) Error!void {
        if (page.following) return;
        page.following = true;
        defer page.following = false;
        _ = try page.frame();
    }

    fn layOutAs(page: *Page, width: u32, height: u32, styled_again: bool) Error!void {
        page.stale = false;
        page.laid = false;
        page.swept_count = 0;
        page.display.clear();
        page.fx.clear();
        page.spare.deinit(page.memory);
        page.spare_fx.deinit(page.memory);
        page.spare = .{};
        page.spare_fx = .{};
        // The boxes made or laid out again: what a restyle found of them
        // given back.
        page.owned.deinit(page.memory);
        page.marks.clear();
        page.target_marks.clear();
        page.units.clear();
        page.unit_links.clear();
        errdefer page.display.clear();
        page.viewport = .{ width, height };
        const clock = page.options.clock;
        const started = if (clock) |c| c() else 0;
        if (styled_again) {
            page.styled_changes = tree.Doc.of(page.document).changes;
            try page.style(width, height);
        } else page.forget();
        const styled = if (clock) |c| c() else 0;
        const w = @as(i32, @intCast(@min(width, 1 << 20))) * seam.unit;
        const h = @as(i32, @intCast(@min(height, 1 << 20))) * seam.unit;
        page.width = w;
        page.height = h;
        var root = page.root orelse {
            page.laid = true;
            return;
        };
        try page.layOutRoot(root, w, h);
        root = (try page.settle(root, width, height)) orelse {
            page.laid = true;
            return;
        };
        const laid = if (clock) |c| c() else 0;
        // A select's list under it: laid out once more where the select
        // is not where the list was put.
        if (page.forms.picker) |select| {
            var f = Finder{ .node = select };
            f.visit(root, root.x, root.y);
            if (f.found) |r| {
                const want = [3]i32{ r.x, r.y + r.height, r.width };
                const had = page.picker_place;
                if (had == null or !std.mem.eql(i32, &had.?, &want)) {
                    page.picker_place = want;
                    if (!page.placing) {
                        page.placing = true;
                        defer page.placing = false;
                        return page.layOut(width, height);
                    }
                }
            }
        }
        page.width = @max(w, root.x + root.width + root.margin[box_mod.right]);
        page.height = @max(h, root.y + root.height + root.margin[box_mod.bottom]);
        page.restoreScrolls(root);
        // Its marquees' content where it has moved to (since 1.75).
        _ = page.placeMarquees(root);
        // Its frames laid out at the sizes their boxes have now, those in
        // them after them (since 1.75); a frame's page's by the page a
        // program made.
        // A frame sized by its content (`frame-sizing`) whose natural
        // size is new: the page laid out once more with it.
        if (page.holder == null and try nested.layOutAll(page) and !page.frames_resized) {
            page.frames_resized = true;
            defer page.frames_resized = false;
            return page.layOut(width, height);
        }
        try page.paintBoxes(root, w, h);
        // The pictures of its inline `<svg>`s no box has given back
        // (since 1.62).
        inline_svg.sweep(page.memory, &page.pictures, page.root);
        if (clock) |c| page.took = .{ styled - started, laid - styled, c() - laid };
        page.holdView(w, h);
        page.laid = true;
        // Where a box snaps, it is at a snap position.
        try scrolling.resnap(page);
        if (page.mark) |m| try page.findMarks(m, &page.marks, .selection);
        try page.findTargetMarks();
        // The scroll and view timelines as the page is laid out now:
        // what they animate styled again at once, as a browser does after
        // the layout that makes a timeline.
        page.timelines_moved = false;
        if (timelines.follow(page) and !page.following) return page.followFrame();
        // A transition started by the layout - from an element's starting
        // style - shown from where it starts.
        if (page.motion_started) _ = try page.frame();
    }

    /// Its root laid out for a viewport `width` by `height`, in 64ths: the
    /// view moved with the page where the layout moved it right, a page
    /// whose start is at its right (`frame.lead`) - first laid out, the
    /// view at the page's start.
    fn layOutRoot(page: *Page, root: *Box, width: i32, height: i32) Error!void {
        // The boxes in a language whose script has generic families of
        // its own given them (since 1.64).
        try page.lang_fonts.apply(page.memory, &page.boxes, root, page.document.node);
        page.layout.kept_scrolls = page.kept.items();
        // In the layout's coordinates: the page's lead not yet added.
        page.layout.kept_view = .{ page.view[0] - page.lead, page.view[1] };
        try flow.layoutRoot(&page.layout, root, width, height);
        // A box whose writing mode is vertical met as a page laid out as
        // one that holds none: laid out again, its boxes in their frames
        // (`frame.zig`) - from now on, till its boxes are made again.
        if (page.layout.met_vertical and !page.layout.vertical) {
            page.layout.vertical = true;
            page.forget();
            try flow.layoutRoot(&page.layout, root, width, height);
        }
        page.view[0] += page.layout.lead - page.lead;
        page.lead = page.layout.lead;
    }

    /// The page's time now: what `Options.seconds` says, else 0.
    pub fn clockNow(page: *const Page) f64 {
        const s = page.options.seconds orelse return page.time;
        return s.now(s.context);
    }

    /// A frame of the page's animations and transitions at the time now
    /// (`animate.zig`): the elements whose animations or transitions ran
    /// at the last frame styled again - painted again where only what is
    /// drawn changed, else laid out again -, `redrawn` what that did.
    /// How long until the next frame is due, in microseconds; 0 where
    /// nothing runs.
    pub fn animate(page: *Page) Error!u64 {
        page.redrawn = .nothing;
        const next = try page.frame();
        const films = try page.mediaFrame();
        const moving = page.marqueeFrame();
        const refreshing = try page.refreshFrames();
        var soonest: u64 = 0;
        for ([_]u64{ next, films, moving, refreshing }) |t| {
            if (t != 0 and (soonest == 0 or t < soonest)) soonest = t;
        }
        return soonest;
    }

    /// The frames whose `<meta http-equiv=refresh>` is due shown anew
    /// (`nested.refreshDue`, since 1.75), this page laid out and painted
    /// again with them. How long till the next is due, in microseconds;
    /// 0 for none.
    fn refreshFrames(page: *Page) Error!u64 {
        if (page.holder != null or page.nested.list.len == 0 or !page.laid) return 0;
        var wait: ?f64 = null;
        if (try nested.refreshDue(page, page.clockNow(), &wait)) try page.frameChanged();
        const w = wait orelse return 0;
        return @max(1000, @as(u64, @intFromFloat(@min(w, 3600) * 1_000_000)));
    }

    /// Each marquee's content where it has moved to at the page's time
    /// (`marquee.zig`, since 1.75): its scroll set, where that changed
    /// what is drawn damaged. When the next frame is due, in
    /// microseconds - each display frame while one moves -; 0 for none.
    fn marqueeFrame(page: *Page) u64 {
        if (!page.laid) return 0;
        const moving = page.marqueesOf(page, 0);
        return if (moving) 16_667 else 0;
    }

    /// The marquees of `p` - this page or one of its frames' `depth`
    /// down, whose display list this page's holds - and of its frames
    /// moved on, the damage on this page; whether any moves on.
    fn marqueesOf(page: *Page, p: *Page, depth: u32) bool {
        var moving = false;
        if (p.marquees and p.laid) if (p.root) |root| {
            p.time = page.clockNow();
            const placed = p.placeMarquees(root);
            if (p != page) {
                // A frame's page is drawn in this page's list, its
                // scrolls read as it is drawn: all of it drawn again.
                if (placed.moved and page.redrawn != .laid_out) {
                    page.redrawn = .painted;
                    page.changed = .all;
                }
            } else if (placed.area) |a| {
                const u = seam.unit;
                page.addDamage(.{ @divFloor(a.x, u), @divFloor(a.y, u), @divFloor(a.x +| a.width +| u - 1, u), @divFloor(a.y +| a.height +| u - 1, u) });
            }
            moving = p.marquees;
        };
        if (depth >= nested.most_depth) return moving;
        for (p.nested.list.items()) |f| {
            const inner = f.page orelse continue;
            if (page.marqueesOf(inner, depth + 1)) moving = true;
        }
        return moving;
    }

    /// The marquees in `root` scrolled to where their content is at the
    /// page's time: where they were drawn, joined, for those that
    /// moved; `marquees` whether any moves on.
    fn placeMarquees(page: *Page, root: *Box) struct { area: ?Rect, moved: bool } {
        var area: ?Rect = null;
        var moving = false;
        var stepped = false;
        var at: ?*Box = root;
        while (at) |b| {
            if (marquee_mod.isMarquee(b)) {
                const epoch = page.marquee_epoch orelse e: {
                    const t = page.clockNow();
                    page.marquee_epoch = t;
                    break :e t;
                };
                const m = marquee_mod.place(b, page.time - epoch);
                if (m.moving) moving = true;
                if (m.changed) stepped = true;
                if (m.changed and page.laid) if (page.drawnArea(b)) |r| {
                    area = if (area) |a| join(a, r) else r;
                };
            }
            if (b.first != null and !b.flags.skipped) {
                at = b.first;
                continue;
            }
            var up: ?*Box = b;
            at = null;
            while (up) |u| : (up = u.parent) {
                if (u == root) break;
                if (u.next) |n| {
                    at = n;
                    break;
                }
            }
        }
        page.marquees = moving;
        return .{ .area = area, .moved = stepped };
    }

    /// The page's films and sounds at its time (`media.tick`, since
    /// 1.58): where a film put up a new picture, it is drawn again;
    /// where controls changed - a new second, a fade -, the page is
    /// painted again; where one ended, laid out again. When the next is
    /// due, in microseconds; 0 for none.
    fn mediaFrame(page: *Page) Error!u64 {
        if (page.media.list.len == 0 or !page.laid) return 0;
        page.time = page.clockNow();
        const t = media_mod.tick(page);
        if (t.relay) {
            page.redrawn = .laid_out;
            if (page.viewport) |v| try page.layOut(v[0], v[1]);
            return t.next;
        }
        if (page.redrawn == .laid_out) return t.next;
        if (t.repaint) {
            try page.mediaRepaint(media_mod.drawnArea(page, false));
        } else if (t.pictures) {
            if (media_mod.drawnArea(page, true)) |span| page.addDamage(span);
        }
        return t.next;
    }

    /// The page painted again for its media elements' controls (since
    /// 1.58), the damage where their items were (`before`) and are.
    fn mediaRepaint(page: *Page, before: ?damage_mod.Span) Error!void {
        const was = page.changed;
        const was_painted = page.redrawn == .painted;
        page.restyled.clear();
        page.restyled_own.clear();
        page.restyled_moves = false;
        try page.repaint();
        if (page.changed == .all) {
            page.redrawn = .painted;
            return;
        }
        const own = page.changed;
        page.changed = if (was_painted) was else .nothing;
        page.redrawn = .painted;
        switch (own) {
            .part => |s| page.addDamage(s),
            else => {},
        }
        if (before) |s| page.addDamage(s);
        if (media_mod.drawnArea(page, false)) |s| page.addDamage(s);
    }

    /// `span` added to what the page drew otherwise (`changed`), it
    /// painted again.
    fn addDamage(page: *Page, span: damage_mod.Span) void {
        if (page.redrawn == .nothing) {
            page.redrawn = .painted;
            page.changed = .nothing;
        }
        if (page.redrawn == .laid_out) return;
        page.changed = switch (page.changed) {
            .all => .all,
            .nothing => .{ .part = span },
            .part => |a| .{ .part = .{ @min(a[0], span[0]), @min(a[1], span[1]), @max(a[2], span[2]), @max(a[3], span[3]) } },
        };
    }

    fn frame(page: *Page) Error!u64 {
        page.motion_started = false;
        if (!page.laid or page.motions.list.len == 0) return 0;
        const v = page.viewport orelse return 0;
        const s = page.options.styler;
        const m = page.memory;
        page.time = page.clockNow();
        var targets: List(*const Node) = .{};
        defer targets.deinit(m);
        for (page.motions.list.items()) |motion| {
            if (!motion.live) continue;
            // An element of an inline `<svg>` has no record: its svg's
            // file written again for it (since 1.62), its style the one
            // it was last styled with (since 1.64).
            const rec = page.records.get(motion.node);
            if (rec == null and motion.node.space != tree.NS_SVG) continue;
            const was = if (rec) |r| r.style else motion.style;
            // Its transitions done by now ended.
            if (motion.transitions != null) if (s.vtable.startTransitions) |start| if (page.cascade) |c| if (was) |kept| {
                var e = css.Element{ .name = "", .time = page.time, .transitions = motion.transitions };
                _ = start(s.context, c, &e, kept, kept);
                motion.transitions = e.transitions;
            };
            try targets.append(m, motion.node);
        }
        if (targets.len == 0) return 0;
        page.frames += 1;
        // Every so many frames styled whole, the styles kept for the
        // frames given back.
        const outcome: restyle.Outcome = if (page.frames >= animate_mod.frames_kept) .whole else restyle.moving(page, targets.items()) catch .whole;
        switch (outcome) {
            .unseen => {},
            .painted => {
                if (page.redrawn == .nothing) page.redrawn = .painted;
                try page.repaint();
            },
            .whole => {
                page.frames = 0;
                page.redrawn = .laid_out;
                try page.layOut(v[0], v[1]);
            },
        }
        // A timeline its style changed, or a range: followed again.
        _ = timelines.follow(page);
        for (page.motions.list.items()) |motion| {
            if (motion.live) return animate_mod.frame_us;
        }
        return 0;
    }

    /// The page laid out until it settles: styled again for its size
    /// containers (`queryContainers`), and laid out again where parts
    /// with `content-visibility: auto` came near the view (`revealNear`),
    /// the view kept to what it shows where parts above it grew -
    /// `max_reveal_rounds` times at most. The root's box as it is then,
    /// null where none is made.
    fn settle(page: *Page, laid: *Box, width: u32, height: u32) Error!?*Box {
        var root = laid;
        var above: List(Grown) = .{};
        defer above.deinit(page.memory);
        var rounds: u32 = 0;
        var marked: u32 = 0;
        while (true) : (rounds += 1) {
            root = (try page.queryContainers(root, width, height)) orelse return null;
            page.restoreScrolls(root);
            // Its scroll buttons' ends and markers' targets found where
            // it is laid out: styled again where they changed (since
            // 1.77).
            if (try scroll_boxes.update(page) and marked < max_marker_rounds) {
                marked += 1;
                try page.style(width, height);
                root = page.root orelse return null;
                try page.layOutRoot(root, page.width, page.height);
                continue;
            }
            if (rounds == max_reveal_rounds) return root;
            above.clear();
            if (!try page.revealNear(root, &above)) return root;
            page.forget();
            try page.layOutRoot(root, page.width, page.height);
            // What the view shows where it was: as far down as the parts
            // shown above it grew (CSS Scroll Anchoring 1, roughly).
            var grew: i32 = 0;
            for (above.items()) |g| {
                var f = Finder{ .node = g.node };
                f.visit(root, root.x, root.y);
                if (f.found) |r| grew += r.height - g.height;
            }
            page.view[1] = @max(0, page.view[1] + grew);
        }
    }

    /// The parts with `content-visibility: auto` whose contents are
    /// skipped shown where they are near the view - within half the
    /// viewport's width and height of it, and of the scrollport of a box
    /// that scrolls them (CSS Contain 2's 4.1 leaves how near to the
    /// browser) -, or hold the focus or the target: kept in `near`, their
    /// contents to be laid out. Those wholly above the view put in
    /// `above` with their heights. Whether any was shown; `lazy` kept.
    fn revealNear(page: *Page, root: *Box, above: *List(Grown)) Error!bool {
        var r = Revealer{
            .page = page,
            .area = page.nearArea(),
            .wanted = .{ page.user.focus, page.user.target },
            .above = above,
            .view_top = page.view[1],
        };
        try r.visit(root, root.x, root.y, r.area);
        page.lazy = r.skipped;
        return r.found;
    }

    /// Whether a part skipped is near the view as it is now - the page as
    /// laid out -, or holds `node`.
    fn anyNear(page: *Page, node: ?*const Node) bool {
        const root = page.root orelse return false;
        var r = Revealer{ .page = page, .area = if (node == null) page.nearArea() else nowhere, .wanted = .{ node, null }, .look = true };
        r.visit(root, root.x, root.y, r.area) catch return true;
        return r.found;
    }

    /// The view and how near to it counts, in 64ths: left, top, right,
    /// bottom.
    fn nearArea(page: *const Page) [4]i32 {
        const v = page.viewportRect();
        const mx = @divTrunc(v[2], 2);
        const my = @divTrunc(v[3], 2);
        return .{ v[0] -| mx, v[1] -| my, v[0] +| v[2] +| mx, v[1] +| v[3] +| my };
    }

    /// What the last layout left on the boxes forgotten and given back,
    /// for them to be laid out again as they are.
    fn forget(page: *Page) void {
        if (page.root) |root| forgetLaid(root);
        page.results.deinit();
    }

    /// Container queries (CSS Conditional 5's 2): where the size
    /// containers laid out are not as large as they were when what they
    /// hold was styled - the first time, none was laid out -, the page
    /// styled again with their sizes and laid out again, until they stay:
    /// `max_container_rounds` times at most, a container's size may hang
    /// on another's queries. The root's box as it is then, null where
    /// none is made.
    fn queryContainers(page: *Page, laid: *Box, width: u32, height: u32) Error!?*Box {
        var root = laid;
        var sizes: walk.ContainerSizes = .{};
        defer sizes.deinit(page.memory);
        var rounds: u32 = 0;
        while (true) : (rounds += 1) {
            sizes.clear();
            try measureContainers(page.memory, &sizes, root);
            if (sameSizes(&sizes, &page.containers)) return root;
            std.mem.swap(walk.ContainerSizes, &sizes, &page.containers);
            if (rounds == max_container_rounds) return root;
            try page.style(width, height);
            root = page.root orelse return null;
            try page.layOutRoot(root, page.width, page.height);
        }
    }

    /// Painted again as it is laid out: after a state changed what is
    /// drawn of its boxes and nothing of where they are (`restyle.zig`).
    fn repaint(page: *Page) Error!void {
        const root = page.root orelse return;
        const v = page.viewport orelse return;
        page.changed = .all;
        page.moves = .{};
        page.moved_apart = false;
        // Set in place where boxes were given new styles - with none, the
        // list is painted again as it is, and kept to compare with.
        if (page.restyled_moves and page.restyled_own.len > 0 and page.moved(root, v)) return;
        const was = page.layers;
        // What was drawn, kept to be compared with what is drawn now,
        // and painted into next time; the list kept from the last time
        // painted into now.
        const before = page.display;
        const before_fx = page.fx;
        page.display = page.spare;
        page.fx = page.spare_fx;
        page.spare = .{};
        page.spare_fx = .{};
        page.display.clear();
        page.fx.clear();
        defer {
            page.spare = before;
            page.spare_fx = before_fx;
        }
        // As large as it was: not grown item by item.
        try page.display.reserve(page.memory, before.len);
        try page.fx.effects.reserve(page.memory, before_fx.effects.len);
        const size = [2]i32{ page.width, page.height };
        const caret = page.painted_caret;
        const canvas = page.canvas_from;
        page.laid = false;
        page.marks.clear();
        page.target_marks.clear();
        page.units.clear();
        page.unit_links.clear();
        errdefer page.display.clear();
        const w = @as(i32, @intCast(@min(v[0], 1 << 20))) * seam.unit;
        const h = @as(i32, @intCast(@min(v[1], 1 << 20))) * seam.unit;
        page.width = @max(w, root.x + root.width + root.margin[box_mod.right]);
        page.height = @max(h, root.y + root.height + root.margin[box_mod.bottom]);
        try page.paintBoxes(root, w, h);
        // The pictures of its inline `<svg>`s no box has given back once
        // the lists are compared (since 1.62).
        defer inline_svg.sweep(page.memory, &page.pictures, page.root);
        page.holdView(w, h);
        page.laid = true;
        if (page.mark) |m| try page.findMarks(m, &page.marks, .selection);
        try page.findTargetMarks();
        if (page.width != size[0] or page.height != size[1]) return;
        // Where the caret went, or what the canvas draws may have
        // changed, the lists compared whole.
        const boxes = page.restyled.items();
        // And where what is drawn over what is bound or moves changed -
        // in the other part now, where it is -, all of it.
        if (!page.layers.sameAbove(&was)) return;
        const whole = !std.meta.eql(caret, page.painted_caret) or canvas != page.canvas_from or
            for (boxes) |b| {
                if (b == root or b == canvas) break true;
            } else false;
        page.changed = if (whole)
            damage_mod.between(before.items(), &before_fx, page.display.items(), &page.fx, page.viewportRect())
        else
            damage_mod.ofBoxes(page.memory, before.items(), &before_fx, page.display.items(), &page.fx, page.viewportRect(), boxes);
    }

    /// Painted again where the boxes a restyle gave new styles changed in
    /// their opacity and their transform alone (`restyled_moves`): what
    /// each one's own group does set in the display list as it is, the
    /// page not painted; what changed is where those land, before and
    /// after - all of it where what is drawn over what is bound or moves
    /// changed. False where it cannot be, nothing changed: a stacking
    /// context that wants a group of its own and is drawn in none (a
    /// turn from none), an inline box, the root, the box whose background
    /// the canvas took, a caret that moved, more groups than are kept.
    /// Not inlined: what it keeps on the stack - layers, a painter, some
    /// 6 KB - is not to stay there while `repaint` paints (1.57).
    noinline fn moved(page: *Page, root: *const Box, v: [2]u32) bool {
        const boxes = page.restyled_own.items();
        for (boxes) |b| {
            if (b == root or b == page.canvas_from or b.kind == .@"inline") return false;
            // A drawn `<foreignObject>` is painted again: its group's
            // transform is where it is in its `<svg>` (since 1.59).
            if (b.foreign != null) return false;
            // One in a 3D rendering context is painted again: the
            // context's planes are put in order as they are painted.
            if (paint.depthRole(b) != .none) return false;
        }
        if (!std.meta.eql(page.caretOf(), page.painted_caret)) return false;
        const viewport = page.viewportRect();
        // The groups before and after, not on the stack: 4 KB (1.57).
        const owned = page.memory.alloc(damage_mod.Owned, 2) orelse return false;
        defer page.memory.free(damage_mod.Owned, owned);
        const before = &owned[0];
        const after = &owned[1];
        before.* = .{};
        if (!damage_mod.ownGroups(page.display.items(), &page.fx, viewport, boxes, before)) return false;
        var p = paint.Painter{
            .memory = page.memory,
            .layout = &page.layout,
            .list = &page.display,
            .dark = page.options.settings.dark,
            .filter_base = page.options.filter_base,
            .viewport_width = @as(i32, @intCast(@min(v[0], 1 << 20))) * seam.unit,
            .viewport_height = @as(i32, @intCast(@min(v[1], 1 << 20))) * seam.unit,
            .paths = page.options.paths,
            .fx = &page.fx,
        };
        const items = page.display.items();
        for (boxes) |b| {
            const now = p.ownEffect(b);
            const drawn = for (before.at[0..before.count]) |g| {
                if (items[g.index].box == b) break true;
            } else false;
            // A group of its own is a stacking context's: not a text's,
            // which may have the element's style.
            if (!drawn and b.flags.stacking and (now.opacity < 1 or now.matrix != null or now.seen != null or now.turned_away)) return false;
        }
        const effects = page.fx.effects.items();
        for (before.at[0..before.count], 0..) |g, i| {
            const group = &effects[items[g.index].effect].group;
            page.moves.at[i] = .{ .index = g.index, .opacity = group.opacity, .matrix = group.matrix, .seen = group.seen, .turned_away = group.turned_away };
            // Whether it moves now; where it moves, as far as it landed.
            group.moving = page.movingAt(items, g.index);
            group.swept = if (group.moving) joined(group.swept, fx_mod.landed(group.*)) else null;
            if (group.swept) |s| page.keepSwept(items[g.index].box, s);
            const now = p.ownEffect(items[g.index].box);
            group.opacity = now.opacity;
            group.matrix = now.matrix;
            group.seen = now.seen;
            group.turned_away = now.turned_away;
        }
        page.moves.count = before.count;
        // What holds them reaches as far as they land now; a group made
        // to do something keeps what filters in it to itself.
        page.inkOfGroups();
        if (page.fx.backdrops) page.markIsolating();
        const was = page.layers;
        page.layers = paint.layersOf(items, &page.fx, .{ page.width, page.height }, .{ viewport[2], viewport[3] }, &page.layers_room);
        after.* = .{};
        const known = damage_mod.ownGroups(items, &page.fx, viewport, boxes, after);
        // What is drawn over what is bound or moves changed: in the other
        // part now, where it is - all of it taken.
        const same = page.layers.sameAbove(&was);
        page.changed = if (known and same) damage_mod.readersOver(damage_mod.landed(before, after), &.{.{ .items = items, .store = &page.fx }}, viewport) else .all;
        page.moved_apart = same and page.layers.sameParts(&was) and for (before.at[0..before.count]) |g| {
            if (!page.layers.movesAt(g.index)) break false;
        } else true;
        return true;
    }

    /// Whether the group at `index` of the display list moves
    /// (`fx.Group.moving`): a box's own, its element's animations or
    /// transitions running at the last frame, nothing in it that shifts -
    /// a box that scrolls, or one fixed or sticky, which a layer kept as
    /// it moves would hold as it was.
    fn movingAt(page: *const Page, items: []const paint.Item, index: usize) bool {
        const item = &items[index];
        const g = switch (page.fx.effects.items()[item.effect]) {
            .group => |it| it,
            else => return false,
        };
        if (!g.own) return false;
        // A plane of a 3D rendering context is put in order with the
        // others: not apart.
        if (g.space != 0) return false;
        const node = item.box.node orelse return false;
        const motion = page.motions.of(node) orelse return false;
        if (!motion.live) return false;
        var depth: usize = 0;
        for (items[index + 1 ..]) |it| switch (it.kind) {
            .scroll, .fixed, .sticky => return false,
            .group => depth += 1,
            .ungroup => {
                if (depth == 0) return true;
                depth -= 1;
            },
            else => {},
        };
        return false;
    }

    /// The groups that keep to themselves what blends with what is under
    /// it, or filters that, marked (`fx.Group.isolates`): what blends,
    /// the group it is in (CSS Compositing 1's isolated group); what
    /// filters, its backdrop's root (Filter Effects 2), past the groups
    /// that are none - a box's `isolation: isolate` is none to it.
    fn markIsolating(page: *Page) void {
        const effects = page.fx.effects.items();
        // The groups open, each with whether what it holds blends, or
        // filters what is under it and reads past it.
        const Open = struct { effect: u32, blends: bool, filters: bool };
        var stack: [64]Open = undefined;
        var depth: usize = 0;
        var beyond: usize = 0;
        for (page.display.items()) |*item| switch (item.kind) {
            .group => {
                if (depth == stack.len) {
                    beyond += 1;
                    // Too deep to follow: as if each keeps it.
                    for (stack[0..depth]) |*o| o.* = .{ .effect = o.effect, .blends = true, .filters = true };
                    continue;
                }
                stack[depth] = .{ .effect = item.effect, .blends = false, .filters = false };
                depth += 1;
            },
            .ungroup => {
                if (beyond > 0) {
                    beyond -= 1;
                    continue;
                }
                if (depth == 0) continue;
                depth -= 1;
                const o = stack[depth];
                const g = &effects[o.effect].group;
                g.isolates = o.blends or (g.backdrop_root and o.filters);
                if (depth == 0) continue;
                const up = &stack[depth - 1];
                if (g.blend != vector.BLEND_NORMAL) up.blends = true;
                // A backdrop's root, and one that does something - a
                // layer of its own -, keeps what filters in it.
                const keeps = g.backdrop_root or !fx_mod.isBare(g.*);
                if (g.backdrop[1] > 0 or (o.filters and !keeps)) up.filters = true;
            },
            else => {},
        };
    }

    /// The groups that move marked (`movingAt`), each with as far as its
    /// box's swept before.
    fn markMoving(page: *Page) void {
        if (page.motions.list.len == 0) return;
        const items = page.display.items();
        const effects = page.fx.effects.items();
        for (items, 0..) |*item, index| {
            if (item.kind != .group or !page.movingAt(items, index)) continue;
            const g = &effects[item.effect].group;
            g.moving = true;
            for (page.swept[0..page.swept_count]) |s| {
                if (s.box == item.box) g.swept = s.span;
            }
        }
    }

    /// As far as the group of `box` that moves swept, kept by its box.
    fn keepSwept(page: *Page, box: *const Box, span: fx_mod.Span) void {
        for (page.swept[0..page.swept_count]) |*s| {
            if (s.box == box) {
                s.span = span;
                return;
            }
        }
        if (page.swept_count == page.swept.len) return;
        page.swept[page.swept_count] = .{ .box = box, .span = span };
        page.swept_count += 1;
    }

    /// The boxes laid out painted into the display list, for a viewport
    /// `w` by `h`, and the page as large as what it draws reaches.
    fn paintBoxes(page: *Page, root: *Box, w: i32, h: i32) Error!void {
        page.media.paints +%= 1;
        var p = paint.Painter{
            .memory = page.memory,
            .layout = &page.layout,
            .list = &page.display,
            .dark = page.options.settings.dark,
            .filter_base = page.options.filter_base,
            .pictures = &page.pictures,
            .svg_ids = &page.svg_ids,
            .mask_types = &page.mask_types,
            .media = &page.media,
            .cues = &page.cues,
            .time = page.time,
            .viewport_width = w,
            .viewport_height = h,
            .paths = page.options.paths,
            .units = &page.units,
            .unit_links = &page.unit_links,
            .fx = &page.fx,
            .forms = &page.forms,
            .caret = page.caretOf(),
            .area_focus = page.areaFocus(),
        };
        // Where its frames are painted (since 1.75): theirs put there
        // once it is.
        var frames: List(paint.FramePending) = .{};
        defer frames.deinit(page.memory);
        if (page.nested.list.len > 0 and page.holder == null) p.frames = &frames;
        // Under the root's background, the canvas is its scheme's
        // `Canvas` (CSS Color Adjust 1): white where the page names no
        // scheme.
        const s = page.options.styler;
        const ground = if (page.cascade) |c| s.vtable.systemColour(s.context, c, root.style, .canvas) else 0xFFFFFFFF;
        if (page.cascade) |c| p.accent = s.vtable.systemColour(s.context, c, root.style, .accent_color);
        defer p.deinit();
        const canvas_size = [2]i32{ page.width, page.height };
        try p.page(root, page.width, page.height, ground);
        try @call(.never_inline, nested.splice, .{ page, &frames });
        page.painted_caret = p.caret;
        page.canvas_from = p.canvas_from;
        page.drawing +%= 1;
        page.moved_apart = false;
        // Each apart, their scratch not on a program's stack with the
        // painter's (since 1.62).
        @call(.never_inline, reachOfDisplay, .{page});
        page.growCanvas(p.canvas_items, canvas_size);
        @call(.never_inline, inkOfGroups, .{page});
        if (page.fx.backdrops) page.markIsolating();
        @call(.never_inline, markMoving, .{page});
        const v = page.viewportRect();
        page.layers = paint.layersOf(page.display.items(), &page.fx, .{ page.width, page.height }, .{ v[2], v[3] }, &page.layers_room);
        page.options.fonts.painted();
    }

    /// A frame's page painted into the list `list` of the page it is in,
    /// with that page's effects `store` (`nested.splice`, since 1.75): on
    /// `ground`, the frames in it marked in `frames`. Nothing of it is
    /// found by a point there: its own display list is what that looks
    /// through.
    /// The area of an image map with the focus, where it is shown
    /// (`paint.Painter.area_focus`, since 1.75); null for none.
    fn areaFocus(page: *const Page) ?*const Node {
        const f = page.user.focus orelse return null;
        if (!page.user.focus_visible or !tree.isHtml(f, .area)) return null;
        return f;
    }

    pub fn paintAsFrame(page: *Page, list: *List(paint.Item), store: *fx_mod.Store, frames: *List(paint.FramePending), ground: u32) Error!void {
        const root = page.root orelse return;
        const v = page.viewport orelse return;
        const w = @as(i32, @intCast(@min(v[0], 1 << 20))) * seam.unit;
        const h = @as(i32, @intCast(@min(v[1], 1 << 20))) * seam.unit;
        var p = paint.Painter{
            .memory = page.memory,
            .layout = &page.layout,
            .list = list,
            .dark = page.options.settings.dark,
            .filter_base = page.options.filter_base,
            .pictures = &page.pictures,
            .svg_ids = &page.svg_ids,
            .mask_types = &page.mask_types,
            .media = &page.media,
            .cues = &page.cues,
            .time = page.time,
            .viewport_width = w,
            .viewport_height = h,
            .paths = page.options.paths,
            .fx = store,
            .forms = &page.forms,
            .caret = page.caretOf(),
            .frames = frames,
            .area_focus = page.areaFocus(),
        };
        const s = page.options.styler;
        if (page.cascade) |c| p.accent = s.vtable.systemColour(s.context, c, root.style, .accent_color);
        defer p.deinit();
        try p.page(root, page.width, page.height, ground);
    }

    /// The `Canvas` of the colour scheme `style` uses; null before the
    /// page is styled.
    pub fn canvasOf(page: *const Page, of: *const css.Style) ?u32 {
        const c = page.cascade orelse return null;
        const s = page.options.styler;
        return s.vtable.systemColour(s.context, c, of, .canvas);
    }

    /// The canvas as large as the page is, once what it draws has been
    /// reached (`reachOfDisplay`): its colours - the ground and the
    /// background the root gave it - painted `was` large, as large as the
    /// root and the viewport, made as large as all the page reaches. A
    /// root as high as the viewport (`html, body { height: 100% }`, as
    /// Wikipedia has it) under a page that goes on past it had the
    /// canvas end there, and nothing under the page's margins below it
    /// (since 1.26; CSS Backgrounds 3's 2.11.1 has the canvas reach as
    /// far as the page does). A picture or gradient on the canvas keeps
    /// the size it was painted at.
    fn growCanvas(page: *Page, span: [2]usize, was: [2]i32) void {
        if (page.width == was[0] and page.height == was[1]) return;
        for (page.display.items()[span[0]..span[1]]) |*item| {
            if (item.kind != .rect or item.x != 0 or item.y != 0 or item.width != was[0] or item.height != was[1]) continue;
            item.width = page.width;
            item.height = page.height;
        }
    }

    /// The viewport held to the page as large as it is now.
    fn holdView(page: *Page, w: i32, h: i32) void {
        page.view = .{
            std.math.clamp(page.view[0], 0, @max(0, page.width - w)),
            std.math.clamp(page.view[1], 0, @max(0, page.height - h)),
        };
    }

    /// The page as large as what it draws reaches - within the clips it
    /// is drawn in, but for what is `fixed` to the viewport, which moves
    /// with it (CSS Overflow 3's scrollable overflow).
    fn reachOfDisplay(page: *Page) void {
        var clips: [64][4]i32 = undefined;
        var depth: usize = 0;
        var beyond: usize = 0;
        const far = std.math.maxInt(i32) / 4;
        var current = [4]i32{ -far, -far, far, far };
        // How deep in `fixed` it is, of the shifts open.
        var shifts: [64]bool = undefined;
        var shift_depth: usize = 0;
        var fixed: usize = 0;
        for (page.display.items()) |item| {
            switch (item.kind) {
                .clip => {
                    if (depth == clips.len) {
                        beyond += 1;
                        continue;
                    }
                    clips[depth] = current;
                    depth += 1;
                    current = .{ @max(current[0], item.x), @max(current[1], item.y), @min(current[2], item.x +| item.width), @min(current[3], item.y +| item.height) };
                },
                .unclip => {
                    if (beyond > 0) {
                        beyond -= 1;
                    } else if (depth > 0) {
                        depth -= 1;
                        current = clips[depth];
                    }
                },
                .scroll, .fixed, .sticky => {
                    if (shift_depth < shifts.len) {
                        shifts[shift_depth] = item.kind == .fixed;
                        shift_depth += 1;
                    }
                    if (item.kind == .fixed) fixed += 1;
                },
                .unshift => if (shift_depth > 0) {
                    shift_depth -= 1;
                    if (shifts[shift_depth]) fixed -= 1;
                },
                // What a group holds reaches as far as it is laid out to,
                // its transform aside (CSS Transforms 1 has it reach as
                // far as it is moved; not yet).
                .group, .ungroup => {},
                else => {
                    if (fixed > 0 or item.ink) continue;
                    const r = @min(current[2], item.x +| item.width);
                    const b = @min(current[3], item.y +| item.height);
                    if (r <= current[0] or b <= current[1]) continue;
                    page.width = @max(page.width, r);
                    page.height = @max(page.height, b);
                },
            }
        }
    }

    /// How far what each group holds draws (`fx.Group.ink`), from the
    /// display list: what its items cover - text as far up and down as
    /// its glyphs may reach -, within the clips they are in, the groups
    /// in it as far as they land, moved; and two pixels round it, clear,
    /// that what it lands on as it is moved is mixed with at its edges.
    /// Something moved by a scroll in it is held by a clip in it, or it
    /// is not known. Nor is it for one laid down so that what is under
    /// it goes where it draws nothing (`source-in` and the like): its
    /// layer is as large as it may show.
    pub fn inkOfGroups(page: *Page) void {
        const Frame = struct {
            /// The page's pixels drawn in it so far.
            ink: fx_mod.Span = nothing,
            /// Something in it moves as it is drawn: how far, not known.
            loose: bool = false,
            /// A clip's, in the page's pixels; for a group, its entry in
            /// the effects and its corner.
            clip: ?fx_mod.Span = null,
            effect: u32 = 0,
            corner: [2]i32 = .{ 0, 0 },

            const nothing = fx_mod.Span{ std.math.maxInt(i32), std.math.maxInt(i32), std.math.minInt(i32), std.math.minInt(i32) };

            fn add(f: *@This(), b: fx_mod.Span) void {
                if (b[2] <= b[0] or b[3] <= b[1]) return;
                f.ink = .{ @min(f.ink[0], b[0]), @min(f.ink[1], b[1]), @max(f.ink[2], b[2]), @max(f.ink[3], b[3]) };
            }
        };
        // The page itself at the bottom, never ended.
        var frames: [64]Frame = undefined;
        frames[0] = .{};
        var depth: usize = 1;
        var beyond: usize = 0;
        const effects = page.fx.effects.items();
        for (page.display.items()) |item| {
            const at = &frames[depth - 1];
            switch (item.kind) {
                .clip, .group => {
                    if (beyond > 0 or depth == frames.len) {
                        // Too deep to follow: what holds it not known.
                        beyond += 1;
                        at.loose = true;
                        continue;
                    }
                    var f = Frame{};
                    if (item.kind == .clip) {
                        f.clip = .{ @divFloor(item.x, seam.unit), @divFloor(item.y, seam.unit), ceilPixels(item.x +| item.width), ceilPixels(item.y +| item.height) };
                    } else {
                        f.effect = item.effect;
                        f.corner = .{ fx_mod.pixels(item.x), fx_mod.pixels(item.y) };
                        // A backdrop is drawn within its shape.
                        const g = effects[item.effect].group;
                        if (g.backdrop[1] > 0) if (g.shape) |r| {
                            const b = fx_mod.outward(.{ r.x, r.y, r.width, r.height });
                            f.add(.{ f.corner[0] + b[0], f.corner[1] + b[1], f.corner[0] + b[2], f.corner[1] + b[3] });
                        };
                    }
                    frames[depth] = f;
                    depth += 1;
                },
                .unclip, .ungroup => {
                    if (beyond > 0) {
                        beyond -= 1;
                        continue;
                    }
                    if (depth == 1) continue;
                    depth -= 1;
                    const f = frames[depth];
                    const under = &frames[depth - 1];
                    if (f.clip) |c| {
                        const b = if (f.loose) c else fx_mod.Span{ @max(f.ink[0], c[0]), @max(f.ink[1], c[1]), @min(f.ink[2], c[2]), @min(f.ink[3], c[3]) };
                        under.add(b);
                        continue;
                    }
                    const g = &effects[f.effect].group;
                    // From its corner, cut to its clips.
                    var local = fx_mod.Span{ f.ink[0] -| f.corner[0], f.ink[1] -| f.corner[1], f.ink[2] -| f.corner[0], f.ink[3] -| f.corner[1] };
                    var held = !f.loose;
                    if (g.clip) |r| {
                        const b = fx_mod.outward(.{ r.x, r.y, r.width, r.height });
                        local = if (held) .{ @max(local[0], b[0]), @max(local[1], b[1]), @min(local[2], b[2]), @min(local[3], b[3]) } else b;
                        held = true;
                    }
                    if (g.clip_path) |c| {
                        const b = fx_mod.outward(c.bounds);
                        local = if (held) .{ @max(local[0], b[0]), @max(local[1], b[1]), @min(local[2], b[2]), @min(local[3], b[3]) } else b;
                        held = true;
                    }
                    // An SVG filter draws anywhere in its region - a
                    // flood where the group holds nothing -, and nowhere
                    // past it (since 1.61).
                    const graph = fx_mod.graphSpan(&page.fx, g.*);
                    if (graph) |b| {
                        local = b;
                        held = true;
                    }
                    if (!held) {
                        g.ink = null;
                        under.loose = true;
                        continue;
                    }
                    // A 3D rendering context: where its planes land is
                    // not followed - anywhere, for what holds it. Its ink
                    // is where it and its planes reach unturned, what its
                    // layer is drawn of.
                    if (page.fx.spaceOf(g.*)) |sp| if (sp.root) {
                        under.loose = true;
                    };
                    const clears = switch (g.blend) {
                        vector.BLEND_CLEAR, vector.BLEND_COPY, vector.BLEND_SOURCE_IN, vector.BLEND_DESTINATION_IN, vector.BLEND_SOURCE_OUT, vector.BLEND_DESTINATION_ATOP => true,
                        else => false,
                    };
                    if (local[2] <= local[0] or local[3] <= local[1]) {
                        g.ink = if (clears) null else .{ 0, 0, 0, 0 };
                        continue;
                    }
                    const filtered = (if (graph != null) 0 else fx_mod.filterReach(&page.fx, g.*)) +| 2;
                    local = .{ local[0] -| filtered, local[1] -| filtered, local[2] +| filtered, local[3] +| filtered };
                    g.ink = if (clears) null else local;
                    // Where it lands, moved.
                    const lands = fx_mod.landing(g.*, local);
                    if (lands[2] > lands[0] and lands[3] > lands[1]) under.add(.{ f.corner[0] +| lands[0], f.corner[1] +| lands[1], f.corner[0] +| lands[2], f.corner[1] +| lands[3] });
                },
                // Moved as it is drawn, by as far as a box is scrolled.
                .scroll, .fixed, .sticky => at.loose = true,
                .unshift => {},
                else => {
                    // Text as far up and down as its glyphs may reach, and
                    // across, as it is drawn (`DrawPage`); its outline the
                    // stroke's width further.
                    const reach: i32 = switch (item.kind) {
                        .text => @divTrunc(item.height, 2) +| seam.unit,
                        .stroke => @divTrunc(item.height, 2) +| seam.unit +| @as(i32, @intCast(@max(item.stroke, 0))),
                        else => 0,
                    };
                    at.add(.{
                        @divFloor(item.x -| reach, seam.unit) - 1,
                        @divFloor(item.y -| reach, seam.unit) - 1,
                        ceilPixels(item.x +| item.width +| reach) + 1,
                        ceilPixels(item.y +| item.height +| reach) + 1,
                    });
                },
            }
        }
    }

    /// Each box that scrolls scrolled where its element was before, as
    /// far as it may be now.
    fn restoreScrolls(page: *Page, box: *Box) void {
        if (box.scroll) |s| {
            if (keyOf(box)) |n| {
                for (page.kept.items()) |k| {
                    if (k.node != n) continue;
                    const port = box.scrollport();
                    const most = s.most(port[2], port[3]);
                    s.x = if (s.along_x) std.math.clamp(k.x +| s.lead, 0, most[0]) else 0;
                    s.y = if (s.along_y) std.math.clamp(k.y +| s.lead_down, 0, most[1]) else 0;
                    break;
                }
            }
        }
        var child = box.first;
        while (child) |c| : (child = c.next) page.restoreScrolls(c);
    }

    /// The viewport as the display list's shifts take it: how far it is
    /// scrolled, and how large it is, in 64ths.
    pub fn viewportRect(page: *const Page) [4]i32 {
        const v = page.viewport orelse return .{ page.view[0], page.view[1], 0, 0 };
        return .{ page.view[0], page.view[1], @as(i32, @intCast(@min(v[0], 1 << 20))) * seam.unit, @as(i32, @intCast(@min(v[1], 1 << 20))) * seam.unit };
    }

    /// `node`'s box that scrolls scrolled to (`x`, `y`) - how far what it
    /// holds is moved to the left and up, in 64ths -, as far as it may
    /// be; the viewport for null, which a box `fixed` to it keeps to.
    /// Where on the page what is drawn changed, in 64ths: the box's
    /// scrollport and its bars as they are drawn, the whole viewport for
    /// the viewport; null where nothing moved, or `node` makes no box
    /// that scrolls.
    pub fn scrollNode(page: *Page, node: ?*const Node, x: i32, y: i32) Error!?Rect {
        page.moved_apart = false;
        if (!page.laid) return null;
        // A box of a frame's page: scrolled there, this page painted
        // again with it (since 1.75).
        if (page.frameOf(node)) |inner| {
            const r = (try inner.scrollNode(node, x, y)) orelse return null;
            try page.frameChanged();
            return nested.onTop(inner, page, r);
        }
        const n = node orelse {
            const v = page.viewportRect();
            const to = [2]i32{
                std.math.clamp(x, 0, @max(0, page.width - v[2])),
                std.math.clamp(y, 0, @max(0, page.height - v[3])),
            };
            if (to[0] == page.view[0] and to[1] == page.view[1]) return null;
            page.view = to;
            try page.scrollMarksMoved();
            if (page.lazy and !page.stale) page.stale = page.anyNear(null);
            // A lazy frame come near the view: laid out again, which
            // fetches it (since 1.75).
            if (!page.stale and nested.lazyNear(page)) page.stale = true;
            // Boxes placed by anchors laid out again where their anchors
            // went, where the page's scroll moves those and not them
            // (since 1.72).
            if (page.layout.anchored_view) page.stale = true;
            if (timelines.follow(page)) page.timelines_moved = true;
            return .{ .x = to[0], .y = to[1], .width = v[2], .height = v[3] };
        };
        const root = page.root orelse return null;
        const box = scrollerOf(root, n) orelse return null;
        const s = box.scroll.?;
        const port = box.scrollport();
        const most = s.most(port[2], port[3]);
        const to = [2]i32{
            if (s.along_x) std.math.clamp(x, 0, most[0]) else 0,
            if (s.along_y) std.math.clamp(y, 0, most[1]) else 0,
        };
        if (to[0] == s.x and to[1] == s.y) return null;
        s.x = to[0];
        s.y = to[1];
        // A frame's page scrolled: where it is drawn moved (since 1.75).
        if (box.nested) |f| if (f.page) |inner| {
            inner.view = to;
            _ = nested.scrolled(f);
            return page.drawnArea(box);
        };
        try page.keepScroll(n, to[0] - s.lead, to[1] - s.lead_down);
        try page.scrollMarksMoved();
        if (page.lazy and !page.stale) page.stale = page.anyNear(null);
        if (page.layout.anchored_scrolls) page.stale = true;
        if (timelines.follow(page)) page.timelines_moved = true;
        return page.drawnArea(box);
    }

    /// A scroll that changed which scroll buttons are disabled or which
    /// markers are current: the page styled again as it is laid out
    /// next (`layOutAsked`, since 1.77).
    fn scrollMarksMoved(page: *Page) Error!void {
        if (page.scroll_subjects.len == 0) return;
        if (try scroll_boxes.update(page)) {
            page.scroll_restyle = true;
            page.stale = true;
        }
    }

    /// Where `node`'s box that scrolls is scrolled to and how far it may
    /// be, in 64ths; the viewport's for null; null where it makes no box
    /// that scrolls, or the page is not laid out.
    pub fn nodeScroll(page: *const Page, node: ?*const Node) ?ScrollState {
        if (!page.laid) return null;
        if (@constCast(page).frameOf(node)) |inner| {
            var st = inner.nodeScroll(node) orelse return null;
            const o = nested.onTop(inner, @constCast(page), .{ .x = 0, .y = 0, .width = 0, .height = 0 });
            st.view_x +|= o.x;
            st.view_y +|= o.y;
            return st;
        }
        const n = node orelse {
            const v = page.viewportRect();
            return .{
                .x = page.view[0],
                .y = page.view[1],
                .most_x = @max(0, page.width - v[2]),
                .most_y = @max(0, page.height - v[3]),
                .view_width = v[2],
                .view_height = v[3],
                .width = page.width,
                .height = page.height,
                .view_x = page.view[0],
                .view_y = page.view[1],
                .track_v = v[3],
                .track_h = v[2],
            };
        };
        const root = page.root orelse return null;
        const box = scrollerOf(root, n) orelse return null;
        const s = box.scroll.?;
        const port = box.scrollport();
        const most = s.most(port[2], port[3]);
        const at = page.drawnPort(box);
        const places = paint.barPlaces(box);
        var out = ScrollState{
            .x = s.x,
            .y = s.y,
            .most_x = if (s.along_x) most[0] else 0,
            .most_y = if (s.along_y) most[1] else 0,
            .view_width = port[2],
            .view_height = port[3],
            .width = @max(port[2], s.width),
            .height = @max(port[3], s.height),
            .view_x = if (at) |a| a[0] else 0,
            .view_y = if (at) |a| a[1] else 0,
            .track_v = port[3],
            .track_h = port[2],
        };
        if (places.v) |v| {
            const parts = paint.barParts(box, true, v.height, v.width);
            const from = v.y - port[1];
            out.track_v = parts.track;
            out.track_v_at = from + parts.track_at;
            if (parts.thumb > 0) {
                out.thumb_v_at = from + parts.thumb_at;
                out.thumb_v = parts.thumb;
            }
        }
        if (places.h) |h| {
            const parts = paint.barParts(box, false, h.width, h.height);
            const from = h.x - port[0];
            out.track_h = parts.track;
            out.track_h_at = from + parts.track_at;
            if (parts.thumb > 0) {
                out.thumb_h_at = from + parts.thumb_at;
                out.thumb_h = parts.thumb;
            }
        }
        return out;
    }

    /// The state (`HTMLBS_*`) of `part` (`HTMLHP_*`) of the bars of
    /// `node`'s box that scrolls (`SetBarState`): under the pointer or
    /// pressed, one part of its bars each; `HTMLHP_CONTENT` with
    /// `HTMLBS_NONE` none of them. The pixels on the page, in 64ths, of
    /// the bar - or the two - whose look changed, a part pressed or let
    /// go; null
    /// where none did, or `node` makes no box that scrolls with bars.
    pub fn setBarState(page: *Page, node: ?*const Node, part: u32, state: u32) ?Rect {
        if (!page.laid) return null;
        if (page.frameOf(node)) |inner| {
            const r = inner.setBarState(node, part, state) orelse return null;
            page.frameChanged() catch return nested.onTop(inner, page, r);
            return nested.onTop(inner, page, r);
        }
        const n = node orelse return null;
        const root = page.root orelse return null;
        const box = scrollerOf(root, n) orelse return null;
        const s = box.scroll.?;
        const was = s.pressed;
        const was_hovered = s.hovered;
        const was_pieces = [2]u8{ s.hovered_piece, s.pressed_piece };
        // On a track, the piece the last hit found (`hit_piece`).
        const piece: u8 = if (part == sdk_html.HTMLHP_TRACK_V or part == sdk_html.HTMLHP_TRACK_H) page.hit_piece else 0;
        if (part == sdk_html.HTMLHP_CONTENT) {
            if (state != sdk_html.HTMLBS_NONE) return null;
            s.hovered = 0;
            s.pressed = 0;
        } else {
            switch (state) {
                sdk_html.HTMLBS_NONE => {
                    if (s.hovered == part) s.hovered = 0;
                    if (s.pressed == part) s.pressed = 0;
                },
                sdk_html.HTMLBS_HOVER => {
                    s.hovered = part;
                    s.hovered_piece = piece;
                    if (s.pressed == part) s.pressed = 0;
                },
                sdk_html.HTMLBS_PRESSED => {
                    s.pressed = part;
                    s.pressed_piece = piece;
                },
                else => return null,
            }
        }
        if (s.hovered == 0) s.hovered_piece = 0;
        if (s.pressed == 0) s.pressed_piece = 0;
        // Only the thumb and the arrows are drawn pressed.
        const drawn = struct {
            fn of(p: u32) u32 {
                return switch (p) {
                    sdk_html.HTMLHP_THUMB_V, sdk_html.HTMLHP_THUMB_H, sdk_html.HTMLHP_ARROW_UP, sdk_html.HTMLHP_ARROW_DOWN, sdk_html.HTMLHP_ARROW_LEFT, sdk_html.HTMLHP_ARROW_RIGHT => p,
                    else => 0,
                };
            }
        };
        // Bars of their parts' styles (since 1.79): each part drawn
        // hovered and pressed, the bars of the parts that were and are.
        const custom = custom_bars.of(box) != null;
        if (custom) {
            if (was == s.pressed and was_hovered == s.hovered and was_pieces[0] == s.hovered_piece and was_pieces[1] == s.pressed_piece) return null;
        } else if (drawn.of(was) == drawn.of(s.pressed)) return null;
        // The bars of the parts pressed and let go, where they are drawn
        // now.
        const Along = struct {
            fn vertical(p: u32) bool {
                return p == sdk_html.HTMLHP_THUMB_V or p == sdk_html.HTMLHP_ARROW_UP or p == sdk_html.HTMLHP_ARROW_DOWN or p == sdk_html.HTMLHP_TRACK_V;
            }
        };
        const changed = if (custom) [4]u32{ was, s.pressed, was_hovered, s.hovered } else [4]u32{ drawn.of(was), drawn.of(s.pressed), 0, 0 };
        var shifts = paint.Shifts{ .viewport = page.viewportRect() };
        var area: ?Rect = null;
        for (page.display.items()) |*item| {
            if (shifts.take(item)) continue;
            if (item.kind != .thumb or item.box != box) continue;
            const of_it = for (changed) |c| {
                if (c != 0 and Along.vertical(c) == item.vertical) break true;
            } else false;
            if (!of_it) continue;
            const r = Rect{ .x = item.x + shifts.x, .y = item.y + shifts.y, .width = item.width, .height = item.height };
            area = if (area) |a| join(a, r) else r;
        }
        return area;
    }

    /// The pointer at (`x`, `y`), in 64ths, over the page - off it, over
    /// nothing -: what of its media elements' controls is under it,
    /// drawn as Chrome draws it hovered (`media.point`, since 1.62;
    /// `PointPage`), the page painted again where that changed. Where on
    /// the page, in 64ths, what is drawn changed; null where nothing did.
    pub fn point(page: *Page, x: i32, y: i32) Error!?Rect {
        if (!page.laid or page.media.list.len == 0) return null;
        page.time = page.clockNow();
        var over: ?*const Node = null;
        if (page.hit(x, y)) |h| {
            if (h.part == sdk_html.HTMLHP_CONTENT) over = media_mod.withControls(h.node);
        }
        const area = media_mod.point(page, over, x, y) orelse return null;
        page.restyled.clear();
        page.restyled_own.clear();
        page.restyled_moves = false;
        try page.repaint();
        page.redrawn = .painted;
        page.changed = .{ .part = .{ @divFloor(area.x, seam.unit), @divFloor(area.y, seam.unit), @divFloor(area.x +| area.width +| seam.unit - 1, seam.unit), @divFloor(area.y +| area.height +| seam.unit - 1, seam.unit) } };
        return area;
    }

    /// Where `n` was scrolled to, kept for the layouts to come.
    fn keepScroll(page: *Page, n: *const Node, x: i32, y: i32) Error!void {
        for (page.kept.items()) |*k| {
            if (k.node == n) {
                k.x = x;
                k.y = y;
                return;
            }
        }
        try page.kept.append(page.memory, .{ .node = n, .x = x, .y = y });
    }

    /// Where a box that scrolls is drawn now - its clip and its bars,
    /// moved as what it is in is scrolled -, joined.
    fn drawnArea(page: *const Page, box: *const Box) ?Rect {
        var shifts = paint.Shifts{ .viewport = page.viewportRect() };
        var area: ?Rect = null;
        for (page.display.items()) |*item| {
            if (shifts.take(item)) continue;
            if (item.box != box) continue;
            if (item.kind != .clip and item.kind != .thumb) continue;
            const r = Rect{ .x = item.x +| shifts.x, .y = item.y +| shifts.y, .width = item.width, .height = item.height };
            area = if (area) |a| join(a, r) else r;
        }
        return area;
    }

    /// Where a box that scrolls has its scrollport drawn now: the top
    /// left of its clip, moved as what it is in is scrolled.
    fn drawnPort(page: *const Page, box: *const Box) ?[2]i32 {
        var shifts = paint.Shifts{ .viewport = page.viewportRect() };
        for (page.display.items()) |*item| {
            if (shifts.take(item)) continue;
            if (item.kind == .clip and item.box == box) return .{ item.x + shifts.x, item.y + shifts.y };
        }
        return null;
    }

    /// `which` of the states a program gives (`HTMLSTATE_*`) given to
    /// `node` where `set` has them, and taken from it where it does not.
    /// Each is held by one element at a time: the one that had it before
    /// has it no more. Where that changes anything, what the states reach
    /// is styled again for the viewport the page was laid out for
    /// (`restyle.zig`): where only what is drawn changed, the page is
    /// painted again; else styled and laid out again whole. Whether any
    /// state changed; `redrawn` what that did.
    pub fn setState(page: *Page, node: *const Node, which: u32, set: u32) Error!bool {
        if (page.frameOf(node)) |inner| return page.stateInFrame(inner, node, which, set);
        return page.setStateOwn(node, which, set);
    }

    /// The states that are one element's at a time, which the element of
    /// the frame an element in a frame's page has is given too.
    const frame_states = sdk_html.HTMLSTATE_HOVER | sdk_html.HTMLSTATE_ACTIVE | sdk_html.HTMLSTATE_FOCUS;

    /// `setState` for an element of a frame's page (since 1.75): the
    /// element of each frame it is in hovered, active and focused with
    /// it, as Blink's frame owners are, then it; this page painted again
    /// with what that changed.
    fn stateInFrame(page: *Page, inner: *Page, node: *const Node, which: u32, set: u32) Error!bool {
        const f = inner.holder orelse return false;
        var changed = false;
        if (which & frame_states != 0) changed = try page.setState(f.node, which & frame_states, set);
        if (try inner.setStateOwn(node, which, set)) changed = true;
        if (!changed) return false;
        try page.frameChanged();
        return true;
    }

    /// The states `which` taken from what holds them in its frames'
    /// pages, an element of its own given or denied them (since 1.75).
    /// Whether any was.
    fn clearFrameStates(page: *Page, which: u32) Error!bool {
        var any = false;
        for (page.nested.list.items()) |f| {
            const inner = f.page orelse continue;
            const slots = [_]struct { bit: u32, node: ?*const Node }{
                .{ .bit = sdk_html.HTMLSTATE_HOVER, .node = inner.user.hover },
                .{ .bit = sdk_html.HTMLSTATE_ACTIVE, .node = inner.user.active },
                .{ .bit = sdk_html.HTMLSTATE_FOCUS, .node = inner.user.focus },
            };
            for (slots) |s| {
                if (which & s.bit == 0) continue;
                const held = s.node orelse continue;
                if (try inner.setStateOwn(held, s.bit, 0)) any = true;
            }
        }
        return any;
    }

    /// A frame's page changed (since 1.75): the frames laid out as they
    /// are, this page painted again with them - all of it damaged.
    pub fn frameChanged(page: *Page) Error!void {
        if (!page.laid) return;
        const top = nested.topOf(page);
        _ = try nested.layOutAll(top);
        // What it drew of the frames' pages may be of boxes laid out
        // anew: not compared with, all of it damaged.
        top.display.clear();
        top.fx.clear();
        top.restyled_moves = false;
        top.restyled.clear();
        top.restyled_own.clear();
        try top.repaint();
        top.redrawn = .painted;
        top.changed = .all;
    }

    /// A marker's or button's state `bit` (`slot`) as `setStateOwn` gives
    /// `node` it, or takes it away: `own` where it is the marker or button
    /// found under the pointer; whether that changed.
    fn scrollState(slot: *?scroll_boxes.Focus, bit: u32, which: u32, set: u32, node: *const Node, own: ?scroll_boxes.Focus) bool {
        if (which & bit == 0) return false;
        const was = slot.*;
        const now: ?scroll_boxes.Focus = if (set & bit != 0) own else if (was != null and was.?.node == node) null else was;
        const same = if (now) |n| (if (was) |w| n.eql(w) else false) else was == null;
        if (same) return false;
        slot.* = now;
        return true;
    }

    fn setStateOwn(page: *Page, node: *const Node, which: u32, set: u32) Error!bool {
        const was = page.user;
        var changed = false;
        // A target given: the closed details and the `hidden=until-found`
        // elements it is in shown (since 1.75).
        const revealed = which & set & sdk_html.HTMLSTATE_TARGET != 0 and act.revealAncestors(page, node);
        if (revealed) changed = true;
        // The pointer moved over a media element, or from it: its
        // controls shown or hidden (since 1.58).
        var media_before: ?damage_mod.Span = null;
        var media_moved = false;
        if (which & sdk_html.HTMLSTATE_HOVER != 0 and page.media.list.len > 0) {
            page.time = page.clockNow();
            media_before = media_mod.drawnArea(page, false);
            media_moved = media_mod.pointer(page, was.hover, if (set & sdk_html.HTMLSTATE_HOVER != 0) node else if (was.hover == node) null else was.hover);
        }
        const slots = [_]struct { bit: u32, slot: *?*const Node }{
            .{ .bit = sdk_html.HTMLSTATE_HOVER, .slot = &page.user.hover },
            .{ .bit = sdk_html.HTMLSTATE_ACTIVE, .slot = &page.user.active },
            .{ .bit = sdk_html.HTMLSTATE_FOCUS, .slot = &page.user.focus },
            .{ .bit = sdk_html.HTMLSTATE_TARGET, .slot = &page.user.target },
        };
        for (slots) |s| {
            if (which & s.bit == 0) continue;
            const now: ?*const Node = if (set & s.bit != 0) node else if (s.slot.* == node) null else s.slot.*;
            if (now == s.slot.*) continue;
            s.slot.* = now;
            changed = true;
        }
        // The marker or button the pointer is over, or presses: its own
        // `:hover` and `:active` with its element's, its boxes made
        // again (since 1.77).
        var scroll_states = false;
        if (which & (sdk_html.HTMLSTATE_HOVER | sdk_html.HTMLSTATE_ACTIVE) != 0 and
            (page.scroll_subjects.len > 0 or page.scroll_hover != null or page.scroll_active != null))
        {
            const own: ?scroll_boxes.Focus = if (page.hit_scroll) |f| (if (f.node == node) f else null) else null;
            if (scrollState(&page.scroll_hover, sdk_html.HTMLSTATE_HOVER, which, set, node, own)) scroll_states = true;
            if (scrollState(&page.scroll_active, sdk_html.HTMLSTATE_ACTIVE, which, set, node, own)) scroll_states = true;
            if (scroll_states) changed = true;
        }
        // Its frames' elements hold them no more (since 1.75).
        const frames_cleared = changed and page.nested.list.len > 0 and try page.clearFrameStates(which & frame_states);
        // A media element held no more, or another held: what a press
        // on it began on forgotten - the next is no drag (since 1.58).
        if (which & sdk_html.HTMLSTATE_ACTIVE != 0 and page.user.active != was.active) media_mod.letGo(page);
        // The focus the program moves is shown as the one before it
        // was: after a key, or in a field typed into.
        if (which & sdk_html.HTMLSTATE_FOCUS != 0 and act.showFocus(page)) changed = true;
        if (!changed) {
            if (!media_moved or !page.laid) return false;
            page.redrawn = .nothing;
            try page.mediaRepaint(media_before);
            return true;
        }
        page.redrawn = .laid_out;
        // The time the state changed at: what its transitions start at.
        page.time = page.clockNow();
        const v = page.viewport orelse return true;
        const clock = page.options.clock;
        const started = if (clock) |c| c() else 0;
        // A focus or a target given in a part skipped: the page laid out
        // with it shown (CSS Contain 2's 4.1).
        const shown = page.lazy and page.laid and set & which & (sdk_html.HTMLSTATE_FOCUS | sdk_html.HTMLSTATE_TARGET) != 0 and
            page.anyNear(node);
        const outcome: restyle.Outcome = if (shown or revealed or scroll_states) .whole else restyle.restyle(page, was) catch .whole;
        switch (outcome) {
            .unseen => page.redrawn = .nothing,
            .painted => {
                page.redrawn = .painted;
                const styled = if (clock) |c| c() else 0;
                try page.repaint();
                if (clock) |c| page.took = .{ styled - started, 0, c() - styled };
            },
            .whole => {
                // The styles before kept: what transitions start from.
                page.keep_styles = true;
                try page.layOut(v[0], v[1]);
            },
        }
        // A transition the state started shown from where it starts:
        // what the state drew otherwise kept with what its first frame
        // draws otherwise than the state did, the page painted twice.
        if (page.motion_started) {
            const state_changed = page.changed;
            const state_painted = page.redrawn == .painted;
            _ = try page.frame();
            if (state_painted and page.redrawn == .painted) switch (state_changed) {
                .all => page.changed = .all,
                .nothing => {},
                .part => |span| page.addDamage(span),
            };
        }
        if (frames_cleared and page.redrawn == .nothing and page.laid) {
            try page.repaint();
            page.redrawn = .painted;
        }
        // Controls the pointer showed or hid drawn again where they were
        // and are.
        if (media_moved and page.redrawn == .nothing and page.laid) {
            try page.mediaRepaint(media_before);
        } else if (media_moved and page.redrawn == .painted) {
            if (media_before) |s| page.addDamage(s);
            if (media_mod.drawnArea(page, false)) |s| page.addDamage(s);
        }
        return true;
    }

    /// What a wheel or a key scrolling by (`dx`, `dy`) at (`x`, `y`)
    /// scrolls, and where to (`scrolling.zig`), in 64ths; none where
    /// nothing may be scrolled that way.
    pub fn scrollTarget(page: *Page, x: i32, y: i32, dx: i32, dy: i32) Error!?scrolling.Target {
        if (!page.laid) return null;
        if (page.nested.list.len > 0) if (try page.scrollTargetInFrame(x, y, dx, dy)) |t| return t;
        return scrolling.target(page, x, y, dx, dy);
    }

    /// What a wheel or a key scrolls in the frame at (`x`, `y`) (since
    /// 1.75): what scrolls in its page there, or its page - the frame's
    /// element, whose box scrolls it -; none where nothing there may be
    /// scrolled that way, and what holds the frame is asked.
    fn scrollTargetInFrame(page: *Page, x: i32, y: i32, dx: i32, dy: i32) Error!?scrolling.Target {
        const found = page.hitFound(x, y) orelse return null;
        const fb = found.frame orelse return null;
        const f = fb.nested orelse return null;
        const inner = f.page orelse return null;
        var t = (try inner.scrollTarget(found.frame_at[0] +| inner.view[0], found.frame_at[1] +| inner.view[1], dx, dy)) orelse return null;
        if (t.damage) |d| t.damage = nested.onTop(inner, page, d);
        if (t.node != null) return t;
        if (fb.scroll == null) return null;
        t.node = elementOf(fb);
        return t;
    }

    /// Where to scroll to show `node`, the boxes that scroll it inside
    /// the viewport scrolled there now (`scrolling.zig`); none where it
    /// makes no box.
    pub fn reveal(page: *Page, node: *const Node) Error!?scrolling.Target {
        if (!page.laid) return null;
        // In a frame's page: where to scroll there, its viewport the
        // frame's element's box (since 1.75).
        if (page.frameOf(node)) |inner| {
            var t = (try inner.reveal(node)) orelse return null;
            if (t.damage) |d| t.damage = nested.onTop(inner, page, d);
            if (t.node == null) t.node = if (inner.holder) |f| f.node else null;
            return t;
        }
        return scrolling.reveal(page, node);
    }

    /// A press at (`x`, `y`), in 64ths, on `node` - the innermost element
    /// there, or none -: what a browser does by default (`act.zig`).
    /// `HTMLACT_*`; the page laid out again where it changed.
    pub fn activate(page: *Page, node: ?*const Node, x: i32, y: i32) Error!u32 {
        if (page.frameOf(node)) |inner| return page.activateInFrame(inner, node.?, x, y);
        return act.activate(page, node, x, y);
    }

    /// A key given to the element with the focus (`HTMLKEY_*` or a
    /// character, with `HTMLKEYF_*`). `HTMLACT_*`.
    pub fn key(page: *Page, k: u32) Error!u32 {
        // The focus in a frame's page: the key given there (since 1.75) -
        // but Tab, which goes on out of it here past its end
        // (`act.tabStep`), unless an open menu there takes it.
        if (page.user.focus) |held| if (page.nested.of(held)) |f| if (f.page) |inner| if (inner.user.focus != null) {
            if (k & sdk_html.HTMLKEY_MASK == sdk_html.HTMLKEY_TAB and !act.menuTakesKeys(inner)) return act.key(page, k);
            const answer = try inner.key(k);
            return page.afterFrame(inner, answer);
        };
        return act.key(page, k);
    }

    /// A press on an element of a frame's page, at (`x`, `y`) on this
    /// page (since 1.75): pressed there, at the point it is at there;
    /// the frames it is in hold the focus where it took it.
    fn activateInFrame(page: *Page, inner: *Page, node: *const Node, x: i32, y: i32) Error!u32 {
        const o = nested.onTop(inner, page, .{ .x = 0, .y = 0, .width = 0, .height = 0 });
        const answer = try inner.activate(node, x -| o.x, y -| o.y);
        if (inner.user.focus != null) {
            var p = inner;
            while (p.holder) |f| {
                f.owner.user.focus = f.node;
                if (f.owner == page) break;
                p = f.owner;
            }
        }
        return page.afterFrame(inner, answer);
    }

    /// What a press or a key in a frame's page answered, answered here
    /// (since 1.75): a link followed where its target says (`nested.
    /// follow`) - in a frame, which then shows where it goes, or by the
    /// program -; a form sent by the program; this page painted again
    /// where the frame's changed.
    fn afterFrame(page: *Page, inner: *Page, answer: u32) Error!u32 {
        page.pending.clear();
        switch (answer) {
            sdk_html.HTMLACT_LINK, sdk_html.HTMLACT_SUBMIT, sdk_html.HTMLACT_FILE => {
                const in_frame = if (answer == sdk_html.HTMLACT_LINK) try nested.follow(page, inner) else false;
                if (in_frame) {
                    try page.frameChanged();
                    page.pending.changed = true;
                    return sdk_html.HTMLACT_CHANGED;
                }
                // Taken over by this page: the program's to follow.
                const from = &inner.pending;
                page.pending.action = from.action;
                page.pending.node = from.node;
                page.pending.post = from.post;
                try page.pending.address.appendSlice(page.memory, from.address.items());
                try page.pending.content_type.appendSlice(page.memory, from.content_type.items());
                try page.pending.body.appendSlice(page.memory, from.body.items());
                if (from.changed) {
                    try page.frameChanged();
                    page.pending.changed = true;
                }
                return answer;
            },
            else => {},
        }
        if (answer == sdk_html.HTMLACT_CHANGED or inner.pending.changed) {
            try page.frameChanged();
            page.pending.changed = true;
        }
        return answer;
    }

    /// The page of the frame whose document holds `node`, where that is
    /// not this page's own (`nested.zig`, since 1.75): what is asked of
    /// the node is asked of that page.
    fn frameOf(page: *Page, node: ?*const Node) ?*Page {
        const n = node orelse return null;
        if (page.nested.list.len == 0) return null;
        if (n.document) |d| if (d == @constCast(page.document)) return null;
        const p = nested.pageOf(page, n) orelse return null;
        return if (p == page) null else p;
    }

    /// The text the pointer marks at (`x`, `y`), in 64ths, in the field
    /// with the focus (`HTMLMF_*`, since 1.36): whether the caret or the
    /// mark moved.
    pub fn markField(page: *Page, x: i32, y: i32, how: u32) Error!bool {
        return act.markField(page, x, y, how);
    }

    /// A box's resizer pressed or dragged to (`x`, `y`), in 64ths
    /// (`HTMLRS_*`, since 1.44): whether one was pressed, or the box
    /// resized.
    pub fn resizeNode(page: *Page, x: i32, y: i32, how: u32) Error!bool {
        return act.resizeNode(page, x, y, how);
    }

    /// What is marked in the text field with the focus, into `out`
    /// (since 1.37); false where nothing is, or it is a password field.
    pub fn fieldMarkText(page: *Page, out: *List(u8)) Error!bool {
        return act.fieldMarkText(page, out);
    }

    /// Text put into the text field with the focus as typing it would
    /// put it (since 1.37). `HTMLACT_*`.
    pub fn insertFieldText(page: *Page, added: []const u8) Error!u32 {
        return act.insertFieldText(page, added);
    }

    /// A field's value as the program reads it, into `out`; false for an
    /// element that is no field.
    pub fn fieldValue(page: *Page, node: *const Node, out: *List(u8)) Error!bool {
        return act.fieldValue(page, node, out);
    }

    /// A field's value set by the program; false for an element that is
    /// no field.
    pub fn setFieldValue(page: *Page, node: *const Node, value: []const u8) Error!bool {
        return act.setFieldValue(page, node, value);
    }

    /// The text from `from` to `to` marked - in either order; a place
    /// with no node the page's start for `from` and its end for `to` -,
    /// or nothing for null. Where on the page that changes what is
    /// drawn, in 64ths: what was marked and what is; null where neither
    /// is anything.
    pub fn markText(page: *Page, from: ?sdk_html.Place, to: ?sdk_html.Place) Error!?Rect {
        var damage = page.marksArea(page.marks.items());
        page.marks.clear();
        page.mark = null;
        page.drawing +%= 1;
        page.moved_apart = false;
        const start = from orelse return damage;
        const end = to orelse return damage;
        page.mark = if (placeBefore(end, start)) .{ end, start } else .{ start, end };
        if (page.laid) try page.findMarks(page.mark.?, &page.marks, .selection);
        if (page.marksArea(page.marks.items())) |area| damage = if (damage) |d| join(d, area) else area;
        return damage;
    }

    /// What `TargetText` finds: how many of the directives' texts, where
    /// the first is drawn, and where what is drawn changed, in 64ths.
    pub const TargetFound = struct {
        count: usize = 0,
        first: ?Rect = null,
        damage: ?Rect = null,
    };

    /// The text a URL's text directives name (`#:~:text=`,
    /// `fragment.zig`) found on the page laid out and marked
    /// `::target-text`, in place of what was; nothing for null. Kept as
    /// the page is laid out again, until it is called once more.
    pub fn targetText(page: *Page, directives: ?[]const u8) Error!TargetFound {
        var out = TargetFound{ .damage = page.marksArea(page.target_marks.items()) };
        page.target_marks.clear();
        page.targets.clear();
        page.drawing +%= 1;
        page.moved_apart = false;
        const d = directives orelse return out;
        if (!page.laid) return out;
        const root = page.root orelse return out;
        errdefer page.targets.clear();
        try fragment.find(page.memory, root, d, &page.targets);
        out.count = page.targets.len;
        if (out.count == 0) return out;
        // Where the first is: its runs alone, then all.
        try page.findMarks(page.targets.items()[0], &page.target_marks, .target);
        out.first = page.marksArea(page.target_marks.items());
        try page.findTargetMarks();
        if (page.marksArea(page.target_marks.items())) |area| out.damage = if (out.damage) |dm| join(dm, area) else area;
        return out;
    }

    /// The runs the texts found cover, in the display list's order.
    fn findTargetMarks(page: *Page) Error!void {
        page.target_marks.clear();
        for (page.targets.items()) |r| try page.findMarks(r, &page.target_marks, .target);
        try memory_mod.sortStable(Mark, page.memory, page.target_marks.items(), {}, struct {
            fn less(_: void, a: Mark, b: Mark) bool {
                return a.index < b.index;
            }
        }.less);
    }

    /// Where the runs `marks` are drawn, joined; null for none.
    fn marksArea(page: *const Page, marks: []const Mark) ?Rect {
        var area: ?Rect = null;
        const items = page.display.items();
        for (marks) |m| {
            const item = items[m.index];
            const r = if (item.column != 0)
                Rect{ .x = item.x, .y = item.y + m.x0, .width = item.width, .height = m.x1 - m.x0 }
            else
                Rect{ .x = item.x + m.x0, .y = item.y, .width = m.x1 - m.x0, .height = item.height };
            area = if (area) |a| join(a, r) else r;
        }
        return area;
    }

    /// The runs of the display list's text that the mark from `m[0]` to
    /// `m[1]` covers, each as far as it does, in the colours it is
    /// marked in: a run read from right to left from its right end.
    fn findMarks(page: *Page, m: [2]sdk_html.Place, out: *List(Mark), which: enum { selection, target }) Error!void {
        errdefer out.clear();
        const fonts = page.layout.fonts;
        const s = page.options.styler;
        for (page.display.items(), 0..) |item, index| {
            if (item.kind != .text) continue;
            const ls = item.lines orelse continue;
            const f = ls.fragments[item.fragment];
            const it = &ls.items[f.item];
            if (it.box.pseudo != .none) continue;
            const node = it.box.node orelse continue;
            // The part of the node's text that is marked.
            var low: usize = 0;
            var high: usize = std.math.maxInt(usize);
            if (m[0].node) |first| {
                if (first == node) low = m[0].offset else if (!flat.precedes(first, node)) continue;
            }
            if (m[1].node) |last| {
                if (last == node) high = m[1].offset else if (!flat.precedes(node, last)) continue;
            }
            if (high <= low) continue;
            // That part of the run, in the block's text.
            var a: ?u32 = null;
            var b: u32 = f.start;
            var w = line.Walk.of(ls.anchors, it);
            while (w.next()) |step| {
                if (step.end <= step.start or step.start < f.start) continue;
                if (step.end > f.end) break;
                if (step.from < high and step.to > low) {
                    if (a == null) a = step.start;
                    b = step.end;
                }
            }
            const begin = a orelse continue;
            if (b <= begin) continue;
            const font = item.font orelse continue;
            // How far the run reaches from its start to each end of the
            // mark, read in its direction - down its column, or up it
            // from its bottom, for one set in a column.
            const column: ?seam.Orientation = if (item.column != 0) @enumFromInt(item.column) else null;
            const length = if (column != null) item.height else item.width;
            const back = if (column) |o| (o == .sideways_left) != item.rtl else item.rtl;
            const to_begin = if (begin > f.start) fonts.lengthIn(font, ls.text[f.start..begin], item.spacing, column, item.rtl) else 0;
            const to_end = if (b < f.end) fonts.lengthIn(font, ls.text[f.start..b], item.spacing, column, item.rtl) else length;
            const x0 = if (back) length - to_end else to_begin;
            const x1 = if (back) length - to_begin else to_end;
            const box = it.box;
            var ink: u32 = 0;
            var ground: u32 = 0;
            const own = if (which == .selection) box.selection else box.target_text;
            if (own) |marked| {
                ink = marked.text.color.argb;
                ground = marked.background.color.argb;
            } else if (page.cascade) |c| {
                ink = s.vtable.systemColour(s.context, c, box.style, if (which == .selection) .highlight_text else .mark_text);
                ground = s.vtable.systemColour(s.context, c, box.style, if (which == .selection) .highlight else .mark);
            }
            try out.append(page.memory, .{ .index = @intCast(index), .x0 = x0, .x1 = @max(x0, x1), .ink = ink, .ground = ground });
        }
    }

    /// The caret to draw: in the text field with the focus, where it is
    /// in what the field shows, and the other end of what is marked.
    fn caretOf(page: *Page) ?paint.Caret {
        const field = page.forms.caret_field orelse return null;
        if (page.user.focus != field) return null;
        var value: List(u8) = .{};
        defer value.deinit(page.memory);
        forms_mod.shownValue(&page.forms, field, &value, page.memory) catch return null;
        const password = tree.isHtml(field, .input) and std.mem.eql(u8, states.inputType(field), "password");
        var highlight: u32 = 0xFF3390FF;
        if (page.cascade) |c| {
            const s = page.options.styler;
            if (page.root) |root| highlight = s.vtable.systemColour(s.context, c, root.style, .highlight);
        }
        return .{
            .node = field,
            .at = @intCast(act.shownOffset(value.items(), password, page.forms.caret)),
            .anchor = @intCast(act.shownOffset(value.items(), password, page.forms.anchor)),
            .highlight = highlight,
        };
    }

    /// What is at (`x`, `y`) on the page, in 64ths: the innermost
    /// element whose box holds it, the place in the text nearest it on
    /// its line, and the link it is in; null before the page is laid
    /// out.
    pub fn hit(page: *Page, x: i32, y: i32) ?sdk_html.Hit {
        const found = page.hitFound(x, y) orelse return null;
        return found.hit;
    }

    /// As `hit`, but on a frame's content what is there in its page
    /// (`nested.zig`, since 1.75), and in the frames in that: its
    /// element, place, link and pointer - the frame's element the box
    /// that scrolls, where nothing in its page does and the frame
    /// scrolls. `HitPage`'s.
    pub fn hitDeep(page: *Page, x: i32, y: i32) ?sdk_html.Hit {
        var found = page.hitFound(x, y) orelse {
            page.hit_scroll = null;
            return null;
        };
        // The marker or button found, for the `:hover` and `:active`
        // given its element next (`setStateOwn`, since 1.77).
        page.hit_scroll = if (found.scroll_box) |sb| scroll_boxes.focusOf(sb) else null;
        var out = found.hit;
        var depth: u32 = 0;
        while (found.frame) |fb| : (depth += 1) {
            if (depth > nested.most_depth) break;
            const f = fb.nested orelse break;
            const inner = f.page orelse break;
            if (!inner.laid) break;
            const frame_scroller: ?*const Node = if (fb.scroll != null) elementOf(fb) else out.scroller;
            found = inner.hitFound(found.frame_at[0] +| inner.view[0], found.frame_at[1] +| inner.view[1]) orelse break;
            out = found.hit;
            if (out.scroller == null) out.scroller = frame_scroller;
        }
        return out;
    }

    const Found = struct { hit: sdk_html.Hit, frame: ?*const Box, frame_at: [2]i32, scroll_box: ?*const Box = null };

    /// The scroll marker or button at (`x`, `y`), in 64ths, on top of
    /// what is there; null for none (since 1.77).
    pub fn scrollBoxAt(page: *Page, x: i32, y: i32) ?*const Box {
        const found = page.hitFound(x, y) orelse return null;
        return found.scroll_box;
    }

    /// What of a unit (`paint.Unit`) is at (`x`, `y`) - with `content`,
    /// what it holds alone, not its box itself -, within its links; null
    /// for nothing, `hitFound`'s.
    fn hitUnit(page: *Page, u: paint.Unit, links: []const paint.Link, viewport: [4]i32, x: i32, y: i32, content: bool) ?Hitter {
        const root = page.root orelse return null;
        // A float in the flow of what it is painted in, in its phase
        // (`Hitter.floats`, since 1.56).
        if (floatInFlow(u.box)) return null;
        // One whose content was looked in under its negative layers
        // (`content_of`), nothing found: itself alone now.
        var h = Hitter{ .page = page, .x = x, .y = y, .skip_self = if (content) u.box else null, .self_only = if (!content and u.under_end != 0) u.box else null };
        var shut = false;
        for (links[u.chain[0]..][0..u.chain[1]]) |link| {
            switch (link.kind) {
                .clip => if (h.x < link.area.x or h.y < link.area.y or h.x >= link.area.x +| link.area.width or h.y >= link.area.y +| link.area.height) {
                    shut = true;
                    break;
                },
                .scroll => if (link.box.scroll) |s| {
                    // Saturating, as the layout's sizes are.
                    h.x +|= s.x;
                    h.y +|= s.y;
                    h.scroller = link.box;
                },
                .fixed => {
                    h.x -|= page.view[0];
                    h.y -|= page.view[1];
                },
                .sticky => {
                    const d = position.stickyOffset(link.box, viewport);
                    h.x -= d[0];
                    h.y -= d[1];
                },
                // Not found where its corners cut it off (since
                // 1.73).
                .round => if (!page.inShape(link, h.x, h.y)) {
                    shut = true;
                    break;
                },
                // Taken back through a transform to where what it
                // holds is laid out (since 1.59).
                .transform => {
                    const back = page.unturned(link, h.x, h.y) orelse {
                        shut = true;
                        break;
                    };
                    h.x = back[0];
                    h.y = back[1];
                },
                .shape => if (!page.inShape(link, h.x, h.y)) {
                    shut = true;
                    break;
                },
            }
        }
        if (shut) return null;
        // An inline box painted as a layer of its own - positioned,
        // or making a stacking context -: its parts of its block's
        // lines where they are painted, in the order they are, as
        // Blink finds a self-painting layer's (since 1.78: in its
        // block's lines, where they stood before any move, the last
        // block found on top).
        if (u.lines_of) |lb| {
            // Nowhere near its parts (`paint.Unit.area`): not on it.
            const a = u.area;
            const near = u.box.flags.split_end or (h.x >= u.x +| a[0] and h.y >= u.y +| a[1] and h.x < u.x +| a[2] and h.y < u.y +| a[3]);
            if (near) _ = h.inlineUnit(lb, u.box, u.x, u.y);
        } else _ = h.block(u.box, u.x, u.y);
        // The root's element holds what no box does.
        if (h.node == null and !content and u.box == root) h.node = elementOf(root);
        if (h.node == null) return null;
        // A foreignObject's content under its svg's graphics, or cut off
        // by a clip around it: the svg's (since 1.61).
        if (u.box.foreign != null and page.foreignHidden(u, links[u.chain[0]..][0..u.chain[1]], x, y)) return null;
        return h;
    }

    fn hitFound(page: *Page, x: i32, y: i32) ?Found {
        if (!page.laid) return null;
        if (page.root == null) return null;
        const units = page.units.items();
        const links = page.unit_links.items();
        const viewport = page.viewportRect();
        // The parts painted as one, the last painted - the one on top -
        // first; each within its links, which move the point to where
        // what is in them is laid out.
        var found: ?Hitter = null;
        var i = units.len;
        while (i > 0) {
            i -= 1;
            // Under the content of the stacking contexts whose layers of
            // negative `z-index` end here: that content first, the
            // outermost's first (`paint.Unit.under_end`, since 1.78).
            var c = units[i].content_of;
            while (c != 0) : (c = units[c - 1].inner) {
                if (page.hitUnit(units[c - 1], links, viewport, x, y, true)) |h| {
                    found = h;
                    break;
                }
            }
            if (found != null) break;
            // The parts of an inline box a block is put out of, and such
            // blocks painted as layers between them: the first first, as
            // Blink finds a layer's fragments (since 1.78).
            var g = i;
            if (splitNode(units[i])) |n| {
                while (g > 0 and splitNode(units[g - 1]) == n) g -= 1;
            }
            for (units[g .. i + 1]) |u| {
                if (page.hitUnit(u, links, viewport, x, y, false)) |h| {
                    found = h;
                    break;
                }
            }
            if (found != null) break;
            i = g;
        }
        page.hit_piece = if (found) |f| f.piece else 0;
        const h = found orelse return null;
        const node = h.node.?;
        var out = sdk_html.Hit{ .node = node, .place = .{ .node = h.text, .offset = h.offset }, .part = h.part };
        out.cursor = @intFromEnum(cursorAt(&h, node));
        if (h.scroller) |sb| out.scroller = elementOf(sb);
        // The link it is in, up the flat tree: one in a shadow tree
        // around a slot holds what is put in the slot.
        var at: ?*const Node = node;
        while (at) |n| : (at = flat.parentOf(n)) {
            if ((tree.isHtml(n, .a) or tree.isHtml(n, .area)) and tree.attributeValue(n, "href") != null or inline_svg.isLink(n)) {
                out.link = n;
                break;
            }
        }
        // An image map's area, a link that makes no box: the hand over
        // it where its picture's `cursor` is `auto`, as Blink's
        // `SelectAutoCursor` has it over any link (since 1.75).
        if (out.link) |l| if (tree.isHtml(l, .area) and h.part == sdk_html.HTMLHP_CONTENT) if (h.style) |st| if (st.ui.cursor == .auto) {
            out.cursor = @intFromEnum(css.Cursor.pointer);
        };
        return .{ .hit = out, .frame = h.frame, .frame_at = h.frame_at, .scroll_box = h.scroll_box };
    }

    /// The text of the page from `from` to `to` as it reads - its white
    /// space collapsed as it is laid out, a block a line, a `<br>` a
    /// line feed, generated content left out - into `out`. A place with
    /// no node is the page's start for `from` and its end for `to`; the
    /// two may come in either order.
    pub fn text(page: *Page, from: sdk_html.Place, to: sdk_html.Place, out: *List(u8)) Error!void {
        if (!page.laid) return;
        const root = page.root orelse return;
        var t = Texter{ .memory = page.memory, .out = out, .from = from, .to = to };
        if (from.node == null) t.start = 0;
        try t.block(root);
        // The line feed after the last block.
        while (out.len > 0 and out.items()[out.len - 1] == '\n') out.len -= 1;
        var start = t.start orelse t.start_after orelse return out.clear();
        var end = if (to.node == null) out.len else t.end orelse t.end_after orelse out.len;
        start = @min(start, out.len);
        end = @min(end, out.len);
        if (end < start) mem.swap(usize, &start, &end);
        const keep = end - start;
        mem.copyForwards(u8, out.items()[0..keep], out.items()[start..end]);
        out.len = keep;
    }

    /// Where `node` is on the page as it is laid out: a block's or an
    /// inline block's border box; for an inline box, every part of it on
    /// every line joined, with the blocks that split it in between, and
    /// the ellipsis a line ends with where that is put after something in
    /// it (`markedFor`, since 1.56) - a `<br>`'s that alone; null where it
    /// makes no box. No transform moves it: what scrolling, snapping, a
    /// view timeline and the page's own fields work from. Where it is
    /// drawn is `nodeSeenBox`'s.
    pub fn nodeBox(page: *const Page, node: *const Node) ?Rect {
        return page.nodeBoxAs(node, false);
    }

    /// Where `node` is on the page as `nodeBox` has it, but as a
    /// browser's `getBoundingClientRect` has it: each box through the
    /// transforms of the boxes it is in and its own - a drawn
    /// `<foreignObject>`'s matrix among them -, the box round where they
    /// put it - a box turned 30 degrees the box round its turned corners,
    /// as Chrome 158 has it (since 1.59; `NodeBox`).
    pub fn nodeSeenBox(page: *const Page, node: *const Node) ?Rect {
        return page.nodeBoxAs(node, true);
    }

    fn areaBox(page: *const Page, area: *const Node, turned: bool) ?Rect {
        const img = imagemap.imageOf(area) orelse return null;
        const r = page.nodeBoxAs(img, turned) orelse return null;
        const root = page.root orelse return null;
        const box = boxOfNode(root, img) orelse return null;
        const u: f32 = @floatFromInt(seam.unit);
        const z = box.zoom;
        const cw: f32 = @floatFromInt(box.contentWidth());
        const ch: f32 = @floatFromInt(box.contentHeight());
        const b = imagemap.bounds(area, cw / u / z, ch / u / z) orelse return null;
        const cx = r.x + box.border[box_mod.left] + box.padding[box_mod.left];
        const cy = r.y + box.border[box_mod.top] + box.padding[box_mod.top];
        const x0: i32 = @intFromFloat(@round(std.math.clamp(b[0] * z * u, -1e9, 1e9)));
        const y0: i32 = @intFromFloat(@round(std.math.clamp(b[1] * z * u, -1e9, 1e9)));
        const x1: i32 = @intFromFloat(@round(std.math.clamp(b[2] * z * u, -1e9, 1e9)));
        const y1: i32 = @intFromFloat(@round(std.math.clamp(b[3] * z * u, -1e9, 1e9)));
        return .{ .x = cx + x0, .y = cy + y0, .width = @max(0, x1 - x0), .height = @max(0, y1 - y0) };
    }

    fn nodeBoxAs(page: *const Page, node: *const Node, turned: bool) ?Rect {
        if (!page.laid) return null;
        // In a frame's page: where it is there, put on this page (since
        // 1.75).
        if (@constCast(page).frameOf(node)) |inner| {
            const r = inner.nodeBoxAs(node, turned) orelse return null;
            return nested.onTop(inner, @constCast(page), r);
        }
        // An image map's area: the box round its shape on its picture
        // (since 1.75).
        if (tree.isHtml(node, .area)) return page.areaBox(node, turned);
        const root = page.root orelse return null;
        // The ellipsis a line ends with measured as painting measures it,
        // in the layout's faces, which that opens where it has not yet
        // (`Finder.endMark`).
        var f = Finder{ .node = node, .layout = @constCast(&page.layout), .br = tree.isHtml(node, .br) };
        if (turned) f.placer = page.placer();
        f.visit(root, root.x, root.y);
        return f.found;
    }

    /// Where `node` is on the page as `nodeBox` has it - as it is laid
    /// out -, and what places that where it is drawn (`Placed.turn`): the
    /// transforms of the boxes it is in and its own, as `nodeSeenBox`
    /// takes them; with `svg_only`, only the places of the drawn
    /// `<foreignObject>`s it is in or is - their `<svg>`s' `viewBox`es,
    /// the transforms of the SVG elements between -, which Chrome 158
    /// maps a view timeline's subject through where it leaves CSS
    /// transforms out (since 1.61). Null where it makes no box.
    pub fn nodePlaced(page: *const Page, node: *const Node, svg_only: bool) ?Placed {
        if (!page.laid) return null;
        const root = page.root orelse return null;
        var f = Finder{ .node = node, .layout = @constCast(&page.layout), .br = tree.isHtml(node, .br), .placer = page.placer(), .laid = true, .svg_only = svg_only };
        f.visit(root, root.x, root.y);
        return .{ .box = f.found orelse return null, .turn = f.found_turn };
    }

    /// What places the page's boxes' transforms as its painter does.
    fn placer(page: *const Page) paint.Placer {
        const v = page.viewport orelse [2]u32{ 0, 0 };
        return .{
            .layout = @constCast(&page.layout),
            .paths = page.options.paths,
            .viewport_width = @as(i32, @intCast(@min(v[0], 1 << 20))) * seam.unit,
            .viewport_height = @as(i32, @intCast(@min(v[1], 1 << 20))) * seam.unit,
        };
    }

    /// Whether what a drawn `<foreignObject>`'s unit `u` - within
    /// `links` - holds at the page's (`x`, `y`) is hidden from the
    /// pointer by its svg, as Chrome 158 finds it in SVG's order: under
    /// a graphic the svg draws after it (`Box.svg_items`) - one of a
    /// slice drawn there, by its picture's alpha -, or past the clip of
    /// an element around it the page draws (`SvgGroup.clips`). The point
    /// is taken through the links but the foreignObject's own transform
    /// to where the svg is laid out (since 1.61).
    fn foreignHidden(page: *Page, u: paint.Unit, links: []const paint.Link, x: i32, y: i32) bool {
        const fo = u.box;
        const f = fo.foreign orelse return false;
        const svg = f.svg;
        var px = x;
        var py = y;
        for (links) |link| switch (link.kind) {
            .scroll => if (link.box.scroll) |s| {
                px +|= s.x;
                py +|= s.y;
            },
            .fixed => {
                px -|= page.view[0];
                py -|= page.view[1];
            },
            .sticky => {
                const d = position.stickyOffset(link.box, page.viewportRect());
                px -= d[0];
                py -= d[1];
            },
            .transform => if (link.box != fo) {
                const back = page.unturned(link, px, py) orelse return false;
                px = back[0];
                py = back[1];
            },
            else => {},
        };
        // The svg's content box: where the foreignObject's unit is, less
        // its place in the svg and what its matrix moves it alone by.
        const m = f.matrix;
        const moves = m.a == 1 and m.b == 0 and m.c == 0 and m.d == 1;
        const sx = u.x -| fo.x -| (if (moves) seam.clampUnits(@round(@as(f64, m.e) * seam.unit)) else 0);
        const sy = u.y -| fo.y -| (if (moves) seam.clampUnits(@round(@as(f64, m.f) * seam.unit)) else 0);
        const lx = px -| (sx +| svg.border[box_mod.left] +| svg.padding[box_mod.left]);
        const ly = py -| (sy +| svg.border[box_mod.top] +| svg.padding[box_mod.top]);
        const w = svg.contentWidth();
        const h = svg.contentHeight();
        // The groups open before it - whether each cuts the point off,
        // as far as they are followed -, and the slices after it.
        var open: [64]bool = undefined;
        var depth: usize = 0;
        var after = false;
        for (svg.svg_items) |item| switch (item) {
            .open => |g| if (!after) {
                var cuts = false;
                if (g.clips) if (g.coverage) |cover| {
                    cuts = page.pictures.alphaAt(cover, w, h, lx, ly) == 0;
                };
                if (depth < open.len) open[depth] = cuts;
                depth += 1;
            },
            .close => if (!after and depth > 0) {
                depth -= 1;
            },
            .foreign => |one| if (one == fo) {
                for (open[0..@min(depth, open.len)]) |cuts| if (cuts) return true;
                after = true;
            },
            .slice => |shown| if (after and !svg.flags.hidden) {
                if (page.pictures.alphaAt(shown, w, h, lx, ly) > 0) return true;
            },
        };
        return false;
    }

    /// Where a point - (`x`, `y`) where the group of a `transform` link
    /// is drawn - is in what the group holds, as that is laid out: taken
    /// back through its matrix, the plane it is seen as, or its place in
    /// a 3D rendering context seen flat. Null where nothing of it is
    /// there: turned away, flattened to a line, the point not on its
    /// plane in front of the eye (since 1.59).
    fn unturned(page: *const Page, link: paint.Link, x: i32, y: i32) ?[2]i32 {
        const g = switch (page.fx.effects.items()[link.effect]) {
            .group => |it| it,
            else => return .{ x, y },
        };
        if (g.turned_away) return null;
        const turn: vector.Projective = if (g.space != 0)
            (space_mod.Mat4{ .m = page.fx.spaces.items()[g.space - 1].m }).flat()
        else if (g.seen) |seen|
            seen
        else if (g.matrix) |m|
            vector.Projective.fromMatrix(m)
        else
            return .{ x, y };
        const at = seenBack(turn, toPx(x -| link.area.x), toPx(y -| link.area.y)) orelse return null;
        return .{ link.area.x +| toUnits(at[0]), link.area.y +| toUnits(at[1]) };
    }

    /// Whether a point - (`x`, `y`) where the group of a `shape` link is
    /// drawn - is in the shape the group is cut to, as it is filled
    /// (since 1.59; a polygon alone before 1.73); for a `round` link, in
    /// its rounded box (since 1.73 - as Blink finds nothing a box's
    /// rounded corners cut off).
    fn inShape(page: *const Page, link: paint.Link, x: i32, y: i32) bool {
        const g = switch (page.fx.effects.items()[link.effect]) {
            .group => |it| it,
            else => return true,
        };
        const px = toPx(x -| link.area.x);
        const py = toPx(y -| link.area.y);
        if (link.kind == .round) return if (g.clip) |r| fx_mod.roundHolds(r, px, py) else true;
        const c = g.clip_path orelse return true;
        return fx_mod.clipHolds(c, &page.fx, px, py);
    }
};

/// Where a node's box is laid out, and from there to where it is drawn
/// (`Page.nodePlaced`, since 1.61): `turn` from the page as it is laid
/// out to the page as it is drawn, in pixels - the transforms of the
/// boxes it is in, and its own, as one -; null for none.
pub const Placed = struct {
    box: Rect,
    turn: ?vector.Projective,
};

/// A rectangle on the page, in 64ths.
pub const Rect = struct { x: i32, y: i32, width: i32, height: i32 };

/// As far as a group that moves swept, kept by its box (`Page.swept`).
pub const Swept = struct { box: *const Box, span: fx_mod.Span };

/// Two spans joined; one alone where the other is null.
fn joined(a: ?fx_mod.Span, b: ?fx_mod.Span) ?fx_mod.Span {
    const x = a orelse return b;
    const y = b orelse return a;
    return .{ @min(x[0], y[0]), @min(x[1], y[1]), @max(x[2], y[2]), @max(x[3], y[3]) };
}

/// The groups a page painted again set as they are (`Page.moved`): where
/// each is in the display list, and what it did before.
pub const Moves = struct {
    at: [damage_mod.Owned.most_owned]Was = undefined,
    count: usize = 0,

    pub const Was = struct { index: usize, opacity: f32, matrix: ?vector.Matrix, seen: ?vector.Projective = null, turned_away: bool = false };
};

/// Where an element's box that scrolls was scrolled to, in 64ths: `x`
/// from its scroll origin (`Page.kept`).
pub const Kept = flow.KeptScroll;

/// Where a box that scrolls, or the viewport, is scrolled to and how far
/// it may be (`nodeScroll`), in 64ths: what `NodeScroll` gives.
pub const ScrollState = struct {
    x: i32,
    y: i32,
    most_x: i32,
    most_y: i32,
    view_width: i32,
    view_height: i32,
    width: i32,
    height: i32,
    view_x: i32,
    view_y: i32,
    /// How long its bars' tracks are: as what is seen, shorter beside a
    /// resizer's corner (since 1.44); since 1.49 between its arrow
    /// buttons.
    track_v: i32,
    track_h: i32,
    /// Where its tracks and its thumbs start from its scrollport's top
    /// and left, and how long the thumbs are; 0 for none (since 1.49).
    track_v_at: i32 = 0,
    track_h_at: i32 = 0,
    thumb_v_at: i32 = 0,
    thumb_v: i32 = 0,
    thumb_h_at: i32 = 0,
    thumb_h: i32 = 0,
};

/// A resizer held (`Page.resizing`).
pub const Resizing = struct {
    node: *const Node,
    x: i32,
    y: i32,
    width: i32,
    height: i32,
    left: bool,
};

/// The element a box that scrolls keeps its place by: its own, not a
/// pseudo-element's or an anonymous box's.
/// How many times a page is styled and laid out again for its size
/// containers.
const max_container_rounds = 4;

/// How many times a page is laid out again for the parts with
/// `content-visibility: auto` that come near the view: once for each
/// depth of them in each other.
const max_reveal_rounds = 8;
/// How many times a page is styled again for its scroll buttons' and
/// markers' states as it is laid out (`scroll_boxes.update`).
const max_marker_rounds = 3;

/// No view at all: nothing is near it.
const nowhere = [4]i32{ std.math.maxInt(i32), std.math.maxInt(i32), std.math.minInt(i32), std.math.minInt(i32) };

/// A part shown above the view, and how high it was skipped.
const Grown = struct { node: *const Node, height: i32 };

/// Whether the tree of `top` holds a MathML element: in its shadow
/// trees and its templates' contents too, where a node can be moved in
/// from after the page is made - the DOM makes no MathML element itself
/// (`dom.createElement`); one put in from outside the tree is met as
/// the page is styled again (`Page.addMathmlSheet`). Templates in
/// templates past a few deep count as holding one.
fn holdsMathml(top: *const Node) bool {
    var pending: [16]*const Node = undefined;
    var count: usize = 0;
    var root = top;
    while (true) {
        var at: ?*const Node = root.first;
        while (at) |n| : (at = walk.nextIncludingShadows(n, root)) {
            if (n.kind != tree.ELEMENT) continue;
            if (n.space == tree.NS_MATHML) return true;
            if (n.content) |content| {
                if (count == pending.len) return true;
                pending[count] = content;
                count += 1;
            }
        }
        if (count == 0) return false;
        count -= 1;
        root = pending[count];
    }
}

/// What a layout leaves on a box, and on those in it, forgotten.
fn forgetLaid(box: *Box) void {
    box.lines = null;
    box.laid = null;
    box.sizes = null;
    box.heights = .unknown;
    box.grid = null;
    box.scroll = null;
    box.sticky = null;
    box.first_baseline = null;
    box.last_baseline = null;
    box.cell = .{};
    box.clamp_lines = std.math.maxInt(u32);
    box.clamp_mark = std.math.maxInt(u32);
    box.clamp_ellipsis = null;
    box.multicol = null;
    box.gap_rules = &.{};
    // A MathML box's marks are in the results forgotten too (1.53).
    box.marks = &.{};
    if (box.marker) |m| forgetLaid(m);
    var child = box.first;
    while (child) |c| : (child = c.next) forgetLaid(c);
}

/// The parts with `content-visibility: auto` skipped found near the view,
/// or holding an element wanted shown (`Page.revealNear`); or only looked
/// for (`look`).
const Revealer = struct {
    page: *Page,
    /// The view and how near to it counts, in 64ths: left, top, right,
    /// bottom.
    area: [4]i32,
    /// The focus and the target: what holds them is shown wherever it is.
    wanted: [2]?*const Node,
    /// Only looked for: none shown, and the first found ends it.
    look: bool = false,
    /// The parts shown wholly above the view (`view_top`).
    above: ?*List(Grown) = null,
    view_top: i32 = 0,
    found: bool = false,
    /// A part was left skipped.
    skipped: bool = false,

    fn visit(r: *Revealer, box: *Box, x: i32, y: i32, area: [4]i32) Error!void {
        if (r.look and r.found) return;
        if (box.flags.skipped) {
            if (box.style.containment.content_visibility != .auto) return;
            const n = box.node orelse return;
            const near = x <= area[2] and x +| box.width >= area[0] and y <= area[3] and y +| box.height >= area[1];
            if (!near and !r.holds(n)) {
                r.skipped = true;
                return;
            }
            r.found = true;
            if (r.look) return;
            try r.page.near.put(r.page.memory, n, 1);
            box.flags.skipped = false;
            if (r.above) |list| {
                if (y +| box.height <= r.view_top) try list.append(r.page.memory, .{ .node = n, .height = box.height });
            }
            return;
        }
        // In a box that scrolls: as it scrolls it, and as near to its
        // scrollport as to the view.
        var inner = area;
        var dx: i32 = 0;
        var dy: i32 = 0;
        if (box.flags.clips and box.flags.scrolls) {
            if (box.scroll) |s| {
                const a = paint.clipArea(box, x, y);
                const mx = @divTrunc(a.width, 2);
                const my = @divTrunc(a.height, 2);
                inner = .{ @max(area[0], a.x -| mx), @max(area[1], a.y -| my), @min(area[2], a.x +| a.width +| mx), @min(area[3], a.y +| a.height +| my) };
                dx = s.x;
                dy = s.y;
            }
        }
        // In a multi-column container's columns, as near as it is: all
        // that is in it shown, which its flow does not place.
        if (box.multicol != null) inner = .{ std.math.minInt(i32), std.math.minInt(i32), std.math.maxInt(i32), std.math.maxInt(i32) };
        if (box.lines) |ls| {
            for (ls.lines) |ln| {
                for (ls.fragments[ln.first..][0..ln.count]) |frag| {
                    const b = ls.items[frag.item].box;
                    switch (frag.kind) {
                        .atomic, .out => try r.visit(b, x +| b.x -| dx, y +| b.y -| dy, inner),
                        .box, .text => {},
                    }
                }
            }
            return;
        }
        var child = box.first;
        while (child) |c| : (child = c.next) {
            if (c.kind != .block) continue;
            // A fieldset's rendered legend apart from its content
            // (`paint.apart`): not scrolled with it.
            if (paint.apart(c)) {
                try r.visit(c, x +| c.x, y +| c.y, area);
            } else try r.visit(c, x +| c.x -| dx, y +| c.y -| dy, inner);
        }
    }

    fn holds(r: *const Revealer, n: *const Node) bool {
        for (r.wanted) |w| {
            if (w) |x| {
                if (flat.isInclusiveAncestor(n, x)) return true;
            }
        }
        return false;
    }
};

/// The content boxes of the size containers in `box`, by their elements,
/// in pixels: an element's principal box whose `container-type` is not
/// `normal` and whose size may be contained.
fn measureContainers(memory: Memory, sizes: *walk.ContainerSizes, box: *const Box) Error!void {
    if (box.node) |n| {
        if (box.pseudo == .none and !box.flags.anonymous and box_mod.sizeContainer(box)) {
            var w = box.contentWidth();
            var h = box.contentHeight();
            // Less the bars it always has - not those it has for what it
            // holds, which its size would hang on (csswg-drafts#10043).
            if (box.scroll) |s| {
                const st = box.style;
                if (st.box.overflow_y == .scroll or st.layout.scrollbar_gutter.stable) w -= s.bar_v;
                if (st.box.overflow_x == .scroll) h -= s.bar_h;
            }
            const unit: f32 = @floatFromInt(seam.unit);
            try sizes.put(memory, n, .{ @as(f32, @floatFromInt(@max(0, w))) / unit, @as(f32, @floatFromInt(@max(0, h))) / unit });
        }
    }
    var child = box.first;
    while (child) |c| : (child = c.next) try measureContainers(memory, sizes, c);
}

/// Whether two sets of containers' sizes are the same.
fn sameSizes(a: *const walk.ContainerSizes, b: *const walk.ContainerSizes) bool {
    if (a.count != b.count) return false;
    for (a.room) |e| {
        if (e.key == 0) continue;
        const other = b.get(@ptrFromInt(e.key)) orelse return false;
        if (other[0] != e.value[0] or other[1] != e.value[1]) return false;
    }
    return true;
}

/// 64ths of a pixel as the whole pixels they reach into, upward.
fn ceilPixels(v: i32) i32 {
    return @divFloor(v +| (seam.unit - 1), seam.unit);
}

fn keyOf(box: *const Box) ?*const Node {
    if (box.flags.anonymous or box.pseudo != .none) return null;
    const n = box.node orelse return null;
    return if (n.kind == tree.ELEMENT) n else null;
}

/// The box of `node` that scrolls, in the boxes from `box` down.
/// The first box of `node` in `box` and what it holds, in the order of
/// the tree, without recursion; null for none.
fn boxOfNode(root: *Box, node: *const Node) ?*Box {
    var at: ?*Box = root;
    while (at) |b| {
        if (b.node == node and !b.flags.anonymous) return b;
        if (b.first) |f| {
            at = f;
            continue;
        }
        var up: ?*Box = b;
        at = null;
        while (up) |u| : (up = u.parent) {
            if (u == root) break;
            if (u.next) |n| {
                at = n;
                break;
            }
        }
    }
    return null;
}

pub fn scrollerOf(box: *Box, node: *const Node) ?*Box {
    // A frame's box scrolls its page (`nested.zig`, since 1.75).
    if (box.scroll != null and (box.flags.scrolls or box.nested != null) and keyOf(box) == node) return box;
    var child = box.first;
    while (child) |c| : (child = c.next) {
        if (scrollerOf(c, node)) |b| return b;
    }
    return null;
}

/// A run of the display list's text, or a part of it, marked: from `x0`
/// to `x1` after its start, in 64ths, drawn in `ink` on `ground` - for a
/// run set down a column (`paint.Item.column`, since 1.29), below its
/// top.
pub const Mark = struct {
    index: u32,
    x0: i32,
    x1: i32,
    ink: u32,
    ground: u32,
};

/// Whether place `a` comes before place `b` on the page - in the order of
/// the flat tree -; false where either has no node, which is the page's
/// start or end as it is given.
fn placeBefore(a: sdk_html.Place, b: sdk_html.Place) bool {
    const an = a.node orelse return false;
    const bn = b.node orelse return false;
    if (an == bn) return a.offset < b.offset;
    return flat.precedes(an, bn);
}

const Finder = struct {
    node: *const Node,
    found: ?Rect = null,
    /// A box of the node's own was found: nothing more is looked for.
    done: bool = false,
    /// The box found, where it is positioned absolutely: in a
    /// multi-column container, broken by its columns' height alone where
    /// its containing block is in their flow (`spreadShown`, since 1.56;
    /// `columns.brokenBy`, since 1.62).
    abs: ?*const Box = null,
    /// The box found, of no height: where it is shown where a column
    /// ends (`columns.emptyShown`) - at the top of the column after it
    /// where a break before it is forced, not at the end of the one
    /// before (`shownStart`; since 1.70).
    empty: box_mod.EmptyAt = .end,
    /// What the ellipsis a line ends with is measured in, for it to be
    /// one of the node's rectangles (`endMark`); null for none. And
    /// whether the node is a `<br>`, which has no box but that.
    layout: ?*flow.Layout = null,
    br: bool = false,
    /// What places the boxes' transforms, as the page is painted; none,
    /// and a box is found where it is laid out (`Page.nodeBox`).
    placer: ?paint.Placer = null,
    /// The transforms of the boxes the walk is in, as one: from where
    /// what is in them is laid out to where it is drawn, in pixels; none
    /// for none (since 1.59).
    turn: ?vector.Projective = null,
    /// The node's rectangles kept as they are laid out, `turn` taken
    /// where the first of them is found (`found_turn`, `Page.nodePlaced`);
    /// with `svg_only`, only drawn `<foreignObject>`s' places in `turn`
    /// (since 1.61).
    laid: bool = false,
    svg_only: bool = false,
    found_turn: ?vector.Projective = null,
    turn_found: bool = false,
    /// The multi-column containers the walk is in, the innermost first,
    /// and what was found in one in the flow of another shown through
    /// each, part by part (`showParts`), joined, till the outermost
    /// takes it (since 1.63).
    up: ?*const Up = null,
    final: ?Rect = null,
    /// The box the first of the node's rectangles is of, or in the lines
    /// of: how far down what is positioned relatively in the flow of the
    /// multi-column container round it moves it (`box.relDown`), from
    /// where that flow put it - in the piece it is shown in (since 1.71's
    /// review). Then that container, for one round it.
    holder: ?*const Box = null,

    const Up = struct { m: *const box_mod.Multicol, x: i32, y: i32, up: ?*const Up };

    /// What was found in the multi-column container `m` - its border
    /// box at (`x`, `y`) - in the flow of those of `up`: each part of it
    /// in a piece of `m` shown through their pieces in turn, so a gap of
    /// `m`'s at the end of a column of one it is in is none of it, as
    /// Chrome 159 joins its fragments (since 1.63).
    /// `r` where the flow puts it, shown `rd` further down (`holder`).
    fn showParts(f: *Finder, m: *const box_mod.Multicol, r: Rect, x: i32, y: i32, up: ?*const Up, rd: i32) void {
        // Of the innermost container's flow alone.
        const empty = f.empty;
        f.empty = .end;
        const d = shownStart(m, r, x, y, empty);
        const start = Rect{ .x = r.x +| d[0], .y = r.y +| d[1] +| rd, .width = r.width, .height = r.height };
        if (m.across or r.height <= 0) return f.showUp(up, start);
        const a = r.y -| y;
        const b = a +| r.height;
        var any = false;
        for (m.pieces, 0..) |p, i| {
            if (!m.bandHolds(i, a, b) or box_mod.passesOver(p, a, b)) continue;
            var lo = if (i == 0) a else @max(a, p.top);
            var hi = if (i + 1 == m.pieces.len) b else @min(b, p.bottom);
            for (m.gaps) |g| {
                if (g.box.node != f.node or g.bottom <= lo or g.top >= hi) continue;
                if (g.top <= lo) lo = @max(lo, g.bottom) else hi = @min(hi, g.top);
            }
            if (hi <= lo) continue;
            any = true;
            f.showUp(up, .{ .x = r.x +| p.dx, .y = y +| lo +| p.dy +| rd, .width = r.width, .height = hi -| lo });
        }
        if (!any) f.showUp(up, start);
    }

    fn showUp(f: *Finder, up: ?*const Up, r: Rect) void {
        const u = up orelse {
            f.final = if (f.final) |o| (if (o.width <= 0) r else if (r.width <= 0) o else join(o, r)) else r;
            return;
        };
        f.showParts(u.m, r, u.x, u.y, u.up, 0);
    }

    fn add(f: *Finder, r: Rect) void {
        f.takeTurn();
        const shown = f.seen(r);
        f.found = if (f.found) |g| join(g, shown) else shown;
    }

    /// The transforms the first of the node's rectangles is in, kept
    /// (`found_turn`).
    fn takeTurn(f: *Finder) void {
        if (f.turn_found) return;
        f.found_turn = f.turn;
        f.turn_found = true;
    }

    /// Where a rectangle laid out in the boxes the walk is in is drawn
    /// (`turn`): the box round its corners as they are drawn - those in
    /// front of the eye. Not in the frames of the walk's calls in calls,
    /// one for each box a box is in.
    noinline fn seen(f: *const Finder, r: Rect) Rect {
        if (f.laid) return r;
        const t = f.turn orelse return r;
        var lo = [2]f32{ std.math.inf(f32), std.math.inf(f32) };
        var hi = [2]f32{ -std.math.inf(f32), -std.math.inf(f32) };
        const xs = [2]f32{ toPx(r.x), toPx(r.x +| r.width) };
        const ys = [2]f32{ toPx(r.y), toPx(r.y +| r.height) };
        for (xs) |px| for (ys) |py| {
            const at = t.apply(.{ .x = px, .y = py }) orelse continue;
            lo = .{ @min(lo[0], at.x), @min(lo[1], at.y) };
            hi = .{ @max(hi[0], at.x), @max(hi[1], at.y) };
        };
        if (lo[0] > hi[0]) return r;
        const x0 = toUnits(lo[0]);
        const y0 = toUnits(lo[1]);
        return .{ .x = x0, .y = y0, .width = toUnits(hi[0]) -| x0, .height = toUnits(hi[1]) -| y0 };
    }

    /// A box's transform, its border box at (`x`, `y`), as the page is
    /// painted with it - about that corner -: its own (`paint.Placer.
    /// placedOf`), a drawn `<foreignObject>`'s place in its `<svg>`, or
    /// in a 3D rendering context its plane seen flat; null for none.
    /// Only a stacking context has one, and not an inline box.
    fn turnOf(f: *const Finder, box: *const Box, x: i32, y: i32) ?vector.Projective {
        const placer = f.placer orelse return null;
        if (box.kind == .@"inline" or !box.flags.stacking) return null;
        if (f.svg_only and box.foreign == null) return null;
        const t: vector.Projective = if (box.foreign == null and paint.depthRole(box) != .none)
            (placer.depthOf(box, true) orelse return null).flat()
        else turn: {
            const placed = placer.placedOf(box);
            if (placed.seen) |seen_as| break :turn seen_as;
            break :turn vector.Projective.fromMatrix(placed.matrix orelse return null);
        };
        const bx = toPx(x);
        const by = toPx(y);
        return vector.Projective.fromMatrix(vector.Matrix.translate(bx, by)).then(t).then(vector.Projective.fromMatrix(vector.Matrix.translate(-bx, -by)));
    }

    /// The ellipsis line `index` of `block` ends with, the block's
    /// content box at (`cx`, `cy`): one of the node's rectangles where
    /// it is put after something of the node's (`markedFor`), as Blink
    /// measures it (since 1.56).
    fn endMark(f: *Finder, block: *const Box, index: usize, cx: i32, cy: i32) void {
        const layout = f.layout orelse return;
        const m = (paint.endMark(layout, block, index) catch return) orelse return;
        if (!markedFor(m.after orelse return, f.node)) return;
        f.add(.{ .x = cx +| m.x, .y = cy +| m.y, .width = m.width, .height = m.height });
    }

    /// `turn` through `box`'s transform (`turnOf`), where it has one:
    /// apart from `visit`, which is called once for each box a box is
    /// in, for its frame to stay small.
    noinline fn enterTurn(f: *Finder, box: *const Box, x: i32, y: i32) void {
        if (f.placer == null) return;
        if (f.turnOf(box, x, y)) |t| f.turn = if (f.turn) |w| w.then(t) else t;
    }

    fn visit(f: *Finder, box: *const Box, x: i32, y: i32) void {
        if (f.done) return;
        // Through its transform, it and what is in it.
        const was = f.turn;
        defer f.turn = was;
        f.enterTurn(box, x, y);
        if (box.pseudo == .none and !box.flags.anonymous and box.node == f.node and (box.kind == .block or box.kind == .inline_block)) {
            f.takeTurn();
            f.found = f.seen(.{ .x = x, .y = y, .width = box.width, .height = box.height });
            f.done = true;
            f.holder = box;
            f.abs = if (box.out.absolutely()) box else null;
            f.empty = if (box.height <= 0) columns_mod.emptyShown(box) else .end;
            return;
        }
        if (box.kind == .block and splits(box, f.node)) f.add(.{ .x = x, .y = y, .width = box.width, .height = box.height });
        // A fieldset's rendered legend apart from its content: where it
        // is laid out, in its border, in no piece of its columns
        // (`paint.apart`, since 1.54).
        if (flow.legendOf(box)) |lg| {
            if (paint.apart(lg)) {
                f.visit(lg, x +| lg.x, y +| lg.y);
                if (f.done) return;
            }
        }
        if (box.multicol) |m| {
            // In a multi-column container: found in its flow, shown
            // where its pieces are - broken across them, its pieces
            // there joined, as Chrome 158's `getBoundingClientRect`
            // joins its fragments (since 1.56).
            const before = f.found;
            f.found = null;
            const outer = f.up;
            const up = Up{ .m = m, .x = x, .y = y, .up = outer };
            f.up = &up;
            f.inside(box, x, y);
            f.up = outer;
            var got: ?Rect = null;
            if (f.found) |found| {
                // Positioned relatively in its flow: where the flow put it,
                // shown as far down from there (`holder`).
                const rd = if (f.holder) |h| box_mod.relDown(m, box, h) else 0;
                f.holder = box;
                const r = Rect{ .x = found.x, .y = found.y -| rd, .width = found.width, .height = found.height };
                const spread = if (f.abs) |a| (if (columns_mod.brokenBy(box, a)) spreadShown(m, r, y) else null) else null;
                // Positioned against the container or a block around it:
                // where it is placed, in no column (`columns.cbInFlow`) -
                // in those of a container around it, where it is in that
                // one's flow.
                const placed = if (f.abs) |a| !columns_mod.cbInFlow(box, a) else false;
                if (!placed) f.abs = null;
                // In the flow of another: part by part through its pieces
                // too (`showParts`).
                if (!placed and spread == null and outer != null) {
                    f.showParts(m, r, x, y, outer, rd);
                } else if (placed) {
                    got = found;
                } else {
                    const g = spread orelse shownPieces(m, r, x, y, f.node, f.empty);
                    got = .{ .x = g.x, .y = g.y +| rd, .width = g.width, .height = g.height };
                }
                f.empty = .end;
            }
            if (outer == null) {
                if (f.final) |fin| got = if (got) |g| join(g, fin) else fin;
                f.final = null;
            }
            f.found = if (got) |g| (if (before) |b| join(b, g) else g) else before;
            return;
        }
        f.inside(box, x, y);
    }

    /// What is in a box, its border box at (`x`, `y`): its lines, or its
    /// blocks.
    fn inside(f: *Finder, box: *const Box, x: i32, y: i32) void {
        if (box.lines) |ls| {
            const cx = x +| box.border[box_mod.left] +| box.padding[box_mod.left];
            const cy = y +| box.border[box_mod.top] +| box.padding[box_mod.top];
            // Not the lines a `line-clamp` hides, which are neither drawn
            // nor found (since 1.56).
            const shown = ls.lines[0..@min(ls.lines.len, @as(usize, box.clamp_lines))];
            for (shown, 0..) |ln, index| {
                // A part of the node's on the line: the ellipsis it ends
                // with may be one too.
                var on = f.br;
                for (ls.fragments[ln.first..][0..ln.count]) |frag| {
                    const item = ls.items[frag.item];
                    const b = item.box;
                    switch (frag.kind) {
                        .atomic => f.visit(b, x +| b.x, y +| b.y),
                        .box => if (b.node == f.node and b.pseudo == .none) {
                            if (f.found == null) f.holder = box;
                            f.add(.{ .x = cx + frag.x, .y = cy + ln.top + frag.y, .width = frag.width, .height = frag.height });
                            on = true;
                        },
                        .text => {},
                        // Placed elsewhere: in the block it is kept in.
                        .out => f.visit(b, x +| b.x, y +| b.y),
                    }
                    if (f.done) return;
                }
                if (on) f.endMark(box, index, cx, cy);
            }
            return;
        }
        var child = box.first;
        while (child) |c| : (child = c.next) {
            if (paint.apart(c)) continue;
            if (c.kind == .block) f.visit(c, x +| c.x, y +| c.y);
            if (f.done) return;
        }
    }
};

/// Whether the ellipsis a line ends with, put after `after`
/// (`paint.EndMark`), is one of `node`'s rectangles, as Blink has it the
/// rectangles of the box it is put after: those of a `<br>`, and of the
/// inline boxes it is in that have no box fragment of their own
/// (`paint.culled`) - one that has is measured by that alone, and so is
/// every box it is in (since 1.56).
fn markedFor(after: *const Box, node: *const Node) bool {
    if (after.kind == .line_break and after.node == node) return true;
    var up = after.parent;
    while (up) |u| : (up = u.parent) {
        if (!paint.culled(u)) return false;
        if (u.node == node and u.pseudo == .none and !u.flags.anonymous) return true;
    }
    return false;
}

/// The element a box is of: an anonymous one's parent's.
/// A float painted as a part of its own (`paint.Unit`) that is found in
/// the flow of what it is in, in the phase its floats are found in
/// (`Hitter.floats`): not a layer, nor in an inline box that is - whose
/// part of its block's lines is painted, and found, apart.
fn floatInFlow(box: *const Box) bool {
    if (!box.out.floats() or paint.isLayer(box)) return false;
    var up = box.parent;
    while (up) |u| : (up = u.parent) {
        if (u.kind != .@"inline") return true;
        if (paint.isLayer(u)) return false;
    }
    return true;
}

/// The inline box painted as a layer of its own - positioned, or making
/// a stacking context - that a box on a block's lines is in, the
/// innermost; with `self_too`, the box itself if it is one. Null for
/// none: the box is the block's, found in its lines (`Hitter.lines`);
/// else found with that box (`Hitter.inlineUnit`), whose part of the
/// lines is painted apart (`paint.Unit`'s `lines_of`), as Blink skips a
/// fragment with a self-painting layer in its line's (since 1.78).
fn layerOwner(b: *const Box, self_too: bool) ?*const Box {
    var at: ?*const Box = if (self_too) b else b.parent;
    while (at) |a| : (at = a.parent) {
        if (a.kind != .@"inline") return null;
        if (paint.isLayer(a)) return a;
    }
    return null;
}

/// Whether `block` is put out of `part` (`Box.split_from`), or of an
/// inline box in it.
fn splitOf(block: *const Box, part: *const Box) bool {
    var at = block.split_from;
    while (at) |c| : (at = c.parent) {
        if (c == part) return true;
        if (c.kind != .@"inline") return false;
    }
    return false;
}

/// The element of an inline box broken by a block put out of it
/// (`Box.split_from`) that a unit (`paint.Unit`) is a part of - one of
/// its parts painted as a layer, or such a block painted between them
/// (`paint.seenThrough`) -; null for none.
fn splitNode(u: paint.Unit) ?*const Node {
    if (u.lines_of != null) return if (u.box.flags.split_start or u.box.flags.split_end) u.box.node else null;
    const from = u.box.split_from orelse return null;
    if (u.box.kind == .@"inline" or !paint.seenThrough(u.box)) return null;
    return from.node;
}

/// An inline box painted as a layer (`layerOwner`) and its part of the
/// line the point is on, for `Hitter.lines` to find what of it alone is
/// there.
const LayerPart = struct { owner: *const Box, line: box_mod.Line };

fn elementOf(box: *const Box) ?*const Node {
    var at: ?*const Box = box;
    while (at) |b| : (at = b.parent) {
        // A `::backdrop` is its element's, which it is not in; so is a
        // select's list.
        if (b.pseudo == .backdrop or b.pseudo == .picker) return b.node;
        // A scroll marker is its target's, a button and a group their
        // scroller's, as Chrome 159 hits them (since 1.77).
        if (b.pseudo.scrollPressed() or b.pseudo == .scroll_marker_group) return b.node;
        if (!b.flags.anonymous and b.pseudo == .none) {
            if (b.node) |n| {
                if (n.kind == tree.ELEMENT) return n;
            }
        }
    }
    return null;
}

/// The pointer a point asks for (`Hit.cursor`): its `cursor`, `auto`
/// worked out as the browsers do - `text` over text that may be marked
/// and in a field that is typed into, `default` elsewhere and over a
/// scroll bar.
fn cursorAt(h: *const Hitter, node: *const Node) css.Cursor {
    if (h.part == sdk_html.HTMLHP_RESIZER) return resizeCursor(h.scroller.?);
    if (h.part != sdk_html.HTMLHP_CONTENT) return .default;
    const style = h.style orelse return .default;
    const c = style.ui.cursor;
    if (c != .auto) return c;
    if (h.on_text and style.ui.user_select != .none) return .text;
    if (tree.isHtml(node, .textarea)) return .text;
    if (tree.isHtml(node, .input)) {
        const t = states.inputType(node);
        inline for (.{ "text", "search", "url", "tel", "email", "password", "number" }) |one| {
            if (std.mem.eql(u8, t, one)) return .text;
        }
    }
    return .default;
}

/// The pointer over a box's resizer, whatever its `cursor`, as Blink's
/// (its `SelectCursor`, since 1.44): up and down for one that resizes
/// so, across for across, else to its corner - bottom right, bottom
/// left right to left.
fn resizeCursor(box: *const Box) css.Cursor {
    return switch (paint.usedResize(box) orelse .both) {
        .vertical => .ns_resize,
        .horizontal => .ew_resize,
        .both => if (box.scroll != null and box.scroll.?.bar_left) .sw_resize else .se_resize,
    };
}

/// What is found at a point in a part painted as one (`Page.hit`).
const Hitter = struct {
    page: *Page,
    /// The point, where what is being looked through is laid out.
    x: i32,
    y: i32,
    node: ?*const Node = null,
    text: ?*const Node = null,
    offset: u32 = 0,
    /// The style of what the point is on - the box of `node`, the text
    /// it is in -, and whether it is on text.
    style: ?*const css.Style = null,
    on_text: bool = false,
    /// The innermost box that scrolls the point is in, and what of it
    /// the point is on (`HTMLHP_*`).
    scroller: ?*const Box = null,
    part: u32 = sdk_html.HTMLHP_CONTENT,
    /// On a track of a bar drawn by its parts' styles, which of its
    /// pieces (`custom_bars.Piece`, since 1.79).
    piece: u8 = 0,
    /// The innermost multi-column container the point is looked for in
    /// the flow of, and how far down its border box is (since 1.56).
    cols: ?struct { m: *const box_mod.Multicol, y: i32 } = null,
    /// The box of a frame (`nested.zig`) the point is on, in the
    /// content its page is drawn in, and where in that content (since
    /// 1.75): `Page.hitDeep` looks on in its page.
    frame: ?*const Box = null,
    frame_at: [2]i32 = .{ 0, 0 },
    /// The innermost scroll marker or button the point is on (since
    /// 1.77): a press there scrolls (`scroll_boxes.press`).
    scroll_box: ?*const Box = null,
    /// A stacking context whose content alone is looked in, not it
    /// itself: found under its layers of negative `z-index`
    /// (`paint.Unit.under_end`, since 1.78).
    skip_self: ?*const Box = null,
    /// Such a stacking context whose content was looked in and nothing
    /// found: it alone looked at - its blocks and floats not again, its
    /// line boxes with what is on them -, as found after its negative
    /// layers (since 1.78).
    self_only: ?*const Box = null,

    fn inside(h: *const Hitter, x: i32, y: i32, w: i32, height: i32) bool {
        return h.x >= x and h.x < x +| w and h.y >= y and h.y < y +| height;
    }

    /// Whether the point is where a box broken across the columns of the
    /// multi-column container it is in is none of itself (`box.Gap`,
    /// since 1.56): not on it, as Chrome 158 finds its fragments.
    fn inGap(h: *const Hitter, box: *const Box) bool {
        const c = h.cols orelse return false;
        for (c.m.gaps) |g| {
            if (g.box == box and h.y -| c.y >= g.top and h.y -| c.y < g.bottom) return true;
        }
        return false;
    }

    /// The point on a text: the element it is in, as Blink's hit has it
    /// - its parent in the flat tree, a slot it is put in or one of
    /// `display: contents` among them -, since 1.52.
    fn textParent(h: *Hitter, run: *const Box) void {
        const text_node = run.node orelse return;
        if (text_node.kind != tree.TEXT) return;
        const p = flat.parentOf(text_node) orelse return;
        if (p.kind == tree.ELEMENT) h.node = p;
    }

    /// What a hit has found so far: all of the `Hitter` but the point.
    const State = struct {
        node: ?*const Node,
        text: ?*const Node,
        offset: u32,
        style: ?*const css.Style,
        on_text: bool,
        scroller: ?*const Box,
        part: u32,
        frame: ?*const Box,
        frame_at: [2]i32,
        scroll_box: ?*const Box,
    };

    fn state(h: *const Hitter) State {
        return .{ .node = h.node, .text = h.text, .offset = h.offset, .style = h.style, .on_text = h.on_text, .scroller = h.scroller, .part = h.part, .frame = h.frame, .frame_at = h.frame_at, .scroll_box = h.scroll_box };
    }

    /// The point found in `box`: kept where it is a scroll marker or
    /// button, the innermost.
    fn inScrollBox(h: *Hitter, box: *const Box) void {
        if (h.scroll_box == null and box.pseudo.scrollPressed()) h.scroll_box = box;
    }

    fn restore(h: *Hitter, s: State) void {
        h.node = s.node;
        h.text = s.text;
        h.offset = s.offset;
        h.style = s.style;
        h.on_text = s.on_text;
        h.scroller = s.scroller;
        h.part = s.part;
        h.frame = s.frame;
        h.frame_at = s.frame_at;
        h.scroll_box = s.scroll_box;
    }

    /// The point on `box` itself, its border box at (`x`, `y`): on an
    /// inline `<svg>`, on the graphic it draws there, as Chrome 159
    /// finds it - the element, and its style for its `cursor` (since
    /// 1.62).
    fn markSelf(h: *Hitter, box: *const Box, x: i32, y: i32) void {
        h.mark(box);
        // In a frame's content, where its page is drawn (since 1.75).
        if (box.nested) |f| if (f.page != null) {
            const size = f.size orelse return;
            const lx = h.x -| (x +| box.border[box_mod.left] +| box.padding[box_mod.left]);
            const ly = h.y -| (y +| box.border[box_mod.top] +| box.padding[box_mod.top]);
            if (lx >= 0 and ly >= 0 and lx < @as(i32, @intCast(@min(size[0], 1 << 20))) * seam.unit and ly < @as(i32, @intCast(@min(size[1], 1 << 20))) * seam.unit) {
                h.frame = box;
                h.frame_at = .{ lx, ly };
            }
        };
        // On a picture's image map: the area there (since 1.75).
        if (box.node) |n| if (box.picture != null and tree.isHtml(n, .img) and tree.attribute(n, "usemap") != null) {
            const lx = h.x -| (x +| box.border[box_mod.left] +| box.padding[box_mod.left]);
            const ly = h.y -| (y +| box.border[box_mod.top] +| box.padding[box_mod.top]);
            const u: f32 = @floatFromInt(seam.unit);
            const z = box.zoom;
            if (imagemap.areaAt(n, @as(f32, @floatFromInt(lx)) / u / z, @as(f32, @floatFromInt(ly)) / u / z, @as(f32, @floatFromInt(box.contentWidth())) / u / z, @as(f32, @floatFromInt(box.contentHeight())) / u / z)) |area| {
                h.node = area;
                return;
            }
        };
        if (box.svg_hit == null) return;
        const t = h.svgTarget(box, x, y) orelse return;
        h.node = t.node;
        h.style = t.style;
    }

    /// The graphic of an inline `<svg>`'s box at the point, its border
    /// box at (`x`, `y`) (`inline_svg.hitAt`); null for none. Apart from
    /// `nodeAt`, which is called again for each box deeper.
    noinline fn svgTarget(h: *Hitter, box: *const Box, x: i32, y: i32) ?pictures_mod.SvgHit.Target {
        const hit = box.svg_hit orelse return null;
        const lx = h.x -| (x +| box.border[box_mod.left] +| box.padding[box_mod.left]);
        const ly = h.y -| (y +| box.border[box_mod.top] +| box.padding[box_mod.top]);
        return inline_svg.hitAt(h.page.memory, &h.page.pictures, hit, box.contentWidth(), box.contentHeight(), lx, ly);
    }

    /// The point on `box` itself.
    fn mark(h: *Hitter, box: *const Box) void {
        h.node = elementOf(box);
        h.style = box.style;
        h.on_text = false;
        h.frame = null;
    }

    /// What of a stacking context's content a point is looked for in, in
    /// the order Chrome 158 looks (Blink's `HitTestPhase`, since 1.56):
    /// the lines - and what is painted whole on them or in their place
    /// (`paint.paintedWhole`) - and the scroll bars, the floats, the
    /// blocks with their backgrounds.
    const Phase = enum { foreground, float, background };

    /// A box painted as a part of its own and what is in it - a part of
    /// the page painted as one (`paint.Unit`), a float, a box painted
    /// whole where it stands -, its border box at (`x`, `y`): what is at
    /// the point, looked for as Chrome 158 looks (Blink's
    /// `HitTestAllPhases`, since 1.56) - in its foreground, then its
    /// floats, then its blocks, each phase's the last painted first -,
    /// then the box itself. A later block's background is found before
    /// an earlier one's lines then only where those lines are not, a
    /// float under a later block's line box, though painted over its
    /// background. Whether anything is found, in `node`.
    fn block(h: *Hitter, box: *const Box, x: i32, y: i32) bool {
        // Clamped away (`line-clamp`): not shown.
        if (box.flags.clamped) return false;
        if (h.nodeAt(box, x, y, .foreground)) return true;
        if (h.nodeAt(box, x, y, .float)) return true;
        return h.nodeAt(box, x, y, .background);
    }

    /// What of `box` - its border box at (`x`, `y`) - is at the point in
    /// `phase` (Blink's `NodeAtPoint`): in the foreground its scroll bars
    /// first; what is in it (`children`), within its clip, scrolled, and
    /// moved to where its columns' flow has it; a fieldset's rendered
    /// legend apart from its content; then the box itself, in the phase
    /// it is found in - a block with the backgrounds, a picture in the
    /// foreground, as Blink finds a `LayoutBlock` and a `LayoutReplaced` -,
    /// with the place in its text nearest the point (`lines`). Called
    /// again for each box deeper: what it calls that keeps much on the
    /// stack is kept out of its frame (`onBars`, `lineItems`, `noinline`).
    fn nodeAt(h: *Hitter, box: *const Box, x: i32, y: i32, phase: Phase) bool {
        const in = h.inside(x, y, box.width, box.height) and !h.inGap(box);
        const shown = !box.flags.hidden and box.style.layout.pointer_events != .none;
        // Its scroll bars and its resizer; its scroll corner but for a
        // resizer found as the box is, with its background.
        if (phase == .foreground and in and shown) {
            if (box.scroll) |s| {
                if (h.onBars(box, s, x, y, false)) {
                    h.mark(box);
                    return true;
                }
            }
        }
        const own: Phase = if (box.flags.replaced and box.field == .none) .foreground else .background;
        // An inline `<svg>` is found where it draws a graphic whatever its
        // own `visibility` and `pointer-events` say (since 1.62).
        // Not where its rounded corners or its border shape cut it off
        // (since 1.73).
        const self = in and phase == own and box != h.skip_self and elementOf(box) != null and (shown or (box.svg_hit != null and h.svgTarget(box, x, y) != null)) and
            paint.inBorder(&h.page.layout, h.page.memory, box, h.x -| x, h.y -| y, false);
        const kept = [2]i32{ h.x, h.y };
        const kept_scroller = h.scroller;
        const kept_part = h.part;
        defer {
            h.x = kept[0];
            h.y = kept[1];
        }
        // Its contents skipped (`content-visibility`): none found.
        var within = !box.flags.skipped;
        if (within and box.flags.clips) {
            const a = paint.clipArea(box, x, y);
            within = !(h.x < a.x or h.y < a.y or h.x >= a.x +| a.width or h.y >= a.y +| a.height) and
                paint.inBorder(&h.page.layout, h.page.memory, box, h.x -| x, h.y -| y, true);
            if (within and box.flags.scrolls) {
                if (box.scroll) |s| {
                    h.x +|= s.x;
                    h.y +|= s.y;
                    h.scroller = box;
                    h.part = sdk_html.HTMLHP_CONTENT;
                }
            }
        }
        if (within) {
            // In a multi-column container: where in its flow the piece
            // the point is in, or the nearest, is laid out.
            const was_cols = h.cols;
            if (box.multicol) |m| {
                const d = box_mod.shiftAt(m, h.x -| x, h.y -| y);
                h.x -|= d[0];
                h.y -|= d[1];
                h.cols = .{ .m = m, .y = y };
            }
            const again = box == h.self_only and (phase == .float or box.lines == null);
            const found = !again and h.children(box, x, y, phase);
            h.cols = was_cols;
            if (found) {
                h.inScrollBox(box);
                return true;
            }
            if (self) {
                h.markSelf(box, x, y);
                if (box.lines) |ls| h.lines(box, ls, x, y, null);
                h.inScrollBox(box);
                return true;
            }
        }
        h.x = kept[0];
        h.y = kept[1];
        h.scroller = kept_scroller;
        h.part = kept_part;
        // A fieldset's rendered legend apart from its content: where it
        // is laid out, not cut off, scrolled nor moved with a piece of
        // its columns (`paint.apart`, since 1.54), painted before it.
        if (phase == .foreground and !box.flags.skipped) {
            if (flow.legendOf(box)) |lg| {
                if (paint.apart(lg) and h.block(lg, x +| lg.x, y +| lg.y)) return true;
            }
        }
        if (!self) return false;
        h.markSelf(box, x, y);
        if (box.scroll) |s| _ = h.onBars(box, s, x, y, true);
        h.inScrollBox(box);
        return true;
    }

    /// What in `box`'s flow is at the point in `phase`, its border box at
    /// (`x`, `y`): its lines' foreground (`lineItems`), its floats
    /// (`floats`), or its blocks, the last painted first - in the order a
    /// flex or grid container paints its items in -, those painted whole
    /// in the foreground alone and in all their phases at once.
    fn children(h: *Hitter, box: *const Box, x: i32, y: i32, phase: Phase) bool {
        if (phase == .float) return h.floats(box, x, y);
        if (box.lines) |ls| return phase == .foreground and h.lineItems(box, ls, x, y);
        const items = box_mod.holdsItems(box);
        const was = h.state();
        var found: ?State = null;
        var last: i32 = 0;
        var child = box.first;
        while (child) |c| : (child = c.next) {
            if (c.kind != .block or paint.apart(c) or paint.isLayer(c) or c.out.floats() or c.flags.clamped) continue;
            const cx = x +| c.x;
            const cy = y +| c.y;
            const hit = if (paint.paintedWhole(c)) phase == .foreground and h.block(c, cx, cy) else h.nodeAt(c, cx, cy, phase);
            if (!hit) continue;
            const order = if (items) paint.orderOf(c) else 0;
            if (found == null or order >= last) {
                found = h.state();
                last = order;
            }
            h.restore(was);
        }
        h.restore(found orelse return false);
        return true;
    }

    /// The floats in `box`'s flow at the point, its border box at (`x`,
    /// `y`), the last first, each found in all its phases (Blink's
    /// `HitTestFloatingChildren`): not those in a box painted whole, nor
    /// in one positioned; through a box that cuts off what it holds
    /// within its clip, scrolled (`nodeAt`).
    fn floats(h: *Hitter, box: *const Box, x: i32, y: i32) bool {
        const was = h.state();
        var found: ?State = null;
        var child = box.first;
        while (child) |c| : (child = c.next) {
            if (c.kind == .text or c.kind == .line_break or paint.isLayer(c) or c.flags.clamped) continue;
            const inline_ = c.kind == .@"inline";
            const cx = if (inline_) x else x +| c.x;
            const cy = if (inline_) y else y +| c.y;
            const hit = if (c.out.floats())
                h.block(c, cx, cy)
            else if (c.kind == .inline_block or (c.kind == .block and paint.paintedWhole(c)) or (c.part == .cell and c.cell.gone))
                false
            else if (!inline_ and (c.flags.clips or c.flags.skipped or c.multicol != null))
                h.nodeAt(c, cx, cy, .float)
            else
                h.floats(c, cx, cy);
            if (!hit) continue;
            found = h.state();
            h.restore(was);
        }
        h.restore(found orelse return false);
        return true;
    }

    /// What in a block's lines is at the point, its border box at (`x`,
    /// `y`), in the foreground (Blink's `HitTestItemsChildren` and
    /// `HitTestLineBoxFragment`): a box painted whole on a line that
    /// holds it, the last first, found in it; else on a line, a text, an
    /// inline box's part, or the line box itself - from where what is on
    /// it begins to where it ends - that holds it: the block's element,
    /// or what of it `lines` finds at the point. Not the block where it
    /// is not shown, nor where it is not found (`pointer-events`).
    noinline fn lineItems(h: *Hitter, box: *const Box, ls: *const box_mod.Lines, x: i32, y: i32) bool {
        const shown = ls.lines[0..@min(ls.lines.len, @as(usize, box.clamp_lines))];
        const cx = x +| box.border[box_mod.left] +| box.padding[box_mod.left];
        const cy = y +| box.border[box_mod.top] +| box.padding[box_mod.top];
        const vertical = ls.frame.vertical();
        const was = h.state();
        var found: ?State = null;
        for (shown) |l| {
            for (ls.fragments[l.first..][0..l.count]) |f| {
                if (f.kind != .atomic) continue;
                const b = ls.items[f.item].box;
                if (paint.isLayer(b) or !h.inside(x +| b.x, y +| b.y, b.width, b.height)) continue;
                // In an inline box painted as a layer: found with it.
                if (layerOwner(b, false) != null) continue;
                if (!h.block(b, x +| b.x, y +| b.y)) continue;
                found = h.state();
                h.restore(was);
            }
        }
        if (found) |f| {
            h.restore(f);
            return true;
        }
        const on = for (shown) |l| {
            var from: i32 = std.math.maxInt(i32);
            var to: i32 = std.math.minInt(i32);
            for (ls.fragments[l.first..][0..l.count]) |f| {
                if (f.kind == .out or f.hangs) continue;
                var a = if (vertical) f.y else f.x;
                var b = a +| (if (vertical) f.height else f.width);
                // A box's margins in the line too: a line beginning with
                // a margin begins where the margin does - its line-left
                // end the bottom of a column set `sideways-lr`.
                if (f.kind != .text) {
                    const m = ls.items[f.item].box.margin;
                    const up = ls.frame == .lr_up;
                    const first_side = if (vertical) (if (up) f.right_edge else f.left_edge) else f.left_edge;
                    const last_side = if (vertical) (if (up) f.left_edge else f.right_edge) else f.right_edge;
                    if (first_side) a -|= if (vertical) m[box_mod.top] else m[box_mod.left];
                    if (last_side) b +|= if (vertical) m[box_mod.bottom] else m[box_mod.right];
                }
                from = @min(from, a);
                to = @max(to, b);
            }
            if (to <= from) continue;
            if (vertical) {
                if (h.x >= cx +| l.x and h.x < cx +| l.x +| l.width and h.y >= cy +| from and h.y < cy +| to) break true;
            } else if (h.y >= cy +| l.top and h.y < cy +| l.top +| l.height and h.x >= cx +| from and h.x < cx +| to) break true;
        } else false;
        if (!on) return false;
        // The line box itself the block's, as Blink finds it: not in a
        // stacking context's content alone (`skip_self`, since 1.78).
        if (!box.flags.hidden and box.style.layout.pointer_events != .none and box != h.skip_self) h.mark(box);
        h.lines(box, ls, x, y, null);
        if (h.node != null) return true;
        h.restore(was);
        return false;
    }

    /// What of an inline box painted as a layer of its own (`paint.Unit`'s
    /// `lines_of`) is at the point, the border box of the block whose
    /// lines hold it at (`x`, `y`) (Blink's hit of a self-painting
    /// layer, since 1.78): an inline block on its parts - not one that is
    /// a layer -, the last first, found in it; else, on a line where the
    /// point is on its part or that of an inline box in it - where they
    /// are moved to (`position: relative`) -, what of it `lines` finds
    /// there. What is in an inline box in it that is a layer itself is
    /// that one's. Whether anything is found, in `node`.
    noinline fn inlineUnit(h: *Hitter, lb: *const Box, box: *const Box, x: i32, y: i32) bool {
        if (lb.flags.clamped) return false;
        const ls = lb.lines orelse return false;
        const shown = ls.lines[0..@min(ls.lines.len, @as(usize, lb.clamp_lines))];
        const cx = x +| lb.border[box_mod.left] +| lb.padding[box_mod.left];
        const cy = y +| lb.border[box_mod.top] +| lb.padding[box_mod.top];
        // Its items: from its `open` to its `close`.
        const first = for (ls.items, 0..) |item, i| {
            if (item.kind == .open and item.box == box) break i;
        } else return false;
        var last = ls.items.len - 1;
        for (ls.items[first..], first..) |item, i| {
            if (item.kind == .close and item.box == box) {
                last = i;
                break;
            }
        }
        const was = h.state();
        var found: ?State = null;
        for (shown) |l| {
            for (ls.fragments[l.first..][0..l.count]) |f| {
                if (f.kind != .atomic or f.item < first or f.item > last) continue;
                const b = ls.items[f.item].box;
                if (paint.isLayer(b) or layerOwner(b, false) != box or !h.inside(x +| b.x, y +| b.y, b.width, b.height)) continue;
                if (!h.block(b, x +| b.x, y +| b.y)) continue;
                found = h.state();
                h.restore(was);
            }
        }
        if (found) |f| {
            h.restore(f);
            return true;
        }
        for (shown) |l| {
            const top = cy +| l.top;
            const on = for (ls.fragments[l.first..][0..l.count]) |f| {
                if (f.kind != .box or f.item < first or f.item > last) continue;
                if (layerOwner(ls.items[f.item].box, true) != box) continue;
                if (h.inside(cx +| f.x, top +| f.y, f.width, f.height)) break true;
            } else false;
            if (!on) continue;
            h.lines(lb, ls, x, y, .{ .owner = box, .line = l });
            if (h.node != null) return true;
            h.restore(was);
        }
        return h.putOut(lb, box, x, y);
    }

    /// What of the blocks put out of `box`, an inline box painted as a
    /// layer, after this part of it, is at the point - the border box
    /// of `lb`, whose lines hold the part, at (`x`, `y`) -: one that is
    /// no layer, found in it; else `box` itself across its container
    /// from `lb` to what follows them, as Blink finds a block in an
    /// inline box in its anonymous wrapper, a part of the inline box
    /// (since 1.78).
    noinline fn putOut(h: *Hitter, lb: *const Box, box: *const Box, x: i32, y: i32) bool {
        if (!box.flags.split_end) return false;
        const container = lb.parent orelse return false;
        const px = x -| lb.x;
        const py = y -| lb.y;
        var bottom: i32 = lb.y +| lb.height;
        var at = lb.next;
        var any = false;
        while (at) |b| : (at = b.next) {
            if (b.kind == .@"inline" or !splitOf(b, box)) break;
            any = true;
            bottom = b.y +| b.height;
            // One painted between its parts: found next, as itself
            // (`Page.hitFound`).
            if (paint.isLayer(b) and paint.seenThrough(b) and h.inside(px +| b.x, py +| b.y, b.width, b.height)) return false;
            if (paint.isLayer(b) or b.out.floats() or b.flags.clamped) continue;
            if (h.block(b, px +| b.x, py +| b.y)) return true;
        }
        if (!any) return false;
        if (at) |next| bottom = next.y;
        const top = lb.y +| lb.height;
        const left = container.border[box_mod.left] +| container.padding[box_mod.left];
        if (!h.inside(px +| left, py +| top, container.contentWidth(), bottom -| top)) return false;
        if (box.flags.hidden or box.style.layout.pointer_events == .none) return false;
        h.mark(box);
        return true;
    }

    /// Whether the point is on a scroll bar of `box`, its border box at
    /// (`x`, `y`): which part of which, kept. Its resizer's corner (since
    /// 1.44) the first, over what it holds where it has no bars, as Blink
    /// takes a press there before all. Its scroll corner - where its bars
    /// meet and it does not resize - only for `corner`, and for `corner`
    /// that alone: found with the box's background, not before what is
    /// over it, as Chrome 158 finds it (since 1.56).
    noinline fn onBars(h: *Hitter, box: *const Box, s: *const box_mod.Scroll, x: i32, y: i32, corner: bool) bool {
        _ = s;
        const places = paint.barPlaces(box);
        const on_corner = if (places.corner) |c| h.inside(x +| c.x, y +| c.y, c.width, c.height) else false;
        if (corner != (on_corner and !places.resizer)) return false;
        if (on_corner) {
            h.part = if (places.resizer) sdk_html.HTMLHP_RESIZER else sdk_html.HTMLHP_CORNER;
        } else if (places.v != null and h.inside(x + places.v.?.x, y + places.v.?.y, places.v.?.width, places.v.?.height)) {
            const v = places.v.?;
            const parts = paint.barParts(box, true, v.height, v.width);
            const along = h.y - (y + v.y);
            const track = paint.Item{ .kind = .thumb, .box = box, .x = x + v.x, .y = y + v.y, .width = v.width, .height = v.height, .vertical = true };
            const on_thumb = if (paint.thumbOf(&track)) |a| h.inside(a.x, a.y, a.width, a.height) else false;
            // Its parts' styles' parts where it has them, as Blink finds
            // them (since 1.79).
            if (custom_bars.of(box)) |c| h.piece = custom_bars.pieceAt(c, box, true, @divTrunc(v.height, seam.unit), @divTrunc(v.width, seam.unit), @divFloor(along, seam.unit));
            h.part = if (custom_bars.of(box)) |c|
                custom_bars.partAt(c, box, true, @divTrunc(v.height, seam.unit), @divTrunc(v.width, seam.unit), @divFloor(along, seam.unit))
            else if (along < parts.button)
                sdk_html.HTMLHP_ARROW_UP
            else if (along >= v.height - parts.button)
                sdk_html.HTMLHP_ARROW_DOWN
            else if (on_thumb) sdk_html.HTMLHP_THUMB_V else sdk_html.HTMLHP_TRACK_V;
        } else if (places.h != null and h.inside(x +| places.h.?.x, y +| places.h.?.y, places.h.?.width, places.h.?.height)) {
            const b = places.h.?;
            const parts = paint.barParts(box, false, b.width, b.height);
            const along = h.x - (x + b.x);
            const track = paint.Item{ .kind = .thumb, .box = box, .x = x + b.x, .y = y + b.y, .width = b.width, .height = b.height };
            const on_thumb = if (paint.thumbOf(&track)) |a| h.inside(a.x, a.y, a.width, a.height) else false;
            if (custom_bars.of(box)) |c| h.piece = custom_bars.pieceAt(c, box, false, @divTrunc(b.width, seam.unit), @divTrunc(b.height, seam.unit), @divFloor(along, seam.unit));
            h.part = if (custom_bars.of(box)) |c|
                custom_bars.partAt(c, box, false, @divTrunc(b.width, seam.unit), @divTrunc(b.height, seam.unit), @divFloor(along, seam.unit))
            else if (along < parts.button)
                sdk_html.HTMLHP_ARROW_LEFT
            else if (along >= b.width - parts.button)
                sdk_html.HTMLHP_ARROW_RIGHT
            else if (on_thumb) sdk_html.HTMLHP_THUMB_H else sdk_html.HTMLHP_TRACK_H;
        } else return false;
        h.scroller = box;
        return true;
    }

    /// What of a block's lines is at the point, its border box at (`x`,
    /// `y`): on the line the point is at, or the nearest, the inline box
    /// it is on - not one painted as a layer, nor what is in that
    /// (`layerOwner`) -, the text it is in, the place in its text
    /// nearest it. With `part`, an inline box painted as a layer
    /// (`inlineUnit`): its part of a line the point is on, what of it
    /// alone is there.
    fn lines(h: *Hitter, box: *const Box, ls: *const box_mod.Lines, x: i32, y: i32, part: ?LayerPart) void {
        if (ls.frame.vertical()) return h.columnLines(box, ls, x, y, part);
        // Those a `line-clamp` shows.
        const shown = ls.lines[0..@min(ls.lines.len, @as(usize, box.clamp_lines))];
        if (shown.len == 0) return;
        const cx = x +| box.border[box_mod.left] +| box.padding[box_mod.left];
        const cy = y +| box.border[box_mod.top] +| box.padding[box_mod.top];
        const owner: ?*const Box = if (part) |pt| pt.owner else null;
        // The line the point is at, or the nearest.
        var ln = shown[0];
        if (part) |pt| ln = pt.line else for (shown) |l| {
            if (l.height == 0) continue;
            if (h.y >= cy +| l.top) ln = l;
        }
        const frags = ls.fragments[ln.first..][0..ln.count];
        // Ruby: an annotation over or under its base's text, found before
        // it (`ruby.zig`).
        for (frags) |f| {
            const b = ls.items[f.item].box;
            if (f.kind == .atomic and b.flags.ruby_annotation and !paint.isLayer(b) and layerOwner(b, false) == owner and h.inside(x +| b.x, y +| b.y, b.width, b.height)) {
                _ = h.block(b, x +| b.x, y +| b.y);
                return;
            }
        }
        // The text the point is in; else the nearest left of it, at its
        // right end, or with none the nearest right of it, at its left -
        // in the order they are drawn in, which in a line of
        // bidirectional text is not the content's.
        var in: ?box_mod.Fragment = null;
        var before: ?box_mod.Fragment = null;
        var after: ?box_mod.Fragment = null;
        for (frags) |f| {
            const item = ls.items[f.item];
            const fx = cx +| f.x;
            // Another's, painted as a layer: found with it (since 1.78).
            if (f.kind != .out and layerOwner(item.box, f.kind == .box) != owner) continue;
            switch (f.kind) {
                // Within its border box on the line - not below the last
                // line, nor above or below it on a taller line -, as
                // Chrome's `elementFromPoint` (since 1.75).
                .box => if (h.x >= fx and h.x < fx +| f.width and h.y >= cy +| ln.top +| f.y and h.y < cy +| ln.top +| f.y +| f.height and item.box.style.layout.pointer_events != .none) {
                    if (elementOf(item.box)) |n| {
                        h.node = n;
                        h.style = item.box.style;
                        h.on_text = false;
                    }
                    // An inline scroll marker pressed (since 1.77).
                    h.inScrollBox(item.box);
                },
                .atomic => {
                    const b = item.box;
                    if (paint.isLayer(b)) continue;
                    if (h.inside(x +| b.x, y +| b.y, b.width, b.height)) {
                        _ = h.block(b, x +| b.x, y +| b.y);
                        return;
                    }
                },
                // Placed elsewhere, and found there.
                .out => {},
                .text => {
                    // A hyphen at a line's end is after the text before it.
                    if (item.box.pseudo != .none or f.hyphen) continue;
                    if (item.box.style.layout.pointer_events == .none) continue;
                    if (h.x >= fx and h.x < fx +| f.width) {
                        in = f;
                        // On the text where the point is on its line - on
                        // the layer's part, wherever it is moved to.
                        if ((part != null or (h.y >= cy +| ln.top and h.y < cy +| ln.top +| ln.height)) and !item.box.flags.hidden) {
                            h.style = item.box.style;
                            h.on_text = true;
                            h.textParent(item.box);
                        }
                        break;
                    }
                    if (h.x >= fx +| f.width) {
                        if (before == null or f.x +| f.width >= before.?.x +| before.?.width) before = f;
                    } else if (after == null or f.x < after.?.x) {
                        after = f;
                    }
                },
            }
        }
        var f: box_mod.Fragment = undefined;
        var at: u32 = undefined;
        if (in) |one| {
            f = one;
            at = h.offsetIn(ls, ls.items[f.item], f, h.x -| (cx +| f.x));
        } else if (before) |one| {
            f = one;
            at = if (f.rtl()) f.start else f.end;
        } else if (after) |one| {
            f = one;
            at = if (f.rtl()) f.end else f.start;
        } else return;
        const item = ls.items[f.item];
        h.text = item.box.node;
        h.offset = line.sourceOf(ls.anchors, &item, at);
    }

    /// A block's lines set down columns (since 1.29), as `lines` finds a
    /// place on lines across: the line the point is across, or the
    /// nearest; on it, along it from its line-left end - its top, or its
    /// bottom in `sideways-lr` -, the text the point is beside, else the
    /// nearest before it at its end, or with none the nearest after it
    /// at its start.
    fn columnLines(h: *Hitter, box: *const Box, ls: *const box_mod.Lines, x: i32, y: i32, part: ?LayerPart) void {
        const shown = ls.lines[0..@min(ls.lines.len, @as(usize, box.clamp_lines))];
        if (shown.len == 0) return;
        const cx = x +| box.border[box_mod.left] +| box.padding[box_mod.left];
        const cy = y +| box.border[box_mod.top] +| box.padding[box_mod.top];
        const high = box.contentHeight();
        const up = ls.frame == .lr_up;
        const owner: ?*const Box = if (part) |pt| pt.owner else null;
        var ln = shown[0];
        var nearest: i32 = if (part != null) -1 else std.math.maxInt(i32);
        if (part) |pt| ln = pt.line;
        for (shown) |l| {
            if (l.width == 0) continue;
            const lx = cx +| l.x;
            const d: i32 = if (h.x < lx) lx -| h.x else if (h.x >= lx +| l.width) h.x -| (lx +| l.width) +| 1 else 0;
            if (d < nearest) {
                nearest = d;
                ln = l;
            }
        }
        const point = if (up) cy +| high -| h.y else h.y -| cy;
        const frags = ls.fragments[ln.first..][0..ln.count];
        // Ruby: an annotation beside its base's text, found before it
        // as across (since 1.39).
        for (frags) |f| {
            const b = ls.items[f.item].box;
            if (f.kind == .atomic and b.flags.ruby_annotation and !paint.isLayer(b) and layerOwner(b, false) == owner and h.inside(x +| b.x, y +| b.y, b.width, b.height)) {
                _ = h.block(b, x +| b.x, y +| b.y);
                return;
            }
        }
        var in: ?box_mod.Fragment = null;
        var before: ?box_mod.Fragment = null;
        var after: ?box_mod.Fragment = null;
        var before_reach: i32 = std.math.minInt(i32);
        var after_at: i32 = std.math.maxInt(i32);
        for (frags) |f| {
            const item = ls.items[f.item];
            const at = if (up) high -| f.y -| f.height else f.y;
            // Another's, painted as a layer: found with it (since 1.78).
            if (f.kind != .out and layerOwner(item.box, f.kind == .box) != owner) continue;
            switch (f.kind) {
                .box => if (point >= at and point < at +| f.height and item.box.style.layout.pointer_events != .none) {
                    if (elementOf(item.box)) |n| {
                        h.node = n;
                        h.style = item.box.style;
                        h.on_text = false;
                    }
                    // An inline scroll marker pressed (since 1.77).
                    h.inScrollBox(item.box);
                },
                .atomic => {
                    const b = item.box;
                    if (paint.isLayer(b)) continue;
                    if (h.inside(x +| b.x, y +| b.y, b.width, b.height)) {
                        _ = h.block(b, x +| b.x, y +| b.y);
                        return;
                    }
                },
                .out => {},
                .text => {
                    if (item.box.pseudo != .none or f.hyphen) continue;
                    if (item.box.style.layout.pointer_events == .none) continue;
                    if (point >= at and point < at +| f.height) {
                        in = f;
                        if ((part != null or (h.x >= cx +| ln.x and h.x < cx +| ln.x +| ln.width)) and !item.box.flags.hidden) {
                            h.style = item.box.style;
                            h.on_text = true;
                            h.textParent(item.box);
                        }
                        break;
                    }
                    if (point >= at +| f.height) {
                        if (at +| f.height >= before_reach) {
                            before = f;
                            before_reach = at +| f.height;
                        }
                    } else if (at < after_at) {
                        after = f;
                        after_at = at;
                    }
                },
            }
        }
        var f: box_mod.Fragment = undefined;
        var at: u32 = undefined;
        if (in) |one| {
            f = one;
            at = h.offsetIn(ls, ls.items[f.item], f, h.y -| (cy +| f.y));
        } else if (before) |one| {
            f = one;
            at = if (f.rtl()) f.start else f.end;
        } else if (after) |one| {
            f = one;
            at = if (f.rtl()) f.end else f.start;
        } else return;
        const item = ls.items[f.item];
        h.text = item.box.node;
        h.offset = line.sourceOf(ls.anchors, &item, at);
    }

    /// The character boundary of a text fragment nearest `dx` from its
    /// left: from its right end where it reads from right to left. For
    /// one set down a column (since 1.29), `dx` from its top: from its
    /// bottom where it is read up from there.
    fn offsetIn(h: *Hitter, ls: *const box_mod.Lines, item: box_mod.Item, f: box_mod.Fragment, dx: i32) u32 {
        const rtl = f.rtl();
        const column = f.orientation();
        const length = if (column != null) f.height else f.width;
        const back = if (column) |o| (o == .sideways_left) != rtl else rtl;
        const along = if (back) length -| dx else dx;
        if (along <= 0) return f.start;
        // A tab, or a text combined (since 1.34), one unit: before it in
        // its first half, after it in its second.
        if (f.tab or line.combinedFragment(&item, f)) return if (along * 2 < length) f.start else f.end;
        const fonts = h.page.layout.fonts;
        const face = item.face orelse return f.start;
        var spacing = paint.spacingOf(&h.page.layout, item.style);
        spacing.word += f.word_spacing;
        var before: i32 = 0;
        var at = f.start;
        while (at < f.end) {
            var next = at + 1;
            while (next < f.end and ls.text[next] & 0xC0 == 0x80) next += 1;
            var w = fonts.lengthIn(face.font, ls.text[f.start..next], spacing, column, rtl);
            // The last character's all the fragment is wider than its
            // text: a justified line's room after it (since 1.67), which
            // Blink adds to its advance.
            if (next == f.end and length > w) w = length;
            if (along < w) return if (along - before < w - along) at else next;
            before = w;
            at = next;
        }
        return f.end;
    }
};

const Texter = struct {
    memory: Memory,
    out: *List(u8),
    from: sdk_html.Place,
    to: sdk_html.Place,
    start: ?usize = null,
    end: ?usize = null,
    /// A place at the end of its node's text: where it is, should no
    /// later part of the node hold it.
    start_after: ?usize = null,
    end_after: ?usize = null,

    fn block(t: *Texter, box: *const Box) Error!void {
        if (box.lines) |ls| {
            const before = t.out.len;
            for (ls.items) |item| {
                switch (item.kind) {
                    .text => try t.textItem(ls, item),
                    .line_break => if (item.box.pseudo == .none) try t.out.append(t.memory, '\n'),
                    .atomic => try t.block(item.box),
                    // A float, or a box positioned, where it stands in
                    // the content.
                    .out => try t.block(item.box),
                    .open, .close => {},
                }
            }
            while (t.out.len > 0 and t.out.items()[t.out.len - 1] == ' ') t.out.len -= 1;
            // A block that shows no text - white space alone, a picture -
            // is no line of the text, as in Chrome's.
            if (box.kind == .block and t.out.len > before) try t.out.append(t.memory, '\n');
            return;
        }
        var child = box.first;
        while (child) |c| : (child = c.next) {
            if (c.kind == .block) try t.block(c);
        }
    }

    /// A text item's part of the text: as its source reads, its white
    /// space collapsed as it was laid out, its characters as they were
    /// before `text-transform` - which must not change what is copied.
    fn textItem(t: *Texter, ls: *const box_mod.Lines, item: box_mod.Item) Error!void {
        if (item.box.pseudo != .none) return;
        const node = item.box.node;
        const source_end = line.sourceOf(ls.anchors, &item, item.end);
        const from: ?usize = if (t.start == null and t.from.node != null and t.from.node == node and t.from.offset < source_end) @max(t.from.offset, item.source) else null;
        const to: ?usize = if (t.end == null and t.to.node != null and t.to.node == node and t.to.offset < source_end) @max(t.to.offset, item.source) else null;
        var w = line.Walk.of(ls.anchors, &item);
        while (true) {
            if (from) |f| {
                if (t.start == null and w.i >= f) t.start = t.out.len;
            }
            if (to) |e| {
                if (t.end == null and w.i >= e) t.end = t.out.len;
            }
            const step = w.next() orelse break;
            if (step.end == step.start) continue;
            // White space as it was collapsed; a character as its source
            // has it.
            const kept = if (step.space and !step.anchored) ls.text[step.start..step.end] else item.box.text[step.from..step.to];
            try t.out.appendSlice(t.memory, kept);
        }
        if (from != null and t.start == null) t.start = t.out.len;
        if (to != null and t.end == null) t.end = t.out.len;
        // A place at the very end of the node's text.
        if (t.start == null and t.from.node != null and t.from.node == node and t.from.offset >= source_end) t.start_after = t.out.len;
        if (t.end == null and t.to.node != null and t.to.node == node and t.to.offset >= source_end) t.end_after = t.out.len;
    }
};

/// Whether `block` is one that splits an inline box of `node`: one of
/// `node`'s descendants put beside the parts of `node`'s inline box.
fn splits(block: *const Box, node: *const Node) bool {
    const own = block.node orelse return false;
    if (own == node or !flat.isInclusiveAncestor(node, own)) return false;
    const parent = block.parent orelse return false;
    const container = parent.node orelse return false;
    return !flat.isInclusiveAncestor(node, container);
}

/// How far where a rectangle `r` in the flow of a multi-column container
/// whose border box is at (`x`, `y`) begins is shown moved
/// (`box.shiftOf`): one of no height as Chrome 159 places it at a break
/// (`box.shiftOfEmpty`; since 1.70) - as it is shown there, `empty`
/// (`Finder.empty`).
fn shownStart(m: *const box_mod.Multicol, r: Rect, x: i32, y: i32, empty: box_mod.EmptyAt) [2]i32 {
    const along = if (m.back) r.x -| x +| @max(r.width, 1) -| 1 else r.x -| x;
    if (r.height <= 0) return box_mod.shiftOfEmpty(m, along, r.y -| y, empty);
    return box_mod.shiftOf(m, along, r.y -| y);
}

/// Where a rectangle `r` in the flow of a multi-column container whose
/// border box is at (`x`, `y`) is shown: each part of it in a piece of
/// the flow - the first reaching back and the last on without end -
/// moved where that is shown, the parts that are not empty joined - of
/// those that are, the last -, as Chrome 158 joins a box's fragments
/// (since 1.56), what is none of a box of `node` (`box.Gap`) left out;
/// where it begins - its right where the flow runs right to left (since
/// 1.38) - for one no higher than nothing, or where the flow runs
/// across.
fn shownPieces(m: *const box_mod.Multicol, r: Rect, x: i32, y: i32, node: *const Node, empty: box_mod.EmptyAt) Rect {
    // Saturating, as the layout's sizes are.
    const d = shownStart(m, r, x, y, empty);
    const start = Rect{ .x = r.x +| d[0], .y = r.y +| d[1], .width = r.width, .height = r.height };
    if (m.across or r.height <= 0) return start;
    const a = r.y -| y;
    const b = a +| r.height;
    var out: ?Rect = null;
    for (m.pieces, 0..) |p, i| {
        if (!m.bandHolds(i, a, b) or box_mod.passesOver(p, a, b)) continue;
        var lo = if (i == 0) a else @max(a, p.top);
        var hi = if (i + 1 == m.pieces.len) b else @min(b, p.bottom);
        for (m.gaps) |g| {
            if (g.box.node != node or g.bottom <= lo or g.top >= hi) continue;
            if (g.top <= lo) lo = @max(lo, g.bottom) else hi = @min(hi, g.top);
        }
        if (hi <= lo) continue;
        const part = Rect{ .x = r.x +| p.dx, .y = y +| lo +| p.dy, .width = r.width, .height = hi -| lo };
        out = if (out) |o| (if (o.width <= 0) part else if (part.width <= 0) o else join(o, part)) else part;
    }
    return out orelse start;
}

/// Where a rectangle `r` of a box positioned absolutely in the flow of a
/// multi-column container whose border box is `y` down is shown: broken
/// by its columns' height alone from the column its top is in on, as it
/// is painted (`paint.Painter.spreadOver`, `columns.Spread`), its parts
/// joined; null where it is within that column (since 1.56; every
/// container since 1.62).
fn spreadShown(m: *const box_mod.Multicol, r: Rect, y: i32) ?Rect {
    if (r.height <= 0) return null;
    const a = r.y -| y;
    const b = a +| r.height;
    var sp = columns_mod.spread(m, a) orelse return null;
    var out: ?Rect = null;
    var n: u32 = 0;
    // No more than so many, as it is painted.
    while (n < columns_mod.most_spread) : (n += 1) {
        const p = sp.next();
        const lo = if (n == 0) a else @max(a, p.top);
        const hi = @min(b, p.bottom);
        // Within the column its top is in: shown as the flow is there.
        if (n == 0 and b <= p.bottom) return null;
        if (hi > lo) {
            const part = Rect{ .x = r.x +| p.dx, .y = y +| lo +| p.dy, .width = r.width, .height = hi -| lo };
            out = if (out) |o| (if (o.width <= 0) part else if (part.width <= 0) o else join(o, part)) else part;
        }
        if (p.bottom >= b) break;
    }
    return out;
}

/// 64ths in pixels.
fn toPx(v: i32) f32 {
    return @as(f32, @floatFromInt(v)) / seam.unit;
}

/// Pixels in 64ths, the nearest, held within 32 bits.
fn toUnits(px: f32) i32 {
    return seam.clampUnits(@round(@as(f64, px) * seam.unit));
}

/// Where a point (`px`, `py`), in pixels, seen through `turn` is on the
/// plane it is seen of; null where nothing of it is seen there - the
/// plane flattened to a line, or the point behind the eye (since 1.59).
fn seenBack(turn: vector.Projective, px: f32, py: f32) ?[2]f32 {
    const back = turn.invert() orelse return null;
    const m = back.m;
    const w = m[6] * px + m[7] * py + m[8];
    if (w == 0 or w != w) return null;
    const lx = (m[0] * px + m[1] * py + m[2]) / w;
    const ly = (m[3] * px + m[4] * py + m[5]) / w;
    // Seen there in front of the eye.
    _ = turn.apply(.{ .x = lx, .y = ly }) orelse return null;
    return .{ lx, ly };
}

fn join(a: Rect, b: Rect) Rect {
    const x0 = @min(a.x, b.x);
    const y0 = @min(a.y, b.y);
    const x1 = @max(a.x +| a.width, b.x +| b.width);
    const y1 = @max(a.y +| a.height, b.y +| b.height);
    return .{ .x = x0, .y = y0, .width = x1 -| x0, .height = y1 -| y0 };
}
