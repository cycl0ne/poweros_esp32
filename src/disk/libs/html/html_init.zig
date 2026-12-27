// SPDX-License-Identifier: MIT
//! html.library's ROM tag, its init and its Expunge. Open and Close are
//! exec's standard ones: every opener shares the one base. The init
//! opens numeral.library, which the pages' numbers are written and read
//! with (`numeral`, numeral's `numbers.zig`), and the Expunge closes it.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const html = sdk.html;
const ExecBase = sdk.interface.exec.ExecBase;
const _base = @import("html_base.zig");
const HTMLBase = _base.HTMLBase;
const html_lvo = @import("html_lvo.zig");
const numeral = @import("numeral");

pub const LIBRARY_NAME = html.HTMLNAME;
pub const LIBRARY_VERSION = 1;
/// 54: a box positioned absolutely between two insets down put by its
/// own `align-self` as Chrome 158 puts it, as its `justify-self` puts
/// it across: `normal` (`auto`, whatever the parent's `align-items`) as
/// CSS 2 has it, any other value but `stretch` an `auto` height as its
/// content asks; `stretch` alone stretching a picture - its width of
/// its ratio -, a table and an aspect-ratio box, whose `auto` height is
/// else of its width; moved back into the room its insets leave and its
/// containing block unless `unsafe`, at that block's start where `safe`;
/// past the sides a containing block that scrolls lets what it holds
/// run past - its end sides by its writing mode and direction, a flex
/// container's start side along a reversed main axis and across lines
/// wrapped in reverse - and the initial one's end sides, not the
/// viewport's; no room where the insets leave less, the end side's
/// giving way. Both ways too for a box placed across
/// frames, by its containing block's sides; `self-start` and `self-end`
/// by the box's own sides, an orthogonal box's too. `flow-start` and
/// `flow-end` (css.library 1.27) laid out as `flex-start` and
/// `flex-end`, as Chrome 158 lays them out: in flex boxes along and
/// across - reversed, wrapped in reverse, and a box positioned
/// absolutely there at its static position -, in grids' tracks and
/// items, and by blocks' `justify-self` and `justify-items`.
/// `align-content` on block containers as Chrome 158 has it: their
/// content moved down as a whole - lines, blocks, floats, the static
/// positions of boxes positioned absolutely, baselines, a multi-column
/// container's columns - by `center`, `end`, `flex-end`, `flow-end`,
/// `space-around` and `space-evenly` as `center`, the rest at the start;
/// safe unless `unsafe`, a scroller's overflow the less for it; any value
/// but `normal` a formatting context of its own - a pseudo-element's
/// block and a details element's content too; a table cell's
/// `vertical-align` given way to it; not a button's. A fieldset's
/// rendered legend in its block-start border, its content below - across
/// by its `auto` margins, its `text-align` and `align` -, not cut off by
/// the fieldset's overflow, the border drawn around where it stands,
/// not where it is positioned relatively; where the fieldset has
/// columns, in its border, not in the first column; what is positioned
/// absolutely in the fieldset in its padding box below the legend, what
/// is in the legend in the fieldset's; a fieldset with one a formatting
/// context of its own.
/// 55: `display: -webkit-box` as Chrome 158 lays it out, by its own
/// properties (css.library 1.28): reversed by `-webkit-box-direction`,
/// packed by `-webkit-box-pack` (`justify` as `space-between`), its
/// items placed across by `-webkit-box-align` (`baseline` the start in
/// a column), neither safe; in the order of `-webkit-box-ordinal-group`
/// taken as an i32, grown and shrunk by `-webkit-box-flex`, a negative
/// one none; without an automatic least size; one whose `flex-basis`
/// and width are `auto` based on its fit-content width. `order`,
/// `flex-grow`, `flex-shrink`, `flex-direction`, `flex-wrap`,
/// `justify-content`, `align-items`, `align-self` and `align-content`
/// count for nothing there, gaps and `auto` margins do. Its children
/// are not made blocks: a run of its inline-level ones - with the
/// anonymous tables of table parts and a block that splits an inline
/// box - one anonymous item, which flexes not; a float an item. A box
/// positioned absolutely there at its static position by the box's
/// pack and align. A flex box's scroll origin where its content
/// starts, as Chrome 158 puts it: at its right for `row-reverse`, a
/// column's `wrap-reverse` and a reversed `-webkit-box` - a
/// `row-reverse` right to left at its left -, at its bottom for
/// `column-reverse`, a row's `wrap-reverse` and a reversed vertical
/// `-webkit-box`; scrolled there at first, what it holds past that side
/// as far as one may scroll, past the other side nowhere. Where one
/// scrolled it, kept as far from that origin as Chrome 158 keeps it
/// when what it holds grows or shrinks - from its bottom too -, held
/// in by how far it may be scrolled then.
/// Every fieldset a formatting context of its own, as Chrome 158 has
/// it, with a rendered legend or without; its `display` as Chrome maps
/// it: an inline-level one an inline block, a table, a part of one, a
/// list item (no marker, no count) and the rest a block formatting
/// context, `contents` its children. Flex and grid fieldsets' rendered
/// legends no items: the anonymous box below the legend the container,
/// its heights and its least and greatest less the legend's, at least
/// as wide as the legend. A scrolling fieldset's anonymous box below
/// its legend scrolled: its scroll bars there, its scroll sizes its
/// own, the legend not in them, the legend as wide as the fieldset's
/// content box whatever the bars; its inline margins kept where it
/// scrolls at its least width. Fieldsets and other formatting contexts
/// of their own broken across columns as Chrome 158 breaks them -
/// `display: flow-root`, `overflow: clip` and paint containment too; a
/// scroller, an orthogonal flow and a fieldset's rendered legend whole
/// -, a break between the legend and the content below it taken only
/// where there is no other. What is at a point found within the
/// stacking contexts it is painted in as well as its own chain, as
/// Chrome 158 finds it: what a sticky box with a `z-index` holds - in
/// boxes positioned in it, as GitHub's header over a file holds its Raw
/// button - found where the box is held, not where it would be unstuck;
/// likewise within a stacking context's clips, scrolling and `fixed`.
/// Borders, outlines, column rules and collapsed table borders in
/// double, groove, ridge, inset and outset drawn as Chrome 158 draws
/// them: Blink's shades and bands, its side painter with mitres and
/// alpha groups for borders, currentcolor in a 3D style as #EEEEEE
/// outside tables; collapsed borders' joints, paint order and right-to-
/// left start sides as Blink's, inset and outset collapsed as ridge and
/// groove; corners of no radius beside rounded ones square; hr's color
/// attribute as Chrome maps it.
/// A fieldset's rendered legend blockified as Chrome makes it - a
/// table's or a ruby's part, an inline box, an inline flex box, grid or
/// list item a block - and painted in its fieldset's phases, its
/// background under what follows it; columns a legend is higher than:
/// the legend shown whole past the column, the next beginning below it,
/// what is positioned absolutely in them broken by the columns' height
/// alone (css-break/fieldset-004, -009); a scroll container laid out
/// again at its scroll origin until the page puts back where it was
/// scrolled. Dashes and dots laid as Blink lays them (square sides,
/// outlines, collapsed table edges, column rules); dots shaped as Skia
/// draws them; hard miters cut as Blink's clipped sides; vertical
/// tables positioned absolutely sized in the room below their top.
/// Numbers read and written by numeral.library - number fields, a
/// range's value and steps, srcset densities, shape-outside paths,
/// inline SVG's styles, the monospace share - the same digits as
/// before; a number field's value as ECMAScript's ToString (an exponent
/// below 1e-6 and from 1e21, no sign on a zero). A box's least and
/// greatest widths kept for the layout (`Box.sizes`, as Blink keeps its
/// MinMaxSizes), not measured again at each flex box around it:
/// GitHub's esp32 page laid out in 40% of the time (491 -> 193 ms on
/// the host, again 225 -> 76).
/// Layout and paint saturate where 1.55's paths meet a page's far end:
/// multicol paint and hit, lines' least and greatest widths, scroll
/// bars below a fieldset's legend, borders' and outlines' effect items,
/// the lines of a block at a saturated top; DrawPage culls items there
/// without overflowing. Collapsed borders painted in Blink's order
/// without a list sorted at each paint. Inline SVG's numbers written
/// whole however long they are (a matrix of six tiny floats was
/// dropped).
/// 56: numeral.library 1.3 needed - the init refuses an older one:
/// floats read and written by its NUMERALPF_SINGLE and NUMERALF_SINGLE,
/// the same digits as before; MathML's length attributes read by
/// numeral.library.
/// A border of `inset`, `outset`, `groove` or `ridge` in currentcolor
/// or a colour made from it shaded from css.library's `border_three_d`
/// (#EEEEEE put in for currentcolor), as Chrome 158 paints it outside
/// tables, not for outlines, column rules or animated colours; that
/// colour turned with the sides in vertical writing, and only repainted
/// on a restyle.
/// Blocks that begin a formatting context of their own - flow roots,
/// scroll containers and overflow: clip, tables, fieldsets, multi-
/// column, flex and grid containers, buttons and fields as blocks -
/// painted in their stacking context's phases as Chrome 158 paints
/// them: their backgrounds and scroll bars with the blocks', their
/// lines over all of them, their outlines with the others' over all,
/// within their clips; flex, grid and -webkit-box items, inline blocks
/// and floats painted whole. A table's outline round its captions, a
/// cell's drawn. What is at a point found in Chrome's order: scroll
/// bars and lines first - a line box from where what is on it begins to
/// where it ends, a later block's before an earlier one's inline block
/// -, then the floats, then the blocks' backgrounds, the later first; a
/// scroll corner with its box's background; no resizer on ::before and
/// ::after.
/// Columns break what Chrome 158 breaks: floats (pushed whole where
/// they may not break, unless at a column's top), flex containers (each
/// row of items broken on its own, column flex boxes as blocks), grids
/// (rows of items, rows given as lengths not grown, an item stretched
/// over its area keeping that height unless what it holds reaches past
/// its row) and tables (rows as units, thead and tfoot not repeated); a
/// margin at a break cut off; a box broken before its block-end border
/// and padding ends where its content does, those alone in the next
/// column (a last resort, never while balancing); box-decoration-break:
/// clone draws them on every piece. A broken box's
/// getBoundingClientRect joins its pieces as Chrome's does, hit testing
/// finds them in their columns, and what is positioned absolutely in
/// columns higher than the rest is found and measured where it is
/// painted (css-break 277 -> 531 reftests).
/// An `<img>` whose picture cannot be had shown as Chrome 158 shows it:
/// the icon of a broken picture (Chromium's) and its alt text - its
/// title for want of one - in a box of their own on the line; given a
/// size and saying nothing, a frame of that size with a light grey
/// border and the icon, neither under 18 pixels; nothing where it names
/// a picture and its alt is empty; naming none and saying nothing, a
/// light grey line a pixel wide inside it; an `<input type=image>` the
/// same, with its alt, its value or "Submit". An `<img>` monolithic in
/// columns, whatever it shows; what a block that clones its decorations
/// holds broken across columns between them, as Chrome 158 breaks it.
/// An inline block's baseline its last line's where what it holds clips
/// its overflow, the bottom of a scroll container in it where that is
/// last, none of an orthogonal flow's, and a clamped block's that of
/// the last line it keeps, as Blink has them.
/// `-webkit-line-clamp` as Chrome 158 clamps, Blink's legacy line
/// clamp: the block holding the line it clamps at, and each block it is
/// in up to the one clamping, end there - their end padding and border
/// kept, no margin at their end -, that line ending with the ellipsis
/// where anything in the flow follows it, else nothing clamped; the
/// lines and blocks after it laid out where they follow, drawn, found
/// and measured, and scrolled to past the clamping block's end; a block
/// in the flow laid out after it ending after its first line or block,
/// floats and flow roots not counted (`line-clamp` still hides them as
/// CSS Overflow 4 has it).
/// A multi-column container's breaks sorted stably in O(n log n), and
/// kept across its columns where the flow was pushed down alike rather
/// than gathered again for each column; balanced columns of boxes side
/// by side laid out again the higher where they came out in more
/// columns than there are, as Blink stretches them; a box broken across
/// columns laid out afresh when it is laid out again, not pushed down
/// twice. Outlines of nested boxes drawn within their clips once each.
/// Boxes and pictures of huge sizes laid out, painted and found without
/// overflowing.
/// The ellipsis a line ends with - a clamp's, `text-overflow`'s - one
/// of the rectangles of what it is put after, as Chrome 158 measures it
/// in NodeBox: a `<br>`'s, which has no box but that, and those of the
/// inline elements around it with no background, border, padding,
/// margin, outline or position of their own; a clamp's put where that
/// ends, as Blink places it - after the `<br>` past the inline boxes
/// ended before it, else after the last text, over an inline box's end
/// padding -; the lines a `line-clamp` hides none of an element's box.
/// 57: a large page styled on every core: its elements gathered first
/// and styled ahead on css.library 1.30's workers (`CSSA_Workers` =
/// exec's `CoreCount`, GatherElement, StyleAheadTagList), the walk that
/// makes boxes answering each by its place with its declarations parsed
/// once, and restyles of as many elements likewise; what was styled
/// ahead given back once answered. No frame past 8 KB on the caller's
/// stack from sorting or damage any more: the engine's sorts go through
/// one stable merge sort in the page's memory or sort in place,
/// `damage.ofBoxes` keeps what it finds in the page's memory, and an
/// offset path's outline is built in place, which halves the deepest
/// repaint (74 KB of stack to 38 KB).
/// Disabled form controls greyed as Chrome 158 greys them (Blink's
/// `:disabled` rules in the UA sheet, Chrome's own disabled colours for
/// fields, buttons, checkboxes, radios and ranges); checkboxes, radio
/// buttons and ranges drawn as Chrome 158 draws them, in the light
/// scheme's colours and the dark's, with Skia's hairlines, an 8-pixel
/// track over the border box, a range's tick marks for its
/// `<datalist>`, a checkbox's padding and border and a drawn field's
/// background and border left out. Balanced columns guessed and
/// stretched as Blink does with trailing margins and placed on the
/// nearest 64th; tables broken across columns as Chrome breaks them:
/// collapsed borders halved at each break, padding breaks as a last
/// resort, the foot after the last row and not repeated, cells of a
/// broken row at their tops, cells spanning a break broken, and a row
/// after a rowspan that crosses a break broken before it.
/// A piece of text measured and drawn with the letters of its word
/// around it that Blink shapes in one run with it
/// (`Fragment.around_before`/`around_after`, graphics.library 0.68's
/// RPTAG_TextContext), so kerning, ligatures and joined forms carry
/// across an inline box's edge; zero width joiners where that cannot
/// be - a line end, a hyphen, ::first-letter -, never across a forced
/// break or an isolate. A line of line-height: normal as high as the
/// fallback fonts its text is drawn in ask, as Blink counts them.
/// font-variant-emoji's U+FE0E/U+FE0F put behind emoji that have none.
/// A checkbox or radio button the system draws styled without padding
/// or border, as Blink's AdjustCheckboxStyle resets them, and restyled
/// in that style; a gathering the cascade takes nothing of begun again;
/// every clip, layer and mask asked of vector.library popped even
/// where it was not pushed; text-stroke shaped with the text around it
/// and joined as the fill is; the fallback fonts a text finds kept per
/// face; graphics.library 0.68's RPTAG_InkOverflow set while DrawPage
/// draws, so a kasra or a fallback's taller glyph is drawn whole.
/// 58: a page's films and sounds played (HPA_Media): `<video>` and
/// `<audio>` fetched through the hook and made by datatypes.library from
/// memory, a film drawn by its object (DrawDTObjectA with VDTA_Fill)
/// where object-fit places it, Chrome 158's controls painted and worked
/// by presses, drags, keys and :hover and paced by AnimatePage, moves
/// to the time itself; `<audio>` without controls hidden and 300x54
/// with them, :paused and :playing matched, a video with controls and
/// no picture grey. WebVTT text tracks: a `<track>`'s file read as the
/// standard reads it (its STYLE blocks as Chrome finds them), its cues
/// laid out over the video as Chrome 158 lays them out - snapped to
/// lines or not, vertical, with ruby, lifted over the controls, several
/// tracks at once - and styled by the page's ::cue rules through
/// css.library 1.31's StyleCue and by the file's own; `<track
/// default>`; a video's width and height attributes its size; an
/// overline above the text's top as Blink draws it.
/// 59: SVG's `<foreignObject>` laid out and drawn as Chrome does it:
/// its HTML and MathML a block flow root of its width and height in
/// user units, placed through its svg's viewBox, preserveAspectRatio,
/// transforms and nested viewports, painted in document order between
/// the svg's graphics with their opacity and blending, hit and measured
/// (NodeBox, as getBoundingClientRect) through those transforms and CSS
/// ones; `switch` with requiredExtensions and systemLanguage held
/// against the user's languages; a page whose root is SVG's `svg` lays
/// no ground; a page without HPA_Fetch still makes its `data:` pictures,
/// so svg.datatype 1.18 hands a file's foreignObjects to it.
/// 60: a film just had waits for its first picture as one moved waits
/// for the picture of its new place, so a page laid out before the
/// player puts it up draws it as it comes instead of showing the box
/// empty until it is played.
/// 61: SVG's clip-path, mask and filter by address on a foreignObject
/// or on a g or svg around one reach what it holds as Chrome applies
/// them - the group drawn through a coverage of the svg's own drawing,
/// an SVG <filter> run as the page's filter primitives in the element's
/// user space, a foreignObject's view-box the svg's viewport -, and SVG
/// graphics drawn after a foreignObject hide it from the pointer, hit
/// testing, :hover and the cursor following paint order. An `<svg>`
/// that draws foreignObjects styled again as any element is, painted
/// again where only what is drawn changes; RevealNode, the focus
/// scrolled into view, view timelines and presses taken through the
/// transforms a box is drawn with and the places of foreignObjects, as
/// Chrome 158 has them; a view timeline of a box that cannot be
/// scrolled active. A `th`'s centring the system sheet's `text-align:
/// -internal-center` rather than a hint, and `li` saying
/// `-webkit-match-parent` as Chrome's sheet does; an inline `<svg>`
/// without a `viewBox` drawn a unit a pixel at whatever size its box
/// is, its natural size and ratio its own `width` and `height`; a
/// `<switch>` reading only the conditions of the elements that have
/// them. A video's WebVTT cues shown only once it is played or moved; a
/// track's STYLE rules over the page's in one box, matched against an
/// element of no name outside the tree; a `<lang>` span's language its
/// `lang`; a cue with ruby stepped by its first line without the
/// annotations; a media fragment's `#t=` start and end kept as Chrome
/// keeps them, the film fetched without its fragment. Columns broken as
/// Chrome 158 breaks them at a margin below zero between blocks, at
/// break-before/break-after avoid joined at a box's edges and a row's
/// items, at breaks orphans and widows avoid and breaks forced inside
/// grid items, flex items and cells, for a float pushed whole for its
/// block-end margin, a row group ending with its last row, a block's
/// given height without the spanners it holds, a multi-column
/// container's height within min-height and max-height, and no overflow
/// for table rows and row groups, a broken row of side-by-side boxes
/// gathered again alone (2,000 flex items in columns 3.5 times faster).
/// The display list's layers read into room kept in the page, and
/// DrawPage's line text, stroked text and backdrop and an
/// `offset-path`'s outline split into frames of their own, so a
/// program's 32 KB stack holds them.
/// 62: PointPage (LVO -200): the pointer told the page, a film's and a
/// sound's controls drawn under it as Chrome 159 draws them - a button's
/// circle, the timeline's thumb, the volume slider opened beside the mute
/// button, a press or drag on it setting the volume -, only what changed
/// drawn again; a press on a film in a scrolled box taken where it is
/// drawn. A track's STYLE rules cascaded through css.library 1.33's
/// AttachCueSheets, the page's !important over the track's normal rules
/// as in Chrome (passed over with css.library 1.32 or older). A
/// transformed box - a CSS transform, a foreignObject under its svg's
/// viewBox - drawn at the scale its transform shows it at: its text
/// through its font opened again at that size, edges, pictures, films,
/// gradients and shadows drawn that large, the layer laid down through
/// its transform times 1/scale. `zoom` laid out and drawn as Chrome 159
/// does: pictures', canvases' and fields' natural sizes, backgrounds,
/// masks, border images and list markers zoomed, an inline svg's user
/// units scaled with its foreignObjects; a picture drawn once along a
/// side snapped to whole pixels there; an outside list marker's picture
/// raising the item's first line. Ruby annotations as high as the em
/// boxes of their text whatever their line-height, with the system
/// sheet's `rt { line-height: normal }` as Chrome's; emphasis marks past
/// the em box of their text by the mark font's em box; the marks' font
/// and made small capitals at half and seven tenths of the size rounded
/// to a pixel, as Blink makes them; U+2028 and U+2029 drawn as the
/// font's space, a carriage return and a form feed left out where spaces
/// are kept. The pointer on an inline `<svg>` finds the graphic under it
/// as Chrome 159 does - by fill and stroke as `pointer-events` says,
/// clipped as drawn -, so `:hover`, `cursor` and SVG `<a>` links (XLink
/// `href` too) work on it; an inline svg's elements' CSS animations run;
/// the pictures an svg's restyles and frames write given back once
/// nothing holds them; the ids an svg's references are found by indexed.
/// Columns as Chrome 159 breaks them: a margin at a column's end
/// truncated; absolutely positioned boxes whose containing block is in
/// the flow broken across the columns, one positioned against the
/// container or monolithic left whole; a multi-column container in
/// another's flow laid out again in rows there; a grid item stretched
/// again to a row grown by what is pushed in it; a table's row groups as
/// high as their `height`. No frame of a program's stack over 4 KB:
/// DrawPage's drawPart 12.6 -> 3.0 KB, depthOf 5.6 -> 3.6, paintBoxes
/// 5.1 -> 1.9, an `offset-path`'s outline 5.7 -> 2.0.
/// 63: a bold made where the family has none drawn by diskfont.library
/// 1.25's DFA_Embolden - the outline grown as Chrome grows it, no wider
/// - in place of graphics' soft bold a pixel wider each glyph (kept with
/// an older diskfont or a family of bitmaps); a page's own font made
/// bold and italic as Blink makes them: a bold where 600 or more is
/// asked of a rule under 600 (auto counted 400) whose face is lighter
/// than 600 and, for auto, no variable font heavier than 400; an italic
/// only over an upright face. Ruby annotations take the room above a
/// line as Blink lays them out - a block's top padding and, on a page
/// with an annotation, the collapsed margins above it and the room the
/// block before leaves (not past a top border, out of a flow root or a
/// line-clamp container), and the room the line before leaves -; a last
/// line's under annotations and emphasis marks reach into the bottom
/// padding; an rt's box is its font's content area; the annotations of
/// all rubies on a line stand on one baseline per row; a ruby's
/// vertical-align applied once; a br clear absorbs annotation overflow;
/// the system's rb inline as Chrome 159's, a run of rb one base an rt
/// after it spans whole. Columns: Multi-column Layout 2's rows of
/// columns (column-height, column-wrap: rows a row-gap apart, the last
/// balanced, a spanner in the next row, rules per row, nowrap's columns
/// beside the last; column-height alone makes a multi-column
/// container); a spanner below what overflows the blocks before it; a
/// table broken between its captions ending its piece with the caption
/// above the break; a grid item spanning a broken row stretched again;
/// orphans counted in each column; getBoundingClientRect of what is in
/// nested columns joined part by part.
/// 64: ruby as Chrome 159 sets it out - its own ruby sheet exactly (rb
/// and rtc inline, rt inheriting white-space and unicode-bidi, `ruby >
/// rt` start-aligned), annotations never wrapped, a `<br>` in a ruby a
/// space, Chrome's least-width glue beside rubies, annotation rows and
/// content-area growth down columns of vertical text -; Japanese,
/// Korean and Chinese text in Chrome's generic families for the script
/// (Noto Sans CJK JP/KR/SC/TC), by `lang` or the page's
/// `<meta http-equiv="content-language">`. Media controls' overflow
/// menu as Chrome 159's: Playback speed and Picture in picture rows and
/// Captions with its choice, the speed list (0.25 to 2, Normal) with a
/// scroll bar, scrolled to the chosen speed, the captions list's Caption
/// settings row, controlslist nofullscreen/noplaybackrate and
/// disablepictureinpicture, Chrome's check mark. Inline SVG: a point
/// exactly on a square corner hits its graphic; transitions of its
/// elements run; CSS's font, root and viewport units in its length
/// attributes resolved as Chrome resolves them; its zoom written as the
/// root's zoom, percentages zoomed too.
/// 65: picture in picture, Download and Caption settings in a film's
/// menu through the program's hooks (`HPA_PictureInPicture`,
/// `HPA_Download`, `HPA_CaptionSettings`), the film drawn into the
/// program's window with `DrawMediaFrame` and Chrome 159's "Playing in
/// picture-in-picture" in its place on the page; Download offered for
/// http(s) and `data:` films as Chrome offers it, with the name Chrome
/// suggests; a `data:` film's kind told by its media type; an inline
/// SVG's `tspan`, `textPath`, `tref` and `a` in text found by their
/// glyphs' cells (svg.datatype 1.21's `PDTA_HitBoxes`), as Chrome finds
/// them. Ruby annotations overhang as Chrome 159 lays them out (auto,
/// spaces); the font hook gives the face's normal line; inline SVG text
/// and its font units on Japanese, Korean and Chinese pages in the
/// script's families; fallback faces asked at the weight and
/// font-synthesis asked (diskfont 1.26).
/// 66: films and sounds played at the speed chosen (Playback speed,
/// `playbackRate` through the seam's `rate`, the time label and
/// `timeupdate` at its pace); `MediaFrameSize`; a sound's menu reaching
/// out of its box takes the pointer and presses, a press elsewhere
/// closes media menus; an open menu takes Up/Down/Tab/Enter/Space/Escape
/// as Chrome's popup menu does, its keyed row in Chrome's focus border.
/// ENV:Sys/captions.prefs read at CreatePage for HPA_Media pages, its
/// settings put over the page's ::cue rules as Chrome 159 puts the
/// user's caption style, its window colour drawn behind the cues.
/// `text-spacing-trim` laid out as Blink's HanKerning (fullwidth
/// punctuation set half-width where it meets, at a line's start for
/// trim-start and space-first's first line, halved at its end; intrinsic
/// sizes too); ex, ch, cap and ic measured in the families of the
/// element's script; the document's Content-Language taken as its
/// language; the zoom read from css's `effective_zoom`.
/// 67: `PagePrefsChanged`: the settings of captions read again for a page
/// made with `HPA_Media`, its cues restyled at the next LayoutPage as
/// Chrome restyles the captions it shows. Text shaped in its element's
/// language (`DFA_Language` ja/ko/zh-Hans/zh-Hant where no
/// font-language-override is set): Chrome's locl forms, faces kept apart
/// by language; `text-spacing-trim` as Blink's HanKerning by the glyphs'
/// ink in the language's forms, quotes fullwidth only in pairs, and the
/// same down a column with `vhal`; fullwidth punctuation of a split web
/// font shaped with the ideograph beside it. ruby-overhang: spaces hangs
/// over kept tabs as Chrome does; a tab stop skipped nearer than half a
/// '0' of the block's font (Blink's TabStopThresholdCh); justified lines
/// widen before and after CJK ideographs and symbols as Chrome 159's
/// text-justify: auto, the text cut there, hit and marked with the room
/// after each character; trailing ideographic spaces hang as Blink hangs
/// them, pre-wrap spaces on a last line or before a forced break only as
/// far as they overflow, break-spaces breaks after each U+3000. SVG `use`
/// content hit only where drawn, acute polygon corners hit. Buttons,
/// colour fields and lists drawn native under zoom, a select's room and
/// arrow and a colour's swatch zoomed; a colour field's baseline at its
/// swatch's bottom, a button with no line's at its content box's bottom.
/// A justified line's soft hyphen takes no part in widening it; the
/// pieces a justified line of CJK text is cut into shaped with the text
/// beside them, as the whole line was; the CJK characters it widens
/// beside the ones Chrome 159 uses.
/// 68: `text-justify` as Chrome 159 justifies (css.library 1.39), by each
/// item's value: inter-word widens spaces only, inter-character every
/// character except cursive scripts, which go by words, none leaves the
/// line start-aligned; right-to-left lines widen in visual order. Serif
/// in Japanese, Korean and Chinese is Noto Serif CJK JP/KR/SC/TC. A page
/// font's text is shaped with the text around it in every script
/// (truetypeshaping 1.17), but not with a side made only of characters
/// no text shows. Justified lines count their opportunities as Blink
/// does - in the order of the line's text, from its end in a line read
/// from right to left - and give them out in the order of the line's
/// texts; units are clusters (emoji sequences and letters with marks
/// stay whole); inter-character gives an opportunity before a run of
/// cursive letters or inline blocks after another kind, and an inline
/// block moves along by it; a space past the count gets no word spacing.
/// 69: text down a column shaped with the text around it as across
/// (`RPTAG_TextContext` with `RPTAG_TextOrientation`): a colon or
/// quotation mark of no script in a span of its own shaped after the
/// ideograph before it, Mongolian letters joined across spans, texts of
/// other orientations shaped apart; a text of no script shaped after the
/// nearest ideograph across fullwidth punctuation in other faces; whether
/// `text-spacing-trim` halves a character measured after an ideograph of
/// its font; nothing trimmed where `font-feature-settings` turn on halt,
/// vhal, palt or vpal, and a `"halt" 0` no longer keeps a trimmed
/// character whole (Chrome 159); an inline SVG's `text-orientation` and
/// `glyph-orientation-vertical` attributes no presentation hints.
/// Multi-column layout closer to Chrome 159's block fragmentation: a float
/// pushed whole to the next column is laid out there, the flow beside it
/// in the column before not shunning it, later floats no higher and
/// clearance below it, and floats reaching past a column's end out of a
/// block broken there go with it; `column-fill: auto` with nothing holding
/// the columns in fills the first column, sets before a spanner still
/// balanced, a box positioned absolutely in a set before a spanner adding
/// the columns it reaches; the static position of a box positioned
/// absolutely, its containing block outside the container, in the column
/// that shows it; a monolithic box of no height at a column's end left
/// there, what it holds overflowing it; columns a pixel high at the least;
/// `orphans` kept where they and `widows` cannot both be. A multi-column
/// container in another's: the breaks it avoids taken as a last resort, a
/// break before it avoided keeping its first row, the columns of a row
/// left empty where its content moves on, as high as its rows, and its
/// last row balanced through a box broken before though it avoids breaks.
/// What is positioned absolutely at a break after an empty block, or at
/// the end of a set before a spanner (in a fieldset too), shown in the
/// column before as Chrome 159 shows it; lines after a float pushed whole
/// to the next column below it there, not pushed further down by the
/// break; the boxes such a float overflows laid out anew; what waits to be
/// positioned found by its box, and empty blocks at a break kept on the
/// quick path (3,000 positioned boxes in 60 columns had laid out 28 %
/// slower, 5,000 paragraphs after empty blocks 9 %).
/// 70: orthogonal flows as Chrome 159 lays them out - a vertical item of a
/// flex row or column, a grid item and a block's child of another writing
/// mode sized in its container's definite height, else Blink's fallback
/// (the initial containing block's height within the parent's fixed or
/// greatest height), its min- and max-content contributions measured in
/// its own frame; a flex row's orthogonal item no narrower than its
/// content's height (its own width not counted), an orthogonal table there
/// flexed to its basis, its percentage margins and paddings taken out of
/// the room along its lines; a flex column's orthogonal items flexed from
/// their max-content inline size, no smaller than their min-content one,
/// their height percentages of the orthogonal fallback; an orthogonal flex
/// item measured for the widths of a container as wide as its content asks
/// laid out as so measured, its percentages of none and its border box
/// kept, as Blink's layout cache keeps it; grid rows sized by orthogonal
/// items' inline sizes, the columns measured again after them, in
/// intrinsic sizing too; grids and flex containers measuring each
/// orthogonal item once per room while a page is placed (nested ones no
/// longer exponentially slow); a block's used height (held in by
/// min-height and max-height) the percentage basis of its children and the
/// size its flex and grid items stretch to; an inline block's content
/// widths measured only where its width asks for them, within its
/// containing block's height; self-start and self-end of flex and grid
/// items by the item's own writing mode. text-spacing-trim judged in the
/// font that draws the character, a fallback's too, and applied to the
/// fullwidth brackets and dots text-transform: full-width makes; an inline
/// svg's text-spacing-trim written into its file for svg.datatype 1.24; a
/// block's least width counting its text-indent (hanging, each-line) and
/// an opening bracket text-spacing-trim drops at a line's start. Columns
/// as Chrome 159 breaks them: the margins at the end of a column set
/// before a spanner truncated, the spanner's top margin collapsing with
/// none of them, in a block of the flow too (those collapsed above the
/// block where the spanner is first ending the set unless it holds
/// nothing, its bottom margin collapsing with none past the block's end),
/// a spanner with a top margin below zero shown over the end of the set
/// before it; a column may end where floats push a line or a block down
/// (class C), at the top of a float's room or between an item's lines
/// rather than where a break between rows is avoided; orphans and widows
/// that cannot both be had - lines pushed on for widows no further than
/// orphans lets, balanced columns made higher where such a break follows a
/// block's first line at a column's top; nested containers balanced by the
/// least their row's last column lacks, laid out again where an inner one
/// is shown past its columns - once for the innermost, not once per level
/// -, one broken above its first break not avoided; a box of no height
/// where a column ends found, and its outline painted, where Chrome 159
/// shows it - at the next column's top after a forced break, where the
/// break cut off a margin above it, the break after it is avoided or
/// blocks it holds go on below it, in a spanner's piece for one in a
/// spanner; a column set holding only boxes of no height laid out in a
/// column, what overflows them painted; floats that overflow flex items in
/// the columns' flow broken and painted across the columns.
/// 71: list markers and counter()/counters() in any counter style through
/// css.library's CounterStyle (from 1.41; the built-in tables before it):
/// CJK, Ethiopic, Hebrew and Armenian as Chrome writes them, prefix,
/// suffix, pad, negative, range and fallback, markers and generated
/// content of any length, a lone combining mark counted as a character; a
/// marker painted as a shape by its style's `symbol_marker` (a style that
/// extends a triangle as the triangle, its prefix and suffix not drawn),
/// as Blink paints symbol markers: inside disc, circle and square as wide
/// as Blink makes them, disclosure ones 0.66 em with 0.4 em after, outside
/// triangles 0.66 em and 8 px before the text, bullets down a column drawn
/// as shapes; an outside marker's text in bidi order; an outside list
/// item's first line - or the block child its first line is in - pushed
/// down where its text marker reaches further above the baseline than the
/// line does, its own font and where its line height is normal the
/// fallbacks its text is drawn in, as Blink places the marker, not where
/// the line is trimmed; an item of no line as high as the line its marker
/// would have; the inside marker of an item that holds blocks shown on its
/// first line or its own; counters keep their value at overflow, display:
/// contents elements count nothing, ::before's counter-reset scopes the
/// element's children. text-box-trim and text-box-edge as Chrome 159 lays
/// them out - a block's first and last formatted lines trimmed to their
/// root inline box's text, cap, ex or alphabetic edge, across or down a
/// vertical line, passed on to a first and a last child but not through a
/// border or padding, an inline box's own, line-clamp's last line, the
/// lines at a multi-column container's breaks, a column beginning after a
/// break before a block trimmed at its first line's start, a column ending
/// after a block whose last line fits it trimmed alone ending at that line
/// -; a font whose OS/2 gives no x or cap height measured by the top of
/// its x and H, as Skia measures them (ex, cap, text-box-edge);
/// baseline-source for inline blocks, inline flex and grid containers,
/// tables and textareas; boxes aligned top and bottom in order as Blink
/// aligns them; ruby-position read from the ruby. Flex containers and
/// grids broken across columns as Chrome 159 breaks them: a flex line's
/// items keep their margins at a break, after a forced one too; an item
/// that cannot break and crosses a column's end pushed alone to the next
/// column's top, its margin cut off; a column of flex items broken in an
/// item's top margin, or anywhere in the room above its first item where
/// `justify-content` aligns them down it; what overflows a box held in by
/// its height, or a flex or grid item, broken, but not where the box clips
/// it; a float broken in a formatting context of its own grows it; a
/// grid's row broken right below its items' first lines, an item spanning
/// rows beside a later one in a later column as it is where the column
/// ends above it; a box after a broken one by a negative margin moves with
/// its growth. Columns as Chrome 159 breaks them: the lines an anonymous
/// block pushes to the next column growing it (its parent's height,
/// max-height, clear, breaks and box-decoration-break no longer read as
/// its own), the blocks after it moved down; boxes positioned relatively
/// broken where the flow puts them and each piece offset after, after a
/// forced break too, painted, found and positioning what is absolute where
/// so shown. Columns laid out faster: a flex item's breaks looked for
/// without the stretches only the container's own need, the breaks
/// gathered in order, a block passing on a trim at its end laid out once
/// where its last child holds something, as Blink guesses it; 8 counter
/// styles kept, nothing asked for text that is no symbol marker.
/// 72: initial-letter as Chrome 159 lays it out, on a `::first-letter`
/// only: an inline block whose text's font is sized so its caps are
/// the paragraph's cap height and size-1 of its lines, a pixel smaller
/// at a time while taller; the box as wide as its text's ink and
/// text-indent and as high as the ink; on the first line it counts
/// nothing to the line's height, its baseline on the size-th line's,
/// centred on its lines down a vertical block, the lines moved down
/// where it sinks fewer lines than it is tall; a space after it
/// collapses; the lines after wrap around its margin box or its sink
/// as around a float; floats clear the initial letters on their side,
/// flow roots all and grow to contain them. Boxes positioned
/// absolutely placed by anchors as Chrome 159 places them: anchors
/// found by name (anchor-scope worked out once per anchor, acceptable
/// by their containing blocks), pseudo-elements' implicit anchors;
/// anchor() and anchor-size() from the anchor's border box through
/// transforms and scrolls; position-area cutting the containing block;
/// anchor-center; fallbacks tried in order, position-try-order;
/// position-visibility, `anchor-valid` hiding a box whose default
/// anchor is missing; laid out again where a scroll or an anchor's
/// transform moves an anchor and its box. Boxes fixed in fixed or
/// absolute boxes laid out however deep. `clip` on boxes positioned
/// absolutely: the box and all it holds cut to the rectangle, boxes
/// fixed or positioned inside it too. Gap decorations as Chrome 159
/// draws them in grid, flex and multi-column containers: rules in each
/// gap by its lists in placement order, broken at intersections or
/// joined, spanning items, empty cells and auto-fit tracks left out,
/// insets at caps and junctions, overlap-join, rule-visibility-items,
/// rule-overlap, all writing modes; where a multi-column container
/// breaks a grid, a flex container or another multi-column container,
/// the rules worked out piece by piece - a row gap a break is in
/// neither ruled nor a junction but still counted. A column flex
/// container of more lines than one broken line by line; a grid row
/// after a break begun at its items' margin boxes. With a css.library
/// before 1.42 a first letter is an inline box, nothing is anchored,
/// clipped or ruled in gaps, and column rules are drawn as before.
/// Words measured kerned as Blink shapes them: across the edges of
/// inline boxes, kerned once, without the collapsible spaces taken out
/// at a line's end, a space after another script not kerned with what
/// follows, vertical `mixed` shaped per box; markers and option labels
/// measured by bidi levels; a soft hyphen keeps its bidi level. Text
/// decorations as thick and as far down as Blink draws them, by the
/// decorating box's font, in columns too. `will-change: z-index` and
/// `position` make stacking contexts. A group moved by a whole-pixel
/// 2D translate alone drawn straight; `background-clip: text` kept on
/// a layer of its own.
/// 73: margin-trim for block containers (through self-collapsing
/// children and the last child whose margins collapse, before each
/// multicol spanner with the columns balanced again, a float after the
/// last child at its border edge, a fieldset's content not; flex and
/// grid untouched, as Chrome 159). Corner shapes painted for
/// backgrounds, borders, outlines and focus rings, shadows, overflow
/// and clip-path box clips and offset-path outlines, corners reaching
/// into the opposite one making all radii smaller; dashed and dotted
/// rounded or shaped borders dashed along their whole centre line;
/// Blink's background bleed shrink, none under a border image.
/// border-shape drawn as Chrome 159 draws it (shadows, background,
/// inset shadows, border, outlines and focus ring along the shape,
/// content cut at its inner edge); background-clip: border-area masked
/// by the border. Hit testing as Blink's: nothing found that rounded
/// corners, a border shape or a clip-path shape cut off. clip-path
/// path(), shape() and url() of a one-shape SVG clipPath.
/// shape-outside as Blink's ShapeOutsideInfo: shapes in pixels cut to
/// the margin box, polygon edges touching a line's band taking no
/// room, a line too wide beside a shape tried a pixel lower, box radii
/// fitted, vertical writing modes, raster shapes from pictures
/// (shape-image-threshold, object-fit), gradients, path() and shape(),
/// grown by shape-margin. Text decorations: dotted, dashed, wavy and
/// double drawn as Skia strokes them, across and down columns;
/// skip-ink auto/all around glyph outlines, a cut line one item with
/// its pieces and the crossings kept by the page's faces;
/// text-decoration-inset; underline and overline under the text,
/// line-through over it, from the outermost decorating box in;
/// underlines at the decorating box's baseline, `under` below the em
/// box, vertical ones at Blink's central positions (flipped for ja and
/// ko only); none through display:contents. text-transform by the
/// language's rules (Turkish, Azeri, Lithuanian, Greek capitals, Dutch
/// IJ). text-autospace between ideographs and letters, an eighth of
/// the font size. text-fit: lines broken at the font's size, then each
/// line's text scaled to the width (consistent, per-line,
/// per-line-all, the limit), line heights as Blink's. flex-wrap:
/// balance by Blink's balanced breaker; flex rows' and wrapping
/// columns' content widths, baselines in Blink's major and minor
/// groups, space-around/space-evenly falling back to safe center,
/// items measured within their own or stretched height, the last two
/// measures kept (nested max-content flex boxes 10 deep 4.6 s -> 0.1
/// s). `stretch` for block, positioned, flex and picture sizes. Quirks
/// and limited quirks mode as Blink's: percentage heights through
/// auto-height blocks, the root and body filling the viewport, a
/// line's strut only with text of its own, a `<br>`'s own line height.
/// vertical-align top/bottom boxes carrying their content; form
/// controls that are blocks of width auto as wide as their content;
/// tables' column percentages as Blink's AllowColumnPercentages; a
/// grid's and a multicol's first and last baselines. A blurred effect
/// drawn past a tile's edge as far as its blur reaches (no seam at 256
/// px). New features need css.library 1.43; before it they are left
/// out.
/// 74: Quirks mode as Blink's: a `__qem` margin at the start or end of
/// a body or table cell dropped; the percentage height quirk through
/// stretched flex and grid items (not column-flex items), for heights
/// only, not insets nor replaced min/max sizes; tables taking the
/// body's colour. Table header and footer row groups that avoid breaks
/// inside shown again in each column the table is broken into, as
/// Chrome 159 repeats them - where no higher than a quarter of the
/// column it is first broken in -, with the border spacing, the footer
/// right below the last row, and balanced with their room counted at
/// once (5-deep nested tables 28 s -> 2 s). Out-of-flow boxes in
/// columns: an absolutely positioned box spreading its in-flow
/// stacking context into the columns past that one's own pieces; a
/// fixed box in another with the same containing block laid out (left
/// at 0,0 before); a multi-column container broken across another's
/// columns moved by the piece that shows it, nested three deep with
/// each row as high as the parent column showing it; column spanners
/// in a nested container broken across the outer columns, their
/// break-before/break-after forcing the break around it. A relatively
/// positioned inline box, or self-collapsing block, moves the floats
/// and positioned boxes it holds; an inline box's decorations reach
/// the blocks put out of it. filter: url() runs the page's <filter> on
/// an HTML box - at its raster scale where all primitives scale, its
/// reference box taking in transformed children, a box clipping both
/// ways its border box -; tainted filter results (currentcolor) turn
/// displacement into a pass-through. backdrop-filter read past clips
/// and rounded clips, over an inline box's fragments, containing fixed
/// boxes. mask-image: url(#id) with the page's SVG <mask> (its region
/// and units, mask-mode against mask-type, zoom). clip-path on an
/// inline box from its first fragment, a full-radius rect clipped as
/// an oval; clip-path alone cuts a box's outlines in a group of their
/// own, as Chrome cuts each drawing. -webkit-text-security masks (per
/// grapheme, after text-transform) and -webkit-box-reflect (its mask a
/// nine-slice image as Blink's); background-clip: border-area text;
/// border-shape half-border-box. Pictures asked with the used colour
/// scheme (PDTA_Dark), <img> SVGs too; shape-outside images fetched in
/// CORS mode (HPA_CorsFetch, the page's origin written as browsers
/// write it). Inline SVG takes CSS width and height on rect, image,
/// foreignObject and an inner svg. New features need css.library 1.44;
/// before it they are left out.
/// 75: Frames: `<iframe>` (src, srcdoc, loading=lazy),
/// `<frame>`/`<frameset>` as Blink lays them out, `<object>`/`<embed>`
/// of a page or an SVG document - each a page of its own with its own
/// viewport, scroll bars, scheme and background, its links opening in
/// it or where their target says, points, focus, keys and scrolls
/// reaching it, Tab going down into it and out again; clipped to their
/// rounded content box and kept inside a blending group's layer; a
/// frame's canvas following the used colour schemes, its page
/// preferring its element's scheme; a text document in a frame as
/// Chrome's TextDocument; frames sharing the system sheets, documents
/// with held elements kept until the page goes. `frame-sizing` for
/// responsive iframes. `<details name>` groups; fragments open shut
/// details and `hidden=until-found`. Image maps (area hit testing,
/// links, focus, hand pointer). `<marquee>` that moves. `HPA_Refresh`
/// / `RefreshHook` for `<meta http-equiv=refresh>`, parsed and chosen
/// as Chrome does (fewest seconds, the later on a tie), in frames
/// through AnimatePage (none in a sandbox without scripts). `<meta
/// name=color-scheme>` read. `srcdoc` documents never in quirks mode;
/// the initial `color` is the used scheme's CanvasText.
/// `-webkit-cross-fade()` blended in backgrounds as Blink's
/// CrossfadeGeneratedImage. An inline box hit only inside its box.
/// Grid items aligned by their baselines in both axes as Blink groups
/// them (justify-self baseline, major and minor groups by baseline
/// writing mode, synthesized baselines, orthogonal items, subgrid
/// items sharing their column's and crossed baselines, cyclic
/// fallback, the shim kept past a fixed maximum); grid items of an
/// aspect-ratio stretched across by `normal` where their height is a
/// percentage of rows not fixed; the cyclic-percentage fallback
/// looking at min and max sizes; align-content spreading fixed rows in
/// the areas items are measured in before the columns are sized; a
/// grid's scrollable overflow from its aligned tracks. Tables:
/// stretched as grid items (held by their min and max heights); a
/// made-up baseline at the block-start edge in vertical-lr; row
/// groups, rows and cells positioned or stacking painted as layers of
/// their own, boxes positioned in rows and row groups laid out,
/// captions positioned relatively; no inline-block baseline from a
/// table; border-spacing logical and column backgrounds in vertical
/// tables; orthogonal cells measured with their own edges, aligned and
/// as long as their rows, their collapsed borders turned into their
/// frame; cells measured without their set height first, restricted
/// cells as Blink's; cell box-shadows; row and row-group outlines;
/// part backgrounds cut to a cell's border shape; columns placed from
/// the start side of right-to-left tables and made as Blink's
/// CreateColumn (a percentage one not merged, no max-width, a
/// min-width their least width); tables' max-width in their intrinsic
/// contributions; fractional percentages of width and height
/// attributes, `-0` as a non-negative integer. Positioned boxes:
/// absolutely positioned tables no narrower than their content and no
/// wider than their containing block; inline containing blocks from
/// the first part's start to the last part's end across block splits;
/// insets leaving negative room giving way at the end side; the room
/// of centred static areas for orthogonal boxes; colour wells,
/// sliders, progress bars and meters stretched between insets; sticky
/// boxes' scroll containers found up their containing blocks (those in
/// a viewport-fixed box not moved by its scrolling); scroll bars
/// painted under positioned boxes whose containing block is outside
/// the scroller; an inline box opened before collapsed white space at
/// a break kept on the line before. Flex containers broken across
/// columns as Chrome 159 breaks them: in a column of flex items in
/// more lines than one the gap and the room `justify-content` spreads
/// above the first item after a break dropped, a break
/// `break-before`/`break-after` avoid at the column's end taken before
/// the item above, an item a break is forced before keeping its
/// margin, an item pushed whole having its margin cut off, a later
/// line whose first item a break is forced before below its margin
/// begun in the next column, an item no wider than nothing at a line's
/// end edge in the next line; a column's flex item whose `flex-basis`
/// is its content's grown as what it holds is broken; a column of flex
/// items' first item pushed whole where the room above it begins in a
/// column before. A block of a height given that fits a column: a
/// monolithic box first in it overflowing the column not pushed, what
/// follows in it in the next column; breaks in what overflows such a
/// box not taken where a box after it may not break; a last child
/// ending right at the column's end kept in that column. A
/// multi-column container that holds nothing broken as an empty block;
/// a first child, flex row or grid row below its container's
/// block-start border and padding pushed whole, the break before it a
/// last resort. New features need css.library 1.45; before it they are
/// left out.
/// 76: Text: text-overflow strings show each run of line breaks as one
/// space, and ellipses and strings are cut at the line's available
/// width beside floats; font-size-adjust applied (ex/cap/ch/ic,
/// from-font, fallback faces sized to the first face's aspect, sizes
/// on 1/64 px); Thai, Lao, Khmer, Myanmar and Tai text breaks between
/// syllable clusters; a segment break beside a zero width space is
/// removed; break-spaces wraps after each tab; collapsible spaces
/// before a forced break don't count in intrinsic sizes; text-wrap:
/// balance is never narrower than the widest word; overflow-wrap
/// breaks between boxes that don't wrap (layout and anywhere's
/// min-content); textarea wrap hinted as Blink; capitalize gives the
/// title case ǅ/ǈ/ǲ as Chrome 159. Paint: conic gradients from their
/// `from` angle with finite stops; gradient stops past sRGB's gamut
/// with `none` taken from the neighbour in a space of its kind; hints
/// mixed from the stops as written; gradient copies under a pixel one
/// way drawn as one stretched over each row or column, their mean
/// colour only for copies under a pixel both ways; `image(colour)`;
/// filtered groups reach past the page; hidden inline svg drawn, a
/// root element's filter or clip-path over the canvas; spread shadows
/// of empty boxes; the clip-path reference box of vertical inline
/// boxes; SVG filters with no light, divisor 0, regions in em/calc,
/// the inherited colour space; mix-blend-mode past rounded clips, with
/// no layer made where no open group passes the backdrop; mask-type
/// from the page's style for url(#) masks; margin-box clip-paths with
/// the style's margins and margin-box radii; translate lengths kept
/// unrounded in transforms. Layout: absolutely positioned replaced
/// boxes take percentage widths of their containing block; a root
/// positioned absolute or fixed is laid out in the initial containing
/// block; transforms count in scrollable overflow, a transformed box
/// wholly before the scroll origin not; fit-content fills the room
/// less the margins (blocks, flex items, contributions); stretch sizes
/// and min/max sizes of flex items (the automatic minimum too, and in
/// a row of only a greatest height) and of absolutely positioned
/// boxes, their least and greatest heights of `stretch` held in with
/// the length ones, the least winning; aspect-ratio of a border-box
/// picture applies to its border box, fractional ratios kept and whole
/// ones exact; percentage heights inside a keyword-width box take its
/// resolved paddings off; orthogonal replaced boxes not compressible;
/// replaced keyword min/max widths of their natural width in
/// contributions; an inline svg of only a viewBox none wide in
/// contributions; margins after a self-collapsing cleared box stay in
/// its parent, its clearance covering its top margin; clearance looks
/// at the first children's collapsing top margins; justify-self
/// stretch and self-start/self-end of orthogonal blocks; an orthogonal
/// box positioned absolutely measured as wide along its lines as its
/// insets stretch it, an orthogonal table positioned absolutely as
/// high as its `justify-self` stretches it; `width: stretch` at a
/// static position the room `justify-self` leaves there;
/// min-content/max-content least heights measured with the box's own
/// height for percentages; a size-contained grid sized as if empty
/// (auto-fit tracks collapsed), its tracks then sized with its items;
/// flex items' heights measured once per width and measure, as Blink's
/// layout result cache keeps them (nested columns no longer blow up).
/// Needs css.library 1.46.
/// 77: object-view-box: the view box as a picture's natural size and
/// ratio for sizing, object-fit and object-position, also under size
/// containment, for img/svg/video/canvas, calc() insets worked out in
/// the natural size by the layout's styler; only img, video, canvas
/// and svg let overflow paint outside the content box, as Chrome 159
/// does. appearance: base-select selects as Chrome 159 lays them out:
/// the closed button with its picker icon, the listbox with checkmarks
/// as high as attr(size)'s rows, and the picker opened by a click;
/// their least sizes in flex as Chrome's calc-size; contained selects
/// sized as empty; an optgroup's label a block with padding-inline
/// 0.5em; base-select sizing only for the boxes the builder made as
/// base-select's. The permission elements (geolocation, usermedia,
/// microphone, camera, install) by name, with our own icons and
/// English labels, ::permission-icon fill, fill-rule, stroke, size,
/// margin and display, their elliptical radii clamped as Chrome does;
/// fx.Icon even-odd fill and stroke. Scroll markers, marker groups and
/// scroll buttons as Chrome 159 makes them: the group beside its
/// scroller, markers as links, buttons with the button look, :disabled
/// at the scroll ends, :target-current as Blink's chooser picks it,
/// scroll-target-group: auto links, column markers in multi-column
/// scrollers; presses scroll (a button by 87.5 % of the scrollport);
/// they take the focus as Chrome's do: Tab goes through a scroller's
/// markers, then its enabled buttons, before what it holds, Space and
/// Enter press them, a marker leaving the focus nowhere and Tab going
/// on from its target, Tab going on from the place of a button that
/// turned disabled while focused; :hover and :active of the marker or
/// button under the pointer; they are restyled when a state of their
/// element reaches them; no time spent looking for a group on pages
/// with none. A vertical-rl or vertical-lr scroll container whose
/// lines run right to left, flex containers included, starts at its
/// bottom with an upward scroll range, its ellipsis following. A
/// program's DOM changes (SetHTMLAttribute, InsertHTMLNode,
/// RemoveHTMLNode) make the next LayoutPage style the page again, also
/// a stale page at the same size. Layout: calc and percentage margins
/// and padding of nothing in content contributions (block and flex);
/// no break before a space after an inline block; a new formatting
/// context below adjoining floats parted from them; min/max-height
/// content keywords hold boxes that are not flow roots to their
/// content; min-height and max-height clamping keeps the last child's
/// bottom margin from collapsing through, and a block's last bottom
/// margin is lost where max-height makes it lower than its content, as
/// Chrome 159 has it; zero-width floats overlap nothing; an auto-width
/// BFC narrowed to the room a lower float leaves; a monolithic rest
/// overflowing a nested column row moved to the next row; the body
/// found through the root's table boxes for the canvas background.
/// Needs css.library 1.47.
/// 78: HPA_ScrollParts: HitPage tells scroll markers and buttons by
/// HTMLHP_SCROLL_MARKER and HTMLHP_SCROLL_BUTTON_*. HPA_Visited /
/// VisitedHook: the program says which links were visited, asked once
/// per link per styling with the resolved address on the task that
/// called the page; an empty href is always visited, as Chrome;
/// PagePrefsChanged asks the hook again, nested frames included, and
/// restyles when an answer changed. Nested markers (::before::marker,
/// ::after::marker) styled through css 1.48, with Chrome's UA rule.
/// Hit testing: positioned and stacking inline boxes are hit as parts
/// of their own in paint order, as Blink hits self-painting inline
/// layers: their parts first to last, the gap of a block-in-inline
/// wrapper the span's, a block painted between the parts found as
/// itself; a stacking context's content found over its negative
/// z-index layers, its own background and line box under them; nothing
/// found where clip-path cuts a box off. Paint: an inline containing
/// block holds absolute and fixed boxes in blocks split out of it, its
/// rectangle the union of its parts on the first and last line, and
/// another layout round runs for boxes waiting on it; the parts of an
/// inline box after a split block painted with its first part; a block
/// put out of a positioned inline box, or one with no effects of its
/// own, painted after the box's parts; positioned boxes seen through
/// an inline box's effects painted in one group with its parts,
/// ordered by z-index then tree order, those in blocks split out of a
/// span with a z-index in that span's stacking context, and the damage
/// of such inline boxes covers them; a transformed inline box no
/// longer the containing block of fixed and absolute boxes (filters
/// still are). Multicol: each fragment of a transformed box turned on
/// its own around its fragment box and cut to its column, vertical-rl
/// too; relative inline boxes painted in each column their lines
/// reach; stacking inline boxes spread; absolute boxes in turned
/// frames sized afresh; orphans and widows counted outside inline
/// boxes. Anchors: broken across columns and nested or vertical
/// multicols bounded by their fragments, inline anchors shown whole in
/// the column of their line box with empty fragments left out as Blink
/// unites them, also past 32 fragments, turned back across their line
/// boxes in vertical-lr; split inline anchors include the blocks
/// between; anchors-visible hides invisible anchors; anchors seen
/// through 3D transforms and perspective; position-area turned inside
/// out puts the box toward the anchor on the frame's side. Text: a
/// flow-root pseudo-element is a flow root; phantom line boxes checked
/// per side; outside markers take their own spacing, tab-size and
/// text-transform and are kept pre, an rtl one's tabs set from its
/// right and a marker's tabs down a column at their stops, inside
/// markers inherit white-space and take the item's decorations; list
/// items' ::before/::after get markers; no break before a hanging
/// space, closing boxes stay on a word-broken line, trailing white
/// space hangs across items (the conditional hang only for kept
/// spaces); floats and out-of-flow boxes don't continue the first
/// line, ::first-line goes on past an inline-level flex, grid or table
/// container, a floated ::first-letter is a floated block; balance
/// works within a -webkit-line-clamp. Fonts: oblique faces matched by
/// Blink's nearest angle, slants clamped to an oblique face's angles,
/// italic drawn at 14 degrees there; font-size-adjust sizes each
/// web-font part by its own aspect and overrides size-adjust; web-font
/// parts drawing ASCII count toward line-height normal, their control
/// characters spaced in texts of any length; a page font that draws
/// all of ASCII asks no fallbacks for ASCII text. Layout: width:
/// stretch flex items in wrapping columns as wide as the container;
/// orthogonal stretch keeps Blink's margin rule; stretch boxes retried
/// beside lower floats; percentages of nothing in least widths of
/// blocks, replaced boxes and tables; an inline svg takes clip-path
/// and mask from the page's sheets over its attributes. Needs
/// css.library 1.48.
/// 79: Scroll bars styled by their parts, as Blink's CustomScrollbar
/// draws them: a scroll container, or a frame's viewport (the body's
/// ::-webkit-scrollbar over the root's), whose ::-webkit-scrollbar has
/// a style draws its bars from that style's width and height (auto
/// 15): the Linux theme's two outer buttons (all four with display:
/// block), the track with its margins, track pieces, a thumb with a
/// minimum length, the corner and the resizer, with their background
/// colours, gradients, solid borders with radii, box shadows and
/// outlines (opacity and filter ignored as in Chrome 159); the bars
/// take that room in layout; the part and track piece under the
/// pointer drawn :hover/:active (SetBarState), a colour change
/// repainted without layout; parts hit as the plain bars' are;
/// display: none hides the bars and keeps the box scrolling. The
/// viewport takes no overflow from a contained root or body. An inline
/// svg's geometry properties (x, y, cx, cy, r, rx, ry, d) from the
/// page's sheets over its attributes, a rect's and an image's width
/// and height too, and a foreignObject's x and y, written for
/// svg.datatype as attributes; clip paths on the page and
/// offset-path's SVG outlines take the shapes' computed geometry; a
/// nested svg kept at its attributes' place, as Chrome 159. External
/// url() of other SVG files for clip-path, mask, filter and
/// fill/stroke fetched as Chrome 159 does (same origin, once per
/// file); filter: and clip-path: url() read against their sheet; a
/// clipPath of several shapes or transforms drawn as one path (with
/// vector.library 1.11; before it such a clip clips nothing);
/// <object>/<iframe> SVG documents given a fetch hook; a picture's
/// address fragment sets its :target. The part of a picture or
/// background that one copy covers drawn alone, rounded out to whole
/// pixels as Chrome does (sprites, object-view-box, object-fit cover).
/// An empty inline at a soft wrap goes with the text before the break;
/// relatively positioned content in vertical multicol; a column with
/// right-to-left text painted in its visual order; a link that becomes
/// visited changes colour with no transition. Needs css.library 1.49,
/// vector.library 1.11, svg.datatype 1.28.
pub const LIBRARY_REVISION = 79;
const BUILD_DATE = "27.12.2026";
pub const LIBRARY_VERSION_STRING =
    "\x00$VER: " ++ LIBRARY_NAME ++ " " ++
    std.fmt.comptimePrint("{d}.{d}", .{ LIBRARY_VERSION, LIBRARY_REVISION }) ++
    " (" ++ BUILD_DATE ++ ")\r\n";

/// The base filled in.
fn init(lib: *exec.Library, seg_list: ?*anyopaque, sys_base: *ExecBase) callconv(.c) ?*exec.Library {
    const base = _base.htmlBase(lib);
    if (numeral.through_library) numeral.base = numeral.usableBase(sys_base, sys_base.OpenLibrary(sdk.numeral.NUMERALNAME, 1) orelse return null) orelse return null;
    const header = lib.*;
    base.* = .{ .lib = header, .sys_base = sys_base, .seg_list = seg_list };
    lib.revision = LIBRARY_REVISION;
    return lib;
}

/// The library goes when nobody has it open: the base freed, and the
/// file it was loaded from handed back.
fn expunge(lib: *exec.Library) callconv(.c) ?*anyopaque {
    if (lib.open_cnt != 0) {
        lib.flags |= exec.LIBF_DELEXP;
        return null;
    }
    const base = _base.htmlBase(lib);
    const sys = base.sys_base;
    const seg_list = base.seg_list;
    if (numeral.base) |nb| sys.CloseLibrary(nb.lib());
    numeral.base = null;
    sys.DetachLibrary(lib);
    const start: *anyopaque = @ptrFromInt(@intFromPtr(lib) - lib.neg_size);
    sys.FreeMem(start, @as(usize, lib.neg_size) + lib.pos_size);
    return seg_list;
}

pub const expungeVector = expunge;

const init_table = exec.InitTable{
    .data_size = @sizeOf(HTMLBase),
    .vectors = &html_lvo.vectors,
    .vector_count = html_lvo.vectors.len,
    .init = &init,
};

/// AUTOINIT: the library is in LIBS:, and is made when it is first
/// opened - ramlib loads the file and hands this tag to InitResident. In
/// `.resident`, which program.ld KEEPs.
pub export const html_library_tag: exec.Resident linksection(".resident") = .{
    .match_tag = &html_library_tag,
    .flags = exec.RTF_AUTOINIT,
    .version = LIBRARY_VERSION,
    .type = .library,
    .pri = 0,
    .name = LIBRARY_NAME,
    .id_string = LIBRARY_VERSION_STRING[1..], // past the NUL: a C string
    .init = &init_table,
};
