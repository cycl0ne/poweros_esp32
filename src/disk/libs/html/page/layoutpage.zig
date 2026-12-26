// SPDX-License-Identifier: MIT
//! LayoutPage: a page laid out for a viewport.

const sdk = @import("sdk");
const html = sdk.html;
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// A page styled and laid out for a viewport of `width` by `height`
/// pixels.
///
/// SYNOPSIS:
/// ```zig
/// fn LayoutPage(hb: *HTMLBase, page: *html.Page, width: u32, height: u32) i32
/// ```
///
/// SINCE: 1.1. LVO -84.
///
/// INPUTS:
/// - `page`: what `CreatePageTagList` made.
/// - `width`, `height`: the viewport, in pixels: what the page's root
///   is as wide as, and what `vw`, `vh` and media queries are asked of.
///
/// RESULT:
/// `HTML_OK`, or `HTMLERR_NOMEM` - the page then has nothing to draw
/// and nothing to ask of until it is laid out again; or, since 1.17,
/// `HTMLERR_ABORTED` where `AbortLayout` stopped it, the page so too.
///
/// BEHAVIOR:
/// Every element is styled by the cascade, through css.library, and
/// made the boxes CSS makes of it; then the boxes are laid out - blocks
/// down the page in normal flow, their margins collapsing, the text in
/// lines broken where Unicode lets them, each line put at its side;
/// floats at their sides, the lines beside them wrapped around their
/// shapes; boxes positioned relatively, absolutely, fixed to the
/// viewport or sticky; tables as CSS Tables 3 lays them out, with
/// HTML's attributes; flex boxes as CSS Flexbox 1 does; a box whose
/// overflow is not visible clipped, and given scroll bars where it
/// scrolls - and what is drawn listed in the order CSS paints it,
/// stacking context by stacking context. Each call styles the document
/// as it is then, so a program that changed it - a node put in, an
/// attribute set - lays the page out again to show the change; a box
/// scrolled keeps where it was scrolled to.
///
/// Since 1.3 text reads in both directions (CSS Writing Modes 3's 2.4):
/// where a block or a box in it reads from right to left, or its text
/// has a letter that may, its characters are given their levels by
/// Unicode's bidirectional algorithm - through truetypeshaping.library,
/// with the controls `unicode-bidi` asks for -, and each line is put in
/// the order it is drawn in as Blink puts it: its runs reversed by
/// level, an inline box cut into a part for each stretch of the line
/// that holds it together, its sides where CSS 2's 8.6 puts them; a run
/// is measured in its direction. A line is put at its side, its indent
/// and the mark of `text-overflow` or `block-ellipsis` at their sides,
/// by its paragraph's direction - each paragraph's own by its first
/// letter of a direction under `unicode-bidi: plaintext`.
///
/// Since 1.5 a grid is laid out as CSS Grid 2 lays it out: its explicit
/// grid the tracks, line names and areas `grid-template` gives -
/// `repeat()` with `auto-fill` and `auto-fit` filled to its room -; its
/// items placed by their lines, names and areas, the others in turn as
/// `grid-auto-flow` says, sparse or dense, in the tracks `grid-auto-rows`
/// and `grid-auto-columns` add; its tracks sized by what their items ask
/// and their shares (`fr`), the room left put between them by
/// `justify-content` and `align-content`; each item in its area as
/// `justify-self` and `align-self` say - stretched, at a side, centred or
/// on its row's baseline. A box positioned absolutely in a grid is held
/// in the area its lines make. A grid's and a flex box's items are
/// painted in their `order`. A grid item whose columns or rows are
/// `subgrid` takes the tracks it spans for its own there: its lines named
/// as its list and the grid's name them, its items sized with the grid's
/// - its margin, border and padding at its edges and half the difference
/// of its gaps and the grid's within -, their baselines shared with the
/// grid's items in its rows.
///
/// Since 1.6 a form's fields are laid out and drawn as the browsers'
/// are: a line of text, a text field of lines, a select, a file field
/// and an `<input>`'s button each a block of its value - or of its
/// `::placeholder`, its `::file-selector-button` -, as wide as its
/// `size`, `cols` or widest option and as high as its `rows` or its
/// list's `size` say, its text in the middle of its height; a `<button>`
/// and a list of options show their children. A checkbox, a radio
/// button, a range, a colour, `<meter>` and `<progress>` are drawn by the
/// library in their state, in the page's `accent-color`, each as large
/// as the browsers make it unless the page gives it a size;
/// `appearance: none` leaves a field to the page's style alone, and a
/// field the page gives a border or background of its own is drawn as
/// the page says. `field-sizing: content` makes a field as large as what
/// it holds. A `<details>` shows its `<summary>` and, open, its
/// `::details-content`, the summary's marker a triangle turned as the
/// details are.
///
/// Since 1.10 a box is contained as CSS Contain 2 says (`contain`, and
/// what `container-type` - size containment and style, a formatting
/// context of its own - and `content-visibility` add): its layout - a
/// formatting context, a stacking context and the containing block of
/// what is positioned in it of its own, no baseline to be aligned by,
/// what it holds no one's to scroll to -; its painting - that and what
/// it holds cut off at its overflow clip edge -; its size - as large as
/// `contain-intrinsic-size` says, else as if it held nothing, a grid's
/// tracks sized without its items -; its style - the counters and quotes
/// in it its own. Neither the root nor the body contained gives its
/// background or its overflow to the viewport. `content-visibility:
/// hidden` lays out, draws and finds nothing of what a box holds. Where
/// the page has size containers (CSS Conditional 5's container
/// queries), it is styled again with their content boxes as they were
/// laid out - for `@container` and the `cq` units of what they hold -
/// and laid out again, until they stay, four times at most: the sizes
/// kept with the page for the next layout. A scroll bar a container has
/// for what it holds does not count against its size; one it always
/// has does. `content-visibility: auto` skips what a box holds while it
/// is far from the view - it is as large as `contain-intrinsic-size`
/// says -, and lays it out once it is within half the viewport's height
/// and width of the view, or holds the focus or the target, from then
/// on; the page is laid out again until none more comes near. Where it
/// was laid out at the same size and only parts came near since
/// (`PageStale`), it is laid out again as it was styled, and the view
/// kept on what it shows where parts above it grew - styled again,
/// since 1.77, where a program changed its document since it was
/// styled (`SetHTMLAttribute`, `InsertHTMLNode`, `RemoveHTMLNode`).
///
/// Since 1.14 an animation on a scroll or view timeline (CSS
/// Scroll-driven Animations 1) is shown where it is in its range as the
/// page is laid out: once laid out, what such animations show is styled
/// again - the page laid out again where that changes more than what is
/// drawn. Where only a scroll moved them since (`PageStale`), those
/// elements alone are styled again.
///
/// Since 1.75 the page's frames - `<iframe>`, `<frame>` in a
/// `<frameset>`, an `<object>` or `<embed>` of a page or an SVG
/// document - are pages of their own, each fetched through the hook and
/// laid out in its box as Chrome 159 lays it out, and its `<meta
/// http-equiv="refresh">` is handed to the program once it is first laid
/// out (`HPA_Refresh`).
///
/// Since 1.11 a block with `column-count` or `column-width` lays its
/// content out in columns (CSS Multi-column Layout 1): as many and as
/// wide as its width, the count and the width and `column-gap` make
/// them, its content one flow as wide as a column, broken between its
/// blocks and lines - not in a box that is monolithic, as `break-before`,
/// `break-after`, `break-inside`, `orphans` and `widows` force or avoid -
/// and anywhere in a block's room below what it holds or in a float that
/// holds nothing. The columns are balanced, as Blink balances them,
/// where its height is not given; filled one after another where it is,
/// or where `max-height` holds it and `column-fill` is `auto`, more
/// columns past its end where the flow does not fit. `column-span: all`
/// lays a block in the flow - in blocks that begin no formatting context
/// too - across all the columns, parting them into sets, each balanced
/// alone; a fieldset's legend stays above its columns, a button's
/// content has them. `column-rule` is drawn between the columns that
/// hold something, the last set's to the content box's end where the
/// height is given; a line, or a box painted whole, is drawn in the
/// column it begins in, all of it, and what is positioned in the flow
/// is broken across the columns as the flow is. What is at a point and
/// where a node is are found through the columns; a column that holds a
/// multi-column container breaks it not.
///
/// An `<img>` is as large as its picture, a side the page gives the
/// other by the picture's ratio, held in by `min-width` and `max-width`
/// as CSS 2 holds a replaced element, on the baseline where it is
/// inline. Its picture is fetched through the program's hook and made
/// the first time it is laid out, and kept with the page. One that
/// cannot be had is shown as the HTML standard says: its `alt` text in
/// its place, else a box of the size the page gives it where the page
/// gives both sides, else nothing.
///
/// A background's pictures are sized, placed, repeated and clipped as
/// CSS Backgrounds 3 says, layer by layer, each fetched through the hook
/// and made the first time a box that shows it is painted - one a
/// `<link>`'s sheet names read against the sheet's address -, and kept
/// with the page; one that cannot be had is not drawn. The canvas takes
/// the root's background, or the body's where the root's is
/// transparent and has no picture, placed as the root's would be. An
/// inline box's parts on several lines are painted as one box cut up:
/// its pictures run on from one part into the next.
///
/// CONTEXT:
/// - Waits: yes, for a font to be loaded, for font.prefs to be read for
///   the generic families, and for the program's hook to fetch a
///   picture and datatypes.library to make it.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the page and
///   its document.
/// - Process: a Process, for the fonts that load from the disk and the
///   datatypes that read pictures.
///
/// OWNERSHIP:
/// What it lays out is the page's.
///
/// NOTES:
/// A grid comes with a later revision; until then it is laid out as a
/// block in normal flow. Text runs across the page only: the vertical
/// writing modes come later. Without truetypeshaping.library a page's
/// text keeps the order it is in, each line in its block's direction. A background `fixed` to the
/// viewport is placed in it as the page is at its top, and one `local`
/// to its box as `scroll`, until a later revision moves them as they
/// scroll; gradients come with a later css.library, and until then a
/// background that names one is passed over, as a browser passes over
/// what it cannot read.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CreatePageTagList`, `PageSize`, `DrawPage`
///
/// EXAMPLES:
/// ```zig
/// if (hb.LayoutPage(page, window_width, window_height) != html.HTML_OK) return error.NoMemory;
/// var width: u32 = 0;
/// var height: u32 = 0;
/// hb.PageSize(page, &width, &height);
/// ```
pub fn LayoutPage(hb: *HTMLBase, page: *html.Page, width: u32, height: u32) i32 {
    _ = hb;
    const h = _page.heldOf(page);
    h.page.layOutAsked(width, height) catch |e| return switch (e) {
        error.OutOfMemory => html.HTMLERR_NOMEM,
        error.Aborted => html.HTMLERR_ABORTED,
    };
    // Its refresh handed to the program once it is laid out (since 1.75).
    _page.tellRefresh(h);
    return html.HTML_OK;
}
