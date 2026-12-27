// SPDX-License-Identifier: MIT
//! The properties css.library knows, each with its grammar as its
//! specification writes it, whether it is inherited, its initial value,
//! and - for a shorthand - the longhands it sets and how; for a logical
//! property, the physical one it stands for in each writing mode.
//!
//! The table holds what rows 1, 2 and 4 of the plan need: the colours,
//! the font and its units, the logical properties and their physical
//! ones, what svg.datatype styles, and the normal flow's - display, the
//! box, text, decorations, lists, counters and generated content, and
//! the backgrounds with their pictures (E29). Later rows add their
//! properties at its end.
//!
//! A declaration is read here (`parse`): a CSS-wide keyword alone; a
//! value with `var()` or `env()` in it, kept as its component values
//! until the element it applies to is styled; or a value matched against
//! the grammar, a shorthand's split among its longhands.

const std = @import("std");
const grid = @import("grid.zig");
const memory_module = @import("memory.zig");
const Memory = memory_module.Memory;
const List = memory_module.List;
const syntax = @import("syntax.zig");
const grammar = @import("grammar.zig");
const values_module = @import("values.zig");
const calc = @import("calc.zig");
const anchors = @import("anchors.zig");
const custom = @import("custom.zig");
const compile = grammar.compile;
const Node = grammar.Node;

pub const Error = error{OutOfMemory};

/// A property's index in the table.
pub const Id = u16;

/// How a shorthand's value is shared among its longhands.
pub const Expand = enum(u8) {
    /// Each longhand named in the grammar (`<'x'>`) takes what matched
    /// it, the others their initial values; `map` may send one to
    /// several.
    parts,
    /// One to four values: top, right, bottom, left.
    sides,
    /// One or two values: the first longhand, the second.
    pair,
    /// Read by the shorthand's own code (`font`, `border-radius` ...).
    special,
};

/// A logical property's physical counterparts: which of a set of four
/// sides (or two axes) it is.
pub const Logical = struct {
    /// The physical properties, top, right, bottom, left (or width and
    /// height for an axis).
    physical: []const []const u8,
    which: Flow,
};

/// A side or axis named by the flow: block or inline, start or end; or
/// a corner, block side first.
pub const Flow = enum(u8) {
    block_start,
    block_end,
    inline_start,
    inline_end,
    block_axis,
    inline_axis,
    start_start,
    start_end,
    end_start,
    end_end,
};

pub const Map = struct { from: []const u8, to: []const []const u8 };

pub const Property = struct {
    name: []const u8,
    grammar: Node,
    inherited: bool = false,
    /// The initial value as CSS writes it.
    initial: []const u8 = "",
    /// A shorthand's longhands: all it sets, in order.
    longhands: []const []const u8 = &.{},
    expand: Expand = .parts,
    map: []const Map = &.{},
    logical: ?Logical = null,
    /// Another name for a property: the value is read as that one's.
    alias_of: ?[]const u8 = null,

    pub fn isShorthand(property: *const Property) bool {
        return property.longhands.len != 0;
    }
};

fn long(comptime name: []const u8, comptime inherited: bool, comptime initial: []const u8, comptime text: []const u8) Property {
    return .{ .name = name, .grammar = compile(text), .inherited = inherited, .initial = initial };
}

fn short(comptime name: []const u8, comptime text: []const u8, comptime longhands: []const []const u8, comptime expand: Expand) Property {
    return .{ .name = name, .grammar = compile(text), .longhands = longhands, .expand = expand };
}

fn mapped(comptime name: []const u8, comptime text: []const u8, comptime longhands: []const []const u8, comptime map: []const Map) Property {
    return .{ .name = name, .grammar = compile(text), .longhands = longhands, .map = map };
}

fn alias(comptime name: []const u8, comptime of: []const u8) Property {
    return .{ .name = name, .grammar = compile("<'" ++ of ++ "'>"), .alias_of = of };
}

fn logicalOf(comptime name: []const u8, comptime of: []const u8, comptime physical: []const []const u8, comptime which: Flow) Property {
    return .{ .name = name, .grammar = compile("<'" ++ of ++ "'>"), .logical = .{ .physical = physical, .which = which } };
}

fn sideNames(comptime prefix: []const u8, comptime suffix: []const u8) []const []const u8 {
    return &.{ prefix ++ "top" ++ suffix, prefix ++ "right" ++ suffix, prefix ++ "bottom" ++ suffix, prefix ++ "left" ++ suffix };
}

const margins = sideNames("margin-", "");
const paddings = sideNames("padding-", "");
const insets: []const []const u8 = &.{ "top", "right", "bottom", "left" };
const border_widths = sideNames("border-", "-width");
const border_styles = sideNames("border-", "-style");
const border_colours = sideNames("border-", "-color");
const radii: []const []const u8 = &.{ "border-top-left-radius", "border-top-right-radius", "border-bottom-right-radius", "border-bottom-left-radius" };
/// The corners' shapes, in the radii's order (1.43).
const corner_shapes: []const []const u8 = &.{ "corner-top-left-shape", "corner-top-right-shape", "corner-bottom-right-shape", "corner-bottom-left-shape" };
const sizes: []const []const u8 = &.{ "width", "height" };
const min_sizes: []const []const u8 = &.{ "min-width", "min-height" };
const max_sizes: []const []const u8 = &.{ "max-width", "max-height" };
/// `overflow`'s axes, for `overflow-inline` and `overflow-block` (r36).
const overflows: []const []const u8 = &.{ "overflow-x", "overflow-y" };
/// `rule`'s longhands, both axes' rules (1.42).
const gap_rule_longhands: []const []const u8 = &.{ "column-rule-width", "column-rule-style", "column-rule-color", "row-rule-width", "row-rule-style", "row-rule-color" };
/// `rule-inset`'s, both axes' four insets (1.42).
const gap_inset_longhands: []const []const u8 = &.{
    "column-rule-inset-cap-start", "column-rule-inset-cap-end", "column-rule-inset-junction-start", "column-rule-inset-junction-end",
    "row-rule-inset-cap-start",    "row-rule-inset-cap-end",    "row-rule-inset-junction-start",    "row-rule-inset-junction-end",
};
const mask_longhands: []const []const u8 = &.{
    "mask-image", "mask-position", "mask-size", "mask-repeat", "mask-origin", "mask-clip", "mask-composite", "mask-mode",
};
const scroll_paddings = sideNames("scroll-padding-", "");
const scroll_margins = sideNames("scroll-margin-", "");
const overscrolls: []const []const u8 = &.{ "overscroll-behavior-x", "overscroll-behavior-y" };
const intrinsic_sizes: []const []const u8 = &.{ "contain-intrinsic-width", "contain-intrinsic-height" };
const grid_template_longhands: []const []const u8 = &.{ "grid-template-rows", "grid-template-columns", "grid-template-areas" };
const grid_longhands: []const []const u8 = &.{ "grid-template-rows", "grid-template-columns", "grid-template-areas", "grid-auto-rows", "grid-auto-columns", "grid-auto-flow" };
/// `animation`'s longhands: those its items give, in the grammar's
/// order, then those it sets to their initial values.
const animation_longhands: []const []const u8 = &.{
    "animation-duration",  "animation-timing-function", "animation-delay",      "animation-iteration-count",
    "animation-direction", "animation-fill-mode",       "animation-play-state", "animation-name",
    "animation-timeline",  "animation-range-start",     "animation-range-end",  "animation-composition",
};

/// `transition`'s longhands, in the grammar's order.
const transition_longhands: []const []const u8 = &.{
    "transition-duration", "transition-timing-function", "transition-delay", "transition-behavior", "transition-property",
};

const background_longhands: []const []const u8 = &.{
    "background-color",  "background-image",      "background-position-x", "background-position-y", "background-size",
    "background-repeat", "background-attachment", "background-origin",     "background-clip",
};

/// Each logical property of a set of four sides: block-start, block-end,
/// inline-start and inline-end.
fn logicalSides(comptime prefix: []const u8, comptime suffix: []const u8, comptime of: []const u8, comptime physical: []const []const u8) [4]Property {
    return .{
        logicalOf(prefix ++ "block-start" ++ suffix, of, physical, .block_start),
        logicalOf(prefix ++ "block-end" ++ suffix, of, physical, .block_end),
        logicalOf(prefix ++ "inline-start" ++ suffix, of, physical, .inline_start),
        logicalOf(prefix ++ "inline-end" ++ suffix, of, physical, .inline_end),
    };
}

const size_grammar = "auto | <length-percentage [0,∞]> | min-content | max-content | fit-content | fit-content( <length-percentage [0,∞]> ) | stretch | -webkit-fill-available";
const max_size_grammar = "none | <length-percentage [0,∞]> | min-content | max-content | fit-content | fit-content( <length-percentage [0,∞]> ) | stretch | -webkit-fill-available";
const opacity_grammar = "<number> | <percentage>";
const border_style_grammar = "<line-style>";
/// `break-before` and `break-after` as Chrome 159 takes them: not
/// CSS Fragmentation 4's `always` and `all`, nor regions' words (since
/// 1.41) - `page-break-before: always` is `page` still.
const break_between_grammar = "auto | avoid | avoid-page | page | left | right | recto | verso | avoid-column | column";
const border_width_grammar = "<line-width>";

/// The properties: longhands, their logical forms, shorthands, aliases.
pub const table = [_]Property{
    // Colour (CSS Color 4 and 5, CSS Color Adjustment).
    long("color", true, "canvastext", "<color>"),
    long("color-scheme", true, "normal", "normal | [ light | dark | <custom-ident !normal !light !dark !only> ]+ && only?"),
    long("opacity", false, "1", opacity_grammar),

    // Fonts (CSS Fonts 4).
    long("font-family", true, "serif", "[ <generic-family> | <family-name> ]#"),
    long("font-size", true, "medium", "<absolute-size> | <relative-size> | <length-percentage [0,∞]> | math"),
    long("font-weight", true, "normal", "<font-weight-absolute> | bolder | lighter"),
    long("font-style", true, "normal", "normal | italic | oblique <angle [-90deg,90deg]>?"),
    // With SVG 1.1's `narrower` and `wider` (E25): the keyword's width
    // next to the parent's.
    long("font-width", true, "normal", "normal | <percentage [0,∞]> | ultra-condensed | extra-condensed | condensed | semi-condensed | semi-expanded | expanded | extra-expanded | ultra-expanded | narrower | wider"),
    long("line-height", true, "normal", "normal | <number [0,∞]> | <length-percentage [0,∞]>"),
    long("font-size-adjust", true, "none", "none | [ ex-height | cap-height | ch-width | ic-width | ic-height ]? [ from-font | <number [0,∞]> ]"),
    long("font-optical-sizing", true, "auto", "auto | none"),
    long("font-variation-settings", true, "normal", "normal | [ <opentype-tag> <number> ]#"),
    long("font-kerning", true, "auto", "auto | normal | none"),
    long("font-synthesis-weight", true, "auto", "auto | none"),
    long("font-synthesis-style", true, "auto", "auto | none"),
    long("font-synthesis-small-caps", true, "auto", "auto | none"),
    long("font-synthesis-position", true, "auto", "auto | none"),
    long("font-variant-caps", true, "normal", "normal | small-caps | all-small-caps | petite-caps | all-petite-caps | unicase | titling-caps"),
    long("font-variant-ligatures", true, "normal", "normal | none | [ <common-lig-values> || <discretionary-lig-values> || <historical-lig-values> || <contextual-alt-values> ]"),
    long("font-variant-numeric", true, "normal", "normal | [ <numeric-figure-values> || <numeric-spacing-values> || <numeric-fraction-values> || ordinal || slashed-zero ]"),
    long("font-variant-east-asian", true, "normal", "normal | [ <east-asian-variant-values> || <east-asian-width-values> || ruby ]"),
    long("font-variant-emoji", true, "normal", "normal | text | emoji | unicode"),
    long("font-variant-position", true, "normal", "normal | sub | super"),
    long("font-variant-alternates", true, "normal", "normal | [ stylistic( <custom-ident> ) || historical-forms || styleset( <custom-ident># ) || character-variant( <custom-ident># ) || swash( <custom-ident> ) || ornaments( <custom-ident> ) || annotation( <custom-ident> ) ]"),
    // Since 1.12: the features, the language and the palette a text is
    // shaped and painted with. A language's tag is a string of one to
    // four characters from U+20 to U+7E (`languageTagValid`).
    long("font-feature-settings", true, "normal", "normal | <feature-tag-value>#"),
    long("font-language-override", true, "normal", "normal | <string>"),
    long("font-palette", true, "normal", "normal | light | dark | <dashed-ident>"),

    // Writing modes, bidi (CSS Writing Modes 4).
    long("direction", true, "ltr", "ltr | rtl"),
    long("unicode-bidi", false, "normal", "normal | embed | isolate | bidi-override | isolate-override | plaintext"),
    // With SVG 1.1's words (Writing Modes 3 §10.1): lr, lr-tb, rl and
    // rl-tb compute to horizontal-tb, tb and tb-rl to vertical-rl.
    long("writing-mode", true, "horizontal-tb", "horizontal-tb | vertical-rl | vertical-lr | sideways-rl | sideways-lr | lr | lr-tb | rl | rl-tb | tb | tb-rl"),
    // With its old `sideways-right`, which computes to sideways (1.21).
    long("text-orientation", true, "mixed", "mixed | upright | sideways | sideways-right"),

    // Display, the box, sizes (CSS Display 3, Box 4, Sizing 4).
    long("display", false, "inline", "[ <display-outside> || <display-inside> ] | <display-listitem> | <display-internal> | <display-box> | <display-legacy>"),
    long("visibility", true, "visible", "visible | hidden | collapse"),
    long("box-sizing", false, "content-box", "content-box | border-box"),
    long("width", false, "auto", size_grammar),
    long("height", false, "auto", size_grammar),
    long("min-width", false, "auto", size_grammar),
    long("min-height", false, "auto", size_grammar),
    long("max-width", false, "none", max_size_grammar),
    long("max-height", false, "none", max_size_grammar),
    long("aspect-ratio", false, "auto", "auto || <ratio>"),
    long("zoom", false, "1", "normal | <number [0,∞]> | <percentage [0,∞]>"),
    // `last baseline` not read, as Chrome 158 does not read it here
    // (since 1.27).
    long("align-content", false, "normal", "normal | [ first ]? baseline | <content-distribution> | <overflow-position>? <content-position>"),
    long("vertical-align", false, "baseline", "baseline | sub | super | text-top | text-bottom | middle | top | bottom | <length-percentage>"),
    long("overflow-x", false, "visible", "visible | hidden | clip | scroll | auto"),
    long("overflow-y", false, "visible", "visible | hidden | clip | scroll | auto"),

    // The sides: margins, padding, borders, corners, insets.
    long("margin-top", false, "0", "<length-percentage> | auto"),
    long("margin-right", false, "0", "<length-percentage> | auto"),
    long("margin-bottom", false, "0", "<length-percentage> | auto"),
    long("margin-left", false, "0", "<length-percentage> | auto"),
    long("padding-top", false, "0", "<length-percentage [0,∞]>"),
    long("padding-right", false, "0", "<length-percentage [0,∞]>"),
    long("padding-bottom", false, "0", "<length-percentage [0,∞]>"),
    long("padding-left", false, "0", "<length-percentage [0,∞]>"),
    long("border-top-width", false, "medium", border_width_grammar),
    long("border-right-width", false, "medium", border_width_grammar),
    long("border-bottom-width", false, "medium", border_width_grammar),
    long("border-left-width", false, "medium", border_width_grammar),
    long("border-top-style", false, "none", border_style_grammar),
    long("border-right-style", false, "none", border_style_grammar),
    long("border-bottom-style", false, "none", border_style_grammar),
    long("border-left-style", false, "none", border_style_grammar),
    long("border-top-color", false, "currentcolor", "<color>"),
    long("border-right-color", false, "currentcolor", "<color>"),
    long("border-bottom-color", false, "currentcolor", "<color>"),
    long("border-left-color", false, "currentcolor", "<color>"),
    long("border-top-left-radius", false, "0", "<length-percentage [0,∞]>{1,2}"),
    long("border-top-right-radius", false, "0", "<length-percentage [0,∞]>{1,2}"),
    long("border-bottom-right-radius", false, "0", "<length-percentage [0,∞]>{1,2}"),
    long("border-bottom-left-radius", false, "0", "<length-percentage [0,∞]>{1,2}"),
    long("top", false, "auto", "auto | <length-percentage>"),
    long("right", false, "auto", "auto | <length-percentage>"),
    long("bottom", false, "auto", "auto | <length-percentage>"),
    long("left", false, "auto", "auto | <length-percentage>"),
    long("background-color", false, "transparent", "<color>"),
    // The backgrounds' pictures (CSS Backgrounds 3, with 4's longhands of
    // the position; E29): each a list, an item for each layer, the first
    // on top. `fixed` and `local` are read, and drawn as `scroll` until
    // the page scrolls a viewport of its own (rows 6 and 8); the clip to
    // the text since row 8 (E38), `border-area` not before every browser
    // has it.
    long("background-image", false, "none", "<bg-image>#"),
    long("background-position-x", false, "0%", "[ center | [ left | right ] <length-percentage>? | <length-percentage> ]#"),
    long("background-position-y", false, "0%", "[ center | [ top | bottom ] <length-percentage>? | <length-percentage> ]#"),
    long("background-size", false, "auto", "<bg-size>#"),
    long("background-repeat", false, "repeat", "<repeat-style>#"),
    long("background-attachment", false, "scroll", "<attachment>#"),
    long("background-origin", false, "padding-box", "<visual-box>#"),
    long("background-clip", false, "border-box", "<bg-clip>#"),

    // Text (CSS Text 4) and its decorations (CSS Text Decoration 4).
    // No `match-parent` nor `justify-all` (CSS Text 4's) for either: Chrome
    // 158 takes neither - its `-webkit-match-parent` alone (since 1.32).
    long("text-align", true, "start", "start | end | left | right | center | justify | -webkit-left | -webkit-right | -webkit-center | -webkit-match-parent | -webkit-auto | -internal-center"),
    long("text-align-last", true, "auto", "auto | start | end | left | right | center | justify"),
    long("text-indent", true, "0", "<length-percentage> && hanging? && each-line?"),
    long("text-transform", true, "none", "none | math-auto | [ capitalize | uppercase | lowercase ] || full-width || full-size-kana"),
    long("letter-spacing", true, "normal", "normal | <length-percentage>"),
    long("word-spacing", true, "normal", "normal | <length-percentage>"),
    // `discard` and `preserve-spaces` not: Chrome 159 reads neither (1.44).
    long("white-space-collapse", true, "collapse", "collapse | preserve | preserve-breaks | break-spaces"),
    long("text-wrap-mode", true, "wrap", "wrap | nowrap"),
    long("text-wrap-style", true, "auto", "auto | balance | stable | pretty"),
    long("tab-size", true, "8", "<number [0,∞]> | <length [0,∞]>"),
    long("word-break", true, "normal", "normal | break-all | keep-all | manual | auto-phrase | break-word"),
    long("overflow-wrap", true, "normal", "normal | break-word | anywhere"),
    long("line-break", true, "auto", "auto | loose | normal | strict | anywhere"),
    long("hyphens", true, "manual", "none | manual | auto"),
    long("hyphenate-character", true, "auto", "auto | <string>"),
    long("hyphenate-limit-chars", true, "auto", "[ auto | <integer [1,∞]> ]{1,3}"),
    long("text-decoration-line", false, "none", "none | [ underline || overline || line-through || blink ] | spelling-error | grammar-error"),
    long("text-decoration-style", false, "solid", "solid | double | dotted | dashed | wavy"),
    long("text-decoration-color", false, "currentcolor", "<color>"),
    long("text-decoration-thickness", false, "auto", "auto | from-font | <length-percentage>"),
    // CSS Text Decoration 4's `text-decoration-inset` (1.43), not
    // inherited; Chrome 159 rejects `auto auto` and `5px auto`.
    long("text-decoration-inset", false, "0px", "<length-percentage>{1,2} | auto"),
    long("text-decoration-skip-ink", true, "auto", "auto | none | all"),
    long("text-underline-offset", true, "auto", "auto | <length-percentage>"),
    long("text-underline-position", true, "auto", "auto | [ from-font | under ] || [ left | right ]"),
    long("text-rendering", true, "auto", "auto | optimizeSpeed | optimizeLegibility | geometricPrecision"),

    // Lists, counters, generated content (CSS Lists 3, Content 3).
    long("list-style-type", true, "disc", "none | <string> | <counter-style> | <symbols()>"),
    long("list-style-position", true, "outside", "inside | outside"),
    long("list-style-image", true, "none", "none | <image>"),
    long("counter-reset", false, "none", "none | [ <counter-name> <integer>? | <reversed-counter-name> <integer>? ]+"),
    long("counter-increment", false, "none", "none | [ <counter-name> <integer>? ]+"),
    long("counter-set", false, "none", "none | [ <counter-name> <integer>? ]+"),
    long("quotes", true, "auto", "auto | none | match-parent | [ <string> <string> ]+"),
    long("content", false, "normal", "normal | none | [ <content-replacement> | <content-list> ] [ / [ <string> | <counter()> | <counters()> | <attr()> ]+ ]?"),

    // SVG's painting (SVG 2, Fill and Stroke 3), inherited.
    long("fill", true, "black", "<paint>"),
    long("fill-opacity", true, "1", opacity_grammar),
    long("fill-rule", true, "nonzero", "nonzero | evenodd"),
    long("stroke", true, "none", "<paint>"),
    long("stroke-width", true, "1px", "<number [0,∞]> | <length-percentage [0,∞]>"),
    long("stroke-opacity", true, "1", opacity_grammar),
    long("stroke-linecap", true, "butt", "butt | round | square"),
    long("stroke-linejoin", true, "miter", "miter | miter-clip | round | bevel | arcs"),
    long("stroke-miterlimit", true, "4", "<number [0,∞]>"),
    long("stroke-dasharray", true, "none", "none | [ <number [0,∞]> | <length-percentage [0,∞]> ]+#"),
    long("stroke-dashoffset", true, "0", "<number> | <length-percentage>"),
    long("marker-start", true, "none", "none | <url>"),
    long("marker-mid", true, "none", "none | <url>"),
    long("marker-end", true, "none", "none | <url>"),
    long("paint-order", true, "normal", "normal | [ fill || stroke || markers ]"),
    long("text-anchor", true, "start", "start | middle | end"),
    // With SVG 1.1's words (E25): `use-script` and `reset-size` compute
    // to auto, `no-change` to the parent's, `text-before-edge` and
    // `text-after-edge` to text-top and text-bottom.
    long("dominant-baseline", true, "auto", "auto | text-bottom | alphabetic | ideographic | middle | central | mathematical | hanging | text-top | use-script | no-change | reset-size | text-before-edge | text-after-edge"),
    long("color-interpolation", true, "srgb", "auto | sRGB | linearRGB"),
    long("color-interpolation-filters", true, "linearrgb", "auto | sRGB | linearRGB"),
    long("shape-rendering", true, "auto", "auto | optimizeSpeed | crispEdges | geometricPrecision"),
    long("image-rendering", true, "auto", "auto | smooth | high-quality | pixelated | crisp-edges | optimizeSpeed | optimizeQuality | -webkit-optimize-contrast"),
    long("clip-rule", true, "nonzero", "nonzero | evenodd"),

    // SVG's and the effects', not inherited.
    long("stop-color", false, "black", "<color> <icc-color()>?"),
    long("stop-opacity", false, "1", opacity_grammar),
    long("flood-color", false, "black", "<color> <icc-color()>?"),
    long("flood-opacity", false, "1", opacity_grammar),
    long("lighting-color", false, "white", "<color> <icc-color()>?"),
    // With SVG 1.1's words (E25): `hanging`, and `before-edge`,
    // `text-before-edge`, `after-edge` and `text-after-edge` computing to
    // text-top and text-bottom. SVG 1.1's `auto` is not one: CSS has it
    // invalid. `baseline-shift`'s `baseline` is SVG 1.1's 0.
    long("alignment-baseline", false, "baseline", "baseline | text-bottom | alphabetic | ideographic | middle | central | mathematical | text-top | hanging | before-edge | text-before-edge | after-edge | text-after-edge"),
    long("baseline-shift", false, "0", "<length-percentage> | sub | super | top | center | bottom | baseline"),
    long("vector-effect", false, "none", "none | non-scaling-stroke"),
    // SVG 2's geometry properties (1.49): a negative radius invalid, as
    // Chrome 159 has it, `d` a path() of SVG's path data alone.
    long("x", false, "0", "<length-percentage>"),
    long("y", false, "0", "<length-percentage>"),
    long("cx", false, "0", "<length-percentage>"),
    long("cy", false, "0", "<length-percentage>"),
    long("r", false, "0", "<length-percentage [0,∞]>"),
    long("rx", false, "auto", "auto | <length-percentage [0,∞]>"),
    long("ry", false, "auto", "auto | <length-percentage [0,∞]>"),
    long("d", false, "none", "none | path( <string> )"),
    // A clip's shape and box, a mask's pictures: row 8 (E38).
    long("clip-path", false, "none", "none | <url> | <basic-shape> || <geometry-box>"),
    long("mask-image", false, "none", "<mask-reference>#"),
    long("mask-type", false, "luminance", "luminance | alpha"),
    long("filter", false, "none", "none | [ <filter-function> | <url> ]+"),
    long("mix-blend-mode", false, "normal", "<blend-mode> | plus-darker | plus-lighter"),
    long("isolation", false, "auto", "auto | isolate"),
    long("transform", false, "none", "none | [ <transform-function-2d> | <transform-function-3d> ]+"),
    long("transform-origin", false, "50% 50% 0", "[ [ left | center | right | <length-percentage> ] [ top | center | bottom | <length-percentage> ] <length>? ] | [ [ center | left | right ] && [ center | top | bottom ] ] <length>? | [ left | center | right | top | bottom | <length-percentage> ]"),

    // The properties only a script's view transitions use: read, and
    // nothing done with them (§3.9).
    // `auto` not: Chrome 159 reads it not (1.44).
    long("view-transition-name", false, "none", "none | match-element | <custom-ident !auto>"),
    long("view-transition-class", false, "none", "none | <custom-ident>+"),

    // Positioning, floats, stacking (CSS Position 3, CSS 2.1 §9.5, CSS
    // Will Change 1, CSS UI 4): row 6.
    long("position", false, "static", "static | relative | absolute | sticky | fixed"),
    long("float", false, "none", "none | left | right | inline-start | inline-end"),
    long("clear", false, "none", "none | left | right | both | inline-start | inline-end"),
    long("z-index", false, "auto", "auto | <integer>"),
    long("will-change", false, "auto", "auto | <animateable-feature>#"),
    long("pointer-events", true, "auto", "auto | none | visiblePainted | visibleFill | visibleStroke | visible | painted | fill | stroke | all | bounding-box"),
    // Tables (CSS 2.1 §17): row 5.
    long("table-layout", false, "auto", "auto | fixed"),
    long("border-collapse", true, "separate", "separate | collapse"),
    long("border-spacing", true, "0", "<length [0,∞]>{1,2}"),
    long("caption-side", true, "top", "top | bottom"),
    long("empty-cells", true, "show", "show | hide"),
    // Flex boxes and the alignment of boxes (CSS Flexbox 1, CSS Box
    // Alignment 3): row 7. A legacy flex box's direction for
    // `-webkit-line-clamp` (CSS Overflow 4 §4.2).
    long("flex-direction", false, "row", "row | row-reverse | column | column-reverse"),
    // CSS Flexbox 2's `balance` (1.43), which wraps - `wrap` with it
    // said nothing more -; `flex-line-count` not inherited, as Chrome 159
    // reads them.
    long("flex-wrap", false, "nowrap", "nowrap | [ wrap | wrap-reverse ] || balance"),
    long("flex-line-count", false, "1", "<integer [1,∞]>"),
    long("flex-grow", false, "0", "<number [0,∞]>"),
    long("flex-shrink", false, "1", "<number [0,∞]>"),
    long("flex-basis", false, "auto", "content | <'width'>"),
    long("order", false, "0", "<integer>"),
    long("justify-content", false, "normal", "normal | <content-distribution> | <overflow-position>? [ <content-position> | left | right ]"),
    // `anchor-center` a box's own alignment, not its children's, and
    // `safe` or `unsafe` before it read (and dropped), as Chrome 158
    // reads them.
    long("align-items", false, "normal", "normal | stretch | <baseline-position> | <overflow-position>? <self-position>"),
    long("align-self", false, "auto", "auto | normal | stretch | <baseline-position> | <overflow-position>? [ <self-position> | anchor-center ]"),
    long("justify-items", false, "legacy", "legacy && [ left | right | center ] | legacy | normal | stretch | <baseline-position> | <overflow-position>? [ <self-position> | left | right ]"),
    long("justify-self", false, "auto", "auto | normal | stretch | <baseline-position> | <overflow-position>? [ <self-position> | left | right | anchor-center ]"),
    long("row-gap", false, "normal", "normal | <length-percentage [0,∞]>"),
    long("column-gap", false, "normal", "normal | <length-percentage [0,∞]>"),
    long("-webkit-box-orient", false, "horizontal", "horizontal | vertical | inline-axis | block-axis"),
    // The legacy flex box's own (1.28), as Chrome 158 reads them: none
    // inherited, `-webkit-box-direction` neither; a flex of any sign; an
    // ordinal group from 1 - a calculation below held at 1 -.
    long("-webkit-box-direction", false, "normal", "normal | reverse"),
    long("-webkit-box-pack", false, "start", "start | end | center | justify"),
    long("-webkit-box-align", false, "stretch", "stretch | start | end | center | baseline"),
    long("-webkit-box-flex", false, "0", "<number>"),
    long("-webkit-box-ordinal-group", false, "1", "<integer [1,∞]>"),
    // What overflows (CSS Overflow 3 and 4, CSS Scrollbars 1): row 6.
    // `max-lines` as web-platform-tests read it, `auto || <integer>`: its
    // initial value, none, is set by `line-clamp: none` alone.
    // One value: Chrome 159 reads no second, for the line's start (1.44).
    long("text-overflow", false, "clip", "clip | ellipsis | <string>"),
    long("max-lines", false, "none", "<integer [1,∞]> || auto"),
    long("block-ellipsis", true, "no-ellipsis", "no-ellipsis | ellipsis | <string>"),
    long("continue", false, "normal", "normal | discard | collapse | -webkit-legacy"),
    long("-webkit-line-clamp", false, "none", "none | <integer [1,∞]>"),
    long("overflow-clip-margin", false, "0px", "<visual-box> || <length>"),
    long("scrollbar-width", false, "auto", "auto | thin | none"),
    long("scrollbar-gutter", false, "auto", "auto | stable && both-edges?"),
    long("scrollbar-color", true, "auto", "auto | <color>{2}"),
    // The shapes floats wrap around (CSS Shapes 1 and 2): row 6.
    long("shape-outside", false, "none", "none | [ <basic-shape> || <shape-box> ] | <image>"),
    long("shape-margin", false, "0", "<length-percentage [0,∞]>"),
    long("shape-image-threshold", false, "0", opacity_grammar),
    // Pictures and paint (CSS Backgrounds 3, CSS Images 3 and 4, CSS UI 4,
    // CSS Masking 1, Filter Effects 2, Compositing 1, CSS Transforms 2,
    // CSS Motion 1, Compat's text stroke): row 8 (E38).
    long("background-blend-mode", false, "normal", "<blend-mode>#"),
    long("box-shadow", false, "none", "none | <box-shadow-item>#"),
    long("text-shadow", true, "none", "none | <text-shadow-item>#"),
    long("outline-color", false, "auto", "auto | <color>"),
    long("outline-style", false, "none", "auto | none | dotted | dashed | solid | double | groove | ridge | inset | outset"),
    long("outline-width", false, "medium", "<line-width>"),
    long("outline-offset", false, "0", "<length> | inset"),
    long("border-image-source", false, "none", "none | <image>"),
    long("border-image-slice", false, "100%", "[ <number [0,∞]> | <percentage [0,∞]> ]{1,4} && fill?"),
    long("border-image-width", false, "1", "[ <length-percentage [0,∞]> | <number [0,∞]> | auto ]{1,4}"),
    long("border-image-outset", false, "0", "[ <length [0,∞]> | <number [0,∞]> ]{1,4}"),
    long("border-image-repeat", false, "stretch", "[ stretch | repeat | round | space ]{1,2}"),
    long("object-fit", false, "fill", "fill | none | [ contain | cover ] || scale-down"),
    long("object-position", false, "50% 50%", "<position>"),
    // CSS Images 5's (approved 2026-12-25, since 1.47): the part of a
    // replaced element's picture it shows.
    long("object-view-box", false, "none", "none | <basic-shape-rect>"),
    long("image-orientation", true, "from-image", "from-image | none"),
    long("backdrop-filter", false, "none", "none | [ <filter-function> | <url> ]+"),
    long("mask-mode", false, "match-source", "<masking-mode>#"),
    long("mask-repeat", false, "repeat", "<repeat-style>#"),
    long("mask-position", false, "0% 0%", "<position>#"),
    long("mask-clip", false, "border-box", "[ <coord-box> | no-clip ]#"),
    long("mask-origin", false, "border-box", "<coord-box>#"),
    long("mask-size", false, "auto", "<bg-size>#"),
    long("mask-composite", false, "add", "<compositing-operator>#"),
    long("translate", false, "none", "none | <length-percentage> [ <length-percentage> <length>? ]?"),
    long("rotate", false, "none", "none | <angle> | [ x | y | z | <number>{3} ] && <angle>"),
    long("scale", false, "none", "none | [ <number> | <percentage> ]{1,3}"),
    long("transform-box", false, "view-box", "content-box | border-box | fill-box | stroke-box | view-box"),
    long("offset-path", false, "none", "none | <offset-path> || <coord-box>"),
    long("offset-distance", false, "0", "<length-percentage>"),
    long("offset-position", false, "normal", "normal | auto | <position>"),
    long("offset-anchor", false, "auto", "auto | <position>"),
    long("offset-rotate", false, "auto", "[ auto | reverse ] || <angle>"),
    long("-webkit-text-stroke-width", true, "0", "<line-width>"),
    long("-webkit-text-stroke-color", true, "currentcolor", "<color>"),
    long("-webkit-text-fill-color", true, "currentcolor", "<color>"),
    // Grids (CSS Grid 2): row 9 (E44). `masonry` and grid-lanes not
    // before every browser has them.
    long("grid-template-columns", false, "none", "none | <track-list> | <auto-track-list> | subgrid <line-name-list>?"),
    long("grid-template-rows", false, "none", "none | <track-list> | <auto-track-list> | subgrid <line-name-list>?"),
    long("grid-template-areas", false, "none", "none | <string>+"),
    long("grid-auto-columns", false, "auto", "<track-size>+"),
    long("grid-auto-rows", false, "auto", "<track-size>+"),
    long("grid-auto-flow", false, "row", "[ row | column ] || dense"),
    long("grid-row-start", false, "auto", "<grid-line>"),
    long("grid-column-start", false, "auto", "<grid-line>"),
    long("grid-row-end", false, "auto", "<grid-line>"),
    long("grid-column-end", false, "auto", "<grid-line>"),
    // Fields, the pointer and scrolling (CSS UI 4, CSS Scroll Snap 1, CSS
    // Overscroll Behavior 1, CSSOM View, CSS Scroll Anchoring 1): row 10
    // (E45).
    long("appearance", false, "none", "none | auto | base-select | searchfield | textarea | checkbox | radio | menulist | listbox | meter | progress-bar | button | textfield | menulist-button"),
    long("accent-color", true, "auto", "auto | <color>"),
    long("caret-color", true, "auto", "auto | <color> [ auto | <color> ]?"),
    long("caret-shape", true, "auto", "auto | bar | block | underscore"),
    long("caret-animation", true, "auto", "auto | manual"),
    long("field-sizing", false, "fixed", "fixed | content"),
    // `contain` not: Chrome 159 reads it not (1.44).
    long("user-select", false, "auto", "auto | text | none | all"),
    long("interactivity", true, "auto", "auto | inert"),
    long("resize", false, "none", "none | both | horizontal | vertical | block | inline"),
    long("cursor", true, "auto", "[ <cursor-image> , ]* <cursor-predefined>"),
    long("touch-action", false, "auto", "auto | none | [ [ pan-x | pan-left | pan-right ] || [ pan-y | pan-up | pan-down ] || pinch-zoom ] | manipulation"),
    long("scroll-behavior", false, "auto", "auto | smooth"),
    long("overscroll-behavior-x", false, "auto", "contain | none | auto | chain"),
    long("overscroll-behavior-y", false, "auto", "contain | none | auto | chain"),
    long("scroll-snap-type", false, "none", "none | [ x | y | block | inline | both ] [ mandatory | proximity ]?"),
    long("scroll-snap-align", false, "none", "[ none | start | end | center ]{1,2}"),
    long("scroll-snap-stop", false, "normal", "normal | always"),
    long("overflow-anchor", false, "auto", "auto | none"),
    long("scroll-padding-top", false, "auto", "auto | <length-percentage [0,∞]>"),
    long("scroll-padding-right", false, "auto", "auto | <length-percentage [0,∞]>"),
    long("scroll-padding-bottom", false, "auto", "auto | <length-percentage [0,∞]>"),
    long("scroll-padding-left", false, "auto", "auto | <length-percentage [0,∞]>"),
    long("scroll-margin-top", false, "0", "<length>"),
    long("scroll-margin-right", false, "0", "<length>"),
    long("scroll-margin-bottom", false, "0", "<length>"),
    long("scroll-margin-left", false, "0", "<length>"),
    // Containment and containers (CSS Containment 2 and 3): row 13 (E49).
    long("contain", false, "none", "none | strict | content | [ [ size | inline-size ] || layout || style || paint ]"),
    long("content-visibility", false, "visible", "visible | auto | hidden"),
    long("contain-intrinsic-width", false, "none", "auto? [ none | <length [0,∞]> ]"),
    long("contain-intrinsic-height", false, "none", "auto? [ none | <length [0,∞]> ]"),
    // `anchored` (CSS Anchor Positioning 2) with a size type or alone,
    // written last, as Chrome 159 reads it (1.42).
    long("container-type", false, "normal", "normal | [ [ size | inline-size ] || anchored ]"),
    long("container-name", false, "none", "none | <custom-ident !none !and !not !or>+"),
    // CSS Overflow 5's scroll markers (approved 2026-12-25, since 1.47),
    // as Chrome 159 reads them: `tabs` alone is none of its.
    long("scroll-marker-group", false, "none", "none | [ before | after ] [ links | tabs ]?"),
    long("scroll-target-group", false, "none", "none | auto"),
    // Columns and breaks (CSS Multi-column Layout 1, CSS Fragmentation
    // 3): row 14 (E51).
    long("column-count", false, "auto", "auto | <integer [1,∞]>"),
    long("column-width", false, "auto", "auto | <length [0,∞]>"),
    // Lists since 1.42 (CSS Gap Decorations 1), as Chrome 159 reads
    // them: by commas, with `repeat()` of a count or - once at most -
    // `auto` (`gapListValid`); the row rules' at the end of the table.
    long("column-rule-width", false, "medium", "<gap-width-or-repeat>#"),
    long("column-rule-style", false, "none", "<gap-style-or-repeat>#"),
    long("column-rule-color", false, "currentcolor", "<gap-color-or-repeat>#"),
    long("column-span", false, "none", "none | all"),
    long("column-fill", false, "balance", "auto | balance | balance-all"),
    long("break-before", false, "auto", break_between_grammar),
    long("break-after", false, "auto", break_between_grammar),
    long("break-inside", false, "auto", "auto | avoid | avoid-page | avoid-column"),
    long("widows", true, "2", "<integer [1,∞]>"),
    long("orphans", true, "2", "<integer [1,∞]>"),
    long("box-decoration-break", false, "slice", "slice | clone"),
    // Animations and transitions (CSS Animations 1 and 2, CSS
    // Transitions 1 and 2, CSS Scroll-driven Animations 1): row 15
    // (E52).
    long("animation-name", false, "none", "[ none | <keyframes-name> ]#"),
    long("animation-duration", false, "auto", "[ auto | <time [0s,∞]> ]#"),
    long("animation-timing-function", false, "ease", "<easing-function>#"),
    long("animation-iteration-count", false, "1", "[ infinite | <number [0,∞]> ]#"),
    long("animation-direction", false, "normal", "<single-animation-direction>#"),
    long("animation-play-state", false, "running", "<single-animation-play-state>#"),
    long("animation-delay", false, "0s", "<time>#"),
    long("animation-fill-mode", false, "none", "<single-animation-fill-mode>#"),
    long("animation-composition", false, "replace", "[ replace | add | accumulate ]#"),
    long("animation-timeline", false, "auto", "<single-animation-timeline>#"),
    long("animation-range-start", false, "normal", "<single-animation-range>#"),
    long("animation-range-end", false, "normal", "<single-animation-range>#"),
    long("transition-property", false, "all", "none | <single-transition-property>#"),
    long("transition-duration", false, "0s", "<time [0s,∞]>#"),
    long("transition-timing-function", false, "ease", "<easing-function>#"),
    long("transition-delay", false, "0s", "<time>#"),
    long("transition-behavior", false, "normal", "<transition-behavior-value>#"),
    long("scroll-timeline-name", false, "none", "[ none | <dashed-ident> ]#"),
    long("scroll-timeline-axis", false, "block", "<axis>#"),
    long("view-timeline-name", false, "none", "[ none | <dashed-ident> ]#"),
    long("view-timeline-axis", false, "block", "<axis>#"),
    long("view-timeline-inset", false, "auto", "<single-view-inset>#"),
    long("timeline-scope", false, "none", "none | all | <dashed-ident>#"),
    // Three dimensions (CSS Transforms 2): row 16.
    long("perspective", false, "none", "none | <length [0,∞]>"),
    long("perspective-origin", false, "50% 50%", "<position>"),
    long("transform-style", false, "flat", "flat | preserve-3d"),
    long("backface-visibility", false, "visible", "visible | hidden"),
    // East Asian text (CSS Writing Modes 3, CSS Ruby 1, CSS Text
    // Decoration 3): row 17, all inherited. What not every browser has
    // is left out - `digits` of text-combine-upright, `alternate` of
    // ruby-position, ruby-merge, text-emphasis-skip - and a page gets
    // Blink's defaults for them. `ruby-overhang` as Chrome 159 reads it
    // (1.36): its old `none` is `spaces` (`legacyAlias`).
    long("text-combine-upright", true, "none", "none | all"),
    long("ruby-position", true, "over", "over | under | inter-character"),
    long("ruby-align", true, "space-around", "start | center | space-between | space-around"),
    long("ruby-overhang", true, "auto", "auto | spaces | none"),
    long("text-emphasis-style", true, "none", "none | [ [ filled | open ] || [ dot | circle | double-circle | triangle | sesame ] ] | <string>"),
    long("text-emphasis-color", true, "currentcolor", "<color>"),
    long("text-emphasis-position", true, "over right", "auto | [ over | under ] && [ right | left ]?"),
    // MathML Core's (row 20), all inherited: the depth a formula's part
    // is at, which `font-size: math` scales the size by, whether it is
    // set as in a display, and how high its superscripts go.
    long("math-depth", true, "0", "auto-add | add( <integer> ) | <integer>"),
    long("math-style", true, "normal", "normal | compact"),
    long("math-shift", true, "normal", "normal | compact"),
    // CSS Text 4's `text-spacing-trim` (1.37), inherited: the four
    // keywords Chrome 159 reads, no more - not `trim-both`, `trim-all`
    // nor `auto`, nor the longhands' pairs of the draft.
    long("text-spacing-trim", true, "normal", "normal | space-all | space-first | trim-start"),
    // CSS Text 3's `text-justify` (1.39), inherited: its four keywords
    // and `distribute`, which Chrome 159 reads as `inter-character` and
    // so writes back and computes (`legacyAlias`).
    long("text-justify", true, "auto", "auto | none | inter-word | inter-character | distribute"),
    // CSS Text 4's `text-autospace` (1.43), inherited, as Chrome 159
    // reads it: `normal` and `no-autospace` alone - not `auto`, the
    // `ideograph-*` keywords, `punctuation`, `insert` nor `replace` -,
    // `no-autospace` at first though the draft says `normal`.
    long("text-autospace", true, "no-autospace", "normal | no-autospace"),
    // CSS Text 5's `text-fit` (1.43), inherited, as Chrome 159 reads it:
    // `grow` or `shrink`, how, and how far at most; not a method alone.
    long("text-fit", true, "none", "none | [ grow | shrink ] [ consistent | per-line | per-line-all ]? <percentage [0,∞]>?"),
    // CSS Multi-column Layout 2's (1.34): how high the columns are, and
    // whether more than fit go in rows below.
    long("column-height", false, "auto", "auto | <length [0,∞]>"),
    long("column-wrap", false, "auto", "auto | nowrap | wrap"),
    // CSS Inline 3's (1.41), as Chrome 159 reads them: `text-box-trim`,
    // not inherited; `text-box-edge`, inherited, its over edge `text`,
    // `cap` or `ex` with an under edge - `text` or `alphabetic` - or
    // `text` alone, not `cap`, `ex`, `alphabetic` nor the ideographic
    // ones alone; `baseline-source`, not inherited.
    long("text-box-trim", false, "none", "none | trim-start | trim-end | trim-both"),
    long("text-box-edge", true, "auto", "auto | text | [ text | cap | ex ] [ text | alphabetic ]"),
    long("baseline-source", false, "auto", "auto | first | last"),
    // `frame-sizing` (CSS Sizing 4's responsive iframes, 1.45), not
    // inherited.
    long("frame-sizing", false, "auto", "auto | content-width | content-height | content-block-size | content-inline-size"),
    // `initial-letter` (1.42), not inherited, as Chrome 159 reads it: a
    // size of 1 or more with a sink - a whole number of 1 or more, `drop`
    // or `raise`, either keyword before the size too - or none; written
    // back size first (`drop 3` is `3 drop`).
    long("initial-letter", false, "normal", "normal | <number [1,∞]> <integer [1,∞]> | <number [1,∞]> && [ drop | raise ]?"),
    // CSS Anchor Positioning 1's (1.42), none inherited, as Chrome 159
    // reads them: `position-area`'s two keywords of axes that go
    // together (`anchors.areaValid`); `position-visibility`'s
    // `anchors-visible` written `anchor-visible`, `anchor-valid` first;
    // `position-try-fallbacks`' options a name and tactics, or a
    // `position-area`.
    long("anchor-name", false, "none", "none | <dashed-ident>#"),
    long("position-anchor", false, "normal", "normal | auto | none | <dashed-ident>"),
    long("anchor-scope", false, "none", "none | all | <dashed-ident>#"),
    long("position-area", false, "none", "none | <area-keyword>{1,2}"),
    long("position-visibility", false, "anchor-visible", "always | [ anchor-valid || [ anchor-visible | anchors-visible ] || no-overflow ]"),
    long("position-try-fallbacks", false, "none", "none | [ [ <dashed-ident> || <try-tactic> ] | <area-keyword>{1,2} ]#"),
    long("position-try-order", false, "normal", "normal | <try-size>"),
    // `clip` (CSS 2 §11.1.2, 1.42), not inherited, as Chrome 159 reads
    // it: `rect()` of four lengths or `auto`s, by commas or by spaces,
    // no percentages; written back with commas.
    long("clip", false, "auto", "auto | rect( [ <length> | auto ]#{4} ) | rect( [ <length> | auto ]{4} )"),
    // CSS Gap Decorations 1's (1.42), none inherited, as Chrome 159
    // reads them: the rules between rows - lists, as the columns' are -,
    // where the rules break, their ends' insets, which stretches of a
    // gap they are drawn in, which axis's are drawn over the other's.
    long("row-rule-width", false, "medium", "<gap-width-or-repeat>#"),
    long("row-rule-style", false, "none", "<gap-style-or-repeat>#"),
    long("row-rule-color", false, "currentcolor", "<gap-color-or-repeat>#"),
    long("column-rule-break", false, "normal", "normal | none | intersection"),
    long("row-rule-break", false, "normal", "normal | none | intersection"),
    long("column-rule-inset-cap-start", false, "0px", "<gap-inset>"),
    long("column-rule-inset-cap-end", false, "0px", "<gap-inset>"),
    long("column-rule-inset-junction-start", false, "0px", "<gap-inset>"),
    long("column-rule-inset-junction-end", false, "0px", "<gap-inset>"),
    long("row-rule-inset-cap-start", false, "0px", "<gap-inset>"),
    long("row-rule-inset-cap-end", false, "0px", "<gap-inset>"),
    long("row-rule-inset-junction-start", false, "0px", "<gap-inset>"),
    long("row-rule-inset-junction-end", false, "0px", "<gap-inset>"),
    long("column-rule-visibility-items", false, "normal", "normal | all | around | between"),
    long("row-rule-visibility-items", false, "normal", "normal | all | around | between"),
    long("rule-overlap", false, "row-over-column", "row-over-column | column-over-row"),
    // CSS Box 4's `margin-trim` (1.43), not inherited, as Chrome 159
    // reads it: the block ends alone - `inline`, `inline-start` and
    // `inline-end` are not read, with the others or alone.
    long("margin-trim", false, "none", "none | block | [ block-start || block-end ]"),
    // CSS Borders 4's corner shapes (1.43), not inherited, as Chrome 159
    // reads them: each a keyword or `superellipse()`, computed to the
    // latter's parameter.
    long("corner-top-left-shape", false, "round", "<corner-shape-value>"),
    long("corner-top-right-shape", false, "round", "<corner-shape-value>"),
    long("corner-bottom-right-shape", false, "round", "<corner-shape-value>"),
    long("corner-bottom-left-shape", false, "round", "<corner-shape-value>"),
    // CSS Borders 4's `border-shape` (1.43), not inherited, as Chrome 159
    // reads it: one or two basic shapes, each on a box.
    long("border-shape", false, "none", "none | [ <basic-shape> <border-shape-box>? ]{1,2}"),

    // Logical properties (CSS Logical 1): each one of a physical set.
    logicalSides("margin-", "", "margin-top", margins)[0],
    logicalSides("margin-", "", "margin-top", margins)[1],
    logicalSides("margin-", "", "margin-top", margins)[2],
    logicalSides("margin-", "", "margin-top", margins)[3],
    logicalSides("padding-", "", "padding-top", paddings)[0],
    logicalSides("padding-", "", "padding-top", paddings)[1],
    logicalSides("padding-", "", "padding-top", paddings)[2],
    logicalSides("padding-", "", "padding-top", paddings)[3],
    logicalSides("inset-", "", "top", insets)[0],
    logicalSides("inset-", "", "top", insets)[1],
    logicalSides("inset-", "", "top", insets)[2],
    logicalSides("inset-", "", "top", insets)[3],
    logicalSides("border-", "-width", "border-top-width", border_widths)[0],
    logicalSides("border-", "-width", "border-top-width", border_widths)[1],
    logicalSides("border-", "-width", "border-top-width", border_widths)[2],
    logicalSides("border-", "-width", "border-top-width", border_widths)[3],
    logicalSides("border-", "-style", "border-top-style", border_styles)[0],
    logicalSides("border-", "-style", "border-top-style", border_styles)[1],
    logicalSides("border-", "-style", "border-top-style", border_styles)[2],
    logicalSides("border-", "-style", "border-top-style", border_styles)[3],
    logicalSides("border-", "-color", "border-top-color", border_colours)[0],
    logicalSides("border-", "-color", "border-top-color", border_colours)[1],
    logicalSides("border-", "-color", "border-top-color", border_colours)[2],
    logicalSides("border-", "-color", "border-top-color", border_colours)[3],
    logicalOf("border-start-start-radius", "border-top-left-radius", radii, .start_start),
    logicalOf("border-start-end-radius", "border-top-left-radius", radii, .start_end),
    logicalOf("border-end-start-radius", "border-top-left-radius", radii, .end_start),
    logicalOf("border-end-end-radius", "border-top-left-radius", radii, .end_end),
    logicalOf("corner-start-start-shape", "corner-top-left-shape", corner_shapes, .start_start),
    logicalOf("corner-start-end-shape", "corner-top-left-shape", corner_shapes, .start_end),
    logicalOf("corner-end-start-shape", "corner-top-left-shape", corner_shapes, .end_start),
    logicalOf("corner-end-end-shape", "corner-top-left-shape", corner_shapes, .end_end),
    logicalOf("inline-size", "width", sizes, .inline_axis),
    logicalOf("block-size", "width", sizes, .block_axis),
    logicalOf("min-inline-size", "min-width", min_sizes, .inline_axis),
    logicalOf("min-block-size", "min-width", min_sizes, .block_axis),
    logicalOf("max-inline-size", "max-width", max_sizes, .inline_axis),
    logicalOf("max-block-size", "max-width", max_sizes, .block_axis),
    // The flow-relative overflows, as Chrome 159 reads them (r36).
    logicalOf("overflow-inline", "overflow-x", overflows, .inline_axis),
    logicalOf("overflow-block", "overflow-x", overflows, .block_axis),
    logicalSides("scroll-padding-", "", "scroll-padding-top", scroll_paddings)[0],
    logicalSides("scroll-padding-", "", "scroll-padding-top", scroll_paddings)[1],
    logicalSides("scroll-padding-", "", "scroll-padding-top", scroll_paddings)[2],
    logicalSides("scroll-padding-", "", "scroll-padding-top", scroll_paddings)[3],
    logicalSides("scroll-margin-", "", "scroll-margin-top", scroll_margins)[0],
    logicalSides("scroll-margin-", "", "scroll-margin-top", scroll_margins)[1],
    logicalSides("scroll-margin-", "", "scroll-margin-top", scroll_margins)[2],
    logicalSides("scroll-margin-", "", "scroll-margin-top", scroll_margins)[3],
    logicalOf("overscroll-behavior-inline", "overscroll-behavior-x", overscrolls, .inline_axis),
    logicalOf("overscroll-behavior-block", "overscroll-behavior-x", overscrolls, .block_axis),
    logicalOf("contain-intrinsic-inline-size", "contain-intrinsic-width", intrinsic_sizes, .inline_axis),
    logicalOf("contain-intrinsic-block-size", "contain-intrinsic-width", intrinsic_sizes, .block_axis),

    // Shorthands.
    short("margin", "<'margin-top'>{1,4}", margins, .sides),
    short("padding", "<'padding-top'>{1,4}", paddings, .sides),
    short("inset", "<'top'>{1,4}", insets, .sides),
    short("border-width", "<'border-top-width'>{1,4}", border_widths, .sides),
    short("border-style", "<'border-top-style'>{1,4}", border_styles, .sides),
    short("border-color", "<'border-top-color'>{1,4}", border_colours, .sides),
    short("margin-block", "<'margin-top'>{1,2}", &.{ "margin-block-start", "margin-block-end" }, .pair),
    short("margin-inline", "<'margin-top'>{1,2}", &.{ "margin-inline-start", "margin-inline-end" }, .pair),
    short("padding-block", "<'padding-top'>{1,2}", &.{ "padding-block-start", "padding-block-end" }, .pair),
    short("padding-inline", "<'padding-top'>{1,2}", &.{ "padding-inline-start", "padding-inline-end" }, .pair),
    short("inset-block", "<'top'>{1,2}", &.{ "inset-block-start", "inset-block-end" }, .pair),
    short("inset-inline", "<'top'>{1,2}", &.{ "inset-inline-start", "inset-inline-end" }, .pair),
    short("border-block-width", "<'border-top-width'>{1,2}", &.{ "border-block-start-width", "border-block-end-width" }, .pair),
    short("border-block-style", "<'border-top-style'>{1,2}", &.{ "border-block-start-style", "border-block-end-style" }, .pair),
    short("border-block-color", "<'border-top-color'>{1,2}", &.{ "border-block-start-color", "border-block-end-color" }, .pair),
    short("border-inline-width", "<'border-top-width'>{1,2}", &.{ "border-inline-start-width", "border-inline-end-width" }, .pair),
    short("border-inline-style", "<'border-top-style'>{1,2}", &.{ "border-inline-start-style", "border-inline-end-style" }, .pair),
    short("border-inline-color", "<'border-top-color'>{1,2}", &.{ "border-inline-start-color", "border-inline-end-color" }, .pair),
    short("overflow", "<'overflow-x'>{1,2}", &.{ "overflow-x", "overflow-y" }, .pair),
    short("overscroll-behavior", "<'overscroll-behavior-x'>{1,2}", overscrolls, .pair),
    short("scroll-padding", "<'scroll-padding-top'>{1,4}", scroll_paddings, .sides),
    short("scroll-margin", "<'scroll-margin-top'>{1,4}", scroll_margins, .sides),
    short("scroll-padding-block", "<'scroll-padding-top'>{1,2}", &.{ "scroll-padding-block-start", "scroll-padding-block-end" }, .pair),
    short("scroll-padding-inline", "<'scroll-padding-top'>{1,2}", &.{ "scroll-padding-inline-start", "scroll-padding-inline-end" }, .pair),
    short("scroll-margin-block", "<'scroll-margin-top'>{1,2}", &.{ "scroll-margin-block-start", "scroll-margin-block-end" }, .pair),
    short("scroll-margin-inline", "<'scroll-margin-top'>{1,2}", &.{ "scroll-margin-inline-start", "scroll-margin-inline-end" }, .pair),
    short("contain-intrinsic-size", "<'contain-intrinsic-width'>{1,2}", intrinsic_sizes, .pair),
    short("container", "<'container-name'> [ / <'container-type'> ]?", &.{ "container-name", "container-type" }, .parts),
    // CSS Anchor Positioning 1's (1.42).
    short("position-try", "<'position-try-order'>? <'position-try-fallbacks'>", &.{ "position-try-order", "position-try-fallbacks" }, .parts),
    // CSS Borders 4's (1.43): all four corners, two of a side - the
    // physical ones left to right and top to bottom, the logical ones
    // start to end -; Chrome 159 reads no `corner-start-shape`.
    short("corner-shape", "<'corner-top-left-shape'>{1,4}", corner_shapes, .sides),
    short("corner-top-shape", "<'corner-top-left-shape'>{1,2}", &.{ "corner-top-left-shape", "corner-top-right-shape" }, .pair),
    short("corner-right-shape", "<'corner-top-left-shape'>{1,2}", &.{ "corner-top-right-shape", "corner-bottom-right-shape" }, .pair),
    short("corner-bottom-shape", "<'corner-top-left-shape'>{1,2}", &.{ "corner-bottom-left-shape", "corner-bottom-right-shape" }, .pair),
    short("corner-left-shape", "<'corner-top-left-shape'>{1,2}", &.{ "corner-top-left-shape", "corner-bottom-left-shape" }, .pair),
    short("corner-block-start-shape", "<'corner-top-left-shape'>{1,2}", &.{ "corner-start-start-shape", "corner-start-end-shape" }, .pair),
    short("corner-block-end-shape", "<'corner-top-left-shape'>{1,2}", &.{ "corner-end-start-shape", "corner-end-end-shape" }, .pair),
    short("corner-inline-start-shape", "<'corner-top-left-shape'>{1,2}", &.{ "corner-start-start-shape", "corner-end-start-shape" }, .pair),
    short("corner-inline-end-shape", "<'corner-top-left-shape'>{1,2}", &.{ "corner-start-end-shape", "corner-end-end-shape" }, .pair),
    // `column-wrap` is reset to its initial value (Multi-column Layout 2).
    short("columns", "[ <'column-width'> || <'column-count'> ] [ / <'column-height'> ]?", &.{ "column-width", "column-count", "column-height", "column-wrap" }, .parts),
    // Lists of rules since 1.42 (CSS Gap Decorations 1): each rule's
    // width, style and colour to the three lists (`expandGapRules`).
    short("column-rule", "<gap-rule-or-repeat>#", &.{ "column-rule-width", "column-rule-style", "column-rule-color" }, .special),
    short("row-rule", "<gap-rule-or-repeat>#", &.{ "row-rule-width", "row-rule-style", "row-rule-color" }, .special),
    short("rule", "<gap-rule-or-repeat>#", gap_rule_longhands, .special),
    mapped("rule-width", "<'column-rule-width'>", &.{ "column-rule-width", "row-rule-width" }, &.{.{ .from = "column-rule-width", .to = &.{ "column-rule-width", "row-rule-width" } }}),
    mapped("rule-style", "<'column-rule-style'>", &.{ "column-rule-style", "row-rule-style" }, &.{.{ .from = "column-rule-style", .to = &.{ "column-rule-style", "row-rule-style" } }}),
    mapped("rule-color", "<'column-rule-color'>", &.{ "column-rule-color", "row-rule-color" }, &.{.{ .from = "column-rule-color", .to = &.{ "column-rule-color", "row-rule-color" } }}),
    mapped("rule-break", "<'column-rule-break'>", &.{ "column-rule-break", "row-rule-break" }, &.{.{ .from = "column-rule-break", .to = &.{ "column-rule-break", "row-rule-break" } }}),
    mapped("rule-visibility-items", "<'column-rule-visibility-items'>", &.{ "column-rule-visibility-items", "row-rule-visibility-items" }, &.{.{ .from = "column-rule-visibility-items", .to = &.{ "column-rule-visibility-items", "row-rule-visibility-items" } }}),
    // The insets of the rules' ends (1.42): at the container's edges
    // (`cap`) and where they meet a crossing gap (`junction`), start
    // then end, the second where not given the first; `-start` and
    // `-end` both of an end's, the `rule-` ones both axes', and
    // `column-rule-inset` the caps then after a slash the junctions -
    // the caps' where not given (`expandGapInsets`).
    short("column-rule-inset-cap", "<gap-inset>{1,2}", &.{ "column-rule-inset-cap-start", "column-rule-inset-cap-end" }, .special),
    short("column-rule-inset-junction", "<gap-inset>{1,2}", &.{ "column-rule-inset-junction-start", "column-rule-inset-junction-end" }, .special),
    short("row-rule-inset-cap", "<gap-inset>{1,2}", &.{ "row-rule-inset-cap-start", "row-rule-inset-cap-end" }, .special),
    short("row-rule-inset-junction", "<gap-inset>{1,2}", &.{ "row-rule-inset-junction-start", "row-rule-inset-junction-end" }, .special),
    short("rule-inset-cap", "<gap-inset>{1,2}", &.{ "column-rule-inset-cap-start", "column-rule-inset-cap-end", "row-rule-inset-cap-start", "row-rule-inset-cap-end" }, .special),
    short("rule-inset-junction", "<gap-inset>{1,2}", &.{ "column-rule-inset-junction-start", "column-rule-inset-junction-end", "row-rule-inset-junction-start", "row-rule-inset-junction-end" }, .special),
    short("column-rule-inset-start", "<gap-inset>", &.{ "column-rule-inset-cap-start", "column-rule-inset-junction-start" }, .special),
    short("column-rule-inset-end", "<gap-inset>", &.{ "column-rule-inset-cap-end", "column-rule-inset-junction-end" }, .special),
    short("row-rule-inset-start", "<gap-inset>", &.{ "row-rule-inset-cap-start", "row-rule-inset-junction-start" }, .special),
    short("row-rule-inset-end", "<gap-inset>", &.{ "row-rule-inset-cap-end", "row-rule-inset-junction-end" }, .special),
    short("rule-inset-start", "<gap-inset>", &.{ "column-rule-inset-cap-start", "column-rule-inset-junction-start", "row-rule-inset-cap-start", "row-rule-inset-junction-start" }, .special),
    short("rule-inset-end", "<gap-inset>", &.{ "column-rule-inset-cap-end", "column-rule-inset-junction-end", "row-rule-inset-cap-end", "row-rule-inset-junction-end" }, .special),
    short("column-rule-inset", "<gap-inset>{1,2} [ / <gap-inset>{1,2} ]?", &.{ "column-rule-inset-cap-start", "column-rule-inset-cap-end", "column-rule-inset-junction-start", "column-rule-inset-junction-end" }, .special),
    short("row-rule-inset", "<gap-inset>{1,2} [ / <gap-inset>{1,2} ]?", &.{ "row-rule-inset-cap-start", "row-rule-inset-cap-end", "row-rule-inset-junction-start", "row-rule-inset-junction-end" }, .special),
    short("rule-inset", "<gap-inset>{1,2} [ / <gap-inset>{1,2} ]?", gap_inset_longhands, .special),
    // An item of each list a list's shorthand gives (row 15).
    short("animation", "<single-animation>#", animation_longhands, .special),
    short("transition", "<single-transition>#", transition_longhands, .special),
    short("animation-range", "[ <single-animation-range> <single-animation-range>? ]#", &.{ "animation-range-start", "animation-range-end" }, .special),
    short("scroll-timeline", "[ [ none | <dashed-ident> ] <axis>? ]#", &.{ "scroll-timeline-name", "scroll-timeline-axis" }, .special),
    short("view-timeline", "[ [ none | <dashed-ident> ] [ <axis> || <single-view-inset> ]? ]#", &.{ "view-timeline-name", "view-timeline-axis", "view-timeline-inset" }, .special),
    // CSS 2's breaks, as CSS Fragmentation 3 reads them: `always` is
    // `page`.
    short("page-break-before", "auto | always | avoid | left | right", &.{"break-before"}, .special),
    short("page-break-after", "auto | always | avoid | left | right", &.{"break-after"}, .special),
    short("page-break-inside", "auto | avoid", &.{"break-inside"}, .special),
    short("flex-flow", "<'flex-direction'> || <'flex-wrap'>", &.{ "flex-direction", "flex-wrap" }, .parts),
    short("flex", "none | [ <'flex-grow'> <'flex-shrink'>? || <'flex-basis'> ]", &.{ "flex-grow", "flex-shrink", "flex-basis" }, .special),
    short("gap", "<'row-gap'> <'column-gap'>?", &.{ "row-gap", "column-gap" }, .pair),
    // `place-content`'s one value a baseline: `justify-content` is
    // `start` (since 1.27, as Chrome 158 has it).
    short("place-content", "<'align-content'> <'justify-content'>?", &.{ "align-content", "justify-content" }, .pair),
    short("place-items", "<'align-items'> <'justify-items'>?", &.{ "align-items", "justify-items" }, .pair),
    short("place-self", "<'align-self'> <'justify-self'>?", &.{ "align-self", "justify-self" }, .pair),
    short("grid-row", "<'grid-row-start'> [ / <'grid-row-end'> ]?", &.{ "grid-row-start", "grid-row-end" }, .special),
    short("grid-column", "<'grid-column-start'> [ / <'grid-column-end'> ]?", &.{ "grid-column-start", "grid-column-end" }, .special),
    short("grid-area", "<'grid-row-start'> [ / <'grid-column-start'> [ / <'grid-row-end'> [ / <'grid-column-end'> ]? ]? ]?", &.{ "grid-row-start", "grid-column-start", "grid-row-end", "grid-column-end" }, .special),
    short("grid-template", "none | <'grid-template-rows'> / <'grid-template-columns'> | [ <line-names>? <string> <track-size>? <line-names>? ]+ [ / <explicit-track-list> ]?", grid_template_longhands, .special),
    short("grid", "<'grid-template'> | <'grid-template-rows'> / [ auto-flow && dense? ] <'grid-auto-columns'>? | [ auto-flow && dense? ] <'grid-auto-rows'>? / <'grid-template-columns'>", grid_longhands, .special),
    // `max-lines`' two parts each on its own: `3 ellipsis auto`.
    short("line-clamp", "none | [ <integer [1,∞]> || auto || <'block-ellipsis'> ] -webkit-legacy?", &.{ "max-lines", "block-ellipsis", "continue" }, .special),
    borderSide("border-top", "border-top"),
    borderSide("border-right", "border-right"),
    borderSide("border-bottom", "border-bottom"),
    borderSide("border-left", "border-left"),
    borderSide("border-block-start", "border-block-start"),
    borderSide("border-block-end", "border-block-end"),
    borderSide("border-inline-start", "border-inline-start"),
    borderSide("border-inline-end", "border-inline-end"),
    mapped("border", "<'border-top-width'> || <'border-top-style'> || <'border-top-color'>", border_widths ++ border_styles ++ border_colours, &.{
        .{ .from = "border-top-width", .to = border_widths },
        .{ .from = "border-top-style", .to = border_styles },
        .{ .from = "border-top-color", .to = border_colours },
    }),
    mapped("border-block", "<'border-top-width'> || <'border-top-style'> || <'border-top-color'>", &.{
        "border-block-start-width", "border-block-end-width",   "border-block-start-style",
        "border-block-end-style",   "border-block-start-color", "border-block-end-color",
    }, &.{
        .{ .from = "border-top-width", .to = &.{ "border-block-start-width", "border-block-end-width" } },
        .{ .from = "border-top-style", .to = &.{ "border-block-start-style", "border-block-end-style" } },
        .{ .from = "border-top-color", .to = &.{ "border-block-start-color", "border-block-end-color" } },
    }),
    mapped("border-inline", "<'border-top-width'> || <'border-top-style'> || <'border-top-color'>", &.{
        "border-inline-start-width", "border-inline-end-width",   "border-inline-start-style",
        "border-inline-end-style",   "border-inline-start-color", "border-inline-end-color",
    }, &.{
        .{ .from = "border-top-width", .to = &.{ "border-inline-start-width", "border-inline-end-width" } },
        .{ .from = "border-top-style", .to = &.{ "border-inline-start-style", "border-inline-end-style" } },
        .{ .from = "border-top-color", .to = &.{ "border-inline-start-color", "border-inline-end-color" } },
    }),
    short("border-radius", "<length-percentage [0,∞]>{1,4} [ / <length-percentage [0,∞]>{1,4} ]?", radii, .special),
    // The radii's names before CSS Backgrounds 3, as every browser still
    // reads them (the Compatibility Standard's): two values without a
    // slash each corner's horizontal and vertical radius (1.33).
    short("-webkit-border-radius", "<length-percentage [0,∞]>{1,4} [ / <length-percentage [0,∞]>{1,4} ]?", radii, .special),
    short("text-decoration", "<'text-decoration-line'> || <'text-decoration-thickness'> || <'text-decoration-style'> || <'text-decoration-color'>", &.{
        "text-decoration-line", "text-decoration-thickness", "text-decoration-style", "text-decoration-color",
    }, .parts),
    short("text-wrap", "<'text-wrap-mode'> || <'text-wrap-style'>", &.{ "text-wrap-mode", "text-wrap-style" }, .parts),
    short("white-space", "normal | pre | pre-wrap | pre-line | <'white-space-collapse'> || <'text-wrap-mode'>", &.{ "white-space-collapse", "text-wrap-mode" }, .special),
    short("list-style", "<'list-style-position'> || <'list-style-image'> || <'list-style-type'>", &.{
        "list-style-position", "list-style-image", "list-style-type",
    }, .special),
    short("font-synthesis", "none | [ weight || style || small-caps ]", &.{
        "font-synthesis-weight", "font-synthesis-style", "font-synthesis-small-caps", "font-synthesis-position",
    }, .special),
    short("font", "[ [ <'font-style'> || <font-variant-css2> || <'font-weight'> || <font-width-css3> ]? <'font-size'> [ / <'line-height'> ]? <'font-family'> ] | caption | icon | menu | message-box | small-caption | status-bar", &.{
        "font-style",              "font-variant-caps",       "font-weight",            "font-width",
        "font-size",               "line-height",             "font-family",            "font-size-adjust",
        "font-kerning",            "font-optical-sizing",     "font-variant-ligatures", "font-variant-numeric",
        "font-variant-east-asian", "font-variant-alternates", "font-variant-position",  "font-variation-settings",
        "font-feature-settings",   "font-language-override",  "font-variant-emoji",
    }, .special),
    short("font-variant", "normal | none | [ <common-lig-values> || <discretionary-lig-values> || <historical-lig-values> || <contextual-alt-values> || [ small-caps | all-small-caps | petite-caps | all-petite-caps | unicase | titling-caps ] || [ stylistic( <custom-ident> ) || historical-forms || styleset( <custom-ident># ) || character-variant( <custom-ident># ) || swash( <custom-ident> ) || ornaments( <custom-ident> ) || annotation( <custom-ident> ) ] || <numeric-figure-values> || <numeric-spacing-values> || <numeric-fraction-values> || ordinal || slashed-zero || <east-asian-variant-values> || <east-asian-width-values> || ruby || [ sub | super ] || [ text | emoji | unicode ] ]", &.{
        "font-variant-ligatures",  "font-variant-caps",     "font-variant-alternates", "font-variant-numeric",
        "font-variant-east-asian", "font-variant-position", "font-variant-emoji",
    }, .special),
    mapped("marker", "<'marker-start'>", &.{ "marker-start", "marker-mid", "marker-end" }, &.{
        .{ .from = "marker-start", .to = &.{ "marker-start", "marker-mid", "marker-end" } },
    }),
    // SVG 1.1's, which CSS replaced: `kerning` as `font-kerning` (auto
    // auto, a length of 0 none, another normal) - kept for SVG's
    // documents, though Chrome 159 reads it not. Not
    // `glyph-orientation-vertical` (since 1.40): Chrome 159 reads it
    // nowhere - `CSS.supports` false for every value, passed over in a
    // sheet, in `style=` and as an SVG attribute -, where 1.2 to 1.39
    // read it as `text-orientation` (Writing Modes 3 §10.2).
    short("kerning", "auto | <length>", &.{"font-kerning"}, .special),
    // A mask's layers, each part to its longhand's list, as a
    // background's (E38).
    short("mask", "<mask-layer>#", mask_longhands, .special),
    short("outline", "<'outline-width'> || <'outline-style'> || <'outline-color'>", &.{ "outline-width", "outline-style", "outline-color" }, .parts),
    short("border-image", "<'border-image-source'> || <'border-image-slice'> [ / <'border-image-width'> | / <'border-image-width'>? / <'border-image-outset'> ]? || <'border-image-repeat'>", &.{
        "border-image-source", "border-image-slice", "border-image-width", "border-image-outset", "border-image-repeat",
    }, .parts),
    short("offset", "[ <'offset-position'>? [ <'offset-path'> [ <'offset-distance'> || <'offset-rotate'> ]? ]? ]! [ / <'offset-anchor'> ]?", &.{
        "offset-position", "offset-path", "offset-distance", "offset-rotate", "offset-anchor",
    }, .parts),
    mapped("-webkit-text-stroke", "<'-webkit-text-stroke-width'> || <'-webkit-text-stroke-color'>", &.{ "-webkit-text-stroke-width", "-webkit-text-stroke-color" }, &.{}),
    // Row 17: the emphasis marks' shorthand, which leaves their
    // position alone (CSS Text Decoration 3 §3.3); and Blink's and
    // WebKit's names whose words are not the longhand's (`webkitWord`).
    short("text-emphasis", "<'text-emphasis-style'> || <'text-emphasis-color'>", &.{ "text-emphasis-style", "text-emphasis-color" }, .parts),
    // CSS Inline 3's (1.41): an edge without a trim trims both ends
    // (`expandShorthand`), as Chrome 159 has it.
    short("text-box", "normal | <'text-box-trim'> || <'text-box-edge'>", &.{ "text-box-trim", "text-box-edge" }, .parts),
    short("-webkit-text-combine", "none | horizontal", &.{"text-combine-upright"}, .special),
    short("-webkit-ruby-position", "before | after | inter-character", &.{"ruby-position"}, .special),
    short("-webkit-text-orientation", "vertical-right | mixed | upright | sideways | sideways-right", &.{"text-orientation"}, .special),
    // A position split into its sides; a background's layers, each part
    // to its longhand's list (E29).
    short("background-position", "<bg-position>#", &.{ "background-position-x", "background-position-y" }, .special),
    short("background", "[ <bg-layer> , ]* <final-bg-layer>", background_longhands, .special),
    // `all`: every property but direction and unicode-bidi, and only a
    // CSS-wide keyword (its longhands are filled in below).
    .{ .name = "all", .grammar = compile("<custom-ident !all>"), .longhands = &.{"all"}, .expand = .special },

    // Old names.
    alias("word-wrap", "overflow-wrap"),
    // The flex box's names before CSS Flexbox 1 (web-platform-tests'
    // webkit-aliases).
    alias("-webkit-align-content", "align-content"),
    alias("-webkit-align-items", "align-items"),
    alias("-webkit-align-self", "align-self"),
    alias("-webkit-flex", "flex"),
    alias("-webkit-flex-basis", "flex-basis"),
    alias("-webkit-flex-direction", "flex-direction"),
    alias("-webkit-flex-flow", "flex-flow"),
    alias("-webkit-flex-grow", "flex-grow"),
    alias("-webkit-flex-shrink", "flex-shrink"),
    alias("-webkit-flex-wrap", "flex-wrap"),
    alias("-webkit-justify-content", "justify-content"),
    alias("-webkit-order", "order"),
    // The gaps' names before CSS Box Alignment 3, as every browser
    // still reads them.
    alias("grid-gap", "gap"),
    alias("grid-row-gap", "row-gap"),
    alias("grid-column-gap", "column-gap"),
    alias("font-stretch", "font-width"),
    alias("-webkit-appearance", "appearance"),
    alias("-webkit-user-select", "user-select"),
    // The columns' names before CSS Multi-column Layout 1, as Blink and
    // WebKit still read them.
    alias("-webkit-columns", "columns"),
    alias("-webkit-column-count", "column-count"),
    alias("-webkit-column-width", "column-width"),
    alias("-webkit-column-gap", "column-gap"),
    alias("-webkit-column-rule", "column-rule"),
    alias("-webkit-column-rule-width", "column-rule-width"),
    alias("-webkit-column-rule-style", "column-rule-style"),
    alias("-webkit-column-rule-color", "column-rule-color"),
    alias("-webkit-column-span", "column-span"),
    alias("-webkit-box-decoration-break", "box-decoration-break"),
    alias("-webkit-border-top-left-radius", "border-top-left-radius"),
    alias("-webkit-border-top-right-radius", "border-top-right-radius"),
    alias("-webkit-border-bottom-right-radius", "border-bottom-right-radius"),
    alias("-webkit-border-bottom-left-radius", "border-bottom-left-radius"),
    // The -webkit- names of animations and transitions, as every
    // browser still reads them.
    alias("-webkit-animation", "animation"),
    alias("-webkit-animation-name", "animation-name"),
    alias("-webkit-animation-duration", "animation-duration"),
    alias("-webkit-animation-timing-function", "animation-timing-function"),
    alias("-webkit-animation-iteration-count", "animation-iteration-count"),
    alias("-webkit-animation-direction", "animation-direction"),
    alias("-webkit-animation-play-state", "animation-play-state"),
    alias("-webkit-animation-delay", "animation-delay"),
    alias("-webkit-animation-fill-mode", "animation-fill-mode"),
    alias("-webkit-transition", "transition"),
    alias("-webkit-transition-property", "transition-property"),
    alias("-webkit-transition-duration", "transition-duration"),
    alias("-webkit-transition-timing-function", "transition-timing-function"),
    alias("-webkit-transition-delay", "transition-delay"),
    // Row 17's -webkit- names, as Blink and WebKit still read them.
    alias("-webkit-writing-mode", "writing-mode"),
    alias("-webkit-text-emphasis", "text-emphasis"),
    alias("-webkit-text-emphasis-style", "text-emphasis-style"),
    alias("-webkit-text-emphasis-color", "text-emphasis-color"),
    alias("-webkit-text-emphasis-position", "text-emphasis-position"),

    // The -webkit- names Chrome 159 still reads (1.44), each as its
    // css_properties.json5 has it: another name of the standard property
    // (`alias_of`), ...
    alias("-webkit-backface-visibility", "backface-visibility"),
    alias("-webkit-box-shadow", "box-shadow"),
    alias("-webkit-box-sizing", "box-sizing"),
    alias("-webkit-clip-path", "clip-path"),
    alias("-webkit-filter", "filter"),
    alias("-webkit-font-feature-settings", "font-feature-settings"),
    alias("-webkit-hyphenate-character", "hyphenate-character"),
    alias("-webkit-opacity", "opacity"),
    alias("-webkit-perspective-origin", "perspective-origin"),
    alias("-webkit-shape-outside", "shape-outside"),
    alias("-webkit-shape-margin", "shape-margin"),
    alias("-webkit-shape-image-threshold", "shape-image-threshold"),
    alias("-webkit-transform-origin", "transform-origin"),
    alias("-webkit-transform-style", "transform-style"),
    alias("-webkit-mask-image", "mask-image"),
    alias("-webkit-mask-position", "mask-position"),
    alias("-webkit-mask-repeat", "mask-repeat"),
    alias("-webkit-mask-size", "mask-size"),
    alias("-webkit-print-color-adjust", "print-color-adjust"),
    alias("-webkit-text-size-adjust", "text-size-adjust"),
    alias("-webkit-app-region", "app-region"),
    // ... the flow-relative ones by their old words (before and after
    // the block's sides, start and end the line's) ...
    alias("-webkit-border-before", "border-block-start"),
    alias("-webkit-border-after", "border-block-end"),
    alias("-webkit-border-start", "border-inline-start"),
    alias("-webkit-border-end", "border-inline-end"),
    alias("-webkit-border-before-color", "border-block-start-color"),
    alias("-webkit-border-after-color", "border-block-end-color"),
    alias("-webkit-border-start-color", "border-inline-start-color"),
    alias("-webkit-border-end-color", "border-inline-end-color"),
    alias("-webkit-border-before-style", "border-block-start-style"),
    alias("-webkit-border-after-style", "border-block-end-style"),
    alias("-webkit-border-start-style", "border-inline-start-style"),
    alias("-webkit-border-end-style", "border-inline-end-style"),
    alias("-webkit-border-before-width", "border-block-start-width"),
    alias("-webkit-border-after-width", "border-block-end-width"),
    alias("-webkit-border-start-width", "border-inline-start-width"),
    alias("-webkit-border-end-width", "border-inline-end-width"),
    alias("-webkit-margin-before", "margin-block-start"),
    alias("-webkit-margin-after", "margin-block-end"),
    alias("-webkit-margin-start", "margin-inline-start"),
    alias("-webkit-margin-end", "margin-inline-end"),
    alias("-webkit-padding-before", "padding-block-start"),
    alias("-webkit-padding-after", "padding-block-end"),
    alias("-webkit-padding-start", "padding-inline-start"),
    alias("-webkit-padding-end", "padding-inline-end"),
    alias("-webkit-logical-width", "inline-size"),
    alias("-webkit-logical-height", "block-size"),
    alias("-webkit-min-logical-width", "min-inline-size"),
    alias("-webkit-min-logical-height", "min-block-size"),
    alias("-webkit-max-logical-width", "max-inline-size"),
    alias("-webkit-max-logical-height", "max-block-size"),
    // ... the standard one read with Blink's older words or forms
    // (`expandWebkit`) ...
    short("-webkit-background-clip", "[ <visual-box> | text ]#", &.{"background-clip"}, .special),
    short("-webkit-background-origin", "[ <visual-box> | border | padding | content ]#", &.{"background-origin"}, .special),
    // One size for both axes.
    short("-webkit-background-size", "<bg-size>#", &.{"background-size"}, .special),
    short("-webkit-mask-clip", "[ <webkit-box> | text ]#", &.{"mask-clip"}, .special),
    short("-webkit-mask-origin", "<webkit-box>#", &.{"mask-origin"}, .special),
    short("-webkit-mask-composite", "<webkit-composite>#", &.{"mask-composite"}, .special),
    short("-webkit-mask", "<webkit-mask-layer>#", mask_longhands, .special),
    // `always` is `column`.
    short("-webkit-column-break-before", "auto | always | avoid", &.{"break-before"}, .special),
    short("-webkit-column-break-after", "auto | always | avoid", &.{"break-after"}, .special),
    short("-webkit-column-break-inside", "auto | avoid", &.{"break-inside"}, .special),
    // `after-white-space`, Blink's for editing, as `auto`.
    short("-webkit-line-break", "auto | loose | normal | strict | after-white-space", &.{"line-break"}, .special),
    // A number is pixels, here and in `perspective()`.
    short("-webkit-perspective", "none | <length [0,∞]>", &.{"perspective"}, .special),
    short("-webkit-transform", "none | [ <transform-function-2d> | <webkit-transform-function-3d> ]+", &.{"transform"}, .special),
    // `border-image` with `fill` wherever a slice is given.
    short("-webkit-border-image", "<'border-image-source'> || <'border-image-slice'> [ / <'border-image-width'> | / <'border-image-width'>? / <'border-image-outset'> ]? || <'border-image-repeat'>", &.{
        "border-image-source", "border-image-slice", "border-image-width", "border-image-outset", "border-image-repeat",
    }, .parts),
    // ... and Blink's own, read and kept, nothing drawn by them:
    // smoothing (Linux has none), the tap highlight, dragging, a window's
    // drag region, printing, text inflation on phones, the locale, the
    // editing ones, Blink's inner decorations; and the longhands Blink
    // splits a property into that css.library keeps whole (each axis of
    // `border-spacing`, `transform-origin`, `perspective-origin`,
    // `mask-position`), and `-webkit-mask-box-image` (no `mask-border`).
    long("-webkit-font-smoothing", true, "auto", "auto | none | antialiased | subpixel-antialiased"),
    long("-webkit-tap-highlight-color", true, "rgba(0, 0, 0, 0.18)", "<color>"),
    long("-webkit-user-drag", false, "auto", "auto | none | element"),
    long("app-region", false, "none", "none | drag | no-drag"),
    long("print-color-adjust", true, "economy", "economy | exact"),
    long("text-size-adjust", true, "auto", "auto | none | <percentage [0,∞]>"),
    long("-webkit-locale", true, "auto", "auto | <string>"),
    long("-webkit-rtl-ordering", true, "logical", "logical | visual"),
    long("-webkit-user-modify", true, "read-only", "read-only | read-write | read-write-plaintext-only"),
    long("-webkit-text-decorations-in-effect", true, "none", "none | [ underline || overline || line-through || blink ]"),
    long("-webkit-border-horizontal-spacing", true, "0px", "<length [0,∞]>"),
    long("-webkit-border-vertical-spacing", true, "0px", "<length [0,∞]>"),
    long("-webkit-transform-origin-x", false, "50%", "<length-percentage> | left | center | right"),
    long("-webkit-transform-origin-y", false, "50%", "<length-percentage> | top | center | bottom"),
    long("-webkit-transform-origin-z", false, "0px", "<length>"),
    long("-webkit-perspective-origin-x", false, "50%", "<length-percentage> | left | center | right"),
    long("-webkit-perspective-origin-y", false, "50%", "<length-percentage> | top | center | bottom"),
    long("-webkit-mask-position-x", false, "0%", "[ center | [ left | right ] <length-percentage>? | <length-percentage> ]#"),
    long("-webkit-mask-position-y", false, "0%", "[ center | [ top | bottom ] <length-percentage>? | <length-percentage> ]#"),
    long("-webkit-mask-box-image-source", false, "none", "none | <image>"),
    long("-webkit-mask-box-image-slice", false, "0 fill", "[ <number [0,∞]> | <percentage [0,∞]> ]{1,4} && fill?"),
    long("-webkit-mask-box-image-width", false, "auto", "[ <length-percentage [0,∞]> | <number [0,∞]> | auto ]{1,4}"),
    long("-webkit-mask-box-image-outset", false, "0", "[ <length [0,∞]> | <number [0,∞]> ]{1,4}"),
    long("-webkit-mask-box-image-repeat", false, "stretch", "[ stretch | repeat | round | space ]{1,2}"),
    short("-webkit-mask-box-image", "<'-webkit-mask-box-image-source'> || <'-webkit-mask-box-image-slice'> [ / <'-webkit-mask-box-image-width'> | / <'-webkit-mask-box-image-width'>? / <'-webkit-mask-box-image-outset'> ]? || <'-webkit-mask-box-image-repeat'>", &.{
        "-webkit-mask-box-image-source", "-webkit-mask-box-image-slice", "-webkit-mask-box-image-width", "-webkit-mask-box-image-outset", "-webkit-mask-box-image-repeat",
    }, .parts),
    // Blink's, with a field each (approved 2026-12-25, since 1.44): the
    // text drawn as dots, and the box's reflection, `none` its initial
    // value alone (Chrome 159 does not read the word).
    long("-webkit-text-security", true, "none", "none | disc | circle | square"),
    long("-webkit-box-reflect", false, "none", "[ above | below | left | right ] [ <length-percentage> <webkit-reflect-mask>? ]?"),
};

/// `font-language-override`'s string: one to four characters from U+20
/// to U+7E, as an OpenType tag's are, the spaces that pad it to four
/// counted (CSS Fonts 4 §6.14).
fn languageTagValid(values: *const syntax.Values, matches: []const grammar.Match) bool {
    for (matches) |m| {
        if (m.role != .leaf or m.node.kind != .basic or m.node.basic != .string) continue;
        const text = values.string(values.items()[m.start].value);
        if (text.len == 0 or text.len > 4) return false;
        for (text) |c| if (c < 0x20 or c > 0x7E) return false;
    }
    return true;
}

/// Every `path()`'s string SVG's path data without an error, as Chrome
/// 159 reads it in `clip-path`, `shape-outside` and `offset-path` (1.44):
/// a move first, each command with whole sets of numbers - an arc's
/// flags `0` or `1` -, none after a close but a command; not empty.
fn pathsValid(values: *const syntax.Values, matches: []const grammar.Match) bool {
    for (matches, 0..) |m, i| {
        if (m.role != .function or !std.ascii.eqlIgnoreCase(m.node.text, "path")) continue;
        for (matches[i + 1 ..][0..m.inner]) |a| {
            if (a.role != .leaf or a.node.kind != .basic or a.node.basic != .string) continue;
            if (!pathDataValid(values.string(values.items()[a.start].value))) return false;
        }
    }
    return true;
}

pub fn pathDataValid(text: []const u8) bool {
    var end: usize = 0;
    return pathDataRead(text, &end);
}

/// The longest start of `text` that is whole commands of SVG's path
/// data, up to its first error - as SVG draws a `<path>`'s `d`
/// attribute, which is the hint of `d` (1.49) -; empty where the data
/// starts with one.
pub fn pathDataPrefix(text: []const u8) []const u8 {
    var end: usize = 0;
    _ = pathDataRead(text, &end);
    return text[0..end];
}

/// Whether `text` is path data without an error, `end` set past the
/// last whole command read.
fn pathDataRead(text: []const u8, end: *usize) bool {
    var r = PathReader{ .text = text };
    r.space();
    if (r.at == text.len) return false;
    var first = true;
    var command: u8 = 0;
    while (true) {
        r.space();
        if (r.at == text.len) return true;
        const c = text[r.at];
        if (std.ascii.isAlphabetic(c)) {
            command = c;
            r.at += 1;
        } else if (command == 0 or command == 'Z' or command == 'z') {
            return false;
        }
        if (first and command != 'M' and command != 'm') return false;
        first = false;
        const count: usize = switch (command) {
            'Z', 'z' => 0,
            'H', 'h', 'V', 'v' => 1,
            'M', 'm', 'L', 'l', 'T', 't' => 2,
            'S', 's', 'Q', 'q' => 4,
            'C', 'c' => 6,
            'A', 'a' => 7,
            else => return false,
        };
        for (0..count) |k| {
            if (k > 0) r.comma();
            r.space();
            const ok = if ((command == 'A' or command == 'a') and (k == 3 or k == 4)) r.flag() else r.number();
            if (!ok) return false;
        }
        end.* = r.at;
        // A number set after a move goes on as lines.
        if (command == 'M') command = 'L';
        if (command == 'm') command = 'l';
        // A comma between two sets, none after the last.
        if (count > 0) {
            r.space();
            if (r.at < text.len and text[r.at] == ',') {
                r.at += 1;
                if (r.peekEnd()) return false;
            }
        }
    }
}

const PathReader = struct {
    text: []const u8,
    at: usize = 0,

    fn space(r: *PathReader) void {
        while (r.at < r.text.len and (r.text[r.at] == ' ' or r.text[r.at] == '\t' or r.text[r.at] == '\n' or r.text[r.at] == '\r' or r.text[r.at] == 0x0C)) r.at += 1;
    }

    /// Spaces with one comma among them.
    fn comma(r: *PathReader) void {
        r.space();
        if (r.at < r.text.len and r.text[r.at] == ',') r.at += 1;
        r.space();
    }

    fn peekEnd(r: *PathReader) bool {
        var k = r.at;
        while (k < r.text.len and (r.text[k] == ' ' or r.text[k] == '\t' or r.text[k] == '\n' or r.text[k] == '\r' or r.text[k] == 0x0C)) k += 1;
        return k == r.text.len or std.ascii.isAlphabetic(r.text[k]);
    }

    fn flag(r: *PathReader) bool {
        if (r.at >= r.text.len or (r.text[r.at] != '0' and r.text[r.at] != '1')) return false;
        r.at += 1;
        return true;
    }

    fn digits(r: *PathReader) usize {
        const from = r.at;
        while (r.at < r.text.len and std.ascii.isDigit(r.text[r.at])) r.at += 1;
        return r.at - from;
    }

    fn number(r: *PathReader) bool {
        if (r.at < r.text.len and (r.text[r.at] == '+' or r.text[r.at] == '-')) r.at += 1;
        var whole = r.digits();
        if (r.at < r.text.len and r.text[r.at] == '.') {
            r.at += 1;
            whole += r.digits();
        }
        if (whole == 0) return false;
        if (r.at < r.text.len and (r.text[r.at] == 'e' or r.text[r.at] == 'E')) {
            const back = r.at;
            r.at += 1;
            if (r.at < r.text.len and (r.text[r.at] == '+' or r.text[r.at] == '-')) r.at += 1;
            if (r.digits() == 0) r.at = back;
        }
        return true;
    }
};

fn borderSide(comptime name: []const u8, comptime prefix: []const u8) Property {
    return mapped(name, "<'border-top-width'> || <'border-top-style'> || <'border-top-color'>", &.{
        prefix ++ "-width", prefix ++ "-style", prefix ++ "-color",
    }, &.{
        .{ .from = "border-top-width", .to = &.{prefix ++ "-width"} },
        .{ .from = "border-top-style", .to = &.{prefix ++ "-style"} },
        .{ .from = "border-top-color", .to = &.{prefix ++ "-color"} },
    });
}

/// The grammars the properties' grammars name.
const named_table = [_]struct { []const u8, Node }{
    .{ "line-style", compile("none | hidden | dotted | dashed | solid | double | groove | ridge | inset | outset") },
    .{ "line-width", compile("<length [0,∞]> | thin | medium | thick") },
    .{ "absolute-size", compile("xx-small | x-small | small | medium | large | x-large | xx-large | xxx-large") },
    .{ "relative-size", compile("larger | smaller") },
    .{ "generic-family", compile("serif | sans-serif | monospace | cursive | fantasy | system-ui | math | emoji | fangsong | ui-serif | ui-sans-serif | ui-monospace | ui-rounded") },
    .{ "font-weight-absolute", compile("normal | bold | <number [1,1000]>") },
    .{ "font-width-css3", compile("normal | ultra-condensed | extra-condensed | condensed | semi-condensed | semi-expanded | expanded | extra-expanded | ultra-expanded") },
    .{ "font-variant-css2", compile("normal | small-caps") },
    .{ "feature-tag-value", compile("<opentype-tag> [ <integer [0,∞]> | on | off ]?") },
    .{ "common-lig-values", compile("common-ligatures | no-common-ligatures") },
    .{ "discretionary-lig-values", compile("discretionary-ligatures | no-discretionary-ligatures") },
    .{ "historical-lig-values", compile("historical-ligatures | no-historical-ligatures") },
    .{ "contextual-alt-values", compile("contextual | no-contextual") },
    .{ "numeric-figure-values", compile("lining-nums | oldstyle-nums") },
    .{ "numeric-spacing-values", compile("proportional-nums | tabular-nums") },
    .{ "numeric-fraction-values", compile("diagonal-fractions | stacked-fractions") },
    .{ "east-asian-variant-values", compile("jis78 | jis83 | jis90 | jis04 | simplified | traditional") },
    .{ "east-asian-width-values", compile("full-width | proportional-width") },
    // Not `run-in`: Chrome 159 reads it not (1.44).
    .{ "display-outside", compile("block | inline") },
    .{ "display-inside", compile("flow | flow-root | table | flex | grid | ruby | math") },
    .{ "display-listitem", compile("<display-outside>? && [ flow | flow-root ]? && list-item") },
    // Of ruby's internal values `ruby-text` alone, since 1.35: Chrome
    // 159 reads no `ruby-base`, `ruby-base-container` or
    // `ruby-text-container` (`CSS.supports` says false), and a page's
    // `rbc { display: ruby-base-container }` leaves an `rbc` inline.
    .{ "display-internal", compile("table-row-group | table-header-group | table-footer-group | table-row | table-cell | table-column-group | table-column | table-caption | ruby-text") },
    .{ "display-box", compile("contents | none") },
    .{ "display-legacy", compile("inline-block | inline-table | inline-flex | inline-grid | -webkit-box | -webkit-inline-box") },
    .{ "ratio", compile("<number [0,∞]> [ / <number [0,∞]> ]?") },
    .{ "baseline-position", compile("[ first | last ]? baseline") },
    .{ "content-distribution", compile("space-between | space-around | space-evenly | stretch") },
    .{ "overflow-position", compile("unsafe | safe") },
    // `flow-start` and `flow-end`: Chrome 158's names of `flex-start`
    // and `flex-end`, kept as their own values since 1.27 (1.26 read
    // them as `flex-start` and `flex-end`).
    .{ "content-position", compile("center | start | end | flex-start | flex-end | flow-start | flow-end") },
    .{ "self-position", compile("center | start | end | self-start | self-end | flex-start | flex-end | flow-start | flow-end") },
    // CSS Grid 2's tracks, lines and areas (E44).
    .{ "line-names", compile("'[' <custom-ident !span !auto>* ']'") },
    .{ "track-breadth", compile("<length-percentage [0,∞]> | <flex [0,∞]> | min-content | max-content | auto") },
    .{ "inflexible-breadth", compile("<length-percentage [0,∞]> | min-content | max-content | auto") },
    .{ "fixed-breadth", compile("<length-percentage [0,∞]>") },
    .{ "track-size", compile("<track-breadth> | minmax( <inflexible-breadth> , <track-breadth> ) | fit-content( <length-percentage [0,∞]> )") },
    .{ "fixed-size", compile("<fixed-breadth> | minmax( <fixed-breadth> , <track-breadth> ) | minmax( <inflexible-breadth> , <fixed-breadth> )") },
    .{ "track-repeat", compile("repeat( <integer [1,∞]> , [ <line-names>? <track-size> ]+ <line-names>? )") },
    .{ "auto-repeat", compile("repeat( [ auto-fill | auto-fit ] , [ <line-names>? <fixed-size> ]+ <line-names>? )") },
    .{ "fixed-repeat", compile("repeat( <integer [1,∞]> , [ <line-names>? <fixed-size> ]+ <line-names>? )") },
    .{ "track-list", compile("[ <line-names>? [ <track-size> | <track-repeat> ] ]+ <line-names>?") },
    .{ "auto-track-list", compile("[ <line-names>? [ <fixed-size> | <fixed-repeat> ] ]* <line-names>? <auto-repeat> [ <line-names>? [ <fixed-size> | <fixed-repeat> ] ]* <line-names>?") },
    .{ "explicit-track-list", compile("[ <line-names>? <track-size> ]+ <line-names>?") },
    .{ "line-name-list", compile("[ <line-names> | <name-repeat> ]+") },
    .{ "name-repeat", compile("repeat( [ <integer [1,∞]> | auto-fill ] , <line-names>+ )") },
    // A math function is an integer of the first range it can be: of
    // the positive ones (`calc(1.1)` is 1).
    .{ "grid-line", compile("auto | <custom-ident !span !auto> | [ <integer [1,∞]> | <integer [-∞,-1]> ] && <custom-ident !span !auto>? | span && [ <integer [1,∞]> || <custom-ident !span !auto> ]") },
    .{ "animateable-feature", compile("scroll-position | contents | <custom-ident !will-change !none !all !auto !scroll-position !contents>") },
    // CSS Values 4's <position>, its longest forms first.
    .{ "position", compile("[ [ left | right ] <length-percentage> ] && [ [ top | bottom ] <length-percentage> ] | [ left | center | right ] && [ top | center | bottom ] | [ left | center | right | <length-percentage> ] [ top | center | bottom | <length-percentage> ] | left | center | right | top | bottom | <length-percentage>") },
    // CSS Shapes 1 and 2's.
    .{ "shape-box", compile("<visual-box> | margin-box") },
    .{ "basic-shape", compile("<inset()> | <rect()> | <xywh()> | <circle()> | <ellipse()> | <polygon()> | <path()> | <shape()>") },
    .{ "basic-shape-rect", compile("<inset()> | <rect()> | <xywh()>") },
    .{ "inset()", compile("inset( <length-percentage>{1,4} [ round <'border-radius'> ]? )") },
    .{ "rect()", compile("rect( [ <length-percentage> | auto ]{4} [ round <'border-radius'> ]? )") },
    .{ "xywh()", compile("xywh( <length-percentage>{2} <length-percentage [0,∞]>{2} [ round <'border-radius'> ]? )") },
    .{ "shape-radius", compile("<length-percentage [0,∞]> | closest-side | farthest-side | closest-corner | farthest-corner") },
    .{ "circle()", compile("circle( <shape-radius>? [ at <position> ]? )") },
    .{ "ellipse()", compile("ellipse( [ <shape-radius>{2} ]? [ at <position> ]? )") },
    .{ "polygon()", compile("polygon( [ <'fill-rule'>? [ round <length [0,∞]> ]? , ]? [ <length-percentage> <length-percentage> ]# )") },
    .{ "path()", compile("path( [ <'fill-rule'> , ]? <string> )") },
    .{ "shape()", compile("shape( <'fill-rule'>? from <position> , <shape-command># )") },
    .{ "shape-command", compile("move <command-end-point> | line <command-end-point> | close | hline [ to [ <length-percentage> | left | center | right | x-start | x-end ] | by <length-percentage> ] | vline [ to [ <length-percentage> | top | center | bottom | y-start | y-end ] | by <length-percentage> ] | curve [ to <position> with <control-point> [ / <control-point> ]? | by <coordinate-pair> with <relative-control-point> [ / <relative-control-point> ]? ] | smooth [ to <position> [ with <control-point> ]? | by <coordinate-pair> [ with <relative-control-point> ]? ] | arc <command-end-point> [ [ of <length-percentage>{1,2} ] && [ cw | ccw ]? && [ large | small ]? && [ rotate <angle> ]? ]") },
    .{ "command-end-point", compile("to <position> | by <coordinate-pair>") },
    // A pair with `from` before a <position>, which a pair alone is.
    .{ "control-point", compile("<coordinate-pair> from [ start | end | origin ] | <position>") },
    .{ "relative-control-point", compile("<coordinate-pair> [ from [ start | end | origin ] ]?") },
    .{ "coordinate-pair", compile("<length-percentage>{2}") },
    .{ "counter-name", compile("<custom-ident !none>") },
    .{ "reversed-counter-name", compile("reversed( <custom-ident !none> )") },
    .{ "counter-style", compile("<custom-ident !none>") },
    // CSS Counter Styles 3 §6.1, as Chrome 159 reads it: strings alone,
    // no pictures; two at least for `numeric` and `alphabetic`
    // (`symbolsValid`). Since 1.41.
    .{ "symbols()", compile("symbols( <symbols-type>? <string>+ )") },
    .{ "symbols-type", compile("cyclic | numeric | alphabetic | symbolic | fixed") },
    // A counter's style `none` too, as CSS 2 and Chrome 159 have it: it
    // writes nothing (since 1.41). A counter named `none` is read, as
    // Chrome 159 reads `counter(none)` - `none` is not a keyword of the
    // function's (since 1.41).
    .{ "counter()", compile("counter( <custom-ident> [ , [ <counter-style> | <symbols()> | none ] ]? )") },
    .{ "counters()", compile("counters( <custom-ident> , <string> [ , [ <counter-style> | <symbols()> | none ] ]? )") },
    .{ "attr()", compile("attr( <ident> )") },
    .{ "quote", compile("open-quote | close-quote | no-open-quote | no-close-quote") },
    .{ "content-replacement", compile("<image>") },
    .{ "content-list", compile("[ <string> | <image> | <counter()> | <counters()> | <attr()> | <quote> ]+") },
    // A colour may have SVG 1.1's ICC colour after it, which is read and
    // passed over: the colour is the one drawn, in sRGB (E25).
    .{ "paint", compile("none | <color> <icc-color()>? | <url> [ none | <color> <icc-color()>? ]? | context-fill | context-stroke") },
    .{ "icc-color()", compile("icc-color( <ident> [ ,? <number> ]+ )") },
    // CSS Backgrounds 3's (E29).
    .{ "bg-image", compile("none | <image>") },
    // `border-area text` (since 1.44) the union of the two, written back
    // in this order.
    .{ "bg-clip", compile("<visual-box> | [ border-area || text ]") },
    // Its longest forms first: an item of a list is the first way it
    // matches.
    .{ "bg-position", compile("[ center | [ left | right ] <length-percentage>? ] && [ center | [ top | bottom ] <length-percentage>? ] | [ left | center | right | <length-percentage> ] [ top | center | bottom | <length-percentage> ] | [ left | center | right | top | bottom | <length-percentage> ]") },
    .{ "bg-size", compile("[ <length-percentage [0,∞]> | auto ]{1,2} | cover | contain") },
    .{ "repeat-style", compile("repeat-x | repeat-y | [ repeat | space | round | no-repeat ]{1,2}") },
    .{ "attachment", compile("scroll | fixed | local") },
    .{ "visual-box", compile("content-box | padding-box | border-box") },
    .{ "bg-layer", compile("<bg-image> || <bg-position> [ / <bg-size> ]? || <repeat-style> || <attachment> || <bg-box> || <bg-box>") },
    .{ "final-bg-layer", compile("<'background-color'> || <bg-image> || <bg-position> [ / <bg-size> ]? || <repeat-style> || <attachment> || <bg-box> || <bg-box>") },
    // A layer's boxes: `border-area` (since 1.43) and `text` (with it,
    // since 1.44) its clip alone.
    .{ "bg-box", compile("<visual-box> | [ border-area || text ]") },
    // CSS Transforms 1 and 2's functions, which a registered custom
    // property's syntax names. `transform` takes the two-dimensional
    // ones (E24, brought forward from row 8) and the three-dimensional
    // ones (row 16).
    // Their names as CSSOM writes them back (web-platform-tests'
    // transform-valid): translateX, but scalex and skewx - and scalez.
    .{ "transform-function-2d", compile("matrix( <number>#{6} ) | translate( <length-percentage> [ , <length-percentage> ]? ) | translateX( <length-percentage> ) | translateY( <length-percentage> ) | scale( [ <number> | <percentage> ]#{1,2} ) | scalex( [ <number> | <percentage> ] ) | scaley( [ <number> | <percentage> ] ) | rotate( [ <angle> | <number [0,0]> ] ) | skew( [ <angle> | <number [0,0]> ] [ , [ <angle> | <number [0,0]> ] ]? ) | skewx( [ <angle> | <number [0,0]> ] ) | skewy( [ <angle> | <number [0,0]> ] )") },
    .{ "transform-function-3d", compile("matrix3d( <number>#{16} ) | translate3d( <length-percentage> , <length-percentage> , <length> ) | translateZ( <length> ) | scale3d( [ <number> | <percentage> ]#{3} ) | scalez( [ <number> | <percentage> ] ) | rotate3d( <number> , <number> , <number> , [ <angle> | <number [0,0]> ] ) | rotateX( [ <angle> | <number [0,0]> ] ) | rotateY( [ <angle> | <number [0,0]> ] ) | rotateZ( [ <angle> | <number [0,0]> ] ) | perspective( [ <length [0,∞]> | none ] )") },
    .{ "transform-function", compile("matrix( <number>#{6} ) | translate( <length-percentage> [ , <length-percentage> ]? ) | translateX( <length-percentage> ) | translateY( <length-percentage> ) | scale( [ <number> | <percentage> ]#{1,2} ) | scaleX( [ <number> | <percentage> ] ) | scaleY( [ <number> | <percentage> ] ) | rotate( [ <angle> | <number [0,0]> ] ) | skew( [ <angle> | <number [0,0]> ] [ , [ <angle> | <number [0,0]> ] ]? ) | skewX( [ <angle> | <number [0,0]> ] ) | skewY( [ <angle> | <number [0,0]> ] ) | matrix3d( <number>#{16} ) | translate3d( <length-percentage> , <length-percentage> , <length> ) | translateZ( <length> ) | scale3d( [ <number> | <percentage> ]#{3} ) | scaleZ( [ <number> | <percentage> ] ) | rotate3d( <number> , <number> , <number> , [ <angle> | <number [0,0]> ] ) | rotateX( [ <angle> | <number [0,0]> ] ) | rotateY( [ <angle> | <number [0,0]> ] ) | rotateZ( [ <angle> | <number [0,0]> ] ) | perspective( [ <length [0,∞]> | none ] )") },
    .{ "transform-list", compile("<transform-function>+") },
    // `-webkit-transform`'s (1.44): `perspective()` of a number too.
    .{ "webkit-transform-function-3d", compile("matrix3d( <number>#{16} ) | translate3d( <length-percentage> , <length-percentage> , <length> ) | translateZ( <length> ) | scale3d( [ <number> | <percentage> ]#{3} ) | scalez( [ <number> | <percentage> ] ) | rotate3d( <number> , <number> , <number> , [ <angle> | <number [0,0]> ] ) | rotateX( [ <angle> | <number [0,0]> ] ) | rotateY( [ <angle> | <number [0,0]> ] ) | rotateZ( [ <angle> | <number [0,0]> ] ) | perspective( [ <length [0,∞]> | <number [0,∞]> | none ] )") },
    .{ "blend-mode", compile("normal | multiply | screen | overlay | darken | lighten | color-dodge | color-burn | hard-light | soft-light | difference | exclusion | hue | saturation | color | luminosity") },
    .{ "filter-function", compile("blur( <length [0,∞]>? ) | brightness( [ <number [0,∞]> | <percentage [0,∞]> ]? ) | contrast( [ <number [0,∞]> | <percentage [0,∞]> ]? ) | drop-shadow( [ <color>? && [ <length>{2} <length [0,∞]>? ] ] ) | grayscale( [ <number [0,∞]> | <percentage [0,∞]> ]? ) | hue-rotate( [ <angle> | <number [0,0]> ]? ) | invert( [ <number [0,∞]> | <percentage [0,∞]> ]? ) | opacity( [ <number [0,∞]> | <percentage [0,∞]> ]? ) | saturate( [ <number [0,∞]> | <percentage [0,∞]> ]? ) | sepia( [ <number [0,∞]> | <percentage [0,∞]> ]? )") },
    // CSS Images 3 and 4's pictures (E38): an address, a gradient,
    // `image-set()`'s choices, or of `light-dark()`'s two the one the
    // colour scheme picks. `image()`, `cross-fade()` and `element()` not
    // before every browser has them.
    .{ "image", compile("<url> | <gradient> | <image-set()> | <-webkit-image-set()> | <light-dark()> | <image()> | <webkit-image>") },
    // WebKit's pictures Chrome 159 keeps (1.44): the prefixed gradients,
    // whose direction is where they start and whose angles turn from
    // the right against the clock; the old `-webkit-gradient()` between
    // two points or two circles; `-webkit-cross-fade()` of two pictures.
    .{ "webkit-image", compile("<-webkit-linear-gradient()> | <-webkit-repeating-linear-gradient()> | <-webkit-radial-gradient()> | <-webkit-repeating-radial-gradient()> | <-webkit-gradient()> | <-webkit-cross-fade()>") },
    .{ "-webkit-linear-gradient()", compile("-webkit-linear-gradient( [ <webkit-linear-head> , ]? <webkit-stop-list> )") },
    .{ "-webkit-repeating-linear-gradient()", compile("-webkit-repeating-linear-gradient( [ <webkit-linear-head> , ]? <webkit-stop-list> )") },
    .{ "-webkit-radial-gradient()", compile("-webkit-radial-gradient( [ <webkit-position> , ]? [ <webkit-shape-size> , ]? <webkit-stop-list> )") },
    .{ "-webkit-repeating-radial-gradient()", compile("-webkit-repeating-radial-gradient( [ <webkit-position> , ]? [ <webkit-shape-size> , ]? <webkit-stop-list> )") },
    .{ "webkit-linear-head", compile("[ <angle> | <number [0,0]> | [ left | right ] || [ top | bottom ] ] || <color-interpolation-method>") },
    .{ "webkit-stop-list", compile("<linear-color-stop> [ , <linear-color-stop> ]*") },
    .{ "webkit-position", compile("[ left | center | right | <length-percentage> ] [ top | center | bottom | <length-percentage> ]? | [ top | bottom ] [ left | center | right ]?") },
    .{ "webkit-shape-size", compile("[ circle | ellipse ] || [ closest-side | closest-corner | farthest-side | farthest-corner | contain | cover ] | <length-percentage [0,∞]>{2}") },
    .{ "-webkit-gradient()", compile("-webkit-gradient( [ linear , <webkit-point> , <webkit-point> | radial , <webkit-point> , <number [0,∞]> , <webkit-point> , <number [0,∞]> ] [ , <webkit-stop> ]* )") },
    .{ "webkit-point", compile("[ left | center | right | <number> | <percentage> ] [ top | center | bottom | <number> | <percentage> ]") },
    .{ "webkit-stop", compile("from( <color> ) | to( <color> ) | color-stop( [ <number> | <percentage> ] , <color> )") },
    .{ "-webkit-cross-fade()", compile("-webkit-cross-fade( [ <image> | none ] , [ <image> | none ] , [ <number> | <percentage> ] )") },
    .{ "image()", compile("image( <color> )") },
    .{ "light-dark()", compile("light-dark( [ <image> | none ] , [ <image> | none ] )") },
    .{ "image-set()", compile("image-set( <image-set-option># )") },
    .{ "-webkit-image-set()", compile("-webkit-image-set( <image-set-option># )") },
    // No `image-set()` in another (Chrome 159 drops it, 1.44).
    .{ "image-set-option", compile("[ <image-set-image> | <string> ] [ <resolution [0,∞]> || type( <string> ) ]?") },
    .{ "image-set-image", compile("<url> | <gradient> | <light-dark()> | <image()> | <webkit-image>") },
    // `cursor`'s pictures (CSS UI 4 §5.1): addresses alone, chosen among
    // by `image-set()` and `light-dark()`, each with its hot spot.
    .{ "cursor-image", compile("[ <url> | <cursor-image-set()> | <cursor-light-dark()> ] [ <number> <number> ]?") },
    .{ "cursor-image-set()", compile("image-set( <cursor-image-set-option># )") },
    .{ "cursor-image-set-option", compile("[ <url> | <string> ] [ <resolution [0,∞]> || type( <string> ) ]?") },
    .{ "cursor-light-dark()", compile("light-dark( [ <url> | <cursor-image-set()> ] , [ <url> | <cursor-image-set()> ] )") },
    .{ "cursor-predefined", compile("auto | default | none | context-menu | help | pointer | progress | wait | cell | crosshair | text | vertical-text | alias | copy | move | no-drop | not-allowed | grab | grabbing | e-resize | n-resize | ne-resize | nw-resize | s-resize | se-resize | sw-resize | w-resize | ew-resize | ns-resize | nesw-resize | nwse-resize | col-resize | row-resize | all-scroll | zoom-in | zoom-out") },
    .{ "gradient", compile("<linear-gradient()> | <repeating-linear-gradient()> | <radial-gradient()> | <repeating-radial-gradient()> | <conic-gradient()> | <repeating-conic-gradient()>") },
    .{ "linear-gradient()", compile("linear-gradient( [ <linear-gradient-head> , ]? <color-stop-list> )") },
    .{ "repeating-linear-gradient()", compile("repeating-linear-gradient( [ <linear-gradient-head> , ]? <color-stop-list> )") },
    .{ "radial-gradient()", compile("radial-gradient( [ <radial-gradient-head> , ]? <color-stop-list> )") },
    .{ "repeating-radial-gradient()", compile("repeating-radial-gradient( [ <radial-gradient-head> , ]? <color-stop-list> )") },
    .{ "conic-gradient()", compile("conic-gradient( [ <conic-gradient-head> , ]? <angular-color-stop-list> )") },
    .{ "repeating-conic-gradient()", compile("repeating-conic-gradient( [ <conic-gradient-head> , ]? <angular-color-stop-list> )") },
    .{ "linear-gradient-head", compile("[ <angle> | <number [0,0]> | to <side-or-corner> ] || <color-interpolation-method>") },
    .{ "side-or-corner", compile("[ left | right ] || [ top | bottom ]") },
    // A circle's size one length, an ellipse's two; one length alone is a
    // circle's, two an ellipse's (CSS Images 4 §3.2).
    .{ "radial-gradient-head", compile("[ <radial-shape-size>? [ at <position> ]? ]! || <color-interpolation-method>") },
    .{ "radial-shape-size", compile("[ circle | ellipse ] || <radial-extent> | circle || <length [0,∞]> | ellipse || <length-percentage [0,∞]>{2}") },
    .{ "radial-extent", compile("closest-corner | closest-side | farthest-corner | farthest-side") },
    .{ "conic-gradient-head", compile("[ [ from [ <angle> | <number [0,0]> ] ]? [ at <position> ]? ]! || <color-interpolation-method>") },
    // A hint between two stops, never two hints together nor one at an
    // end.
    .{ "color-stop-list", compile("<linear-color-stop> [ , [ <length-percentage> , ]? <linear-color-stop> ]*") },
    .{ "linear-color-stop", compile("<color> <length-percentage>{0,2}") },
    .{ "angular-color-stop-list", compile("<angular-color-stop> [ , [ <angle-percentage-zero> , ]? <angular-color-stop> ]*") },
    .{ "angular-color-stop", compile("<color> <angle-percentage-zero>{0,2}") },
    .{ "angle-percentage-zero", compile("<angle-percentage> | <number [0,0]>") },
    // CSS Color 4's (§12.1).
    .{ "color-interpolation-method", compile("in [ <rectangular-color-space> | <polar-color-space> <hue-interpolation-method>? ]") },
    .{ "rectangular-color-space", compile("srgb | srgb-linear | display-p3 | display-p3-linear | a98-rgb | prophoto-rgb | rec2020 | lab | oklab | xyz | xyz-d50 | xyz-d65") },
    .{ "polar-color-space", compile("hsl | hwb | lch | oklch") },
    .{ "hue-interpolation-method", compile("[ shorter | longer | increasing | decreasing ] hue") },
    // Shadows (CSS Backgrounds 3 §7.1, CSS Text Decoration 3 §4).
    .{ "box-shadow-item", compile("<color>? && [ <length>{2} [ <length [0,∞]> <length>? ]? ] && inset?") },
    .{ "text-shadow-item", compile("<color>? && [ <length>{2} <length [0,∞]>? ]") },
    // CSS Masking 1's and CSS Motion 1's.
    .{ "geometry-box", compile("<shape-box> | fill-box | stroke-box | view-box") },
    .{ "coord-box", compile("content-box | padding-box | border-box | fill-box | stroke-box | view-box") },
    .{ "masking-mode", compile("alpha | luminance | match-source") },
    .{ "compositing-operator", compile("add | subtract | intersect | exclude") },
    .{ "mask-reference", compile("none | <image>") },
    // `-webkit-mask`'s (1.44): Blink's older words of the boxes and the
    // clip to the text, neither `no-clip` nor SVG's boxes.
    .{ "webkit-box", compile("border-box | padding-box | content-box | border | padding | content") },
    .{ "webkit-mask-layer", compile("<mask-reference> || <position> [ / <bg-size> ]? || <repeat-style> || <webkit-box> || [ <webkit-box> | text ] || <compositing-operator> || <masking-mode>") },
    .{ "webkit-composite", compile("clear | copy | source-over | source-in | source-out | source-atop | destination-over | destination-in | destination-out | destination-atop | xor | plus-lighter") },
    // `-webkit-box-reflect`'s mask (1.44): `-webkit-mask-box-image`'s
    // value.
    .{ "webkit-reflect-mask", compile("<'-webkit-mask-box-image-source'> || <'-webkit-mask-box-image-slice'> [ / <'-webkit-mask-box-image-width'> | / <'-webkit-mask-box-image-width'>? / <'-webkit-mask-box-image-outset'> ]? || <'-webkit-mask-box-image-repeat'>") },
    .{ "mask-layer", compile("<mask-reference> || <position> [ / <bg-size> ]? || <repeat-style> || <coord-box> || [ <coord-box> | no-clip ] || <compositing-operator> || <masking-mode>") },
    .{ "offset-path", compile("<ray()> | <url> | <offset-shape>") },
    // A basic shape without path()'s fill rule (CSS Motion 1 §2.1).
    .{ "offset-shape", compile("<inset()> | <rect()> | <xywh()> | <circle()> | <ellipse()> | <polygon()> | path( <string> ) | <shape()>") },
    .{ "ray()", compile("ray( <angle> && <ray-size>? && contain? && [ at <position> ]? )") },
    .{ "ray-size", compile("closest-side | closest-corner | farthest-side | farthest-corner | sides") },
    // Easing functions (CSS Easing 2) and the items of row 15's lists.
    .{ "easing-function", compile("linear | ease | ease-in | ease-out | ease-in-out | step-start | step-end | <cubic-bezier()> | <steps()> | <linear()>") },
    .{ "cubic-bezier()", compile("cubic-bezier( <number [0,1]> , <number> , <number [0,1]> , <number> )") },
    .{ "steps()", compile("steps( <integer [1,∞]> [ , <step-position> ]? )") },
    .{ "step-position", compile("jump-start | jump-end | jump-none | jump-both | start | end") },
    .{ "linear()", compile("linear( [ <number> && <percentage>{1,2}? ]#{2,} )") },
    .{ "keyframes-name", compile("<custom-ident !none> | <string>") },
    .{ "single-animation-direction", compile("normal | reverse | alternate | alternate-reverse") },
    .{ "single-animation-play-state", compile("running | paused") },
    .{ "single-animation-fill-mode", compile("none | forwards | backwards | both") },
    .{ "single-animation-timeline", compile("auto | none | <dashed-ident> | <scroll()> | <view()>") },
    .{ "scroll()", compile("scroll( [ <scroller> || <axis> ]? )") },
    .{ "scroller", compile("root | nearest | self") },
    .{ "axis", compile("block | inline | x | y") },
    .{ "view()", compile("view( [ <axis> || <single-view-inset> ]? )") },
    .{ "single-view-inset", compile("[ auto | <length-percentage> ]{1,2}") },
    .{ "timeline-range-name", compile("cover | contain | entry | exit | entry-crossing | exit-crossing") },
    .{ "single-animation-range", compile("normal | <length-percentage> | <timeline-range-name> <length-percentage>?") },
    // `animation-name` last: a word another part takes is not a name.
    .{ "single-animation", compile("[ auto | <time [0s,∞]> ] || <easing-function> || <time> || [ infinite | <number [0,∞]> ] || <single-animation-direction> || <single-animation-fill-mode> || <single-animation-play-state> || [ none | <keyframes-name> ]") },
    .{ "single-transition-property", compile("all | <custom-ident !none>") },
    .{ "transition-behavior-value", compile("normal | allow-discrete") },
    // The property last, as the name above.
    .{ "single-transition", compile("<time [0s,∞]> || <easing-function> || <time> || <transition-behavior-value> || [ none | <single-transition-property> ]") },
    // CSS Anchor Positioning 1's (1.42).
    .{ "area-keyword", compile("center | span-all | left | right | span-left | span-right | x-start | x-end | span-x-start | span-x-end | self-x-start | self-x-end | span-self-x-start | span-self-x-end | top | bottom | span-top | span-bottom | y-start | y-end | span-y-start | span-y-end | self-y-start | self-y-end | span-self-y-start | span-self-y-end | block-start | block-end | span-block-start | span-block-end | inline-start | inline-end | span-inline-start | span-inline-end | self-block-start | self-block-end | span-self-block-start | span-self-block-end | self-inline-start | self-inline-end | span-self-inline-start | span-self-inline-end | start | end | span-start | span-end | self-start | self-end | span-self-start | span-self-end") },
    .{ "try-tactic", compile("flip-block || flip-inline || flip-start || flip-x || flip-y") },
    .{ "try-size", compile("most-width | most-height | most-block-size | most-inline-size") },
    // CSS Gap Decorations 1's (1.42): a list's item, a value or a
    // `repeat()` of a count or `auto`; a rule of the shorthands; an end's
    // inset.
    .{ "gap-width-or-repeat", compile("<line-width> | repeat( [ <integer [1,∞]> | auto ] , <line-width># )") },
    .{ "gap-style-or-repeat", compile("<line-style> | repeat( [ <integer [1,∞]> | auto ] , <line-style># )") },
    .{ "gap-color-or-repeat", compile("<color> | repeat( [ <integer [1,∞]> | auto ] , <color># )") },
    .{ "gap-rule", compile("<line-width> || <line-style> || <color>") },
    .{ "gap-rule-or-repeat", compile("<gap-rule> | repeat( [ <integer [1,∞]> | auto ] , <gap-rule># )") },
    .{ "gap-inset", compile("<length-percentage> | overlap-join") },
    // CSS Borders 4's (1.43): a corner's shape.
    // CSS Borders 4's (1.43): the box a border shape is on, Chrome
    // 159's `half-border-box` among them.
    .{ "border-shape-box", compile("<geometry-box> | half-border-box") },
    .{ "corner-shape-value", compile("round | scoop | bevel | notch | square | squircle | superellipse( <number> | infinity | -infinity )") },
};

const named_map = std.StaticStringMap(u16).initComptime(blk: {
    var kvs: [named_table.len]struct { []const u8, u16 } = undefined;
    for (named_table, 0..) |entry, i| kvs[i] = .{ entry[0], i };
    break :blk kvs;
});

const property_map = std.StaticStringMapWithEql(Id, std.static_string_map.eqlAsciiIgnoreCase).initComptime(blk: {
    @setEvalBranchQuota(100_000);
    var kvs: [table.len]struct { []const u8, Id } = undefined;
    for (table, 0..) |p, i| kvs[i] = .{ p.name, i };
    break :blk kvs;
});

/// A property by its name, in any case; null for one css.library does
/// not know.
pub fn lookup(name: []const u8) ?Id {
    return property_map.get(name);
}

/// A property's index, known at compile time.
pub fn id(comptime name: []const u8) Id {
    return comptime find: {
        // The names of a length alike are compared one after another.
        @setEvalBranchQuota(10_000);
        break :find property_map.get(name) orelse @compileError("no property " ++ name);
    };
}

pub fn get(property: Id) *const Property {
    return &table[property];
}

fn propertyGrammar(name: []const u8) ?*const Node {
    const p = lookup(name) orelse return null;
    return &table[p].grammar;
}

fn namedGrammar(name: []const u8) ?*const Node {
    const i = named_map.get(name) orelse return null;
    return &named_table[i][1];
}

pub const grammars = grammar.Lookup{ .property = propertyGrammar, .named = namedGrammar };

/// The longhands `all` sets: every longhand but direction and
/// unicode-bidi, logical ones not counted (they share their physical
/// ones' values).
pub const all_longhands = blk: {
    @setEvalBranchQuota(20_000);
    var list: []const Id = &.{};
    for (table, 0..) |p, i| {
        if (p.isShorthand() or p.alias_of != null or p.logical != null) continue;
        if (std.mem.eql(u8, p.name, "direction") or std.mem.eql(u8, p.name, "unicode-bidi")) continue;
        list = list ++ &[_]Id{i};
    }
    break :blk list;
};

// --- declarations ---------------------------------------------------------------

/// The CSS-wide keywords.
pub const Wide = enum(u8) { initial, inherit, unset, revert, revert_layer, revert_rule };

/// A longhand's specified value.
pub const Specified = union(enum) {
    /// The matches `start` to `start + count` in the store.
    matches: struct { start: u32, count: u32 },
    wide: Wide,
    /// A shorthand's longhand it gave no value: its initial value.
    initial,
    /// A value with var() or env() in it: these component values, to be
    /// read once they are substituted - as the property `from` (the
    /// shorthand it was written in, or the longhand itself), and as a
    /// presentational hint when `unitless` (`Options`).
    pending: struct { start: u32, end: u32, from: Id, unitless: bool = false },
};

pub const Declaration = struct {
    property: Id,
    important: bool = false,
    value: Specified,
};

/// Whether a range of component values has a var() or env() in it, at
/// any depth.
pub fn hasSubstitution(values: *const syntax.Values, range: syntax.Range) bool {
    const items = values.items();
    var i = range.start;
    while (i < range.end) : (i += 1) {
        const v = items[i];
        if (v.kind != .function) continue;
        const name = values.string(v.value);
        if (std.ascii.eqlIgnoreCase(name, "var") or std.ascii.eqlIgnoreCase(name, "env")) return true;
    }
    return false;
}

/// Whether each var() and env() in a range is written as it may be: a
/// name, then a comma and a fallback or not. An argument may be a `{}`
/// block alone (CSS Values 5's commas in an argument), but a block
/// beside other values is not one; nor is a name of nothing.
pub fn substitutionsValid(values: *const syntax.Values, range: syntax.Range) bool {
    const items = values.items();
    var i = range.start;
    while (i < range.end) : (i += 1) {
        const v = items[i];
        if (v.kind != .function) continue;
        const name = values.string(v.value);
        if (!std.ascii.eqlIgnoreCase(name, "var") and !std.ascii.eqlIgnoreCase(name, "env")) continue;
        const inner = syntax.inside(values, i);
        // The name: up to the first comma on the function's level.
        var cursor = syntax.Cursor.of(values, inner);
        while (!cursor.done() and cursor.kind() != .comma) cursor.skip();
        if (!argumentValid(values, .{ .start = inner.start, .end = cursor.at }, false)) return false;
        if (cursor.done()) continue;
        cursor.skip();
        if (!argumentValid(values, .{ .start = cursor.at, .end = inner.end }, true)) return false;
    }
    return true;
}

/// An argument of var() or env(): a `{}` block alone with something in
/// it, or values with no block among them; empty only when `may_be_empty`.
fn argumentValid(values: *const syntax.Values, range: syntax.Range, may_be_empty: bool) bool {
    var cursor = syntax.Cursor.of(values, range);
    cursor.skipWhitespace();
    if (cursor.done()) return may_be_empty;
    if (cursor.kind() == .open_curly) {
        const block = cursor.at;
        cursor.skip();
        cursor.skipWhitespace();
        if (!cursor.done()) return false;
        var contents = syntax.Cursor.of(values, syntax.inside(values, block));
        contents.skipWhitespace();
        return !contents.done();
    }
    while (!cursor.done()) : (cursor.skip()) {
        if (cursor.kind() == .open_curly) return false;
    }
    return true;
}

/// The CSS-wide keyword a range is alone, if it is one.
pub fn wideKeyword(values: *const syntax.Values, range: syntax.Range) ?Wide {
    var cursor = syntax.Cursor.of(values, range);
    cursor.skipWhitespace();
    if (cursor.kind() != .ident) return null;
    const name = values.string(cursor.value().value);
    cursor.skip();
    cursor.skipWhitespace();
    if (!cursor.done()) return null;
    for (grammar.wide_keywords, 0..) |word, i| {
        if (std.ascii.eqlIgnoreCase(name, word)) return @enumFromInt(i);
    }
    return null;
}

/// How a value is read.
pub const Options = struct {
    /// A number without a unit is a length in pixels where the property
    /// takes a length, as SVG 2 reads a presentation attribute
    /// (`font-size="48"`): for presentational hints.
    unitless: bool = false,
    /// A user agent's sheet's (since 1.32): a value with one of Blink's
    /// `-internal-` keywords - a header cell's `text-align:
    /// -internal-center` - is read only there, as Blink reads it only in
    /// its own sheets; in any other, and in `@supports`, it is none.
    user_agent: bool = false,
};

/// Whether a value holds one of Blink's `-internal-` keywords, which only
/// a user agent's sheet may use (`Options.user_agent`).
fn hasInternalKeyword(values: *const syntax.Values, range: syntax.Range) bool {
    const items = values.items();
    var i = range.start;
    while (i < range.end) : (i += 1) {
        if (items[i].kind != .ident) continue;
        const name = values.string(items[i].value);
        if (name.len > 10 and std.ascii.eqlIgnoreCase(name[0..10], "-internal-")) return true;
    }
    return false;
}

/// A declaration of the property `property` with the value `range` read
/// into longhand declarations, added to `out`; false (and nothing added)
/// when the value is not one the property takes.
pub fn parse(memory: Memory, values: *const syntax.Values, store: *grammar.Store, property: Id, range: syntax.Range, important: bool, out: *List(Declaration)) Error!bool {
    return parseWith(memory, values, store, property, range, important, out, .{});
}

/// `parse`, read as `options` say.
pub fn parseWith(memory: Memory, values: *const syntax.Values, store: *grammar.Store, property: Id, range: syntax.Range, important: bool, out: *List(Declaration), options: Options) Error!bool {
    var p = get(property);
    var target = property;
    if (p.alias_of) |of| {
        target = lookup(of).?;
        p = get(target);
    }
    const out_mark = out.len;
    errdefer out.len = out_mark;
    if (wideKeyword(values, range)) |wide| {
        try eachLonghand(memory, target, out, .{ .wide = wide }, important);
        return true;
    }
    // An `attr()` is put in at computed-value time like `var()` (CSS
    // Values 5, 1.47), but in `content`, which reads it as it is written.
    if (hasSubstitution(values, range) or (!std.mem.eql(u8, p.name, "content") and custom.hasAttr(values, range))) {
        if (p.alias_of == null and std.mem.eql(u8, p.name, "all")) return false;
        if (!substitutionsValid(values, range)) return false;
        try eachLonghand(memory, target, out, .{ .pending = .{ .start = range.start, .end = range.end, .from = target, .unitless = options.unitless } }, important);
        return true;
    }
    if (std.mem.eql(u8, p.name, "all")) return false;
    if (!options.user_agent and hasInternalKeyword(values, range)) return false;
    // `-webkit-perspective`'s number is pixels, as Blink reads it (1.44).
    const unitless = options.unitless or std.mem.eql(u8, p.name, "-webkit-perspective");
    var matcher = grammar.Matcher{ .values = values, .store = store, .memory = memory, .lookup = grammars, .unitless = unitless, .anchors = anchorsOf(target) };
    const start: u32 = @intCast(store.matches.len);
    if (!try matcher.matchAll(&p.grammar, range)) return false;
    const count: u32 = @intCast(store.matches.len - start);
    if (!p.isShorthand()) {
        // What the grammar cannot say: a grid's areas are rectangles, a
        // subgrid's names repeated to fill it at most once.
        const valid = if (std.mem.eql(u8, p.name, "grid-template-areas"))
            grid.areasValid(values, store.matches.items()[start..][0..count])
        else if (std.mem.startsWith(u8, p.name, "grid-template-"))
            grid.subgridValid(store.matches.items()[start..][0..count])
        else if (std.mem.eql(u8, p.name, "font-language-override"))
            languageTagValid(values, store.matches.items()[start..][0..count])
        else if (std.mem.endsWith(u8, p.name, "-timing-function"))
            easingsValid(values, &store.tree, store.matches.items()[start..][0..count])
        else if (std.mem.eql(u8, p.name, "animation-name"))
            namesValid(values, store.matches.items()[start..][0..count])
        else if (std.mem.eql(u8, p.name, "list-style-type") or std.mem.eql(u8, p.name, "content"))
            symbolsValid(values, store.matches.items()[start..][0..count])
        else if (std.mem.eql(u8, p.name, "position-area") or std.mem.eql(u8, p.name, "position-try-fallbacks"))
            anchors.areasValid(store.matches.items()[start..][0..count])
        else if (isGapList(p.name))
            gapListValid(store.matches.items()[start..][0..count])
        else
            true;
        if (!valid or !pathsValid(values, store.matches.items()[start..][0..count])) {
            store.matches.len = start;
            return false;
        }
        if (std.mem.eql(u8, p.name, "ruby-overhang")) legacyAlias(&p.grammar, store.matches.items()[start..][0..count], "none", "spaces");
        if (std.mem.eql(u8, p.name, "text-justify")) legacyAlias(&p.grammar, store.matches.items()[start..][0..count], "distribute", "inter-character");
        if (std.mem.eql(u8, p.name, "position-visibility")) legacyAlias(&p.grammar, store.matches.items()[start..][0..count], "anchors-visible", "anchor-visible");
        try add(memory, out, .{ .property = target, .important = important, .value = .{ .matches = .{ .start = start, .count = count } } });
        return true;
    }
    if ((std.mem.eql(u8, p.name, "animation") or std.mem.eql(u8, p.name, "transition")) and
        !(easingsValid(values, &store.tree, store.matches.items()[start..][0..count]) and namesValid(values, store.matches.items()[start..][0..count])))
    {
        store.matches.len = start;
        return false;
    }
    // `rule-width` and the others: one `repeat(auto, ...)` at most (1.42).
    if (isGapList(p.name) and !gapListValid(store.matches.items()[start..][0..count])) {
        store.matches.len = start;
        return false;
    }
    if (std.mem.eql(u8, p.name, "list-style") and !symbolsValid(values, store.matches.items()[start..][0..count])) {
        store.matches.len = start;
        return false;
    }
    if (!try expandShorthand(memory, values, store, target, start, count, important, out)) {
        out.len = out_mark;
        return false;
    }
    return true;
}

/// The anchor functions a property takes in its lengths, as Chrome 159
/// reads them (1.42): `anchor()` in the insets, `anchor-size()` there,
/// in the sizes and in the margins - their shorthands and logical ones
/// too -, neither in the paddings nor anywhere else.
pub fn anchorsOf(property: Id) calc.Anchors {
    return anchor_table[property];
}

const anchor_table: [table.len]calc.Anchors = build: {
    @setEvalBranchQuota(200_000);
    var list: [table.len]calc.Anchors = @splat(.{});
    for (table, 0..) |p, i| {
        const n = p.name;
        const inset = std.mem.eql(u8, n, "top") or std.mem.eql(u8, n, "right") or std.mem.eql(u8, n, "bottom") or
            std.mem.eql(u8, n, "left") or std.mem.eql(u8, n, "inset") or std.mem.startsWith(u8, n, "inset-");
        const margin = std.mem.eql(u8, n, "margin") or (std.mem.startsWith(u8, n, "margin-") and !std.mem.eql(u8, n, "margin-trim"));
        var size = false;
        for ([_][]const u8{ "width", "height", "min-width", "min-height", "max-width", "max-height", "inline-size", "block-size", "min-inline-size", "min-block-size", "max-inline-size", "max-block-size" }) |s| {
            if (std.mem.eql(u8, n, s)) size = true;
        }
        list[i] = .{ .anchor = inset, .size = inset or margin or size };
    }
    break :build list;
};

/// A keyword of a property's grammar read as the one it stands for, as
/// Chrome 159 reads it: serialized and computed so. `ruby-overhang`'s
/// old `none` (CSS Ruby 1's earlier draft) is `spaces` (1.36);
/// `text-justify`'s `distribute` is `inter-character` (1.39).
fn legacyAlias(grammar_of: *const Node, matches: []grammar.Match, comptime old: []const u8, comptime new: []const u8) void {
    const stands_for = findKeyword(grammar_of, new) orelse return;
    for (matches) |*m| {
        if (m.role == .leaf and m.node.kind == .keyword and std.ascii.eqlIgnoreCase(m.node.text, old)) m.node = stands_for;
    }
}

fn add(memory: Memory, out: *List(Declaration), declaration: Declaration) Error!void {
    if (!out.append(memory, declaration)) return error.OutOfMemory;
}

/// The same value for every longhand of a property (itself, for a
/// longhand).
fn eachLonghand(memory: Memory, property: Id, out: *List(Declaration), value: Specified, important: bool) Error!void {
    const p = get(property);
    if (!p.isShorthand()) return add(memory, out, .{ .property = property, .important = important, .value = value });
    if (std.mem.eql(u8, p.name, "all")) {
        for (all_longhands) |longhand| try add(memory, out, .{ .property = longhand, .important = important, .value = value });
        return;
    }
    for (p.longhands) |name| try add(memory, out, .{ .property = lookup(name).?, .important = important, .value = value });
}

/// The matches of a list from `start`, `count` of them, at its top level:
/// each with how many follow inside it.
const Top = struct {
    items: []const grammar.Match,
    at: usize = 0,

    fn next(t: *Top) ?struct { index: usize, match: grammar.Match } {
        if (t.at >= t.items.len) return null;
        const index = t.at;
        const match = t.items[index];
        t.at += 1 + switch (match.role) {
            .function, .property, .group, .part => match.inner,
            else => 0,
        };
        return .{ .index = index, .match = match };
    }
};

/// A shorthand's value shared among its longhands.
fn expandShorthand(memory: Memory, values: *const syntax.Values, store: *grammar.Store, property: Id, start: u32, count: u32, important: bool, out: *List(Declaration)) Error!bool {
    const p = get(property);
    const matches = store.matches.items()[start..][0..count];
    // The value each longhand takes: what matched a reference to it, or
    // its initial value.
    var given: [24]?Specified = @splat(null);
    if (p.longhands.len > given.len) return false;
    const Slot = struct {
        fn of(shorthand: *const Property, name: []const u8) ?usize {
            for (shorthand.longhands, 0..) |longhand, i| if (std.mem.eql(u8, longhand, name)) return i;
            return null;
        }
    };
    switch (p.expand) {
        .sides, .pair => {
            var parts: [4]Specified = undefined;
            var n: usize = 0;
            var top = Top{ .items = matches };
            while (top.next()) |entry| {
                if (entry.match.role != .property) continue;
                parts[n] = .{ .matches = .{ .start = start + @as(u32, @intCast(entry.index)) + 1, .count = entry.match.inner } };
                n += 1;
            }
            if (p.expand == .pair) {
                given[0] = parts[0];
                given[1] = if (n > 1) parts[1] else parts[0];
                // `place-content: baseline` is `baseline start`: a
                // baseline is no `justify-content`.
                if (n == 1 and std.mem.eql(u8, p.name, "place-content")) {
                    if (baselineIn(matches)) |from| given[1] = try impliedValue(memory, store, from, &grammar.implied.start);
                }
            } else {
                given[0] = parts[0];
                given[1] = if (n > 1) parts[1] else parts[0];
                given[2] = if (n > 2) parts[2] else parts[0];
                given[3] = if (n > 3) parts[3] else given[1];
            }
        },
        .parts => {
            // Every reference, at any depth, to the longhands it is for.
            for (matches, 0..) |match, i| {
                if (match.role != .property) continue;
                const value = Specified{ .matches = .{ .start = start + @as(u32, @intCast(i)) + 1, .count = match.inner } };
                var sent = false;
                for (p.map) |route| {
                    if (!std.mem.eql(u8, route.from, match.node.text)) continue;
                    for (route.to) |name| given[Slot.of(p, name).?] = value;
                    sent = true;
                }
                if (!sent) given[Slot.of(p, match.node.text) orelse continue] = value;
            }
            // `text-box` (1.41): an edge given without a trim is
            // `trim-both` with it - not the trim's initial value -, as
            // CSS Inline 3 and Chrome 159 have it.
            if (std.mem.eql(u8, p.name, "text-box") and given[1] != null and given[0] == null) {
                given[0] = try keywordValue(memory, store, matches[0], "text-box-trim", "trim-both");
            }
            // `-webkit-border-image`'s slice is filled (Blink's legacy
            // parsing, 1.44).
            if (std.mem.eql(u8, p.name, "-webkit-border-image") or std.mem.eql(u8, p.name, "-webkit-mask-box-image")) if (given[1]) |slice| {
                given[1] = try withFill(memory, store, slice);
            };
        },
        .special => return expandSpecial(memory, values, store, property, start, count, important, out),
    }
    for (p.longhands, 0..) |name, i| {
        try add(memory, out, .{ .property = lookup(name).?, .important = important, .value = given[i] orelse .initial });
    }
    return true;
}

/// The shorthands whose values are not shared by reference alone.
fn expandSpecial(memory: Memory, values: *const syntax.Values, store: *grammar.Store, property: Id, start: u32, count: u32, important: bool, out: *List(Declaration)) Error!bool {
    const p = get(property);
    if (std.mem.startsWith(u8, p.name, "-webkit-") and webkitWords(p.name, store.matches.items()[start..][0..count]) == false) return false;
    // A copy: the matches made below move the store's list.
    const matches = memory.alloc(grammar.Match, count) orelse return error.OutOfMemory;
    defer memory.free(grammar.Match, matches);
    @memcpy(matches, store.matches.items()[start..][0..count]);
    var given: [24]?Specified = @splat(null);
    const name = p.name;
    const Slot = struct {
        fn of(shorthand: *const Property, longhand: []const u8) usize {
            for (shorthand.longhands, 0..) |l, i| if (std.mem.eql(u8, l, longhand)) return i;
            unreachable;
        }
    };
    if (std.mem.eql(u8, name, "border-radius") or std.mem.eql(u8, name, "-webkit-border-radius")) {
        // Horizontal radii, then after a slash the vertical ones; each
        // corner's pair kept as two matches of the store.
        var horizontal: [4]u32 = undefined;
        var vertical: [4]u32 = undefined;
        var h: usize = 0;
        var v: usize = 0;
        var after_slash = false;
        for (matches, 0..) |match, i| {
            const at: u32 = start + @as(u32, @intCast(i));
            if (match.role == .separator) {
                after_slash = true;
                continue;
            }
            if (match.role != .leaf) continue;
            if (after_slash) {
                vertical[v] = at;
                v += 1;
            } else {
                horizontal[h] = at;
                h += 1;
            }
        }
        // `-webkit-border-radius: 1px 2px`: 1px / 2px (Blink's legacy
        // parsing of it).
        if (h == 2 and v == 0 and name[0] == '-') {
            vertical[0] = horizontal[1];
            h = 1;
            v = 1;
        }
        const corners = [4][4]usize{ .{ 0, 0, 0, 0 }, .{ 0, 1, 0, 1 }, .{ 0, 1, 2, 1 }, .{ 0, 1, 2, 3 } };
        for (0..4) |corner| {
            const hi = horizontal[corners[h - 1][corner]];
            const vi = if (v == 0) hi else vertical[corners[v - 1][corner]];
            // A corner's two radii: two matches made for it, the pair.
            const pair_start: u32 = @intCast(store.matches.len);
            if (!store.matches.append(memory, store.matches.items()[hi])) return error.OutOfMemory;
            if (!store.matches.append(memory, store.matches.items()[vi])) return error.OutOfMemory;
            given[corner] = .{ .matches = .{ .start = pair_start, .count = 2 } };
        }
    } else if (std.mem.eql(u8, name, "white-space")) {
        const first = matches[0];
        if (first.role == .leaf) {
            // One of the four words: a collapse and a wrap each.
            const word = first.node.text;
            const collapse: []const u8, const wrap: []const u8 = if (std.ascii.eqlIgnoreCase(word, "normal"))
                .{ "collapse", "wrap" }
            else if (std.ascii.eqlIgnoreCase(word, "pre"))
                .{ "preserve", "nowrap" }
            else if (std.ascii.eqlIgnoreCase(word, "pre-wrap"))
                .{ "preserve", "wrap" }
            else
                .{ "preserve-breaks", "wrap" };
            given[0] = try keywordValue(memory, store, first, "white-space-collapse", collapse);
            given[1] = try keywordValue(memory, store, first, "text-wrap-mode", wrap);
        } else {
            for (matches, 0..) |match, i| {
                if (match.role != .property) continue;
                given[Slot.of(p, match.node.text)] = .{ .matches = .{ .start = start + @as(u32, @intCast(i)) + 1, .count = match.inner } };
            }
        }
    } else if (std.mem.eql(u8, name, "list-style")) {
        // A `none` goes to the image or the type, whichever has no other
        // value; two of them to both.
        var nones: u32 = 0;
        for (matches, 0..) |match, i| {
            if (match.role != .property) continue;
            const value = Specified{ .matches = .{ .start = start + @as(u32, @intCast(i)) + 1, .count = match.inner } };
            const inner = matches[i + 1];
            if (inner.role == .leaf and inner.node.kind == .keyword and std.ascii.eqlIgnoreCase(inner.node.text, "none")) {
                nones += 1;
                continue;
            }
            given[Slot.of(p, match.node.text)] = value;
        }
        if (nones > 0) {
            const none_match = for (matches) |match| {
                if (match.role == .leaf and match.node.kind == .keyword and std.ascii.eqlIgnoreCase(match.node.text, "none")) break match;
            } else unreachable;
            const image = Slot.of(p, "list-style-image");
            const kind = Slot.of(p, "list-style-type");
            if (nones == 2) {
                if (given[image] != null or given[kind] != null) return false;
                given[image] = try keywordValue(memory, store, none_match, "list-style-image", "none");
                given[kind] = try keywordValue(memory, store, none_match, "list-style-type", "none");
            } else if (given[image] == null and given[kind] == null) {
                // One `none` and neither given: both are none.
                given[image] = try keywordValue(memory, store, none_match, "list-style-image", "none");
                given[kind] = try keywordValue(memory, store, none_match, "list-style-type", "none");
            } else if (given[image] == null) {
                given[image] = try keywordValue(memory, store, none_match, "list-style-image", "none");
            } else if (given[kind] == null) {
                given[kind] = try keywordValue(memory, store, none_match, "list-style-type", "none");
            } else return false;
        }
    } else if (std.mem.eql(u8, name, "kerning")) {
        const first = matches[0];
        const word: []const u8 = if (first.node.kind == .keyword) "auto" else if (!first.is_calc and values.items()[first.start].number == 0) "none" else "normal";
        given[0] = try keywordValue(memory, store, first, "font-kerning", word);
    } else if (std.mem.eql(u8, name, "font-synthesis")) {
        // Each word names a longhand that is `auto`; the rest are `none`.
        var on: [4]bool = @splat(false);
        for (matches) |match| {
            if (match.role != .leaf) continue;
            for ([_][]const u8{ "weight", "style", "small-caps", "position" }, 0..) |word, i| {
                if (std.ascii.eqlIgnoreCase(match.node.text, word)) on[i] = true;
            }
        }
        for (0..4) |i| given[i] = try keywordValue(memory, store, matches[0], p.longhands[i], if (on[i]) "auto" else "none");
    } else if (std.mem.eql(u8, name, "font")) {
        for (matches, 0..) |match, i| {
            const at: u32 = start + @as(u32, @intCast(i));
            if (match.role == .property) {
                given[Slot.of(p, match.node.text)] = .{ .matches = .{ .start = at + 1, .count = match.inner } };
            } else if (match.role == .leaf and match.node.kind == .keyword and i == 0 and matches.len == 1) {
                // A system font: the system's own; until there is a
                // call for it, the initial values.
                break;
            }
        }
        // <font-variant-css2> and <font-width-css3>, matched as keywords
        // in the group's parts 1 and 3.
        for (matches, 0..) |match, i| {
            if (match.role != .part) continue;
            const inner = matches[i + 1];
            if (inner.role != .leaf or inner.node.kind != .keyword) continue;
            if (match.payload == 1) given[Slot.of(p, "font-variant-caps")] = try keywordValue(memory, store, inner, "font-variant-caps", inner.node.text);
            if (match.payload == 3) given[Slot.of(p, "font-width")] = try keywordValue(memory, store, inner, "font-width", inner.node.text);
        }
    } else if (std.mem.eql(u8, name, "font-variant")) {
        // Each word to the longhand whose grammar has it; normal and
        // none to them all (none only resets the ligatures).
        const first = matches[0];
        if (first.role == .leaf and first.node.kind == .keyword) {
            const none = std.ascii.eqlIgnoreCase(first.node.text, "none");
            for (p.longhands, 0..) |longhand, i| {
                given[i] = try keywordValue(memory, store, first, longhand, if (none and i == 0) "none" else "normal");
            }
        } else {
            // The group's own parts only: the alternates are a group of
            // parts of their own inside one.
            const group = for (matches, 0..) |match, i| {
                if (match.role == .group) break i;
            } else return false;
            // In the grammar's order, which is each longhand's own: a
            // longhand made of several parts lists them as it would.
            var parts: [24]usize = undefined;
            var n: usize = 0;
            var at = group + 1;
            const end = group + 1 + matches[group].inner;
            while (at < end) : (at += 1 + matches[at].inner) {
                if (matches[at].role != .part or n == parts.len) continue;
                parts[n] = at;
                n += 1;
            }
            // Parts alike keep the order they were written in.
            memory.sort(usize, parts[0..n], matches, struct {
                fn less(list: []const grammar.Match, a: usize, b: usize) bool {
                    return list[a].payload < list[b].payload or (list[a].payload == list[b].payload and a < b);
                }
            }.less);
            for (parts[0..n]) |i| {
                const match = matches[i];
                const longhand = fontVariantPart(match.payload);
                const slot = Slot.of(p, longhand);
                if (given[slot] != null) {
                    // Another part of the same longhand: the list grows.
                    const previous = given[slot].?.matches;
                    const extra = Specified{ .matches = .{ .start = start + @as(u32, @intCast(i)) + 1, .count = match.inner } };
                    given[slot] = try joined(memory, store, previous, extra.matches);
                } else given[slot] = .{ .matches = .{ .start = start + @as(u32, @intCast(i)) + 1, .count = match.inner } };
            }
        }
    } else if (std.mem.eql(u8, name, "background-position")) {
        // Each position's sides to their lists.
        var xs: ListValue = .{};
        defer xs.deinit(memory);
        var ys: ListValue = .{};
        defer ys.deinit(memory);
        var comma = matches[0];
        var from: usize = 0;
        var i: usize = 0;
        while (true) {
            const end = i == matches.len;
            if (end or isComma(matches[i])) {
                const item = matches[from..i];
                const sides = splitPosition(item);
                try xs.item(memory, comma, matches[from], sides.x[0..sides.x_len]);
                try ys.item(memory, comma, matches[from], sides.y[0..sides.y_len]);
                if (end) break;
                comma = matches[i];
                from = i + 1;
                i += 1;
                continue;
            }
            i += 1 + innerOf(matches[i]);
        }
        given[0] = try xs.value(memory, store);
        given[1] = try ys.value(memory, store);
    } else if (std.mem.eql(u8, name, "column-rule") or std.mem.eql(u8, name, "row-rule") or std.mem.eql(u8, name, "rule")) {
        if (!try expandGapRules(memory, store, p, matches, &given)) return false;
    } else if (std.mem.indexOf(u8, name, "rule-inset") != null) {
        expandGapInsets(p, start, matches, &given);
    } else if (std.mem.eql(u8, name, "background")) {
        if (!try expandBackground(memory, store, p, start, matches, &given)) return false;
    } else if (std.mem.eql(u8, name, "mask") or std.mem.eql(u8, name, "-webkit-mask")) {
        if (!try expandMask(memory, store, p, matches, &given)) return false;
    } else if (std.mem.eql(u8, name, "-webkit-background-size")) {
        given[0] = try bothAxes(memory, store, matches);
    } else if (webkitWhole(name)) {
        given[0] = .{ .matches = .{ .start = start, .count = count } };
    } else if (std.mem.eql(u8, name, "animation") or std.mem.eql(u8, name, "transition") or std.mem.eql(u8, name, "animation-range") or
        std.mem.eql(u8, name, "scroll-timeline") or std.mem.eql(u8, name, "view-timeline"))
    {
        if (!try expandItems(memory, values, store, p, matches, &given)) return false;
    } else if (std.mem.eql(u8, name, "flex")) {
        // CSS Flexbox 1 §7.1.1: `none` is 0 0 auto; a grow factor left
        // out is 1, a basis 0%, a shrink factor its initial 1.
        const first = matches[0];
        if (matches.len == 1 and first.role == .leaf and first.node.kind == .keyword) {
            given[0] = try impliedValue(memory, store, first, &grammar.implied.zero);
            given[1] = try impliedValue(memory, store, first, &grammar.implied.zero);
            given[2] = try impliedValue(memory, store, first, &grammar.implied.auto);
        } else {
            for (matches, 0..) |match, i| {
                if (match.role != .property) continue;
                // `<'width'>` inside `<'flex-basis'>` is not one of them.
                const slot = for (p.longhands, 0..) |l, k| {
                    if (std.mem.eql(u8, l, match.node.text)) break k;
                } else continue;
                given[slot] = .{ .matches = .{ .start = start + @as(u32, @intCast(i)) + 1, .count = match.inner } };
            }
            // A unitless 0 is a basis only after both factors (§7.2).
            if (given[2]) |basis| {
                const leaf = for (store.matches.items()[basis.matches.start..][0..basis.matches.count]) |m| {
                    if (m.role == .leaf) break m;
                } else unreachable;
                const unitless = leaf.node.kind == .basic and !leaf.is_calc and values.items()[leaf.start].kind == .number;
                if (unitless) {
                    const g = given[0] orelse return false;
                    const k = given[1] orelse return false;
                    if (g.matches.start > basis.matches.start or k.matches.start > basis.matches.start) return false;
                }
            }
            if (given[0] == null) given[0] = try impliedValue(memory, store, first, &grammar.implied.one);
            if (given[2] == null) given[2] = try impliedValue(memory, store, first, &grammar.implied.zero_percent);
        }
    } else if (std.mem.eql(u8, name, "grid-row") or std.mem.eql(u8, name, "grid-column") or std.mem.eql(u8, name, "grid-area")) {
        expandGridLines(start, matches, &given);
    } else if (std.mem.eql(u8, name, "grid-template")) {
        if (!try expandGridTemplate(memory, values, store, start, matches, given[0..3])) return false;
    } else if (std.mem.eql(u8, name, "grid")) {
        if (!try expandGrid(memory, values, store, p, start, matches, &given)) return false;
    } else if (std.mem.eql(u8, name, "line-clamp")) {
        // CSS Overflow 4 §4.1: `none` sets the three initial; otherwise
        // the lines collapse past the count (`-webkit-legacy` as a legacy
        // flex box does it), an ellipsis where none is named.
        const first = matches[0];
        if (!(matches.len == 1 and first.role == .leaf and first.node.kind == .keyword and std.ascii.eqlIgnoreCase(first.node.text, "none"))) {
            var legacy = false;
            // `max-lines`' count and `auto`, wherever they are: two
            // matches made for it, one after the other.
            var lines: [2]?grammar.Match = .{ null, null };
            var depth_end: usize = 0;
            for (matches, 0..) |match, i| {
                if (i < depth_end) continue;
                if (match.role == .property) {
                    const slot = for (p.longhands, 0..) |l, k| {
                        if (std.mem.eql(u8, l, match.node.text)) break k;
                    } else continue;
                    given[slot] = .{ .matches = .{ .start = start + @as(u32, @intCast(i)) + 1, .count = match.inner } };
                    depth_end = i + 1 + match.inner;
                } else if (match.role == .leaf and match.node.kind == .keyword) {
                    if (std.ascii.eqlIgnoreCase(match.node.text, "-webkit-legacy")) legacy = true;
                    if (std.ascii.eqlIgnoreCase(match.node.text, "auto")) lines[1] = match;
                } else if (match.role == .leaf) lines[0] = match;
            }
            if (lines[0] != null or lines[1] != null) {
                const at: u32 = @intCast(store.matches.len);
                var n: u32 = 0;
                for (lines) |one| if (one) |m| {
                    if (!store.matches.append(memory, m)) return error.OutOfMemory;
                    n += 1;
                };
                given[0] = .{ .matches = .{ .start = at, .count = n } };
            }
            if (given[0] == null) given[0] = try keywordValue(memory, store, first, "max-lines", "auto");
            if (given[1] == null) given[1] = try keywordValue(memory, store, first, "block-ellipsis", "ellipsis");
            given[2] = try keywordValue(memory, store, first, "continue", if (legacy) "-webkit-legacy" else "collapse");
        }
    }
    if (std.mem.startsWith(u8, name, "page-break-")) {
        // CSS Fragmentation 3's legacy shorthands: the word as it is,
        // but `always`, which is `page`.
        const first = matches[0];
        const word = if (std.ascii.eqlIgnoreCase(first.node.text, "always")) "page" else first.node.text;
        var lower: [8]u8 = undefined;
        given[0] = try keywordValue(memory, store, first, p.longhands[0], std.ascii.lowerString(&lower, word[0..@min(word.len, lower.len)]));
    }
    if (std.mem.eql(u8, name, "-webkit-text-combine") or std.mem.eql(u8, name, "-webkit-ruby-position") or
        std.mem.eql(u8, name, "-webkit-text-orientation"))
    {
        // Blink's and WebKit's words (1.21): the longhand's word each
        // stands for.
        const first = matches[0];
        given[0] = try keywordValue(memory, store, first, p.longhands[0], webkitWord(first.node.text));
    }
    if (std.mem.eql(u8, name, "grid-row") or std.mem.eql(u8, name, "grid-column") or std.mem.eql(u8, name, "grid-area")) fillGridLines(store, name, &given);
    for (p.longhands, 0..) |longhand, i| {
        try add(memory, out, .{ .property = lookup(longhand).?, .important = important, .value = given[i] orelse .initial });
    }
    return true;
}

/// The -webkit- names `expandWebkit` gives their one longhand the value
/// of as matched (1.44), their words made the longhand's by
/// `webkitWords`.
fn webkitWhole(name: []const u8) bool {
    for ([_][]const u8{
        "-webkit-background-clip", "-webkit-background-origin",  "-webkit-mask-clip",           "-webkit-mask-origin",
        "-webkit-mask-composite",  "-webkit-column-break-after", "-webkit-column-break-before", "-webkit-column-break-inside",
        "-webkit-line-break",      "-webkit-perspective",        "-webkit-transform",
    }) |known| if (std.mem.eql(u8, name, known)) return true;
    return false;
}

/// A -webkit- name's older words made the standard longhand's, in the
/// store (1.44): the boxes' `border`, `padding` and `content`, the
/// mask's clip to the text (as the border box: no field has it), the
/// legacy compositing operators (as the one of the four that composites
/// the alphas alike, else `add`), a column break's `always`, the line
/// break's `after-white-space` (`auto`), a number in `perspective()`
/// (pixels). Null for a name with none; false where the value is not
/// read after all (a calculation of a number in `perspective()`).
fn webkitWords(name: []const u8, matches: []grammar.Match) ?bool {
    const eql = std.mem.eql;
    if (eql(u8, name, "-webkit-background-origin")) {
        const of = &get(lookup("background-origin").?).grammar;
        legacyAlias(of, matches, "border", "border-box");
        legacyAlias(of, matches, "padding", "padding-box");
        legacyAlias(of, matches, "content", "content-box");
        return true;
    }
    if (eql(u8, name, "-webkit-mask-clip") or eql(u8, name, "-webkit-mask-origin") or eql(u8, name, "-webkit-mask")) {
        const of = &get(lookup("mask-origin").?).grammar;
        legacyAlias(of, matches, "border", "border-box");
        legacyAlias(of, matches, "padding", "padding-box");
        legacyAlias(of, matches, "content", "content-box");
        legacyAlias(of, matches, "text", "border-box");
        return true;
    }
    if (eql(u8, name, "-webkit-mask-composite")) {
        const of = &get(lookup("mask-composite").?).grammar;
        const words = [_][2][]const u8{
            .{ "source-over", "add" },          .{ "destination-over", "add" }, .{ "source-in", "intersect" },
            .{ "destination-in", "intersect" }, .{ "source-out", "subtract" },  .{ "xor", "exclude" },
        };
        for (matches) |*m| {
            if (m.role != .leaf or m.node.kind != .keyword) continue;
            var word: []const u8 = "add";
            for (words) |pair| if (std.ascii.eqlIgnoreCase(m.node.text, pair[0])) {
                word = pair[1];
            };
            m.node = findKeyword(of, word) orelse unreachable;
        }
        return true;
    }
    if (std.mem.startsWith(u8, name, "-webkit-column-break-")) {
        legacyAlias(&get(lookup("break-after").?).grammar, matches, "always", "column");
        return true;
    }
    if (eql(u8, name, "-webkit-line-break")) {
        legacyAlias(&get(lookup("line-break").?).grammar, matches, "after-white-space", "auto");
        return true;
    }
    if (eql(u8, name, "-webkit-transform")) {
        for (matches) |*m| {
            if (m.role != .leaf or m.node.kind != .basic or m.node.basic != .number or m.node.high != std.math.inf(f64) or m.node.low != 0) continue;
            if (m.is_calc) return false;
            m.node = &unitless_length;
        }
        return true;
    }
    return null;
}

/// `perspective()`'s number in `-webkit-transform`, a length in pixels.
const unitless_length = Node{ .kind = .basic, .basic = .length, .low = 0 };

/// `-webkit-background-size`'s items, one length for both axes (1.44) -
/// in the last item alone, as Chrome 159 reads them.
fn bothAxes(memory: Memory, store: *grammar.Store, matches: []const grammar.Match) Error!Specified {
    const at: u32 = @intCast(store.matches.len);
    var from: usize = 0;
    var i: usize = 0;
    while (i <= matches.len) : (i += 1) {
        if (i < matches.len and !isComma(matches[i])) continue;
        const item = matches[from..i];
        for (item) |m| if (!store.matches.append(memory, m)) return error.OutOfMemory;
        if (i == matches.len and item.len == 1 and item[0].role == .leaf and item[0].node.kind != .keyword) {
            if (!store.matches.append(memory, item[0])) return error.OutOfMemory;
        }
        if (i < matches.len and !store.matches.append(memory, matches[i])) return error.OutOfMemory;
        from = i + 1;
    }
    return .{ .matches = .{ .start = at, .count = @intCast(store.matches.len - at) } };
}

/// A slice with `fill` after it, where it has none.
fn withFill(memory: Memory, store: *grammar.Store, slice: Specified) Error!Specified {
    const list = store.matches.items()[slice.matches.start..][0..slice.matches.count];
    for (list) |m| if (m.role == .leaf and m.node.kind == .keyword) return slice;
    const last = list[list.len - 1];
    const fill = findKeyword(&get(lookup("border-image-slice").?).grammar, "fill") orelse unreachable;
    const at: u32 = @intCast(store.matches.len);
    var k: usize = 0;
    while (k < slice.matches.count) : (k += 1) {
        const m = store.matches.items()[slice.matches.start + k];
        if (!store.matches.append(memory, m)) return error.OutOfMemory;
    }
    if (!store.matches.append(memory, .{ .node = fill, .role = .leaf, .start = last.start, .end = last.end })) return error.OutOfMemory;
    return .{ .matches = .{ .start = at, .count = slice.matches.count + 1 } };
}

/// The word of the longhand a word of `-webkit-text-combine`,
/// `-webkit-ruby-position` or `-webkit-text-orientation` stands for:
/// `horizontal` is `all`, `before` and `after` are `over` and `under`,
/// `vertical-right` is `mixed` and `sideways-right` `sideways`; the
/// others are the longhand's own.
fn webkitWord(word: []const u8) []const u8 {
    const words = [_][2][]const u8{
        .{ "horizontal", "all" },       .{ "before", "over" },             .{ "after", "under" },
        .{ "vertical-right", "mixed" }, .{ "sideways-right", "sideways" },
    };
    for (words) |pair| if (std.ascii.eqlIgnoreCase(word, pair[0])) return pair[1];
    return word;
}

// --- grids --------------------------------------------------------------------------

/// Whether a line's value is a name alone (`<custom-ident>`).
fn nameAlone(store: *const grammar.Store, value: Specified) bool {
    const list = store.matches.items()[value.matches.start..][0..value.matches.count];
    var leaves: usize = 0;
    var named = false;
    for (list) |m| {
        if (m.role != .leaf) continue;
        leaves += 1;
        named = m.node.kind == .basic and m.node.basic == .custom_ident;
    }
    return leaves == 1 and named;
}

/// `grid-row`, `grid-column` and `grid-area` (CSS Grid 2 §8.4): the
/// lines in the order of the longhands; a line left out is the one
/// before it in that order - the start for an end, the row's for a
/// column's start - where that is a name alone, else `auto`.
fn expandGridLines(start: u32, matches: []const grammar.Match, given: *[24]?Specified) void {
    var top = Top{ .items = matches };
    var n: usize = 0;
    while (top.next()) |entry| {
        if (entry.match.role != .property) continue;
        given[n] = .{ .matches = .{ .start = start + @as(u32, @intCast(entry.index)) + 1, .count = entry.match.inner } };
        n += 1;
    }
}

/// The rule of `expandGridLines` for the lines left out, once the store
/// can be looked at.
fn fillGridLines(store: *const grammar.Store, name: []const u8, given: *[24]?Specified) void {
    // Which given line a line left out copies.
    const from: []const ?usize = if (std.mem.eql(u8, name, "grid-area")) &.{ null, 0, 0, 1 } else &.{ null, 0 };
    for (from, 0..) |source, i| {
        if (given[i] != null) continue;
        const s = source orelse continue;
        if (given[s]) |copied| {
            if (nameAlone(store, copied)) given[i] = copied;
        }
    }
}

/// The matches of `list` copied to the store's end as one value.
fn valueOf(memory: Memory, store: *grammar.Store, list: []const grammar.Match) Error!?Specified {
    if (list.len == 0) return null;
    const at: u32 = @intCast(store.matches.len);
    for (list) |m| if (!store.matches.append(memory, m)) return error.OutOfMemory;
    return .{ .matches = .{ .start = at, .count = @intCast(list.len) } };
}

/// `grid-template`'s value (its matches from the store's `start`) to
/// its three longhands: rows, columns, areas. False where its areas are
/// not rectangles.
fn expandGridTemplate(memory: Memory, values: *const syntax.Values, store: *grammar.Store, start: u32, matches: []const grammar.Match, given: []?Specified) Error!bool {
    if (matches.len == 1 and matches[0].role == .leaf and matches[0].node.kind == .keyword) return true;
    // `<'grid-template-rows'> / <'grid-template-columns'>`.
    if (matches[0].role == .property) {
        var top = Top{ .items = matches };
        var n: usize = 0;
        while (top.next()) |entry| {
            if (entry.match.role != .property or n == 2) continue;
            given[n] = .{ .matches = .{ .start = start + @as(u32, @intCast(entry.index)) + 1, .count = entry.match.inner } };
            n += 1;
        }
        return true;
    }
    // The rows with their strings: each row's names and size (auto
    // where none is given) to the rows, its string to the areas, what
    // follows the slash to the columns.
    var rows: List(grammar.Match) = .{};
    defer rows.deinit(memory);
    var areas: List(grammar.Match) = .{};
    defer areas.deinit(memory);
    var columns: List(grammar.Match) = .{};
    defer columns.deinit(memory);
    var top = Top{ .items = matches };
    var after_slash = false;
    var row_open = false;
    // The names block last put in the rows, while nothing has followed
    // it: a row's names after it are the same line's (`"a" [b] [c] "d"`
    // is `auto [b c] auto`).
    var names_at: ?usize = null;
    while (top.next()) |entry| {
        const m = entry.match;
        const inner = innerOf(m);
        const whole = matches[entry.index..][0 .. 1 + inner];
        if (m.role == .separator) {
            after_slash = true;
            continue;
        }
        if (after_slash) {
            for (whole) |w| if (!columns.append(memory, w)) return error.OutOfMemory;
            continue;
        }
        const is_string = m.role == .leaf and m.node.kind == .basic and m.node.basic == .string;
        const is_names = m.role == .function and m.node.text[0] == '[';
        // A row whose string is not followed by a size is `auto`.
        if (row_open and (is_names or is_string)) {
            if (!rows.append(memory, .{ .node = &grammar.implied.auto, .role = .leaf, .start = m.start, .end = m.start })) return error.OutOfMemory;
            names_at = null;
        }
        row_open = false;
        if (is_string) {
            if (!areas.append(memory, m)) return error.OutOfMemory;
            row_open = true;
            continue;
        }
        if (is_names) {
            if (names_at) |at| {
                rows.items()[at].inner += m.inner;
                for (whole[1..]) |w| if (!rows.append(memory, w)) return error.OutOfMemory;
                continue;
            }
            names_at = rows.len;
        } else names_at = null;
        for (whole) |w| if (!rows.append(memory, w)) return error.OutOfMemory;
    }
    if (row_open) {
        const last = areas.items()[areas.len - 1];
        if (!rows.append(memory, .{ .node = &grammar.implied.auto, .role = .leaf, .start = last.start, .end = last.start })) return error.OutOfMemory;
    }
    if (!grid.areasValid(values, areas.items())) return false;
    given[0] = try valueOf(memory, store, rows.items());
    given[1] = try valueOf(memory, store, columns.items());
    given[2] = try valueOf(memory, store, areas.items());
    return true;
}

/// `grid`: a template (its three longhands, the implicit ones initial),
/// or the rows or the columns with the flow and the implicit tracks of
/// the other way.
fn expandGrid(memory: Memory, values: *const syntax.Values, store: *grammar.Store, p: *const Property, start: u32, matches: []const grammar.Match, given: *[24]?Specified) Error!bool {
    const first = matches[0];
    if (first.role == .property and std.mem.eql(u8, first.node.text, "grid-template")) {
        return expandGridTemplate(memory, values, store, start + 1, matches[1..][0..first.inner], given[0..3]);
    }
    var dense = false;
    var flow_at: ?grammar.Match = null;
    var column_flow = false;
    var top = Top{ .items = matches };
    var after_slash = false;
    while (top.next()) |entry| {
        const m = entry.match;
        if (m.role == .separator) {
            after_slash = true;
            continue;
        }
        if (m.role == .group) {
            // `auto-flow && dense?`: by columns after the slash.
            for (matches[entry.index + 1 ..][0..m.inner]) |leaf| {
                if (leaf.role != .leaf) continue;
                if (std.ascii.eqlIgnoreCase(leaf.node.text, "dense")) dense = true;
                if (std.ascii.eqlIgnoreCase(leaf.node.text, "auto-flow")) flow_at = leaf;
            }
            column_flow = after_slash;
            continue;
        }
        if (m.role == .leaf and m.node.kind == .keyword) {
            if (std.ascii.eqlIgnoreCase(m.node.text, "dense")) dense = true;
            if (std.ascii.eqlIgnoreCase(m.node.text, "auto-flow")) {
                flow_at = m;
                column_flow = after_slash;
            }
            continue;
        }
        if (m.role != .property) continue;
        const value = Specified{ .matches = .{ .start = start + @as(u32, @intCast(entry.index)) + 1, .count = m.inner } };
        given[longhandSlot(p, m.node.text)] = value;
    }
    const at = flow_at orelse return false;
    const flow = try keywordValue(memory, store, at, "grid-auto-flow", if (column_flow) "column" else "row");
    given[5] = if (dense) try joined(memory, store, flow.matches, (try keywordValue(memory, store, at, "grid-auto-flow", "dense")).matches) else flow;
    return true;
}

// --- the backgrounds ---------------------------------------------------------------

/// A comma between a list's items: a `#` list's, or one the grammar
/// writes.
fn isComma(match: grammar.Match) bool {
    return match.role == .separator and (match.node.kind == .repeat or match.node.text[0] == ',');
}

fn isSlash(match: grammar.Match) bool {
    return match.role == .separator and match.node.kind == .literal and match.node.text[0] == '/';
}

/// How many matches are inside a match.
fn innerOf(match: grammar.Match) usize {
    return switch (match.role) {
        .function, .property, .group, .part => match.inner,
        else => 0,
    };
}

// --- gap decorations (1.42) ----------------------------------------------------------

/// Whether a property is one of the rules' lists (`column-rule-width`
/// ...) or their shorthands, whose `repeat(auto, ...)` is had once at
/// most.
fn isGapList(name: []const u8) bool {
    return std.mem.endsWith(u8, name, "rule-width") or std.mem.endsWith(u8, name, "rule-style") or
        std.mem.endsWith(u8, name, "rule-color") or std.mem.eql(u8, name, "column-rule") or
        std.mem.eql(u8, name, "row-rule") or std.mem.eql(u8, name, "rule");
}

/// Whether a list of rules has one `repeat(auto, ...)` at most, as
/// Chrome 159 reads it.
fn gapListValid(matches: []const grammar.Match) bool {
    var autos: u32 = 0;
    for (matches, 0..) |m, i| {
        if (m.role != .function or !std.ascii.eqlIgnoreCase(m.node.text, "repeat") or i + 1 >= matches.len) continue;
        const first = matches[i + 1];
        if (first.role == .leaf and first.node.kind == .keyword and std.ascii.eqlIgnoreCase(first.node.text, "auto")) autos += 1;
    }
    return autos <= 1;
}

/// `column-rule`, `row-rule` and `rule` (1.42): each rule's width, style
/// and colour - its longhand's initial value where it gives none - to
/// the three lists, their `repeat()`s and commas as the shorthand's.
fn expandGapRules(memory: Memory, store: *grammar.Store, p: *const Property, matches: []const grammar.Match, given: *[24]?Specified) Error!bool {
    if (!gapListValid(matches)) return false;
    var lists: [3]List(grammar.Match) = .{ .{}, .{}, .{} };
    defer for (&lists) |*list| list.deinit(memory);
    var i: usize = 0;
    // Where the `repeat()` open is, in each list.
    var open: ?[3]usize = null;
    var open_end: usize = 0;
    while (i < matches.len) {
        if (open) |at| if (i >= open_end) {
            for (&lists, at) |*list, k| list.items()[k].inner = @intCast(list.len - k - 1);
            open = null;
        };
        const m = matches[i];
        switch (m.role) {
            .group => {
                // A rule: its parts by kind - width, style, colour.
                var parts: [3]?[]const grammar.Match = .{ null, null, null };
                var j = i + 1;
                const end = i + 1 + m.inner;
                while (j < end) : (j += 1 + innerOf(matches[j])) {
                    const part = matches[j];
                    if (part.role != .part or part.payload > 2) continue;
                    parts[part.payload] = matches[j + 1 ..][0..part.inner];
                }
                for (&lists, parts) |*list, given_part| {
                    if (given_part) |inner| {
                        for (inner) |x| if (!list.append(memory, x)) return error.OutOfMemory;
                    } else if (!list.append(memory, .{ .node = &grammar.initial_item, .role = .leaf, .start = m.start, .end = m.start })) return error.OutOfMemory;
                }
                i = end;
                continue;
            },
            .function => {
                var at: [3]usize = undefined;
                for (&lists, &at) |*list, *k| {
                    k.* = list.len;
                    if (!list.append(memory, m)) return error.OutOfMemory;
                }
                open = at;
                open_end = i + 1 + m.inner;
            },
            else => for (&lists) |*list| {
                if (!list.append(memory, m)) return error.OutOfMemory;
            },
        }
        i += 1;
    }
    if (open) |at| for (&lists, at) |*list, k| {
        list.items()[k].inner = @intCast(list.len - k - 1);
    };
    for (p.longhands, 0..) |_, k| given[k] = try valueOf(memory, store, lists[k % 3].items());
    return true;
}

/// The insets' shorthands (1.42): `-cap` and `-junction` a start and an
/// end - the start's where not given -; `-start` and `-end` the cap's and
/// the junction's; `column-rule-inset` and the others the caps, then
/// after a slash the junctions, the caps' where not given; a `rule-`
/// one both axes' alike.
fn expandGapInsets(p: *const Property, start: u32, matches: []const grammar.Match, given: *[24]?Specified) void {
    var values: [2][2]?Specified = .{ .{ null, null }, .{ null, null } };
    var side: usize = 0;
    var n: usize = 0;
    for (matches, 0..) |m, i| {
        if (m.role == .separator and m.node.kind == .literal and m.node.text[0] == '/') {
            side = 1;
            n = 0;
            continue;
        }
        if (m.role != .leaf or n == 2) continue;
        values[side][n] = .{ .matches = .{ .start = start + @as(u32, @intCast(i)), .count = 1 } };
        n += 1;
    }
    for (&values) |*pair| if (pair[1] == null) {
        pair[1] = pair[0];
    };
    if (values[1][0] == null) values[1] = values[0];
    // Each longhand by its name: which end, cap or junction.
    for (p.longhands, 0..) |name, k| {
        const end: usize = if (std.mem.endsWith(u8, name, "-end")) 1 else 0;
        const junction = std.mem.indexOf(u8, name, "junction") != null;
        const whole = std.mem.endsWith(u8, p.name, "rule-inset");
        const ends = std.mem.endsWith(u8, p.name, "-start") or std.mem.endsWith(u8, p.name, "-end");
        // `-start` and `-end` give one value to both; `-cap` and
        // `-junction` theirs, as the caps of the whole.
        given[k] = if (ends) values[0][0] else if (whole) values[if (junction) 1 else 0][end] else values[0][end];
    }
}

/// A list longhand's value made item by item from a shorthand's: each
/// item's matches, a comma between two.
const ListValue = struct {
    matches: List(grammar.Match) = .{},
    items: u32 = 0,
    /// How many items were given a value: the others are initial.
    given: u32 = 0,

    fn deinit(v: *ListValue, memory: Memory) void {
        v.matches.deinit(memory);
    }

    fn put(v: *ListValue, memory: Memory, match: grammar.Match) Error!void {
        if (!v.matches.append(memory, match)) return error.OutOfMemory;
    }

    /// An item: `parts`, or where there are none the longhand's initial
    /// value, at `at`.
    fn item(v: *ListValue, memory: Memory, comma: grammar.Match, at: grammar.Match, parts: []const grammar.Match) Error!void {
        if (v.items > 0) try v.put(memory, comma);
        v.items += 1;
        if (parts.len == 0) return v.put(memory, .{ .node = &grammar.initial_item, .role = .leaf, .start = at.start, .end = at.start });
        v.given += 1;
        for (parts) |m| try v.put(memory, m);
    }

    /// The items into the store: the longhand's value.
    fn value(v: *const ListValue, memory: Memory, store: *grammar.Store) Error!Specified {
        const at: u32 = @intCast(store.matches.len);
        for (v.matches.items()) |m| if (!store.matches.append(memory, m)) return error.OutOfMemory;
        return .{ .matches = .{ .start = at, .count = @intCast(v.matches.len) } };
    }
};

/// A `<bg-position>`'s leaves, between its sides.
const Sides = struct {
    x: [2]grammar.Match = undefined,
    x_len: usize = 0,
    y: [2]grammar.Match = undefined,
    y_len: usize = 0,

    fn put(sides: *Sides, vertical: bool, match: grammar.Match) void {
        if (vertical) {
            if (sides.y_len == 2) return;
            sides.y[sides.y_len] = match;
            sides.y_len += 1;
        } else {
            if (sides.x_len == 2) return;
            sides.x[sides.x_len] = match;
            sides.x_len += 1;
        }
    }
};

/// A `<bg-position>` split into its sides: two values in either order or
/// more are a group of a part for each side; two others are across, then
/// down; one is the side it names, `center` the other's. None is none.
fn splitPosition(matches: []const grammar.Match) Sides {
    var sides = Sides{};
    for (matches, 0..) |m, i| {
        if (m.role != .part) continue;
        for (matches[i + 1 ..][0..m.inner]) |leaf| {
            if (leaf.role == .leaf) sides.put(m.payload == 1, leaf);
        }
    }
    if (sides.x_len + sides.y_len > 0) return sides;
    var leaves: [2]grammar.Match = undefined;
    var n: usize = 0;
    for (matches) |m| {
        if (m.role != .leaf or n == 2) continue;
        leaves[n] = m;
        n += 1;
    }
    if (n == 2) {
        sides.put(false, leaves[0]);
        sides.put(true, leaves[1]);
    } else if (n == 1) {
        const one = leaves[0];
        const vertical = one.node.kind == .keyword and (std.ascii.eqlIgnoreCase(one.node.text, "top") or std.ascii.eqlIgnoreCase(one.node.text, "bottom"));
        const other = if (vertical) "background-position-x" else "background-position-y";
        const center = findKeyword(&get(lookup(other).?).grammar, "center") orelse unreachable;
        sides.put(vertical, one);
        sides.put(!vertical, .{ .node = center, .role = .leaf, .start = one.start, .end = one.end });
    }
    return sides;
}

/// `background`: its layers - the groups at the top, a comma after each
/// but the last, which has the colour - each part to its longhand's
/// list, one box to both the origin and the clip. With one layer, a
/// longhand it gives nothing is initial.
fn expandBackground(memory: Memory, store: *grammar.Store, p: *const Property, start: u32, matches: []const grammar.Match, given: *[24]?Specified) Error!bool {
    var layers: [64]usize = undefined;
    var commas: [64]usize = undefined;
    var n: usize = 0;
    var top = Top{ .items = matches };
    while (top.next()) |entry| {
        if (entry.match.role == .group) {
            if (n == layers.len) return false;
            layers[n] = entry.index;
            n += 1;
        } else if (isComma(entry.match) and n < commas.len) commas[n] = entry.index;
    }
    if (n == 0) return false;
    const names = [_][]const u8{
        "background-image",  "background-position-x", "background-position-y", "background-size",
        "background-repeat", "background-attachment", "background-origin",     "background-clip",
    };
    var lists: [names.len]ListValue = @splat(.{});
    defer for (&lists) |*list| list.deinit(memory);
    for (layers[0..n], 0..) |g, k| {
        const final = k == n - 1;
        var image: []const grammar.Match = &.{};
        var position: []const grammar.Match = &.{};
        var size: []const grammar.Match = &.{};
        var repeat: []const grammar.Match = &.{};
        var attachment: []const grammar.Match = &.{};
        var boxes: [2][]const grammar.Match = .{ &.{}, &.{} };
        var box_count: usize = 0;
        var j = g + 1;
        const end = g + 1 + matches[g].inner;
        while (j < end) : (j += 1 + innerOf(matches[j])) {
            const part = matches[j];
            if (part.role != .part) continue;
            const inner = matches[j + 1 ..][0..part.inner];
            // The final layer's grammar has the colour first.
            const kind = if (final) part.payload else part.payload + 1;
            switch (kind) {
                0 => {
                    const colour = matches[j + 1];
                    given[longhandSlot(p, "background-color")] = .{ .matches = .{ .start = start + @as(u32, @intCast(j + 2)), .count = colour.inner } };
                },
                1 => image = inner,
                2 => {
                    position = inner;
                    for (inner, 0..) |m, slash| if (isSlash(m)) {
                        position = inner[0..slash];
                        size = inner[slash + 1 ..];
                        break;
                    };
                },
                3 => repeat = inner,
                4 => attachment = inner,
                else => if (box_count < 2) {
                    boxes[box_count] = inner;
                    box_count += 1;
                },
            }
        }
        const sides = splitPosition(position);
        const at = matches[g];
        const comma = if (k > 0) matches[commas[k]] else at;
        // `border-area` and `text` the clip wherever they are, the other
        // box the origin - where there is none, the border box beside
        // `border-area`, the initial one beside `text` alone -, as Chrome
        // 159 reads them; two such clips not read.
        var origin = boxes[0];
        var clip = if (box_count == 2) boxes[1] else boxes[0];
        var border_box: [1]grammar.Match = undefined;
        const area = [2]?grammar.Match{ clipOnlyIn(boxes[0]), if (box_count == 2) clipOnlyIn(boxes[1]) else null };
        if (area[0] != null and area[1] != null) return false;
        if (area[0]) |m| {
            clip = boxes[0];
            if (box_count == 2) {
                origin = boxes[1];
            } else if (borderAreaIn(boxes[0]) != null) {
                const node = findKeyword(&get(lookup("background-origin").?).grammar, "border-box") orelse unreachable;
                border_box[0] = .{ .node = node, .role = .leaf, .start = m.start, .end = m.end };
                origin = &border_box;
            } else origin = &.{};
        } else if (area[1] != null) {
            origin = boxes[0];
            clip = boxes[1];
        }
        const parts = [names.len][]const grammar.Match{
            image,  sides.x[0..sides.x_len], sides.y[0..sides.y_len], size,
            repeat, attachment,              origin,                  clip,
        };
        for (&lists, parts) |*list, item| try list.item(memory, comma, at, item);
    }
    for (names, &lists) |longhand, *list| {
        if (n == 1 and list.given == 0) continue;
        given[longhandSlot(p, longhand)] = try list.value(memory, store);
    }
    return true;
}

/// The `border-area` keyword among a layer box's matches, if it is one.
fn borderAreaIn(matches: []const grammar.Match) ?grammar.Match {
    for (matches) |m| {
        if (m.role == .leaf and m.node.kind == .keyword and std.ascii.eqlIgnoreCase(m.node.text, "border-area")) return m;
    }
    return null;
}

/// A layer box's first match if it is a clip alone - `border-area`,
/// `text` or both (1.44).
fn clipOnlyIn(matches: []const grammar.Match) ?grammar.Match {
    for (matches) |m| {
        if (m.role == .leaf and m.node.kind == .keyword and
            (std.ascii.eqlIgnoreCase(m.node.text, "border-area") or std.ascii.eqlIgnoreCase(m.node.text, "text"))) return m;
    }
    return null;
}

/// Row 15's shorthands of lists: `animation`, `transition`,
/// `animation-range`, `scroll-timeline` and `view-timeline`. Each item -
/// the matches between two commas at the top - gives each longhand's
/// list an item, its initial value where the item names none; with one
/// item, a longhand it gives nothing is initial. `animation`'s
/// `animation-timeline`, `-range-start`, `-range-end` and
/// `-composition` are always initial (CSS Animations 2 §4.10), and a
/// transition of `none` is the only item (CSS Transitions 1 §2.5).
fn expandItems(memory: Memory, values: *const syntax.Values, store: *grammar.Store, p: *const Property, matches: []const grammar.Match, given: *[24]?Specified) Error!bool {
    var bounds: [65]usize = undefined;
    var commas: [64]usize = undefined;
    var n: usize = 0;
    bounds[0] = 0;
    var top = Top{ .items = matches };
    while (top.next()) |entry| {
        if (!isComma(entry.match)) continue;
        if (n + 1 == commas.len) return false;
        commas[n] = entry.index;
        n += 1;
        bounds[n] = entry.index + 1;
    }
    commas[n] = matches.len;
    n += 1;
    const name = p.name;
    const animation = std.mem.eql(u8, name, "animation");
    const transition = std.mem.eql(u8, name, "transition");
    // `animation`'s lists are the eight its items give.
    const lists_len: usize = if (animation) 8 else p.longhands.len;
    var lists: [8]ListValue = @splat(.{});
    defer for (&lists) |*list| list.deinit(memory);
    for (0..n) |k| {
        const item = matches[bounds[k]..commas[k]];
        if (item.len == 0) return false;
        var parts: [8][]const grammar.Match = @splat(&.{});
        if (animation or transition) {
            // A `||` group: each part's payload is its longhand's place.
            const g = item[0];
            if (g.role != .group) return false;
            var j: usize = 1;
            while (j < 1 + g.inner) : (j += 1 + innerOf(item[j])) {
                const part = item[j];
                if (part.role != .part or part.payload >= lists_len) continue;
                parts[part.payload] = item[j + 1 ..][0..part.inner];
                if (transition and part.payload == 4 and n > 1 and part.inner == 1 and isKeyword(item[j + 1], "none")) return false;
            }
        } else if (std.mem.eql(u8, name, "animation-range")) {
            // The start: `normal`, a length, or a range's name and the
            // length after it; the end the rest - or, after a name alone,
            // that name (its end).
            var cut: usize = 1;
            const named = item[0].node.kind == .keyword and !isKeyword(item[0], "normal");
            if (named and item.len > 1 and item[1].node.kind == .basic) cut = 2;
            parts[0] = item[0..cut];
            parts[1] = if (cut < item.len) item[cut..] else if (named) item[0..1] else &.{};
            // A plain 100% at the end is `normal`, as browsers read it.
            const rest = parts[1];
            if (rest.len == 1 and rest[0].node.kind == .basic and !rest[0].is_calc and !named) {
                const t = values.items()[rest[0].start];
                if (t.kind == .percentage and t.number == 100) parts[1] = &.{};
            }
        } else {
            // A name, then the axis, and for a view timeline the insets,
            // in either order.
            parts[0] = item[0..1];
            var j: usize = 1;
            while (j < item.len) : (j += 1 + innerOf(item[j])) {
                const m = item[j];
                if (m.role == .leaf) {
                    parts[1] = item[j .. j + 1];
                } else if (m.role == .group) {
                    var i: usize = j + 1;
                    while (i < j + 1 + m.inner) : (i += 1 + innerOf(item[i])) {
                        const part = item[i];
                        if (part.role == .part and part.payload < 2) parts[1 + part.payload] = item[i + 1 ..][0..part.inner];
                    }
                }
            }
        }
        const at = item[0];
        const comma = if (k > 0) matches[commas[k - 1]] else at;
        for (lists[0..lists_len], parts[0..lists_len]) |*list, part| try list.item(memory, comma, at, part);
    }
    for (p.longhands[0..lists_len], lists[0..lists_len]) |longhand, *list| {
        if (n == 1 and list.given == 0) continue;
        given[longhandSlot(p, longhand)] = try list.value(memory, store);
    }
    return true;
}

/// `steps()` with `jump-none` has two steps at least (CSS Easing 2
/// §2.3), where its count is written as a number or worked out as one
/// as it is read - not NaN, as Chrome 159 has it (1.44).
fn easingsValid(values: *const syntax.Values, tree: *const calc.Tree, matches: []const grammar.Match) bool {
    for (matches, 0..) |m, i| {
        if (m.role != .function or !std.ascii.eqlIgnoreCase(m.node.text, "steps")) continue;
        const args = matches[i + 1 ..][0..m.inner];
        var none = false;
        var count: ?f64 = null;
        for (args) |a| {
            if (a.role != .leaf) continue;
            if (isKeyword(a, "jump-none")) none = true;
            if (a.node.kind == .basic and !a.is_calc) count = values.items()[a.start].number;
            if (a.node.kind == .basic and a.is_calc) {
                if (calc.numeric(tree, a.payload)) |n| count = n.number;
            }
        }
        if (none and count != null and !(count.? >= 2)) return false;
    }
    return true;
}

/// A keyframes' name is not an empty string.
/// Every `symbols()` with two strings at least where its type is
/// `numeric` or `alphabetic`, as Chrome 159 reads it (since 1.41).
fn symbolsValid(values: *const syntax.Values, matches: []const grammar.Match) bool {
    _ = values;
    for (matches, 0..) |m, i| {
        if (m.role != .function or !std.ascii.eqlIgnoreCase(m.node.text, "symbols")) continue;
        var strings: usize = 0;
        var least: usize = 1;
        for (matches[i + 1 ..][0..m.inner]) |inner| {
            if (inner.role != .leaf) continue;
            if (inner.node.kind == .keyword) {
                if (std.ascii.eqlIgnoreCase(inner.node.text, "numeric") or std.ascii.eqlIgnoreCase(inner.node.text, "alphabetic")) least = 2;
            } else strings += 1;
        }
        if (strings < least) return false;
    }
    return true;
}

fn namesValid(values: *const syntax.Values, matches: []const grammar.Match) bool {
    for (matches) |m| {
        if (m.role == .leaf and m.node.kind == .basic and m.node.basic == .string and values.string(values.items()[m.start].value).len == 0) return false;
    }
    return true;
}

fn isKeyword(match: grammar.Match, word: []const u8) bool {
    return match.role == .leaf and match.node.kind == .keyword and std.ascii.eqlIgnoreCase(match.node.text, word);
}

/// `mask`: its layers - the groups at the top, a comma between two -
/// each part to its longhand's list, one box to both the origin and the
/// clip, as a background's (CSS Masking 1 §7.8). With one layer, a
/// longhand it gives nothing is initial.
fn expandMask(memory: Memory, store: *grammar.Store, p: *const Property, matches: []const grammar.Match, given: *[24]?Specified) Error!bool {
    var layers: [64]usize = undefined;
    var commas: [64]usize = undefined;
    var n: usize = 0;
    var top = Top{ .items = matches };
    while (top.next()) |entry| {
        if (entry.match.role == .group) {
            if (n == layers.len) return false;
            layers[n] = entry.index;
            n += 1;
        } else if (isComma(entry.match) and n < commas.len) commas[n] = entry.index;
    }
    if (n == 0) return false;
    var lists: [mask_longhands.len]ListValue = @splat(.{});
    defer for (&lists) |*list| list.deinit(memory);
    for (layers[0..n], 0..) |g, k| {
        var image: []const grammar.Match = &.{};
        var position: []const grammar.Match = &.{};
        var size: []const grammar.Match = &.{};
        var repeat: []const grammar.Match = &.{};
        var composite: []const grammar.Match = &.{};
        var mode: []const grammar.Match = &.{};
        // `<coord-box>` and `[ <coord-box> | no-clip ]`, as matched.
        var boxes: [2][]const grammar.Match = .{ &.{}, &.{} };
        var j = g + 1;
        const end = g + 1 + matches[g].inner;
        while (j < end) : (j += 1 + innerOf(matches[j])) {
            const part = matches[j];
            if (part.role != .part) continue;
            const inner = matches[j + 1 ..][0..part.inner];
            switch (part.payload) {
                0 => image = inner,
                1 => {
                    position = inner;
                    for (inner, 0..) |m, slash| if (isSlash(m)) {
                        position = inner[0..slash];
                        size = inner[slash + 1 ..];
                        break;
                    };
                },
                2 => repeat = inner,
                3 => boxes[0] = inner,
                4 => boxes[1] = inner,
                5 => composite = inner,
                else => mode = inner,
            }
        }
        // One box is the origin and the clip, `no-clip` the clip alone.
        const origin = boxes[0];
        const clip = if (boxes[1].len > 0) boxes[1] else boxes[0];
        const at = matches[g];
        const comma = if (k > 0) matches[commas[k]] else at;
        // In mask_longhands' order.
        const parts = [mask_longhands.len][]const grammar.Match{ image, position, size, repeat, origin, clip, composite, mode };
        for (&lists, parts) |*list, item| try list.item(memory, comma, at, item);
    }
    for (mask_longhands, &lists) |longhand, *list| {
        if (n == 1 and list.given == 0) continue;
        given[longhandSlot(p, longhand)] = try list.value(memory, store);
    }
    return true;
}

/// A longhand's place among a shorthand's.
fn longhandSlot(shorthand: *const Property, longhand: []const u8) usize {
    for (shorthand.longhands, 0..) |l, i| if (std.mem.eql(u8, l, longhand)) return i;
    unreachable;
}

/// The longhand a part of font-variant's group belongs to.
fn fontVariantPart(part: u32) []const u8 {
    return switch (part) {
        0, 1, 2, 3 => "font-variant-ligatures",
        4 => "font-variant-caps",
        5 => "font-variant-alternates",
        6, 7, 8, 9, 10 => "font-variant-numeric",
        11, 12, 13 => "font-variant-east-asian",
        14 => "font-variant-position",
        else => "font-variant-emoji",
    };
}

/// Two runs of matches made one, copied to the store's end.
fn joined(memory: Memory, store: *grammar.Store, a: anytype, b: anytype) Error!Specified {
    const at: u32 = @intCast(store.matches.len);
    var i: u32 = 0;
    while (i < a.count) : (i += 1) if (!store.matches.append(memory, store.matches.items()[a.start + i])) return error.OutOfMemory;
    i = 0;
    while (i < b.count) : (i += 1) if (!store.matches.append(memory, store.matches.items()[b.start + i])) return error.OutOfMemory;
    return .{ .matches = .{ .start = at, .count = a.count + b.count } };
}

/// A keyword of a longhand's grammar as its value, made where the
/// shorthand wrote another word: a match of that keyword's node, read
/// from the shorthand's component values.
fn keywordValue(memory: Memory, store: *grammar.Store, from: grammar.Match, longhand: []const u8, word: []const u8) Error!Specified {
    const node = findKeyword(&get(lookup(longhand).?).grammar, word) orelse unreachable;
    const at: u32 = @intCast(store.matches.len);
    if (!store.matches.append(memory, .{ .node = node, .role = .leaf, .start = from.start, .end = from.end })) return error.OutOfMemory;
    return .{ .matches = .{ .start = at, .count = 1 } };
}

/// The `baseline` keyword among a value's matches, if there is one.
fn baselineIn(matches: []const grammar.Match) ?grammar.Match {
    for (matches) |m| {
        if (m.role == .leaf and m.node.kind == .keyword and std.ascii.eqlIgnoreCase(m.node.text, "baseline")) return m;
    }
    return null;
}

/// A value a shorthand implies for a longhand (`grammar.implied`).
fn impliedValue(memory: Memory, store: *grammar.Store, from: grammar.Match, node: *const Node) Error!Specified {
    const at: u32 = @intCast(store.matches.len);
    if (!store.matches.append(memory, .{ .node = node, .role = .leaf, .start = from.start, .end = from.end })) return error.OutOfMemory;
    return .{ .matches = .{ .start = at, .count = 1 } };
}

/// A keyword node in a grammar, by its word.
pub fn findKeyword(node: *const Node, word: []const u8) ?*const Node {
    if (node.kind == .keyword and std.ascii.eqlIgnoreCase(node.text, word)) return node;
    if (node.kind == .named) return findKeyword(namedGrammar(node.text) orelse return null, word);
    for (node.kids) |*kid| if (findKeyword(kid, word)) |found| return found;
    return null;
}

// --- tests ---------------------------------------------------------------------

const testing = std.testing;
const test_memory = memory_module.test_memory;

fn expectDeclarations(name: []const u8, text: []const u8, expected: ?usize) !void {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    var store: grammar.Store = .{};
    defer store.deinit(test_memory);
    var out: List(Declaration) = .{};
    defer out.deinit(test_memory);
    const ok = try parse(test_memory, &values, &store, lookup(name).?, values.all(), false, &out);
    if (expected) |n| {
        try testing.expect(ok);
        try testing.expectEqual(n, out.len);
    } else try testing.expect(!ok);
}

test "declarations read into longhands" {
    try expectDeclarations("margin", "1px 2px", 4);
    try expectDeclarations("margin", "1px 2px 3px 4px 5px", null);
    try expectDeclarations("border", "solid 1px red", 12);
    try expectDeclarations("border-radius", "1px 2px / 3px", 4);
    try expectDeclarations("font", "italic bold 12px/1.5 serif", 19);
    try expectDeclarations("font-variant", "small-caps emoji", 7);
    try expectDeclarations("font-variant", "emoji text", null);
    try expectDeclarations("font", "12px", null);
    try expectDeclarations("white-space", "pre-wrap", 2);
    try expectDeclarations("list-style", "none", 3);
    try expectDeclarations("list-style", "none disc none", null);
    try expectDeclarations("all", "inherit", all_longhands.len);
    try expectDeclarations("all", "red", null);
    try expectDeclarations("color", "var(--x)", 1);
    try expectDeclarations("word-wrap", "break-word", 1);
    try expectDeclarations("display", "inline list-item", 1);
    try expectDeclarations("display", "block block", null);
    try expectDeclarations("margin-inline", "auto", 2);
    // Row 17 (1.21): the emphasis marks' shorthand, the -webkit- names,
    // and what is left out.
    try expectDeclarations("text-emphasis", "open red", 2);
    try expectDeclarations("-webkit-text-emphasis", "'x'", 2);
    try expectDeclarations("-webkit-text-combine", "horizontal", 1);
    try expectDeclarations("-webkit-text-combine", "all", null);
    try expectDeclarations("-webkit-ruby-position", "after", 1);
    try expectDeclarations("-webkit-text-orientation", "vertical-right", 1);
    try expectDeclarations("-webkit-writing-mode", "vertical-lr", 1);
    try expectDeclarations("text-combine-upright", "digits 2", null);
    try expectDeclarations("ruby-position", "alternate", null);
    try expectDeclarations("ruby-position", "alternate over", null);
    try expectDeclarations("text-emphasis-style", "filled open", null);
    try expectDeclarations("text-emphasis-position", "auto left", null);
    try testing.expect(lookup("text-emphasis-skip") == null and lookup("ruby-merge") == null);
    // `ruby-overhang` as Chrome 159 reads it (1.36): `none` is `spaces`.
    try expectDeclarations("ruby-overhang", "spaces", 1);
    try expectDeclarations("ruby-overhang", "none", 1);
    try expectDeclarations("ruby-overhang", "none spaces", null);
    try expectDeclarations("ruby-overhang", "start", null);
}
