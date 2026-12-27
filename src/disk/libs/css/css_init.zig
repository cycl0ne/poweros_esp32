// SPDX-License-Identifier: MIT
//! css.library's ROM tag, its init, Open, Close and Expunge. Every
//! opener shares the one base; the first opener opens utility.library,
//! which the library sorts with, and the last closes it and gives back
//! the stack the library reads on. The init opens numeral.library, which
//! the numbers are read and written with (`numeral`, numeral's
//! `numbers.zig`), and the Expunge closes it.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const ExecBase = sdk.interface.exec.ExecBase;
const _base = @import("css_base.zig");
const CSSBase = _base.CSSBase;
const css_lvo = @import("css_lvo.zig");
const numeral = @import("numeral");

pub const LIBRARY_NAME = sdk.css.CSSNAME;
pub const LIBRARY_VERSION = 1;
/// 1: the calls that read run on a stack the library keeps, through
/// exec's StackRun, rather than on one allocated for each call.
/// 2: ParseHints, EnterShadowTree and LeaveShadowTree; `transform`;
/// SVG 1.1's `writing-mode` words, `glyph-orientation-vertical`,
/// `kerning`, the words of `dominant-baseline`, `alignment-baseline`
/// (`hanging` among them), `baseline-shift` and `font-stretch` that CSS
/// dropped, and the ICC colour after a colour (E22 to E25). The strings
/// of the elements a walk keeps are copied: 1.0 and 1.1 kept the
/// caller's, which a caller that reuses its room had changed.
/// 3: AddSelector: a selector list on its own asks its `:has()` in the
/// walk that looks ahead, and MatchSelector answers it; ScopeElement:
/// MatchSelector's `:scope` an element of the walk (html.library's
/// QueryHTML).
/// 4: `CSSA_MonospaceSize`, `medium` for `monospace` alone, and the
/// keyword sizes as Blink has them (E27).
/// 5: SystemColour, a system colour as an element has it - the canvas
/// of a page (E28); `content` of a quote alone is that quote, where 1.4
/// read it as `normal`.
/// 6: the backgrounds' pictures (E29): `background-image`, `-position`
/// with `-position-x` and `-y`, `-size`, `-repeat`, `-attachment`,
/// `-origin` and `-clip`, and the `background` shorthand, each a list a
/// layer; a picture's address with the address of the sheet it was
/// written in (`css.BackgroundImage`).
/// 7: `css.Layout`, a group of its own at the end of `css.Style`, with
/// the properties of positioning, floats, tables, flex boxes and their
/// alignment, overflow and scrolling, and shapes, their shorthands, and
/// what CSS 2's 9.7 settles between `display`, `position` and `float`;
/// StyleOver, an element or a pseudo-element of it styled as if it
/// inherited from another style - the first line, the first letter,
/// `::selection` (E33).
/// 8: `align-content`'s `safe` and `unsafe`
/// (`css.Layout.align_content_overflow`, E36), and the display an
/// element had before it was made a block (`css.Layout.display_before`,
/// E37).
/// 9: `css.Effects`, a group of its own at the end of `css.Style`, with
/// the properties of pictures and paint (E38): gradients, `image-set()`,
/// `light-dark()` and `image()` of a colour as pictures (`css.Image`) -
/// of backgrounds, masks, `border-image`, `list-style-image`, `content`
/// and `shape-outside` -, `background-blend-mode` and `background-clip:
/// text`, `box-shadow` and `text-shadow`, the outline, `border-image`,
/// `object-fit` and `-position`, `image-orientation`,
/// `backdrop-filter`, `clip-path`'s shapes and boxes, the mask
/// properties and their shorthand, `translate`, `rotate`, `scale`,
/// `transform-box`, the motion path's `offset-*`, and
/// `-webkit-text-stroke` and `-fill-color`. A `?` part of a grammar,
/// and a `&&` group's parts that may be empty, are matched each way
/// they can be: 1.8 took a `?` part's first match, so that
/// `radial-gradient(10px 10px, ...)` or `box-shadow: 4px 4px green`
/// did not read. MatchMediaA and SourceSizeA, a media query list and a
/// `sizes` attribute answered for a cascade's screen, for a picture's
/// sources (E41).
/// 10: `css.Grid`, a group of its own at the end of `css.Style`, with the
/// properties of grids (E44): `grid-template-columns` and `-rows` - the
/// tracks with their lines' names, `repeat()` with a count, `auto-fill`
/// or `auto-fit`, `minmax()`, `fit-content()`, `fr`, and `subgrid` with
/// its names -, `grid-template-areas`, `grid-auto-columns`, `-rows` and
/// `-flow`, the item's `grid-row-start` and its kin, and the shorthands
/// `grid`, `grid-template`, `grid-area`, `grid-row` and `grid-column`;
/// `grid-gap`, `grid-row-gap` and `grid-column-gap` as the gaps' names.
/// A grammar writes a block in square brackets as `'[' ... ']'`.
/// 11: `css.UI`, a group of its own at the end of `css.Style` (E45),
/// with what fields, the pointer and scrolling read: `appearance`
/// (`-webkit-appearance`), `accent-color`, `caret-color` with its second
/// colour, `caret-shape`, `caret-animation` and the `caret` shorthand,
/// `field-sizing`, `user-select` (`-webkit-user-select`),
/// `interactivity`, `resize`, `cursor` with its pictures and their hot
/// spots, `touch-action`, `scroll-behavior`, `overscroll-behavior` and
/// its longhands, `scroll-snap-type`, `-align` and `-stop`,
/// `overflow-anchor`, `scroll-padding` and `scroll-margin` with their
/// logical longhands and shorthands. `StyleOver` styles `::target-text`
/// as it does `::selection`.
/// 12: a page's own fonts (E48): `FontFace` answers the faces of the
/// sheets' `@font-face` rules that hold (`css.FontFace`), each source of
/// `src` the library does not answer for left out; `css.Font` gains its
/// features - `font-feature-settings` and the alternates
/// `font-variant-alternates` names through `@font-feature-values` -,
/// `font-language-override` and `font-palette`, a `@font-palette-values`
/// it names read. `@supports font-format()` answers for WOFF and WOFF2,
/// `font-tech()` for palettes.
/// 13: a cascade's memory and each sheet's a heap of their own
/// (libs/heap), given back with them: the html and css plan's row 12.
/// 14: what a change of an element's states reaches (E50):
/// `StateEffects` answers whose styles may change - the element, those
/// inside it, its later siblings, any - from the compounds of the rules
/// that test the states, found once for the rules as they are filed;
/// `RestartCascade` begins a walk again with the styles kept, so that an
/// element styled as before is answered the same style - a calculation
/// kept once for it, as strings and lists are.
/// 15: containment and containers (E49): `css.Containment`, a group of
/// its own at the end of `css.Style` - `contain`, `content-visibility`,
/// `contain-intrinsic-width` and `-height` with their logical longhands
/// and `contain-intrinsic-size`, `container-type`, `container-name` and
/// `container`, and `queried` -; `@container` answered for each element
/// against the containers above it - their sizes, names and `style()`
/// with custom properties -, and the `cq` units of their sizes, given by
/// `css.Element.container_width` and `-height` where
/// `ElementFlags.container_laid` says so.
/// 16: columns and breaks (E51): `css.Columns`, a group of its own at
/// the end of `css.Style` - `column-count`, `column-width` and
/// `columns`, `column-rule-width`, `-style`, `-color` and `column-rule`,
/// `column-span`, `column-fill`, `break-before`, `break-after` and
/// `break-inside` with CSS 2's `page-break-*`, `widows`, `orphans` and
/// `box-decoration-break`, and the `-webkit-` names of the columns'.
/// 17: animations and transitions (E52): `css.Animations`, a group of
/// its own at the end of `css.Style` - `animation-*` and `animation`,
/// `transition-*` and `transition`, `animation-timeline`,
/// `animation-range` and the scroll and view timelines with
/// `timeline-scope`, every easing function of CSS Easing 2, and their
/// `-webkit-` names -, and `CSSA_ReducedMotion`, the user's
/// `prefers-reduced-motion` (no preference at first). The cascade runs
/// them: `@keyframes` rules are read, and an element's animations are
/// shown at the times `css.Element.animation_times` gives - each
/// property between the keyframes on either side, eased, every value
/// interpolated as CSS Values 4 says, each animation over those
/// before it as `animation-composition` says -, its transitions at
/// `css.Element.time`; `StartTransitions` starts and ends them as an
/// element's style changes, `FreeTransitions` gives them back, and
/// `css.ElementFlags.starting_style` styles an element for its
/// `@starting-style`.
/// 18: an animation on a scroll or view timeline is shown at its
/// progress through its range (`css.Element.animation_times`), its
/// iterations sharing the range alike - a duration in seconds as well as
/// `auto` -, and active at both ends of it, as Blink keeps one at such a
/// timeline's boundary.
/// 19: a page styled in half to a quarter of the time on GitHub's
/// pages, every style the same: a rule filed under `:root` and its
/// subject's attribute too, and each branch of an `:is()` or a `:where()`
/// subject; only the properties the rules decide computed; `::before`
/// and `::after` with no rule giving them `content` not styled; a value
/// with `var()` read once for the same custom properties; the custom
/// properties' group ordered by their names' rank, and taken again for
/// a map with the entries of one before it.
/// 20: transforms in three dimensions: `transform`'s 3D functions
/// (`css.TransformKind`'s new kinds), `perspective`,
/// `perspective-origin`, `transform-style` and `backface-visibility` in
/// `css.Effects`, and 3D transforms mixed as CSS Transforms 2 has them.
/// 21: East Asian text (row 17): six inherited properties at the end of
/// `css.Text` - `text-combine-upright`, `ruby-position`, `ruby-align`,
/// `text-emphasis-style`, `text-emphasis-color` and
/// `text-emphasis-position`, with the shorthand `text-emphasis` -; the
/// `-webkit-` names Blink and WebKit read (`-webkit-text-emphasis*`,
/// `-webkit-text-combine`, `-webkit-ruby-position`,
/// `-webkit-writing-mode`, `-webkit-text-orientation`), and
/// `text-orientation`'s old `sideways-right`.
/// 23: built for the 32-bit chips again - the heap's block taken from a
/// class's list cast to the alignment it is cut at.
/// 24: `hyphenate-limit-chars` (row 18), inherited, at the end of
/// `css.Text` (`css.HyphenateLimitChars`).
/// 25: shadow trees from markup (row 19), as Blink styles them:
/// `CSSA_Tree` puts a page's sheet in a shadow tree, whose elements alone
/// its rules style; `css.Element.shadow_tree` and `EnterShadowTree` with
/// null enter that tree, its host featureless above it (`:host`,
/// `:host()`, `:host-context()`, `:host:has()`); `flags.slotted` puts an
/// element in its slot - the host's child to the host's tree,
/// `::slotted()` of each slot's tree -; `::part()` with `exportparts`;
/// each tree a context of the cascade, its layers and `@keyframes` its
/// own, its `@font-face` and `@property` left out.
/// 26: MathML Core's properties (row 20), inherited, at the end of
/// `css.Text`: `math-depth` (`auto-add`, `add()`, an integer; within
/// -32768 to 32767), `math-style` and `math-shift`; `font-size: math`,
/// the parent's size scaled from its `math-depth` to the element's by
/// the scales of the parent's font's MATH table the font hook gives
/// (`css.FontMetrics.script_scale_down` and
/// `script_script_scale_down`, 0.71 a level without them), as Blink
/// works it out. `display: math` and `block math` only on MathML's
/// elements - `inline` and `block` on another's and on a pseudo-element
/// -, and a math box's children blocks. `math-depth` mixed as an
/// integer only between two keyframes that give one, flipped otherwise
/// and in a discrete transition; `font-size: math` in a keyframe
/// flipped, then worked out for the depth mixed. As Blink: an integer
/// mixed to the nearest, a half towards +infinity (-2.5 is -2, as
/// `z-index` and `order` are), an integer written past an i32's range
/// its end, a font's size no more than 10000 pixels. `text-align`'s
/// `-webkit-center`, `-webkit-left` and `-webkit-right`, which 1.25
/// read and left out, kept as their own values (`css.TextAlign`) and
/// inherited so, `match-parent` keeping them - the layout moves the
/// blocks in such a box too (MathML's `mtd`, HTML's `<center>`) -, an
/// HTML `table`'s set back to `start` as Blink's style adjuster does;
/// `-webkit-match-parent` and `-webkit-auto` (`start`) read, as Chrome
/// reads them. `flow-start` and `flow-end` read as `flex-start` and
/// `flex-end`; `anchor-center` a box's own alignment only (not
/// `justify-items`' or `align-items`'), a `safe` or `unsafe` before it
/// read and dropped, as Chrome 158 reads them.
/// 27: `flow-start` and `flow-end` kept as their own values
/// (`css.AlignKind` and `css.AlignContent` gain `flow_start` and
/// `flow_end` at their ends), no longer read as `flex-start` and
/// `flex-end`: Chrome 158's names of those, laid out as they are and
/// written by getComputedStyle for both, a transition running from one
/// to the other. As Chrome 158 reads them: `first baseline` written back
/// as `baseline`, `align-content` (and `place-content`) without
/// `last baseline`, `place-content`'s one value a baseline giving
/// `justify-content` `start`.
/// 28: the legacy flex box's own properties, as Chrome 158 reads them:
/// `-webkit-box-direction`, `-webkit-box-pack`, `-webkit-box-align`,
/// `-webkit-box-flex` and `-webkit-box-ordinal-group` at the end of
/// `css.Layout` (`webkit_box_reverse`, `webkit_box_pack`,
/// `webkit_box_align`, `webkit_box_flex`, `webkit_box_ordinal_group`;
/// `css.Layout.WebkitBoxPack` and `WebkitBoxAlign`) - none inherited, a
/// flex of any sign, an ordinal group from 1 to 4294967295, a
/// calculation rounded and held at 1 -; flipped half way between
/// keyframes, never transitioned, `-webkit-box-orient` too. A
/// `-webkit-box`'s children are not made blocks, and have no automatic
/// least size. Numbers written as Chrome 158 writes them: six
/// significant digits, with an exponent below 0.0001 and from a million
/// (`1e+06`, `1.23457e-05`), within a float's range; an integer all its
/// digits; a colour's as before. Numbers read and written by
/// numeral.library, the same digits as before.
/// 29: numeral.library 1.3 needed - the init refuses an older one:
/// floats read and `%g`'s ties rounded by numeral.library's own
/// NUMERALPF_SINGLE and NUMERALF_TIEEVEN, the same digits as before.
/// Colours made from currentcolor as Chrome 158 has them: light-
/// dark()'s branch of currentcolor is currentcolor; `Colour.made`, the
/// cascade's own number for a computed colour function holding
/// currentcolor (each kept once by its computed value, at most 512 for
/// a cascade - one past them worked out once, `made` 0, an element that
/// inherits it taking it as it is -, past the cascade's restarts, and
/// past its resets only while a transition runs, whose values hold
/// them), worked out again with an element's own `color` where it
/// inherits it, takes it with `inherit` or an animation gives `color`
/// another value; two equal numbers one computed value, and two
/// currentcolors one, so a change of `color` alone starts no
/// transition; `via_current` any colour made from currentcolor, and
/// `Edges.border_three_d` each side's colour worked out with #EEEEEE
/// for currentcolor, as Blink's `BorderSideColor` does; a border's
/// colour an animation or transition shows a colour of its own, never
/// painted as currentcolor; a registered `<color>` keeps currentcolor
/// and the colours made from it as Chrome writes them (`color-mix(in
/// srgb, currentcolor, rgb(255, 0, 0))`). The colour of a long computed
/// value is written in the tables' memory, no longer left in the
/// styles' until a reset.
/// Elements styled faster, every value as before: a style worked out of
/// the same rules, matched in the same places, and of the same
/// parent's, root's and custom properties and container sizes as
/// another's is that one, as Blink's matched properties cache has it
/// (not one with a style attribute or hints, its starting style,
/// transitions or animations, nor one that read `sibling-index()`,
/// `sibling-count()` or a font's measures); a rule passed over by the
/// states its subject asks and its Bloom hashes before it is read; a
/// `:has()`'s selector tried only at an element with the names, ids,
/// classes, attributes and states its subject compound asks. Of an
/// element's custom properties only its own are worked out, the rest
/// its parent's; one that declares a few over its parent's shares the
/// rest, and its group is its parent's with those put in, so a page's
/// thousands at the root are not copied for each element. A `filter`'s
/// colour made from currentcolor is put in a copy, no longer written
/// over a list another element may have.
/// 30: styling on several cores. `CSSA_Workers` (CreateCascadeTagList,
/// ResetCascade): how many tasks may style for a cascade at once,
/// exec's workers taken by PostWork; GatherElement (LVO -160) gathers
/// a walk's elements - `css.Element.order` their place where
/// `flags.ordered` -, and StyleAheadTagList (LVO -164) styles them on
/// the workers before the walk, which answers each by its place, the
/// same style it would have been given, its declarations parsed once;
/// `CSSA_Pseudos` the pseudo-elements styled ahead with each. The
/// cascade's tables shared by the workers, looked up without a lock and
/// added to under one, each on cache lines of its own; one walk for
/// every 256 elements gathered and none below 512, a walk that splits
/// keeping the child with the most below it, ::placeholder,
/// ::file-selector-button, ::details-content and ::backdrop styled
/// ahead only for elements they can be had of; what the workers kept
/// given back at the end of each call, and what was gathered at
/// ResetCascade and RestartCascade. One task styles as before.
/// GrayText #808080 in both schemes, as Chrome 158 has it.
/// font-variant-emoji (`css.Font.variant_emoji`, `css.VariantEmoji`),
/// computed and inherited, set by font-variant and reset by font.
/// CSSA_Workers on StyleAheadTagList fewer for the call, never more
/// than the cascade's; a top element whose children were handed out
/// not walked again; a style or custom-property group made where a
/// name was missed neither shared nor kept; a walk stopped by
/// RestartCascade or ResetCascade at the first element gathered closed
/// too.
/// 31: ::cue and ::cue() for WebVTT cues: the pseudo-element CSSPE_CUE
/// (`css.Pseudo.cue`) and StyleCue (LVO -168) styling a cue's nodes,
/// :past and :future (`ElementState.past`/`.future`), cut to the
/// properties Chrome applies to cues. The gathered elements kept in
/// 64 KiB pieces that RestartCascade gives back to exec, the helpers'
/// stacks taken for each StyleAheadTagList call and their blocks of
/// more than 4 KiB exec's own: with 8 workers a page keeps about what
/// it does with one (+0.4-1.8 MB on q35, was +5-9 MB).
/// 32: Blink's `text-align: -internal-center`, a header cell's, read in
/// a user agent's sheet alone - not in an author's, a `style` attribute
/// or `@supports` -: `center` where the parent's alignment is `start`,
/// else the parent's, as Chrome 158 computes it. `text-align`'s
/// `match-parent` and `justify-all` and `text-align-last`'s
/// `match-parent` no longer read - a declaration of them is dropped -,
/// as Chrome 158 reads neither (its `-webkit-match-parent` is).
/// 33: AttachCueSheets (LVO -172): a WebVTT track's own sheets - its
/// STYLE blocks - attached to the cues of the media element entered
/// last until it is left, cascaded with the page's ::cue and ::cue()
/// rules as Chrome 159 cascades them: where a style attribute's
/// declarations stand - over the page's rules of any layer and
/// specificity, under the page's !important but for their own -, in no
/// layer, @media, @supports and @container asked, rules under @scope and
/// @starting-style left out, what is before ::cue matched against an
/// element of no name outside the tree; StyleOver of CSSPE_CUE over the
/// element's own style after StyleAheadTagList a style (1.31 and 1.32
/// answered null). `zoom` applied as Chrome 159 applies it: each
/// element's lengths worked out unzoomed and multiplied by its effective
/// zoom, its `zoom` times its parent's - fonts, line heights, borders
/// (snapped zoomed), margins, paddings, sizes, insets, gaps, transforms,
/// shadows, filters, backgrounds, masks, shapes, grid tracks, columns,
/// text spacing -, `rem`/`rlh` of the root unzoomed, viewport units
/// zoomed, container queries and units in CSS pixels, `zoom: 0` and
/// `normal` as 1, an SVG element in an `<svg>` in user units; `lh` in
/// `line-height` the parent's line height; `-webkit-border-radius` and
/// the -webkit- corner longhands read.
/// 34: CSS Multi-column Layout 2's `column-height` and `column-wrap`
/// (`css.Columns.height_auto`, `height`, `wrap`, `css.ColumnWrap`), the
/// `columns` shorthand's `/ <'column-height'>` resetting `column-wrap`,
/// as Chrome 159 reads them; `column-height` zoomed.
/// 35: the initial font-family named `-webkit-standard` (the generic
/// serif) as Chrome 159 names it; `display` no longer takes ruby-base,
/// ruby-base-container or ruby-text-container, as Chrome 159 reads
/// neither.
/// 36: `ruby-overhang` (auto | spaces; `none` read as `spaces`, as
/// Chrome 159 reads it); `FontMetrics.line_spacing`, the face's normal
/// line, and `lh`/`rlh` from it where line-height is normal.
/// 37: `text-spacing-trim` (normal, space-all, space-first, trim-start,
/// parsed as Chrome 159 parses it, which refuses auto, trim-both and
/// trim-all); `FontMetrics.script`, the script of the element's language
/// (its lang, the inherited one or CSSA_Language), for font hooks of 37
/// on; `Box.effective_zoom`.
/// 38: `Font.script`, the script of the element's language as
/// `FontMetrics.script` has it, so a font is opened in its element's
/// language; styles shared only within one script (elements of one style
/// under different `lang` took the first one's font units).
/// 39: `text-justify` (CSS Text 3), inherited, in `Text.text_justify`:
/// auto, none, inter-word, inter-character, and distribute computed as
/// inter-character, as Chrome 159.
/// 40: `glyph-orientation-vertical` is no property any more, as in
/// Chrome 159 (`CSS.supports` false for every value; passed over in
/// sheets, `style=` and SVG attributes); 1.2 to 1.39 read it as
/// `text-orientation` (E25).
/// 41: counter styles as Chrome 159 has them: `@counter-style` rules read
/// and resolved (system, symbols, additive-symbols, negative, prefix,
/// suffix, range, pad, fallback, speak-as as written, extends), Blink's
/// predefined styles, `symbols()` in list-style-type and in
/// counter()/counters(), all written back as Chrome writes them; the new
/// call `CounterStyle` (LVO -176) answers a style by name: its
/// `css.CounterSystem` - with `hebrew` to 999999 and
/// `lower_armenian`/`upper_armenian` to 99999999 by Blink's algorithms -
/// and `css.CounterStyle.symbol_marker` for `disc`, `circle`, `square`,
/// the disclosure triangles and a rule that extends a triangle, as Chrome
/// 159 paints them; counter() and counters() read a counter named `none`.
/// text-box-trim, text-box-edge and the text-box shorthand, and
/// baseline-source, read, computed and written back as Chrome 159 has them
/// (`css.Text.text_box_edge`, `css.Layout.text_box_trim` and
/// `baseline_source`, each group 8 bytes longer): an edge alone trims both
/// ends, `text text` is `text`. `break-before`/`break-after` no longer
/// read `always`, `all`, `region` or `avoid-region`, nor `break-inside`
/// `avoid-region`, as Chrome 159 reads none of them (`page-break-*:
/// always` is still `page`).
/// 42: initial-letter read, computed and written back as Chrome 159
/// has it (`css.InitialLetter`, `css.Layout.initial_letter`, the
/// layout group 12 bytes longer): `normal`, or a number from 1 with an
/// integer from 1, `drop` or `raise` in either order, the keyword
/// written after the number, a sink not given or `drop` the size's
/// whole part, `raise` 1, one given as a number kept so (`.given`: `3
/// 3` written back as `3 3`); not inherited, kept on a
/// `::first-letter`. Anchor positioning as Chrome 159 reads, computes
/// and writes it back: anchor-name, position-anchor, anchor-scope,
/// position-area, position-visibility (`anchor-valid` in
/// `css.PositionVisibility.anchor_valid`), position-try-fallbacks,
/// position-try-order and the position-try shorthand, container-type
/// anchored; anchor() and anchor-size() in insets, sizes and margins
/// kept as expressions the layout works out through the new call
/// `CalcValueWith` (LVO -180); @position-try rules, a fallback's style
/// by the new call `StylePositionTry` (LVO -184), above the author's
/// normal declarations, its try tactics flipping insets, margins,
/// sizes, self-alignment, areas and anchor sides. `clip` read,
/// computed and written back as Chrome 159 has it (`css.ClipRect`,
/// `css.Effects.clip` at its end). Gap decorations (`css.Gaps`,
/// `css.Style.gaps`): column-rule-*, row-rule-* and rule-* as lists
/// with `repeat()` (an integer, or one `auto`), their shorthands,
/// rule-break, the cap and junction insets with overlap-join,
/// rule-visibility-items and rule-overlap, zoomed; column-rule-width,
/// -style and -color are lists now, their first values still in
/// `css.Columns`. Each gap rule longhand interpolated on its own, item
/// by item, lists of other lengths and repeat(auto, ...) mixed as
/// Chrome 159 mixes them; border, outline and rule widths interpolated
/// to whole pixels. `-webkit-` aliases count in will-change; a style
/// attribute's declaration list drops braces as Blink does. The style
/// builder made in place (a style's deepest frame 7 KB less).
/// 43: as Chrome 159 reads, computes and writes them back:
/// `text-decoration-inset` (`css.DecorationInset`,
/// `css.Box.text_decoration_inset`; `auto`, one or two lengths or
/// percentages, two equal ends written as one); `margin-trim`
/// (`css.MarginTrim`, `css.Layout.margin_trim`; block, block-start,
/// block-end, both written `block`); the corner shapes
/// (`css.Edges.corner_shape`: corner-*-shape physical and logical
/// longhands, corner-shape and its side shorthands, keywords computed
/// to superellipse(K) - round 1, squircle 2, bevel 0, scoop -1, square
/// +infinity, notch -infinity); `border-shape` (`css.BorderShape`, one
/// or two basic shapes on their boxes) and `background-clip:
/// border-area` (`css.BackgroundClip.border_area`, also through the
/// background shorthand); `flex-wrap: balance` and `flex-line-count`;
/// `text-autospace` (`css.TextAutospace`, initial no-autospace as in
/// Chrome 159) and `text-fit` (`css.TextFit`, flipped half way when
/// interpolated); none of them inherited but text-autospace. polygon()
/// with as many points as are written (128 before); shape()'s second
/// control point only after a `/`. Interpolation: colours mixed in
/// sRGB written as rgb(); path() mixed number by number where the
/// commands pair up; a shape's points mixed as x and y pairs (half of
/// them before); basic shapes with `round` or `at` on one side mixed
/// with the other's defaults; a length and percentage whose length
/// comes to nothing written as the percentage; a composed list's room
/// off the stack (no frame over 4 KB).
/// 44: Chrome 159's `-webkit-` aliases (89, as its alias table);
/// -webkit-linear/radial/repeating gradients with legacy angles and
/// sides, -webkit-gradient() and -webkit-cross-fade() as pictures;
/// ::-webkit-* pseudo-elements (scrollbar parts with their
/// pseudo-classes, placeholder and file-selector-button by their old
/// names), :-webkit-any(), :-webkit-any-link, :-webkit-full-screen;
/// @supports at-rule(); `-webkit-text-security` (`css.TextSecurity`,
/// `css.Text.text_security`), `-webkit-box-reflect` (`css.BoxReflect`,
/// `css.Effects.box_reflect`), `half-border-box`
/// (`css.GeometryBox.half_border_box`), `background-clip: border-area
/// text` (`css.BackgroundClip.border_area_text`), the quirks-mode
/// margins (`__qem` in the user agent's sheet,
/// `css.Layout.margin_quirk`) and `-internal-quirk-inherit` there (a
/// table's colour as the body's in quirks mode); overflow-inline and
/// overflow-block; the `-webkit-link` and `-webkit-activelink`
/// colours. As Chrome 159 rejects them: invalid path data, a calc()
/// zero angle, an image-set in an image-set, steps(calc(n), jump-none)
/// with n under 2, progress() of squared units, device-cmyk(),
/// color(--x), display run-in, view-transition-name auto,
/// white-space-collapse discard/preserve-spaces, user-select contain,
/// appearance base, two-value text-overflow, `caret`, font-synthesis
/// position. The cascade's style builders kept off the stack (a
/// style's deepest frame 9 KB -> 0.9 KB).
/// 45: `frame-sizing` (auto | content-width | content-height |
/// content-block-size | content-inline-size; `css.FrameSizing`,
/// `css.Layout.frame_sizing`); `-webkit-cross-fade()` keeps both
/// pictures and the amount, clamped to 0..1
/// (`css.ImageKind.cross_fade`, `Image.crossFade`, `css.CrossFade`).
/// 46: calc percentages in conic gradients; percentages inside
/// min/max/clamp in lengths wait for their basis, which may be
/// negative.
/// 47: object-view-box read: none, inset(), xywh() and rect() computed
/// to insets, filling css.Effects.object_view_box, its insets and
/// round radii zoomed with the element and its round kept in the
/// computed value, as Chrome 159 has them; ::picker(select),
/// ::picker-icon, ::checkmark and ::permission-icon parsed and styled
/// (StylePseudo), also after ::slotted(), the UA-only
/// :-internal-base-select worked out in a second cascade of a select
/// whose appearance is base-select; typed attr() outside content
/// (type(), raw-string, units, fallback, invalid at computed-value
/// time), also in custom properties, resolved on the element that
/// declares them, such styles and custom maps not shared or kept, so a
/// changed attribute is read again on restyle; ::scroll-marker,
/// ::scroll-marker-group, ::scroll-button() (four logical values, the
/// physical names and *, :disabled/:enabled), ::column::scroll-marker,
/// :target-current (:target-before/:target-after parsed, never
/// matching), the scroll-marker-group and scroll-target-group
/// properties, StylePseudo for them; :focus, :focus-visible, :hover
/// and :active after ::scroll-marker, ::column::scroll-marker and
/// ::scroll-button(), the part of the selector before the
/// pseudo-element matching the element's own states.
/// 48: ::before::marker and ::after::marker (CSSPE_BEFORE_MARKER,
/// CSSPE_AFTER_MARKER) through StylePseudo, inheriting from the
/// ::before/::after style. ElementState.visited: a visited link
/// matches :visited and not :link and takes from those rules only the
/// colour properties, each the visited RGB with the unvisited alpha (a
/// list of gap-rule colours becomes currentcolor, a visited
/// transparent background the unvisited one, inherit the parent's
/// unvisited colour, gradient currentcolor stops the visited colour,
/// currentcolor kept through the merge so what is inside a link is
/// drawn in its own colour), custom properties set by :visited rules
/// ignored; ::before and ::after get their own visited pass; :visited
/// is given up past a sibling combinator and past a link further left,
/// where :link matches every link, and :has never sees it, as Blink;
/// the visited pass shares styles and matches once per element. A
/// compound beside an ancestor is no longer hashed with the ancestors,
/// so .q + div .t matches.
/// 49: SVG 2's geometry properties x, y, cx, cy, r, rx, ry (auto too)
/// and d (path() or none) in css.Shape (rx_auto, ry_auto), not
/// inherited, the elements' attributes their presentation hints (an
/// attribute's d up to its first error, a negative radius its initial
/// value); percentages kept for the SVG viewport; d computed absolute;
/// interpolated, d's arc flags and rx/ry between auto and a length
/// flipping half way, as Chrome 159. The scroll bar's parts as Chrome
/// 159 styles them: ::-webkit-scrollbar, -button, -track,
/// -track-piece, -thumb, -corner and ::-webkit-resizer
/// (CSSPE_WEBKIT_SCROLLBAR .. CSSPE_WEBKIT_RESIZER, 26-32, past
/// CSSA_Pseudos' mask) through StylePseudo, each matched with the
/// states the caller sets in ElementState (bar_horizontal ..
/// bar_corner_present) for :horizontal .. :corner-present, with hover,
/// active, enabled and disabled, the selector before the
/// pseudo-element matching the element's own states; only :hover,
/// :active, :enabled, :disabled, :not() and :is() allowed after a
/// part, an invalid item of :is()/:where() there dropped; null for a
/// part no page or user rule names, and for every part of an element
/// whose scrollbar-width or scrollbar-color is not auto. Filter.base
/// and Box.clip_path_base: the sheet's address that their url() is
/// read against. The background-size and mask-size lists, the copy of
/// long lists and the mixing of basic shapes no longer take more than
/// 4 KB of the caller's stack.
pub const LIBRARY_REVISION = 49;
const BUILD_DATE = "27.12.2026";
pub const LIBRARY_VERSION_STRING =
    "\x00$VER: " ++ LIBRARY_NAME ++ " " ++
    std.fmt.comptimePrint("{d}.{d}", .{ LIBRARY_VERSION, LIBRARY_REVISION }) ++
    " (" ++ BUILD_DATE ++ ")\r\n";

fn init(lib: *exec.Library, seg_list: ?*anyopaque, sys_base: *ExecBase) callconv(.c) ?*exec.Library {
    const cb = _base.cssBase(lib);
    if (numeral.through_library) numeral.base = numeral.usableBase(sys_base, sys_base.OpenLibrary(sdk.numeral.NUMERALNAME, 1) orelse return null) orelse return null;
    const header = lib.*;
    cb.* = .{ .lib = header, .sys_base = sys_base, .seg_list = seg_list };
    lib.revision = LIBRARY_REVISION;
    return lib;
}

/// The first opener opens utility.library as well.
fn open(lib: *exec.Library) callconv(.c) ?*exec.Library {
    const cb = _base.cssBase(lib);
    if (lib.open_cnt == 0) {
        const util_lib = cb.sys_base.OpenLibrary(sdk.utility.UTILITYNAME, 1) orelse return null;
        cb.utility_base = @ptrCast(util_lib);
    }
    lib.open_cnt += 1;
    lib.flags &= ~exec.LIBF_DELEXP;
    return lib;
}

/// The last closer closes utility.library again, and gives back the
/// stack the library reads on: with no opener left, no call runs on it.
fn close(lib: *exec.Library) callconv(.c) ?*anyopaque {
    const cb = _base.cssBase(lib);
    if (lib.open_cnt != 0) lib.open_cnt -= 1;
    if (lib.open_cnt != 0) return null;
    if (cb.utility_base) |ub| cb.sys_base.CloseLibrary(@ptrCast(@alignCast(ub)));
    cb.utility_base = null;
    if (cb.read_stack) |stack| cb.sys_base.FreeVec(stack);
    cb.read_stack = null;
    // A delayed expunge is CloseLibrary's, once this has answered.
    return null;
}

fn expunge(lib: *exec.Library) callconv(.c) ?*anyopaque {
    if (lib.open_cnt != 0) {
        lib.flags |= exec.LIBF_DELEXP;
        return null;
    }
    const cb = _base.cssBase(lib);
    const sys = cb.sys_base;
    const seg_list = cb.seg_list;
    if (numeral.base) |nb| sys.CloseLibrary(nb.lib());
    numeral.base = null;
    sys.DetachLibrary(lib);
    const start: *anyopaque = @ptrFromInt(@intFromPtr(lib) - lib.neg_size);
    sys.FreeMem(start, @as(usize, lib.neg_size) + lib.pos_size);
    return seg_list;
}

pub const openCSS = open;
pub const closeCSS = close;
pub const expungeCSS = expunge;

const init_table = exec.InitTable{
    .data_size = @sizeOf(CSSBase),
    .vectors = &css_lvo.vectors,
    .vector_count = css_lvo.vectors.len,
    .init = &init,
};

pub export const css_library_tag: exec.Resident linksection(".resident") = .{
    .match_tag = &css_library_tag,
    .flags = exec.RTF_AUTOINIT,
    .version = LIBRARY_VERSION,
    .type = .library,
    .pri = 0,
    .name = LIBRARY_NAME,
    .id_string = LIBRARY_VERSION_STRING[1..], // past the NUL: a C string
    .init = &init_table,
};
