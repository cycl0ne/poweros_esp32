// SPDX-License-Identifier: MIT
//! CreatePageTagList: a document made a page.

const std = @import("std");
const mem = std.mem;
const sdk = @import("sdk");
const html = sdk.html;
const utility = sdk.utility;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");
const _media = @import("_media.zig");
const Held = _page.Held;

/// A document made a page, to be laid out, drawn and asked what is
/// where.
///
/// SYNOPSIS:
/// ```zig
/// fn CreatePageTagList(hb: *HTMLBase, document: *html.Document, tags: ?[*]const utility.TagItem) ?*html.Page
/// ```
///
/// SINCE: 1.1. LVO -76.
///
/// INPUTS:
/// - `document`: the document, read by `ParseHTMLTagList` or
///   `ReadHTMLFile`, or built.
/// - `tags`:
///   - `HPA_Screen` - a `*const html.Screen`: what the page is shown on,
///     its dots per inch, its ground and its colours (96, white,
///     css.library's).
///   - `HPA_Fetch` - a `*const html.FetchHook`: how what the page names
///     - its style sheets, its pictures - is fetched (nothing is).
///   - `HPA_UserSheet` - `[*:0]const u8`: a style sheet of the user's,
///     between the system's and the page's (none).
///   - `HPA_Look` - `HTMLLOOK_SYSTEM` or `HTMLLOOK_STANDARD`: the look
///     of a page that brings none of its own (`SYSTEM`).
///   - `HPA_ReducedMotion` - `bool`: the user wants less motion, and
///     `prefers-reduced-motion: reduce` holds (false). Since 1.12.
///   - `HPA_Media` - `bool`: the page plays the films and sounds its
///     `<video>` and `<audio>` elements name (false). Since 1.58.
///   - `HPA_PictureInPicture` - a `*const html.PictureInPictureHook`:
///     how the program shows a video's film in a window of its own
///     (none). Since 1.65.
///   - `HPA_Download` - a `*const html.DownloadHook`: how the program
///     saves a film or a sound (none). Since 1.65.
///   - `HPA_CaptionSettings` - a `*const html.CaptionSettingsHook`: how
///     the program opens the user's settings of captions (none). Since
///     1.65.
///   - `HPA_CorsFetch` - a `*const html.CorsFetchHook`: how a picture of
///     another origin is fetched in CORS mode - a `shape-outside` image
///     - (none: such a picture is not had). Since 1.74.
///   - `HPA_Refresh` - a `*const html.RefreshHook`: what the program
///     does with the page's `<meta http-equiv="refresh">`, told once the
///     page is first laid out (none: the element does nothing). Since
///     1.75.
///   - `HPA_ScrollParts` - `bool`: `HitPage` tells scroll markers and
///     scroll buttons by their own `Hit.part`, `HTMLHP_SCROLL_MARKER`
///     and `HTMLHP_SCROLL_BUTTON_*` (default false: `HTMLHP_CONTENT`).
///     Since 1.78.
///   - `HPA_Visited` - a `*const html.VisitedHook`: which of the page's
///     links the user visited, for `:visited`, asked once per link with
///     its address read against the page's, until the page is styled
///     anew (none: only a link whose `href` is empty is). Since 1.78.
///
/// RESULT:
/// The page, not yet laid out; null without the memory, or without
/// css.library 1.25, diskfont.library 1.19 or graphics.library 0.61.
///
/// BEHAVIOR:
/// The page's style sheets are read: the system's - the HTML
/// standard's rendering rules, and those of quirks mode where the
/// document is in it -, the user's, and the page's own in the order of
/// its tree - its shadow trees' in theirs, since 1.52 -, each `<style>`
/// and each `<link rel="stylesheet">` the hook fetches, its address
/// read against the page's address and its `<base>` and kept with it:
/// the pictures the sheet names are read against it. They are styled and laid out by `LayoutPage`, which may
/// be called again for another viewport.
///
/// The pictures its `<img>` elements and its backgrounds name are
/// fetched through the same hook as `LayoutPage` first lays them out or
/// paints them, made pictures by datatypes.library - any kind it reads,
/// from the bytes -, and kept with the page until `DisposePage`. A
/// `data:` address's picture is read without the hook, and since 1.59
/// made on a page that has none too, an inline `svg`'s drawing among
/// them.
///
/// Since 1.58, made with `HPA_Media`, the page plays the films and
/// sounds its `<video>` and `<audio>` elements name - `src`, else the
/// first `<source>` whose `type` and `media` fit that can be had -:
/// each fetched through the same hook as the page is first laid out
/// (not one with `preload="none"` until it is played), made an object
/// by datatypes.library - a film of videocodec.datatype 1.3, a sound of
/// sound.datatype -, which plays it on a process of its own, its sound
/// through audio.device, until `DisposePage`. One plays by itself
/// (`autoplay`) only where it is `muted`, as Chrome lets a page play
/// one; `loop` plays it again and again. A video is laid out at its
/// film's size, its poster shown until it is played.
///
/// Since 1.65 the menu of a film's controls does what the program's
/// hooks do: Picture in picture shows a video's film in the program's
/// window (`HPA_PictureInPicture`), the element meanwhile drawn as
/// Chrome 159 draws it - black, its poster blurred grey behind "Playing
/// in picture-in-picture" -, the row then "Exit picture-in-picture";
/// Download, offered for a film or a sound not had from a file -
/// `http:`, `https:`, `data:`, as Chrome offers it -, hands its address
/// and the name Chrome suggests to the program (`HPA_Download`); the
/// list of captions' Caption settings opens the user's settings
/// (`HPA_CaptionSettings`). The hooks must last as long as the page.
///
/// A page with no look of its own - no style sheet, no `style`
/// attribute, no colour from its attributes (`bgcolor`, `text`, a
/// link's colours, `<font color>` ...) - is shown under
/// `HTMLLOOK_SYSTEM` in the system's look for documents, as
/// text.datatype shows a Markdown file: GitHub's spaces and colours, in
/// the fonts font.prefs names for documents and their listings
/// (DOCUMENT and CODE, else DEFAULT and FIXED), `medium` the document
/// font's em, and dark where the user prefers a dark scheme. A page
/// with a look of its own is shown on the standard's defaults it was
/// written against, as a browser shows it; under `HTMLLOOK_STANDARD`
/// every page is.
///
/// A ground whose brightness is below the half tells the page the user
/// prefers a dark scheme (`prefers-color-scheme: dark`). Where the page
/// gives no background, it is drawn on the `Canvas` colour of its
/// root's scheme, as a browser draws it: white on a page that names no
/// scheme, the palette's dark `Canvas` on one that allows a dark scheme
/// (`color-scheme: light dark`) for a user who prefers it. Since 1.59 a
/// page whose root element is SVG's `<svg>` - an SVG file read with
/// `HTMLA_XML`, as svg.datatype 1.18 draws one whose `<foreignObject>`s
/// hold something - has no canvas of its own: `DrawPage` leaves what
/// it does not draw as the RastPort holds it, the root's own background
/// drawn still.
///
/// The page has a time, from timer.device's E-clock, in seconds since
/// it was made: its CSS animations begin as their elements are first
/// styled, its transitions as a style changes, and `AnimatePage` shows
/// them as the time goes on. Without timer.device it stands still at 0.
///
/// Since 1.52 the shadow trees the page gives its elements (`<template
/// shadowrootmode>`) are laid out, as Chrome lays them out: each in
/// place of its host's children - the flat tree of CSS Scoping 1 -, a
/// `<slot>` showing the host's children assigned to it - those whose
/// `slot` names it, the first slot of a name taking them, white space
/// too -, else its own, and a host's child assigned to no slot not at
/// all. Each tree is styled by its own `<style>` and `<link
/// rel="stylesheet">` sheets (css.library 1.25's `CSSA_Tree`): its
/// elements by those alone, its host by their `:host` rules and what is
/// in its slots by their `::slotted()` rules besides the host's tree's,
/// its `part`s by the outer trees' `::part()` rules; what is in a tree
/// inherits from where the flat tree puts it. Counters, quotes, the
/// first line and letter, `:hover`, `:active` and `:focus-within`
/// follow the flat tree; a host has the focus of an element in its tree
/// (`:focus`, not `:focus-visible`), Tab goes through each tree in its
/// host's place and through a slot's elements in the slot's, a host
/// whose root delegates the focus gives it to its first field; a field
/// in a tree belongs to a form of that tree alone, and an `id` in one is
/// no target of the page's address.
///
/// Since 1.66 the captions of a page made with `HPA_Media` are shown as
/// the user set them - `ENV:Sys/captions.prefs`, which Prefs' Captions
/// page writes (`sdk.prefs.captions`) -, over what the page's `::cue`
/// rules give them, `!important` too, as Chrome 159's caption settings
/// are: their size in percent of the size the video gives its cues,
/// their family, their text's colour and opacity, the colour and
/// opacity behind their lines, their edge - Chrome's shadows for raised,
/// depressed, uniform and drop shadow -, and the colour behind the whole
/// of each cue. What the file leaves out, and a colour's opacity alone,
/// is as the page has it; `::cue()` rules of what is in a cue are over
/// them, as in Chrome. The file is read as the page is made: settings
/// changed later are seen by the next page made.
///
/// Since 1.51 text whose style asks for it (`hyphens: auto`) is
/// hyphenated by its language - the `lang` of the nearest element over
/// it, else the document's `<meta http-equiv="content-language">` - as
/// locale.library 1.10's `Hyphenate` finds its patterns in
/// LOCALE:Hyphenation, and as Chrome breaks it: the word that overflows
/// a line broken at its last place where a part and its hyphen fit.
/// Without locale.library 1.10, or patterns for the language, it is
/// not.
///
/// CONTEXT:
/// - Waits: yes: a style sheet is fetched through the hook, the
///   libraries are opened, and `ENV:Sys/font.prefs` is read for the
///   system's look, `ENV:Sys/captions.prefs` for a page that plays
///   films.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the document.
/// - Process: a Process, for the libraries that load from the disk.
///
/// OWNERSHIP:
/// The page is the caller's until `DisposePage`, and keeps css.library,
/// diskfont.library, graphics.library, utility.library and timer.device
/// open until then, datatypes.library from its first picture, and
/// locale.library from its first word hyphenated (1.51). It reads the
/// document as it is laid out: the document must last as long as the
/// page, and must not be changed while a page call runs. The screen,
/// the hook and the user's sheet are copied or held as the call gives
/// them: the hook must last as long as the page.
///
/// NOTES:
/// A page keeps the fonts it opens, and the families it found on
/// FONTS:, until `DisposePage`: a font installed, or font.prefs changed,
/// while it is open is seen by the next page made. So with its
/// pictures: a picture changed where its address names it is seen by
/// the next page.
///
/// A page on a screen of more dots to the inch is not yet drawn larger:
/// a CSS pixel is a pixel.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `DisposePage`, `LayoutPage`, `DrawPage`, `ParseHTMLTagList`
///
/// EXAMPLES:
/// ```zig
/// const screen = html.Screen{ .ground = 0xFF101010 };
/// const tags = [_]utility.TagItem{
///     .{ .tag = html.HPA_Screen, .data = @intFromPtr(&screen) },
///     .{},
/// };
/// const page = hb.CreatePageTagList(document, &tags) orelse return error.NoPage;
/// defer hb.DisposePage(page);
/// if (hb.LayoutPage(page, 800, 600) != html.HTML_OK) return error.NoMemory;
/// ```
pub fn CreatePageTagList(hb: *HTMLBase, document: *html.Document, tags: ?[*]const utility.TagItem) ?*html.Page {
    const memory = _base.memoryOf(hb);
    const h = memory.create(Held) orelse return null;
    h.* = .{ .hb = hb, .document = document, .page = undefined, .cb = undefined, .gb = undefined, .db = undefined, .tb = null, .ub = undefined, .unicode_base = undefined, .rp = undefined, .heap = .{ .sys = hb.sys_base } };
    hb.sys_base.InitSemaphore(&h.lazy);
    var user: ?[*:0]const u8 = null;
    var walk = _base.Tags{ .at = tags };
    while (walk.next()) |t| switch (t.tag) {
        html.HPA_Screen => if (t.data != 0) {
            h.screen = @as(*const html.Screen, @ptrFromInt(t.data)).*;
        },
        html.HPA_Fetch => h.fetch = if (t.data != 0) @ptrFromInt(t.data) else null,
        html.HPA_UserSheet => user = if (t.data != 0) @ptrFromInt(t.data) else null,
        html.HPA_Look => h.look = @truncate(t.data),
        html.HPA_ReducedMotion => h.reduced_motion = t.data != 0,
        html.HPA_Media => h.media = t.data != 0,
        html.HPA_PictureInPicture => h.pip_hook = if (t.data != 0) @ptrFromInt(t.data) else null,
        html.HPA_Download => h.download_hook = if (t.data != 0) @ptrFromInt(t.data) else null,
        html.HPA_CaptionSettings => h.captions_hook = if (t.data != 0) @ptrFromInt(t.data) else null,
        html.HPA_CorsFetch => h.cors_fetch = if (t.data != 0) @ptrFromInt(t.data) else null,
        html.HPA_Refresh => h.refresh_hook = if (t.data != 0) @ptrFromInt(t.data) else null,
        html.HPA_ScrollParts => h.scroll_parts = t.data != 0,
        html.HPA_Visited => h.visited_hook = if (t.data != 0) @ptrFromInt(t.data) else null,
        else => {},
    };
    if (!_page.openLibraries(h)) {
        memory.destroy(Held, h);
        return null;
    }
    if (!_page.makeMeasurer(h)) {
        _page.closeLibraries(h);
        memory.destroy(Held, h);
        return null;
    }
    if (user) |text| {
        const length = mem.len(text);
        const copy = memory.alloc(u8, length) orelse {
            undo(h);
            return null;
        };
        @memcpy(copy, text[0..length]);
        h.user_sheet = copy;
    }
    const ground = h.screen.ground;
    const r = (ground >> 16) & 0xFF;
    const g = (ground >> 8) & 0xFF;
    const b = ground & 0xFF;
    // How bright, as the eye has it: green counts most, blue least.
    const dark = r * 299 + g * 587 + b * 114 < 128 * 1000;
    _page.openClock(h);
    h.page = engine.page.Page.create(_page.pageMemoryOf(h), document, .{
        .styler = _page.styler(h),
        .fonts = _page.fonts(h),
        .unicode_base = h.unicode_base,
        .settings = .{
            .dark = dark,
            .dpi = @floatFromInt(@max(1, h.screen.dpi)),
            .palette = h.screen.palette,
            .font_hook = &h.font_hook,
            .reduced_motion = h.reduced_motion,
            // Styled on every core (since 1.57).
            .workers = _page.workers(h),
            // What SVG's `systemLanguage` is matched against (since
            // 1.59).
            .languages = _page.languages(h),
        },
        .user_sheet = h.user_sheet,
        // The user's captions over the page's, where it plays films
        // (since 1.66).
        .captions = if (h.media) _page.captionSettings(h) else null,
        .system = if (h.look == html.HTMLLOOK_SYSTEM) _page.systemLook(h) else null,
        .fetch = _page.fetcher(h),
        .pictures = _page.pictures(h),
        .files = _page.files(h),
        .paths = _page.paths(h),
        .patterns = _page.patterns(h),
        .hyphenation = _page.hyphenation(h),
        .seconds = _page.seconds(h),
        .media = _media.media(h),
        .media_hooks = _media.hooks(h),
        // `text-justify` where css.library keeps it (since 1.68).
        .text_justify = _page.textJustify(h),
        // `text-box-trim`, `text-box-edge` and `baseline-source` where
        // css.library keeps them (since 1.71).
        .text_box = _page.textBox(h),
        .baseline_source = _page.baselineSource(h),
        .initial_letter = _page.initialLetter(h),
        .anchors = _page.anchors(h),
        // `clip` and gap decorations where css.library keeps them
        // (since 1.72).
        .clip_rect = _page.clipRect(h),
        .gaps = _page.gaps(h),
        // `margin-trim` and `corner-shape` where css.library keeps them
        // (since 1.73).
        .margin_trim = _page.marginTrim(h),
        .corner_shape = _page.cornerShape(h),
        // `text-decoration-inset` where css.library keeps it (since
        // 1.73).
        .decoration_inset = _page.decorationInset(h),
        // `text-autospace` where css.library keeps it (since 1.73).
        .text_autospace = _page.textAutospace(h),
        .text_fit = _page.textFit(h),
        // `border-shape` and `background-clip: border-area` where
        // css.library keeps them (since 1.73).
        .border_shape = _page.borderShape(h),
        .border_area = _page.borderArea(h),
        // `flex-wrap: balance` where css.library keeps it (since 1.73).
        .flex_balance = _page.flexBalance(h),
        // The quirky margins where css.library keeps them (since 1.74).
        .margin_quirk = _page.marginQuirk(h),
        // `-webkit-text-security` and `-webkit-box-reflect` where
        // css.library keeps them (since 1.74).
        .text_security = _page.textSecurity(h),
        .box_reflect = _page.boxReflect(h),
        // `object-view-box` where css.library keeps it (since 1.77).
        .object_view_box = _page.objectViewBox(h),
        .frame_sizing = _page.frameSizing(h),
        // `appearance: base-select` and `::permission-icon` where
        // css.library knows their pseudo-elements (since 1.77).
        .base_select = _page.baseSelect(h),
        .permission_icon = _page.permissionIcon(h),
        // Scroll markers and buttons where css.library knows them (since
        // 1.77).
        .scroll_markers = _page.scrollMarkers(h),
        // `::before::marker` and `::after::marker` where css.library
        // knows them, and the program's visited links (since 1.78).
        .nested_marker = _page.nestedMarker(h),
        .visited = _page.visitedAsk(h),
        // Both pictures of a `-webkit-cross-fade()` blended where
        // css.library keeps them (since 1.75).
        .cross_fade = _page.crossFade(h),
        // An inline svg's shapes by their geometry properties where
        // css.library keeps them (since 1.79).
        .svg_geometry = _page.svgGeometry(h),
        // Bars drawn by their parts' styles (`::-webkit-scrollbar` ...)
        // where css.library knows them (since 1.79).
        .scrollbar_parts = _page.scrollbarParts(h),
        // Filters as css.library lays them out, each address against
        // its sheet's where it keeps it (since 1.79).
        .filter_base = _page.filterBase(h),
    }) catch {
        undo(h);
        return null;
    };
    return @ptrCast(h);
}

/// What was made before the page given back.
fn undo(h: *Held) void {
    const memory = _base.memoryOf(h.hb);
    if (h.user_sheet) |copy| memory.free(u8, copy);
    _page.closeFaces(h);
    _page.freeWebFonts(h);
    h.heap.deinit();
    h.gb.FreeRastPort(h.rp);
    _page.closeClock(h);
    _page.closeLibraries(h);
    memory.destroy(Held, h);
}
