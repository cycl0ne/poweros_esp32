// SPDX-License-Identifier: MIT
//! css.library's types and constants.
//!
//! css.library reads style sheets, matches them against the elements a
//! program walks it through, and answers each element's computed style:
//! CSS as every browser has it (docs/html-css-plan.md §3.3). A program
//! reads its sheets (`ParseSheetTagList`), adds them to a cascade
//! (`CreateCascadeTagList`, `AddSheet`), and hands each element of its
//! tree to `StyleElement` as it enters it, in document order, and to
//! `LeaveElement` once its children are done. What comes back is a
//! `Style`, the library's: the computed values in groups, each group
//! shared by every element whose values in it are the same.
//!
//! **A tree of any shape.** The library keeps the open elements above the
//! one entered and the siblings before it, so every combinator is matched
//! without calling back into the program's tree. What only a look ahead
//! could tell - `:has()`, `:nth-last-child(... of S)` - a first walk
//! works out when `CascadeUsesHas` says the sheets ask it, or the
//! selector lists added with `AddSelector` (1.3): the program hands each
//! element to `MarkElement` instead of `StyleElement`, the library sets
//! bits in the words the program keeps on each node (`Element.marks`,
//! `CascadeMarkWords` of them), and reads them in the second walk.
//!
//! **Groups grow at their end.** A program reads the fields its version
//! of this file has; a later library adds fields after them, never
//! between.
//!
//! Open it with OpenLibrary(CSSNAME, CSS_VERSION); its functions are in
//! sdk/interface/css.zig. A sheet may be added to cascades of several
//! tasks; a cascade is one task's at a time.

const utility = @import("../utility/utility.zig");

/// The name to open it by.
pub const CSSNAME = "css.library";
/// The version a caller of this SDK asks for.
pub const CSS_VERSION = 1;

/// A style sheet read: its rules, the library's. Made by
/// `ParseSheetTagList`, given back with `DisposeSheet` once no cascade
/// it was added to is left.
pub const Sheet = opaque {};
/// A declaration block on its own: a `style` attribute, or an element's
/// presentational hints. Made by `ParseDeclarations` and `ParseHints`.
pub const Declarations = opaque {};
/// Sheets put in order, and a walk through a tree with them.
pub const Cascade = opaque {};
/// A selector list read on its own (`ParseSelector`).
pub const Selector = opaque {};
/// A calculation a length's two parts cannot hold (`min(10%, 3em)`),
/// the library's: worked out against what its percentages are of with
/// `CalcValue`.
pub const Calc = opaque {};

/// A presentational hint as `ParseHints` takes it (1.2): a property's name
/// and its value as an attribute holds it - an SVG presentation attribute
/// (`fill="red"`, `font-size="48"`), or a value an HTML attribute maps
/// to.
pub const Hint = extern struct {
    /// The property's name, in lower case: `stroke-width`.
    name: [*:0]const u8,
    /// Its value, in UTF-8: `length` bytes, which need not end in a 0.
    value: [*]const u8,
    length: usize,
};

// --- tags -------------------------------------------------------------------------

pub const CSSA_Dummy = utility.TAG_USER + 0x61600;
/// ParseSheetTagList: whose sheet it is, an `Origin` (default author).
pub const CSSA_Origin = CSSA_Dummy + 1;
/// ParseSheetTagList: the address its `url()`s are read against
/// (`[*:0]const u8`); since 1.6 a background's picture has it
/// (`BackgroundImage.base`).
pub const CSSA_Address = CSSA_Dummy + 2;
/// ParseSheetTagList: the media it is for, a media query list as
/// `<link media>` or `@import` gives it (`[*:0]const u8`).
pub const CSSA_Media = CSSA_Dummy + 3;
/// ParseSheetTagList: the encoding the protocol names (HTTP's
/// `charset`, `[*:0]const u8`).
pub const CSSA_Charset = CSSA_Dummy + 4;
/// ParseSheetTagList: the encoding of the document that refers to it.
pub const CSSA_DocumentCharset = CSSA_Dummy + 5;
/// CreateCascadeTagList: the viewport's width and height in CSS pixels.
pub const CSSA_Width = CSSA_Dummy + 6;
pub const CSSA_Height = CSSA_Dummy + 7;
/// CreateCascadeTagList: the colour scheme the user prefers, `Scheme`.
pub const CSSA_Scheme = CSSA_Dummy + 8;
/// CreateCascadeTagList: the screen's dots per CSS inch (96 for one
/// pixel a CSS pixel).
pub const CSSA_Dpi = CSSA_Dummy + 9;
/// CreateCascadeTagList: `medium`'s size in pixels (16).
pub const CSSA_FontSize = CSSA_Dummy + 10;
/// CreateCascadeTagList: the system's colours (`*const Palette`), for
/// `Canvas`, `LinkText` and the rest, light and dark.
pub const CSSA_Palette = CSSA_Dummy + 11;
/// CreateCascadeTagList: `*const FontHook`, a font's heights and
/// advances for `ex`, `cap`, `ch` and `ic`, and since 1.26 the scales of
/// its MATH table for `font-size: math`.
pub const CSSA_FontHook = CSSA_Dummy + 12;
/// CreateCascadeTagList, ResetCascade: the document is in quirks mode
/// (bool): ids and classes are matched in any case.
pub const CSSA_Quirks = CSSA_Dummy + 13;
/// CreateCascadeTagList, ResetCascade: the document's language where its
/// root names none (HTTP's `Content-Language`, `[*:0]const u8`), for
/// `:lang()`; it must last as long as the cascade.
pub const CSSA_Language = CSSA_Dummy + 14;
/// CreateCascadeTagList, ResetCascade: `medium`'s size in pixels for a
/// text whose `font-family` is `monospace` alone (13), which browsers
/// keep apart from `CSSA_FontSize`. Since 1.4.
pub const CSSA_MonospaceSize = CSSA_Dummy + 15;
/// CreateCascadeTagList, ResetCascade: the user prefers less motion
/// (bool): `prefers-reduced-motion: reduce`. Since 1.17.
pub const CSSA_ReducedMotion = CSSA_Dummy + 16;
/// ParseSheetTagList: the shadow tree whose sheet it is (u32), as the
/// caller numbers its trees from 1 (`Element.shadow_tree`); 0, the
/// default, the document's. A tree's sheets style its own elements, its
/// host (`:host`) and what is put in its slots (`::slotted()`), and the
/// document's none of its elements but those `::part()` names. Since
/// 1.25.
pub const CSSA_Tree = CSSA_Dummy + 17;
/// CreateCascadeTagList, ResetCascade: how many tasks may style for the
/// cascade at once, its caller's among them (u32) - exec's workers,
/// taken by PostWork, for `StyleAheadTagList`. 1, the default: every
/// element is styled on the caller's task. More than exec's
/// `CoreCount()` is as many as it. StyleAheadTagList: fewer for this
/// call. Since 1.30.
pub const CSSA_Workers = CSSA_Dummy + 18;
/// StyleAheadTagList: the pseudo-elements styled ahead with each
/// element, over its own style, as `StylePseudo` answers them (u32):
/// `1 << CSSPE_BEFORE | 1 << CSSPE_AFTER | ...`. The default is
/// ::before, ::after and ::marker. Since 1.30; `1 << CSSPE_CUE` since
/// 1.31.
pub const CSSA_Pseudos = CSSA_Dummy + 19;

/// Whose sheet: the system's (the user agent's), the user's, or the
/// page's (the author's).
pub const Origin = enum(u32) { user_agent, user, author };

pub const Scheme = enum(u32) { light, dark };

/// The system's colours, 0xAARRGGBB, in CSS Color 4's order: AccentColor,
/// AccentColorText, ActiveText, ButtonBorder, ButtonFace, ButtonText,
/// Canvas, CanvasText, Field, FieldText, GrayText, Highlight,
/// HighlightText, LinkText, Mark, MarkText, SelectedItem,
/// SelectedItemText, VisitedText.
pub const Palette = extern struct {
    light: [19]u32,
    dark: [19]u32,
};

/// A font's measures, as the first font of an element's list has them,
/// for the units that need the font, and since 1.26 its MATH table's
/// scales for `font-size: math`. Each length in pixels at `size`; zero
/// for what the font cannot say (CSS's fallbacks are used then).
pub const FontMetrics = extern struct {
    /// The height of a lower-case x (`ex`).
    x_height: f32 = 0,
    /// The height of a capital (`cap`).
    cap_height: f32 = 0,
    /// The advance of `0` (`ch`).
    zero_advance: f32 = 0,
    /// The advance of `水` (`ic`).
    ideograph_advance: f32 = 0,
    /// The advance of `0` set upright down a column of vertical text
    /// (since 1.22): `ch` of an element set upright - `vertical-rl` or
    /// `vertical-lr` with `text-orientation: upright` -, as CSS Values 4
    /// has it. Zero where the font cannot say: `ch` is an em there.
    zero_upright: f32 = 0,
    /// What a script's size is of its base's, as a fraction - the
    /// MATH table's `scriptPercentScaleDown` over 100 -, for
    /// `font-size: math` one level of `math-depth` down from 0 (since
    /// 1.26). Zero where the font cannot say: 0.71 then.
    script_scale_down: f32 = 0,
    /// The same two levels down - `scriptScriptPercentScaleDown` over
    /// 100 (since 1.26). Zero where the font cannot say: 0.71 squared
    /// then.
    script_script_scale_down: f32 = 0,
    /// The line of `line-height: normal` (since 1.36): the font's
    /// ascent, descent and line gap, each rounded to a whole pixel, as
    /// Chrome sets a line and takes `lh` and `rlh` of one - 37 of
    /// Liberation Sans at 32, 43 of Noto Sans. Zero where the font
    /// cannot say: 1.2 times the size then.
    line_spacing: f32 = 0,
    /// Not a measure but what the cascade asks them for (since 1.37):
    /// the script of the language of the element whose font it is - its
    /// `lang`, or the nearest one above it, else the document's
    /// (`CSSA_Language`) -, filled before the hook is called. A hook
    /// measures the font as it is drawn in that language: Chrome's
    /// generic families have a family of their own for Japanese, Korean
    /// and Chinese, so `ex`, `ch`, `cap` and `ic` of `sans-serif` are
    /// those of a CJK face there. Read only from css.library 1.37 on: an
    /// older one's struct ends before it.
    script: FontScript = .none,
};

/// The scripts whose generic font families are their own
/// (`FontMetrics.script`, since 1.37), by the BCP 47 language tag as
/// Chrome takes them: `ja` (or the scripts `Jpan`, `Hira`, `Kana`,
/// `Hrkt`), `ko` (`Kore`, `Hang`), and `zh` - `zh_hant` for `Hant` or the
/// regions TW, HK and MO, `zh_hans` else -; none for any other. A value
/// a later revision adds is to be read as none.
pub const FontScript = enum(u8) { none, ja, ko, zh_hans, zh_hant, _ };

/// What the cascade calls for a font's measures: the element's computed
/// font, and its size in pixels. True when `metrics` was filled. For
/// `font-size: math` (since 1.26) it is called for the parent's font, at
/// the parent's size, before the element's own size is known - at the
/// root for the initial font (`-webkit-standard`, a `serif`) at
/// `medium` -, and only
/// `script_scale_down` and `script_script_scale_down` are read of it:
/// those of the first font of the list that is there, as Blink takes
/// them of the parent's primary font.
///
/// `metrics` is css.library's, as large as its own `FontMetrics`: a hook
/// fills the fields of the revision it was written for, and the ones
/// added since stay zero. Before 1.22 it ends after `ideograph_advance`,
/// so a hook that fills `zero_upright` asks for css.library 1.22 or
/// later; before 1.26 it ends after `zero_upright`, so one that fills
/// `script_scale_down` and `script_script_scale_down` asks for 1.26;
/// before 1.36 it ends after `script_script_scale_down`, so one that
/// fills `line_spacing` asks for 1.36. Since 1.36 it is called for `lh`
/// and `rlh` too, where the line height they are of is `normal`. Since
/// 1.37 the struct ends with what it is asked for, `script`, which a
/// hook reads only of a css.library of 1.37 or later.
pub const FontHook = extern struct {
    function: *const fn (hook: *const FontHook, font: *const Font, size: f32, metrics: *FontMetrics) callconv(.c) bool,
    data: ?*anyopaque = null,
};

// --- an element -------------------------------------------------------------------

pub const Attribute = extern struct {
    /// The local name; in lower case for an HTML element.
    name: [*:0]const u8,
    /// The namespace's address; null for none.
    namespace: ?[*:0]const u8 = null,
    value: [*:0]const u8,
};

/// What a change of an element's states reaches (`StateEffects`, since
/// 1.14): the elements whose styles may change with it. Or'd together;
/// 0 for none.
///
/// The element itself, and its pseudo-elements.
pub const CSSSE_SELF: u32 = 1 << 0;
/// The elements inside it.
pub const CSSSE_DESCENDANTS: u32 = 1 << 1;
/// Its later siblings and the elements inside them.
pub const CSSSE_SIBLINGS: u32 = 1 << 2;
/// Elements above it or before it - a rule's `:has()`, `@scope`'s roots
/// and limits -: any element of the tree may be styled otherwise.
pub const CSSSE_ANCESTORS: u32 = 1 << 3;

/// The states selectors ask about. `:visited` matches only a link the
/// caller sets `visited` on (since 1.48; never before), and then only
/// for the colours, as in Chrome: what the page sees otherwise stays
/// as if no link were visited.
pub const ElementState = packed struct(u64) {
    link: bool = false,
    hover: bool = false,
    active: bool = false,
    focus: bool = false,
    focus_visible: bool = false,
    focus_within: bool = false,
    target: bool = false,
    target_within: bool = false,
    checked: bool = false,
    indeterminate: bool = false,
    default: bool = false,
    disabled: bool = false,
    enabled: bool = false,
    required: bool = false,
    optional: bool = false,
    valid: bool = false,
    invalid: bool = false,
    user_valid: bool = false,
    user_invalid: bool = false,
    in_range: bool = false,
    out_of_range: bool = false,
    read_write: bool = false,
    placeholder_shown: bool = false,
    autofill: bool = false,
    open: bool = false,
    modal: bool = false,
    popover_open: bool = false,
    fullscreen: bool = false,
    picture_in_picture: bool = false,
    playing: bool = false,
    paused: bool = false,
    seeking: bool = false,
    buffering: bool = false,
    stalled: bool = false,
    muted: bool = false,
    volume_locked: bool = false,
    defined: bool = true,
    /// Not read: a shadow host is matched by `:host` as its tree's rules
    /// see it, from `Element.shadow_tree` and `EnterShadowTree` (1.25).
    host: bool = false,
    /// A node of a WebVTT cue (`StyleCue`) whose time - the last
    /// timestamp before it in the cue, or the cue's start - the film
    /// has passed (`:past`). Since 1.31.
    past: bool = false,
    /// A node of a WebVTT cue whose time the film has yet to reach
    /// (`:future`). Since 1.31.
    future: bool = false,
    /// `:target-current`: a scroll marker whose target is the one now
    /// scrolled to. For `StylePseudo` with a marker, set on the element
    /// the marker belongs to (a column's marker: on the container while
    /// that column is asked for); a link inside `scroll-target-group:
    /// auto` has it as its own. Since 1.47.
    target_current: bool = false,
    /// A link (`link` set too) whose address was visited: it matches
    /// `:visited` and not `:link`, but only for the colour properties -
    /// `color`, `background-color`, the border, outline, column and
    /// gap rule, text decoration and emphasis, caret, `fill`, `stroke`
    /// and `-webkit-text-fill-color` / `-webkit-text-stroke-color` -,
    /// each the visited rule's colour with the unvisited one's alpha,
    /// as Chrome 159 has it. Elements inside the link take the visited
    /// colours as well. Inside `:has()` and across a sibling combinator
    /// it is not seen, as in Blink. Since 1.48.
    visited: bool = false,
    /// The scroll bar part `StylePseudo` is asked for (the
    /// `webkit_scrollbar` family), for its pseudo-classes: `:horizontal`
    /// / `:vertical` the bar's direction, `:decrement` / `:increment` a
    /// button or track piece that scrolls back / forward, `:start` /
    /// `:end` one before / after the thumb, `:double-button`,
    /// `:single-button` and `:no-button` the buttons the bar has at its
    /// ends, `:corner-present` a bar beside a scroll corner. Set by the
    /// caller while it asks for that part; `hover` / `active` say the
    /// pointer is over / pressing that part (for the bar's own box: any
    /// of its parts; for the track: a track piece or the thumb), and
    /// `disabled` / `enabled` whether the bar can scroll. Since 1.49.
    bar_horizontal: bool = false,
    bar_vertical: bool = false,
    bar_decrement: bool = false,
    bar_increment: bool = false,
    bar_start: bool = false,
    bar_end: bool = false,
    bar_double_button: bool = false,
    bar_single_button: bool = false,
    bar_no_button: bool = false,
    bar_corner_present: bool = false,
    _: u12 = 0,
};

/// An element as `StyleElement` is told of it.
pub const Element = extern struct {
    /// The local name; in lower case for an HTML element in an HTML
    /// document.
    name: [*:0]const u8,
    /// The namespace's address; null for HTML's.
    namespace: ?[*:0]const u8 = null,
    id: ?[*:0]const u8 = null,
    classes: ?[*]const [*:0]const u8 = null,
    class_count: u32 = 0,
    attribute_count: u32 = 0,
    attributes: ?[*]const Attribute = null,
    /// Its own `lang`; null when it has none (it is in its parent's).
    lang: ?[*:0]const u8 = null,
    /// `style`'s declarations and the element's presentational hints
    /// (an SVG presentation attribute, an HTML `bgcolor`).
    style: ?*const Declarations = null,
    hints: ?*const Declarations = null,
    state: ElementState align(4) = .{},
    /// Its place among its parent's elements, from 1, and how many; and
    /// among those of its name.
    index: u32 = 1,
    count: u32 = 1,
    type_index: u32 = 1,
    type_count: u32 = 1,
    flags: ElementFlags = .{},
    /// `:state()`'s names.
    custom_state_count: u32 = 0,
    custom_states: ?[*]const [*:0]const u8 = null,
    /// The words the first walk (`MarkElement`) leaves its answers in,
    /// `CascadeMarkWords` of them, zeroed before it and kept for the
    /// second; null when the sheets ask nothing ahead.
    marks: ?[*]u32 = null,
    /// A size container's content box, in CSS pixels, once laid out:
    /// what `@container` and the `cq` units of the elements inside it
    /// ask, where `flags.container_laid` says so (1.15).
    container_width: f32 = 0,
    container_height: f32 = 0,
    /// The time the element's animations and transitions are worked out
    /// at, in seconds on the document's timeline: a page's clock (1.17).
    time: f64 = 0,
    /// Each animation's time, one for each item of `animation-name`: the
    /// seconds since it began on the document's timeline - when its name
    /// came into the element's style -, or for one on a scroll or view
    /// timeline its progress through its range on the timeline
    /// (`animation-range`): 0 at its start, 1 at its end, below 0 before
    /// it and above 1 after it, its iterations sharing it alike and the
    /// animation active at both its ends (1.18). Past the last, one that
    /// has just begun: 0. NaN for one not to be applied - one whose
    /// timeline is inactive (1.17).
    animation_time_count: u32 = 0,
    animation_times: ?[*]const f64 = null,
    /// The element's transitions, as `StartTransitions` leaves them: the
    /// cascade shows each between its two values at `time` (1.17).
    transitions: ?*Transitions = null,
    /// The shadow tree the element hosts, numbered as its sheets'
    /// `CSSA_Tree`; 0 for none. Its tree's `:host` rules style it, and
    /// `EnterShadowTree` with no host style, after it, enters that tree:
    /// its elements are styled by its sheets alone. 0 enters a tree
    /// styled by the sheets of the element's own tree, as SVG's `use`
    /// draws (1.25).
    shadow_tree: u32 = 0,
    /// Its place among the elements in the order of the walk, from 0,
    /// read where `flags.ordered` says so: what an element gathered
    /// (`GatherElement`) and the same element styled after
    /// `StyleAheadTagList` are known by (1.30).
    order: u32 = 0,
};

/// The transitions an element runs: the values each goes between, and
/// when. The library's, made and kept up by `StartTransitions`, given
/// back with `FreeTransitions`. Since 1.17.
pub const Transitions = opaque {};

pub const ElementFlags = packed struct(u32) {
    /// Not an HTML element in an HTML document: names are matched as
    /// written.
    not_html: bool = false,
    /// The document's element.
    root: bool = false,
    /// No children but comments and processing instructions.
    empty: bool = false,
    /// Right to left (`:dir(rtl)`), as HTML works its directionality out.
    rtl: bool = false,
    /// `container_width` and `container_height` hold: the element, a
    /// size container, is laid out, and they are its content box's size,
    /// 0 too. Without it a query of its size is unknown. Since 1.15.
    container_laid: bool = false,
    /// Styled for its starting style (CSS Transitions 2 §3.2): the
    /// `@starting-style` rules hold, as they do when an element is first
    /// styled and its transitions are to start from them. Since 1.17.
    starting_style: bool = false,
    /// A node assigned to a slot (CSS Scoping 1 §3.1): the open element
    /// it is entered in, inside a shadow tree. The selectors of its
    /// host's tree see it as the host's child there, `::slotted()` of
    /// the slot's tree - and of the slots that slot is assigned to -
    /// styles it too, and it inherits from the slot, the flat tree's
    /// parent. Since 1.25.
    slotted: bool = false,
    /// `order` holds. Since 1.30.
    ordered: bool = false,
    _: u24 = 0,
};

/// The pseudo-elements `StylePseudo` styles: CSSPE_BEFORE and the rest
/// are their numbers.
pub const Pseudo = enum(u32) {
    before,
    after,
    marker,
    first_line,
    first_letter,
    placeholder,
    selection,
    backdrop,
    file_selector_button,
    details_content,
    target_text,
    spelling_error,
    grammar_error,
    /// The WebVTT cues of a `<video>`: the root of each cue it shows
    /// (`::cue`). Since 1.31; the rules of a track's own sheets with
    /// them since 1.33 (`AttachCueSheets`).
    cue,
    /// `::scroll-marker`: the marker of an element in a scroll container
    /// whose `scroll-marker-group` is not none, laid out in that
    /// container's `::scroll-marker-group`. Since 1.47.
    scroll_marker,
    /// `::scroll-marker-group`: the box a scroll container's markers are
    /// laid out in, before or after the container. Since 1.47.
    scroll_marker_group,
    /// A scroll container's four `::scroll-button()`s, in Chrome 159's
    /// order. A physical name (`up`, `down`, `left`, `right`) styles the
    /// one it is under the container's writing mode and direction, and
    /// `::scroll-button(*)` styles all four. The program sets `disabled`
    /// in `ElementState` for a button that cannot scroll any further.
    /// Since 1.47.
    scroll_button_block_start,
    scroll_button_inline_start,
    scroll_button_inline_end,
    scroll_button_block_end,
    /// `::column::scroll-marker`: the marker of each column of a
    /// multi-column scroll container. Since 1.47.
    column_scroll_marker,
    /// `::picker(select)`: the drop-down of a `<select>` whose
    /// `appearance` is `base-select`, while it is open. Since 1.47.
    picker_select,
    /// `::picker-icon`: the arrow in such a `<select>`'s button. Since 1.47.
    picker_icon,
    /// `::checkmark`: the mark before the chosen `<option>` of such a
    /// `<select>` (its picker or its listbox). Since 1.47.
    checkmark,
    /// `::permission-icon`: the icon of a permission element
    /// (`<geolocation>`, `<usermedia>`, `<install>`, `<camera>`,
    /// `<microphone>`); its `fill`, `stroke`, `stroke-width` and
    /// `fill-rule` paint the icon, its size and margin place it. Since 1.47.
    permission_icon,
    /// `::before::marker` and `::after::marker`: the marker of the
    /// element's `::before` or `::after` where that is a list item
    /// (`display: list-item`). Its style inherits from that
    /// pseudo-element's, and only rules that name the two
    /// pseudo-elements together style it - `::marker` alone does not,
    /// as Chrome 159 has it. Null where the element has no such
    /// `::before` or `::after` (no `content`). Since 1.48.
    before_marker,
    after_marker,
    /// The parts of a custom scroll bar, as Chrome's `::-webkit-scrollbar`
    /// family has them: the bar's own box (`webkit_scrollbar`, whose
    /// `width` / `height` is the bar's thickness), its buttons, the track
    /// behind the thumb, the two pieces of the track before and after
    /// the thumb, the thumb, the corner where two bars meet and the
    /// resize grip (`::-webkit-resizer`). Asked of the scroll container
    /// (the viewport's: of the body where its rules style the bar, else
    /// of the root), with the `bar_*` bits of `ElementState` and `hover`
    /// / `active` set for the part that is asked for. Null unless an
    /// author rule names that part, and for every part where the
    /// container's `scrollbar-width` or `scrollbar-color` is not `auto`
    /// (the standard properties win, as in Chrome 159). The bar is
    /// custom only where `webkit_scrollbar` has a style. Since 1.49.
    webkit_scrollbar,
    webkit_scrollbar_button,
    webkit_scrollbar_track,
    webkit_scrollbar_track_piece,
    webkit_scrollbar_thumb,
    webkit_scrollbar_corner,
    webkit_resizer,
};

pub const CSSPE_BEFORE: u32 = @intFromEnum(Pseudo.before);
pub const CSSPE_AFTER: u32 = @intFromEnum(Pseudo.after);
pub const CSSPE_MARKER: u32 = @intFromEnum(Pseudo.marker);
pub const CSSPE_FIRST_LINE: u32 = @intFromEnum(Pseudo.first_line);
pub const CSSPE_FIRST_LETTER: u32 = @intFromEnum(Pseudo.first_letter);
pub const CSSPE_PLACEHOLDER: u32 = @intFromEnum(Pseudo.placeholder);
pub const CSSPE_SELECTION: u32 = @intFromEnum(Pseudo.selection);
pub const CSSPE_BACKDROP: u32 = @intFromEnum(Pseudo.backdrop);
pub const CSSPE_FILE_SELECTOR_BUTTON: u32 = @intFromEnum(Pseudo.file_selector_button);
pub const CSSPE_DETAILS_CONTENT: u32 = @intFromEnum(Pseudo.details_content);
pub const CSSPE_TARGET_TEXT: u32 = @intFromEnum(Pseudo.target_text);
pub const CSSPE_SPELLING_ERROR: u32 = @intFromEnum(Pseudo.spelling_error);
pub const CSSPE_GRAMMAR_ERROR: u32 = @intFromEnum(Pseudo.grammar_error);
/// A cue's root (`::cue`) of the media element: `StylePseudo`, or
/// `StyleOver` over the style of the box the cues are laid out in; its
/// nodes are styled by `StyleCue`. Since 1.31. The sheets of the track
/// it is of - its file's `STYLE` blocks - are cascaded with the page's
/// where `AttachCueSheets` attached them (1.33).
pub const CSSPE_CUE: u32 = @intFromEnum(Pseudo.cue);
pub const CSSPE_SCROLL_MARKER: u32 = @intFromEnum(Pseudo.scroll_marker);
pub const CSSPE_SCROLL_MARKER_GROUP: u32 = @intFromEnum(Pseudo.scroll_marker_group);
pub const CSSPE_SCROLL_BUTTON_BLOCK_START: u32 = @intFromEnum(Pseudo.scroll_button_block_start);
pub const CSSPE_SCROLL_BUTTON_INLINE_START: u32 = @intFromEnum(Pseudo.scroll_button_inline_start);
pub const CSSPE_SCROLL_BUTTON_INLINE_END: u32 = @intFromEnum(Pseudo.scroll_button_inline_end);
pub const CSSPE_SCROLL_BUTTON_BLOCK_END: u32 = @intFromEnum(Pseudo.scroll_button_block_end);
pub const CSSPE_COLUMN_SCROLL_MARKER: u32 = @intFromEnum(Pseudo.column_scroll_marker);
pub const CSSPE_PICKER_SELECT: u32 = @intFromEnum(Pseudo.picker_select);
pub const CSSPE_PICKER_ICON: u32 = @intFromEnum(Pseudo.picker_icon);
pub const CSSPE_CHECKMARK: u32 = @intFromEnum(Pseudo.checkmark);
pub const CSSPE_PERMISSION_ICON: u32 = @intFromEnum(Pseudo.permission_icon);
pub const CSSPE_BEFORE_MARKER: u32 = @intFromEnum(Pseudo.before_marker);
pub const CSSPE_AFTER_MARKER: u32 = @intFromEnum(Pseudo.after_marker);
pub const CSSPE_WEBKIT_SCROLLBAR: u32 = @intFromEnum(Pseudo.webkit_scrollbar);
pub const CSSPE_WEBKIT_SCROLLBAR_BUTTON: u32 = @intFromEnum(Pseudo.webkit_scrollbar_button);
pub const CSSPE_WEBKIT_SCROLLBAR_TRACK: u32 = @intFromEnum(Pseudo.webkit_scrollbar_track);
pub const CSSPE_WEBKIT_SCROLLBAR_TRACK_PIECE: u32 = @intFromEnum(Pseudo.webkit_scrollbar_track_piece);
pub const CSSPE_WEBKIT_SCROLLBAR_THUMB: u32 = @intFromEnum(Pseudo.webkit_scrollbar_thumb);
pub const CSSPE_WEBKIT_SCROLLBAR_CORNER: u32 = @intFromEnum(Pseudo.webkit_scrollbar_corner);
pub const CSSPE_WEBKIT_RESIZER: u32 = @intFromEnum(Pseudo.webkit_resizer);
/// `StyleOver`'s: the element itself, no pseudo-element of it. Since 1.7.
pub const CSSPE_NONE: u32 = 0xFFFF_FFFF;

/// The system's colours `SystemColour` answers: CSSSC_CANVAS and the
/// rest, CSS Color 4's, in its order - `Palette`'s. Since 1.5.
pub const SystemColour = enum(u32) {
    accent_color,
    accent_color_text,
    active_text,
    button_border,
    button_face,
    button_text,
    canvas,
    canvas_text,
    field,
    field_text,
    gray_text,
    highlight,
    highlight_text,
    link_text,
    mark,
    mark_text,
    selected_item,
    selected_item_text,
    visited_text,
};
pub const CSSSC_ACCENT_COLOR: u32 = @intFromEnum(SystemColour.accent_color);
pub const CSSSC_ACCENT_COLOR_TEXT: u32 = @intFromEnum(SystemColour.accent_color_text);
pub const CSSSC_ACTIVE_TEXT: u32 = @intFromEnum(SystemColour.active_text);
pub const CSSSC_BUTTON_BORDER: u32 = @intFromEnum(SystemColour.button_border);
pub const CSSSC_BUTTON_FACE: u32 = @intFromEnum(SystemColour.button_face);
pub const CSSSC_BUTTON_TEXT: u32 = @intFromEnum(SystemColour.button_text);
pub const CSSSC_CANVAS: u32 = @intFromEnum(SystemColour.canvas);
pub const CSSSC_CANVAS_TEXT: u32 = @intFromEnum(SystemColour.canvas_text);
pub const CSSSC_FIELD: u32 = @intFromEnum(SystemColour.field);
pub const CSSSC_FIELD_TEXT: u32 = @intFromEnum(SystemColour.field_text);
pub const CSSSC_GRAY_TEXT: u32 = @intFromEnum(SystemColour.gray_text);
pub const CSSSC_HIGHLIGHT: u32 = @intFromEnum(SystemColour.highlight);
pub const CSSSC_HIGHLIGHT_TEXT: u32 = @intFromEnum(SystemColour.highlight_text);
pub const CSSSC_LINK_TEXT: u32 = @intFromEnum(SystemColour.link_text);
pub const CSSSC_MARK: u32 = @intFromEnum(SystemColour.mark);
pub const CSSSC_MARK_TEXT: u32 = @intFromEnum(SystemColour.mark_text);
pub const CSSSC_SELECTED_ITEM: u32 = @intFromEnum(SystemColour.selected_item);
pub const CSSSC_SELECTED_ITEM_TEXT: u32 = @intFromEnum(SystemColour.selected_item_text);
pub const CSSSC_VISITED_TEXT: u32 = @intFromEnum(SystemColour.visited_text);

// --- values -----------------------------------------------------------------------

/// A colour's space, as CSS Color 4 and 5 name them.
pub const ColourSpace = enum(u8) {
    srgb,
    srgb_linear,
    display_p3,
    display_p3_linear,
    a98_rgb,
    prophoto_rgb,
    rec2020,
    xyz_d50,
    xyz_d65,
    lab,
    lch,
    oklab,
    oklch,
    hsl,
    hwb,
    device_cmyk,
    custom,
};

/// A computed colour: what is drawn, and the colour as CSS computes it.
pub const Colour = extern struct {
    /// What is drawn: sRGB, brought into its gamut, 0xAARRGGBB.
    argb: u32 = 0xFF000000,
    /// The components in `space`, and the alpha from 0 to 1.
    c: [3]f32 = .{ 0, 0, 0 },
    alpha: f32 = 1,
    space: ColourSpace = .srgb,
    /// The components that are `none`; bit 3 the alpha.
    none: u8 = 0,
    /// An sRGB colour CSS writes as `rgb()`.
    legacy: bool = true,
    /// `currentcolor`: `argb` is the element's `color`, and an element
    /// that inherits it takes its own. Since 1.29 also a `light-dark()`
    /// whose branch for the element's scheme is `currentcolor`, as
    /// Chrome computes it; and a border's colour an animation or a
    /// transition shows is never `current` (nor `via_current`): Chrome
    /// paints it in its colour.
    current: bool = false,
    /// Made from `currentcolor`: in `color-mix()`, a relative colour,
    /// `contrast-color()` or `alpha()`, at any depth, and in the branch
    /// of a `light-dark()` the element's scheme takes. `argb` is the
    /// colour worked out with the element's `color`, and an element
    /// that inherits it works it out with its own; Chrome shades a
    /// border of `inset`, `outset`, `groove` or `ridge` in it from the
    /// colour worked out with #EEEEEE instead (`Edges.border_three_d`).
    /// Since 1.29.
    via_current: bool = false,
    /// css.library's own name for a computed colour function that holds
    /// `currentcolor` (`color-mix()`, a relative colour, `contrast-color()`,
    /// `alpha()`), 0 for none: an element that inherits it works it out
    /// again with its own `color`. Programs leave it alone; two equal
    /// numbers other than 0 are one computed value, of the styles a
    /// cascade gave since it was last reset. A cascade numbers some
    /// hundreds of them; one past those is 0 - `via_current`, worked out
    /// once, and an element that inherits it takes the colour it is.
    /// Since 1.29.
    made: u32 = 0,
};

pub const LengthKind = enum(u8) {
    /// `px` only.
    length,
    /// `percent` only.
    percentage,
    /// Both: `calc(10% + 5px)` is `px` 5 and `percent` 10.
    both,
    /// A calculation of more than a sum (`expression`).
    expression,
};

/// A length, a percentage, or both. A percentage is of what the
/// property's percentages are of, which the layout knows.
pub const LengthPercentage = extern struct {
    px: f32 = 0,
    percent: f32 = 0,
    kind: LengthKind = .length,
    expression: ?*const Calc = null,

    /// The length, a percentage taken of `basis` (not for an
    /// expression, which `CalcValue` works out).
    pub fn of(lp: LengthPercentage, basis: f32) f32 {
        return lp.px + lp.percent * basis / 100;
    }
};

pub const SizeKind = enum(u8) {
    auto,
    /// `max-width: none`.
    none,
    length_percentage,
    min_content,
    max_content,
    fit_content,
    /// `fit-content(<length-percentage>)`.
    fit_content_of,
    stretch,
    /// `flex-basis: content`. Since 1.7.
    content,
};

/// A box's size or a margin: `auto` or a length-percentage, or one of
/// the intrinsic sizes.
pub const Size = extern struct {
    kind: SizeKind = .auto,
    value: LengthPercentage = .{},
};

pub const DisplayOutside = enum(u8) { block, @"inline", run_in };
pub const DisplayInside = enum(u8) { flow, flow_root, table, flex, grid, ruby, math };
/// A box's internal role. Of ruby's, css.library reads `ruby-text`
/// alone since 1.35, as Chrome 159 does: `ruby_base`,
/// `ruby_base_container` and `ruby_text_container` are no value of a
/// sheet's, kept for the layouts that give the roles themselves.
pub const DisplayInternal = enum(u8) {
    none,
    table_row_group,
    table_header_group,
    table_footer_group,
    table_row,
    table_cell,
    table_column_group,
    table_column,
    table_caption,
    ruby_base,
    ruby_text,
    ruby_base_container,
    ruby_text_container,
};
pub const DisplayBox = enum(u8) { normal, contents, none };

pub const Display = extern struct {
    outside: DisplayOutside = .@"inline",
    inside: DisplayInside = .flow,
    list_item: bool = false,
    internal: DisplayInternal = .none,
    box: DisplayBox = .normal,
};

pub const Generic = enum(u8) {
    none,
    serif,
    sans_serif,
    monospace,
    cursive,
    fantasy,
    system_ui,
    ui_serif,
    ui_sans_serif,
    ui_monospace,
    ui_rounded,
    math,
    emoji,
    fangsong,
};

pub const Family = extern struct {
    /// The family's name; for a generic family its keyword. CSS's
    /// initial `font-family`, Chrome's standard family, is named
    /// `-webkit-standard`, its `generic` `serif` (css.library 1.35).
    name: [*:0]const u8,
    generic: Generic = .none,
};

pub const FontStyleKind = enum(u8) { normal, italic, oblique };
pub const FontStyle = extern struct {
    kind: FontStyleKind = .normal,
    /// An oblique's angle in degrees (14 for `oblique` alone).
    angle: f32 = 0,
    /// The angle was written: `oblique 14deg` slants as `oblique` does,
    /// but is a value of its own.
    angle_given: bool = false,
};

pub const LineHeightKind = enum(u8) { normal, number, length };
pub const LineHeight = extern struct {
    kind: LineHeightKind = .normal,
    /// A number of the font's size, or pixels.
    value: f32 = 0,
};

pub const FontMetric = enum(u8) { ex_height, cap_height, ch_width, ic_width, ic_height };
pub const FontSizeAdjust = extern struct {
    kind: enum(u8) { none, number, from_font } = .none,
    metric: FontMetric = .ex_height,
    value: f32 = 0,
};

pub const AxisSetting = extern struct {
    tag: [4]u8,
    value: f32,
};

pub const Ligatures = packed struct(u16) {
    none: bool = false,
    common: bool = false,
    no_common: bool = false,
    discretionary: bool = false,
    no_discretionary: bool = false,
    historical: bool = false,
    no_historical: bool = false,
    contextual: bool = false,
    no_contextual: bool = false,
    _: u7 = 0,
};

pub const NumericVariant = packed struct(u16) {
    lining_nums: bool = false,
    oldstyle_nums: bool = false,
    proportional_nums: bool = false,
    tabular_nums: bool = false,
    diagonal_fractions: bool = false,
    stacked_fractions: bool = false,
    ordinal: bool = false,
    slashed_zero: bool = false,
    _: u8 = 0,
};

pub const EastAsianVariant = packed struct(u16) {
    jis78: bool = false,
    jis83: bool = false,
    jis90: bool = false,
    jis04: bool = false,
    simplified: bool = false,
    traditional: bool = false,
    full_width: bool = false,
    proportional_width: bool = false,
    ruby: bool = false,
    _: u7 = 0,
};

pub const VariantCaps = enum(u8) { normal, small_caps, all_small_caps, petite_caps, all_petite_caps, unicase, titling_caps };
pub const VariantPosition = enum(u8) { normal, sub, super };
pub const Synthesis = enum(u8) { auto, none };
pub const OnOff = enum(u8) { auto, normal, none };
/// `font-variant-emoji`: how an emoji with no variation selector of its
/// own is drawn - as its character asks (`normal`), as text, as a
/// picture in its own colours, or as Unicode has it by default
/// (`unicode`). Since 1.30.
pub const VariantEmoji = enum(u8) { normal, text, emoji, unicode };

/// The font group: inherited.
pub const Font = extern struct {
    families: [*]const Family,
    family_count: u32,
    /// In pixels, no more than 10000, as Blink keeps it (since 1.26).
    size: f32 = 16,
    weight: f32 = 400,
    style: FontStyle = .{},
    /// `font-width` as a percentage (100 normal).
    width: f32 = 100,
    line_height: LineHeight = .{},
    size_adjust: FontSizeAdjust = .{},
    /// `font-optical-sizing`: auto or none.
    optical_sizing: Synthesis = .auto,
    kerning: OnOff = .auto,
    synthesis_weight: Synthesis = .auto,
    synthesis_style: Synthesis = .auto,
    synthesis_small_caps: Synthesis = .auto,
    synthesis_position: Synthesis = .auto,
    variant_caps: VariantCaps = .normal,
    variant_position: VariantPosition = .normal,
    variant_ligatures: Ligatures = .{},
    variant_numeric: NumericVariant = .{},
    variant_east_asian: EastAsianVariant = .{},
    /// `font-variant-alternates` as written, null for `normal`.
    variant_alternates: ?[*:0]const u8 = null,
    variation_count: u32 = 0,
    variations: ?[*]const AxisSetting = null,
    /// How the size was given, for what an element that takes it takes
    /// when its family turns to `monospace` alone or from it: which of
    /// `xx-small` to `xxx-large` it is, 1 to 8 (0 for none), and whether
    /// it is in absolute units (`px`, `pt`, `vw` ...) or in proportion to
    /// a size that is. Since 1.4.
    size_keyword: u8 = 4,
    size_absolute: bool = false,
    /// The OpenType features the text is shaped with, in the order of
    /// their tags, each once: `font-feature-settings`, and the features
    /// `font-variant-alternates` names - through `@font-feature-values`
    /// for the families of `families` - (`FeatureSetting.alternate`),
    /// `font-feature-settings` winning. What `font-kerning` and the other
    /// `font-variant-*` ask for are their own fields; the program puts
    /// them before these. Since 1.12.
    feature_count: u32 = 0,
    features: ?[*]const FeatureSetting = null,
    /// `font-language-override`: an OpenType language system's tag as
    /// written, its spaces at the end left out ("TRK"); null for
    /// `normal`, the element's language. Since 1.12.
    language_override: ?[*:0]const u8 = null,
    /// `font-palette`, a `@font-palette-values` it names read. Since 1.12.
    palette: FontPalette = .{},
    /// `font-variant-emoji`. Since 1.30.
    variant_emoji: VariantEmoji = .normal,
    /// The script of the element's language, as FontMetrics.script has
    /// it: the language its text is shaped in (since 1.38). Read only
    /// from css.library 1.38 on: an older one leaves its struct's
    /// padding in its place.
    script: FontScript = .none,
};

/// An OpenType feature and its value: 1 on, 0 off, an alternate's number
/// above. Since 1.12.
pub const FeatureSetting = extern struct {
    tag: [4]u8,
    value: u32 = 1,
    /// From `font-variant-alternates` through `@font-feature-values` (or
    /// its `historical-forms`), not from `font-feature-settings`.
    alternate: bool = false,
};

/// `font-palette`. Since 1.12.
pub const FontPaletteKind = enum(u8) {
    /// The font's first palette.
    normal,
    /// The font's first palette for a light background, or a dark one,
    /// as its `CPAL` table marks them; the first where it marks none.
    light,
    dark,
    /// A palette `@font-palette-values` makes: `FontPalette`'s other
    /// fields.
    custom,
};

/// The palette `@font-palette-values`' `base-palette` starts from.
pub const PaletteBase = enum(u8) {
    /// None given: the font's first.
    first,
    light,
    dark,
    /// The palette `FontPalette.base` numbers, from 0.
    index,
};

/// A colour of a palette replaced (`override-colors`).
pub const PaletteColour = extern struct {
    index: u32,
    colour: Colour,
};

/// The palette a text's glyphs in colour are painted in. A `custom` one
/// is for the faces of its `families` alone; another face, and every
/// face where no rule has `name`, paints in its first palette, as with
/// `normal`. Since 1.12.
pub const FontPalette = extern struct {
    kind: FontPaletteKind = .normal,
    base_kind: PaletteBase = .first,
    base: u32 = 0,
    /// `custom`: the `<dashed-ident>` as written.
    name: ?[*:0]const u8 = null,
    /// The families of the rule's `font-family`.
    family_count: u32 = 0,
    families: ?[*]const [*:0]const u8 = null,
    /// `override-colors`, in the order written; a colour named twice
    /// takes the last.
    colour_count: u32 = 0,
    colours: ?[*]const PaletteColour = null,
};

pub const Direction = enum(u8) { ltr, rtl };
pub const WritingMode = enum(u8) { horizontal_tb, vertical_rl, vertical_lr, sideways_rl, sideways_lr };
/// `text-orientation`. Since 1.21 its old `sideways-right` is
/// `sideways`, and `-webkit-text-orientation`'s `vertical-right` is
/// `mixed`.
pub const TextOrientation = enum(u8) { mixed, upright, sideways };
/// `text-align`. Since 1.26 `-webkit-left`, `-webkit-right` and
/// `-webkit-center` keep their names as they compute, as Blink keeps
/// them: a line's content is put as by `left`, `right` and `center`,
/// and the blocks in the box are moved the same way, which the three
/// without the prefix do not do - an HTML `<center>`'s, a cell's of
/// MathML's `<mtd>`. A child inherits them as they are, and
/// `-webkit-match-parent` keeps them; an HTML `table`'s, its own or inherited,
/// is `start`, as Blink sets it back. Blink's `-webkit-match-parent` is
/// read as `match-parent` and its `-webkit-auto` as `start` (since
/// 1.26). `match_parent` is never a computed value. Since 1.32 a user
/// agent's sheet may say Blink's `-internal-center`, a header cell's
/// (HTML's `th`): `center` where the parent's is `start`, else the
/// parent's; it has no value of its own here, and no other sheet may
/// use it. Since 1.32 CSS Text 4's `match-parent` and `justify-all` are
/// not read - a declaration of either is dropped -, as Chrome 158 takes
/// neither: Blink's `-webkit-match-parent` is.
pub const TextAlign = enum(u8) { start, end, left, right, center, justify, match_parent, webkit_left, webkit_right, webkit_center };
/// `text-align-last`. Since 1.32 its `match-parent` is not read, as
/// Chrome 158 takes none: `match_parent` is never a computed value.
pub const TextAlignLast = enum(u8) { auto, start, end, left, right, center, justify, match_parent };
/// `math_auto`: a word of one letter set in mathematical italic, as
/// MathML's `<mi>` is.
pub const TextTransformKind = enum(u8) { none, capitalize, uppercase, lowercase, math_auto };
pub const TextTransform = extern struct {
    kind: TextTransformKind = .none,
    full_width: bool = false,
    full_size_kana: bool = false,
};
pub const TextIndent = extern struct {
    value: LengthPercentage = .{},
    hanging: bool = false,
    each_line: bool = false,
};
pub const WhiteSpaceCollapse = enum(u8) { collapse, preserve, preserve_breaks, preserve_spaces, break_spaces };
pub const TextWrapMode = enum(u8) { wrap, nowrap };
pub const TextWrapStyle = enum(u8) { auto, balance, stable, pretty };
pub const WordBreak = enum(u8) { normal, break_all, keep_all, manual, auto_phrase, break_word };
pub const OverflowWrap = enum(u8) { normal, break_word, anywhere };
pub const LineBreak = enum(u8) { auto, loose, normal, strict, anywhere };
pub const Hyphens = enum(u8) { none, manual, auto };
pub const TextRendering = enum(u8) { auto, optimizespeed, optimizelegibility, geometricprecision };
pub const Visibility = enum(u8) { visible, hidden, collapse };

pub const TabSize = extern struct {
    /// A number of spaces, or pixels.
    is_length: bool = false,
    value: f32 = 8,
};

pub const Spacing = extern struct {
    /// `letter-spacing: normal`.
    normal: bool = true,
    value: LengthPercentage = .{},
};

pub const UnderlinePosition = packed struct(u8) {
    from_font: bool = false,
    under: bool = false,
    left: bool = false,
    right: bool = false,
    _: u4 = 0,
};

pub const OffsetOrAuto = extern struct {
    auto: bool = true,
    value: LengthPercentage = .{},
};

/// `color-scheme`: the schemes an element's colours may be of - `light`
/// and `dark` among them when they are named - and `only`: no other may
/// be forced on it. `names` is the value as it computes: the schemes in
/// their order, a name CSS does not know and a repeat kept, `only` left
/// out, one space between; null for `normal`.
pub const ColorScheme = extern struct {
    light: bool = false,
    dark: bool = false,
    only: bool = false,
    names: ?[*:0]const u8 = null,
};

/// `match_parent`: auto's quotes, those of the parent's language rather
/// than the element's own.
pub const Quotes = extern struct {
    kind: enum(u8) { auto, none, match_parent, list } = .auto,
    /// Open and close quote of each level, one after the other.
    count: u32 = 0,
    strings: ?[*]const [*:0]const u8 = null,
};

/// `text-combine-upright` (CSS Writing Modes 3 §9.1): `all` sets the
/// text of an inline box across, as one upright unit in a column.
/// `-webkit-text-combine: horizontal` is `all`. Since 1.21.
pub const TextCombineUpright = enum(u8) { none, all };

/// `ruby-position` (CSS Ruby 1 §4.1): where a ruby's annotations go -
/// over or under the base (right or left of it in a column), or beside
/// each character (`inter-character`). `-webkit-ruby-position`'s
/// `before` and `after` are `over` and `under`. Since 1.21.
pub const RubyPosition = enum(u8) { over, under, inter_character };

/// `ruby-align` (CSS Ruby 1 §4.3): how a ruby's base and annotation
/// share the room the longer one leaves the other; the initial value
/// first. Since 1.21.
pub const RubyAlign = enum(u8) { space_around, start, center, space_between };

/// `ruby-overhang` (CSS Ruby 1 §4.4): whether an annotation wider than
/// its base hangs over the text beside the ruby - `auto`, as far as the
/// browser lets it - or only over white space - `spaces`. `none`, the
/// draft's older value, is read as `spaces`, as Chrome 159 reads it, so
/// a style is never given it; where one is, it is `spaces`. Since 1.36.
pub const RubyOverhang = enum(u8) { auto, none, spaces };

/// `text-spacing-trim` (CSS Text 4 §9.2), as Chrome 159 reads it: how
/// the blank half of fullwidth CJK punctuation - brackets, quotation
/// marks, the ideographic comma and full stop - is set. `normal` takes
/// it away between two such marks side by side (an opening one after
/// another, a closing one before another) and from a closing one at a
/// line's end that would not fit else; `space_first` from an opening
/// one at the start of a line as well, but the first line of a
/// paragraph and one after a forced break; `trim_start` from one at the
/// start of every line; `space_all` nowhere. Since 1.37.
pub const TextSpacingTrim = enum(u8) { normal, space_all, space_first, trim_start };

/// `text-justify` (CSS Text 3 §7.4), as Chrome 159 reads it: where a justified line widens - `auto` after its spaces and about its CJK characters, `none` nowhere, `inter_word` after its spaces only, `inter_character` between characters (`distribute` read as it). Inherited. Since 1.39.
pub const TextJustify = enum(u8) { auto, none, inter_word, inter_character };

/// `text-autospace` (CSS Text 4 §6.4): `normal` puts an eighth of the
/// ideographic advance (`ic`) between an ideograph (Han, kana) and a
/// letter or digit of another script next to it, as Blink's
/// `TextAutoSpace` does; the initial `no-autospace`, as Chrome 159 has it,
/// puts none. Since 1.43.
pub const TextAutospace = enum(u8) { no_autospace, normal };

/// `text-fit`: none, or a block's text grown or shrunk so that its lines
/// fill its width - `consistent` one scale for the block, set by its
/// longest line; `per-line` each line its own but the last; `per-line-all`
/// each line its own -, at most to `limit` percent of the font size (0 for
/// no limit). Since 1.43.
pub const TextFit = extern struct {
    kind: enum(u8) { none, grow, shrink } = .none,
    method: enum(u8) { consistent, per_line, per_line_all } = .consistent,
    limit: f32 = 0,
};

/// `text-box-trim` (CSS Inline 3 §4.1): which ends of a block container's
/// content are trimmed to `text-box-edge` - its first line's over edge, its
/// last line's under edge -, or an inline box's own. Since 1.41.
pub const TextBoxTrim = enum(u8) { none, trim_start, trim_end, trim_both };

/// `text-box-edge`'s over edge: the font's ascent (`text`), its cap height,
/// its x-height (`FontMetrics.cap_height`, `x_height`). Since 1.41.
pub const TextBoxOver = enum(u8) { text, cap, ex };

/// `text-box-edge`'s under edge: the font's descent (`text`) or its
/// alphabetic baseline. Since 1.41.
pub const TextBoxUnder = enum(u8) { text, alphabetic };

/// `text-box-edge` (CSS Inline 3 §4.2): `auto` - the line-fit edge, which is
/// `text` -, or the over and the under edge (one value `text` is both).
/// Since 1.41.
pub const TextBoxEdge = extern struct {
    auto: bool = true,
    over: TextBoxOver = .text,
    under: TextBoxUnder = .text,
};

/// `margin-trim` (CSS Box 4 §3): the ends of a box's content at which its
/// children's margins are trimmed to nothing - the first child's
/// block-start margin, the last's block-end margin, through children that
/// collapse through. Chrome 159 reads the block ends alone; the inline
/// bits are for a later Chrome. Since 1.43.
pub const MarginTrim = packed struct(u8) {
    block_start: bool = false,
    block_end: bool = false,
    inline_start: bool = false,
    inline_end: bool = false,
    _: u4 = 0,
};

/// `text-emphasis-style`'s shape (CSS Text Decoration 3 §3.1); `string`
/// for marks of a string's. Since 1.21.
pub const EmphasisShape = enum(u8) { none, dot, circle, double_circle, triangle, sesame, string };

/// `text-emphasis-style` as it computes: `filled` or `open` alone the
/// shape the element's writing mode gives it - `circle` across,
/// `sesame` in `vertical-rl` and `vertical-lr` -, a shape alone filled.
/// Since 1.21.
pub const EmphasisStyle = extern struct {
    shape: EmphasisShape = .none,
    /// `open`; filled where false.
    open: bool = false,
    /// `string`: the string as written.
    string: ?[*:0]const u8 = null,
};

/// `text-emphasis-position`: `auto`, or over or under with right or
/// left - in a column, the marks to the right or left of the line;
/// across, over or under it. The initial `over right` is every flag
/// false. Since 1.21.
pub const EmphasisPosition = packed struct(u8) {
    auto: bool = false,
    under: bool = false,
    left: bool = false,
    _: u5 = 0,
};

/// `hyphenate-limit-chars` (CSS Text 4 §7.1.3): the fewest characters a
/// word hyphenated has, and the fewest before and after a hyphen; 0 for
/// `auto` - the browser's own, 5, 2 and 2 -, a value left out as CSS
/// Text says: a missing third the second, a missing second `auto`.
/// Since 1.24.
pub const HyphenateLimitChars = extern struct {
    word: u16 = 0,
    before: u16 = 0,
    after: u16 = 0,
};

/// The text group: inherited.
pub const Text = extern struct {
    color: Colour = .{},
    direction: Direction = .ltr,
    writing_mode: WritingMode = .horizontal_tb,
    text_orientation: TextOrientation = .mixed,
    text_align: TextAlign = .start,
    text_align_last: TextAlignLast = .auto,
    text_transform: TextTransform = .{},
    text_indent: TextIndent = .{},
    letter_spacing: Spacing = .{},
    word_spacing: LengthPercentage = .{},
    white_space_collapse: WhiteSpaceCollapse = .collapse,
    text_wrap_mode: TextWrapMode = .wrap,
    text_wrap_style: TextWrapStyle = .auto,
    tab_size: TabSize = .{},
    word_break: WordBreak = .normal,
    overflow_wrap: OverflowWrap = .normal,
    line_break: LineBreak = .auto,
    hyphens: Hyphens = .manual,
    /// `hyphenate-character`; null for auto.
    hyphenate_character: ?[*:0]const u8 = null,
    text_rendering: TextRendering = .auto,
    text_underline_position: UnderlinePosition = .{},
    text_underline_offset: OffsetOrAuto = .{},
    text_decoration_skip_ink: enum(u8) { auto, none, all } = .auto,
    visibility: Visibility = .visible,
    color_scheme: ColorScheme = .{},
    quotes: Quotes = .{},
    /// `text-combine-upright`. Since 1.21.
    text_combine_upright: TextCombineUpright = .none,
    /// `ruby-position`. Since 1.21.
    ruby_position: RubyPosition = .over,
    /// `ruby-align`. Since 1.21.
    ruby_align: RubyAlign = .space_around,
    /// `ruby-overhang`. Since 1.36.
    ruby_overhang: RubyOverhang = .auto,
    /// `text-emphasis-style`. Since 1.21.
    text_emphasis_style: EmphasisStyle = .{},
    /// `text-emphasis-color`, `currentcolor` at first. Since 1.21.
    text_emphasis_colour: Colour = .{ .current = true },
    /// `text-emphasis-position`. Since 1.21.
    text_emphasis_position: EmphasisPosition = .{},
    /// `hyphenate-limit-chars`. Since 1.24.
    hyphenate_limit_chars: HyphenateLimitChars = .{},
    /// `math-depth`, as it computes: an integer, its parent's with
    /// `auto-add` (one more where the parent's `math-style` is
    /// `compact`) or `add()` added, within -32768 to 32767 as Blink
    /// keeps it. A `font-size` of `math` scales the parent's size by it
    /// (`FontMetrics.script_scale_down`). Since 1.26.
    math_depth: i32 = 0,
    /// `math-style`. Since 1.26.
    math_style: MathStyle = .normal,
    /// `math-shift`. Since 1.26.
    math_shift: MathShift = .normal,
    /// `text-spacing-trim`. Since 1.37, in what was the struct's
    /// padding: before it, a value past the enum's is to be read as
    /// `normal`.
    text_spacing_trim: TextSpacingTrim = .normal,
    /// `text-justify`. Since 1.39, in the struct's last byte of
    /// padding: before it, 0 there - `auto` - or what was left in it;
    /// a reader checks the library's revision.
    text_justify: TextJustify = .auto,
    /// `text-box-edge`. Since 1.41.
    text_box_edge: TextBoxEdge = .{},
    /// `text-autospace`. Since 1.43.
    text_autospace: TextAutospace = .no_autospace,
    /// `text-fit`. Since 1.43.
    text_fit: TextFit = .{},
    /// `-webkit-text-security`. Inherited. Since 1.44.
    text_security: TextSecurity = .none,
};

/// `-webkit-text-security` (Blink's): the text drawn as it is, or each
/// character as a disc, a circle or a square - a password field's look.
/// Since 1.44.
pub const TextSecurity = enum(u8) { none, disc, circle, square };

/// `math-style`: a formula set as in a display, or `compact` - as in a
/// line, its fractions' and limits' parts smaller and closer. Since 1.26.
pub const MathStyle = enum(u8) { normal, compact };

/// `math-shift`: how high a superscript is raised - `compact` as under a
/// radical's or a fraction's bar, lower. Since 1.26.
pub const MathShift = enum(u8) { normal, compact };

pub const BoxSizing = enum(u8) { content_box, border_box };
pub const Overflow = enum(u8) { visible, hidden, clip, scroll, auto };
pub const UnicodeBidi = enum(u8) { normal, embed, isolate, bidi_override, isolate_override, plaintext };
/// `align-content`. Since 1.27 `flow-start` and `flow-end` as
/// `AlignKind` has them; and `last baseline` is not read there, as
/// Chrome 158 does not read it (`last_baseline` is no longer a
/// computed value).
pub const AlignContent = enum(u8) { normal, start, end, center, flex_start, flex_end, baseline, first_baseline, last_baseline, space_between, space_around, space_evenly, stretch, flow_start, flow_end };
pub const BlendMode = enum(u8) { normal, multiply, screen, overlay, darken, lighten, color_dodge, color_burn, hard_light, soft_light, difference, exclusion, hue, saturation, color, luminosity, plus_darker, plus_lighter };
pub const Isolation = enum(u8) { auto, isolate };

pub const VerticalAlignKind = enum(u8) { baseline, sub, super, text_top, text_bottom, middle, top, bottom, length };
pub const VerticalAlign = extern struct {
    kind: VerticalAlignKind = .baseline,
    value: LengthPercentage = .{},
};

pub const AspectRatio = extern struct {
    auto: bool = true,
    /// Width over height; zero when none is given.
    width: f32 = 0,
    height: f32 = 0,
};

pub const DecorationLine = packed struct(u8) {
    underline: bool = false,
    overline: bool = false,
    line_through: bool = false,
    blink: bool = false,
    spelling_error: bool = false,
    grammar_error: bool = false,
    _: u2 = 0,
};
pub const DecorationStyle = enum(u8) { solid, double, dotted, dashed, wavy };
pub const DecorationThickness = extern struct {
    kind: enum(u8) { auto, from_font, length } = .auto,
    value: LengthPercentage = .{},
};

/// `text-decoration-inset`: how far in from each end of a decorating box's
/// piece its lines start and end - the start's, then the end's (one value
/// both), negative out, a percentage of the piece's length; `auto` the
/// amount Chrome takes so that neighbours' lines do not touch. Since 1.43.
pub const DecorationInset = extern struct {
    auto: bool = false,
    start: LengthPercentage = .{},
    end: LengthPercentage = .{},
};

pub const TransformOrigin = extern struct {
    x: LengthPercentage = .{ .percent = 50, .kind = .percentage },
    y: LengthPercentage = .{ .percent = 50, .kind = .percentage },
    z: f32 = 0,
};

/// A transform function as it computes (1.2), the one of each kind
/// standing for its `X` and `Y` forms: `translateX(5px)` is a `translate`
/// of 5 pixels and 0, `scaleY(2)` a `scale` of 1 and 2, `skewX(10deg)` a
/// `skew` of 10 and 0 degrees. Since 1.20 the three dimensional ones too,
/// each standing for its `X`, `Y` and `Z` forms likewise:
/// `rotateY(30deg)` is a `rotate3d` about `0 1 0`, `rotateZ()` one about
/// `0 0 1`, `translateZ(5px)` a `translate3d` of 0, 0 and 5 pixels,
/// `scaleZ(2)` a `scale3d` of 1, 1 and 2. A kind a caller does not know
/// - one that a later revision adds - is to be passed by.
pub const TransformKind = enum(u8) {
    matrix,
    translate,
    scale,
    rotate,
    skew,
    matrix3d,
    translate3d,
    scale3d,
    rotate3d,
    perspective,
    _,
};
pub const Transform = extern struct {
    kind: TransformKind,
    /// A translation's two lengths across and down; a percentage is of
    /// the size of the box it is the transform of, which the layout
    /// knows.
    x: LengthPercentage = .{},
    y: LengthPercentage = .{},
    /// The numbers: a matrix's `a b c d e f`, a scale's two factors, a
    /// rotation's angle, a skew's two angles; since 1.20 `matrix3d()`'s
    /// sixteen as written (column by column), a `translate3d`'s depth in
    /// pixels (`x` and `y` its other two), a `scale3d`'s three factors, a
    /// `rotate3d`'s axis - three numbers, as written - and its angle, and
    /// `perspective()`'s length in pixels, infinite for `none`. Angles in
    /// degrees, and the numbers a kind does not use 0.
    values: [16]f32 = @splat(0),
};

pub const FilterKind = enum(u8) { url, blur, brightness, contrast, drop_shadow, grayscale, hue_rotate, invert, opacity, saturate, sepia };
pub const Filter = extern struct {
    kind: FilterKind,
    /// The amount (a number, 1 for 100%), the blur's radius in pixels,
    /// or the angle in degrees.
    amount: f32 = 0,
    /// A drop shadow's offset, blur and colour.
    x: f32 = 0,
    y: f32 = 0,
    blur: f32 = 0,
    colour: Colour = .{ .current = true },
    /// A filter's address.
    url: ?[*:0]const u8 = null,
    /// Since 1.49: the address of the sheet `url` was written in,
    /// what it is read against; null for the document's (a `style`
    /// attribute, a sheet given no address), as `Image.base`. A
    /// css.library before 1.49 ends the struct before it: its lists
    /// are of 64-byte filters.
    base: ?[*:0]const u8 = null,
};

/// The box group: what lays a box out and paints it whole; not inherited.
pub const Box = extern struct {
    display: Display = .{},
    box_sizing: BoxSizing = .content_box,
    width: Size = .{},
    height: Size = .{},
    min_width: Size = .{},
    min_height: Size = .{},
    max_width: Size = .{ .kind = .none },
    max_height: Size = .{ .kind = .none },
    aspect_ratio: AspectRatio = .{},
    zoom: f32 = 1,
    align_content: AlignContent = .normal,
    /// The element's effective zoom: its `zoom` times its parent's on up
    /// to the root, 1 for an SVG element in an `<svg>`; the style's
    /// lengths are multiplied by it. Since css.library 1.37, in what was
    /// the struct's padding.
    effective_zoom: f32 = 1,
    vertical_align: VerticalAlign = .{},
    overflow_x: Overflow = .visible,
    overflow_y: Overflow = .visible,
    opacity: f32 = 1,
    unicode_bidi: UnicodeBidi = .normal,
    isolation: Isolation = .auto,
    mix_blend_mode: BlendMode = .normal,
    text_decoration_line: DecorationLine = .{},
    text_decoration_style: DecorationStyle = .solid,
    text_decoration_color: Colour = .{ .current = true },
    text_decoration_thickness: DecorationThickness = .{},
    transform_origin: TransformOrigin = .{},
    filter_count: u32 = 0,
    filters: ?[*]const Filter = null,
    /// `clip-path` and `mask-image` as an address; null for none.
    clip_path: ?[*:0]const u8 = null,
    mask_image: ?[*:0]const u8 = null,
    mask_type: enum(u8) { luminance, alpha } = .luminance,
    /// `view-transition-name`; null for none.
    view_transition_name: ?[*:0]const u8 = null,
    /// `view-transition-class`, its names one space apart; null for none.
    view_transition_class: ?[*:0]const u8 = null,
    /// `transform`, its functions in their order; none for `none` (1.2).
    transform_count: u32 = 0,
    transforms: ?[*]const Transform = null,
    /// `text-decoration-inset`. Not inherited. Since 1.43.
    text_decoration_inset: DecorationInset = .{},
    /// Since 1.49: the address of the sheet the `clip-path` of
    /// `clip_path` (and `Effects.clip_path.url`) was written in, what it
    /// is read against; null for the document's (a `style` attribute, a
    /// sheet given no address, an inherited one), as `Image.base`. Here
    /// and not in `ClipPath`, whose size the effects group's later
    /// fields' places depend on. A css.library before 1.49 ends the
    /// struct before it.
    clip_path_base: ?[*:0]const u8 = null,
};

pub const BorderStyle = enum(u8) { none, hidden, dotted, dashed, solid, double, groove, ridge, inset, outset };

pub const Radius = extern struct {
    horizontal: LengthPercentage = .{},
    vertical: LengthPercentage = .{},
};

/// The margins, paddings and borders, top, right, bottom, left (corners
/// top left, top right, bottom right, bottom left); not inherited.
pub const Edges = extern struct {
    margin: [4]Size = .{ .{ .kind = .length_percentage }, .{ .kind = .length_percentage }, .{ .kind = .length_percentage }, .{ .kind = .length_percentage } },
    padding: [4]LengthPercentage = .{ .{}, .{}, .{}, .{} },
    /// In pixels, 0 where the style is none or hidden.
    border_width: [4]f32 = .{ 0, 0, 0, 0 },
    border_style: [4]BorderStyle = .{ .none, .none, .none, .none },
    border_color: [4]Colour = .{ .{ .current = true }, .{ .current = true }, .{ .current = true }, .{ .current = true } },
    radius: [4]Radius = .{ .{}, .{}, .{}, .{} },
    /// Each side's colour worked out with #EEEEEE put in for
    /// `currentcolor` (0xAARRGGBB): what Chrome shades a box's `inset`,
    /// `outset`, `groove` or `ridge` border from, outside tables.
    /// Meaningful where the side's colour is `current` or `via_current`.
    /// Since 1.29.
    border_three_d: [4]u32 = .{ 0xFFEEEEEE, 0xFFEEEEEE, 0xFFEEEEEE, 0xFFEEEEEE },
    /// `corner-top-left-shape` and the other three, in `radius`'s order, as
    /// `superellipse()`'s parameter (CSS Borders 4 §5.3): 1 `round`, 2
    /// `squircle`, 0 `bevel`, -1 `scoop`, +infinity `square`, -infinity
    /// `notch`. A corner without a radius is square whatever its shape.
    /// Not inherited. Since 1.43.
    corner_shape: [4]f32 = .{ 1, 1, 1, 1 },
};

/// Where a box is put; not inherited. `position` and `z-index` come with
/// row 6.
pub const Position = extern struct {
    /// `top`, `right`, `bottom`, `left`: auto or a length-percentage.
    inset: [4]Size = .{ .{}, .{}, .{}, .{} },
    /// `anchor-name`: the names its box is an anchor by. Since 1.42.
    anchor_name: AnchorNames = .{},
    /// `position-anchor`. Since 1.42.
    position_anchor: PositionAnchor = .{},
    /// `anchor-scope`: the names its subtree's anchors are limited to.
    /// Since 1.42.
    anchor_scope: AnchorScope = .{},
    /// `position-area`. Since 1.42.
    position_area: PositionArea = .{},
    /// `position-visibility`. Since 1.42.
    position_visibility: PositionVisibility = .{},
    /// What `anchor()` and `anchor-size()` reach in its other fields: a bit
    /// per side of `inset` (`1 << side`), and for `anchor-size()` in a
    /// size or margin `CSS_ANCHORED_SIZE`/`CSS_ANCHORED_MARGIN`. 0 where
    /// none does: the layout then needs no anchor to lay the box out.
    /// Since 1.42.
    anchored: u8 = 0,
    /// How many options `position-try-fallbacks` gives - 0 for `none` -,
    /// which `StylePositionTry` answers the styles of. Since 1.42.
    try_count: u32 = 0,
    /// `position-try-order`. Since 1.42.
    try_order: PositionTryOrder = .normal,
};

/// A background layer's picture (1.6): its address as written, read
/// against `base` - the address of the style sheet it was written in -
/// or, where that is null, against the document's (a `style` attribute,
/// a presentational hint, a sheet given no address); `url` null for
/// `none`.
pub const BackgroundImage = extern struct {
    url: ?[*:0]const u8 = null,
    base: ?[*:0]const u8 = null,
};

pub const BackgroundSizeKind = enum(u8) { size, cover, contain };

/// `background-size` (1.6): a width and a height, each `auto` or a
/// length-percentage (`Size`'s `auto` and `length_percentage`), or
/// `cover` or `contain`.
pub const BackgroundSize = extern struct {
    kind: BackgroundSizeKind = .size,
    width: Size = .{},
    height: Size = .{},
};

pub const Repeat = enum(u8) { repeat, space, round, no_repeat };

/// `background-repeat` (1.6), across and down: `repeat-x` is repeat and
/// no-repeat.
pub const BackgroundRepeat = extern struct {
    x: Repeat = .repeat,
    y: Repeat = .repeat,
};

pub const Attachment = enum(u8) { scroll, fixed, local };

/// One of an element's boxes: what `background-origin` and
/// `background-clip` name (1.6).
pub const VisualBox = enum(u8) { border_box, padding_box, content_box };

/// What a box is painted with; not inherited. Since 1.6 its pictures:
/// each list holds its longhand's items as written - the layers are as
/// many as `background-image` has, the first on top, and a list with
/// fewer items is taken again from its first (CSS Backgrounds 3 §2.1)
/// -; a count of 0 is the initial value alone: none, 0% 0%, auto,
/// repeat, scroll, padding-box, border-box.
pub const Background = extern struct {
    color: Colour = .{ .argb = 0, .alpha = 0 },
    image_count: u32 = 0,
    images: ?[*]const BackgroundImage = null,
    /// `background-position-x` and `-y`: each an offset from the left
    /// or the top, a percentage of the room the picture leaves.
    position_x_count: u32 = 0,
    positions_x: ?[*]const LengthPercentage = null,
    position_y_count: u32 = 0,
    positions_y: ?[*]const LengthPercentage = null,
    size_count: u32 = 0,
    sizes: ?[*]const BackgroundSize = null,
    repeat_count: u32 = 0,
    repeats: ?[*]const BackgroundRepeat = null,
    attachment_count: u32 = 0,
    attachments: ?[*]const Attachment = null,
    origin_count: u32 = 0,
    origins: ?[*]const VisualBox = null,
    clip_count: u32 = 0,
    clips: ?[*]const VisualBox = null,
};

pub const PaintKind = enum(u8) { none, colour, url, context_fill, context_stroke };
pub const Paint = extern struct {
    kind: PaintKind = .none,
    colour: Colour = .{},
    url: ?[*:0]const u8 = null,
    /// What is painted when a url names nothing: with no fallback given,
    /// nothing, as with `none` written; or `colour`.
    fallback: enum(u8) { not_given, none, colour } = .not_given,
};

pub const FillRule = enum(u8) { nonzero, evenodd };
pub const LineCap = enum(u8) { butt, round, square };
pub const LineJoin = enum(u8) { miter, miter_clip, round, bevel, arcs };
pub const TextAnchor = enum(u8) { start, middle, end };
pub const DominantBaseline = enum(u8) { auto, text_bottom, alphabetic, ideographic, middle, central, mathematical, hanging, text_top };
pub const ColorInterpolation = enum(u8) { auto, srgb, linearrgb };
pub const ShapeRendering = enum(u8) { auto, optimizespeed, crispedges, geometricprecision };
pub const ImageRendering = enum(u8) { auto, smooth, high_quality, pixelated, crisp_edges, optimizespeed, optimizequality };
pub const PaintOrderPart = enum(u8) { fill, stroke, markers };

/// SVG's painting: inherited.
pub const Painting = extern struct {
    fill: Paint = .{ .kind = .colour },
    fill_opacity: f32 = 1,
    fill_rule: FillRule = .nonzero,
    stroke: Paint = .{},
    stroke_width: LengthPercentage = .{ .px = 1 },
    stroke_opacity: f32 = 1,
    stroke_linecap: LineCap = .butt,
    stroke_linejoin: LineJoin = .miter,
    stroke_miterlimit: f32 = 4,
    dash_count: u32 = 0,
    stroke_dasharray: ?[*]const LengthPercentage = null,
    stroke_dashoffset: LengthPercentage = .{},
    marker_start: ?[*:0]const u8 = null,
    marker_mid: ?[*:0]const u8 = null,
    marker_end: ?[*:0]const u8 = null,
    paint_order: [3]PaintOrderPart = .{ .fill, .stroke, .markers },
    /// `paint-order: normal`, the order above the usual one; false when
    /// the parts were written, which may give that order too (`fill`).
    paint_order_normal: bool = true,
    text_anchor: TextAnchor = .start,
    dominant_baseline: DominantBaseline = .auto,
    color_interpolation: ColorInterpolation = .srgb,
    color_interpolation_filters: ColorInterpolation = .linearrgb,
    shape_rendering: ShapeRendering = .auto,
    image_rendering: ImageRendering = .auto,
    clip_rule: FillRule = .nonzero,
};

/// `hanging` since 1.2: SVG 1.1's.
pub const AlignmentBaseline = enum(u8) { baseline, text_bottom, alphabetic, ideographic, middle, central, mathematical, text_top, hanging };
pub const BaselineShiftKind = enum(u8) { length, sub, super, top, center, bottom };

/// SVG's properties of one element: not inherited.
pub const Shape = extern struct {
    stop_color: Colour = .{},
    stop_opacity: f32 = 1,
    flood_color: Colour = .{},
    flood_opacity: f32 = 1,
    lighting_color: Colour = .{ .argb = 0xFFFFFFFF, .c = .{ 1, 1, 1 } },
    alignment_baseline: AlignmentBaseline = .baseline,
    baseline_shift: BaselineShiftKind = .length,
    baseline_shift_value: LengthPercentage = .{},
    vector_effect: enum(u8) { none, non_scaling_stroke } = .none,
    /// SVG 2's geometry properties (since 1.49): not inherited, initial 0 (`auto` for rx/ry), percentages of the
    /// viewport's width (x, cx, rx), height (y, cy, ry) or normalized diagonal (r) - the caller's to resolve.
    /// Lengths in CSS pixels, zoomed as the element's other lengths are. A shape's attributes - `x` and `y` of a
    /// `rect`, an `image`, a `foreignObject`, an `svg` and a `use`; `cx`, `cy` and `r` of a `circle`; `cx`, `cy`,
    /// `rx` and `ry` of an `ellipse`; `rx` and `ry` of a `rect`; `d` of a `path` - are their presentation hints.
    x: LengthPercentage = .{},
    y: LengthPercentage = .{},
    cx: LengthPercentage = .{},
    cy: LengthPercentage = .{},
    r: LengthPercentage = .{},
    rx: LengthPercentage = .{},
    ry: LengthPercentage = .{},
    rx_auto: bool = true,
    ry_auto: bool = true,
    /// `d`: `path()`'s data as written, null for `none`.
    d: ?[*:0]const u8 = null,
};

pub const ListStyleType = extern struct {
    kind: enum(u8) { none, counter_style, string } = .counter_style,
    /// The counter style's name (`disc`, `decimal` ...), or the string.
    name: [*:0]const u8,
};

/// Lists: inherited.
pub const List = extern struct {
    list_style_type: ListStyleType,
    list_style_position: enum(u8) { outside, inside } = .outside,
    /// An address; null for none.
    list_style_image: ?[*:0]const u8 = null,
};

pub const Counter = extern struct {
    name: [*:0]const u8,
    value: i32,
    /// `reversed()` in counter-reset, its value then counted down from
    /// the items when not given.
    reversed: bool = false,
    value_given: bool = true,
};

pub const ContentKind = enum(u8) { string, url, counter, counters, attr, open_quote, close_quote, no_open_quote, no_close_quote };
pub const ContentItem = extern struct {
    kind: ContentKind,
    /// The string, the address, the counter's name, or the attribute's.
    text: [*:0]const u8 = "",
    /// `counters()`'s string between the levels.
    separator: [*:0]const u8 = "",
    /// The counter style's name.
    style: [*:0]const u8 = "decimal",
};

/// What a box is made of beyond its element: not inherited.
pub const Generated = extern struct {
    content: enum(u8) { normal, none, list } = .normal,
    content_count: u32 = 0,
    content_items: ?[*]const ContentItem = null,
    /// The alternative text after `/`, null when none.
    content_alt: ?[*:0]const u8 = null,
    reset_count: u32 = 0,
    counter_reset: ?[*]const Counter = null,
    increment_count: u32 = 0,
    counter_increment: ?[*]const Counter = null,
    set_count: u32 = 0,
    counter_set: ?[*]const Counter = null,
};

/// A custom property's computed value.
pub const CustomProperty = extern struct {
    /// Its name, the two dashes and all.
    name: [*:0]const u8,
    /// Its value as text: as written, its `var()`s put in and the white
    /// space at its ends left off - a registered property's (`@property`)
    /// as its syntax computes it, each length in pixels, each angle,
    /// time and resolution in its canonical unit, a number worked out, a
    /// colour as CSS Color 4 writes a computed one (since 1.29
    /// `currentcolor` and a colour made from it kept as Chrome keeps
    /// them: `color-mix(in srgb, currentcolor, rgb(255, 0, 0))`).
    value: [*:0]const u8,
};

/// The custom properties of an element: those it declares, those it
/// inherits, and the initial value of each registered one it has no
/// other value of; in the order of their names' bytes. One whose value
/// is invalid at computed-value time - a `var()` cycle, a `var()` of
/// nothing without a fallback - is not among them, unless it is
/// registered: it then has its inherited or its initial value.
pub const Custom = extern struct {
    count: u32 = 0,
    properties: ?[*]const CustomProperty = null,
};

// --- the layout (1.7) ---------------------------------------------------------------

/// `position` (CSS Position 3). Since 1.7.
pub const PositionScheme = enum(u8) { static, relative, absolute, sticky, fixed };
/// `float` and `clear` (CSS 2.1 §9.5, CSS Logical 1's sides): a logical
/// side is kept as written; the element's direction makes it left or
/// right. Since 1.7.
pub const Float = enum(u8) { none, left, right, inline_start, inline_end };
pub const Clear = enum(u8) { none, left, right, both, inline_start, inline_end };
/// The tables' properties (CSS 2.1 §17). Since 1.7.
pub const TableLayout = enum(u8) { auto, fixed };
pub const BorderCollapse = enum(u8) { separate, collapse };
pub const CaptionSide = enum(u8) { top, bottom };
pub const EmptyCells = enum(u8) { show, hide };
/// Flex boxes (CSS Flexbox 1). Since 1.7.
pub const FlexDirection = enum(u8) { row, row_reverse, column, column_reverse };
pub const FlexWrap = enum(u8) { nowrap, wrap, wrap_reverse };

/// A value of `justify-content`, `align-items`, `align-self`,
/// `justify-items` or `justify-self` (CSS Box Alignment 3). Since 1.7.
/// Since 1.27 `flow-start` and `flow-end` keep their names as they
/// compute, as Chrome keeps them: laid out as `flex-start` and
/// `flex-end`. Chrome 158's getComputedStyle writes both `flex-start`
/// and `flow-start` as `flow-start` (`flex-end` and `flow-end` as
/// `flow-end`); they are different values all the same - a transition
/// runs from one to the other. Before 1.27 `flow-start` and
/// `flow-end` were read as `flex_start` and `flex_end`.
pub const AlignKind = enum(u8) { auto, normal, stretch, baseline, last_baseline, space_between, space_around, space_evenly, center, start, end, self_start, self_end, flex_start, flex_end, left, right, anchor_center, legacy, flow_start, flow_end };
pub const OverflowPosition = enum(u8) { none, safe, unsafe };
pub const Alignment = extern struct {
    kind: AlignKind = .normal,
    /// `safe` or `unsafe` before a position; none where neither is
    /// written.
    overflow: OverflowPosition = .none,
    /// `justify-items: legacy left` (right, center): the position in
    /// `kind`, this set; `legacy` alone is the kind legacy.
    legacy: bool = false,
};

/// `row-gap` and `column-gap`: `normal`, or a length-percentage.
pub const Gap = extern struct {
    normal: bool = true,
    value: LengthPercentage = .{},
};

/// One edge's `text-overflow`: clipped, an ellipsis, or a string of its
/// own.
pub const TextOverflowKind = enum(u8) { clip, ellipsis, string };
pub const TextOverflow = extern struct {
    kind: TextOverflowKind = .clip,
    string: ?[*:0]const u8 = null,
};

/// `block-ellipsis` (CSS Overflow 4): what ends the last line `line-clamp`
/// keeps.
pub const BlockEllipsisKind = enum(u8) { no_ellipsis, ellipsis, string };
pub const BlockEllipsis = extern struct {
    kind: BlockEllipsisKind = .no_ellipsis,
    string: ?[*:0]const u8 = null,
};
/// `continue`: `collapse` and `-webkit-legacy` clamp the lines.
pub const Continue = enum(u8) { normal, discard, collapse, webkit_legacy };

/// `will-change`: what the names it holds bring before they are set - a
/// stacking context, a containing block for the boxes positioned inside
/// it -, and the two words of its own; `names` as written, one comma and
/// space apart, null for auto.
pub const WillChange = extern struct {
    scroll_position: bool = false,
    contents: bool = false,
    /// A name whose property, set otherwise than initially, would make
    /// the box a stacking context (`opacity`, `transform` ...).
    stacking: bool = false,
    /// One that would make it the containing block of the boxes
    /// positioned fixed inside it (`transform`, `filter` ...).
    fixed_container: bool = false,
    /// One that would make it the containing block of those positioned
    /// absolutely (`position`, and those of `fixed_container`).
    absolute_container: bool = false,
    names: ?[*:0]const u8 = null,
};

pub const ScrollbarWidth = enum(u8) { auto, thin, none };
pub const ScrollbarGutter = extern struct {
    stable: bool = false,
    both_edges: bool = false,
};

/// `pointer-events` (CSS UI 4, SVG 2): which parts of a box take the
/// pointer.
pub const PointerEvents = enum(u8) { auto, none, visiblepainted, visiblefill, visiblestroke, visible, painted, fill, stroke, all, bounding_box };

/// The box a basic shape is laid on (CSS Shapes 1's `<shape-box>`).
pub const ShapeBox = enum(u8) { margin_box, border_box, padding_box, content_box };
pub const ShapeKind = enum(u8) { none, box, inset, circle, ellipse, polygon, path, shape, image };
/// A radius of `circle()` or `ellipse()`: a length-percentage, or a side
/// of the reference box.
pub const ShapeRadius = enum(u8) { length, closest_side, farthest_side, closest_corner, farthest_corner };

/// A command of `shape()` (CSS Shapes 2): its point `to` the reference
/// box's corner or `by` the last point, its control points, an arc's
/// radii and turns.
pub const ShapeVerb = enum(u8) { move, line, hline, vline, curve, smooth, arc, close };
/// What a relative control point of `curve` or `smooth` is taken
/// `from`: the segment's start (the default for `by`), its end, or the
/// box's corner.
pub const ShapeAnchor = enum(u8) { start, end, origin };
pub const ShapeCommand = extern struct {
    verb: ShapeVerb,
    by: bool = false,
    /// The end point (x, y); `hline` and `vline` the one coordinate in
    /// [0].
    point: [2]LengthPercentage = .{ .{}, .{} },
    /// `curve`'s one or two control points, `smooth`'s one: x and y each.
    control_count: u8 = 0,
    control_anchor: [2]ShapeAnchor = .{ .start, .start },
    /// Each control point given as a `<position>` (to the box's corner),
    /// not relative.
    control_absolute: [2]bool = .{ false, false },
    control: [4]LengthPercentage = .{ .{}, .{}, .{}, .{} },
    /// `arc`'s radii (one given: both alike), sweep, size and rotation in
    /// degrees.
    radius: [2]LengthPercentage = .{ .{}, .{} },
    clockwise: bool = false,
    large: bool = false,
    /// `arc`'s two radii written, alike or not. Since 1.9, in what was
    /// padding: a command's size is what it was.
    radius_two: bool = false,
    rotate: f32 = 0,
};

/// `shape-outside`: none, a reference box alone, a basic shape on one,
/// or a picture whose alpha makes the shape.
pub const ShapeOutside = extern struct {
    kind: ShapeKind = .none,
    /// The reference box; `margin-box` where none is written.
    box: ShapeBox = .margin_box,
    box_given: bool = false,
    fill_rule: FillRule = .nonzero,
    /// `inset()` (and `rect()` and `xywh()`, which compute to it): top,
    /// right, bottom, left. `circle()`: the radius in [0]; `ellipse()`:
    /// the two radii in [0] and [1]; `polygon()`: the radius its corners
    /// are rounded by (`round`) in [0].
    lengths: [4]LengthPercentage = .{ .{}, .{}, .{}, .{} },
    radius: [2]ShapeRadius = .{ .closest_side, .closest_side },
    /// `circle()` and `ellipse()`: the centre, from the box's top left
    /// corner; written with `at` or not.
    at: [2]LengthPercentage = .{ .{ .percent = 50, .kind = .percentage }, .{ .percent = 50, .kind = .percentage } },
    at_given: bool = false,
    /// `inset()`'s rounded corners, top left first.
    round: [4]Radius = .{ .{}, .{}, .{}, .{} },
    round_given: bool = false,
    /// `polygon()`: the points, an x and a y each; `shape()`: where it
    /// starts, in the first two.
    point_count: u32 = 0,
    points: ?[*]const LengthPercentage = null,
    /// `path()`: its data as written.
    path: ?[*:0]const u8 = null,
    command_count: u32 = 0,
    commands: ?[*]const ShapeCommand = null,
    /// The picture.
    image: BackgroundImage = .{},
};

/// `baseline-source` (CSS Inline 3 §3.4): which baseline an inline-level
/// box is aligned by - `auto` its last for an inline block, its first
/// else. Since 1.41.
pub const BaselineSource = enum(u8) { auto, first, last };
/// `frame-sizing` (CSS Sizing 4's responsive iframes; `Layout.
/// frame_sizing`, since 1.45): `auto` sizes an iframe as a replaced
/// element of 300 by 150; the others take its natural width, height,
/// block size or inline size from its document's content - the block
/// and inline sizes as the iframe's own writing mode turns them.
pub const FrameSizing = enum(u8) { auto, content_width, content_height, content_block_size, content_inline_size };

/// `initial-letter` (CSS Inline 3 §7.2) on a `::first-letter` - the
/// only box Chrome 159 makes an initial letter of -: `normal` (`size`
/// 0), or how many lines tall the letter is and how many it sinks -
/// `sink` as given, the size's whole part for `drop` (or none given), 1
/// for `raise`; the keyword kept as written, `given` where the sink was
/// a number (`3 3` is written back so, not `3`). Since 1.42.
pub const InitialLetter = extern struct {
    size: f32 = 0,
    sink: u32 = 0,
    sink_keyword: enum(u8) { none, drop, raise, given } = .none,
};

/// What the boxes are laid out by beyond the flow of blocks and lines:
/// positioning, floats, tables, flex boxes and their alignment, what
/// overflows and scrolls, shapes floats wrap around. Not inherited, but
/// for the fields said to be, which an element takes from its parent.
/// Since 1.7.
pub const Layout = extern struct {
    position: PositionScheme = .static,
    float: Float = .none,
    clear: Clear = .none,
    /// `z-index`: `auto`, or the integer.
    z_index_auto: bool = true,
    z_index: i32 = 0,
    will_change: WillChange = .{},
    /// Inherited.
    pointer_events: PointerEvents = .auto,

    table_layout: TableLayout = .auto,
    /// Inherited, the four.
    border_collapse: BorderCollapse = .separate,
    caption_side: CaptionSide = .top,
    empty_cells: EmptyCells = .show,
    /// Horizontal and vertical, in pixels.
    border_spacing: [2]f32 = .{ 0, 0 },

    flex_direction: FlexDirection = .row,
    flex_wrap: FlexWrap = .nowrap,
    flex_grow: f32 = 0,
    flex_shrink: f32 = 1,
    /// `auto`, `content` or a size as `width` takes.
    flex_basis: Size = .{},
    order: i32 = 0,
    justify_content: Alignment = .{},
    align_items: Alignment = .{},
    align_self: Alignment = .{ .kind = .auto },
    justify_items: Alignment = .{ .kind = .legacy },
    justify_self: Alignment = .{ .kind = .auto },
    row_gap: Gap = .{},
    column_gap: Gap = .{},
    /// `display: -webkit-box` or `-webkit-inline-box`: a legacy flex
    /// box, a flex box whose direction `-webkit-box-orient` gives - a
    /// column when vertical -, laid out by the `webkit_box_*` fields
    /// below (1.28), or, vertical and with `-webkit-line-clamp`, a block
    /// (display `flow-root`) whose lines are clamped there, which none
    /// of them moves. Its children are not made blocks (1.28).
    webkit_box: bool = false,
    webkit_box_orient_vertical: bool = false,

    /// `text-overflow`: one value is the end edge's, in [0]; two the left
    /// edge's and the right edge's.
    text_overflow_pair: bool = false,
    text_overflow: [2]TextOverflow = .{ .{}, .{} },
    /// `max-lines`: 0 for none; `auto` clamps where the box's height ends
    /// (with a count, whichever comes first).
    max_lines: u32 = 0,
    max_lines_auto: bool = false,
    /// Inherited.
    block_ellipsis: BlockEllipsis = .{},
    @"continue": Continue = .normal,
    /// `-webkit-line-clamp`: 0 for none.
    webkit_line_clamp: u32 = 0,
    /// `overflow-clip-margin`: the box the clip starts from, and how far
    /// out of it, in pixels.
    overflow_clip_margin_box: VisualBox = .padding_box,
    overflow_clip_margin: f32 = 0,
    scrollbar_width: ScrollbarWidth = .auto,
    scrollbar_gutter: ScrollbarGutter = .{},
    /// `scrollbar-color`: the thumb's and the track's, unless auto.
    /// Inherited.
    scrollbar_color_auto: bool = true,
    scrollbar_thumb: Colour = .{},
    scrollbar_track: Colour = .{},

    shape_outside: ShapeOutside = .{},
    shape_margin: LengthPercentage = .{},
    shape_image_threshold: f32 = 0,

    /// `align-content`'s `safe` or `unsafe`, none where neither is
    /// written; `Box.align_content` has the rest of the value. Since 1.8.
    align_content_overflow: OverflowPosition = .none,
    /// `display` as the cascade gave it, before CSS 2's 9.7 made a block
    /// of it - for a float, a box positioned absolutely, the root, a
    /// flex or grid item - where `Box.display` is after: a box positioned
    /// absolutely that was inline-level has the static position of an
    /// inline box. Blink's `OriginalDisplay`. Since 1.8.
    display_before: Display = .{},

    // --- the legacy flex box's own properties (1.28) ---
    // A `-webkit-box` lays its children out by these alone, as Chrome
    // 158 does: not by `flex-direction`, `flex-wrap`, `order`,
    // `flex-grow`, `flex-shrink`, `justify-content`, `align-items` or
    // `align-self`. None of them is inherited; `display: flex` reads
    // none of them. Since 1.28.

    /// `-webkit-box-direction: reverse`: the box's items run the other
    /// way along it, from its end (its right in a row, its bottom in a
    /// column, its left in a right-to-left row). Not inherited.
    webkit_box_reverse: bool = false,
    /// `-webkit-box-pack`: where the box's items go along it.
    webkit_box_pack: WebkitBoxPack = .start,
    /// `-webkit-box-align`: where the box's items go across it.
    webkit_box_align: WebkitBoxAlign = .stretch,
    /// An item's `-webkit-box-flex`: how much of the room left along
    /// the box it takes, and how much it gives up where its items
    /// overflow - both its grow and its shrink factor; a negative one
    /// counts as 0 in the layout.
    webkit_box_flex: f32 = 0,
    /// An item's `-webkit-box-ordinal-group` (>= 1, at most
    /// 4294967295): the box's items go in its order. Blink's: in the
    /// order of the number taken as an i32, so that one of 2147483648
    /// or more comes first.
    webkit_box_ordinal_group: u32 = 1,
    /// `text-box-trim`. Not inherited. Since 1.41.
    text_box_trim: TextBoxTrim = .none,
    /// `baseline-source`. Not inherited. Since 1.41.
    baseline_source: BaselineSource = .auto,
    /// `initial-letter`. Not inherited. Since 1.42.
    initial_letter: InitialLetter = .{},
    /// `margin-trim`. Not inherited. Since 1.43.
    margin_trim: MarginTrim = .{},
    /// `flex-wrap`'s `balance` (CSS Flexbox 2): a wrapping flex box's lines
    /// filled as evenly as they can be, as `text-wrap-style: balance`
    /// lines; `flex_wrap` is `wrap` (`balance` alone) or `wrap_reverse`.
    /// Since 1.43.
    flex_wrap_balance: bool = false,
    /// `flex-line-count`: the fewest lines a balanced flex box breaks its
    /// items into, its intrinsic size worked out for them (>= 1). Not
    /// inherited. Since 1.43.
    flex_line_count: u32 = 1,
    /// Which of the block-start and block-end margins are a user agent
    /// sheet's quirky ones (Blink's `__qem`, an em that a body or table
    /// cell in quirks mode passes over at its start and end). Not
    /// inherited. Since 1.44.
    margin_quirk: MarginQuirk = .{},
    /// `frame-sizing` (CSS Sizing 4's responsive iframes): an iframe's
    /// natural size along a side taken from its document's content,
    /// where that document opts in. Not inherited. Since 1.45.
    frame_sizing: FrameSizing = .auto,

    /// `-webkit-box-pack` (1.28): `start` and `end` the box's own start
    /// and end along it - reversed with it -; `justify` the room shared
    /// out between the items, each at the start where there is none or
    /// one item alone.
    pub const WebkitBoxPack = enum(u8) { start, end, center, justify };
    /// `-webkit-box-align` (1.28): `stretch` makes an item as thick as
    /// the box where its size across is `auto`; `baseline` lines up a
    /// row's items' first baselines - at the start in a column.
    pub const WebkitBoxAlign = enum(u8) { stretch, start, end, center, baseline };
};

/// The margins a quirks mode body or table cell passes over where they
/// meet its start or its end (`Layout.margin_quirk`): the user agent
/// sheet's of a `p`, `h1`-`h6`, list or `blockquote` - Blink's
/// `HasMarginBlockStartQuirk` and `HasMarginBlockEndQuirk`. Since 1.44.
pub const MarginQuirk = packed struct(u8) { block_start: bool = false, block_end: bool = false, _: u6 = 0 };

// --- pictures and paint (1.9) --------------------------------------------------------

/// A colour stop of a gradient, or the hint between two (1.9). A stop
/// written with two positions (`red 10% 30%`) is two stops of its
/// colour.
pub const ColourStop = extern struct {
    colour: Colour = .{},
    /// Where it is on the gradient line: a length-percentage, along the
    /// line; for a conic gradient an angle - degrees in `px` - and a
    /// percentage of the turn. Where none is written (`given` false) the
    /// program places it once the line is known (CSS Images 3 §3.4.3).
    position: LengthPercentage = .{},
    given: bool = false,
    /// A hint, a position alone (`red, 30%, blue`): where the colours of
    /// the stops on either side are mixed half and half. Its colour is
    /// not used.
    hint: bool = false,
};

pub const GradientKind = enum(u8) { linear, radial, conic };

/// The corner a linear gradient runs to (`to left top`): its angle is
/// the box's, which the layout knows.
pub const GradientCorner = enum(u8) { none, top_left, top_right, bottom_right, bottom_left };

/// How far a radial gradient's ending shape reaches: to a side or
/// corner of the box, or a size given (`Gradient.size`).
pub const RadialExtent = enum(u8) { farthest_corner, closest_side, closest_corner, farthest_side, size };

/// How a polar space's hues are mixed (CSS Color 4 §12.4).
pub const HueInterpolation = enum(u8) { shorter, longer, increasing, decreasing };

/// A gradient (CSS Images 3 and 4), its values computed.
pub const Gradient = extern struct {
    kind: GradientKind = .linear,
    repeating: bool = false,
    /// A linear gradient's direction, in degrees, 0 up and turning
    /// clockwise - 180, down, where none is written -, unless it runs to
    /// a corner; a conic gradient's `from`.
    angle: f32 = 180,
    corner: GradientCorner = .none,
    /// The direction was written as a side or corner (`to top`), not an
    /// angle: as CSSOM writes it back.
    to: bool = false,
    /// A radial gradient: a circle, or an ellipse.
    circle: bool = false,
    extent: RadialExtent = .farthest_corner,
    /// A radial gradient's size, where `extent` is `size`: a circle's
    /// radius in [0], an ellipse's two.
    size: [2]LengthPercentage = .{ .{}, .{} },
    /// A radial or conic gradient's centre, from the box's top left
    /// corner.
    at: [2]LengthPercentage = .{ .{ .percent = 50, .kind = .percentage }, .{ .percent = 50, .kind = .percentage } },
    /// The colour space the stops are mixed in: the one written (`in
    /// oklch`), or where none is, sRGB for stops all of CSS's legacy
    /// colours and Oklab for the others (CSS Images 4 §3.1).
    space: ColourSpace = .srgb,
    space_given: bool = false,
    /// The hues' way in a polar space.
    hue: HueInterpolation = .shorter,
    stop_count: u32 = 0,
    stops: ?[*]const ColourStop = null,
};

/// What a picture is made of. `cross_fade` since 1.45.
pub const ImageKind = enum(u8) { none, url, gradient, image_set, colour, cross_fade };

/// A picture as CSS Images 4 computes it (1.9): an address, a gradient,
/// `image-set()`'s choices, or a colour (`image(red)`). `light-dark()`
/// is the one of its two the element's colour scheme picks. Since 1.45
/// also `-webkit-cross-fade()` (`cross_fade`): two pictures blended,
/// kept as `image_set` keeps its choices - `options` the picture faded
/// from and the one faded to, `option_count` 2, either `none` (a
/// picture of kind `none`) - and `colour.alpha` how much of the second
/// is shown, 0 to 1; `crossFade` reads them.
pub const Image = extern struct {
    kind: ImageKind = .none,
    /// `url`: the address as written, read against `base` - the address
    /// of the sheet it was written in - or where that is null against
    /// the document's.
    url: ?[*:0]const u8 = null,
    base: ?[*:0]const u8 = null,
    gradient: ?*const Gradient = null,
    /// `image_set`: the choices in their order, which the program picks
    /// one of by its resolution and type.
    option_count: u32 = 0,
    options: ?[*]const ImageOption = null,
    colour: Colour = .{},

    /// A `cross_fade` picture's two pictures and how much of the second
    /// it shows (since 1.45); null for another kind of picture.
    pub fn crossFade(image: *const Image) ?CrossFade {
        if (image.kind != .cross_fade or image.option_count < 2) return null;
        const two = image.options orelse return null;
        return .{ .from = &two[0].image, .to = &two[1].image, .amount = image.colour.alpha };
    }
};

/// `-webkit-cross-fade()`'s two pictures and its amount, 0 to 1: how
/// much of `to` is shown over `from` (`Image.crossFade`, since 1.45).
pub const CrossFade = struct {
    from: *const Image,
    to: *const Image,
    amount: f32,
};

/// A choice of `image-set()`: a picture - an address or a gradient -
/// its resolution in dots per pixel, and the type written (`type()`),
/// null where none is.
pub const ImageOption = extern struct {
    image: Image = .{},
    resolution: f32 = 1,
    type: ?[*:0]const u8 = null,
};

/// A box's or a text's shadow (CSS Backgrounds 3 §7.1, CSS Text
/// Decoration 3 §4): its offset, blur and spread in pixels; a text's
/// has no spread and is never inset.
pub const Shadow = extern struct {
    x: f32 = 0,
    y: f32 = 0,
    blur: f32 = 0,
    spread: f32 = 0,
    colour: Colour = .{ .current = true },
    inset: bool = false,
};

/// `outline-style`: `auto`, or a border's style but `hidden`.
pub const OutlineStyle = enum(u8) { none, auto, dotted, dashed, solid, double, groove, ridge, inset, outset };

/// A number, or a percentage of something (`border-image-slice`).
pub const NumberPercentage = extern struct {
    value: f32 = 0,
    percent: bool = false,
};

/// A number - of the border's widths - or a length (`border-image-outset`).
pub const NumberLength = extern struct {
    value: f32 = 0,
    length: bool = false,
};

/// A side of `border-image-width`: a number of the border's widths, a
/// length-percentage, or `auto`, the slice's own size.
pub const BorderImageWidth = extern struct {
    kind: enum(u8) { number, length_percentage, auto } = .number,
    number: f32 = 1,
    value: LengthPercentage = .{},
};

pub const BorderImageRepeat = enum(u8) { stretch, repeat, round, space };

/// A border drawn with a picture (CSS Backgrounds 3 §6): its sides, top,
/// right, bottom, left.
pub const BorderImage = extern struct {
    source: Image = .{},
    slice: [4]NumberPercentage = @splat(.{ .value = 100, .percent = true }),
    /// `fill`: the middle is drawn too.
    fill: bool = false,
    width: [4]BorderImageWidth = @splat(.{}),
    outset: [4]NumberLength = @splat(.{}),
    /// Across and down.
    repeat: [2]BorderImageRepeat = .{ .stretch, .stretch },
};

/// How a picture is fitted into its box (CSS Images 4 §5.5);
/// `cover_scale_down` is `cover scale-down`, cover but never larger
/// than the picture.
pub const ObjectFit = enum(u8) { fill, contain, cover, none, scale_down, cover_scale_down };

/// The boxes of an element a clip, mask or motion path is laid on (CSS
/// Masking 1's `<geometry-box>`, CSS Motion 1's `<coord-box>`): CSS's
/// four, SVG's three, and `no-clip`, `mask-clip`'s alone; and (since
/// 1.44) `half_border_box`, the box halfway between the border box and
/// the padding box, which `border-shape` alone takes (Chrome 159's
/// `half-border-box`; one shape's is kept as no box given, the box it
/// is on anyway).
pub const GeometryBox = enum(u8) { border_box, padding_box, content_box, margin_box, fill_box, stroke_box, view_box, no_clip, half_border_box };

/// `clip-path` (CSS Masking 1): none, an address, a basic shape on a
/// box, or a box alone. `Box.clip_path` holds the address too.
pub const ClipPath = extern struct {
    kind: enum(u8) { none, url, shape, box } = .none,
    url: ?[*:0]const u8 = null,
    /// The shape, `ShapeOutside`'s fields as `shape-outside` has them
    /// (its `box` not used).
    shape: ShapeOutside = .{},
    box: GeometryBox = .border_box,
    box_given: bool = false,
};

pub const MaskMode = enum(u8) { match_source, alpha, luminance };
pub const MaskComposite = enum(u8) { add, subtract, intersect, exclude };

/// Two length-percentages: a mask layer's position, from the box's top
/// left corner.
pub const LengthPair = extern struct {
    x: LengthPercentage = .{},
    y: LengthPercentage = .{},
};

/// `translate` (CSS Transforms 2): none, or a translation, a percentage
/// of the box's size.
pub const Translate = extern struct {
    none: bool = true,
    x: LengthPercentage = .{},
    y: LengthPercentage = .{},
    z: f32 = 0,
};

/// `rotate`: none, or an angle in degrees about an axis - z's, `0 0 1`,
/// for a turn in the plane.
pub const Rotate = extern struct {
    none: bool = true,
    axis: [3]f32 = .{ 0, 0, 1 },
    angle: f32 = 0,
};

/// `scale`: none, or the factors across, down and in depth.
pub const Scale = extern struct {
    none: bool = true,
    factors: [3]f32 = .{ 1, 1, 1 },
};

pub const TransformBox = enum(u8) { content_box, border_box, fill_box, stroke_box, view_box };

/// How far `ray()` reaches (CSS Motion 1 §2.1.1).
pub const RaySize = enum(u8) { closest_side, closest_corner, farthest_side, farthest_corner, sides };

/// `offset-path` (CSS Motion 1): none, a ray, an address, a basic shape,
/// or a box's outline.
pub const OffsetPath = extern struct {
    kind: enum(u8) { none, ray, url, shape, box } = .none,
    url: ?[*:0]const u8 = null,
    shape: ShapeOutside = .{},
    /// `ray()`: its angle in degrees, how far it goes, `contain`, and
    /// where it starts where written (`at`).
    ray_angle: f32 = 0,
    ray_size: RaySize = .closest_side,
    ray_contain: bool = false,
    ray_at_given: bool = false,
    ray_at: [2]LengthPercentage = .{ .{ .percent = 50, .kind = .percentage }, .{ .percent = 50, .kind = .percentage } },
    box: GeometryBox = .border_box,
    box_given: bool = false,
};

/// `offset-position` and `offset-anchor`: `normal` (the first's alone),
/// `auto`, or a position from the box's top left corner.
pub const OffsetPlace = extern struct {
    kind: enum(u8) { normal, auto, position } = .auto,
    x: LengthPercentage = .{},
    y: LengthPercentage = .{},
};

/// `background-clip`'s value with what `Background.clips` has no word
/// for: `text`, the backgrounds drawn in the glyphs alone; `border-area`,
/// in the area the borders paint (their styles' dashes and gaps, not the
/// border box) - since 1.43; `border_area_text`, `border-area text` (or
/// `text border-area`), the backgrounds drawn in the union of the two,
/// the glyphs and that area - since 1.44. A value a later revision adds is to be read
/// as border-box.
pub const BackgroundClip = enum(u8) { border_box, padding_box, content_box, text, border_area, border_area_text };

/// `border-shape` (CSS Borders 4): none; one shape - the border drawn as
/// its outline, the border's width wide -; or two - the border the room
/// between the outer and the inner. Each is `ClipPath`'s `shape` kind on
/// its box; where none is given (`box_given` false), one shape is on the
/// box halfway between the border box and the padding box (Chrome 159's
/// `half-border-box`, which is read so), two on the border box and the
/// padding box. Since 1.43.
pub const BorderShape = extern struct {
    count: u8 = 0,
    shapes: [2]ClipPath = .{ .{}, .{} },
};

/// What a box is painted with beyond its colours and borders (1.9):
/// pictures and gradients, shadows, outlines, picture borders, how a
/// replaced element's picture fits, clips and masks, filters of what is
/// behind, blending, the single transforms, motion paths, stroked text.
/// Not inherited, but for the fields marked so. The lists are a layer's
/// items each, as `Background`'s are, a count of 0 the initial value.
pub const Effects = extern struct {
    /// `background-image` with its gradients: each layer's picture.
    /// `Background.images` holds the addresses alone.
    background_image_count: u32 = 0,
    background_images: ?[*]const Image = null,
    background_blend_mode_count: u32 = 0,
    background_blend_modes: ?[*]const BlendMode = null,
    /// `background-clip` with `text`, (since 1.43) `border-area` and
    /// (since 1.44) `border-area text`; `Background.clips` has
    /// border-box where this has any of them.
    background_clip_count: u32 = 0,
    background_clips: ?[*]const BackgroundClip = null,
    /// `list-style-image` with its gradients (`List.list_style_image`
    /// the address alone). Inherited.
    list_style_image: Image = .{},
    /// `content`'s pictures: an item for each of `Generated`'s items, a
    /// picture where that item is one (its `url` kind), none for the
    /// others.
    content_image_count: u32 = 0,
    content_images: ?[*]const Image = null,
    /// `shape-outside`'s picture with its gradients
    /// (`Layout.shape_outside.image` the address alone).
    shape_outside_image: Image = .{},

    box_shadow_count: u32 = 0,
    box_shadows: ?[*]const Shadow = null,
    /// Inherited.
    text_shadow_count: u32 = 0,
    text_shadows: ?[*]const Shadow = null,

    outline_style: OutlineStyle = .none,
    /// In pixels, snapped as a border's width; kept where the style is
    /// none, which draws no outline.
    outline_width: f32 = 3,
    /// `auto` is `currentcolor`, written back as auto (`outline_color_auto`).
    outline_color: Colour = .{ .current = true },
    outline_color_auto: bool = true,
    outline_offset: f32 = 0,
    /// `outline-offset: inset`: the outline inside the border, by its
    /// own width (`outline_offset` 0).
    outline_offset_inset: bool = false,

    border_image: BorderImage = .{},

    object_fit: ObjectFit = .fill,
    object_position: LengthPair = .{ .x = .{ .percent = 50, .kind = .percentage }, .y = .{ .percent = 50, .kind = .percentage } },
    /// `image-orientation`: a photo turned as its Exif says, or not.
    /// Inherited.
    image_orientation_none: bool = false,

    backdrop_filter_count: u32 = 0,
    backdrop_filters: ?[*]const Filter = null,

    clip_path: ClipPath = .{},
    /// The mask layers (CSS Masking 1 §7): `mask-image` with its
    /// gradients (`Box.mask_image` the first address alone), and each
    /// longhand's items.
    mask_image_count: u32 = 0,
    mask_images: ?[*]const Image = null,
    mask_mode_count: u32 = 0,
    mask_modes: ?[*]const MaskMode = null,
    mask_repeat_count: u32 = 0,
    mask_repeats: ?[*]const BackgroundRepeat = null,
    mask_position_count: u32 = 0,
    mask_positions: ?[*]const LengthPair = null,
    mask_clip_count: u32 = 0,
    mask_clips: ?[*]const GeometryBox = null,
    mask_origin_count: u32 = 0,
    mask_origins: ?[*]const GeometryBox = null,
    mask_size_count: u32 = 0,
    mask_sizes: ?[*]const BackgroundSize = null,
    mask_composite_count: u32 = 0,
    mask_composites: ?[*]const MaskComposite = null,

    translate: Translate = .{},
    rotate: Rotate = .{},
    scale: Scale = .{},
    transform_box: TransformBox = .view_box,

    offset_path: OffsetPath = .{},
    offset_distance: LengthPercentage = .{},
    offset_position: OffsetPlace = .{ .kind = .normal },
    offset_anchor: OffsetPlace = .{},
    /// `offset-rotate`: `auto` turns the box with the path's direction,
    /// and `angle` more (`reverse` is auto and 180 degrees).
    offset_rotate_auto: bool = true,
    offset_rotate: f32 = 0,

    /// `-webkit-text-stroke-width` in pixels, and its colour; the
    /// glyphs' fill (`-webkit-text-fill-color`), `currentcolor` the
    /// text's colour. Inherited.
    text_stroke_width: f32 = 0,
    text_stroke_color: Colour = .{ .current = true },
    text_fill_color: Colour = .{ .current = true },

    /// `perspective` (since 1.20): none, or how far the eye is from the
    /// plane its children's 3D transforms are drawn on, in pixels.
    perspective: Perspective = .{},
    /// `perspective-origin`: where on the box the eye looks from; a
    /// percentage is of the box's size.
    perspective_origin: LengthPair = .{
        .x = .{ .percent = 50, .kind = .percentage },
        .y = .{ .percent = 50, .kind = .percentage },
    },
    /// `transform-style`: whether its children are drawn in its 3D space
    /// with it - planes in front of and behind each other - or flattened
    /// onto it first.
    transform_style: TransformStyle = .flat,
    /// `backface-visibility`: whether the box shows when it is turned away.
    backface_visibility: BackfaceVisibility = .visible,
    /// `clip`. Not inherited. Since 1.42.
    clip: ClipRect = .{},
    /// `border-shape`. Not inherited. Since 1.43.
    border_shape: BorderShape = .{},
    /// `-webkit-box-reflect`. Not inherited. Since 1.44.
    box_reflect: BoxReflect = .{},
    /// `object-view-box`. Not inherited. Since 1.47.
    object_view_box: ObjectViewBox = .{},
};

/// `object-view-box` (CSS Images 5): none, or the part of a replaced
/// element's picture it shows, as `inset()` from the edges of its
/// natural size: top, right, bottom, left, a percentage of the natural
/// height or width. `xywh()` and `rect()` are stored as the insets
/// Chrome computes them to. The view box is the picture's natural size
/// for sizing and `object-fit`. Since 1.47.
pub const ObjectViewBox = extern struct {
    none: bool = true,
    inset: [4]LengthPercentage = .{ .{}, .{}, .{}, .{} },
    /// The `round` radii, corners top left, top right, bottom right,
    /// bottom left, as `BasicShape.round` keeps them: written back by
    /// the computed value, never drawn (Chrome 159 doesn't round the
    /// picture). Since 1.47.
    round: [4]Radius = .{ .{}, .{}, .{}, .{} },
};

/// `-webkit-box-reflect` (Blink's): none, or the box drawn again
/// mirrored on the side `direction` names, `offset` away from it (a
/// percentage of the box's size along that side's axis), through
/// `mask`, a picture border laid on the mirrored box as
/// `-webkit-mask-box-image` is (no source: no mask; `fill` always set,
/// its slice 0 and width `auto` unless written). Since 1.44.
pub const BoxReflect = extern struct {
    direction: enum(u8) { none, above, below, left, right } = .none,
    offset: LengthPercentage = .{},
    mask: BorderImage = .{},
};

/// `clip` (CSS 2 §11.1.2, CSS Masking 1 §8): `auto`, or the rectangle an
/// absolutely positioned box and what it holds are clipped to - top and
/// bottom from the border box's top, right and left from its left, in
/// pixels -, an edge `auto` where its flag is set (the border box's
/// own). Since 1.42.
pub const ClipRect = extern struct {
    auto: bool = true,
    /// Top, right, bottom, left.
    edge_auto: [4]bool = .{ false, false, false, false },
    edges: [4]f32 = .{ 0, 0, 0, 0 },
};

/// `perspective`'s value (since 1.20). A length under a pixel is used as
/// one, as CSS Transforms 2 has it.
pub const Perspective = extern struct {
    none: bool = true,
    length: f32 = 0,
};

/// `transform-style` (since 1.20), as it computes: the keyword as it is
/// written. A box that a grouping property flattens anyway - `overflow`
/// that cuts, `opacity` under 1, a filter, a clip or a mask, a blend,
/// `isolation` - is drawn flat whatever it says: CSS Transforms 2's used
/// value, which is the drawing's to work out.
pub const TransformStyle = enum(u8) { flat, preserve_3d };

/// `backface-visibility` (since 1.20).
pub const BackfaceVisibility = enum(u8) { visible, hidden };

// --- grids (1.10) ---------------------------------------------------------------------

/// A track's breadth (CSS Grid 2 §7.2): a length or percentage, a share
/// of the room left (`fr`), or the size of what is in it. Since 1.10.
pub const TrackBreadthKind = enum(u8) { auto, length_percentage, flex, min_content, max_content };
pub const TrackBreadth = extern struct {
    kind: TrackBreadthKind = .auto,
    /// The length-percentage.
    value: LengthPercentage = .{},
    /// The share, in `fr`.
    fr: f32 = 0,
};

/// How a track's size is written. Since 1.10.
pub const TrackSizeKind = enum(u8) {
    /// A breadth alone, in `min` and `max` both. A share alone (`1fr`)
    /// is laid out as `minmax(auto, 1fr)`.
    breadth,
    /// `minmax(min, max)`.
    minmax,
    /// `fit-content(limit)`: the limit in `max`, `min` auto.
    fit_content,
};

/// A track's size. Since 1.10.
pub const TrackSize = extern struct {
    kind: TrackSizeKind = .breadth,
    min: TrackBreadth = .{},
    max: TrackBreadth = .{},
};

/// What a piece of a track list is. Since 1.10.
pub const TrackItemKind = enum(u8) {
    /// A track's size.
    size,
    /// The names of a line, `[a b]`.
    names,
    /// `repeat(`: the items up to the matching `repeat_end` are
    /// repeated.
    repeat,
    repeat_end,
};

/// How many times a `repeat()` repeats: a number of times, or as many as
/// fill the grid (`auto-fill`), the empty ones then dropped
/// (`auto-fit`). Since 1.10.
pub const RepeatKind = enum(u8) { count, auto_fill, auto_fit };

/// A piece of a track list, in the order written. Since 1.10.
pub const TrackItem = extern struct {
    kind: TrackItemKind = .size,
    /// A size's.
    size: TrackSize = .{},
    /// The line's names; in a subgrid's list a line may have none (`[]`).
    name_count: u32 = 0,
    names: ?[*]const [*:0]const u8 = null,
    /// A `repeat`'s: how, and how many times for `count`.
    repeat: RepeatKind = .count,
    times: u32 = 0,
};

/// `grid-template-columns` and `grid-template-rows`: none, the tracks of
/// the grid, or `subgrid` - the parent grid's tracks - with the names of
/// its lines (only names and `repeat()`s of names). Since 1.10.
pub const TrackListKind = enum(u8) { none, tracks, subgrid };
pub const TrackList = extern struct {
    kind: TrackListKind = .none,
    count: u32 = 0,
    items: ?[*]const TrackItem = null,
};

/// A named area of `grid-template-areas`: its lines, each counted from
/// 1 (the first row's top line is 1, the line after its last row
/// `row_end`). Since 1.10.
pub const GridArea = extern struct {
    name: [*:0]const u8,
    row_start: u32,
    row_end: u32,
    column_start: u32,
    column_end: u32,
};

/// `grid-template-areas`: how many rows and columns its strings make
/// (0 rows for none), and the areas they name, in the order of their
/// first cells. Since 1.10.
pub const GridAreas = extern struct {
    rows: u32 = 0,
    columns: u32 = 0,
    count: u32 = 0,
    areas: ?[*]const GridArea = null,
};

/// A grid item's line (`grid-row-start` and its kin): placed
/// automatically, at a line, or spanning tracks. Since 1.10.
pub const GridLineKind = enum(u8) { auto, line, span };
pub const GridLine = extern struct {
    kind: GridLineKind = .auto,
    /// A line's number - negative counted from the end -, 0 where only
    /// its name is given; a span's count, 1 where none is given.
    number: i32 = 0,
    /// The name the lines counted are of; null for any line.
    name: ?[*:0]const u8 = null,
};

/// What a grid is laid out by (CSS Grid 2): the container's tracks,
/// areas and how items are placed, and the item's lines. Not inherited.
/// The gaps and the alignment are `Layout`'s. Since 1.10.
pub const Grid = extern struct {
    template_columns: TrackList = .{},
    template_rows: TrackList = .{},
    template_areas: GridAreas = .{},
    /// `grid-auto-columns` and `grid-auto-rows`: the sizes the implicit
    /// tracks take in turn; none for the initial `auto`.
    auto_column_count: u32 = 0,
    auto_columns: ?[*]const TrackSize = null,
    auto_row_count: u32 = 0,
    auto_rows: ?[*]const TrackSize = null,
    /// `grid-auto-flow`: by columns rather than rows; filling holes
    /// earlier in the grid (`dense`).
    auto_flow_column: bool = false,
    auto_flow_dense: bool = false,
    row_start: GridLine = .{},
    row_end: GridLine = .{},
    column_start: GridLine = .{},
    column_end: GridLine = .{},
};

// --- fields, pointers and scrolling (1.11) -----------------------------------------------

/// `appearance` (CSS UI 4): a field drawn as the system draws it (`auto`,
/// and the old names of the widgets, `<compat-auto>`, which are `auto`
/// for the element they suit), as its own CSS alone draws it (`none`), or
/// as the standard's base look (`base`, `base-select`). `textfield` and
/// `menulist-button` are the two old names that are not `auto`. Since
/// 1.11.
pub const Appearance = enum(u8) { none, auto, base, base_select, searchfield, textarea, checkbox, radio, menulist, listbox, meter, progress_bar, button, textfield, menulist_button };
/// `caret-shape`. Since 1.11.
pub const CaretShape = enum(u8) { auto, bar, block, underscore };
/// `caret-animation`: the caret blinks (`auto`) or the page moves it
/// itself. Since 1.11.
pub const CaretAnimation = enum(u8) { auto, manual };
/// `field-sizing`: a field the size the standard gives it, or of what is
/// typed into it. Since 1.11.
pub const FieldSizing = enum(u8) { fixed, content };
/// `user-select`. Since 1.11.
pub const UserSelect = enum(u8) { auto, text, none, contain, all };
/// `cursor`'s keyword (CSS UI 4 §5.1): the pointer shown over the
/// element where none of its pictures can be. Since 1.11.
pub const Cursor = enum(u32) {
    auto,
    default,
    none,
    context_menu,
    help,
    pointer,
    progress,
    wait,
    cell,
    crosshair,
    text,
    vertical_text,
    alias,
    copy,
    move,
    no_drop,
    not_allowed,
    grab,
    grabbing,
    e_resize,
    n_resize,
    ne_resize,
    nw_resize,
    s_resize,
    se_resize,
    sw_resize,
    w_resize,
    ew_resize,
    ns_resize,
    nesw_resize,
    nwse_resize,
    col_resize,
    row_resize,
    all_scroll,
    zoom_in,
    zoom_out,
};
/// A picture of `cursor`'s, in the order written: an address,
/// `image-set()` or `light-dark()` of them, and its hot spot - the
/// point of it that points - unless the picture's own (`hotspot`
/// false). Since 1.11.
pub const CursorImage = extern struct {
    image: Image = .{},
    hotspot: bool = false,
    x: f32 = 0,
    y: f32 = 0,
};
/// `resize`. Since 1.11.
pub const Resize = enum(u8) { none, both, horizontal, vertical, block, @"inline" };
/// `scroll-behavior`. Since 1.11.
pub const ScrollBehavior = enum(u8) { auto, smooth };
/// `overscroll-behavior-x` and `-y`: `chain` hands a scroll on as
/// `auto` does, without the box's own overscroll effect. Since 1.11.
pub const Overscroll = enum(u8) { auto, contain, none, chain };
/// `scroll-snap-type`'s axis. Since 1.11.
pub const SnapAxis = enum(u8) { none, x, y, block, @"inline", both };
/// `scroll-snap-align`'s two values, the block axis's first. Since 1.11.
pub const SnapAlign = enum(u8) { none, start, end, center };
/// `interactivity` (CSS UI 4): `inert` makes the element and what is in
/// it as an `inert` attribute makes them. Since 1.11.
pub const Interactivity = enum(u8) { auto, inert };

/// `touch-action`'s words: 0 is `auto`, `CSSTA_NONE` `none`,
/// `CSSTA_MANIPULATION` `manipulation`, the others together as written.
/// Since 1.11.
pub const CSSTA_PAN_X: u32 = 1 << 0;
pub const CSSTA_PAN_LEFT: u32 = 1 << 1;
pub const CSSTA_PAN_RIGHT: u32 = 1 << 2;
pub const CSSTA_PAN_Y: u32 = 1 << 3;
pub const CSSTA_PAN_UP: u32 = 1 << 4;
pub const CSSTA_PAN_DOWN: u32 = 1 << 5;
pub const CSSTA_PINCH_ZOOM: u32 = 1 << 6;
pub const CSSTA_MANIPULATION: u32 = 1 << 7;
pub const CSSTA_NONE: u32 = 1 << 8;

/// What fields, the pointer and scrolling read (CSS UI 4, CSS Scroll
/// Snap 1, CSS Overscroll Behavior 1, CSSOM View's `scroll-behavior`,
/// CSS Scroll Anchoring 1): row 10's properties. The inherited ones say
/// so. Since 1.11 (E45).
pub const UI = extern struct {
    appearance: Appearance = .none,
    /// `accent-color`, unless auto: the colour of a ticked box, a chosen
    /// radio button, a range's track. Inherited.
    accent_color_auto: bool = true,
    accent_color: Colour = .{},
    /// `caret-color`'s first colour, unless auto (the text's colour),
    /// and its second, the text under a block caret, unless auto.
    /// Inherited, as `caret-shape` and `caret-animation` are.
    caret_color_auto: bool = true,
    caret_color: Colour = .{ .current = true },
    caret_text_auto: bool = true,
    caret_text: Colour = .{ .current = true },
    caret_shape: CaretShape = .auto,
    caret_animation: CaretAnimation = .auto,
    field_sizing: FieldSizing = .fixed,
    user_select: UserSelect = .auto,
    interactivity: Interactivity = .auto,
    resize: Resize = .none,
    /// Inherited, with its pictures.
    cursor: Cursor = .auto,
    cursor_image_count: u32 = 0,
    cursor_images: ?[*]const CursorImage = null,
    /// `CSSTA_*`, 0 for auto.
    touch_action: u32 = 0,
    scroll_behavior: ScrollBehavior = .auto,
    /// `overscroll-behavior-x` and `-y`.
    overscroll_behavior: [2]Overscroll = .{ .auto, .auto },
    /// `scroll-snap-type`: the axis, and `mandatory` where it is not
    /// `proximity`.
    scroll_snap_type: SnapAxis = .none,
    scroll_snap_mandatory: bool = false,
    /// `scroll-snap-align`: the block axis's, then the inline axis's.
    scroll_snap_align: [2]SnapAlign = .{ .none, .none },
    scroll_snap_stop_always: bool = false,
    /// `overflow-anchor: none`.
    overflow_anchor_none: bool = false,
    /// `scroll-padding-top`, right, bottom and left; `auto` where its
    /// flag is set (the UA's choice, 0).
    scroll_padding_auto: [4]bool = .{ true, true, true, true },
    scroll_padding: [4]LengthPercentage = .{ .{}, .{}, .{}, .{} },
    /// `scroll-margin-top`, right, bottom and left, in pixels.
    scroll_margin: [4]f32 = .{ 0, 0, 0, 0 },
};

// --- containment and containers (1.15) -----------------------------------------------

/// `contain`'s values, or'd (CSS Containment 2): `strict` is size,
/// layout, style and paint, `content` layout, style and paint; 0 is
/// `none`. Since 1.15.
pub const CSSCN_SIZE: u32 = 1 << 0;
pub const CSSCN_INLINE_SIZE: u32 = 1 << 1;
pub const CSSCN_LAYOUT: u32 = 1 << 2;
pub const CSSCN_STYLE: u32 = 1 << 3;
pub const CSSCN_PAINT: u32 = 1 << 4;

/// `content-visibility`. Since 1.15.
pub const ContentVisibility = enum(u8) { visible, auto, hidden };

/// `container-type`: a size container takes size containment, an
/// inline-size one inline-size containment, both layout and style
/// containment as well. Since 1.15.
pub const ContainerType = enum(u8) { normal, size, inline_size };

/// `contain-intrinsic-width` and `-height`: the size a box with size
/// containment is laid out as having inside it. Since 1.15.
pub const IntrinsicSize = extern struct {
    /// `auto`: the size it was last laid out with, where it was laid
    /// out; `none` or `length` until it is.
    auto: bool = false,
    /// `none`: no size of its own, as if it were empty; else `length`,
    /// in CSS pixels.
    none: bool = true,
    length: f32 = 0,
};

/// What contains an element's layout and painting, and what makes it a
/// container that `@container` and the `cq` units ask (CSS Containment 2
/// and 3): row 13's properties, none of them inherited. Since 1.15
/// (E49).
pub const Containment = extern struct {
    /// `contain`'s `CSSCN_*`, as given: `container-type` and
    /// `content-visibility` add theirs where the layout reads them.
    contain: u32 = 0,
    content_visibility: ContentVisibility = .visible,
    container_type: ContainerType = .normal,
    /// `contain-intrinsic-width` and `-height`; the logical longhands
    /// and `contain-intrinsic-size` set them.
    intrinsic_width: IntrinsicSize = .{},
    intrinsic_height: IntrinsicSize = .{},
    /// `container-name`: its names as written, none for `none`.
    container_name_count: u32 = 0,
    container_names: ?[*]const [*:0]const u8 = null,
    /// The style asked a size container's size - an `@container`
    /// rule's size query, a `cq` unit -: the element is to be styled
    /// again once the container is laid out
    /// (`ElementFlags.container_laid`), and whenever its size changes.
    queried: bool = false,
    /// `container-type`'s `anchored`, alone or with `size` or
    /// `inline-size` (`container_type`): `@container anchored()` asks
    /// it which of its `position-try-fallbacks` it was laid out by.
    /// Since 1.42.
    container_anchored: bool = false,
    /// `scroll-marker-group`. Not inherited. Since 1.47.
    scroll_marker_group: ScrollMarkerGroup = .{},
    /// `scroll-target-group: auto`: the links inside it are scroll
    /// markers, `:target-current` where their target is scrolled to.
    /// Not inherited. Since 1.47.
    scroll_target_group_auto: bool = false,
};

/// Where `scroll-marker-group` puts a scroll container's
/// `::scroll-marker-group`. Since 1.47.
pub const ScrollMarkerPlace = enum(u8) { none, before, after };

/// `scroll-marker-group` (CSS Overflow 5): none, or where a scroll
/// container's `::scroll-marker-group` goes (before or after it), and
/// whether its markers are links or tabs (`after` alone is links). Since 1.47.
pub const ScrollMarkerGroup = extern struct {
    place: ScrollMarkerPlace = .none,
    tabs: bool = false,
};

// --- columns and breaks (1.16) ---------------------------------------------------------

/// `column-fill`: the columns' content balanced among them, or filled
/// one after the other (`auto`). Since 1.16.
pub const ColumnFill = enum(u8) { balance, auto, balance_all };

/// `break-before` and `break-after` (CSS Fragmentation 3): where a box
/// may, must or must not be broken from the one before or after it;
/// `page-break-before` and `-after`'s `always` is `page`. Since 1.16.
pub const BreakBetween = enum(u8) { auto, avoid, always, all, avoid_page, page, left, right, recto, verso, avoid_column, column, avoid_region, region };

/// `break-inside`: whether a box may be broken inside. Since 1.16.
pub const BreakInside = enum(u8) { auto, avoid, avoid_page, avoid_column, avoid_region };

/// The columns an element lays its content out in (CSS Multi-column
/// Layout 1), and where boxes may be broken across columns and pages
/// (CSS Fragmentation 3): row 14's properties. `widows` and `orphans`
/// are inherited, the others not; `column-gap` is the layout group's.
/// Since 1.16 (E51).
pub const Columns = extern struct {
    /// `column-count`: as many columns at most; 0 for `auto`.
    count: u32 = 0,
    /// `column-width`: each column as wide as this at least, in CSS
    /// pixels; `width_auto` for `auto`.
    width_auto: bool = true,
    width: f32 = 0,
    /// `column-rule-width`, in pixels - 0 where its style is `none` or
    /// `hidden` -, `-style` and `-color` (`currentcolor` the element's
    /// colour): the rule between two columns. Since 1.42 the first
    /// value of each list `Gaps.column` keeps, so a reader older than
    /// 1.42 draws a multi-column container's rules as before.
    rule_width: f32 = 3,
    rule_style: BorderStyle = .none,
    rule_color: Colour = .{ .current = true },
    /// `column-span: all`: the box spans the columns of the multi-column
    /// container it is in.
    span_all: bool = false,
    fill: ColumnFill = .balance,
    break_before: BreakBetween = .auto,
    break_after: BreakBetween = .auto,
    break_inside: BreakInside = .auto,
    /// `widows` and `orphans`: the fewest of a block's lines left at the
    /// top of a column or page after a break, and at its bottom before.
    widows: u32 = 2,
    orphans: u32 = 2,
    /// `box-decoration-break: clone`: each piece of a box broken across
    /// columns, pages or lines has its own borders, padding and
    /// background; `slice` cuts the box's through.
    decoration_clone: bool = false,
    /// `column-height` (CSS Multi-column Layout 2): each column as high
    /// as this, in CSS pixels; `height_auto` for `auto`, the columns as
    /// high as the container's height or as balancing makes them. A
    /// value not `auto` makes the element a multi-column container too.
    /// Since 1.34.
    height_auto: bool = true,
    height: f32 = 0,
    /// `column-wrap` (CSS Multi-column Layout 2): whether more columns
    /// than fit are put in further rows below (`wrap`) or beside the
    /// last (`nowrap`); `auto` is `wrap` where `column-height` is not
    /// `auto`, else `nowrap`. Since 1.34.
    wrap: ColumnWrap = .auto,
};

/// `column-wrap`: see `Columns.wrap`. Since 1.34.
pub const ColumnWrap = enum(u8) { auto, nowrap, wrap };

// --- gap decorations (1.42) ----------------------------------------------------------

/// A list of one of a gap rule's values, as `column-rule-width`,
/// `-style` and `-color` and their `row-` forms keep it: `repeat(n, ...)`
/// written out, then `items[auto_at .. auto_at + auto_count]` the
/// values of `repeat(auto, ...)` - 0 for none -, the gaps before it
/// taking the values before it in turn and those after it the values
/// after it, counted from the end; past a list with no `auto` the
/// list again from its start. Since 1.42.
pub fn GapList(comptime T: type) type {
    return extern struct {
        count: u32 = 0,
        items: ?[*]const T = null,
        auto_at: u32 = 0,
        auto_count: u32 = 0,
    };
}

/// `column-rule-break` and `row-rule-break`: where a rule is broken -
/// `normal` at the crossings with the other axis's gaps where items are
/// on both sides, `none` never, `intersection` at every crossing. Since
/// 1.42.
pub const RuleBreak = enum(u8) { normal, none, intersection };

/// An inset of a rule's end: `overlap-join` (the rule taken to the far
/// side of the crossing gap), or a length-percentage of the crossing
/// gap's width. Since 1.42.
pub const RuleInset = extern struct {
    overlap_join: bool = false,
    value: LengthPercentage = .{},
};

/// `column-rule-visibility-items` and `row-rule-visibility-items`:
/// which stretches of a gap get a rule - all (`normal` and `all`),
/// only those with items on both sides (`between`), or with an item on
/// one side at least (`around`). Since 1.42.
pub const RuleVisibility = enum(u8) { normal, all, around, between };

/// `rule-overlap`: which axis's rules are drawn over the other's where
/// they cross. Since 1.42.
pub const RuleOverlap = enum(u8) { row_over_column, column_over_row };

/// The rules of one axis's gaps: between columns (`Gaps.column`) or
/// rows (`Gaps.row`). Since 1.42.
pub const GapRules = extern struct {
    /// In CSS pixels, each as written: not 0 where the style is `none`.
    widths: GapList(f32) = .{},
    styles: GapList(BorderStyle) = .{},
    colours: GapList(Colour) = .{},
    rule_break: RuleBreak = .normal,
    /// The ends' insets where a rule meets the container's edge (`cap`)
    /// and where it meets a crossing gap (`junction`); start then end.
    cap: [2]RuleInset = .{ .{}, .{} },
    junction: [2]RuleInset = .{ .{}, .{} },
    visibility: RuleVisibility = .normal,
};

/// What is drawn in the gaps of a grid, flex or multi-column
/// container. Not inherited. Since 1.42.
pub const Gaps = extern struct {
    column: GapRules = .{},
    row: GapRules = .{},
    overlap: RuleOverlap = .row_over_column,
};

/// The gaps of a style that draws none. Since 1.42.
pub const no_gaps = Gaps{};

// --- animations and transitions (1.17) ------------------------------------------------

/// What an easing function is (CSS Easing 2): one of the keywords'
/// curves, `cubic-bezier()`, `steps()`, or `linear()` with its stops.
/// `step-start` and `step-end` are `steps(1, start)` and `steps(1)`.
/// Since 1.17.
pub const EasingKind = enum(u8) { linear, ease, ease_in, ease_out, ease_in_out, cubic_bezier, steps, stops };

/// `steps()`'s position: where the jumps are. `start` and `end` are
/// `jump-start` and `jump-end`, kept apart as written. Since 1.17.
pub const StepPosition = enum(u8) { end, start, jump_start, jump_end, jump_none, jump_both };

/// A stop of `linear()`: its output at its input, a progress from 0 to
/// 1 - the percentage given, or one worked out between the stops beside
/// it. A stop given two percentages is two. Since 1.17.
pub const LinearStop = extern struct {
    output: f32 = 0,
    input: f32 = 0,
};

/// An easing function: how an animation's or a transition's progress is
/// eased. Since 1.17.
pub const Easing = extern struct {
    kind: EasingKind = .ease,
    position: StepPosition = .end,
    /// `steps()`'s count of steps, 1 at least (2 for `jump-none`).
    steps: u32 = 1,
    /// `cubic-bezier()`'s control points: x1, y1, x2, y2.
    x1: f32 = 0,
    y1: f32 = 0,
    x2: f32 = 0,
    y2: f32 = 0,
    /// `linear()`'s stops, two at least, their inputs in order.
    stop_count: u32 = 0,
    stops: ?[*]const LinearStop = null,
};

/// `animation-direction`. Since 1.17.
pub const AnimationDirection = enum(u8) { normal, reverse, alternate, alternate_reverse };

/// `animation-play-state`. Since 1.17.
pub const PlayState = enum(u8) { running, paused };

/// `animation-fill-mode`. Since 1.17.
pub const FillMode = enum(u8) { none, forwards, backwards, both };

/// `animation-composition`: how an animation's values are put together
/// with what is beneath them. Since 1.17.
pub const Composition = enum(u8) { replace, add, accumulate };

/// `transition-behavior`: whether a property that is not interpolated
/// is transitioned all the same, flipping at the middle. Since 1.17.
pub const TransitionBehavior = enum(u8) { normal, allow_discrete };

/// The axis a scroll or view timeline follows. Since 1.17.
pub const TimelineAxis = enum(u8) { block, @"inline", x, y };

/// Whose scrolling `scroll()` follows: the nearest box that scrolls
/// around the element, the root's, or the element's own. Since 1.17.
pub const Scroller = enum(u8) { nearest, root, self };

/// `animation-timeline`'s kind: the document's time (`auto`), none, a
/// timeline named by a `scroll-timeline` or `view-timeline`, or one of
/// `scroll()` and `view()`. Since 1.17.
pub const TimelineKind = enum(u8) { auto, none, named, scroll, view };

/// An inset of a view timeline: `auto`, or a length or percentage of the
/// scroll container's box. Since 1.17.
pub const Inset = extern struct {
    auto: bool = true,
    length: LengthPercentage = .{},
};

/// `view-timeline-inset`'s two: at the start of the axis and at its end
/// (the second the first where only one is given). Since 1.17.
pub const ViewInset = extern struct {
    start: Inset = .{},
    end: Inset = .{},
};

/// An animation's timeline. Since 1.17.
pub const Timeline = extern struct {
    kind: TimelineKind = .auto,
    /// `scroll()`'s and `view()`'s axis.
    axis: TimelineAxis = .block,
    /// `scroll()`'s scroller.
    scroller: Scroller = .nearest,
    /// The `<dashed-ident>` of a named timeline.
    name: ?[*:0]const u8 = null,
    /// `view()`'s insets.
    inset: ViewInset = .{},
};

/// A named range of a view timeline (CSS Scroll-driven Animations 1
/// §4.4); `normal` for none: the timeline's whole range. Since 1.17.
pub const RangeName = enum(u8) { normal, cover, contain, entry, exit, entry_crossing, exit_crossing, scroll };

/// `animation-range-start` and `-end`: an edge of the part of the
/// timeline the animation runs in, a named range's start or end moved by
/// `offset` (a percentage of the range); `normal` for the timeline's own.
/// `given` says an offset was written. Since 1.17.
pub const RangeEdge = extern struct {
    name: RangeName = .normal,
    given: bool = false,
    offset: LengthPercentage = .{},
};

/// The animations an element runs, its transitions, and the scroll and
/// view timelines it names (CSS Animations 1 and 2, CSS Transitions 1
/// and 2, CSS Scroll-driven Animations 1): row 15's properties, none of
/// them inherited. Each list holds its longhand's items as written; the
/// animations are as many as `animation-name` has, and a list with fewer
/// is taken again from its first. A count of 0 is the initial value
/// alone - `none`, `auto`, `ease`, 1, `normal`, `running`, 0s, `none`,
/// `replace`, `auto`, `normal`, `normal`, `all`, 0s, `ease`, 0s,
/// `normal`, `none`, `block`, `none`, `block`, `auto`. Times are in
/// seconds. Since 1.17 (E52).
pub const Animations = extern struct {
    /// `animation-name`: each a `@keyframes` rule's name, null for
    /// `none`.
    name_count: u32 = 0,
    names: ?[*]const ?[*:0]const u8 = null,
    /// `animation-duration`: a time not below 0, or -1 for `auto` (0s
    /// with the document's timeline, the whole of any other).
    duration_count: u32 = 0,
    durations: ?[*]const f32 = null,
    easing_count: u32 = 0,
    easings: ?[*]const Easing = null,
    /// `animation-iteration-count`: infinity for `infinite`.
    iteration_count: u32 = 0,
    iterations: ?[*]const f32 = null,
    direction_count: u32 = 0,
    directions: ?[*]const AnimationDirection = null,
    play_state_count: u32 = 0,
    play_states: ?[*]const PlayState = null,
    delay_count: u32 = 0,
    delays: ?[*]const f32 = null,
    fill_mode_count: u32 = 0,
    fill_modes: ?[*]const FillMode = null,
    composition_count: u32 = 0,
    compositions: ?[*]const Composition = null,
    timeline_count: u32 = 0,
    timelines: ?[*]const Timeline = null,
    range_start_count: u32 = 0,
    range_starts: ?[*]const RangeEdge = null,
    range_end_count: u32 = 0,
    range_ends: ?[*]const RangeEdge = null,
    /// `transition-property`: the properties' names as written, in
    /// lower case where css.library knows them (a shorthand's stands for
    /// its longhands), null for `all`; `transition_none` for `none`,
    /// where the count is 0 too.
    transition_none: bool = false,
    transition_property_count: u32 = 0,
    transition_properties: ?[*]const ?[*:0]const u8 = null,
    transition_duration_count: u32 = 0,
    transition_durations: ?[*]const f32 = null,
    transition_easing_count: u32 = 0,
    transition_easings: ?[*]const Easing = null,
    transition_delay_count: u32 = 0,
    transition_delays: ?[*]const f32 = null,
    transition_behavior_count: u32 = 0,
    transition_behaviors: ?[*]const TransitionBehavior = null,
    /// `scroll-timeline-name` and `-axis`: the scroll timelines the
    /// element names, null for `none`.
    scroll_timeline_name_count: u32 = 0,
    scroll_timeline_names: ?[*]const ?[*:0]const u8 = null,
    scroll_timeline_axis_count: u32 = 0,
    scroll_timeline_axes: ?[*]const TimelineAxis = null,
    /// `view-timeline-name`, `-axis` and `-inset`: its view timelines.
    view_timeline_name_count: u32 = 0,
    view_timeline_names: ?[*]const ?[*:0]const u8 = null,
    view_timeline_axis_count: u32 = 0,
    view_timeline_axes: ?[*]const TimelineAxis = null,
    view_timeline_inset_count: u32 = 0,
    view_timeline_insets: ?[*]const ViewInset = null,
    /// `timeline-scope`: the names of timelines its descendants name
    /// that are seen from the element's other descendants as well; `all`
    /// for every one of them.
    timeline_scope_all: bool = false,
    timeline_scope_count: u32 = 0,
    timeline_scope: ?[*]const [*:0]const u8 = null,
};

/// An element's computed style: the library's, kept until the cascade
/// is reset or given back. Each group is shared by the elements whose
/// values in it are the same. `custom`, the custom properties, is the
/// parent's when the element declares none, and one group for every
/// element that has none but the registered ones' initial values.
pub const Style = extern struct {
    font: *const Font,
    text: *const Text,
    list: *const List,
    painting: *const Painting,
    box: *const Box,
    edges: *const Edges,
    position: *const Position,
    background: *const Background,
    shape: *const Shape,
    generated: *const Generated,
    custom: *const Custom,
    /// Since 1.7.
    layout: *const Layout,
    /// Since 1.9.
    effects: *const Effects = &no_effects,
    /// Since 1.10.
    grid: *const Grid = &no_grid,
    /// Since 1.11.
    ui: *const UI = &no_ui,
    /// Since 1.15.
    containment: *const Containment = &no_containment,
    /// Since 1.16.
    columns: *const Columns = &no_columns,
    /// Since 1.17.
    animations: *const Animations = &no_animations,
    /// Since 1.42.
    gaps: *const Gaps = &no_gaps,
};

/// The effects group's initial values: what a style a program makes of
/// its own points to unless it sets one.
pub const no_effects = Effects{};

/// The grid group's initial values, as `no_effects` is the effects
/// group's.
pub const no_grid = Grid{};

/// The UI group's initial values, as `no_effects` is the effects group's.
pub const no_ui = UI{};

/// The containment group's initial values, as `no_effects` is the
/// effects group's.
pub const no_containment = Containment{};

/// The columns group's initial values, as `no_effects` is the effects
/// group's.
pub const no_columns = Columns{};

/// The animations group's initial values, as `no_effects` is the
/// effects group's.
pub const no_animations = Animations{};

// --- a page's own fonts (1.12) ----------------------------------------------------------

/// What a `@font-face` source is. Since 1.12.
pub const FontSourceKind = enum(u8) {
    /// `url()`: a file to fetch, its address read against
    /// `FontFace.base`.
    url,
    /// `local()`: a font of the system's by its full name or PostScript
    /// name.
    local,
};

/// The format a source's `format()` names; `none` where it names none.
/// Only the formats the library answers for are kept (`@supports
/// font-format()`): TrueType, OpenType, a collection of them, WOFF and
/// WOFF2.
pub const FontFormat = enum(u8) { none, collection, opentype, truetype, woff, woff2 };

/// The technologies a source's `tech()` names: only sources whose every
/// one is answered for are kept (`@supports font-tech()`).
pub const FontTechs = packed struct(u16) {
    features_opentype: bool = false,
    color_colrv0: bool = false,
    color_colrv1: bool = false,
    color_svg: bool = false,
    color_sbix: bool = false,
    color_cbdt: bool = false,
    variations: bool = false,
    palettes: bool = false,
    _: u8 = 0,
};

/// A source of a `@font-face`, in the order written. Since 1.12.
pub const FontSource = extern struct {
    kind: FontSourceKind,
    format: FontFormat = .none,
    techs: FontTechs = .{},
    /// The address as written, or the font's name.
    text: [*:0]const u8,
};

/// A range of code points of `unicode-range`, both ends in it.
pub const UnicodeRange = extern struct {
    first: u32,
    last: u32,
};

/// `font-display`: what is drawn while the font is fetched.
pub const FontDisplay = enum(u8) { auto, block, swap, fallback, optional };

/// What a face's descriptors left `auto`: the face is matched as if it
/// were the initial value (400, 100%, normal), and a variable font's
/// axes are not held to the range.
pub const FontFaceAuto = packed struct(u8) {
    weight: bool = true,
    width: bool = true,
    style: bool = true,
    _: u5 = 0,
};

/// A face a page's `@font-face` names, as `FontFace` answers it: one
/// whose rule holds - in the cascade's sheets, its media and conditions
/// true - with a family and a source the library answers for. The
/// ranges are in order, the lower first. Since 1.12.
pub const FontFace = extern struct {
    /// `font-family`: the name the page's `font-family` lists it by.
    family: [*:0]const u8,
    /// The address its sheet's `url()`s are read against
    /// (`CSSA_Address`); null for the document's.
    base: ?[*:0]const u8 = null,
    /// `src`, its entries the library does not answer for left out.
    source_count: u32,
    sources: [*]const FontSource,
    /// `font-weight`, from 1 to 1000.
    weight: [2]f32 = .{ 400, 400 },
    /// `font-width` (`font-stretch`), a percentage.
    width: [2]f32 = .{ 100, 100 },
    /// `font-style`; an `oblique`'s range of angles in degrees in
    /// `angle` (14 to 14 for `oblique` alone).
    style: FontStyleKind = .normal,
    angle: [2]f32 = .{ 0, 0 },
    auto: FontFaceAuto = .{},
    display: FontDisplay = .auto,
    /// `unicode-range`; none for every code point.
    range_count: u32 = 0,
    ranges: ?[*]const UnicodeRange = null,
    /// `font-feature-settings` of the face, in the order of their tags,
    /// each once; put before the element's own features.
    feature_count: u32 = 0,
    features: ?[*]const FeatureSetting = null,
    /// `font-variation-settings` of the face, in the order of their tags.
    variation_count: u32 = 0,
    variations: ?[*]const AxisSetting = null,
    /// `ascent-override`, `descent-override`, `line-gap-override`: a
    /// fraction of the font's size (0.9 for 90%); -1 for `normal`, the
    /// font's own.
    ascent_override: f32 = -1,
    descent_override: f32 = -1,
    line_gap_override: f32 = -1,
    /// `size-adjust`: the outlines and measures scaled, 1 for 100%.
    size_adjust: f32 = 1,
};

// --- anchor positioning (1.42) --------------------------------------------------------

/// A list of `<dashed-ident>`s as `anchor-name` and `anchor-scope` keep
/// them, each with its leading `--`. Since 1.42.
pub const AnchorNames = extern struct {
    count: u32 = 0,
    names: ?[*]const [*:0]const u8 = null,
};

/// `position-anchor`: the box an absolutely positioned box's `anchor()`,
/// `anchor-size()` and `position-area` are of where they name none.
/// `normal` is `auto` for a box with `position-area` or a popover's
/// implicit anchor, else `none`. Since 1.42.
pub const PositionAnchorKind = enum(u8) { normal, auto, none, name };
pub const PositionAnchor = extern struct {
    kind: PositionAnchorKind = .normal,
    /// The `<dashed-ident>` for `name`.
    name: ?[*:0]const u8 = null,
};

/// `anchor-scope`: `none`, `all`, or the names in `names`. Since 1.42.
pub const AnchorScope = extern struct {
    all: bool = false,
    names: AnchorNames = .{},
};

/// One `position-area` keyword (CSS Anchor Positioning 1 §3.1.1), as
/// Chrome 159 computes it: each axis's keyword kept, the physical,
/// logical, `self-` and `span-` forms apart. `none` is the absence of a
/// keyword: a second one left out, or `position-area: none` for both.
/// Since 1.42.
pub const AreaKeyword = enum(u8) {
    none,
    center,
    span_all,
    // the horizontal axis
    left,
    right,
    span_left,
    span_right,
    x_start,
    x_end,
    span_x_start,
    span_x_end,
    self_x_start,
    self_x_end,
    span_self_x_start,
    span_self_x_end,
    // the vertical axis
    top,
    bottom,
    span_top,
    span_bottom,
    y_start,
    y_end,
    span_y_start,
    span_y_end,
    self_y_start,
    self_y_end,
    span_self_y_start,
    span_self_y_end,
    // the logical axes
    block_start,
    block_end,
    span_block_start,
    span_block_end,
    inline_start,
    inline_end,
    span_inline_start,
    span_inline_end,
    self_block_start,
    self_block_end,
    span_self_block_start,
    span_self_block_end,
    self_inline_start,
    self_inline_end,
    span_self_inline_start,
    span_self_inline_end,
    // the axis the other keyword leaves
    start,
    end,
    span_start,
    span_end,
    self_start,
    self_end,
    span_self_start,
    span_self_end,
};

/// `position-area`: its two keywords as Chrome 159 computes and writes
/// them back - a horizontal keyword before a vertical one, a block one
/// before an inline one, a pair of `block-*` and `inline-*` keywords as
/// `start`/`end` ones (block first), two alike as one, `span-all`
/// beside a keyword of an axis left out -; `first` `none` for
/// `position-area: none`. A keyword alone of one axis spans all of the
/// other; `start`, `end`, `self-start`, `self-end` and their `span-`
/// forms alone stand for both axes, and beside `span-all` or `center`
/// are the block axis's where they come first. Since 1.42.
pub const PositionArea = extern struct {
    first: AreaKeyword = .none,
    second: AreaKeyword = .none,
};

/// `position-visibility`: `always` (all false), or when the box is not
/// drawn. Since 1.42.
pub const PositionVisibility = extern struct {
    /// `anchors-visible` (written by Chrome 159 as `anchor-visible`, the
    /// initial value): not drawn while its default anchor is clipped away
    /// or hidden.
    anchors_visible: bool = true,
    /// `no-overflow`: not drawn while it overflows its inset-modified
    /// containing block.
    no_overflow: bool = false,
    /// `anchor-valid`: not drawn while its default anchor is not found,
    /// where its `anchor()`, `anchor-size()`, `position-area` or
    /// `anchor-center` ask for the default anchor (Chrome 159).
    anchor_valid: bool = false,
};

/// `Position.anchored`'s bits beyond the four insets'. Since 1.42.
pub const CSS_ANCHORED_SIZE: u8 = 1 << 4;
pub const CSS_ANCHORED_MARGIN: u8 = 1 << 5;

/// What an `anchor()` asks: the side (a percentage of the way from the
/// start, `inside`/`outside` and the logical sides worked out by the
/// library against `AnchorQuery.axis`'s writing mode), or what
/// `anchor-size()` asks. Since 1.42.
pub const AnchorAsk = extern struct {
    kind: enum(u8) { side, size } = .side,
    /// For a side: 0 the anchor's start edge on the inset's axis, 100 its
    /// end, 50 `center`, a percentage as written.
    percent: f32 = 0,
    /// For a size: the anchor's width (false) or its height (true), the
    /// logical sizes worked out against the box's writing mode.
    vertical: bool = false,
};

/// The layout's answer to a calculation's anchor queries (`CalcValueWith`):
/// `function` gives the position on the inset's axis, in CSS pixels from
/// the containing block's start edge, or the size the ask names; null for
/// no such anchor (none of that name in scope, laid out after the box, or
/// not acceptable to it). `axis` is the inset's: 0 horizontal, 1
/// vertical; `rtl` and `vertical_lr` the box's writing mode, which
/// `start`/`end`/`self-*` and `inside`/`outside` are read by. Since 1.42.
pub const AnchorQuery = extern struct {
    function: *const fn (context: ?*anyopaque, name: ?[*:0]const u8, ask: *const AnchorAsk) callconv(.c) ?*const f32,
    context: ?*anyopaque = null,
    axis: u8 = 0,
    /// Which inset it is for: 0 top, 1 right, 2 bottom, 3 left - what
    /// `inside` and `outside` turn on; 4 for a size or margin.
    side: u8 = 4,
    rtl: bool = false,
    vertical_lr: bool = false,
};

/// A `try-tactic` of `position-try-fallbacks`, a bit each. Since 1.42.
pub const CSS_TRY_FLIP_BLOCK: u8 = 1 << 0;
pub const CSS_TRY_FLIP_INLINE: u8 = 1 << 1;
pub const CSS_TRY_FLIP_START: u8 = 1 << 2;
pub const CSS_TRY_FLIP_X: u8 = 1 << 3;
pub const CSS_TRY_FLIP_Y: u8 = 1 << 4;

/// `position-try-order`. Since 1.42.
pub const PositionTryOrder = enum(u8) { normal, most_width, most_height, most_block_size, most_inline_size };

// --- counter styles (1.41) ---------------------------------------------------------------

/// How a counter style makes a value's representation (CSS Counter Styles 3
/// §3.1 `system`), and the predefined styles worked out by an algorithm of
/// their own (§7.1-7.3: the Chinese, Japanese and Korean longhand styles,
/// Ethiopic numbering; Blink's `hebrew` from 0 to 999999 and its
/// Armenian styles from 1 to 99999999, which CSS Counter Styles 3 writes
/// as additive tables to 10999 and 9999). A value a later revision adds
/// is to be read as `numeric` over `symbols`. Since 1.41.
pub const CounterSystem = enum(u8) {
    cyclic,
    numeric,
    alphabetic,
    symbolic,
    additive,
    fixed,
    japanese_informal,
    japanese_formal,
    korean_hangul_formal,
    korean_hanja_informal,
    korean_hanja_formal,
    simp_chinese_informal,
    simp_chinese_formal,
    trad_chinese_informal,
    trad_chinese_formal,
    ethiopic_numeric,
    /// `hebrew`: below 1000 the letters of the hundreds - 400 as often
    /// as it goes in -, the tens and the ones, 15 and 16 as 9+6 and 9+7;
    /// the thousands so and a geresh (U+05F3) before the rest; 0 אפס.
    hebrew,
    /// `lower-armenian`: the letters of the thousands, hundreds, tens and
    /// ones from U+0561; past 9999 the ten thousands so before the rest,
    /// each of their letters followed by a circumflex (U+0302).
    lower_armenian,
    /// `upper-armenian` and `armenian`: so from U+0531.
    upper_armenian,
};

/// One of `additive-symbols`' tuples: a weight and its symbol. Since 1.41.
pub const AdditiveSymbol = extern struct {
    weight: u32 = 0,
    symbol: [*:0]const u8 = "",
};

/// `speak-as` (§3.11). Since 1.41.
pub const SpeakAs = enum(u8) { auto, bullets, numbers, words, spell_out };

/// A counter style as `CounterStyle` answers it: a `@counter-style` rule's
/// descriptors with `extends` worked out - the extended style's taken, the
/// rule's own over them -, a predefined style's from the library's own
/// rules (CSS Counter Styles 3 §6-7, as Blink has them: the Japanese
/// styles `additive` over their ideographs), or a `symbols()` function's
/// anonymous style (§6.1: its prefix empty and its suffix a space, its
/// `fixed` from 1). Strings are UTF-8, pictures (`<image>` symbols) left
/// out. Since 1.41.
pub const CounterStyle = extern struct {
    /// The name it was asked by: a predefined one in lower case, an
    /// author's as written, a `symbols()` function as `ListStyleType.name`
    /// holds it.
    name: [*:0]const u8 = "decimal",
    system: CounterSystem = .numeric,
    /// `system: fixed`'s first symbol value.
    first_value: i32 = 1,
    /// `symbols`, in their order.
    symbol_count: u32 = 0,
    symbols: ?[*]const [*:0]const u8 = null,
    /// `additive-symbols`, their weights falling.
    additive_count: u32 = 0,
    additive_symbols: ?[*]const AdditiveSymbol = null,
    /// `negative`: put before and after a negative value's representation.
    negative_before: [*:0]const u8 = "-",
    negative_after: [*:0]const u8 = "",
    /// `prefix` and `suffix`: around a marker's representation, not a
    /// `counter()`'s.
    prefix: [*:0]const u8 = "",
    suffix: [*:0]const u8 = ". ",
    /// `range`: the values the style represents, pairs of the lowest and
    /// the highest (`infinite` as the i32's end); none for `auto`, the
    /// system's own range (§3.5).
    range_count: u32 = 0,
    ranges: ?[*]const [2]i32 = null,
    /// `pad`: the fewest symbols a representation has, and what fills it
    /// up before it; 0 for none.
    pad_length: u32 = 0,
    pad_symbol: [*:0]const u8 = "",
    /// `fallback`, worked out: what a value out of range or one the system
    /// cannot represent takes. Null for `decimal`, which the caller knows.
    /// A loop of fallbacks ends in null.
    fallback: ?*const CounterStyle = null,
    /// `speak-as`, as the rule writes it or the style it extends.
    speak_as: SpeakAs = .auto,
    /// Whether a list item's marker of the style is a symbol painted as a
    /// shape rather than written as text, as Blink paints its symbol
    /// markers: `disc`, `circle`, `square`, `disclosure-open` and
    /// `disclosure-closed`, and a rule that extends one of the two
    /// triangles - a triangle turned as the text runs, its prefix and
    /// suffix neither drawn nor measured. A rule that extends `disc`,
    /// `circle` or `square` is written as text, as Chrome 159 writes it.
    symbol_marker: bool = false,
};
