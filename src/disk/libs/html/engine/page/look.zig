// SPDX-License-Identifier: MIT
//! The system's style sheets for a page (the plan's decision B): the
//! rules the HTML standard's rendering section (§15) gives every page,
//! which pages are written against, and those it gives a page in quirks
//! mode besides. What the standard says through presentational hints and
//! the layout itself - the `align` attribute, a `body`'s margins, a
//! `center`'s descendants - is `hints.zig`'s and the layout's.
//!
//! The rules are the standard's, written out here; the parts the engine
//! does not lay out yet (tables, forms, ruby) are read all the same, so
//! a later row finds them in place.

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
    \\ruby { display: ruby; }
    \\rt { display: ruby-text; }
    \\:link { color: #0000EE; }
    \\:visited { color: #551A8B; }
    \\:link:active, :visited:active { color: #FF0000; }
    \\:link, :visited { text-decoration: underline; cursor: pointer; }
    \\:focus-visible { outline: auto; }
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
    \\li { display: list-item; text-align: match-parent; }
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
    \\th { font-weight: bold; }
    \\caption { text-align: center; }
    \\thead, tbody, tfoot, table > tr { vertical-align: middle; }
    \\tr, td, th { vertical-align: inherit; }
    \\thead, tbody, tfoot, tr { border-color: inherit; }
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
    \\
    \\/* 15.5.12 The marquee element */
    \\marquee {
    \\  display: inline-block;
    \\  text-align: initial;
    \\  overflow: hidden !important;
    \\}
    \\
    \\/* 15.5.13 The meter element, 15.5.14 the progress element */
    \\meter { appearance: auto; }
    \\progress { appearance: auto; }
    \\
;

/// The rules for a page in quirks mode besides.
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
    \\}
    \\input:not([type=image i]), textarea { box-sizing: border-box; }
    \\img[align=left i] { margin-right: 3px; }
    \\img[align=right i] { margin-left: 3px; }
    \\
;
