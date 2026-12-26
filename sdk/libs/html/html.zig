// SPDX-License-Identifier: MIT
//! html.library's types: a page's bytes read into a tree, as the HTML
//! standard reads them, looked through, changed and written out again.
//!
//! **A document** holds one tree: the document's node, `node`, and every
//! node read or made for it, all from one memory pool, given back
//! together by `DisposeHTMLDocument`. `ParseHTMLTagList` and
//! `ReadHTMLFile` make one from bytes - as HTML with scripting off, or as
//! XML with `HTMLA_XML` - and a fragment read with `HTMLA_Context` is one
//! whose node holds what was read in that element.
//!
//! **A node** is one of the kinds `HTML_*` numbers, as the DOM numbers
//! them. Each knows its `parent` and holds its children as a list -
//! `first` to `last`, each with `next` and `prev` - in the order of the
//! page. An element has its local name, its namespace and its attributes;
//! a `template` its content, and an element a page gave a shadow root
//! with `<template shadowrootmode>` that root (`shadow`), each a node of
//! the kind `HTML_FRAGMENT` outside the tree. A program reads the fields
//! as it likes; it changes the tree only through the calls, which keep
//! the lists and the parents true.
//!
//! **Text** is UTF-8 throughout, whatever encoding the bytes came in:
//! every name, value and text ends in a NUL besides its length, and none
//! holds a NUL of its own - the standard reads one as U+FFFD or drops it.
//!
//! **A page** (since 1.1) is a document styled by css.library, laid out
//! for a viewport and drawn through graphics.library: `CreatePageTagList`
//! makes one of a document, `LayoutPage` lays it out, `DrawPage` draws a
//! part of it, and `HitPage`, `NodeBox` and `PageText` say what is
//! where. Its places are pixels from the page's top left corner. Since
//! 1.2 a program tells it what the user does: the element pointed at,
//! pressed, focused or gone to (`SetNodeState`), and the text marked
//! (`MarkPage`), each drawn as the page's style sheets say. Since 1.3
//! its text reads in both directions: each line put in the order it is
//! drawn in by Unicode's bidirectional algorithm, as `direction` and
//! `unicode-bidi` ask. Since 1.5 boxes are laid out in grids and
//! subgrids, as CSS Grid 2 has them. Since 1.6 a form's fields are laid
//! out and drawn as the browsers' are, in their states.

/// The name to open it by.
pub const HTMLNAME = "html.library";
/// The version a caller of this SDK asks for.
pub const HTML_VERSION = 1;

const utility = @import("../utility/utility.zig");
const css = @import("../css/css.zig");
const graphics = @import("../graphics/graphics.zig");

// --- what a node is ----------------------------------------------------------

/// An element: `name`, `space` (and `namespace`), `attributes`, children.
pub const HTML_ELEMENT: u32 = 1;
/// Text: `text`, `length` bytes. An XML CDATA section is text too, with
/// `HTMLNF_CDATA`.
pub const HTML_TEXT: u32 = 3;
/// A processing instruction: its target in `name`, its data in `text`.
pub const HTML_PI: u32 = 7;
/// A comment: `text`, `length` bytes.
pub const HTML_COMMENT: u32 = 8;
/// The document's node: the doctype, comments, processing instructions
/// and the root element, as its children.
pub const HTML_DOCUMENT: u32 = 9;
/// The doctype: `name`, and the public and system identifiers it gives,
/// each null where it gives none.
pub const HTML_DOCTYPE: u32 = 10;
/// A fragment outside the tree: a `template`'s content, a shadow root.
pub const HTML_FRAGMENT: u32 = 11;

// --- namespaces --------------------------------------------------------------

/// No namespace: most attributes, and an XML element that names none.
pub const HTMLNS_NONE: u32 = 0;
/// http://www.w3.org/1999/xhtml
pub const HTMLNS_HTML: u32 = 1;
/// http://www.w3.org/2000/svg
pub const HTMLNS_SVG: u32 = 2;
/// http://www.w3.org/1998/Math/MathML
pub const HTMLNS_MATHML: u32 = 3;
/// http://www.w3.org/1999/xlink
pub const HTMLNS_XLINK: u32 = 4;
/// http://www.w3.org/XML/1998/namespace
pub const HTMLNS_XML: u32 = 5;
/// http://www.w3.org/2000/xmlns/
pub const HTMLNS_XMLNS: u32 = 6;
/// Another namespace, which `namespace` names.
pub const HTMLNS_OTHER: u32 = 7;

// --- a node's flags ----------------------------------------------------------

/// Text read from an XML CDATA section.
pub const HTMLNF_CDATA: u32 = 1 << 0;
/// A shadow root that is closed: a page's script would not see it.
pub const HTMLNF_CLOSED: u32 = 1 << 1;
/// A shadow root that hands focus to its first focusable element.
pub const HTMLNF_DELEGATES_FOCUS: u32 = 1 << 2;
/// A shadow root copied with its host.
pub const HTMLNF_CLONABLE: u32 = 1 << 3;
/// A shadow root written out with its host when asked
/// (`HTMLFF_SHADOW_ROOTS`).
pub const HTMLNF_SERIALIZABLE: u32 = 1 << 4;
/// A shadow root whose slots are assigned by hand, not by name.
pub const HTMLNF_MANUAL_SLOTS: u32 = 1 << 5;

/// One node of a document. Read its fields; change them only through the
/// calls.
pub const Node = extern struct {
    /// `HTML_*`.
    kind: u32,
    /// `HTMLNF_*`.
    flags: u32 = 0,
    /// The node it is in: its parent, the document's node for the root
    /// element; null for the document's node, a fragment, and a node not
    /// placed anywhere yet.
    parent: ?*Node = null,
    /// Its children, in the order of the page.
    first: ?*Node = null,
    last: ?*Node = null,
    /// The nodes beside it under its parent.
    next: ?*Node = null,
    prev: ?*Node = null,
    /// An element's local name - in lower case for an HTML element, as
    /// the page wrote it for one in another namespace (`foreignObject`) -,
    /// a doctype's name, a processing instruction's target. UTF-8 and a
    /// NUL; null for the other kinds, and for a doctype without a name.
    name: ?[*:0]const u8 = null,
    /// An element's namespace (`HTMLNS_*`), the address `namespace` holds
    /// as a number.
    space: u32 = HTMLNS_NONE,
    /// An HTML element's name as `Tag` numbers it; `Tag.other` for one
    /// the list does not hold and for every other node.
    tag: u32 = 0,
    /// An element's namespace's address; null for none.
    namespace: ?[*:0]const u8 = null,
    /// An XML element's prefix as the page wrote it; null for none, and
    /// always for one the HTML parser read.
    prefix: ?[*:0]const u8 = null,
    /// An element's attributes, in the order of the page; each name once.
    attributes: ?[*]const Attribute = null,
    attribute_count: u32 = 0,
    /// Text's, a comment's or a processing instruction's data: UTF-8,
    /// `length` bytes and a NUL. A doctype's public identifier.
    text: ?[*:0]const u8 = null,
    length: u32 = 0,
    /// A doctype's system identifier; null where it gives none.
    system_id: ?[*:0]const u8 = null,
    /// A `template`'s content, the fragment its children are read into.
    content: ?*Node = null,
    /// The shadow root a page gave the element (`<template
    /// shadowrootmode>`), a fragment whose `HTMLNF_*` say how it was made.
    shadow: ?*Node = null,
    /// A fragment's host, as the DOM has it: the element a shadow root
    /// belongs to, the `template` whose content it is; null for every
    /// other node.
    host: ?*Node = null,
    /// The document it belongs to.
    document: ?*Document = null,
};

/// One attribute of an element.
pub const Attribute = extern struct {
    /// Its local name: in lower case on an HTML element, and on another
    /// element as the standard adjusts it (`viewBox`, `xlink:href`'s
    /// `href`).
    name: [*:0]const u8,
    /// Its value: UTF-8, `length` bytes and a NUL.
    value: [*:0]const u8,
    length: u32 = 0,
    /// Its namespace (`HTMLNS_*`): none for most; XLink's, XML's or
    /// XMLNS' for the attributes of foreign elements the standard puts
    /// there, and any for an XML document's.
    space: u32 = HTMLNS_NONE,
    /// Its prefix as the page wrote it (`xlink`), and its namespace's
    /// address; null for none.
    prefix: ?[*:0]const u8 = null,
    namespace: ?[*:0]const u8 = null,
};

// --- a document --------------------------------------------------------------

/// `Document.quirks`: a page in standards mode.
pub const HTMLQ_NONE: u32 = 0;
/// A page in limited-quirks ("almost standards") mode.
pub const HTMLQ_LIMITED: u32 = 1;
/// A page in quirks mode, as its doctype (or its lack of one) asks.
pub const HTMLQ_QUIRKS: u32 = 2;

/// `Document.charset_source`: a byte order mark began the bytes.
pub const HTMLCS_BOM: u32 = 1;
/// The caller named the encoding (`HTMLA_Charset`: HTTP's `charset`).
pub const HTMLCS_GIVEN: u32 = 2;
/// The page's `<meta charset>` or `<meta http-equiv>` named it, or an
/// XML declaration's `encoding`.
pub const HTMLCS_META: u32 = 3;
/// None named one, and the bytes were UTF-8 - or XML, whose own
/// encoding it is.
pub const HTMLCS_UTF8: u32 = 4;
/// None named one, and the bytes were not UTF-8: windows-1252.
pub const HTMLCS_DEFAULT: u32 = 5;

/// `Document.flags`: read as XML (`HTMLA_XML`).
pub const HTMLDF_XML: u32 = 1 << 0;
/// A fragment read in an element (`HTMLA_Context`): the document's node
/// holds what was read there.
pub const HTMLDF_FRAGMENT: u32 = 1 << 1;
/// An encoding the library cannot read was named - one of the Chinese,
/// Japanese or Korean multi-byte ones -, and the bytes were read as
/// windows-1252. Since 1.24 the library reads every encoding, and this
/// is never set.
pub const HTMLDF_UNREAD_CHARSET: u32 = 1 << 2;

/// `Document.xml_error`: XML read to its end.
pub const HTMLXE_OK: u32 = 0;
/// A character where nothing of its kind can stand: markup broken, a
/// character XML does not allow, bytes not of their encoding, an
/// encoding declared that is not the bytes', an entity whose text does
/// not close what it opens.
pub const HTMLXE_SYNTAX: u32 = 1;
/// An end tag that is not the open element's.
pub const HTMLXE_MISMATCH: u32 = 2;
/// The bytes end inside an element, a tag or a declaration.
pub const HTMLXE_END: u32 = 3;
/// A reference to an entity no declaration names - where every
/// declaration was read -, to one that reaches itself, to an unparsed
/// or, in an attribute, an external one; or entities that grow past
/// what is read (a megabyte and eight times the text).
pub const HTMLXE_ENTITY: u32 = 4;
/// A name namespaces do not allow: a prefix no `xmlns:` declaration in
/// scope names, a name of two colons, a prefix declared wrongly.
pub const HTMLXE_PREFIX: u32 = 5;
/// An attribute named twice on one element.
pub const HTMLXE_DUPLICATE: u32 = 6;
/// More after the root element than comments, processing instructions
/// and blanks, or no root element at all.
pub const HTMLXE_ROOT: u32 = 7;

/// A document. Read its fields; change the tree only through the calls.
pub const Document = extern struct {
    /// The document's node (`HTML_DOCUMENT`), or, for a fragment, the
    /// node that holds it.
    node: *Node,
    /// The root element, `<html>` for a page; null where there is none.
    root: ?*Node = null,
    /// `HTMLQ_*`, from the doctype; `HTMLQ_NONE` for XML.
    quirks: u32 = HTMLQ_NONE,
    /// `HTMLDF_*`.
    flags: u32 = 0,
    /// The encoding the bytes were read in, as the Encoding Standard
    /// names it (`UTF-8`, `windows-1252` ...), and `HTMLCS_*`: what said
    /// it.
    charset: [*:0]const u8,
    charset_source: u32 = HTMLCS_DEFAULT,
    /// For XML, where reading stopped and why: `HTMLXE_*`, the byte
    /// offset in the text decoded to UTF-8 (its line ends made LF), and
    /// its line and column from 1, the column in characters. What was
    /// read before it is in the tree.
    xml_error: u32 = HTMLXE_OK,
    error_offset: u32 = 0,
    error_line: u32 = 0,
    error_column: u32 = 0,
    /// The address the page came from (`HTMLA_Address`), or null.
    address: ?[*:0]const u8 = null,
};

// --- the names of HTML's elements --------------------------------------------

/// The HTML elements the library knows by name, `Node.tag`'s numbers:
/// the standard's, and the obsolete ones its parser or its rendering
/// still treats as their own. A later version adds names after these and
/// never between them.
pub const Tag = enum(u32) {
    other = 0,
    a,
    abbr,
    acronym,
    address,
    applet,
    area,
    article,
    aside,
    audio,
    b,
    base,
    basefont,
    bdi,
    bdo,
    bgsound,
    big,
    blink,
    blockquote,
    body,
    br,
    button,
    canvas,
    caption,
    center,
    cite,
    code,
    col,
    colgroup,
    data,
    datalist,
    dd,
    del,
    details,
    dfn,
    dialog,
    dir,
    div,
    dl,
    dt,
    em,
    embed,
    fieldset,
    figcaption,
    figure,
    font,
    footer,
    form,
    frame,
    frameset,
    h1,
    h2,
    h3,
    h4,
    h5,
    h6,
    head,
    header,
    hgroup,
    hr,
    html,
    i,
    iframe,
    image,
    img,
    input,
    ins,
    isindex,
    kbd,
    keygen,
    label,
    legend,
    li,
    link,
    listing,
    main,
    map,
    mark,
    marquee,
    menu,
    menuitem,
    meta,
    meter,
    multicol,
    nav,
    nextid,
    nobr,
    noembed,
    noframes,
    noscript,
    object,
    ol,
    optgroup,
    option,
    output,
    p,
    param,
    picture,
    plaintext,
    pre,
    progress,
    q,
    rb,
    rp,
    rt,
    rtc,
    ruby,
    s,
    samp,
    script,
    search,
    section,
    select,
    selectedcontent,
    slot,
    small,
    source,
    spacer,
    span,
    strike,
    strong,
    style,
    sub,
    summary,
    sup,
    table,
    tbody,
    td,
    template,
    textarea,
    tfoot,
    th,
    thead,
    time,
    title,
    tr,
    track,
    tt,
    u,
    ul,
    @"var",
    video,
    wbr,
    xmp,
};

// --- reading -----------------------------------------------------------------

pub const HTMLA_Dummy = utility.TAG_USER + 0x61700;
/// [*:0]const u8: the encoding the bytes came in as the caller knows it -
/// HTTP's `charset` -, a label of the Encoding Standard's. A byte order
/// mark goes before it; a page's `<meta>` after it.
pub const HTMLA_Charset = HTMLA_Dummy + 1;
/// [*:0]const u8: the address the page came from, kept as the
/// document's (`Document.address`).
pub const HTMLA_Address = HTMLA_Dummy + 2;
/// bool: the bytes are XML - XHTML, an e-book's page - and read as XML
/// into the same tree.
pub const HTMLA_XML = HTMLA_Dummy + 3;
/// *const Node: an element the bytes are read inside, as the standard
/// reads a fragment - `innerHTML` - in it; its name, namespace and, for
/// a `template`, its kind of content are what count.
pub const HTMLA_Context = HTMLA_Dummy + 4;

// --- writing -----------------------------------------------------------------

/// `FormatHTML`: the node's children, not the node itself - `innerHTML`
/// where the default is `outerHTML`.
pub const HTMLFF_CHILDREN: u32 = 1 << 0;
/// `FormatHTML`: the shadow roots the page made serializable written
/// out as `<template shadowrootmode>` in their hosts, as `getHTML()`
/// writes them when asked.
pub const HTMLFF_SHADOW_ROOTS: u32 = 1 << 1;

// --- the page (since 1.1) ----------------------------------------------------

/// A document laid out: what `CreatePageTagList` makes and the page
/// calls take. Private to the library.
pub const Page = opaque {};

/// What a page is shown on (`HPA_Screen`).
pub const Screen = extern struct {
    /// Its dots per inch: CSS's `resolution`, 96 a CSS pixel to the
    /// pixel.
    dpi: u32 = 96,
    /// The screen's ground, 0xAARRGGBB. On a dark one the page is told
    /// the user prefers a dark scheme (`prefers-color-scheme`): a page
    /// that allows one is drawn dark, and one in the system's look
    /// (`HTMLLOOK_SYSTEM`) as the system draws a document on it. Where a
    /// page gives no background, its canvas is the `Canvas` colour of
    /// its scheme, as in a browser: white for a page that names none.
    ground: u32 = 0xFFFFFFFF,
    /// The system's colours, for CSS's `Canvas`, `LinkText` and the rest;
    /// null for css.library's own.
    palette: ?*const css.Palette = null,
};

/// How a page fetches what it names (`HPA_Fetch`): a style sheet a
/// `<link rel="stylesheet">` names, and the pictures an `<img>` and a
/// background name (since 1.1), which datatypes.library makes from the
/// bytes; the font files its `@font-face` rules name (since 1.7), which
/// diskfont.library adds from memory (`AddFontData`) - TrueType,
/// OpenType, collections, WOFF and WOFF2. The hook is called as the page
/// wants the bytes: by `CreatePageTagList` for the style sheets, by the
/// first `LayoutPage` that lays out an `<img>` or paints a background
/// for it, or lays out a text with a character a face's `unicode-range`
/// holds. Each address is fetched once for the page's life; a page
/// waits for its fonts, whatever `font-display` says, as long as the
/// hook takes.
pub const FetchHook = extern struct {
    /// The bytes at `address` - read already as a browser reads it:
    /// against the page's address and its `<base>`, or a picture a
    /// `<link>`'s sheet names against the sheet's address -, their
    /// length in `length`; null where they cannot be had. They are the
    /// hook's until `release` is called with them.
    fetch: *const fn (hook: *const FetchHook, address: [*:0]const u8, length: *usize) callconv(.c) ?[*]const u8,
    release: *const fn (hook: *const FetchHook, bytes: [*]const u8, length: usize) callconv(.c) void,
    /// The program's.
    data: ?*anyopaque = null,
};

/// How a page fetches a picture of another origin in CORS mode
/// (`HPA_CorsFetch`, since 1.74): `fetchCors` is called with its address
/// - read against the page's and its `<base>` - and the page's origin
/// (`https://example.org`, its scheme, host and a port not the scheme's
/// own), as `HPA_Fetch`'s `fetch` is called. The program sends the
/// origin with the request (`Origin:`), as a browser does, and gives
/// the bytes only where the response allows that origin - its
/// `Access-Control-Allow-Origin` is `*` or the origin -; null otherwise,
/// or where they cannot be had. The bytes are the hook's until
/// `release` is called with them. A picture of the page's own origin,
/// and a `data:` one, is fetched through `HPA_Fetch`.
pub const CorsFetchHook = extern struct {
    fetchCors: *const fn (hook: *const CorsFetchHook, address: [*:0]const u8, origin: [*:0]const u8, length: *usize) callconv(.c) ?[*]const u8,
    release: *const fn (hook: *const CorsFetchHook, bytes: [*]const u8, length: usize) callconv(.c) void,
    /// The program's.
    data: ?*anyopaque = null,
};

/// What a page's `<meta http-equiv="refresh">` asks of its program
/// (`HPA_Refresh`, since 1.75). `refresh` is called once, after the page
/// is first laid out (`LayoutPage`), for the one of its such elements
/// whose `content` the HTML standard's shared declarative refresh steps
/// read - `5`, `0; url=next.html` - that asks for the fewest whole
/// seconds, the later of two that ask as few, as Chrome picks it, on
/// the task that laid it out: `address` is
/// where to go - read against the page's address and its `<base>` -,
/// null for the page itself, loaded again; `seconds` how long from now.
/// The program waits that long and goes there, as Chrome does, unless
/// the user went somewhere else meanwhile; it is to return at once. A
/// page whose element names an address that cannot be read is not
/// refreshed, and the hook not called.
pub const RefreshHook = extern struct {
    refresh: *const fn (hook: *const RefreshHook, address: ?[*:0]const u8, seconds: u32) callconv(.c) void,
    /// The program's.
    data: ?*anyopaque = null,
};

/// Which of a page's links the user visited (`HPA_Visited`, since
/// 1.78), for CSS's `:visited`. `visited` is called with the address of
/// each link - an `<a>` or `<area>` with an `href`, an SVG `<a>` - read
/// against the page's address and its `<base>`, as the page is styled:
/// once for each link, its answer kept until the page is styled anew -
/// a change of its settings (`PagePrefsChanged`), a viewport of another
/// size, the program's next full restyle -, when it is asked again. It
/// is called on the task that called the page - `LayoutPage`,
/// `PagePrefsChanged`, a call that styles part of it again such as
/// `SetNodeState` -, answers whether the address is in the user's
/// history, and is to return at once. A link whose `href` is empty is the page itself,
/// visited without the hook asked, as Chrome has it. What a visited
/// link changes is only its colours, and those of what it holds -
/// `color`, `background-color`, the border, outline, column and gap
/// rule, text decoration and emphasis, caret, `fill` and `stroke`
/// colours its `:visited` rules give, each with the alpha of the
/// colour it would have unvisited -, as Chrome lets nothing else tell
/// a visited link apart (css.library 1.48, `ElementState.visited`).
pub const VisitedHook = extern struct {
    visited: *const fn (hook: *const VisitedHook, address: [*:0]const u8) callconv(.c) bool,
    /// The program's.
    data: ?*anyopaque = null,
};

/// A place in a page's text: a node of text, and the byte in it a
/// character starts at.
pub const Place = extern struct {
    node: ?*const Node = null,
    offset: u32 = 0,
};

/// What is under a point of a page (`HitPage`).
pub const Hit = extern struct {
    /// The innermost element whose box the point is in.
    node: ?*const Node = null,
    /// The place in the text the point is nearest, on the line it is at:
    /// where a selection made from there begins.
    place: Place = .{},
    /// The link it is in, an `<a>` with an `href` - an SVG one's XLink
    /// `href` too, since 1.62 -; null for none.
    link: ?*const Node = null,
    /// The innermost box under the point that scrolls what it holds, its
    /// element; null for none but the viewport. Since 1.2.
    scroller: ?*const Node = null,
    /// What of the page the point is on (`HTMLHP_*`): its content, or a
    /// scroll bar of `scroller` - its track or its thumb, an arrow
    /// button (since 1.49) -, its corner, its resizer (since 1.44).
    /// Since 1.2.
    part: u32 = HTMLHP_CONTENT,
    /// The pointer the point asks for: its `cursor`, a `css.Cursor`, with
    /// `auto` worked out - `text` over text that may be marked and in a
    /// field that is typed into, `default` elsewhere -; `default` over a
    /// scroll bar; over a resizer Blink's, whatever its `cursor`:
    /// `ns_resize` for one resizing up and down, `ew_resize` across,
    /// else `se_resize` - `sw_resize` where it is on the left, right to
    /// left - (since 1.44). Since 1.6.
    cursor: u32 = @intFromEnum(css.Cursor.default),
};

/// `Hit.part`: the page's content.
pub const HTMLHP_CONTENT: u32 = 0;
/// `Hit.part`: the track of `scroller`'s vertical scroll bar, above or
/// below its thumb.
pub const HTMLHP_TRACK_V: u32 = 1;
/// `Hit.part`: the thumb of `scroller`'s vertical scroll bar.
pub const HTMLHP_THUMB_V: u32 = 2;
/// `Hit.part`: the track of `scroller`'s horizontal scroll bar.
pub const HTMLHP_TRACK_H: u32 = 3;
/// `Hit.part`: the thumb of `scroller`'s horizontal scroll bar.
pub const HTMLHP_THUMB_H: u32 = 4;
/// `Hit.part`: the corner where `scroller`'s two scroll bars meet.
pub const HTMLHP_CORNER: u32 = 5;
/// `Hit.part`: `scroller`'s resizer (`resize`), the corner of its
/// padding box where its bars meet - bottom right, bottom left right to
/// left -, as thick as the bar it has, 15 pixels square with none, over
/// what it holds then; `ResizeNode` resizes it. Since 1.44.
pub const HTMLHP_RESIZER: u32 = 6;
/// `Hit.part`: the arrow button at the top of `scroller`'s vertical
/// scroll bar - a line up a press, Chrome's 40 pixels. Since 1.49; the
/// track before.
pub const HTMLHP_ARROW_UP: u32 = 7;
/// `Hit.part`: the arrow button at the bottom of its vertical bar.
/// Since 1.49.
pub const HTMLHP_ARROW_DOWN: u32 = 8;
/// `Hit.part`: the arrow button at the left end of its horizontal bar.
/// Since 1.49.
pub const HTMLHP_ARROW_LEFT: u32 = 9;
/// `Hit.part`: the arrow button at the right end of its horizontal bar.
/// Since 1.49.
pub const HTMLHP_ARROW_RIGHT: u32 = 10;
/// `Hit.part`, only for a page made with `HPA_ScrollParts`: a scroll
/// marker (`::scroll-marker`, `::column::scroll-marker`) of `node`, its
/// scroll marker group's link to what it scrolls to; what a press
/// there does is the content's (`ActivateNode`). Since 1.78.
pub const HTMLHP_SCROLL_MARKER: u32 = 11;
/// `Hit.part`, only for a page made with `HPA_ScrollParts`: `node`'s
/// `::scroll-button(block-start)` - with `inline-start`, `inline-end`
/// and `block-end` the four after it -, a button that scrolls `node`;
/// what a press there does is the content's (`ActivateNode`). Since
/// 1.78.
pub const HTMLHP_SCROLL_BUTTON_BLOCK_START: u32 = 12;
/// `Hit.part`: `node`'s `::scroll-button(inline-start)`. Since 1.78.
pub const HTMLHP_SCROLL_BUTTON_INLINE_START: u32 = 13;
/// `Hit.part`: `node`'s `::scroll-button(inline-end)`. Since 1.78.
pub const HTMLHP_SCROLL_BUTTON_INLINE_END: u32 = 14;
/// `Hit.part`: `node`'s `::scroll-button(block-end)`. Since 1.78.
pub const HTMLHP_SCROLL_BUTTON_BLOCK_END: u32 = 15;

/// `SetBarState`'s states of a part of a box's scroll bars (since 1.49):
/// none - as it is drawn by itself -,
pub const HTMLBS_NONE: u32 = 0;
/// under the pointer - drawn as by itself, as Chrome's own bars are -,
pub const HTMLBS_HOVER: u32 = 1;
/// pressed: its thumb or arrow drawn darker - lighter in the dark
/// scheme -, as Chrome draws it while the button is held on it.
pub const HTMLBS_PRESSED: u32 = 2;

/// Where a box that scrolls is scrolled to, and how far (`NodeScroll`),
/// in pixels. Since 1.2.
pub const Scroll = extern struct {
    /// How far what it holds is scrolled: to the left and up.
    x: i32 = 0,
    y: i32 = 0,
    /// How far it may be scrolled: its scrollable overflow less what is
    /// seen of it.
    most_x: i32 = 0,
    most_y: i32 = 0,
    /// What is seen of what it holds at once - its scrollport, its
    /// padding box less its scroll bars -, and how far that reaches.
    view_width: u32 = 0,
    view_height: u32 = 0,
    width: u32 = 0,
    height: u32 = 0,
    /// Where its scrollport is on the page, as it is drawn now.
    view_x: i32 = 0,
    view_y: i32 = 0,
    /// How long the tracks of its vertical and its horizontal bar are,
    /// what its thumb moves along: since 1.49 between its arrow buttons
    /// (`track_v_at`); as what is seen in 1.44 to 1.48, shorter by its
    /// resizer's corner where it has one bar alone; 0 before. For a box
    /// with no bar that way, and the viewport, as what is seen.
    track_v: u32 = 0,
    track_h: u32 = 0,
    /// Where the tracks start, from the top and the left of what is seen
    /// (`view_y`, `view_x`): past the arrow button at their start, and
    /// past a resizer's corner on the left of a horizontal bar alone.
    /// Since 1.49; 0 before, and for the viewport.
    track_v_at: u32 = 0,
    track_h_at: u32 = 0,
    /// Where its thumbs are, from the top and the left of what is seen,
    /// and how long, as html.library draws them (Chrome's rule: as long
    /// of the track as what is seen is of all it holds, but no shorter
    /// than 17 pixels, 11 on a thin bar, nor longer than the track; as
    /// far along it as it is scrolled). 0 where it has no thumb that
    /// way - all it holds is seen, it has no bar -, and for the
    /// viewport. Since 1.49.
    thumb_v_at: u32 = 0,
    thumb_v: u32 = 0,
    thumb_h_at: u32 = 0,
    thumb_h: u32 = 0,
};

pub const HPA_Dummy = utility.TAG_USER + 0x61740;
/// `*const Screen`: what the page is shown on. Without it, 96 dots to the
/// inch, white, and css.library's colours.
pub const HPA_Screen = HPA_Dummy + 1;
/// `*const FetchHook`: how what the page names is fetched. Without it,
/// nothing is: a picture is then shown as one that cannot be had, by
/// its `alt` text. A `data:` address's picture, which holds its bytes,
/// is made without it all the same (since 1.59) - an inline `svg`'s
/// drawing among them.
pub const HPA_Fetch = HPA_Dummy + 2;
/// `[*:0]const u8`: a style sheet of the user's, in CSS, between the
/// system's and the page's: what the user wants every page to have.
pub const HPA_UserSheet = HPA_Dummy + 3;
/// `HTMLLOOK_*`: the look of a page that brings no style sheet of its
/// own. Default `HTMLLOOK_SYSTEM`.
pub const HPA_Look = HPA_Dummy + 4;
/// `bool`: the user wants less motion - `prefers-reduced-motion: reduce`
/// holds in the page's style sheets (since 1.12). Default false.
pub const HPA_ReducedMotion = HPA_Dummy + 5;
/// `bool`: the page plays the films and sounds its `<video>` and
/// `<audio>` elements name, fetched through `HPA_Fetch` (since 1.58).
/// Without it none is played: a video shows its poster, and controls
/// stand still. Their parts under the pointer are drawn as Chrome draws
/// them as a program tells the page where it is (`PointPage`, since
/// 1.62). Default false.
pub const HPA_Media = HPA_Dummy + 6;
/// `*const PictureInPictureHook`: how the program shows a video's film
/// in a window of its own (since 1.65), the menu of its controls then
/// offering Picture in picture. Without it the row does nothing but
/// close the menu.
pub const HPA_PictureInPicture = HPA_Dummy + 7;
/// `*const DownloadHook`: how the program saves a film or a sound (since
/// 1.65): the menu of its controls then offers Download for one not had
/// from a file, as Chrome does. Without it the row is not there.
pub const HPA_Download = HPA_Dummy + 8;
/// `*const CaptionSettingsHook`: how the program opens the user's
/// settings of captions (since 1.65), pressed in the list of captions.
/// Without it the Caption settings row closes the list.
pub const HPA_CaptionSettings = HPA_Dummy + 9;
/// `*const CorsFetchHook`: how the page fetches a picture of another
/// origin it may only use as the picture's server allows - a
/// `shape-outside` image, which a browser fetches in CORS mode (since
/// 1.74). Without it such a picture is not had: no shape is taken from
/// it, as Chrome takes none from a picture its server does not allow.
pub const HPA_CorsFetch = HPA_Dummy + 10;
/// `*const RefreshHook`: what the program does with the page's
/// `<meta http-equiv="refresh">` (since 1.75): the page loaded again, or
/// another gone to, after the seconds it says. Without it the element
/// does nothing.
pub const HPA_Refresh = HPA_Dummy + 11;
/// `bool`: `HitPage` tells a scroll marker or a scroll button under
/// the point by its own `Hit.part` - `HTMLHP_SCROLL_MARKER`,
/// `HTMLHP_SCROLL_BUTTON_*` - so that a program sees the pointer move
/// from one to another of the same element (since 1.78). Without it
/// they are `HTMLHP_CONTENT`, as a program that knows no more parts
/// than 1.77's expects. Default false.
pub const HPA_ScrollParts = HPA_Dummy + 12;
/// `*const VisitedHook`: which of the page's links the user visited,
/// for `:visited` (since 1.78). Without it no link is visited but one
/// whose `href` is empty - the page itself, as in Chrome. Needs
/// css.library 1.48; with an older one no link is visited.
pub const HPA_Visited = HPA_Dummy + 13;

/// A video's film shown in a window of the program's own - picture in
/// picture - (`HPA_PictureInPicture`, since 1.65). `function` is called
/// with `open` as the user picks Picture in picture in the menu of the
/// video `node`'s controls: the program opens its window - as large as
/// it likes, Chrome's 20% of the screen each way at its bottom right,
/// the film's shape kept - its natural size from `MediaFrameSize`, since
/// 1.66 - and draws the film there with
/// `DrawMediaFrame`, answering false where it cannot, which leaves the
/// element as it was. It is called without `open` - the program closes
/// its window, and draws no more - as the user picks Exit
/// picture-in-picture, as another element goes into picture in picture,
/// as the element leaves the page's tree and as the page is given back
/// (`DisposePage`). The program that closes its window itself says so
/// with `DrawMediaFrame` and no RastPort. It is called on the task that
/// called the page - `ActivateNode`, `AnimatePage`, `DisposePage` - and
/// is to return at once.
pub const PictureInPictureHook = extern struct {
    function: *const fn (hook: *const PictureInPictureHook, page: *Page, node: *const Node, open: bool) callconv(.c) bool,
    /// The program's.
    data: ?*anyopaque = null,
};

/// A film or a sound saved by the program (`HPA_Download`, since 1.65):
/// `function` is called as the user picks Download in the menu of its
/// controls, with its address - read against the page's and its
/// `<base>`, or a `data:` address as the element names it - and the
/// name Chrome suggests for the file: the last part of the address's
/// path, its `%` escapes read, else its host; a `data:` address's
/// `download` with its type's extension. Both are the page's until the
/// call returns. The program asks where to save it and fetches it as
/// it fetches what the page names. Called on the task that called
/// `ActivateNode`, it is to return at once.
pub const DownloadHook = extern struct {
    function: *const fn (hook: *const DownloadHook, address: [*:0]const u8, name: [*:0]const u8) callconv(.c) void,
    /// The program's.
    data: ?*anyopaque = null,
};

/// The user's settings of captions opened by the program
/// (`HPA_CaptionSettings`, since 1.65): `function` is called as the user
/// picks Caption settings in the list of captions, which closes. Called
/// on the task that called `ActivateNode`, it is to return at once.
pub const CaptionSettingsHook = extern struct {
    function: *const fn (hook: *const CaptionSettingsHook) callconv(.c) void,
    /// The program's.
    data: ?*anyopaque = null,
};

/// `DrawPageTagList`'s tags (since 1.15).
pub const HDPA_Dummy = utility.TAG_USER + 0x61780;
/// `HDPL_*`: which part of the page is drawn. Default `HDPL_ALL`.
pub const HDPA_Layer = HDPA_Dummy + 1;

/// `HDPA_Layer`: the whole page, as `DrawPage` draws it.
pub const HDPL_ALL: u32 = 0;
/// `HDPA_Layer`: what scrolls with the page - all of it but what is
/// bound to the viewport (`fixed` to it, `sticky` in it, a background
/// fixed to it) and, since 1.18, what is drawn over that; since 1.20 the
/// boxes that move without the groups that move (`HDPL_MOVING`). Since
/// 1.23 drawn by several tasks at once, while the page is held from
/// changes.
pub const HDPL_PAGE: u32 = 1;
/// `HDPA_Layer`: what is bound to the viewport, where it is now, and
/// (since 1.18) what scrolls with the page but is drawn over it, over
/// what is in the RastPort. Since 1.23 drawn by several tasks at once,
/// as `HDPL_PAGE` is.
pub const HDPL_VIEWPORT: u32 = 2;
/// `HDPA_Layer` (since 1.20): the boxes whose animations or transitions
/// move or fade them, as they are now, from pixels the page keeps of
/// them, over what is in the RastPort - drawn after `HDPL_PAGE` and
/// before `HDPL_VIEWPORT`. One task's at a time: it keeps what it draws.
pub const HDPL_MOVING: u32 = 3;

/// `HPA_Look`: a page with no look of its own - no style sheet, no
/// `style` attribute, no colour attribute - in the system's look for
/// documents: GitHub's, as text.datatype draws a Markdown file, in the
/// fonts font.prefs names for documents, dark on a dark screen. One with
/// a look of its own on the standard's defaults it was written against.
pub const HTMLLOOK_SYSTEM: u32 = 0;
/// `HPA_Look`: every page on the standard's defaults, black on white,
/// as a browser shows it.
pub const HTMLLOOK_STANDARD: u32 = 1;

/// What `LayoutPage` answers.
pub const HTML_OK: i32 = 0;
/// There was not the memory.
pub const HTMLERR_NOMEM: i32 = -1;
/// The layout was stopped (`AbortLayout`, since 1.17).
pub const HTMLERR_ABORTED: i32 = -2;

// --- what a program gives the page (since 1.2) -------------------------------

/// `SetNodeState`: the element the pointer is over - `:hover`, its and
/// that of every element it is in.
pub const HTMLSTATE_HOVER: u32 = 1 << 0;
/// The element being pressed - `:active`, its and that of every element
/// it is in.
pub const HTMLSTATE_ACTIVE: u32 = 1 << 1;
/// The element with the focus - `:focus`; `:focus-within` for it and
/// every element it is in.
pub const HTMLSTATE_FOCUS: u32 = 1 << 2;
/// The element the page's address names after its `#` - `:target`;
/// `:target-within` for it and every element it is in. A program sets
/// it as it goes to the place (`DTM_GOTO`).
pub const HTMLSTATE_TARGET: u32 = 1 << 3;

// --- forms used (since 1.6) ----------------------------------------------------

/// What a press (`ActivateNode`) or a key (`PageKey`) did. Nothing the
/// page does with it: a key the program may use itself.
pub const HTMLACT_NONE: u32 = 0;
/// The page changed - the focus moved, a box ticked, text typed, a
/// `<details>` opened -: what to draw again is in `damage`.
pub const HTMLACT_CHANGED: u32 = 1;
/// A form is to be sent: `FormSubmission` says where and what.
pub const HTMLACT_SUBMIT: u32 = 2;
/// A file field wants files: the program asks the user for them and
/// gives their names to `SetFieldValue`. `FormSubmission`'s `node` is
/// the field.
pub const HTMLACT_FILE: u32 = 3;
/// A link is followed: `FormSubmission`'s `address` is where it goes,
/// its `node` the link.
pub const HTMLACT_LINK: u32 = 4;

/// What the last press or key that answered `HTMLACT_SUBMIT`, `_FILE`
/// or `_LINK` asks of the program (`FormSubmission`). Its strings and
/// body are the page's until the next `ActivateNode` or `PageKey`.
pub const Submission = extern struct {
    /// `HTMLACT_SUBMIT`, `_FILE` or `_LINK`.
    action: u32 = HTMLACT_NONE,
    /// The element it came from: the button that sent the form - the
    /// form, for one sent by Enter with no button -, the file field, the
    /// link.
    node: ?*const Node = null,
    /// `"GET"` or `"POST"`.
    method: [*:0]const u8 = "GET",
    /// Where it goes: the form's action or the link's address read
    /// against the page's own and its `<base>`; a GET's entries its
    /// query. A link's keeps the place it names, `#` and its name
    /// (since 1.13); one that names only a place is that, `#faq`. Null
    /// for a file field.
    address: ?[*:0]const u8 = null,
    /// A POST's body and its `Content-Type`:
    /// `application/x-www-form-urlencoded`, `multipart/form-data` with
    /// its boundary, or `text/plain;charset=UTF-8`.
    content_type: ?[*:0]const u8 = null,
    body: ?[*]const u8 = null,
    body_length: usize = 0,
};

/// `PageKey`'s `key`: a character typed is its code point; a key that
/// types none is one of these, beyond them. `HTMLKEYF_*` are or'd in for
/// the qualifiers held with it.
pub const HTMLKEY_TAB: u32 = 0x110001;
pub const HTMLKEY_ENTER: u32 = 0x110002;
pub const HTMLKEY_ESCAPE: u32 = 0x110003;
pub const HTMLKEY_BACKSPACE: u32 = 0x110004;
pub const HTMLKEY_DELETE: u32 = 0x110005;
pub const HTMLKEY_LEFT: u32 = 0x110006;
pub const HTMLKEY_RIGHT: u32 = 0x110007;
pub const HTMLKEY_UP: u32 = 0x110008;
pub const HTMLKEY_DOWN: u32 = 0x110009;
pub const HTMLKEY_HOME: u32 = 0x11000A;
pub const HTMLKEY_END: u32 = 0x11000B;
pub const HTMLKEY_PAGEUP: u32 = 0x11000C;
pub const HTMLKEY_PAGEDOWN: u32 = 0x11000D;
/// The key without its qualifiers.
pub const HTMLKEY_MASK: u32 = 0x1FFFFF;
/// Shift held: Tab goes back, the arrows mark text.
pub const HTMLKEYF_SHIFT: u32 = 1 << 24;
/// Control held: Control-A marks a field's whole text; a character typed
/// with it types nothing.
pub const HTMLKEYF_CONTROL: u32 = 1 << 25;
/// Alt held: a character typed with it types nothing.
pub const HTMLKEYF_ALT: u32 = 1 << 26;

/// `MarkField`'s `how` (since 1.36): what the pointer marks in the text
/// field with the focus. The caret taken to the place nearest the point,
/// the other end of the mark kept where it is anchored - a drag with the
/// button held, a press with Shift -; after a `HTMLMF_WORD` or a
/// `HTMLMF_LINE`, until a key or a press moves the caret, the mark grown
/// by whole words or paragraphs from the one those marked.
pub const HTMLMF_EXTEND: u32 = 0;
/// The word at the point marked: a second press.
pub const HTMLMF_WORD: u32 = 1;
/// All of a line of text marked, a textarea's paragraph at the point
/// with its line break: a third press.
pub const HTMLMF_LINE: u32 = 2;

/// `ResizeNode`'s `how` (since 1.44): a box's resizer pressed - where
/// `HitPage` finds `HTMLHP_RESIZER` -, held from then on.
pub const HTMLRS_START: u32 = 0;
/// The box whose resizer is held resized to where the pointer is.
pub const HTMLRS_DRAG: u32 = 1;

/// Where to scroll (`ScrollTarget`, `RevealNode`), which the program
/// then does - with `ScrollNode`, at once or a little at a time. Since
/// 1.6.
pub const ScrollTo = extern struct {
    /// The element whose box scrolls; null for the viewport.
    node: ?*const Node = null,
    /// Where to scroll it to, in pixels, as `ScrollNode` takes it.
    x: i32 = 0,
    y: i32 = 0,
    /// `HTMLSCROLLF_*`.
    flags: u32 = 0,
    /// `RevealNode`: where the boxes inside the viewport that it
    /// scrolled already changed what is drawn, in pixels; empty for
    /// none.
    damage: graphics.Rect = .{},
};

/// `ScrollTo.flags`: its `scroll-behavior` is `smooth`: the program
/// moves it there a little at a time.
pub const HTMLSCROLLF_SMOOTH: u32 = 1 << 0;
