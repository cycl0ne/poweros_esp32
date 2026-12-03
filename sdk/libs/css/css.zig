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
/// advances for `ex`, `cap`, `ch` and `ic`.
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
/// for the units that need the font. Each in pixels at `size`; zero for
/// what the font cannot say (CSS's fallbacks are used then).
pub const FontMetrics = extern struct {
    /// The height of a lower-case x (`ex`).
    x_height: f32 = 0,
    /// The height of a capital (`cap`).
    cap_height: f32 = 0,
    /// The advance of `0` (`ch`).
    zero_advance: f32 = 0,
    /// The advance of `水` (`ic`).
    ideograph_advance: f32 = 0,
};

/// What the cascade calls for a font's measures: the element's computed
/// font, and its size in pixels. True when `metrics` was filled.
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

/// The states selectors ask about. `:visited` is never matched.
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
    host: bool = false,
    _: u26 = 0,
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
    /// A size container's size, once laid out (row 13); zero before.
    container_width: f32 = 0,
    container_height: f32 = 0,
};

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
    _: u28 = 0,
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
    /// that inherits it takes its own.
    current: bool = false,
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
    /// The family's name; for a generic family its keyword.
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

/// The font group: inherited.
pub const Font = extern struct {
    families: [*]const Family,
    family_count: u32,
    /// In pixels.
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
};

pub const Direction = enum(u8) { ltr, rtl };
pub const WritingMode = enum(u8) { horizontal_tb, vertical_rl, vertical_lr, sideways_rl, sideways_lr };
pub const TextOrientation = enum(u8) { mixed, upright, sideways };
pub const TextAlign = enum(u8) { start, end, left, right, center, justify, match_parent };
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
};

pub const BoxSizing = enum(u8) { content_box, border_box };
pub const Overflow = enum(u8) { visible, hidden, clip, scroll, auto };
pub const UnicodeBidi = enum(u8) { normal, embed, isolate, bidi_override, isolate_override, plaintext };
pub const AlignContent = enum(u8) { normal, start, end, center, flex_start, flex_end, baseline, first_baseline, last_baseline, space_between, space_around, space_evenly, stretch };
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

pub const TransformOrigin = extern struct {
    x: LengthPercentage = .{ .percent = 50, .kind = .percentage },
    y: LengthPercentage = .{ .percent = 50, .kind = .percentage },
    z: f32 = 0,
};

/// A transform function as it computes (1.2), the one of each kind
/// standing for its `X` and `Y` forms: `translateX(5px)` is a `translate`
/// of 5 pixels and 0, `scaleY(2)` a `scale` of 1 and 2, `skewX(10deg)` a
/// `skew` of 10 and 0 degrees.
pub const TransformKind = enum(u8) { matrix, translate, scale, rotate, skew };
pub const Transform = extern struct {
    kind: TransformKind,
    /// A translation's two lengths; a percentage is of the size of the
    /// box it is the transform of, which the layout knows.
    x: LengthPercentage = .{},
    y: LengthPercentage = .{},
    /// The numbers: a matrix's `a b c d e f`, a scale's two factors, a
    /// rotation's angle, a skew's two angles; angles in degrees, and the
    /// numbers a kind does not use 0. Sixteen, room for the three
    /// dimensional functions to come (row 16 of the plan).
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
};

/// Where a box is put; not inherited. `position` and `z-index` come with
/// row 6.
pub const Position = extern struct {
    /// `top`, `right`, `bottom`, `left`: auto or a length-percentage.
    inset: [4]Size = .{ .{}, .{}, .{}, .{} },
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
    /// colour as CSS Color 4 writes a computed one.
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
pub const AlignKind = enum(u8) { auto, normal, stretch, baseline, last_baseline, space_between, space_around, space_evenly, center, start, end, self_start, self_end, flex_start, flex_end, left, right, anchor_center, legacy };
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
    /// column when vertical -, or, vertical and with `-webkit-line-clamp`,
    /// a block (display `flow-root`) whose lines are clamped there.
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
};
