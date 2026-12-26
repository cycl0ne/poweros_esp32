// SPDX-License-Identifier: MIT
//! The system's style sheets for a page (the plan's decision B): the
//! rules the HTML standard's rendering section (§15) gives every page,
//! which pages are written against, and those it gives a page in quirks
//! mode besides. What the standard says through presentational hints and
//! the layout itself - the `align` attribute, a `body`'s margins - is
//! `hints.zig`'s and the layout's; a `center`'s and a `caption`'s
//! `text-align: -webkit-center` is Chrome's sheet's, here, which an
//! `align` of `revert` goes back to (since 1.53), and so is a `th`'s
//! `text-align: -internal-center` (since 1.61; before, a hint of the
//! page's): centred where what it is in leaves its alignment at `start`,
//! else aligned as that is (css.library 1.32), a `revert` going back to
//! it as in Chrome.
//!
//! The rules are the standard's, written out here, with the one CSS
//! Lists asks of every user agent for a list's markers, and for ruby
//! those of Chrome 159's own sheet (`ruby.zig`, since 1.27; Chrome's
//! exactly since 1.64); the parts the engine does
//! not lay out yet (tables, forms) are read all the same, so a later
//! row finds them in place.
//! MathML's (`mathml`, since 1.53) is MathML Core's sheet as Chrome
//! has it.
//!
//! And the system's look for documents (`System`): text.datatype's
//! GitHub look as a sheet, for a page with no look of its own
//! (`ownLook`), in the fonts the system reads documents in.

const std = @import("std");
const mem = std.mem;
const numeral = @import("numeral");
const ascii = std.ascii;
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const tree = @import("../tree.zig");

const Node = tree.Node;

/// The rules for an `<svg>`'s elements in every page, from SVG 2's sheet
/// (its appendix): each but an `<svg>` turned about its own 0 0, and an
/// `<svg>` in another's too; an `<svg>` that is not the root, a symbol,
/// a picture, a marker, a pattern and a `<foreignObject>` cut off at
/// their viewports, as Blink's `svg.css` has them (since 1.59); a link
/// - an `<a>` with an `href`, XLink's too - shows the pointing hand, as
/// Chrome 159 has it (since 1.62).
pub const svg =
    \\@namespace "http://www.w3.org/2000/svg";
    \\*:not(svg), *:not(foreignObject) > svg { transform-origin: 0 0 }
    \\svg:not(:root), symbol, image, marker, pattern, foreignObject { overflow: hidden }
    \\a:any-link { cursor: pointer }
;

/// The rules for MathML's elements in every page (since 1.53): MathML
/// Core's sheet as Chrome has it (its `mathml.css`). Every MathML
/// element is a math box (`display: block math`) of a size its
/// `math-depth` makes (`font-size: math`); `<math>` is inline - a block
/// where `display="block"` - in the `math` family, compact (`math-style`)
/// unless it is a block; a script one level deeper, an index two; a
/// table is a CSS table. A box that holds MathML lays its children out
/// as `math/layout.zig` says.
pub const mathml =
    \\@namespace "http://www.w3.org/1998/Math/MathML";
    \\
    \\* {
    \\  font-size: math;
    \\  display: block math;
    \\  writing-mode: horizontal-tb !important;
    \\}
    \\math {
    \\  direction: ltr;
    \\  text-indent: 0;
    \\  letter-spacing: normal;
    \\  line-height: normal;
    \\  word-spacing: normal;
    \\  font-family: math;
    \\  font-size: inherit;
    \\  font-style: normal;
    \\  font-weight: normal;
    \\  display: inline math;
    \\  math-shift: normal;
    \\  math-style: compact;
    \\  math-depth: 0;
    \\}
    \\math[display="block" i] {
    \\  display: block math;
    \\  math-style: normal;
    \\}
    \\math[display="inline" i] {
    \\  display: inline math;
    \\  math-style: compact;
    \\}
    \\
    \\semantics > :not(:first-child) { display: none; }
    \\maction > :not(:first-child) { display: none; }
    \\merror {
    \\  border: 1px solid red;
    \\  background-color: lightYellow;
    \\}
    \\mphantom { visibility: hidden; }
    \\
    \\mi { text-transform: math-auto; }
    \\
    \\mtable {
    \\  display: inline-table;
    \\  math-style: compact;
    \\}
    \\mtr { display: table-row; }
    \\mtd {
    \\  display: table-cell;
    \\  text-align: -webkit-center;
    \\  padding: 0.5ex 0.4em;
    \\}
    \\
    \\mfrac {
    \\  padding-inline-start: 1px;
    \\  padding-inline-end: 1px;
    \\}
    \\mfrac > * {
    \\  math-depth: auto-add;
    \\  math-style: compact;
    \\}
    \\mfrac > :nth-child(2) { math-shift: compact; }
    \\
    \\mroot > :not(:first-child) {
    \\  math-depth: add(2);
    \\  math-style: compact;
    \\}
    \\mroot, msqrt { math-shift: compact; }
    \\msub > :not(:first-child),
    \\msup > :not(:first-child),
    \\msubsup > :not(:first-child),
    \\mmultiscripts > :not(:first-child),
    \\munder > :not(:first-child),
    \\mover > :not(:first-child),
    \\munderover > :not(:first-child) {
    \\  math-depth: add(1);
    \\  math-style: compact;
    \\}
    \\munder[accentunder="true" i] > :nth-child(2),
    \\mover[accent="true" i] > :nth-child(2),
    \\munderover[accentunder="true" i] > :nth-child(2),
    \\munderover[accent="true" i] > :nth-child(3) {
    \\  font-size: inherit;
    \\}
    \\msub > :nth-child(2),
    \\msubsup > :nth-child(2),
    \\mmultiscripts > :nth-child(even),
    \\mmultiscripts > mprescripts ~ :nth-child(odd),
    \\mover[accent="true" i] > :first-child,
    \\munderover[accent="true" i] > :first-child {
    \\  math-shift: compact;
    \\}
    \\mmultiscripts > mprescripts ~ :nth-child(even) { math-shift: inherit; }
    \\
;

/// The rules for every page.
pub const standard =
    \\@namespace "http://www.w3.org/1999/xhtml";
    \\
    \\/* 15.3.1 Hidden elements */
    \\area, base, basefont, datalist, head, link, meta, noembed,
    \\noframes, param, rp, script, style, template, title {
    \\  display: none;
    \\}
    \\[hidden]:not([hidden=until-found i]):not(embed) { display: none; }
    \\frameset, frame { display: block; }
    \\[hidden=until-found i]:not(embed) { content-visibility: hidden; }
    \\embed[hidden] { display: inline; height: 0; width: 0; }
    \\input[type=hidden i] { display: none !important; }
    \\@media (scripting) { noscript { display: none !important; } }
    \\
    \\/* 15.3.2 The page */
    \\html, body { display: block; }
    \\body { margin: 8px; }
    \\
    \\/* 15.3.3 Flow content */
    \\address, blockquote, center, dialog, div, figure, figcaption, footer, form,
    \\header, hr, legend, listing, main, p, plaintext, pre, search, xmp {
    \\  display: block;
    \\}
    \\center { text-align: -webkit-center; }
    \\blockquote, figure, listing, p, plaintext, pre, xmp {
    \\  margin-block: 1em;
    \\}
    \\blockquote, figure { margin-inline: 40px; }
    \\address { font-style: italic; }
    \\listing, plaintext, pre, xmp {
    \\  font-family: monospace; white-space: pre;
    \\}
    \\dialog:not([open]) { display: none; }
    \\dialog {
    \\  position: absolute;
    \\  inset-inline-start: 0; inset-inline-end: 0;
    \\  width: fit-content;
    \\  height: fit-content;
    \\  margin: auto;
    \\  border: solid;
    \\  padding: 1em;
    \\  background-color: Canvas;
    \\  color: CanvasText;
    \\}
    \\dialog:modal {
    \\  position: fixed;
    \\  overflow: auto;
    \\  inset-block: 0;
    \\  max-width: calc(100% - 6px - 2em);
    \\  max-height: calc(100% - 6px - 2em);
    \\}
    \\::backdrop { display: block; position: fixed; inset: 0; }
    \\dialog::backdrop { background: rgba(0,0,0,0.1); }
    \\[popover]:not(:popover-open):not(dialog[open]) { display: none; }
    \\dialog:popover-open { display: block; }
    \\[popover] {
    \\  position: fixed;
    \\  inset: 0;
    \\  width: fit-content;
    \\  height: fit-content;
    \\  margin: auto;
    \\  border: solid;
    \\  padding: 0.25em;
    \\  overflow: auto;
    \\  color: CanvasText;
    \\  background-color: Canvas;
    \\}
    \\:popover-open:not(dialog)::backdrop { pointer-events: none !important; }
    \\slot { display: contents; }
    \\
    \\/* 15.3.4 Phrasing content */
    \\cite, dfn, em, i, var { font-style: italic; }
    \\b, strong { font-weight: bolder; }
    \\code, kbd, samp, tt { font-family: monospace; }
    \\big { font-size: larger; }
    \\small { font-size: smaller; }
    \\sub { vertical-align: sub; }
    \\sup { vertical-align: super; }
    \\sub, sup { line-height: normal; font-size: smaller; }
    \\/* Chrome 159's html.css as it is (1.64): no rule for rb or rtc - an
    \\   rb is inline, its run of them one base that an rt after it spans
    \\   whole (1.63); an rtc is inline, and the rts in it, not children
    \\   of a ruby, are inline text of the ruby's size. White space and
    \\   unicode-bidi as inherited; an annotation never wraps all the same
    \\   (flow.zig lays one out as wide as its content). `line-height:
    \\   normal`, not the standard's 1: an annotation is as high as the em
    \\   boxes of its text, whatever its line height (line.zig's
    \\   `heightOf`). */
    \\ruby, rt { text-indent: 0; }
    \\ruby { display: ruby; }
    \\rt { line-height: normal; text-emphasis: none; }
    \\ruby > rt { display: ruby-text; font-size: 50%; text-align: start; }
    \\:link { color: #0000EE; }
    \\:visited { color: #551A8B; }
    \\:link:active, :visited:active { color: #FF0000; }
    \\:link, :visited { text-decoration: underline; cursor: pointer; }
    \\:focus-visible { outline: auto 1px light-dark(#101010, #EEEEEE); }
    \\:any-link:focus-visible { outline-offset: 1px; }
    \\input:is([type=checkbox i], [type=radio i]):focus-visible { outline-offset: 2px; }
    \\mark { background: yellow; color: black; }
    \\abbr[title], acronym[title] { text-decoration: dotted underline; }
    \\ins, u { text-decoration: underline; }
    \\del, s, strike { text-decoration: line-through; }
    \\q::before { content: open-quote; }
    \\q::after { content: close-quote; }
    \\nobr { white-space: nowrap; }
    \\nobr wbr { white-space: normal; }
    \\
    \\/* 15.3.5 Bidirectional text */
    \\[dir]:dir(ltr), bdi:dir(ltr), input[type=tel i]:dir(ltr) { direction: ltr; }
    \\[dir]:dir(rtl), bdi:dir(rtl) { direction: rtl; }
    \\address, blockquote, center, div, figure, figcaption, footer, form, header, hr,
    \\legend, listing, main, p, plaintext, pre, summary, xmp, article, aside, h1, h2,
    \\h3, h4, h5, h6, hgroup, nav, section, search, table, caption, colgroup, col,
    \\thead, tbody, tfoot, tr, td, th, dir, dd, dl, dt, menu, ol, ul, li, bdi, output,
    \\[dir=ltr i], [dir=rtl i], [dir=auto i] {
    \\  unicode-bidi: isolate;
    \\}
    \\bdo, bdo[dir] { unicode-bidi: isolate-override; }
    \\input[dir=auto i]:is([type=search i], [type=tel i], [type=url i],
    \\[type=email i]), textarea[dir=auto i], pre[dir=auto i] {
    \\  unicode-bidi: plaintext;
    \\}
    \\
    \\/* 15.3.6 Sections and headings */
    \\article, aside, h1, h2, h3, h4, h5, h6, hgroup, nav, section {
    \\  display: block;
    \\}
    \\h1 { margin-block: 0.67em; font-size: 2.00em; font-weight: bold; }
    \\h2 { margin-block: 0.83em; font-size: 1.50em; font-weight: bold; }
    \\h3 { margin-block: 1.00em; font-size: 1.17em; font-weight: bold; }
    \\h4 { margin-block: 1.33em; font-size: 1.00em; font-weight: bold; }
    \\h5 { margin-block: 1.67em; font-size: 0.83em; font-weight: bold; }
    \\h6 { margin-block: 2.33em; font-size: 0.67em; font-weight: bold; }
    \\
    \\/* 15.3.7 Lists */
    \\dir, dd, dl, dt, menu, ol, ul { display: block; }
    \\li { display: list-item; text-align: -webkit-match-parent; }
    \\dir, dl, menu, ol, ul { margin-block: 1em; }
    \\:is(dir, dl, menu, ol, ul) :is(dir, dl, menu, ol, ul) {
    \\  margin-block: 0;
    \\}
    \\dd { margin-inline-start: 40px; }
    \\dir, menu, ol, ul { padding-inline-start: 40px; }
    \\ol, ul, menu { counter-reset: list-item; }
    \\ol { list-style-type: decimal; }
    \\dir, menu, ul { list-style-type: disc; }
    \\:is(dir, menu, ol, ul) :is(dir, menu, ul) {
    \\  list-style-type: circle;
    \\}
    \\:is(dir, menu, ol, ul) :is(dir, menu, ol, ul) :is(dir, menu, ul) {
    \\  list-style-type: square;
    \\}
    \\/* CSS Lists 3, 3.1: every user agent's rule for the markers -
    \\   an outside one's white-space set apart (build.zig's
    \\   outsideSpaces), as Chrome 159 has it (since 1.78). */
    \\::marker {
    \\  unicode-bidi: isolate;
    \\  font-variant-numeric: tabular-nums;
    \\  text-transform: none;
    \\}
    \\/* The same for the markers of a ::before and an ::after (css.library
    \\   1.48's ::before::marker), which Chrome 159 gives them though
    \\   ::marker alone does not reach them; a rule of its own, which an
    \\   older css.library drops alone (since 1.78). */
    \\::before::marker, ::after::marker {
    \\  unicode-bidi: isolate;
    \\  font-variant-numeric: tabular-nums;
    \\  text-transform: none;
    \\}
    \\
    \\/* 15.3.8 Tables */
    \\table { display: table; }
    \\caption { display: table-caption; }
    \\colgroup, colgroup[hidden] { display: table-column-group; }
    \\col, col[hidden] { display: table-column; }
    \\thead, thead[hidden] { display: table-header-group; }
    \\tbody, tbody[hidden] { display: table-row-group; }
    \\tfoot, tfoot[hidden] { display: table-footer-group; }
    \\tr, tr[hidden] { display: table-row; }
    \\td, th { display: table-cell; }
    \\colgroup[hidden], col[hidden], thead[hidden], tbody[hidden],
    \\tfoot[hidden], tr[hidden] {
    \\  visibility: collapse;
    \\}
    \\table {
    \\  box-sizing: border-box;
    \\  border-spacing: 2px;
    \\  border-collapse: separate;
    \\  text-indent: initial;
    \\}
    \\td, th { padding: 1px; }
    \\th { font-weight: bold; text-align: -internal-center; }
    \\caption { text-align: -webkit-center; }
    \\thead, tbody, tfoot, table > tr { vertical-align: middle; }
    \\tr, td, th { vertical-align: inherit; }
    \\thead, tbody, tfoot, tr { border-color: inherit; }
    \\table[rules=none i], table[rules=groups i], table[rules=rows i],
    \\table[rules=cols i], table[rules=all i], table[frame=void i],
    \\table[frame=above i], table[frame=below i], table[frame=hsides i],
    \\table[frame=lhs i], table[frame=rhs i], table[frame=vsides i],
    \\table[frame=box i], table[frame=border i] {
    \\  border-color: black;
    \\}
    \\:is(table, thead, tbody, tfoot, tr) > form { display: none !important; }
    \\
    \\/* 15.3.10 Form controls */
    \\input, select, button, textarea {
    \\  letter-spacing: initial;
    \\  word-spacing: initial;
    \\  line-height: initial;
    \\  text-transform: initial;
    \\  text-indent: initial;
    \\  text-shadow: initial;
    \\  appearance: auto;
    \\}
    \\input:not([type=image i], [type=range i], [type=checkbox i], [type=radio i]) {
    \\  overflow: clip !important;
    \\  overflow-clip-margin: 0 !important;
    \\}
    \\input, select, textarea { text-align: initial; }
    \\:autofill { field-sizing: fixed !important; }
    \\input:is([type=reset i], [type=button i], [type=submit i]), button {
    \\  text-align: center;
    \\}
    \\input, button { display: inline-block; }
    \\input[type=hidden i], input[type=file i], input[type=image i] {
    \\  appearance: none;
    \\}
    \\input:is([type=radio i], [type=checkbox i], [type=reset i], [type=button i],
    \\[type=submit i], [type=color i], [type=search i]), select, button {
    \\  box-sizing: border-box;
    \\}
    \\textarea { white-space: pre-wrap; }
    \\
    \\/* The fields' look, which the standard leaves to the browser: Blink's
    \\   (its html.css), the small control font 13.333px. */
    \\input {
    \\  padding-block: 1px;
    \\  padding-inline: 2px;
    \\  border: 2px inset light-dark(rgb(118, 118, 118), rgb(133, 133, 133));
    \\  background-color: Field;
    \\  color: FieldText;
    \\  font: 13.333333px sans-serif;
    \\  cursor: text;
    \\}
    \\textarea {
    \\  display: inline-block;
    \\  font: 13.333333px monospace;
    \\  border: 1px solid light-dark(rgb(118, 118, 118), rgb(133, 133, 133));
    \\  background-color: Field;
    \\  color: FieldText;
    \\  padding: 2px;
    \\  overflow: auto;
    \\  overflow-wrap: break-word;
    \\  resize: both;
    \\  cursor: text;
    \\}
    \\input:is([type=button i], [type=submit i], [type=reset i]), button,
    \\input[type=file i]::file-selector-button {
    \\  padding-block: 1px;
    \\  padding-inline: 6px;
    \\  border: 2px outset ButtonBorder;
    \\  background-color: ButtonFace;
    \\  color: ButtonText;
    \\  font: 13.333333px sans-serif;
    \\  cursor: default;
    \\  box-sizing: border-box;
    \\}
    \\input[type=file i]::file-selector-button {
    \\  appearance: auto;
    \\  display: inline-block;
    \\  margin-inline-end: 4px;
    \\  text-align: center;
    \\}
    \\input[type=file i] {
    \\  border: initial;
    \\  padding: initial;
    \\  background-color: transparent;
    \\  color: inherit;
    \\  cursor: default;
    \\  text-overflow: ellipsis;
    \\}
    \\input[type=image i] {
    \\  border: initial;
    \\  padding: initial;
    \\  background-color: initial;
    \\  cursor: pointer;
    \\}
    \\input:is([type=checkbox i], [type=radio i], [type=range i]) {
    \\  padding: initial;
    \\  border: initial;
    \\  background-color: initial;
    \\  cursor: default;
    \\}
    \\input[type=checkbox i] { margin: 3px 3px 3px 4px; }
    \\input[type=radio i] { margin: 3px 3px 0 5px; }
    \\input[type=range i] { margin: 2px; color: #9d968e; }
    \\input[type=color i] {
    \\  inline-size: 50px;
    \\  block-size: 27px;
    \\  border: 1px solid light-dark(rgb(118, 118, 118), rgb(133, 133, 133));
    \\  padding: 1px 2px;
    \\  background-color: ButtonFace;
    \\  cursor: default;
    \\}
    \\input::placeholder, textarea::placeholder {
    \\  color: light-dark(#757575, #a9a9a9);
    \\}
    \\/* Disabled - its own `disabled` or a disabled fieldset's -, greyed as
    \\   Blink's html.css greys it (since 1.57). */
    \\input:disabled, textarea:disabled {
    \\  cursor: default;
    \\  background-color: light-dark(rgba(239, 239, 239, 0.3), rgba(59, 59, 59, 0.3));
    \\  border-color: rgba(118, 118, 118, 0.3);
    \\  color: light-dark(#545454, #aaaaaa);
    \\}
    \\input:is([type=checkbox i], [type=file i], [type=hidden i], [type=image i],
    \\[type=radio i], [type=range i]):disabled {
    \\  background-color: initial;
    \\}
    \\input[type=range i]:disabled { color: #c5c5c5; }
    \\input:is([type=button i], [type=submit i], [type=reset i], [type=color i]):disabled,
    \\input[type=file i]:disabled::file-selector-button, button:disabled {
    \\  background-color: light-dark(rgba(239, 239, 239, 0.3), rgba(19, 1, 1, 0.3));
    \\  border-color: light-dark(rgba(118, 118, 118, 0.3), rgba(195, 195, 195, 0.3));
    \\  color: light-dark(rgba(16, 16, 16, 0.3), rgba(255, 255, 255, 0.3));
    \\}
    \\/* A scroll container's markers and buttons (CSS Overflow 5's 3 and
    \\   4), as Chrome 159 styles them: its group a block of its own size
    \\   and layout containment, a marker a link, a button a `<button>`,
    \\   greyed where it cannot scroll (since 1.77). Rules of their own:
    \\   a css.library before 1.47 drops them, not the rules above. */
    \\::scroll-marker-group { display: block; contain: size layout; }
    \\::scroll-marker, ::column::scroll-marker {
    \\  color: #0000EE;
    \\  text-decoration: underline;
    \\  cursor: pointer;
    \\}
    \\::scroll-button(*) {
    \\  letter-spacing: initial;
    \\  word-spacing: initial;
    \\  line-height: initial;
    \\  text-transform: initial;
    \\  text-indent: initial;
    \\  text-shadow: initial;
    \\  appearance: auto;
    \\  display: inline-block;
    \\  text-align: center;
    \\  padding-block: 1px;
    \\  padding-inline: 6px;
    \\  border: 2px outset ButtonBorder;
    \\  background-color: ButtonFace;
    \\  color: ButtonText;
    \\  font: 13.333333px sans-serif;
    \\  cursor: default;
    \\  box-sizing: border-box;
    \\}
    \\::scroll-marker:focus-visible, ::column::scroll-marker:focus-visible { outline: auto 1px light-dark(#101010, #EEEEEE); outline-offset: 1px; }
    \\::scroll-button(*):focus-visible { outline: auto 1px light-dark(#101010, #EEEEEE); }
    \\::scroll-button(*):disabled {
    \\  background-color: light-dark(rgba(239, 239, 239, 0.3), rgba(19, 1, 1, 0.3));
    \\  border-color: light-dark(rgba(118, 118, 118, 0.3), rgba(195, 195, 195, 0.3));
    \\  color: light-dark(rgba(16, 16, 16, 0.3), rgba(255, 255, 255, 0.3));
    \\}
    \\select {
    \\  display: inline-block;
    \\  border: 1px solid light-dark(rgb(118, 118, 118), rgb(133, 133, 133));
    \\  border-radius: 0;
    \\  background-color: Field;
    \\  color: FieldText;
    \\  font: 13.333333px sans-serif;
    \\  white-space: pre;
    \\  cursor: default;
    \\}
    \\select[multiple], select[size]:not([size="0"], [size="1"]) {
    \\  overflow-x: hidden;
    \\  overflow-y: scroll;
    \\  vertical-align: text-bottom;
    \\  white-space: nowrap;
    \\  user-select: none;
    \\}
    \\optgroup { display: block; font-weight: bolder; }
    \\option {
    \\  display: block;
    \\  font-weight: normal;
    \\  padding-block: 0 1px;
    \\  padding-inline: 2px;
    \\  white-space: nowrap;
    \\  min-block-size: 1.2em;
    \\}
    \\optgroup option::before { content: "\a0\a0\a0\a0"; }
    \\select:open option:disabled { color: GrayText; }
    \\select:open option:checked {
    \\  background-color: SelectedItem;
    \\  color: SelectedItemText;
    \\}
    \\select:is([multiple], [size]) option:checked {
    \\  background-color: light-dark(#cecece, #545454);
    \\  color: light-dark(#000, #fff);
    \\}
    \\select:disabled {
    \\  opacity: 0.7;
    \\  border-color: rgba(118, 118, 118, 0.3);
    \\}
    \\select:disabled, optgroup:disabled, option:disabled, select:disabled option,
    \\optgroup:disabled option {
    \\  color: light-dark(GrayText, #aaa);
    \\}
    \\select:is([multiple], [size]):disabled option:checked,
    \\select:is([multiple], [size]) option:checked:disabled {
    \\  color: light-dark(gray, #aaa);
    \\}
    \\/* A select of `appearance: base-select` (since 1.77), as Chrome 159's
    \\   sheet has it: what `:-internal-base-select` matches, the select
    \\   and what is in it, the cascade works out - the select's own
    \\   appearance cascaded first. Its button a box of its content, its
    \\   first child `<button>` that content, its picker below it while it
    \\   is open; a list of `size` or `multiple` lists what it holds. */
    \\select:-internal-base-select {
    \\  display: inline-flex;
    \\  box-sizing: border-box;
    \\  border: 1px solid currentColor;
    \\  border-radius: 0.5em;
    \\  padding-block: 0.25em;
    \\  padding-inline: 0.5em;
    \\  gap: 0.5em;
    \\  background-color: transparent;
    \\  color: inherit;
    \\  font: inherit;
    \\  text-align: inherit;
    \\  white-space: normal;
    \\  cursor: auto;
    \\  user-select: none;
    \\  min-inline-size: 24px;
    \\  min-block-size: max(24px, 1lh);
    \\}
    \\select:-internal-base-select:disabled {
    \\  color: color-mix(currentColor 50%, transparent);
    \\  border-color: currentColor;
    \\  opacity: 1;
    \\}
    \\select:-internal-base-select:enabled:hover { background-color: color-mix(currentColor 10%, transparent); }
    \\select:-internal-base-select:enabled:active { background-color: color-mix(currentColor 20%, transparent); }
    \\select:-internal-base-select:is([multiple], [size]:not([size="0"], [size="1"])) {
    \\  display: inline-block;
    \\  overflow: auto;
    \\  border: 1px solid;
    \\  border-radius: 0;
    \\  padding: 0;
    \\  gap: normal;
    \\  vertical-align: baseline;
    \\  white-space: normal;
    \\  field-sizing: content;
    \\  box-sizing: content-box;
    \\  block-size: calc(max(24px, 1lh) * attr(size type(<integer>), 4));
    \\}
    \\select:-internal-base-select > button:first-child {
    \\  display: contents;
    \\  appearance: none;
    \\  color: inherit;
    \\  font: inherit;
    \\}
    \\select:-internal-base-select::picker-icon {
    \\  display: block;
    \\  content: counter(fake-counter-name, disclosure-open);
    \\  margin-inline-start: auto;
    \\}
    \\select:-internal-base-select::picker(select) {
    \\  display: none;
    \\  position: fixed;
    \\  box-sizing: border-box;
    \\  border: 1px solid;
    \\  padding: 0;
    \\  margin: 0;
    \\  inset: auto;
    \\  color: CanvasText;
    \\  background-color: Canvas;
    \\  min-block-size: 1lh;
    \\  overflow: auto;
    \\  width: fit-content;
    \\  height: fit-content;
    \\  user-select: none;
    \\}
    \\select:-internal-base-select:open::picker(select) { display: block; }
    \\select:-internal-base-select option {
    \\  display: flex;
    \\  align-items: center;
    \\  gap: 0.5em;
    \\  padding-block: 0;
    \\  padding-inline: 0.5em;
    \\  min-inline-size: 24px;
    \\  min-block-size: max(24px, 1lh);
    \\  white-space: nowrap;
    \\  user-select: none;
    \\}
    \\select:-internal-base-select option:checked { background-color: transparent; color: inherit; }
    \\select:-internal-base-select option::checkmark { content: "\2713" / ""; }
    \\select:-internal-base-select option:not(:checked)::checkmark { visibility: hidden; }
    \\select:-internal-base-select optgroup option::before { content: none; }
    \\select:-internal-base-select:disabled option,
    \\select:-internal-base-select:disabled option:checked,
    \\select:-internal-base-select optgroup:disabled { color: inherit; }
    \\select:-internal-base-select:enabled option:disabled,
    \\select:-internal-base-select:enabled optgroup:disabled > legend {
    \\  color: color-mix(currentColor 50%, transparent);
    \\}
    \\select:-internal-base-select option:enabled:hover { background-color: color-mix(currentColor 10%, transparent); }
    \\select:-internal-base-select option:enabled:active { background-color: color-mix(currentColor 20%, transparent); }
    \\select:-internal-base-select optgroup { display: block; font-weight: bolder; }
    \\select:-internal-base-select legend {
    \\  font-weight: bolder;
    \\  padding-inline: 0.5em;
    \\  min-block-size: 1lh;
    \\}
    \\geolocation, usermedia, microphone, camera, install, permission {
    \\  display: inline-block;
    \\  vertical-align: middle;
    \\  background-color: rgb(239, 239, 239);
    \\  border: 1px solid black;
    \\  border-radius: 3px;
    \\  padding: 8px 16px;
    \\  cursor: pointer;
    \\}
    \\geolocation, usermedia, microphone, camera, install {
    \\  min-block-size: 1em;
    \\  max-block-size: 3em;
    \\  min-inline-size: fit-content;
    \\}
    \\geolocation::permission-icon, usermedia::permission-icon, microphone::permission-icon, camera::permission-icon, install::permission-icon {
    \\  display: block;
    \\  block-size: 1.3em;
    \\  margin-inline-end: 5px;
    \\  fill: currentColor;
    \\  fill-rule: evenodd;
    \\}
    \\meter, progress {
    \\  box-sizing: border-box;
    \\  display: inline-block;
    \\  block-size: 1em;
    \\  vertical-align: -0.2em;
    \\}
    \\meter { inline-size: 5em; }
    \\progress { inline-size: 10em; }
    \\
    \\/* 15.3.11 The hr element */
    \\hr {
    \\  color: gray;
    \\  border-style: inset;
    \\  border-width: 1px;
    \\  margin-block: 0.5em;
    \\  margin-inline: auto;
    \\  overflow: hidden;
    \\}
    \\
    \\/* 15.3.12 The fieldset and legend elements */
    \\fieldset {
    \\  display: block;
    \\  margin-inline: 2px;
    \\  border: groove 2px ThreeDFace;
    \\  padding-block: 0.35em 0.625em;
    \\  padding-inline: 0.75em;
    \\  min-inline-size: min-content;
    \\}
    \\legend { padding-inline: 2px; }
    \\
    \\/* 15.4 Replaced elements */
    \\iframe { border: 2px inset; }
    \\video { object-fit: contain; }
    \\/* A sound shows its controls alone, as Chrome's sheet sizes them
    \\   (since 1.58). */
    \\audio:not([controls]) { display: none !important; }
    \\audio { width: 300px; height: 54px; }
    \\/* A video's cues as Chrome's sheet styles them: on a dark ground,
    \\   their lines as high as their font makes them, what is still to
    \\   come grey (since 1.58). */
    \\::cue { background-color: rgba(0, 0, 0, 0.8); line-height: normal; }
    \\::cue(|*:future) { color: gray; }
    \\/* WebVTT's bold, italic and underline objects and ruby text, in no
    \\   namespace, as HTML's `<b>`, `<i>`, `<u>` and `<rt>` are drawn
    \\   (WebVTT 1's 7.4) - the ruby text as high as its font makes it,
    \\   its line height the cue's, as Chrome 158 has a cue's (since
    \\   1.61). */
    \\::cue(|b) { font-weight: bold; }
    \\::cue(|i) { font-style: italic; }
    \\::cue(|u) { text-decoration: underline; }
    \\::cue(|rt) { font-size: 50%; text-wrap-mode: nowrap; }
    \\/* A picture cut off at its content box, as the browsers have it
    \\   (CSS Overflow 3: overflow applies to replaced elements). */
    \\img, video, canvas, embed, object { overflow: clip; overflow-clip-margin: content-box; }
    \\
    \\/* 15.5.4 The details and summary elements */
    \\details, summary { display: block; }
    \\details > summary:first-of-type {
    \\  display: list-item;
    \\  counter-increment: list-item 0;
    \\  list-style: disclosure-closed inside;
    \\}
    \\details[open] > summary:first-of-type {
    \\  list-style-type: disclosure-open;
    \\}
    \\/* What it holds but its summary: hidden (content-visibility) where it
    \\   is not open - the layout's, as nothing reads content-visibility. */
    \\details::details-content {
    \\  display: block;
    \\  content-visibility: hidden;
    \\}
    \\details[open]::details-content { content-visibility: visible; }
    \\
    \\/* 15.5.12 The marquee element */
    \\marquee {
    \\  display: inline-block;
    \\  text-align: initial;
    \\  overflow: hidden !important;
    \\  white-space: nowrap;
    \\  width: stretch;
    \\}
    \\marquee[direction=up i], marquee[direction=down i] { white-space: initial; }
    \\
    \\/* 15.5.13 The meter element, 15.5.14 the progress element */
    \\meter { appearance: auto; }
    \\progress { appearance: auto; }
    \\
;

/// The margins Blink's sheet (`html.css`) gives in `__qem`, an em that a
/// body or a table cell in quirks mode passes over at its start and its
/// end (since 1.74, css.library 1.44): a page in quirks mode's besides,
/// after the standard's - in another mode they are the same ems.
pub const margin_quirks =
    \\@namespace "http://www.w3.org/1999/xhtml";
    \\p, listing, plaintext, pre, xmp { margin-block: 1__qem; }
    \\blockquote, dir, dl, menu, ol, ul { margin-block-start: 1__qem; }
    \\h1 { margin-block-start: 0.67__qem; }
    \\h2 { margin-block-start: 0.83__qem; }
    \\h3 { margin-block-start: 1__qem; }
    \\h4 { margin-block-start: 1.33__qem; }
    \\h5 { margin-block-start: 1.67__qem; }
    \\h6 { margin-block-start: 2.33__qem; }
;

/// The rules for a page in quirks mode besides. A table's colour is the
/// body's (`-internal-quirk-inherit`, Blink's, since 1.74 - css.library
/// 1.44 reads it, an older one passes over the declaration).
pub const quirks =
    \\@namespace "http://www.w3.org/1999/xhtml";
    \\form { margin-block-end: 1em; }
    \\table {
    \\  font-weight: initial;
    \\  font-style: initial;
    \\  font-variant: initial;
    \\  font-size: initial;
    \\  line-height: initial;
    \\  white-space: initial;
    \\  text-align: initial;
    \\  color: -internal-quirk-inherit;
    \\}
    \\input:not([type=image i]), textarea { box-sizing: border-box; }
    \\img[align=left i] { margin-right: 3px; }
    \\img[align=right i] { margin-left: 3px; }
    \\
;

/// The system's look for documents (decision B): what a page with no
/// look of its own is shown in.
pub const System = struct {
    /// The family documents are read in and the one listings are, each
    /// as CSS names it; null for `sans-serif` and `monospace`.
    document: ?[]const u8 = null,
    code: ?[]const u8 = null,
    /// `medium` for text, and for listings, in CSS pixels: the two
    /// fonts' ems.
    font_size: f32 = 16,
    monospace_size: f32 = 13,
};

/// Whether the page under `top` has a look of its own: a style sheet,
/// a `style` attribute, or a colour its attributes give - `bgcolor`,
/// `text`, a link's colours, a `<font color>`, a `background` -; such a
/// page is written against the standard's defaults. SVG's and MathML's
/// are their pictures', not the page's.
pub fn ownLook(top: *const Node) bool {
    var at = top.first;
    while (at) |n| : (at = tree.nextInTree(n, top)) {
        if (n.kind != tree.ELEMENT or n.space != tree.NS_HTML) continue;
        if (tree.attribute(n, "style") != null) return true;
        switch (tree.tagIn(n)) {
            .style => return true,
            .link => if (tree.attributeValue(n, "rel")) |rel| {
                var words = mem.tokenizeAny(u8, rel, " \t\n\r\x0C");
                while (words.next()) |w| {
                    if (ascii.eqlIgnoreCase(w, "stylesheet")) return true;
                }
            },
            .body => for ([_][]const u8{ "bgcolor", "text", "link", "vlink", "alink", "background" }) |name| {
                if (tree.attribute(n, name) != null) return true;
            },
            .table, .thead, .tbody, .tfoot, .tr, .td, .th => {
                if (tree.attribute(n, "bgcolor") != null or tree.attribute(n, "background") != null) return true;
            },
            .font, .hr => if (tree.attribute(n, "color") != null) return true,
            .marquee => if (tree.attribute(n, "bgcolor") != null) return true,
            else => {},
        }
    }
    return false;
}

/// The system's look as a sheet into `out`: GitHub's, as text.datatype
/// draws a document - its spaces in the root's em, which is the
/// document font's, its inks dark where the user prefers a dark scheme.
pub fn writeSystem(memory: Memory, out: *List(u8), system: System) memory_mod.Error!void {
    try out.appendSlice(memory, system_inks);
    try out.appendSlice(memory, "body { font-family: ");
    if (system.document) |name| {
        try writeString(memory, out, name);
        try out.appendSlice(memory, ", ");
    }
    try out.appendSlice(memory, "sans-serif; }\n");
    // A listing in its own family at its own size; in `monospace` alone,
    // `monospace`'s medium is its size already.
    try out.appendSlice(memory, "code, kbd, samp, tt, pre, listing, plaintext, xmp { font-family: ");
    if (system.code) |name| {
        try writeString(memory, out, name);
        var room: [48]u8 = undefined;
        const share = if (system.font_size > 0) system.monospace_size / system.font_size * 100 else 100;
        try out.appendSlice(memory, numeral.bufPrint(&room, ", monospace; font-size: {d:.2}%; }}\n", .{share}).?);
    } else try out.appendSlice(memory, "monospace; }\n");
    try out.appendSlice(memory, system_spaces);
}

/// `text` as a CSS string.
fn writeString(memory: Memory, out: *List(u8), text: []const u8) memory_mod.Error!void {
    try out.append(memory, '"');
    for (text) |c| switch (c) {
        '"', '\\' => {
            try out.append(memory, '\\');
            try out.append(memory, c);
        },
        '\n', '\r', '\x0C' => try out.appendSlice(memory, "\\a "),
        else => try out.append(memory, c),
    };
    try out.append(memory, '"');
}

/// text.datatype's inks: the page, its text, muted text, borders,
/// rules, a listing's ground, code's, links.
const system_inks =
    \\@namespace "http://www.w3.org/1999/xhtml";
    \\:root {
    \\  color-scheme: light dark;
    \\  --page: #ffffff; --text: #1f2328; --muted: #59636e; --border: #d1d9e0;
    \\  --rule: #dde3e8; --subtle: #f6f8fa; --code: #eff1f3; --link: #0969da;
    \\}
    \\@media (prefers-color-scheme: dark) {
    \\  :root {
    \\    --page: #0d1117; --text: #f0f6fc; --muted: #9198a1; --border: #3d444d;
    \\    --rule: #2f353d; --subtle: #151b23; --code: #1f232a; --link: #4493f8;
    \\  }
    \\}
    \\html { background-color: var(--page); color: var(--text); }
    \\
;

/// GitHub's spaces, in the document font's em.
const system_spaces =
    \\body { margin: 0; padding: 1.5rem; line-height: 1.5; overflow-wrap: break-word; }
    \\body > :first-child { margin-top: 0; }
    \\body > :last-child { margin-bottom: 0; }
    \\h1, h2, h3, h4, h5, h6 {
    \\  margin-top: 1.5rem; margin-bottom: 1rem; font-weight: 600; line-height: 1.25;
    \\}
    \\h1 { font-size: 2em; padding-bottom: .3em; border-bottom: 1px solid var(--rule); }
    \\h2 { font-size: 1.5em; padding-bottom: .3em; border-bottom: 1px solid var(--rule); }
    \\h3 { font-size: 1.25em; }
    \\h4 { font-size: 1em; }
    \\h5 { font-size: .875em; }
    \\h6 { font-size: .85em; color: var(--muted); }
    \\p, blockquote, ul, ol, dl, table, pre, details, figure { margin-top: 0; margin-bottom: 1rem; }
    \\:any-link, :any-link:active { color: var(--link); text-decoration: none; }
    \\blockquote {
    \\  margin-left: 0; margin-right: 0; padding: 0 1rem;
    \\  color: var(--muted); border-left: .25rem solid var(--border);
    \\}
    \\blockquote > :first-child { margin-top: 0; }
    \\blockquote > :last-child { margin-bottom: 0; }
    \\ul, ol { padding-left: 2rem; }
    \\li:has(> input[type=checkbox]:first-child) { list-style-type: none; }
    \\li > input[type=checkbox]:first-child { margin: 0 .2em .25em -1.4em; vertical-align: middle; }
    \\:is(ul, ol) :is(ul, ol) { margin-top: 0; margin-bottom: 0; }
    \\:is(ul, ol) ol { list-style-type: lower-roman; }
    \\:is(ul, ol) :is(ul, ol) ol { list-style-type: lower-alpha; }
    \\li + li { margin-top: .25rem; }
    \\dl { padding: 0; }
    \\dt { margin-top: 1rem; font-style: italic; font-weight: 600; }
    \\dd { margin-left: 0; margin-bottom: 1rem; padding: 0 1rem; }
    \\code, tt { padding: .2em .4em; background-color: var(--code); border-radius: 6px; }
    \\pre {
    \\  padding: 1rem; overflow: auto; line-height: 1.45;
    \\  background-color: var(--subtle); border-radius: 6px;
    \\}
    \\pre code, pre tt { padding: 0; font-size: 100%; background-color: transparent; }
    \\hr { height: .25rem; padding: 0; margin: 1.5rem 0; background-color: var(--border); border: 0; }
    \\table { border-spacing: 0; border-collapse: collapse; }
    \\td, th { padding: .375rem .8125rem; border: 1px solid var(--border); }
    \\th { font-weight: 600; }
    \\tr:nth-child(2n) { background-color: var(--subtle); }
    \\img { max-width: 100%; }
    \\
;
