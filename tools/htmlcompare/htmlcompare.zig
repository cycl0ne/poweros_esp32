// SPDX-License-Identifier: MIT
//! htmlcompare: web-platform-tests' reftests drawn on the host as
//! html.library draws them, and compared.
//!
//! **A page** is read by the `html` module - html.library's own code -,
//! XHTML (`.xht`, `.xhtml`) and SVG (`.svg`) as XML; styled by the `css` module as
//! css.library styles it, with the standard's defaults and no look of
//! the system's; laid out and painted for WPT's viewport of 800 by 600
//! pixels; and its display list drawn as `DrawPage` draws it: every
//! edge on the whole pixel it rounds to, the half up, a colour that is
//! not opaque laid over what is beneath, pictures scaled - mixed, or
//! each pixel the nearest - and text from whole pixels, glyph after
//! glyph, each moving the point on by its advance rounded to whole
//! pixels, and by the letter and word spacing as graphics adds it up
//! (`_shaped.spaceOut`). The glyphs are their outlines, read by
//! truetype.library's code and filled by vector.library's, not hinted
//! but fitted up and down as truetype.library 1.10's font images fit
//! them - the baseline, the x-height and the cap height on whole rows
//! (`render.Scale`), a bolder face's as diskfont's `Fit` has it -, as
//! the machine draws a page's text, and a character that is not shown
//! - a joiner, a soft hyphen, a variation selector - takes no room.
//!
//! **Fonts** are the disk's Liberation families (`--fonts`, where
//! scripts/fetch-fonts.sh puts them) and WPT's Ahem, which the tests
//! take for installed. The generic families are Liberation's Serif,
//! Sans and Mono, `cursive` and `fantasy` its Sans, `math` STIX Two
//! Math (`--math`, the file scripts/fetch-fonts.sh fetches) where it is
//! given, else the serif; Arial, Helvetica,
//! Times and Courier, and the names of their stand-ins, are the generic
//! family html.library takes them for; a list of nothing that is had is
//! in the serif. A face is chosen as CSS chooses it - the nearest width,
//! the slant, the nearest weight - and opened at its em in 64ths of a
//! pixel, its ascender and its descender each rounded to whole pixels,
//! the half up, as truetype.library opens one at an em (`TTSIZE_EM`).
//! A cluster the face's font has no glyphs for is drawn in a fallback
//! family's face, at the same em on the same baseline, the line keeping
//! the face's measures - as graphics.library draws a fallback's glyph.
//! The families are those `--fallback` names, one for each, in the
//! order given: the build hands them in as the disks' font.prefs names
//! them under FALLBACK - Noto Sans Devanagari, Noto Sans Arabic, Noto
//! Sans Armenian, Noto Sans CJK's Japanese, Noto Color Emoji -, each
//! with its faces; the
//! other fonts of a collection are families a page may name, as the
//! disks have them (Noto Sans CJK's regions, Noto Sans Mono CJK). Those
//! `--named` gives are such families alone, no text falling back to
//! them: the build hands in Noto Serif CJK, a page's `serif` in
//! Japanese, Korean and Chinese (html.library 1.68). As
//! diskfont.library makes a face's fallbacks, each family's face is the
//! one nearest the face's width and slant and 400 - the regular face
//! fontconfig gives Chrome for a character - drawn bolder where the
//! weight its text was asked at is 600 or more, `font-synthesis` lets a
//! bold be made and the face is lighter -, a family's own face
//! falls back only to the families after it, and a face whose font has
//! tables a text is shaped by is shaped, with the face's features and
//! language, kerned as the face it falls back from is (`shapingOf`).
//! As graphics.library 0.67 picks the font of a cluster, an emoji is
//! drawn by the first face that draws it in the form it asks for - a
//! picture or the pen -, any other cluster by the first that has each of
//! its characters, or that shapes it whole by itself (`faceFor`); a
//! colour picture of a font without outlines (Noto Color Emoji's) is
//! drawn scaled from the strike nearest above the em.
//!
//! **A page's own fonts** (`@font-face`) are made as html.library 1.7
//! makes them (`page/_webfont.zig`): a source read from the checkout -
//! WOFF and WOFF2 unpacked by diskfont.library's code, Brotli by
//! compression.library's -, or `local()` a family's full or PostScript
//! name; its faces taken as CSS takes them, opened at the em times
//! `size-adjust`, on its axes where it varies (its weight and width,
//! then its look's: the optical size, the slant, `font-variation-
//! settings`) and with its overrides of the line's measures. A
//! character is drawn in the first face whose `unicode-range` holds it
//! and whose font has it, else in the rest of the list. Its text is
//! shaped by truetypeshaping's code with the features, language and
//! palette of its look (`page/_look.zig`), and glyphs in colour
//! (`COLR`) are painted as `DrawPage` paints them
//! (`page/colourglyph.zig`). A system face is shaped as diskfont.library
//! 1.10 shapes one whose outline has a `GSUB`, `GPOS` or `kern` table -
//! its text kerned and ligated as truetypeshaping's `ShapeText` does
//! with no features asked, as Chrome shapes it - with its look's
//! features and language, and small capitals a font has none of are
//! made of its capitals.
//! What each character is and where a text breaks the layout asks
//! unicode.library, made on the ROM's exec brought up on the host
//! (`host_rom`).
//!
//! **A column of vertical text** is measured (the seam's `column`) and
//! drawn (`Fonts.drawColumn`) as graphics.library 0.65 sets one in
//! diskfont 1.20's sizes (`column.zig`): each part cut by graphics' own
//! code into the stretches that stand upright and those turned with the
//! line, an upright stretch shaped down the column by truetypeshaping's
//! code - or in cells, in a font a size of which shapes nothing -, a
//! turned one drawn as across with the line turned a quarter.
//!
//! **What a page names** - a `<link>`'s sheet, a picture - is read from
//! the checkout (`--wpt`): an address from `/` from its top, one with a
//! host from its top too (the host is the tests' own server), any other
//! against the page's file, or against its `<base>` or its sheet's
//! address; a `data:` address is its own bytes.
//!
//! **A reftest** is a page with a `<link rel="match">` or
//! `<link rel="mismatch">`. It passes when it is drawn as one of the
//! pages it matches is - they are what may be drawn, each - and unlike
//! every one it mismatches, as near as its `<meta name="fuzzy">` allows
//! - a reference named there for that one alone. Not run, and said why: a page or reference with a script
//! (one that waits for it, `reftest-wait`, or one a script changes), a
//! page the server writes (`.sub.`), one for printing (`-print`), one
//! for a person to look at (`-manual`), and one whose reference is not
//! a page (a picture). An SVG document (`.svg`) is a page, read as XML. A reference that is a reftest itself is
//! not followed further.
//!
//! **A check-layout test** is a page that loads WPT's check-layout-th.js
//! and calls its `checkLayout()` on load, as most of css-flexbox's,
//! css-tables' and css-sizing's do. No script is run: the calls are read
//! from the page's scripts and its `onload`, and a page whose scripts do
//! more - change the page first, wait for a frame - is not run. The page
//! is laid out once, and the elements each call's selector finds - as
//! `querySelectorAll` finds them, by html.library's QueryHTMLAll walk -,
//! the parent of each and all each holds, have their `data-*` values
//! held against the page as the script measures it: `offsetWidth` and
//! its kin as Chrome rounds them, each within a pixel. The report counts
//! the values that are not, and the most one is off.
//!
//! **Each test runs in a process of its own** (`fork`), so that one
//! that crashes the engine - and is told by its panic and where it was
//! - or does not end within 10 seconds is a verdict, not the end of the
//! run.
//!
//! Usage:
//! - `htmlcompare --wpt DIR [--fonts DIR] [--fallback FILE] [--math FILE]
//!   [--out DIR] [--boxes] TEST ...`
//!   - tests by their path in the checkout, a verdict each; with `--out`,
//!   a PNG of each reftest: the test, its first reference that failed
//!   (or its first), and where they differ, side by side. With `--boxes`,
//!   each runs in this process, its boxes printed, and a check-layout
//!   test's every value that is not as the page has it.
//! - `htmlcompare --wpt DIR [--fonts DIR] [--fallback FILE] --report
//!   FILE FOLDER` - every
//!   reftest and check-layout test under the folder, a line each into
//!   the report: the verdict
//!   (`pass`, `fail`, `skip`, `crash`, `timeout`, `error`), the pixels
//!   that differ and the most a channel of one does, the test's path,
//!   and why.
//! - `htmlcompare --summary LIST [--chrome FAILS] REPORTS [--write]` -
//!   the reports in a directory counted by folder against LIST, the tests
//!   that pass: one on it that no longer passes fails the run; one that
//!   passes and is not on it is named. With `--write`, LIST is written
//!   again as what passes now. With `--chrome`, the tests FAILS names -
//!   those Chrome itself fails (tools/htmlcompare/wpt-chrome-fail.txt) -
//!   are set aside for a second count, in all and by folder: how many of
//!   the tests that are run and Chrome passes pass here. It changes no
//!   verdict and not how the run ends.
//! - `htmlcompare [--wpt DIR] [--fonts DIR] [--fallback FILE] [--size
//!   WxH] [--boxes] [--lines]
//!   [--act LIST] --draw FILE --out PNG` - a page drawn; with `--boxes`,
//!   its boxes printed, where each is on the page and how large; with
//!   `--lines`, its lines' text, each after the `id` over it. With
//!   `--act`, what a user does done to it first, as html.library's
//!   `ActivateNode` and `PageKey` do it - LIST's steps by commas:
//!   `press=ID` (a press in the middle of the element ID), `type=TEXT`
//!   (its characters as keys), `key=NAME` (`tab`, `enter`, `left`,
//!   `right`, `up`, `down`, `home`, `end`, `backspace`, `delete`,
//!   `escape`, `space`, each with `shift-` before it for Shift),
//!   `hit=X:Y` (what is at the point X,Y of the page, in pixels, printed
//!   as Chrome's `elementFromPoint` names it - its `id`, else its tag -,
//!   with the place in the text found: the text's start, the offset).
//! - `htmlcompare --fonts DIR [--fallback FILE] --corpus DIR [--detail
//!   [--sizes]]` - each
//!   page of the corpus (scripts/fetch-html-corpus.py) laid out at the
//!   size Chrome laid it out at, its text measured as Chrome measured it
//!   there - its advances as the outline and its kerning have them,
//!   added up and rounded up to a 64th once - and its elements' boxes held
//!   against Chrome's: how many are within a pixel of them on every
//!   side, and how much of what a later row lays out - floats, flex,
//!   grid, tables - the page uses. With `--detail`, the first boxes that
//!   are not, and where the trees part, if they do; with `--sizes` too,
//!   the first whose size is not - not merely moved with what came
//!   before them. With `--memory`, in place of the boxes, what each
//!   page holds part by part - its tree, its style sheets, its styles,
//!   its boxes, what layout leaves, its display list, its pictures - and
//!   how long each step takes, laid out once and again, and its first
//!   thirty links hovered one after another (`Page.setState`): the html
//!   and css plan's row 12; of those painted again, how many damaged
//!   only a part (`Page.changed`, the tiled compositor's second step),
//!   and that part held against the display lists compared whole; where
//!   it is less than theirs, the viewport drawn before and after, and a
//!   pixel that changed outside it named. With `--hover-all`, every
//!   element of the page hovered so, the viewport scrolled to each, not
//!   its first links.
//! - `htmlcompare --hint-dump FONT EM64 TEXT` - the font's blue zones
//!   at an em of EM64 64ths of a pixel, and each character of TEXT's
//!   glyph's points' heights as truetype.library hints them (FreeType's
//!   light autofitter), in 64ths of a pixel: held against FreeType's.
//!
//! Each takes `--hyphenation DIR` too: hyph-utf8's patterns
//! (scripts/fetch-hyphenation.sh), made into the sets locale.library
//! reads from LOCALE:Hyphenation, which text is hyphenated by where its
//! language asks (`hyphens: auto`); without, none is. `--fallback` may
//! be given again for each fallback family, in the order the text falls
//! back to them, and names a family's faces by commas:
//! `--fallback NotoSansArabic-Regular.ttf,NotoSansArabic-Bold.ttf`; a
//! file of several fonts (`.ttc`) is read for its first, or with `#N`
//! behind its name for its Nth from 0. And `--workers N`:
//! the cascade styles on N tasks (`CSSA_Workers`), a large page's
//! elements gathered first and styled ahead, as html.library 1.57 styles
//! on a machine of N cores; 1, the default, styles every element in the
//! walk. With `--check-ahead` too, each element styled ahead is styled
//! again in the walk and held against it (the css module's
//! `Ahead.check`), and a corpus run says how many were and how many
//! were not the same.

const std = @import("std");
const sdk = @import("sdk");
const html = @import("html");
const style_ = @import("css");
const module = @import("vector");
const tt = @import("truetype");
const pictures = @import("pictures");
const svgdraw = @import("svgdraw");
const shaping = @import("shaping");
const look_mod = @import("look");
const colourglyph = @import("colourglyph");
const fontfiles = @import("fontfiles");
const embolden = @import("embolden");
const column = @import("column.zig");
const film = @import("film.zig");
const brotli = @import("brotli");
const host_rom = @import("host_rom");
const UnicodeBase = sdk.interface.unicode.UnicodeBase;
const css = sdk.css;
const tts = sdk.truetypeshaping;
const compression = sdk.compression;
const vector = sdk.vector;
const truetype = sdk.truetype;
const graphics = sdk.graphics;
const unicode = @import("unicode_tables");
const utf8 = sdk.utility.utf8;
const hyphenation = sdk.locale.hyphenation;
const Hook = sdk.utility.Hook;
const linux = std.os.linux;
const posix = std.posix;
const Io = std.Io;
const mem = std.mem;
const ascii = std.ascii;

const seam = html.page_seam;
const page_mod = html.page;
const paint = html.page_paint;
const effects = html.page_fx;
const tree = html.tree;
const parse = html.parse;
const Node = tree.Node;

const unit = seam.unit;

/// WPT's viewport.
const view_width = 800;
const view_height = 600;

/// How long a test may take, in milliseconds, before it is a timeout.
const default_time = 10_000;

/// The longest path the pages name that is followed.
const most_path = 2048;

fn fatal(comptime fmt: []const u8, args: anytype) noreturn {
    std.debug.print("htmlcompare: " ++ fmt ++ "\n", args);
    std.process.exit(1);
}

// --- memory --------------------------------------------------------------------------

const gpa = std.heap.smp_allocator;

/// The bytes each module holds of the host's memory now: what
/// `--memory` prints.
var page_live: usize = 0;
var css_live: usize = 0;
var draw_live: usize = 0;

/// Counted as several threads may count at once: the css module's
/// helpers style ahead in `css_memory` on threads of their own.
fn alloc8(context: ?*anyopaque, bytes: usize) ?[*]align(8) u8 {
    const block = gpa.alignedAlloc(u8, .@"8", bytes) catch return null;
    if (context) |c| _ = @atomicRmw(usize, @as(*usize, @ptrCast(@alignCast(c))), .Add, bytes, .monotonic);
    return block.ptr;
}

fn free8(context: ?*anyopaque, block: [*]align(8) u8, bytes: usize) void {
    if (context) |c| _ = @atomicRmw(usize, @as(*usize, @ptrCast(@alignCast(c))), .Sub, bytes, .monotonic);
    gpa.free(block[0..bytes]);
}

/// The three modules' memory, the host's, each counted; the css
/// module's sort the heap sort its host tests sort with, as
/// utility.library's SortArray.
const page_memory = html.memory.Memory{ .context = &page_live, .allocFn = alloc8, .freeFn = free8 };
const css_memory = style_.memory.Memory{ .context = &css_live, .allocFn = alloc8, .freeFn = free8, .sorter = .{ .sortFn = heapSort } };
const draw_memory = module.Memory{ .context = &draw_live, .allocFn = alloc8, .freeFn = free8 };

fn heapSort(_: ?*anyopaque, array: [*]u8, count: usize, size: usize, hook: *Hook) void {
    const Heap = struct {
        array: [*]u8,
        size: usize,
        hook: *Hook,

        fn before(h: @This(), a: usize, b: usize) bool {
            const answer: isize = @bitCast(h.hook.entry.?(h.hook, h.array + a * h.size, h.array + b * h.size));
            return answer < 0;
        }

        fn swap(h: @This(), a: usize, b: usize) void {
            for (h.array[a * h.size ..][0..h.size], h.array[b * h.size ..][0..h.size]) |*x, *y| mem.swap(u8, x, y);
        }

        fn siftDown(h: @This(), root: usize, end: usize) void {
            var parent = root;
            while (true) {
                var child = parent * 2 + 1;
                if (child >= end) return;
                if (child + 1 < end and h.before(child, child + 1)) child += 1;
                if (!h.before(parent, child)) return;
                h.swap(parent, child);
                parent = child;
            }
        }
    };
    const h: Heap = .{ .array = array, .size = size, .hook = hook };
    var first = count / 2;
    while (first > 0) {
        first -= 1;
        h.siftDown(first, count);
    }
    var end = count;
    while (end > 1) {
        end -= 1;
        h.swap(0, end);
        h.siftDown(0, end);
    }
}

// --- styles ---------------------------------------------------------------------------

/// css.library's calls, as the `css` module answers them: the engine's
/// host tests' styler.
const Styler = struct {
    fn styler(s: *Styler) seam.Styler {
        return .{ .context = s, .vtable = &vtable };
    }

    const vtable = seam.Styler.VTable{
        .parseSheet = parseSheet,
        .disposeSheet = disposeSheet,
        .parseDeclarations = parseDeclarations,
        .parseHints = parseHints,
        .disposeDeclarations = disposeDeclarations,
        .createCascade = createCascade,
        .disposeCascade = disposeCascade,
        .addSheet = addSheet,
        .usesHas = usesHas,
        .markWords = markWords,
        .mark = mark,
        .style = style,
        .stylePseudo = stylePseudo,
        .styleOver = styleOver,
        .leave = leave,
        .enterShadowTree = enterShadowTree,
        .leaveShadowTree = leaveShadowTree,
        .reset = reset,
        .calc = calc,
        .systemColour = systemColour,
        .matchMedia = matchMedia,
        .sourceSize = sourceSize,
        .stateEffects = stateEffects,
        .restart = restart,
        .startTransitions = startTransitions,
        .freeTransitions = freeTransitions,
        .gather = gather,
        .styleAhead = styleAhead,
        .styleCue = styleCue,
        .attachCueSheets = attachCueSheets,
        .counterStyle = counterStyle,
        .calcWith = calcWith,
        .stylePositionTry = stylePositionTry,
    };

    fn cascadeOf(c: *css.Cascade) *style_.cascade.Cascade {
        return @ptrCast(@alignCast(c));
    }

    fn parseSheet(_: *anyopaque, bytes: []const u8, origin: css.Origin, address: ?[*:0]const u8, media: ?[]const u8, in_tree: u32) ?*css.Sheet {
        const sheet = style_.sheet.parse(css_memory, bytes, .{
            .origin = switch (origin) {
                .user_agent => .user_agent,
                .user => .user,
                .author => .author,
            },
            .tree = in_tree,
            .address = if (address) |a| mem.span(a) else null,
            .media = media,
        }) catch return null;
        return @ptrCast(sheet);
    }
    fn disposeSheet(_: *anyopaque, sheet: *css.Sheet) void {
        style_.sheet.dispose(@ptrCast(@alignCast(sheet)));
    }
    fn parseDeclarations(_: *anyopaque, text: []const u8) ?*css.Declarations {
        return @ptrCast(style_.sheet.parseDeclarations(css_memory, text) catch return null);
    }
    fn hintAt(hints: []const css.Hint, i: usize) style_.sheet.Hint {
        return .{ .name = mem.span(hints[i].name), .value = hints[i].value[0..hints[i].length] };
    }
    fn parseHints(_: *anyopaque, hints: []const css.Hint) ?*css.Declarations {
        return @ptrCast(style_.sheet.parseHints(css_memory, hints.len, hints, hintAt) catch return null);
    }
    fn disposeDeclarations(_: *anyopaque, d: *css.Declarations) void {
        style_.sheet.disposeDeclarations(@ptrCast(@alignCast(d)));
    }
    fn settingsOf(s: *const seam.Settings) style_.cascade.Settings {
        return .{
            .width = s.width,
            .height = s.height,
            .dark = s.dark,
            .dpi = s.dpi,
            .font_size = s.font_size,
            .monospace_size = s.monospace_size,
            .quirks = s.quirks,
            .palette = s.palette,
            .font_hook = s.font_hook,
            .reduced_motion = s.reduced_motion,
            .workers = s.workers,
            // The document's own language, as html.library 1.66 hands
            // it to css.library (`CSSA_Language`).
            .language = if (s.document_language) |l| std.mem.span(l) else "",
        };
    }
    /// A cascade; one of several workers styles ahead on the host's
    /// threads (`style.threads`), its kept tables in `css_memory`, which
    /// they share.
    fn createCascade(_: *anyopaque, settings: *const seam.Settings) ?*css.Cascade {
        const cascade = style_.cascade.Cascade.initWith(css_memory, css_memory, settingsOf(settings)) catch return null;
        if (cascade.settings.workers > 1) {
            const threads = gpa.create(style_.threads.Threads) catch {
                cascade.deinit();
                return null;
            };
            threads.* = .{ .memory = css_memory, .cores = cascade.settings.workers, .keep = true };
            cascade.helpers = threads.helpers();
        }
        cascade.ahead.check = check_ahead;
        return @ptrCast(cascade);
    }
    fn disposeCascade(_: *anyopaque, c: *css.Cascade) void {
        const cascade = cascadeOf(c);
        const threads: ?*style_.threads.Threads = if (cascade.helpers) |h| @ptrCast(@alignCast(h.context)) else null;
        ahead_checked += cascade.ahead.checked;
        ahead_mismatches += cascade.ahead.mismatches;
        cascade.deinit();
        if (threads) |t| {
            t.deinit();
            gpa.destroy(t);
        }
    }
    fn addSheet(_: *anyopaque, c: *css.Cascade, sheet: *css.Sheet) bool {
        cascadeOf(c).addSheet(@ptrCast(@alignCast(sheet))) catch return false;
        return true;
    }
    fn usesHas(_: *anyopaque, c: *css.Cascade) bool {
        return cascadeOf(c).usesLookAhead() catch false;
    }
    fn markWords(_: *anyopaque, c: *css.Cascade) u32 {
        return cascadeOf(c).markWords() catch 0;
    }
    /// The module's own, which gathers too on a cascade of several
    /// workers (1.30).
    fn mark(_: *anyopaque, c: *css.Cascade, e: *const css.Element) bool {
        return cascadeOf(c).mark(e);
    }
    fn style(_: *anyopaque, c: *css.Cascade, e: *const css.Element) ?*const css.Style {
        return cascadeOf(c).enter(e) catch null;
    }
    fn stylePseudo(_: *anyopaque, c: *css.Cascade, pseudo: css.Pseudo) ?*const css.Style {
        return cascadeOf(c).stylePseudo(pseudo) catch null;
    }
    fn styleOver(_: *anyopaque, c: *css.Cascade, pseudo: ?css.Pseudo, up: u32, parent: *const css.Style) ?*const css.Style {
        return cascadeOf(c).styleOver(pseudo, up, parent) catch null;
    }
    fn styleCue(_: *anyopaque, c: *css.Cascade, node: *const css.Element, parent: *const css.Style) ?*const css.Style {
        return cascadeOf(c).styleCue(node, parent) catch null;
    }
    fn attachCueSheets(_: *anyopaque, c: *css.Cascade, sheets: []const *css.Sheet) bool {
        const list: [*]const *const style_.sheet.Sheet = @ptrCast(sheets.ptr);
        return cascadeOf(c).attachCueSheets(list[0..sheets.len]) catch false;
    }
    fn counterStyle(_: *anyopaque, c: *css.Cascade, name: [*:0]const u8, found: *?*const css.CounterStyle) bool {
        found.* = cascadeOf(c).counterStyle(std.mem.span(name)) catch null;
        return true;
    }
    fn leave(_: *anyopaque, c: *css.Cascade) void {
        cascadeOf(c).leave();
    }
    fn enterShadowTree(_: *anyopaque, c: *css.Cascade) bool {
        cascadeOf(c).enterShadow(null) catch return false;
        return true;
    }
    fn leaveShadowTree(_: *anyopaque, c: *css.Cascade) void {
        cascadeOf(c).leaveShadow();
    }
    fn reset(_: *anyopaque, c: *css.Cascade, settings: *const seam.Settings) void {
        cascadeOf(c).reset(settingsOf(settings));
    }
    fn calc(_: *anyopaque, e: *const css.Calc, basis: f32) f32 {
        return @floatCast(style_.computed.calcValue(e, basis, css_memory));
    }
    fn calcWith(_: *anyopaque, e: *const css.Calc, basis: f32, query: *const css.AnchorQuery) f32 {
        return @floatCast(style_.anchors.calcValueWith(e, basis, query, css_memory));
    }
    fn stylePositionTry(_: *anyopaque, c: *css.Cascade, own: *const css.Style, index: u32) ?*const css.Style {
        return cascadeOf(c).stylePositionTry(own, index) catch null;
    }
    fn systemColour(_: *anyopaque, c: *css.Cascade, element: *const css.Style, colour: css.SystemColour) u32 {
        const settings = cascadeOf(c).settings;
        const dark = style_.computed.usedDarkOf(element.text.color_scheme, settings.dark);
        const i = @intFromEnum(colour);
        if (settings.palette) |p| return if (dark) p.dark[i] else p.light[i];
        return if (dark) style_.colour.dark_palette[i] else style_.colour.light_palette[i];
    }

    fn matchMedia(_: *anyopaque, c: *css.Cascade, query: []const u8) ?bool {
        return cascadeOf(c).matchMedia(query) catch null;
    }

    fn sourceSize(_: *anyopaque, c: *css.Cascade, sizes: []const u8) ?f32 {
        const size = (cascadeOf(c).sourceSize(sizes) catch return null) orelse return null;
        return @floatCast(size);
    }

    fn stateEffects(_: *anyopaque, c: *css.Cascade, element: *const css.Element, states: css.ElementState) u32 {
        return cascadeOf(c).stateEffects(element, states) catch (css.CSSSE_SELF | css.CSSSE_DESCENDANTS | css.CSSSE_SIBLINGS | css.CSSSE_ANCESTORS);
    }

    fn restart(_: *anyopaque, c: *css.Cascade) void {
        cascadeOf(c).restart();
    }
    fn startTransitions(_: *anyopaque, c: *css.Cascade, e: *css.Element, before: *const css.Style, after: *const css.Style) bool {
        return cascadeOf(c).startTransitions(e, before, after) catch (e.transitions != null);
    }
    fn freeTransitions(_: *anyopaque, c: *css.Cascade, t: *css.Transitions) void {
        cascadeOf(c).freeTransitions(t);
    }
    /// `GatherElement` and `StyleAheadTagList` as css.library 1.30
    /// answers them, its workers the host's threads: with one walk,
    /// nothing styled ahead and the walk that gathered ended.
    fn gather(_: *anyopaque, c: *css.Cascade, e: *const css.Element) bool {
        return cascadeOf(c).gather(e);
    }
    fn styleAhead(_: *anyopaque, c: *css.Cascade, pseudos: u32) u32 {
        return cascadeOf(c).styleAheadAsked(pseudos, 0);
    }
};

/// `--workers`: how many tasks style a page's cascade
/// (`seam.Settings.workers`).
var styling_workers: u32 = 1;

/// `--check-ahead`: each element styled ahead is styled again in the
/// walk and held against it (the css module's `Ahead.check`); how many
/// were, of the cascades disposed, and how many were not the same.
var check_ahead = false;
var ahead_checked: usize = 0;
var ahead_mismatches: usize = 0;

// --- fonts ----------------------------------------------------------------------------

/// A font file: the family its names give it, how heavy and how wide it
/// is drawn, and whether it leans; its full and PostScript names, which
/// a page's `local()` names it by.
const FontFile = struct {
    family: []const u8,
    full: []const u8 = "",
    postscript: []const u8 = "",
    font: tt.outline.Font,
    weight: u16,
    stretch: u16,
    italic: bool,
};

/// How a face's text is shaped, by truetypeshaping.library's code: the
/// features and the language html.library 1.7 opens the face with
/// (`page/_look.zig`).
const Shaping = struct {
    features: []const tts.Feature,
    language: u32,
};

/// A face at an em: what the text seam hands the engine. A face of one
/// font draws its own glyphs; one that is `split` draws its runs each in
/// a face of its own.
const Face = struct {
    file: *const FontFile,
    /// The outline as it is drawn: the file's, in the palette asked for.
    font: tt.outline.Font,
    /// In 64ths of a pixel; 0 or less for text of no size, which takes
    /// no room and is not drawn.
    em: i32,
    metrics: seam.Metrics,
    /// Advances in 64ths as the outline has them, not rounded to whole
    /// pixels: as graphics.library 0.67 sets text for html.library 1.50
    /// (`RPTAG_FractionalText`), and as Chrome does.
    fractional: bool = false,
    /// Text measured as Blink measures it, for the corpus: its
    /// advances - shaped, where it is - added up exact and the sum
    /// rounded up to a 64th once, not each advance to a 64th as
    /// graphics does.
    snapped: bool = false,
    /// What it was opened with beyond its file and em: its look's.
    key: u64 = 0,
    /// Its text shaped - a page's own font's always, the system's where
    /// its font has layout tables or the look asks for features or a
    /// language; null for glyph after glyph.
    shaping: ?*const Shaping = null,
    /// Its glyphs have layers in colour (`COLR`), painted.
    colour: bool = false,
    split: ?Split = null,
    /// The face a cluster its font has no glyphs for is looked for in
    /// first: the first fallback family's (`--fallback`) at the same em,
    /// which has the next family's as its own `fallback`, and so on - a
    /// chain, as diskfont.library's `TextFont.fallback`; null without.
    fallback: ?*const Face = null,
    /// How far each glyph's outline is grown outward, in pixels: half the
    /// pen of the bold Chrome makes where the family has none as heavy as
    /// asked, as diskfont.library 1.25 draws a face asked so
    /// (`DFA_Embolden`, `font/_embolden.zig`); 0 for the outline as it is.
    bolder: f32 = 0,
    /// The weight its fallbacks are asked at - the text's as asked - and
    /// whether a bold may be made of them (`font-synthesis-weight`), as
    /// html.library 1.65 asks diskfont.library 1.26 for them
    /// (`DFA_FallbackWeight`, `DFA_FallbackSynthesis`); a weight of 0 is
    /// the face's own.
    fallback_weight: u16 = 0,
    fallback_bold: bool = true,

    /// The font's units to pixels.
    fn scale(face: *const Face) f32 {
        return @as(f32, @floatFromInt(face.em)) / (64 * @as(f32, @floatFromInt(face.font.units_per_em)));
    }

    /// How far `glyph` moves the point, in 64ths.
    fn advance(face: *const Face, glyph: u32) i32 {
        return face.advanceOf(tt.outline.advanceOf(&face.font, glyph));
    }

    /// An advance of `units` of the font in 64ths: whole pixels, or as
    /// the outline has it where the face is `fractional`.
    fn advanceOf(face: *const Face, units: i64) i32 {
        const upem: i64 = face.font.units_per_em;
        if (face.fractional) return @intCast(@divFloor(units * face.em * 2 + upem, 2 * upem));
        const per = 64 * upem;
        return @intCast(@divFloor(units * face.em + @divFloor(per, 2), per) * unit);
    }
};

/// Whether `font` is a variable font whose weight goes past 400.
fn boldAxis(font: *const tt.outline.Font) bool {
    for (0..font.vary.axis_count) |i| {
        const axis = tt.variation.axisOf(font, @intCast(i));
        if (axis.tag == truetype.tableTag("wght") and axis.maximum > 400) return true;
    }
    return false;
}

/// How far a face's outlines are grown for a bold made at an em of `em`
/// 64ths: half Skia's fake-bold pen.
fn bolderOf(em: i32) f32 {
    if (em <= 0) return 0;
    return embolden.penOf(@as(f32, @floatFromInt(em)) / unit) / 2;
}

/// A face whose text is drawn in several: a page's own font, or small
/// capitals made.
const Split = union(enum) {
    web: *Composite,
    caps: Caps,
};

/// What a made small capital is of the em (`page/_runs.zig`).
const small_scale: f32 = 0.7;

/// A face whose small capitals are made, as html.library 1.7 makes them
/// where a font has none (CSS Fonts 4 §6.5): its text in `base`, its
/// small letters (all its letters where `all`) as capitals in `small`,
/// at 70%.
const Caps = struct {
    base: *const Face,
    small: *const Face,
    all: bool,
};

/// A page's own font (`@font-face`), as html.library 1.7 makes one
/// (`page/_webfont.zig`): the faces of its family the font group takes,
/// the later rule first; a character drawn in the first whose
/// `unicode-range` holds it and whose font has it, the rest in the
/// families after it in the list (`rest`).
const Composite = struct {
    fonts: *Fonts,
    parts: [most_parts]Part = undefined,
    count: usize = 0,
    rest: *const Face,
    /// The font group's em, in 64ths, its weight, width and slant.
    em: i32,
    weight: f32,
    width: f32,
    italic: bool,
    /// The family's name, which `@font-palette-values` names it by.
    name: []const u8,
    /// The font group, for its features and palette.
    font: css.Font,
    /// Under `font-size-adjust`, the aspect of its first available font
    /// each part is sized to, as html.library 1.78 sizes it; 0 for none.
    aspect: f32 = 0,

    const most_parts = 16;

    /// Which part draws `char`: the first that holds it, can be had and
    /// has its glyph, or `count` for the rest. Where the rest has none
    /// either, nor its fallback, the first part that holds it draws its
    /// mark of none - as the system draws one in the face asked for once
    /// its fallback families have none -; a control character, which no
    /// font draws, stays with the rest.
    fn ownerOf(c: *Composite, char: u32) usize {
        var first: ?usize = null;
        for (c.parts[0..c.count], 0..) |*part, i| {
            if (!holds(part.rule, char)) continue;
            const face = c.fonts.openPart(c, part) orelse continue;
            if (unseen(char) or drawnGlyph(&face.font, char) != 0) return i;
            if (first == null) first = i;
        }
        if (first) |i| {
            if (char > 0x20 and (char < 0x7F or char > 0x9F) and !hasChar(c.rest, char)) return i;
        }
        return c.count;
    }
};

/// Whether `face` draws `char` with a glyph of its own: a page's own
/// font where one of its parts or its rest does.
fn hasChar(face: *const Face, char: u32) bool {
    if (face.split) |split| switch (split) {
        .web => |c| {
            for (c.parts[0..c.count]) |*part| {
                if (!holds(part.rule, char)) continue;
                const opened = c.fonts.openPart(c, part) orelse continue;
                if (drawnGlyph(&opened.font, char) != 0) return true;
            }
            return hasChar(c.rest, char);
        },
        .caps => {},
    };
    var at: ?*const Face = face;
    while (at) |one| : (at = one.fallback) {
        if (drawnGlyph(&one.font, char) != 0) return true;
    }
    return false;
}

/// Whether a size of `font` shapes its text on the machine: diskfont
/// gives one whose outline has a table a text is shaped by a `shape`
/// hook (`font/_font.zig`'s `hasLayout`).
fn hasLayout(font: *const tt.outline.Font) bool {
    for ([_]*const [4]u8{ "GSUB", "GPOS", "kern" }) |name| {
        if (tt.outline.findTableByTag(font, truetype.tableTag(name))) |table| {
            if (table.len != 0) return true;
        }
    }
    return false;
}

/// How a system face whose look asks nothing is shaped where its font
/// has layout tables (`hasLayout`), and a fallback face of a face shaped
/// by nothing here: as diskfont.library's `shape` hook asks
/// truetypeshaping's `ShapeText`, with no features - kerned and ligated
/// as the font's tables say - in its script's default language.
const plain_shaping = Shaping{ .features = &.{}, .language = tts.TTS_LANGUAGE_DEFAULT };

/// `plain_shaping` for the corpus (`Face.snapped`), whose boxes Chrome
/// gave with its text's kerning off (scripts/fetch-html-corpus.py's
/// `font-kerning: none`): a system face shaped only where its look asks
/// for features or a language, and then with its kerning off first, as
/// a fallback face of one shaped by nothing is.
const unkerned_features = [_]tts.Feature{.{ .tag = truetype.tableTag("kern"), .value = 0 }};
const unkerned_shaping = Shaping{ .features = &unkerned_features, .language = tts.TTS_LANGUAGE_DEFAULT };

/// How a face shaped by nothing here is shaped where its font has
/// layout tables: kerned, or for the corpus not (`unkerned_shaping`).
fn plainOf(face: *const Face) *const Shaping {
    return if (face.snapped) &unkerned_shaping else &plain_shaping;
}

/// How a face is shaped where graphics.library asks a size of its font
/// on the machine: as it is here, or - not shaped here, its font with
/// layout tables - as a fallback face is.
fn machineShaping(face: *const Face) ?*const Shaping {
    return face.shaping orelse if (hasLayout(&face.font)) plainOf(face) else null;
}

/// What a cluster asks of the glyphs it is drawn with, as
/// graphics.library 0.67 reads it (`text/_shaped.zig`'s `formOf`): a
/// picture where it is one, the pen where it is an emoji drawn as text,
/// nothing for any other - or a cluster of one byte.
const Form = enum { any, picture, text };

fn formOf(cluster: []const u8) Form {
    if (cluster.len < 2) return .any;
    if (host_unicode.IsPictured(cluster.ptr, cluster.len)) return .picture;
    return if (host_unicode.CharEmoji(utf8.read(cluster).char) == .none) .any else .text;
}

/// Whether a cluster of `text` may ask for a form (`formOf`): one of
/// more than a byte that starts with an emoji.
fn asksForms(text: []const u8) bool {
    var at: usize = 0;
    while (at < text.len) {
        const char = decodeAt(text, &at);
        if (char < 0x80 and (at >= text.len or text[at] < 0x80)) continue;
        if (host_unicode.CharEmoji(char) != .none) return true;
    }
    return false;
}

/// The form the face of one font draws `cluster` in by itself, as
/// graphics.library 0.67 asks (`text/_shaped.zig`'s `drawnBy`): `.any`
/// where it lacks a glyph of it - the first character's, or one its
/// shaping makes, or with no shaping any character's -, else a picture
/// for a font of colour pictures and the pen for any other.
fn drawnBy(face: *const Face, cluster: []const u8) Form {
    if (drawnGlyph(&face.font, utf8.read(cluster).char) == 0) return .any;
    if (machineShaping(face)) |how| {
        const glyphs = shape(face, how, cluster, .{}, false) orelse return .any;
        defer gpa.free(glyphs);
        for (glyphs) |g| {
            if (g.glyph == 0) return .any;
        }
    } else {
        var at: usize = 0;
        while (at < cluster.len) {
            if (drawnGlyph(&face.font, decodeAt(cluster, &at)) == 0) return .any;
        }
    }
    return if (face.font.strikes.colour) .picture else .text;
}

/// Whether the face of one font has a glyph for each character of
/// `cluster`, as graphics.library 0.67 asks (`text/_shaped.zig`'s
/// `hasEach`): a letter and a mark that make one character are that one
/// where the font has it, so a font with `é` draws `e` and U+0301 before
/// a fallback that has the two. A character that is not shown, or a
/// control, which no font draws, counts as had (`hasCluster`).
fn hasEach(face: *const Face, cluster: []const u8) bool {
    var at: usize = 0;
    while (at < cluster.len) {
        var char = decodeAt(cluster, &at);
        while (at < cluster.len) {
            var after = at;
            const whole = host_unicode.ComposeChars(char, decodeAt(cluster, &after));
            if (whole == 0 or tt.outline.glyphIndex(&face.font, whole) == 0) break;
            char = whole;
            at = after;
        }
        if (char < 0x20 or (char >= 0x7F and char <= 0x9F) or unseen(char)) continue;
        if (drawnGlyph(&face.font, char) == 0) return false;
    }
    return true;
}

/// The glyph `font` draws `char` with, as diskfont.library 1.24's glyph
/// hook and truetypeshaping.library 1.16 take it: the line and the
/// paragraph separator are the font's space, as Blink draws them.
fn drawnGlyph(font: *const tt.outline.Font, char: u32) u32 {
    return tt.outline.glyphIndex(font, if (char == 0x2028 or char == 0x2029) ' ' else char);
}

/// Whether a face that lacks one of the cluster's characters may draw it
/// all the same (`text/_shaped.zig`'s `otherForms`): a letter and its
/// marks may be one character or several, a space of a set width is the
/// space moved, a character that is not shown needs no glyph.
fn otherForms(cluster: []const u8) bool {
    const first = utf8.read(cluster);
    if (first.length < cluster.len) return true;
    if (host_unicode.BaseLetter(first.char) != 0) return true;
    return switch (host_unicode.CharClass(first.char)) {
        .space, .format => true,
        else => first.char == 0x2011,
    };
}

/// Whether the face's shaping makes glyphs of `cluster` by itself that
/// its font has (`text/_shaped.zig`'s `shapesAlone`).
fn shapesAlone(face: *const Face, cluster: []const u8) bool {
    const how = machineShaping(face) orelse return false;
    const glyphs = shape(face, how, cluster, .{}, false) orelse return false;
    defer gpa.free(glyphs);
    for (glyphs) |g| {
        if (g.glyph == 0) return false;
    }
    return true;
}

/// The face of the chain `face` heads - it, then its fallbacks in their
/// order - that draws `cluster`, as graphics.library 0.67 picks the font
/// of a cluster (`text/_shaped.zig`'s `fontFor`): an emoji the first
/// that draws it in the form it asks for; else the first that has a
/// glyph for each of its characters; else, for a cluster a shaper may
/// have another form of, the first whose shaping draws it whole by
/// itself. Null where none does.
fn faceFor(face: *const Face, cluster: []const u8) ?*const Face {
    const form = formOf(cluster);
    var at: ?*const Face = face;
    if (form != .any) {
        while (at) |one| : (at = one.fallback) {
            if (drawnBy(one, cluster) == form) return one;
        }
    }
    at = face;
    while (at) |one| : (at = one.fallback) {
        if (hasEach(one, cluster)) return one;
    }
    if (!otherForms(cluster)) return null;
    at = face;
    while (at) |one| : (at = one.fallback) {
        if (shapesAlone(one, cluster)) return one;
    }
    return null;
}

/// Whether the face of one font `face` has a glyph for every character
/// of `cluster` - a character that is not shown, or a control, which no
/// font draws, counting as had.
fn hasCluster(face: *const Face, cluster: []const u8) bool {
    var at: usize = 0;
    while (at < cluster.len) {
        const char = decodeAt(cluster, &at);
        if (char < 0x20 or (char >= 0x7F and char <= 0x9F) or unseen(char)) continue;
        if (drawnGlyph(&face.font, char) == 0) return false;
    }
    return true;
}

/// A face of a page's own font: its rule, and its face once opened.
const Part = struct {
    rule: *const css.FontFace,
    state: enum { waiting, open, failed } = .waiting,
    face: ?*Face = null,
};

/// Whether `face`'s ranges hold `char`.
fn holds(face: *const css.FontFace, char: u32) bool {
    const ranges = face.ranges orelse return true;
    for (ranges[0..face.range_count]) |r| {
        if (char >= r.first and char <= r.last) return true;
    }
    return false;
}

/// Whether `char` goes with the character before it: a combining mark,
/// a joiner, a variation selector.
fn joins(char: u32) bool {
    return (char >= 0x300 and char <= 0x36F) or char == 0x200C or char == 0x200D or (char >= 0xFE00 and char <= 0xFE0F) or
        (char >= 0x1AB0 and char <= 0x1AFF) or (char >= 0x1DC0 and char <= 0x1DFF) or (char >= 0x20D0 and char <= 0x20FF) or
        (char >= 0xE0100 and char <= 0xE01EF);
}

/// The generic families, as Liberation's.
fn genericFamily(g: css.Generic) ?[]const u8 {
    return switch (g) {
        .none, .emoji => null,
        .serif, .ui_serif, .fangsong => "Liberation Serif",
        // The mathematics font (`--math`), as the 64-bit disks' font.prefs
        // names it (html.library 1.53); where it is not had, the serif.
        .math => "STIX Two Math",
        .sans_serif, .system_ui, .ui_sans_serif, .ui_rounded, .cursive, .fantasy => "Liberation Sans",
        .monospace, .ui_monospace => "Liberation Mono",
    };
}

/// The names html.library takes for the generic families where the disk
/// has no family of the name.
const stand_ins = [_]struct { []const u8, []const u8 }{
    .{ "arial", "Liberation Sans" },
    .{ "arialmt", "Liberation Sans" },
    .{ "helvetica", "Liberation Sans" },
    .{ "helvetica neue", "Liberation Sans" },
    .{ "arimo", "Liberation Sans" },
    .{ "times", "Liberation Serif" },
    .{ "times new roman", "Liberation Serif" },
    .{ "timesnewromanpsmt", "Liberation Serif" },
    .{ "tinos", "Liberation Serif" },
    .{ "courier", "Liberation Mono" },
    .{ "courier new", "Liberation Mono" },
    .{ "couriernewpsmt", "Liberation Mono" },
    .{ "cousine", "Liberation Mono" },
};

/// The characters that are not shown: they take no room.
fn unseen(char: u32) bool {
    return switch (char) {
        0xAD, 0x34F, 0x61C, 0x115F, 0x1160, 0x17B4, 0x17B5, 0x180B...0x180F, 0x200B...0x200F, 0x202A...0x202E, 0x2060...0x206F, 0x3164, 0xFE00...0xFE0F, 0xFEFF, 0xFFA0, 0x1BCA0...0x1BCA3, 0x1D173...0x1D17A, 0xE0000...0xE0FFF => true,
        else => false,
    };
}

/// The word separators of CSS Text, which word spacing follows.
fn isWordSeparator(char: u32) bool {
    return switch (char) {
        0x20, 0xA0, 0x1361, 0x10100, 0x10101, 0x1039F, 0x1091F => true,
        else => false,
    };
}

/// 64ths of a pixel as whole pixels, the half up.
fn wholePixels(sixty_fourths: i64) i32 {
    return @intCast(@divFloor(sixty_fourths + 32, 64));
}

/// exec.library's memory calls on the host's, for diskfont's and
/// compression.library's code that unpacks WOFF and WOFF2.
const HostExec = struct {
    const header = 16;

    pub fn AllocVec(_: *HostExec, size: usize, flags: u32) ?*anyopaque {
        const block = gpa.alignedAlloc(u8, .@"16", size + header) catch return null;
        const length: *usize = @ptrCast(block.ptr);
        length.* = block.len;
        if (flags & sdk.exec.MEMF_CLEAR != 0) @memset(block[header..], 0);
        return block.ptr + header;
    }

    pub fn FreeVec(_: *HostExec, memory: ?*anyopaque) void {
        const given: [*]u8 = @ptrCast(memory orelse return);
        const start: [*]align(16) u8 = @alignCast(given - header);
        const length: *usize = @ptrCast(start);
        gpa.free(start[0..length.*]);
    }
};

/// compression.library's `Uncompress` on the host: zlib by Zig's own
/// code, Brotli by the library's.
const HostCompression = struct {
    pub fn Uncompress(_: *HostCompression, stream: *compression.Stream, format: u32) i32 {
        const input = (stream.next_in orelse return compression.COMPRESSERR_STREAM)[0..stream.avail_in];
        const output = (stream.next_out orelse return compression.COMPRESSERR_STREAM)[0..stream.avail_out];
        switch (format) {
            compression.FORMAT_ZLIB => {
                var reader: Io.Reader = .fixed(input);
                var window: [std.compress.flate.max_window_len]u8 = undefined;
                var unpacking: std.compress.flate.Decompress = .init(&reader, .zlib, &window);
                const n = unpacking.reader.readSliceShort(output) catch return compression.COMPRESSERR_DATA;
                stream.total_out = n;
                return compression.COMPRESS_OK;
            },
            compression.FORMAT_BROTLI => {
                var exec_: HostExec = .{};
                var state: brotli.State = undefined;
                brotli.begin(&state);
                stream.state = &state;
                stream.total_in = 0;
                stream.total_out = 0;
                defer {
                    brotli.end(&state, &exec_);
                    stream.state = null;
                }
                return switch (brotli.run(&state, stream, true, &exec_)) {
                    compression.COMPRESS_END => compression.COMPRESS_OK,
                    compression.COMPRESS_OK => compression.COMPRESSERR_BUFFER,
                    else => |failed| failed,
                };
            },
            else => return compression.COMPRESSERR_STREAM,
        }
    }
};

/// truetype.library's `GlyphPaints` on the host, for html.library's
/// colour glyphs (`page/colourglyph.zig`): the steps of a glyph of the
/// outline, in its palette.
const ColourSteps = struct {
    pub fn GlyphPaints(_: *ColourSteps, outline: *truetype.Outline, glyph: u32, steps: ?[*]truetype.PaintStep, room: u32) u32 {
        const font: *const tt.outline.Font = @ptrCast(@alignCast(outline));
        if (glyph >= font.glyph_count) return 0;
        return tt.colour.stepsOf(font, glyph, steps, room);
    }
};

/// A glyph's outline added to a path, in the font's units, y up: what
/// the colour glyphs' layers are clipped to and filled.
const GlyphAdder = struct {
    fonts: *Fonts,

    pub fn add(a: *GlyphAdder, outline: *truetype.Outline, glyph: u32, path: *vector.Path) bool {
        const font: *const tt.outline.Font = @ptrCast(@alignCast(outline));
        return a.fonts.addGlyph(font, glyph, @ptrCast(@alignCast(path)));
    }
};

const Fonts = struct {
    files: std.ArrayList(*FontFile) = .empty,
    faces: std.ArrayList(*Face) = .empty,
    /// The families a cluster the face asked for has no glyphs for is
    /// looked for in, in their order, as font.prefs' FALLBACK names them
    /// on the machine: each `--fallback`'s files, by no family's name.
    fallbacks: std.ArrayList([]*FontFile) = .empty,
    /// The colour pictures of fonts without outlines read, by the font
    /// and the glyph's picture (`pictureOf`); null for one that could
    /// not be.
    glyph_pictures: std.AutoHashMapUnmanaged([2]usize, ?*const pictures.Picture) = .empty,
    /// Text set from its advances in 64ths, as graphics.library 0.67
    /// sets html.library 1.50's (`RPTAG_FractionalText`).
    fractional: bool = true,
    /// Text measured as Blink measures it (the corpus:
    /// `Face.snapped`).
    snapped: bool = false,
    /// The cascade's hook for a font's units (`ex`, `ch` ...).
    hook: css.FontHook = .{ .function = fontHook },
    /// While a text's intercepts are found (`interceptsOf`): where its
    /// glyphs cross the band, in place of drawing them.
    catching: ?*Catching = null,
    /// Room for a glyph's contours and its segments, for the largest of
    /// the fonts; and for a varied one's deltas.
    points: []tt.outline.Point = &.{},
    ends: []u32 = &.{},
    flags: []u8 = &.{},
    verbs: []u8 = &.{},
    segment_points: []vector.Point = &.{},
    deltas: []align(4) u8 = &.{},
    /// Room a glyph is hinted in (`tt.autohint.roomOf`).
    hint_room: []u8 = &.{},
    /// Room for a glyph drawn bolder (`Face.bolder`): its points in
    /// pixels, made lines and grown, and the path of it.
    bold: struct {
        points: []embolden.P = &.{},
        ends: []u32 = &.{},
        verbs: []u8 = &.{},
        path: []vector.Point = &.{},
    } = .{},
    /// The page laid out and drawn, whose `@font-face` rules name fonts
    /// of its own; and how many pages there were before it, which the
    /// faces made of them are kept by.
    page: ?*page_mod.Page = null,
    generation: u32 = 0,
    /// How many pages were entered: the next one's `generation`.
    pages: u32 = 0,
    /// The fonts' files the pages fetched, by their addresses: unpacked,
    /// or null for one that could not be had.
    loaded: std.ArrayList(Loaded) = .empty,
    /// The faces of the pages' own fonts and the faces with small
    /// capitals made, by what they were made for.
    made: std.ArrayList(Made) = .empty,
    /// The texts measured down a column, kept (`columnLength`).
    columns: ColumnMeasures = .{},
    /// Where texts' glyphs crossed bands (`interceptsOf`), kept as the
    /// machine keeps them (`page/_page.zig`'s `Held.crossed`): the faces
    /// are the run's.
    crossed: html.page_ink.Cuts = .{},
    /// The faces at the sizes rasters drawn at a scale draw them, made as
    /// they are drawn (`zoomedFace`).
    zoomed: std.ArrayList(ZoomedFace) = .empty,

    const ZoomedFace = struct { face: *const Face, zoom: f32, scaled: *const Face };

    /// `face` as drawn on a raster drawn at `zoom`, as html.library 1.62
    /// opens it (`page/_zoom.zig`): at that many times its em - a page's
    /// own font's group at that size, small capitals made of their two
    /// faces each so -, made the first time, kept for the run.
    fn zoomedFace(f: *Fonts, face: *const Face, zoom: f32) *const Face {
        if (zoom == 1 or face.em <= 0) return face;
        for (f.zoomed.items) |z| {
            if (z.face == face and z.zoom == zoom) return z.scaled;
        }
        // A page's own font: its font group at that size.
        if (face.split) |split| if (split == .web) {
            const c = split.web;
            const made = f.webFaceOf(&c.font, @as(f32, @floatFromInt(c.em)) / unit * zoom) orelse return face;
            f.zoomed.append(gpa, .{ .face = face, .zoom = zoom, .scaled = made }) catch {};
            return made;
        };
        const out = gpa.create(Face) catch return face;
        out.* = face.*;
        const em = @round(@as(f64, @floatFromInt(face.em)) * zoom);
        out.em = @intFromFloat(std.math.clamp(em, 1, 1 << 24));
        if (face.fallback) |fb| out.fallback = f.zoomedFace(fb, zoom);
        if (face.split) |split| switch (split) {
            .caps => |c| out.split = .{ .caps = .{ .base = f.zoomedFace(c.base, zoom), .small = f.zoomedFace(c.small, zoom), .all = c.all } },
            .web => {},
        };
        f.zoomed.append(gpa, .{ .face = face, .zoom = zoom, .scaled = out }) catch {};
        return out;
    }

    const Loaded = struct { key: u64, bytes: ?[]const u8 };
    const Made = struct { key: u64, face: *Face };

    /// Every TrueType and OpenType file in `dir`: one not read the end
    /// of the run, said why - not a page laid out without its fonts,
    /// each face it asks for missing.
    fn addDirectory(f: *Fonts, io: Io, dir_path: []const u8) void {
        var dir = Io.Dir.cwd().openDir(io, dir_path, .{ .iterate = true }) catch |e| fatal("{s}: {t}", .{ dir_path, e });
        defer dir.close(io);
        var it = dir.iterate();
        const had = f.files.items.len;
        var seen: usize = 0;
        defer if (f.files.items.len == had) fatal("{s}: no fonts among its {d} entries", .{ dir_path, seen });
        while (it.next(io) catch |e| fatal("{s}: {t}", .{ dir_path, e })) |entry| {
            seen += 1;
            if (entry.kind != .file) continue;
            if (!mem.endsWith(u8, entry.name, ".ttf") and !mem.endsWith(u8, entry.name, ".otf")) continue;
            const bytes = dir.readFileAlloc(io, entry.name, gpa, .limited(32 << 20)) catch |e| fatal("{s}/{s}: {t}", .{ dir_path, entry.name, e });
            f.add(bytes) catch |e| fatal("{s}/{s} ({d} bytes): {t}", .{ dir_path, entry.name, bytes.len, e });
        }
    }

    /// The font at `path`, where there is one: a checkout without Ahem
    /// is read without it.
    fn addFile(f: *Fonts, io: Io, path: []const u8) void {
        const bytes = Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(32 << 20)) catch |e| switch (e) {
            error.FileNotFound => return,
            else => fatal("{s}: {t}", .{ path, e }),
        };
        f.add(bytes) catch |e| fatal("{s} ({d} bytes): {t}", .{ path, bytes.len, e });
    }

    /// A fallback family, the last so far: the faces `list` names by
    /// commas, each the first font of its file - or with `#N` behind its
    /// name, the Nth of a collection, from 0.
    fn addFallback(f: *Fonts, io: Io, list: []const u8) void {
        var files: std.ArrayList(*FontFile) = .empty;
        var names = mem.tokenizeScalar(u8, list, ',');
        while (names.next()) |name| {
            var path = name;
            var index: u32 = 0;
            if (mem.lastIndexOfScalar(u8, name, '#')) |hash| {
                index = std.fmt.parseInt(u32, name[hash + 1 ..], 10) catch fatal("{s}: no font number after the #", .{name});
                path = name[0..hash];
            }
            const bytes = Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(32 << 20)) catch fatal("{s}: not read", .{path});
            const file = f.collectionFace(bytes, index) orelse fatal("{s}: no font", .{name});
            files.append(gpa, file) catch return;
            // A family a page may name too, as diskfont.library finds a
            // family of FONTS: by its name - and the other fonts of a
            // collection, as the disk has the regions' families of Noto
            // Sans CJK's (html.library 1.64 names them for Japanese,
            // Korean and Chinese text).
            f.files.append(gpa, file) catch return;
            const count = truetype.fontCount(bytes);
            var other: u32 = 0;
            while (other < count) : (other += 1) {
                if (other == index) continue;
                const face = f.collectionFace(bytes, other) orelse continue;
                f.files.append(gpa, face) catch return;
            }
        }
        if (files.items.len == 0) fatal("--fallback {s}: no fonts", .{list});
        f.fallbacks.append(gpa, files.toOwnedSlice(gpa) catch return) catch return;
    }

    /// Every font of the file at `path` - each of a collection - as a
    /// family a page may name, as diskfont.library finds a family of
    /// FONTS by its name, which no text falls back to (`--named`).
    fn addNamed(f: *Fonts, io: Io, path: []const u8) void {
        const bytes = Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(32 << 20)) catch fatal("{s}: not read", .{path});
        const count = @max(truetype.fontCount(bytes), 1);
        var index: u32 = 0;
        const had = f.files.items.len;
        while (index < count) : (index += 1) {
            const face = f.collectionFace(bytes, index) orelse continue;
            f.files.append(gpa, face) catch return;
        }
        if (f.files.items.len == had) fatal("--named {s}: no fonts", .{path});
    }

    /// Font `index` of a file's `bytes`, opened and named; null where it
    /// holds none of that number.
    fn collectionFace(f: *Fonts, bytes: []const u8, index: u32) ?*FontFile {
        const file = gpa.create(FontFile) catch return null;
        if (!tt.outline.open(&file.font, bytes.ptr, @intCast(bytes.len), index, null, 0)) {
            gpa.destroy(file);
            return null;
        }
        file.family = nameOf(&file.font, truetype.TTNAME_TYPO_FAMILY) orelse nameOf(&file.font, truetype.TTNAME_FAMILY) orelse "";
        file.full = nameOf(&file.font, truetype.TTNAME_FULL) orelse "";
        file.postscript = nameOf(&file.font, truetype.TTNAME_POSTSCRIPT) orelse "";
        file.weight = file.font.weight;
        file.stretch = file.font.stretch;
        file.italic = file.font.style & graphics.FSF_ITALIC != 0;
        f.roomFor(&file.font);
        f.hintInit(&file.font);
        return file;
    }

    /// The faces `face` falls back to, as diskfont.library makes a
    /// face's fallbacks (`font/_font.zig`'s `fallbackOf`): of the
    /// families after the one `face` is of, if it is one of them, the
    /// first's face at `face`'s em, opened as `face` is - its look, its
    /// advances -, the next's its own fallback, and so on; null without
    /// one, or for text of no size.
    fn fallbackOf(f: *Fonts, face: *const Face) ?*const Face {
        if (face.em <= 0) return null;
        var first: usize = 0;
        for (f.fallbacks.items, 0..) |family, i| {
            for (family) |file| {
                if (file == face.file) first = i + 1;
            }
        }
        if (first >= f.fallbacks.items.len) return null;
        // Of the family, the face nearest the one it falls back from:
        // the nearest width, then the slant, then the weight nearest 400
        // - fontconfig gives Chrome a family's regular face for a
        // character, whatever the text's weight -, drawn bolder where the
        // text was asked at 600 or more, a bold may be made and the face
        // is lighter than 600, as Chrome 159's fallback on Linux
        // (`PlatformFallbackFontForCharacter`) and diskfont.library 1.27.
        const weight: u16 = if (face.fallback_weight != 0) face.fallback_weight else face.file.weight;
        const bold = weight >= 600 and face.fallback_bold;
        const family = f.fallbacks.items[first];
        var file = family[0];
        var best_rank: u64 = std.math.maxInt(u64);
        for (family) |one| {
            const rank = (@as(u64, stretchRank(face.file.stretch, one.stretch)) << 34) |
                (@as(u64, @intFromBool(one.italic != face.file.italic)) << 33) |
                weightRank(400, one.weight);
            if (rank >= best_rank) continue;
            file = one;
            best_rank = rank;
        }
        const bolder: f32 = if (bold and file.font.weight < 600) bolderOf(face.em) else 0;
        for (f.faces.items) |made| {
            if (made.file == file and made.em == face.em and made.key == face.key and made.fractional == face.fractional and made.snapped == face.snapped and made.bolder == bolder and
                made.fallback_weight == weight and made.fallback_bold == face.fallback_bold) return made;
        }
        const made = gpa.create(Face) catch return null;
        // Shaped where a size of its font shapes on the machine (a face
        // of diskfont's whose outline has layout tables), with the
        // features and the language of the face it falls back from.
        const shaped_by = face.shaping orelse if (hasLayout(&file.font)) plainOf(face) else null;
        made.* = .{ .file = file, .font = file.font, .em = face.em, .metrics = .{ .ascent = 0, .descent = 0 }, .fractional = face.fractional, .snapped = face.snapped, .key = face.key, .shaping = shaped_by, .bolder = bolder, .fallback_weight = weight, .fallback_bold = face.fallback_bold };
        made.fallback = f.fallbackOf(made);
        f.measureFace(made);
        f.faces.append(gpa, made) catch return null;
        return made;
    }

    /// The colour picture of `glyph` in `font`, a font without outlines,
    /// for an em of `em` 64ths: of the strike nearest above the em, as
    /// truetype.library renders one (`render/_picture.zig`), and the
    /// strike's measures of it; null for none, or one that cannot be read.
    fn pictureOf(f: *Fonts, font: *const tt.outline.Font, glyph: u32, em: i32) ?struct { picture: *const pictures.Picture, found: tt.strike.Picture } {
        if (!font.strikes.colour or em <= 0) return null;
        const found = tt.strike.pictureAt(font, glyph, .{ .num = @intCast(em), .den = @intCast(unit) }) orelse return null;
        if (found.form != .png) return null;
        const key = [2]usize{ @intFromPtr(font.data), found.bytes.at };
        const entry = f.glyph_pictures.getOrPut(gpa, key) catch return null;
        if (!entry.found_existing) {
            entry.value_ptr.* = null;
            if (pictures.read(gpa, (font.data + found.bytes.at)[0..found.bytes.len])) |read| {
                const held = gpa.create(pictures.Picture) catch return null;
                held.* = read;
                entry.value_ptr.* = held;
            }
        }
        const picture = entry.value_ptr.* orelse return null;
        if (picture.width != found.metrics.width or picture.height != found.metrics.rows) return null;
        return .{ .picture = picture, .found = found };
    }

    /// A font file's first font, among the fonts the pages ask for.
    fn add(f: *Fonts, bytes: []const u8) error{ OutOfMemory, NotAFont, Unnamed }!void {
        const file = try gpa.create(FontFile);
        if (!tt.outline.open(&file.font, bytes.ptr, @intCast(bytes.len), 0, null, 0)) return error.NotAFont;
        file.family = nameOf(&file.font, truetype.TTNAME_TYPO_FAMILY) orelse nameOf(&file.font, truetype.TTNAME_FAMILY) orelse return error.Unnamed;
        file.full = nameOf(&file.font, truetype.TTNAME_FULL) orelse "";
        file.postscript = nameOf(&file.font, truetype.TTNAME_POSTSCRIPT) orelse "";
        file.weight = file.font.weight;
        file.stretch = file.font.stretch;
        file.italic = file.font.style & graphics.FSF_ITALIC != 0;
        try f.files.append(gpa, file);
        f.roomFor(&file.font);
        f.hintInit(&file.font);
    }

    fn nameOf(font: *const tt.outline.Font, which: u32) ?[]const u8 {
        var called: [64]u8 = undefined;
        const len = tt.names.nameOf(font, which, &called, called.len);
        if (len == 0) return null;
        return gpa.dupe(u8, called[0..@min(len, called.len - 1)]) catch null;
    }

    /// Room for the largest glyph of `font`.
    fn roomFor(f: *Fonts, font: *const tt.outline.Font) void {
        const verbs, const points = tt.segments.mostOf(font);
        grow(tt.outline.Point, &f.points, font.max_points + 1);
        grow(u32, &f.ends, font.max_contours + 1);
        grow(u8, &f.flags, font.max_points + 1);
        grow(u8, &f.verbs, verbs);
        grow(vector.Point, &f.segment_points, points);
        if (tt.outline.isVaried(font) and f.deltas.len < tt.variation.Scratch.bytes(font.max_points + 1)) {
            const more = gpa.alignedAlloc(u8, .of(f32), tt.variation.Scratch.bytes(font.max_points + 1)) catch return;
            if (f.deltas.len != 0) gpa.free(f.deltas);
            f.deltas = more;
        }
    }

    /// The font's hinting found, as truetype.library's `OpenOutline`
    /// finds it (`render/_autohint.zig`): Chrome's FreeType light
    /// autofitter's heights.
    fn hintInit(f: *Fonts, font: *tt.outline.Font) void {
        var c = tt.outline.Contours{ .points = f.points, .ends = f.ends, .flags = f.flags };
        if (tt.outline.isVaried(font) and f.deltas.len != 0) c.vary = tt.variation.Scratch.within(f.deltas.ptr, font.max_points + 1);
        grow(u8, &f.hint_room, tt.autohint.roomOf(font.max_points + 1, font.max_contours + 1));
        const coverage: ?[]u8 = gpa.alignedAlloc(u8, .of(u64), tt.autohint.coverageBytes(font.glyph_count)) catch null;
        tt.autohint.init(font, &c, .within(&f.hint_room), coverage);
    }

    fn grow(comptime T: type, room: *[]T, n: usize) void {
        if (room.len >= n) return;
        const more = gpa.alloc(T, n) catch return;
        if (room.len != 0) gpa.free(room.*);
        room.* = more;
    }

    fn has(f: *const Fonts, family: []const u8) bool {
        for (f.files.items) |file| {
            if (ascii.eqlIgnoreCase(file.family, family)) return true;
        }
        return false;
    }

    /// The family `font` asks for, as html.library finds it.
    fn familyOf(f: *const Fonts, font: *const css.Font) []const u8 {
        for (font.families[0..font.family_count]) |family| {
            if (family.generic != .none) {
                if (genericFamily(family.generic)) |name| {
                    if (f.has(name)) return name;
                }
                if (family.generic == .math and f.has("Liberation Serif")) return "Liberation Serif";
                continue;
            }
            const name = mem.span(family.name);
            if (f.has(name)) return name;
            for (stand_ins) |s| {
                if (ascii.eqlIgnoreCase(s[0], name) and f.has(s[1])) return s[1];
            }
        }
        return "Liberation Serif";
    }

    /// The face of `family` nearest what `font` asks: the nearest width,
    /// then the slant, then the nearest weight.
    fn fileOf(f: *const Fonts, font: *const css.Font) ?*const FontFile {
        const family = f.familyOf(font);
        const weight: u16 = @intFromFloat(std.math.clamp(font.weight, 1, 1000));
        const stretch: u16 = @intFromFloat(std.math.clamp(font.width * 10, 500, 2000));
        const italic = font.style.kind != .normal;
        var best: ?*const FontFile = null;
        var best_rank: u64 = 0;
        for (f.files.items) |file| {
            if (!ascii.eqlIgnoreCase(file.family, family)) continue;
            const rank = (@as(u64, stretchRank(stretch, file.stretch)) << 34) |
                (@as(u64, @intFromBool(file.italic != italic)) << 33) |
                weightRank(weight, file.weight);
            if (best != null and rank >= best_rank) continue;
            best = file;
            best_rank = rank;
        }
        return best orelse if (f.files.items.len != 0) f.files.items[0] else null;
    }

    fn stretchRank(asked: u16, have: u16) u32 {
        if (have == asked) return 0;
        if ((have < asked) == (asked <= 1000)) return distance(asked, have);
        return 0x10000 + distance(asked, have);
    }

    fn weightRank(asked: u16, have: u16) u32 {
        if (asked >= 400 and asked <= 500) {
            if (have >= asked and have <= 500) return distance(asked, have);
            if (have < asked) return 0x1000 + distance(asked, have);
            return 0x2000 + distance(asked, have);
        }
        if (asked < 400) return if (have <= asked) distance(asked, have) else 0x1000 + distance(asked, have);
        return if (have >= asked) distance(asked, have) else 0x1000 + distance(asked, have);
    }

    fn distance(a: u16, b: u16) u32 {
        return if (a > b) a - b else b - a;
    }

    fn fonts(f: *Fonts) seam.Fonts {
        return .{ .context = f, .vtable = &.{
            .open = open,
            .close = close,
            .width = width,
            .column = columnLength,
            .levels = levels,
            .table = fontTable,
            .glyph = glyphNumber,
            .glyphBox = glyphBox,
            .ink = inkOf,
            .fallbacks = fallbacksOf,
            .around = widthAround,
            .column_around = columnAround,
            .along = alongOf,
            .intercepts = interceptsOf,
        } };
    }

    /// Where a text's glyphs cross a band, as html.library 1.73 finds it
    /// on the machine (`page/_page.zig`'s `interceptsIn`): the text laid
    /// out as it is drawn (`draw`), each glyph's outline - in the face
    /// that draws it - crossing the band as Skia finds it
    /// (`seam.Fonts.interceptOf`), in 64ths from the text's left.
    fn interceptsOf(context: *anyopaque, handle: *anyopaque, text: []const u8, spacing: seam.Spacing, rtl: bool, fraction: i32, top: i32, bottom: i32, out: []seam.Fonts.Span) usize {
        const f: *Fonts = @ptrCast(@alignCast(context));
        const face: *const Face = @ptrCast(@alignCast(handle));
        if (face.em <= 0) return 0;
        const key = html.page_ink.keyOf(face, false, text, spacing, rtl, top, bottom, 0, fraction, null);
        if (f.crossed.find(key, text.len)) |kept| {
            const n = @min(kept.len, out.len);
            for (out[0..n], kept[0..n]) |*o, k| o.* = .{ .from = k[0], .to = k[1] };
            return n;
        }
        const n = interceptsFound(f, face, text, spacing, rtl, fraction, top, bottom, out);
        var room: [128][2]i32 = undefined;
        if (n <= room.len) {
            for (room[0..n], out[0..n]) |*r, o| r.* = .{ o.from, o.to };
            f.crossed.keep(page_memory, key, text.len, room[0..n]);
        }
        return n;
    }

    /// `interceptsOf` found anew.
    fn interceptsFound(f: *Fonts, face: *const Face, text: []const u8, spacing: seam.Spacing, rtl: bool, fraction: i32, top: i32, bottom: i32, out: []seam.Fonts.Span) usize {
        const context: *anyopaque = f;
        const handle: *anyopaque = @constCast(face);
        var catching = Catching{ .top = @as(f32, @floatFromInt(top)) / unit, .bottom = @as(f32, @floatFromInt(bottom)) / unit, .out = out };
        const was = f.catching;
        f.catching = &catching;
        defer f.catching = was;
        var nowhere: Raster = undefined;
        const from: i32 = fraction + if (rtl) width(context, handle, text, spacing, true) else 0;
        f.draw(&nowhere, face, text, from, 0, 0xFF000000, spacing, rtl, null);
        for (out[0..catching.n]) |*sp| sp.* = .{ .from = sp.from - fraction, .to = sp.to - fraction };
        return catching.n;
    }

    /// The glyph a character is drawn as in a face and where its ink
    /// lies along the line, as html.library 1.67 has graphics.library's
    /// `TextGlyphs` lay it out and truetype.library measure it
    /// (`page/_page.zig`'s `alongOf`): in the face of one font that
    /// draws it, after an ideograph of its (`seam.Fonts.han_before`),
    /// shaped in its language where it is shaped, else by the
    /// character map; down a column (`down`), standing upright as
    /// truetypeshaping's code shapes it down one (`column.shapeDown`).
    /// In the font of the chain that draws it - a fallback's where the
    /// face's own lacks it, shaped with the face's features, as
    /// html.library 1.70 measures it -; false where it is drawn as more
    /// than one glyph, or none draws it.
    fn alongOf(_: *anyopaque, handle: *anyopaque, char: u32, down: bool, alone: bool, out: *seam.Fonts.Along) bool {
        const face: *const Face = @ptrCast(@alignCast(handle));
        if (face.em <= 0 or char > 0x10FFFF) return false;
        var bytes: [4]u8 = undefined;
        const n = std.unicode.utf8Encode(@intCast(char), &bytes) catch return false;
        var parts = Parts{};
        eachRun(face, bytes[0..n], &parts);
        const part = parts.face orelse return false;
        if (parts.count != 1) return false;
        const own = if (part.fallback != null) faceFor(part, bytes[0..n]) orelse return false else part;
        const font = &own.font;
        const em = own.em;
        const upem = font.units_per_em;
        if (upem == 0) return false;
        // After an ideograph of the font's, so it is shaped as Han, as
        // Blink shapes it in the language's script for Han.
        var han: ?u21 = null;
        for (seam.Fonts.han_before) |c| {
            if (alone) break;
            if (tt.outline.glyphIndex(font, c) == 0) continue;
            han = c;
            break;
        }
        var text_room: [8]u8 = undefined;
        const text = seam.Fonts.afterHan(&text_room, han, bytes[0..n]);
        const at: u32 = @intCast(text.len - n);
        var room: [look_mod.most_features + 6]tts.Feature = undefined;
        const glyphs = if (down)
            (if (column.shapes(font)) column.shapeDown(font, downOf(own, .{}, &room), text, gpa) else null)
        else if (own.shaping) |how| shape(own, how, text, .{}, false) else null;
        defer if (glyphs) |g| gpa.free(g);
        var g: tts.ShapedGlyph = .{};
        if (glyphs) |shaped| {
            var found: u32 = 0;
            for (shaped) |one| {
                if (one.cluster != at) continue;
                g = one;
                found += 1;
            }
            if (found != 1) return false;
        } else {
            if (down) return false;
            g.glyph = tt.outline.glyphIndex(font, char);
            g.advance = tt.outline.advanceOf(font, g.glyph);
        }
        if (g.glyph == 0 or g.glyph >= font.glyph_count) return false;
        const b = tt.outline.boxOf(font, g.glyph);

        const inked = b[2] > b[0] and b[3] > b[1];
        // Across from the point, rightwards; down from the top of its
        // place, its outline's y up.
        const start: i64 = if (!inked) 0 else if (down) -(@as(i64, g.y_offset) + b[3]) else @as(i64, g.x_offset) + b[0];
        const end: i64 = if (!inked) 0 else if (down) -(@as(i64, g.y_offset) + b[1]) else @as(i64, g.x_offset) + b[2];
        out.* = .{
            .glyph = g.glyph,
            .advance = scaledUnits(g.advance, em, upem, .trunc),
            .start = scaledUnits(start, em, upem, .nearest),
            .end = scaledUnits(end, em, upem, .nearest),
        };
        return true;
    }

    /// How far `text` moves the point in `face` shaped with `before` and
    /// `after` it, as html.library 1.57 has graphics.library 0.68 shape
    /// it (`page/_page.zig`'s `widthAround`): not in a face drawn in
    /// several but where one part draws it and them (`aroundShaped`).
    fn widthAround(context: *anyopaque, handle: *anyopaque, before: []const u8, text: []const u8, after: []const u8, spacing: seam.Spacing, rtl: bool, out: *i32) bool {
        _ = context;
        const face: *const Face = @ptrCast(@alignCast(handle));
        if (!aroundShaped(face, &.{ before, text, after })) return false;
        const was = spacingText(text);
        defer spacing_text = was;
        out.* = measureAround(face, before, text, after, spacing, rtl) orelse return false;
        return true;
    }

    /// `widthAround` down a column set as `orientation` says, as
    /// html.library 1.69 has graphics.library 0.68 set it with 0.65's
    /// orientation (`page/_page.zig`'s `columnAround`): the whole set as
    /// a column is (`measureColumn`), the text's own clusters counted.
    fn columnAround(context: *anyopaque, handle: *anyopaque, before: []const u8, text: []const u8, after: []const u8, spacing: seam.Spacing, orientation: seam.Orientation, rtl: bool, out: *i32) bool {
        _ = context;
        const face: *const Face = @ptrCast(@alignCast(handle));
        if (!aroundShaped(face, &.{ before, text, after })) return false;
        const was = spacingText(text);
        defer spacing_text = was;
        out.* = measureColumnAround(face, before, text, after, spacing, orientationOf(orientation), rtl) orelse return false;
        return true;
    }

    /// The lines of the faces other than `face` its text is drawn in, as
    /// html.library 1.57 takes them from graphics.library's `TextGlyphs`
    /// (`page/_page.zig`'s `fallbacksIn`): each run's face that is not
    /// `face`'s own - a fallback's for the clusters its font lacks
    /// (`eachRun`) -, its measures as `measureFace` has them.
    fn fallbacksOf(_: *anyopaque, handle: *anyopaque, given: []const u8, lines: []seam.Fonts.Line) usize {
        const face: *const Face = @ptrCast(@alignCast(handle));
        if (face.em <= 0) return 0;
        // ASCII a system's face draws itself, as html.library 1.78 skips
        // it; a page's font may draw it in another part.
        const web = if (face.split) |split| split == .web else false;
        if (!web) {
            for (given) |byte| {
                if (byte >= 0x80) break;
            } else return 0;
        }
        // Its controls shaped as spaces, as html.library 1.78 (Blink).
        var room: [256]u8 = undefined;
        var text = given;
        var long: ?[]u8 = null;
        defer if (long) |more| gpa.free(more);
        if (web) {
            const into: []u8 = if (given.len <= room.len) room[0..given.len] else blk: {
                long = gpa.alloc(u8, given.len) catch return 0;
                break :blk long.?;
            };
            for (given, 0..) |byte, i| into[i] = if (byte < 0x20 or byte == 0x7F) ' ' else byte;
            text = into;
        }
        var used = Using{ .own = face, .lines = lines };
        eachRun(face, text, &used);
        return used.count;
    }

    /// How far the ink of a text reaches in a face, as html.library 1.53
    /// takes it from graphics.library's `TextGlyphs` (`page/_page.zig`'s
    /// `inkIn`): each run in the face that draws it - a cluster the
    /// font lacks in the fallback (`eachRun`) -, each character's glyph
    /// by the character map, mirrored where `rtl` and the face has the
    /// mirror, its box's sides on the nearest 64th (`scaledUnits`).
    fn inkOf(_: *anyopaque, handle: *anyopaque, text: []const u8, rtl: bool, out: *seam.Fonts.Ink) bool {
        const face: *const Face = @ptrCast(@alignCast(handle));
        if (face.em <= 0) return false;
        var inking = Inking{ .rtl = rtl };
        eachRun(face, text, &inking);
        if (!inking.found) return false;
        out.* = inking.ink;
        return true;
    }

    /// The bytes of a table of a face's font, as html.library 1.53 reads
    /// them through truetype.library's `FontTable`.
    fn fontTable(_: *anyopaque, handle: *anyopaque, tag: u32) ?[]const u8 {
        const face: *const Face = @ptrCast(@alignCast(handle));
        const table = tt.outline.findTableByTag(&face.font, tag) orelse return null;
        return (face.font.data + table.at)[0..table.len];
    }

    /// The glyph of a character in a face's font (`GlyphIndex`).
    fn glyphNumber(_: *anyopaque, handle: *anyopaque, char: u32) u32 {
        const face: *const Face = @ptrCast(@alignCast(handle));
        return tt.outline.glyphIndex(&face.font, char);
    }

    /// A glyph's advance and box at a face's em, as html.library 1.53
    /// takes them from `GlyphMetrics` (`page/_page.zig`'s `scaledBox`):
    /// the advance truncated to a 64th, the box's sides each on the
    /// nearest 64th, as FreeType scales an outline's points for Chrome.
    fn glyphBox(_: *anyopaque, handle: *anyopaque, glyph: u32, box: *seam.Fonts.GlyphBox) bool {
        const face: *const Face = @ptrCast(@alignCast(handle));
        if (glyph >= face.font.glyph_count or face.font.units_per_em == 0 or face.em <= 0) return false;
        const b = tt.outline.boxOf(&face.font, glyph);
        const em = face.em;
        const upem = face.font.units_per_em;
        box.* = .{
            .advance = scaledUnits(tt.outline.advanceOf(&face.font, glyph), em, upem, .trunc),
            .x_min = scaledUnits(b[0], em, upem, .nearest),
            .y_min = scaledUnits(b[1], em, upem, .nearest),
            .x_max = scaledUnits(b[2], em, upem, .nearest),
            .y_max = scaledUnits(b[3], em, upem, .nearest),
        };
        return true;
    }

    /// The page whose fonts are opened from now on.
    fn enter(f: *Fonts, page: ?*page_mod.Page) void {
        f.page = page;
        f.pages +%= 1;
        f.generation = f.pages;
    }

    /// Back to `page`, of `generation`, once a page drawn inside it - a
    /// `foreignObject`'s - is done: its faces still its own.
    fn back(f: *Fonts, page: ?*page_mod.Page, generation: u32) void {
        f.page = page;
        f.generation = generation;
    }

    fn open(context: *anyopaque, font: *const css.Font, metrics: *seam.Metrics) ?*anyopaque {
        const f: *Fonts = @ptrCast(@alignCast(context));
        const face = f.faceOf(font) orelse return null;
        metrics.* = face.metrics;
        return face;
    }

    fn close(_: *anyopaque, _: *anyopaque) void {}

    fn width(context: *anyopaque, handle: *anyopaque, text: []const u8, spacing: seam.Spacing, rtl: bool) i32 {
        _ = context;
        const face: *const Face = @ptrCast(@alignCast(handle));
        const was = spacingText(text);
        defer spacing_text = was;
        return measureRead(face, text, spacing, rtl);
    }

    /// How far `text` moves the point along a column set as
    /// `orientation` says, as graphics.library 0.65 sets one: the
    /// seam's `column` (`measureColumn`), kept by its face and how it is
    /// set (`ColumnMeasures`) - as html.library 1.29 keeps a page's
    /// measures on the machine.
    fn columnLength(context: *anyopaque, handle: *anyopaque, text: []const u8, spacing: seam.Spacing, orientation: seam.Orientation, rtl: bool) i32 {
        const f: *Fonts = @ptrCast(@alignCast(context));
        const face: *const Face = @ptrCast(@alignCast(handle));
        const was = spacingText(text);
        defer spacing_text = was;
        var room: [ColumnMeasures.most_key]u8 = undefined;
        const key = ColumnMeasures.keyOf(&room, face, text, spacing, orientation, rtl) orelse
            return measureColumn(face, text, spacing, orientationOf(orientation), rtl);
        if (f.columns.get(key)) |length| return length;
        const length = measureColumn(face, text, spacing, orientationOf(orientation), rtl);
        f.columns.put(key, length);
        return length;
    }

    /// The levels of a text as truetypeshaping.library's `BidiLevels`
    /// finds them, by its own code.
    fn levels(_: *anyopaque, text: []const u8, base: seam.Base, out: []u8) bool {
        var context: u8 = 0;
        const lender: shaping.buffer.Memory = .{ .context = &context, .allocFn = lend, .freeFn = giveBack };
        return shaping.bidi.resolve(lender, host_unicode, text, switch (base) {
            .left_to_right => .left_to_right,
            .right_to_left => .right_to_left,
            .first_strong => .first_strong,
        }, out);
    }

    /// A block's length is kept in the 16 bytes before it.
    const block_header = 16;

    fn lend(_: *anyopaque, bytes: usize) ?[*]u8 {
        const block = gpa.alignedAlloc(u8, .@"16", bytes + block_header) catch return null;
        const length: *usize = @ptrCast(block.ptr);
        length.* = block.len;
        return block.ptr + block_header;
    }

    fn giveBack(_: *anyopaque, block: [*]u8) void {
        const start: [*]align(16) u8 = @alignCast(block - block_header);
        const length: *usize = @ptrCast(start);
        gpa.free(start[0..length.*]);
    }

    /// The face `font` asks for, made the first time, kept for the run:
    /// with its small capitals made where it asks for them and the font
    /// has none, as html.library 1.7 makes them (`page/_page.zig`'s
    /// `openCapsFace`).
    fn faceOf(f: *Fonts, font: *const css.Font) ?*Face {
        const caps = font.variant_caps;
        const all = caps == .all_small_caps or caps == .all_petite_caps;
        const petite = caps == .petite_caps or caps == .all_petite_caps;
        if (!(all or petite or caps == .small_caps) or font.synthesis_small_caps == .none) return f.faceAt(font, font.size);
        const t = truetype.tableTag;
        const small_tags: []const u32 = if (all) &.{ t("smcp"), t("c2sc") } else &.{t("smcp")};
        const petite_tags: []const u32 = if (all) &.{ t("pcap"), t("c2pc") } else &.{t("pcap")};
        const base = f.faceAt(font, font.size) orelse return null;
        if (base.em <= 0) return base;
        if (hasFeatures(base, if (petite) petite_tags else small_tags)) return base;
        var plain = font.*;
        if (petite and hasFeatures(base, small_tags)) {
            // Small capitals stand in for petite ones.
            plain.variant_caps = if (all) .all_small_caps else .small_caps;
            return f.faceAt(&plain, font.size);
        }
        plain.variant_caps = .normal;
        // To the nearest pixel, as Blink makes the face
        // (`CreateScaledFontData`).
        const small = f.faceAt(&plain, @round(font.size * small_scale)) orelse return base;
        const key = std.hash.Wyhash.hash(1, mem.asBytes(&[_]usize{ @intFromPtr(base), @intFromPtr(small), @intFromBool(all) }));
        for (f.made.items) |m| {
            if (m.key == key) return m.face;
        }
        const face = gpa.create(Face) catch return base;
        face.* = base.*;
        face.split = .{ .caps = .{ .base = base, .small = small, .all = all } };
        f.made.append(gpa, .{ .key = key, .face = face }) catch {};
        return face;
    }

    /// `font` at `size` pixels: a page's own font where the first family
    /// of its list that is had is (`webFaceOf`), else the system's.
    fn faceAt(f: *Fonts, font: *const css.Font, size: f32) ?*Face {
        if (f.webFaceOf(font, size)) |face| return face;
        const file = f.fileOf(font) orelse return null;
        const em = seam.fromPx(size);
        const look = look_mod.of(font, null, &.{}, &.{}, font.script);
        const asked = look.feature_count != 0 or look.has_language;
        const key: u64 = if (asked) look.key() else 0;
        // Made bold as Blink makes one of a system's font: more than 200
        // heavier asked than the face is (`font_cache_skia.cc`), as
        // html.library 1.63 opens it.
        const weight: f32 = std.math.clamp(font.weight, 1, 1000);
        const bolder: f32 = if (font.synthesis_weight == .auto and weight > @as(f32, @floatFromInt(file.font.weight)) + 200) bolderOf(em) else 0;
        const fallback_weight: u16 = @intFromFloat(weight);
        const fallback_bold = font.synthesis_weight == .auto;
        for (f.faces.items) |face| {
            if (face.file == file and face.em == em and face.key == key and face.bolder == bolder and face.fallback_weight == fallback_weight and face.fallback_bold == fallback_bold) return face;
        }
        const face = gpa.create(Face) catch return null;
        face.* = .{ .file = file, .font = file.font, .em = em, .metrics = .{ .ascent = 0, .descent = 0 }, .fractional = f.fractional, .snapped = f.snapped, .key = key, .bolder = bolder, .fallback_weight = fallback_weight, .fallback_bold = fallback_bold };
        // Shaped where a size of its font shapes on the machine (a face
        // of diskfont's whose outline has layout tables), with its look's
        // features and language where it asks for them; for the corpus
        // only where it asks, its kerning off (`unkerned_shaping`).
        if (asked) face.shaping = shapingOf(&look, f.snapped) else if (!f.snapped and hasLayout(&file.font)) face.shaping = &plain_shaping;
        face.fallback = f.fallbackOf(face);
        f.measureFace(face);
        f.faces.append(gpa, face) catch return null;
        return face;
    }

    /// A face's measures, at its em, from its font: its line's from its
    /// `OS/2` where that asks to be set so (`USE_TYPO_METRICS`), as
    /// html.library 1.53 takes them (`page/_page.zig`'s `typoLine`).
    fn measureFace(f: *Fonts, face: *Face) void {
        _ = f;
        const em = face.em;
        if (em <= 0) return;
        const font = &face.font;
        const upem: i64 = font.units_per_em;
        const per: i64 = 64 * upem;
        const line: [3]i32 = typoOf(tableOf(font, "OS/2")) orelse .{ font.ascender, font.descender, font.line_gap };
        const above = @divFloor(@as(i64, line[0]) * em + @divFloor(per, 2), per);
        const below = @divFloor(-@as(i64, line[1]) * em + @divFloor(per, 2), per);
        const scaled = struct {
            fn of(v: i32, e: i32, u: i64) i32 {
                return @intCast(@divTrunc(@as(i64, v) * e, u));
            }
        }.of;
        // An x height and a cap height the `OS/2` does not give: the top
        // of the box of the font's `x`, of its `H`, as html.library 1.71
        // takes them (`page/_page.zig`'s `letterHeights`).
        const x_height = if (font.x_height > 0) font.x_height else font.fit_x_height;
        const cap_height = if (font.cap_height > 0) font.cap_height else font.fit_cap_height;
        face.metrics = .{
            .ascent = @intCast(above * unit),
            .descent = @intCast(below * unit),
            .line_gap = scaled(line[2], em, upem),
            .x_height = scaled(x_height, em, upem),
            .cap_height = scaled(cap_height, em, upem),
            .ex_edge = seam.edgeOf(x_height, em, @intCast(upem)),
            .cap_edge = seam.edgeOf(cap_height, em, @intCast(upem)),
            .underline_offset = -scaled(font.underline_position, em, upem),
            .underline_thickness = scaled(font.underline_thickness, em, upem),
            .strikeout_offset = scaled(font.strikeout_position, em, upem),
            .strikeout_thickness = scaled(font.strikeout_thickness, em, upem),
        };
        // Its em box split by its typographic line, as html.library 1.62
        // splits it (`page/_page.zig`'s `emLine`).
        const em_line = seam.typoSplit(tableOf(font, "OS/2"));
        face.metrics.em_ascent = seam.emAscentOf(em_line[0], em_line[1], em);
        // Its widths from its tables, as the machine reads them
        // (`page/_page.zig`'s `outlineWidths`).
        const widths = seam.tableWidths(tableOf(font, "OS/2"), tableOf(font, "head"));
        face.metrics.average = widths[0];
        face.metrics.widest = widths[1];
        face.metrics.units_per_em = @intCast(@min(font.units_per_em, std.math.maxInt(i32)));
        // Its text's measures kerned ones where they are in 64ths, as
        // html.library 1.51 has a face's (`page/_page.zig`'s
        // `metrics.kerned`): a space's kerning with what is next to it
        // counted - not for the corpus (`unkerned_shaping`).
        face.metrics.kerned = face.fractional and !face.snapped;
        face.metrics.space = measure(face, " ", .{});
        // Measured as the machine measures them, through its fallback
        // where the font has none.
        face.metrics.zero = if (hasChar(face, '0')) measure(face, "0", .{}) else 0;
        face.metrics.ideograph = if (hasChar(face, 0x6C34)) measure(face, "\u{6C34}", .{}) else 0;
    }

    /// The font `font` asks at `size` pixels where the first family of
    /// its list that is had is a page's own, as html.library 1.7 makes
    /// it (`page/_webfont.zig`); null where it is the system's.
    fn webFaceOf(f: *Fonts, font: *const css.Font, size: f32) ?*Face {
        const page = f.page orelse return null;
        const cascade = Styler.cascadeOf(page.cascade orelse return null);
        if ((cascade.fontFace(0) catch null) == null) return null;
        const families = font.families[0..font.family_count];
        for (families, 0..) |family, i| {
            if (family.generic != .none) return null;
            const name = mem.span(family.name);
            var picked: [Composite.most_parts]*const css.FontFace = undefined;
            const n = pickFaces(cascade, name, font, &picked);
            if (n > 0) return f.composite(font, size, families[i + 1 ..], picked[0..n], name);
            if (f.has(name)) return null;
            for (stand_ins) |s| {
                if (ascii.eqlIgnoreCase(s[0], name)) return null;
            }
        }
        return null;
    }

    /// The composite of `rules` for `font` at `size`, the families of
    /// `rest` after it; its first available face - the first that holds
    /// a space - opened for the measures.
    fn composite(f: *Fonts, font: *const css.Font, size: f32, rest: []const css.Family, rules: []const *const css.FontFace, name: []const u8) ?*Face {
        var rest_font = font.*;
        rest_font.families = rest.ptr;
        rest_font.family_count = @intCast(rest.len);
        const rest_face = f.faceAt(&rest_font, size) orelse return null;
        const em = seam.fromPx(size);
        if (em <= 0) return rest_face;
        const look = look_mod.of(font, name, &.{}, &.{}, font.script);
        var hash = std.hash.Wyhash.init(2);
        hash.update(mem.asBytes(&f.generation));
        hash.update(mem.asBytes(&em));
        hash.update(mem.asBytes(&[_]f32{ font.weight, font.width }));
        hash.update(mem.asBytes(&font.style.kind));
        // What it may make bold (`openPart`).
        hash.update(mem.asBytes(&font.synthesis_weight));
        // What `font-size-adjust` sizes the rest at.
        hash.update(&.{ @intFromEnum(font.size_adjust.kind), @intFromEnum(font.size_adjust.metric) });
        hash.update(mem.asBytes(&font.size_adjust.value));
        const look_key = look.key();
        hash.update(mem.asBytes(&look_key));
        const rest_at = @intFromPtr(rest_face);
        hash.update(mem.asBytes(&rest_at));
        for (rules) |rule| {
            const at = @intFromPtr(rule);
            hash.update(mem.asBytes(&at));
        }
        const key = hash.final();
        for (f.made.items) |m| {
            if (m.key == key) return m.face;
        }
        const c = gpa.create(Composite) catch return null;
        c.* = .{
            .fonts = f,
            .rest = rest_face,
            .em = em,
            .weight = std.math.clamp(font.weight, 1, 1000),
            .width = std.math.clamp(font.width, 50, 200),
            .italic = font.style.kind != .normal,
            .name = name,
            .font = font.*,
        };
        for (rules, 0..) |rule, i| c.parts[i] = .{ .rule = rule };
        c.count = rules.len;
        const face = gpa.create(Face) catch return null;
        face.* = rest_face.*;
        face.split = .{ .web = c };
        face.shaping = null;
        face.colour = false;
        face.bolder = 0;
        var first = false;
        for (c.parts[0..c.count]) |*part| {
            if (!holds(part.rule, ' ')) continue;
            const opened = f.openPart(c, part) orelse continue;
            first = true;
            face.file = opened.file;
            face.font = opened.font;
            face.metrics = opened.metrics;
            face.bolder = opened.bolder;
            break;
        }
        // Kerned, as a system face is (`measureFace`).
        face.metrics.kerned = true;
        face.metrics.space = measure(face, " ", .{});
        face.metrics.zero = measure(face, "0", .{});
        face.metrics.ideograph = measure(face, "\u{6C34}", .{});
        if (font.size_adjust.kind != .none) c.aspect = seam.aspect(font.size_adjust.metric, &face.metrics, size);
        // Under `font-size-adjust` the rest of the list at the size that
        // gives its first font the aspect its first available face has
        // here, as html.library 1.76 opens it.
        if (font.size_adjust.kind != .none and first) {
            const want = seam.aspect(font.size_adjust.metric, &face.metrics, size);
            const own = seam.aspect(font.size_adjust.metric, &rest_face.metrics, size);
            if (want > 0 and own > 0 and want != own) {
                if (f.faceAt(&rest_font, html.page_seam.snapped(size * want / own))) |scaled| c.rest = scaled;
            }
        }
        f.made.append(gpa, .{ .key = key, .face = face }) catch {};
        return face;
    }

    /// A part opened the first time it is wanted: its sources tried in
    /// their order, the first that gives a font taken; null (and the
    /// part passed over from then on) where none does.
    fn openPart(f: *Fonts, c: *Composite, part: *Part) ?*Face {
        switch (part.state) {
            .open => return part.face,
            .failed => return null,
            .waiting => {},
        }
        part.state = .failed;
        const rule = part.rule;
        const weight = if (rule.auto.weight) c.weight else std.math.clamp(c.weight, rule.weight[0], rule.weight[1]);
        const width_ = if (rule.auto.width) c.width else std.math.clamp(c.width, rule.width[0], rule.width[1]);
        const own: []const css.FeatureSetting = if (rule.features) |list| list[0..rule.feature_count] else &.{};
        const own_axes: []const css.AxisSetting = if (rule.variations) |list| list[0..rule.variation_count] else &.{};
        var styled = c.font;
        if (!rule.auto.style) switch (rule.style) {
            .normal => styled.style = .{},
            // Held to the rule's angles whatever slant is asked, as
            // html.library 1.78 holds it.
            .oblique => {
                const wanted: f32 = switch (styled.style.kind) {
                    .oblique => styled.style.angle,
                    .italic => 14,
                    .normal => 0,
                };
                const angle = std.math.clamp(wanted, rule.angle[0], rule.angle[1]);
                styled.style = if (angle == 0) .{} else .{ .kind = .oblique, .angle = angle };
            },
            .italic => {},
        };
        const look = look_mod.of(&styled, c.name, own, own_axes, styled.script);
        for (rule.sources[0..rule.source_count]) |source| {
            const file: *const FontFile = switch (source.kind) {
                .url => made: {
                    const bytes = f.loadedOf(rule.base, source.text) orelse continue;
                    const file = gpa.create(FontFile) catch continue;
                    // Where it varies, at its weight and width held to
                    // the rule's ranges, then where its look puts it, as
                    // diskfont.library moves a face.
                    var axes: [2 + look_mod.most_axes]truetype.AxisValue = undefined;
                    axes[0] = .{ .tag = truetype.tableTag("wght"), .value = weight };
                    axes[1] = .{ .tag = truetype.tableTag("wdth"), .value = width_ };
                    var axis_count: u32 = 2;
                    for (look.axes[0..look.axis_count]) |value| {
                        for (axes[0..axis_count]) |*a| {
                            if (a.tag == value.tag) {
                                a.value = value.value;
                                break;
                            }
                        } else {
                            axes[axis_count] = value;
                            axis_count += 1;
                        }
                    }
                    if (!tt.outline.open(&file.font, bytes.ptr, @intCast(bytes.len), 0, &axes, axis_count)) continue;
                    file.family = c.name;
                    file.weight = @intFromFloat(weight);
                    file.stretch = @intFromFloat(width_ * 10);
                    file.italic = c.italic;
                    f.roomFor(&file.font);
                    f.hintInit(&file.font);
                    break :made file;
                },
                .local => f.localFile(mem.span(source.text)) orelse continue,
            };
            const face = gpa.create(Face) catch return null;
            var em: i32 = @intFromFloat(std.math.clamp(@as(f32, @floatFromInt(c.em)) * @max(rule.size_adjust, 0), @as(f32, unit), @as(f32, 1 << 24)));
            face.* = .{ .file = file, .font = file.font, .em = em, .metrics = .{ .ascent = 0, .descent = 0 }, .fractional = f.fractional, .snapped = f.snapped, .key = look.key(), .shaping = shapingOf(&look, false) };
            // In the palette asked for, its colours replaced.
            face.font.palette = tt.colour.paletteOf(&face.font, look.palette);
            if (look.colour_count > 0) face.font.overrides = gpa.dupe(truetype.PaletteColour, look.colours[0..look.colour_count]) catch &.{};
            face.colour = tt.outline.findTableByTag(&face.font, truetype.tableTag("COLR")) != null and
                tt.outline.findTableByTag(&face.font, truetype.tableTag("CPAL")) != null;
            f.measureFace(face);
            // Each part at the size its own aspect asks under
            // `font-size-adjust`, its `size-adjust` overridden.
            if (c.aspect > 0 and (c.font.size_adjust.metric == .ex_height or c.font.size_adjust.metric == .cap_height)) {
                const own_aspect = seam.aspect(c.font.size_adjust.metric, &face.metrics, @as(f32, @floatFromInt(em)) / unit);
                if (own_aspect > 0) {
                    const at: i32 = @intFromFloat(std.math.clamp(@round(@as(f32, @floatFromInt(c.em)) * c.aspect / own_aspect), @as(f32, unit), @as(f32, 1 << 24)));
                    if (at != em) {
                        em = at;
                        face.em = em;
                        face.metrics = .{ .ascent = 0, .descent = 0 };
                        f.measureFace(face);
                    }
                }
            }
            // Made bold as Blink makes one of a page's font, as
            // html.library 1.63 does (`page/_webfont.zig`'s `softOf`): 600
            // or more asked of a rule lighter than that - `auto` is 400 -
            // whose face is lighter too; for an `auto` rule not of a
            // variable font that goes heavier than 400.
            const most: f32 = if (rule.auto.weight) 400 else rule.weight[1];
            const bold_axis = rule.auto.weight and boldAxis(&file.font);
            if (c.font.synthesis_weight == .auto and c.weight >= 600 and most < 600 and file.font.weight < 600 and !bold_axis) face.bolder = bolderOf(em);
            const px = @as(f32, @floatFromInt(em)) / unit;
            if (rule.ascent_override >= 0) face.metrics.ascent = wholePixelsOf(rule.ascent_override * px);
            if (rule.descent_override >= 0) face.metrics.descent = wholePixelsOf(rule.descent_override * px);
            if (rule.line_gap_override >= 0) face.metrics.line_gap = seam.fromPx(rule.line_gap_override * px);
            part.face = face;
            part.state = .open;
            return face;
        }
        return null;
    }

    fn wholePixelsOf(px: f32) i32 {
        return @as(i32, @intFromFloat(@round(@max(px, 0)))) * unit;
    }

    /// The system's font file `local()` names: by its full name or its
    /// PostScript name.
    fn localFile(f: *const Fonts, name: []const u8) ?*const FontFile {
        for (f.files.items) |file| {
            if (ascii.eqlIgnoreCase(file.full, name) or ascii.eqlIgnoreCase(file.postscript, name)) return file;
        }
        return null;
    }

    /// The font file at `address`, read against `base` (its sheet's, or
    /// the page's): fetched from the checkout once for the run, WOFF and
    /// WOFF2 unpacked by diskfont.library's code; null where it cannot be
    /// had or is no font.
    fn loadedOf(f: *Fonts, base: ?[*:0]const u8, address: [*:0]const u8) ?[]const u8 {
        const ctx: *Context = @fieldParentPtr("fonts", f);
        const written = mem.span(address);
        const from: ?[]const u8 = if (base) |b| mem.span(b) else null;
        var room: [most_path]u8 = undefined;
        const data = ascii.startsWithIgnoreCase(written, "data:");
        // A picture's page reads only `data:` addresses, a file another
        // page read before too.
        if (!data and ctx.data_only) return null;
        const resolved: []const u8 = if (data) written else ctx.locate(written, from, &room) orelse return null;
        const key = std.hash.Wyhash.hash(0, resolved);
        for (f.loaded.items) |l| {
            if (l.key == key) return l.bytes;
        }
        const bytes = unpackedOf(Context.fetch(ctx, written, from));
        f.loaded.append(gpa, .{ .key = key, .bytes = bytes }) catch {};
        return bytes;
    }

    /// A font file's bytes as TrueType or OpenType: WOFF and WOFF2
    /// unpacked; null for none of these.
    fn unpackedOf(fetched: ?[]const u8) ?[]const u8 {
        const data = fetched orelse return null;
        if (data.len < 12) return null;
        var exec_: HostExec = .{};
        var unpacker: HostCompression = .{};
        const most: u32 = 64 << 20;
        return switch (mem.readInt(u32, data[0..4], .big)) {
            fontfiles.woff.signature => fontfiles.woff.unpack(&exec_, &unpacker, data, 0, most),
            fontfiles.woff2.signature => fontfiles.woff2.unpack(&exec_, &unpacker, data, 0, most),
            0x0001_0000, 0x7472_7565, 0x4F54_544F, 0x7474_6366 => data,
            else => null,
        };
    }

    fn fontHook(hook: *const css.FontHook, font: *const css.Font, size: f32, out: *css.FontMetrics) callconv(.c) bool {
        const f: *Fonts = @constCast(@fieldParentPtr("hook", hook));
        var sized = font.*;
        sized.size = size;
        // Measured in the families of the language's script it is asked
        // in, as html.library 1.66 measures them (css.library 1.37's
        // `css.FontMetrics.script`).
        const langfont = html.page_langfont;
        var families: [33]css.Family = undefined;
        const which: ?langfont.Script = switch (out.script) {
            .ja => .japanese,
            .ko => .korean,
            .zh_hans => .simplified,
            .zh_hant => .traditional,
            else => null,
        };
        if (which) |script| if (font.family_count * 2 + 1 <= families.len) {
            const n = langfont.familiesFor(font.families[0..font.family_count], script, &families);
            sized.families = &families;
            sized.family_count = @intCast(n);
        };
        const face = f.faceOf(&sized) orelse return false;
        const px = struct {
            fn of(v: i32) f32 {
                return @as(f32, @floatFromInt(v)) / unit;
            }
        }.of;
        out.* = .{
            .x_height = px(face.metrics.x_height),
            .cap_height = px(face.metrics.cap_height),
            .zero_advance = px(face.metrics.zero),
            .ideograph_advance = px(face.metrics.ideograph),
            .zero_upright = px(measureColumn(face, "0", .{}, orientationOf(.upright), false)),
            // The face's normal line, for `lh` and `rlh` where
            // `line-height` is `normal`, as html.library 1.65 gives it.
            .line_spacing = px(face.metrics.normalLineHeight()),
        };
        // What `font-size: math` scales by: the MATH table's
        // `scriptPercentScaleDown` and `scriptScriptPercentScaleDown`,
        // as html.library 1.53 reads them (`page/_page.zig`'s
        // `scaleDowns`).
        const math = tableOf(&face.font, "MATH");
        if (math.len >= 6 and mem.readInt(u16, math[0..2], .big) == 1) {
            const at = mem.readInt(u16, math[4..6], .big);
            if (at != 0 and math.len >= @as(usize, at) + 4) {
                out.script_scale_down = @as(f32, @floatFromInt(mem.readInt(i16, math[at..][0..2], .big))) / 100;
                out.script_script_scale_down = @as(f32, @floatFromInt(mem.readInt(i16, math[at + 2 ..][0..2], .big))) / 100;
            }
        }
        // Of the font at the size its `font-size-adjust` draws it at, as
        // html.library 1.76 scales them.
        if (font.size_adjust.kind == .number and size > 0) {
            const scale = html.page_seam.adjustedSize(&sized, &face.metrics) / size;
            out.x_height *= scale;
            out.cap_height *= scale;
            out.zero_advance *= scale;
            out.ideograph_advance *= scale;
            out.zero_upright *= scale;
            out.line_spacing *= scale;
        }
        return true;
    }

    /// `text` in `face` drawn from `x` - in 64ths - on `baseline` - or,
    /// read from right to left (`rtl`), with its right end at `x`: each
    /// of its runs in its face, as DrawPage draws them.
    fn draw(f: *Fonts, r: *Raster, face: *const Face, text: []const u8, x: i32, baseline: i32, colour: u32, spacing: seam.Spacing, rtl: bool, stroke: ?i32) void {
        if (face.em <= 0 or text.len == 0 or colour >> 24 == 0) return;
        const was = spacingText(text);
        defer spacing_text = was;
        var drawing = Drawing{ .fonts = f, .r = r, .pen = x, .baseline = baseline, .colour = colour, .spacing = spacing, .rtl = rtl, .stroke = stroke };
        eachRun(face, text, &drawing);
    }

    /// `text` in `face` drawn in a column of vertical text set as
    /// `orientation` says, as graphics.library 0.65 draws one
    /// (`RPTAG_TextOrientation`): from the point `x`, `y` - on the
    /// column's middle line, or for a sideways column on the turned
    /// baseline - down the column, or up it for `.sideways_left`; read
    /// from right to left (`rtl`), the text lies behind the point and
    /// is read toward it. Each part in its face, as `draw` draws a
    /// line's; glyphs filled, or with `stroke` stroked, colour glyphs
    /// painted - turned with the line or standing upright, as
    /// `measureColumn` sets them. `y` is in 64ths: where text is set
    /// from advances in them the column's point is the whole pixel at or
    /// above it and the rest lies past it along the line, as html.library
    /// 1.50 hands graphics.library 0.67 a point's fraction
    /// (`RPTAG_TextFraction`); else the pixel `y` rounds to.
    fn drawColumn(f: *Fonts, r: *Raster, face: *const Face, text: []const u8, x: i32, y: i32, colour: u32, spacing: seam.Spacing, orientation: seam.Orientation, rtl: bool, stroke: ?i32) void {
        if (face.em <= 0 or text.len == 0 or colour >> 24 == 0) return;
        const was = spacingText(text);
        defer spacing_text = was;
        const set = orientationOf(orientation);
        const cursor = if (f.fractional) @divFloor(y, unit) else pixels(y);
        const fraction = if (f.fractional) @mod(y, unit) else 0;
        var setting = Setting{ .orientation = set, .spacing = spacing, .rtl = rtl, .start = if (set.upward()) -fraction else fraction, .canvas = .{
            .fonts = f,
            .r = r,
            .x = @floatFromInt(x),
            .y = @floatFromInt(cursor),
            .colour = colour,
            .stroke = stroke,
        } };
        eachRun(face, text, &setting);
    }

    /// `text` in the face of one font `face`, from `x` - in 64ths - on
    /// `baseline`: its glyphs filled - or with `stroke`, their outlines
    /// stroked that many 64ths wide, mitred, as Blink strokes
    /// `-webkit-text-stroke`; glyphs in colour painted. Read from right
    /// to left (`rtl`), `x` is its right end: its clusters in the other
    /// order, the glyphs of each in theirs, a character Unicode mirrors
    /// as its mirror image where the font has it, as graphics.library
    /// 0.61 draws it.
    ///
    /// With a `turn`, the line is turned onto a column: `x` is along
    /// it from the column's point, and `baseline` 0 is the turned
    /// baseline.
    fn drawOne(f: *Fonts, r: *Raster, face: *const Face, whole: []const u8, x: i32, baseline: i32, colour: u32, spacing: seam.Spacing, rtl: bool, stroke: ?i32, turn: ?*const column.Turn) void {
        if (face.em <= 0 or whole.len == 0) return;
        // Of a run of a text shaped with the text around it (`around`),
        // its own part.
        const own = ownOf(whole);
        const text = whole[own[0]..own[1]];
        const paint_ = solidOf(colour);
        const s = face.scale();
        const glyph_paint = GlyphPaint{ .face = face, .paint = &paint_, .stroke = strokeIn(face, stroke), .s = s, .baseline = @floatFromInt(baseline), .turn = turn };
        var pen = x;
        if (face.shaping) |how_shaped| {
            const all = shape(face, how_shaped, whole, spacing, rtl) orelse return;
            defer gpa.free(all);
            const glyphs = ownGlyphs(all, own);
            if (rtl) pen -|= shapedWidth(face, glyphs, text, spacing);
            var total: i64 = 0;
            for (glyphs, 0..) |g, i| {
                // Set from advances in 64ths, each glyph on the whole
                // pixel its place rounds to, as graphics.library 0.67
                // draws it (`RPTAG_FractionalText`).
                if (face.fractional) {
                    f.paintGlyph(r, &glyph_paint, g.glyph, @floatFromInt(wholePixels(@as(i64, pen) + face.advanceOf(g.x_offset))), @floatFromInt(wholePixels(face.advanceOf(g.y_offset))));
                } else {
                    f.paintGlyph(r, &glyph_paint, g.glyph, @as(f32, @floatFromInt(pen)) / unit + @as(f32, @floatFromInt(g.x_offset)) * s, @as(f32, @floatFromInt(g.y_offset)) * s);
                }
                pen +|= face.advanceOf(g.advance) + spaced(face, glyphs, i, text, spacing, &total);
            }
            return;
        }
        if (rtl) {
            // Its clusters from the last to the first, from its left end
            // rightwards, the spacing added up from the left: as
            // graphics.library 0.61 draws the glyphs it laid out in the
            // order they are drawn in, from `point` less how wide they are.
            var starts: std.ArrayList(usize) = .empty;
            defer starts.deinit(gpa);
            var at: usize = 0;
            while (at < text.len) {
                starts.append(gpa, at) catch return;
                at = @max(unicode.clusterEnd(text, at), at + 1);
            }
            // Saturating, as the page's places are.
            pen -|= measureRead(face, text, spacing, true);
            var total: i64 = 0;
            var k = starts.items.len;
            while (k > 0) {
                k -= 1;
                const end = if (k + 1 < starts.items.len) starts.items[k + 1] else text.len;
                var one = Walk{ .text = text[starts.items[k]..end], .spacing = spacing, .rtl = true, .total = total };
                while (one.next(face)) |step| {
                    if (step.glyph) |index| f.paintGlyph(r, &glyph_paint, index, placeOf(face, pen), 0);
                    pen +|= step.advance;
                }
                total = one.total;
            }
            return;
        }
        var walk = Walk{ .text = text, .spacing = spacing };
        while (walk.next(face)) |step| {
            if (step.glyph) |index| f.paintGlyph(r, &glyph_paint, index, placeOf(face, pen), 0);
            pen +|= step.advance;
        }
    }

    /// Where a glyph whose place is `pen` 64ths is drawn, in pixels: on
    /// the whole pixel it rounds to where the face is set from advances
    /// in 64ths, as graphics.library 0.67 draws it.
    fn placeOf(face: *const Face, pen: i32) f32 {
        if (face.fractional) return @floatFromInt(wholePixels(pen));
        return @as(f32, @floatFromInt(pen)) / unit;
    }

    /// A `text` item's glyphs by their numbers (`paint.Item.glyphs`),
    /// as DrawPage draws them: their outlines filled in the item's
    /// colour, each glyph's origin on the whole pixel its place rounds
    /// to.
    fn drawGlyphs(f: *Fonts, r: *Raster, face: *const Face, item: *const paint.Item, zoom: f32) void {
        if (face.em <= 0 or item.colour >> 24 == 0) return;
        const ink = solidOf(item.colour);
        const how = GlyphPaint{ .face = face, .paint = &ink, .stroke = null, .s = face.scale(), .baseline = 0 };
        for (item.glyphs) |g| {
            // On a layer drawn at a scale, its place as far there (1.62).
            const gx: i32 = if (zoom == 1) g.x else @intFromFloat(@round(@as(f64, @floatFromInt(g.x)) * zoom));
            const gy: i32 = if (zoom == 1) g.y else @intFromFloat(@round(@as(f64, @floatFromInt(g.y)) * zoom));
            const x: f32 = @floatFromInt(wholePixels(item.x + item.glyph_origin[0] + gx));
            const y: f32 = @floatFromInt(wholePixels(item.y + item.glyph_origin[1] + gy));
            f.paintGlyph(r, &how, g.id, x, -y);
        }
    }

    /// The paint text of `colour`, 0xAARRGGBB, is filled with.
    fn solidOf(colour: u32) vector.Paint {
        return .{ .kind = vector.PAINT_SOLID, .colour = .{
            .r = @as(f32, @floatFromInt((colour >> 16) & 0xFF)) / 255,
            .g = @as(f32, @floatFromInt((colour >> 8) & 0xFF)) / 255,
            .b = @as(f32, @floatFromInt(colour & 0xFF)) / 255,
            .a = @as(f32, @floatFromInt(colour >> 24)) / 255,
        } };
    }

    /// A stroke `stroke` 64ths wide, mitred, in `face`'s glyphs' own
    /// units, which it is drawn in; null for none.
    fn strokeIn(face: *const Face, stroke: ?i32) ?vector.Stroke {
        const w = stroke orelse return null;
        return .{ .width = @as(f32, @floatFromInt(w)) / unit / face.scale(), .join = vector.JOIN_MITER, .miter_limit = 4 };
    }

    /// How a face's glyphs are put down: its outline, the text's paint or
    /// the stroke, the scale, the baseline - and, for a line turned onto
    /// a column, how it is turned.
    const GlyphPaint = struct {
        face: *const Face,
        paint: *const vector.Paint,
        stroke: ?vector.Stroke,
        s: f32,
        baseline: f32,
        turn: ?*const column.Turn = null,
    };

    /// The glyph `index` at `x`, `up` pixels above the baseline: painted
    /// in its layers where the face has colour and it has them, else its
    /// outline filled or stroked. On a line turned onto a column, turned
    /// with it.
    fn paintGlyph(f: *Fonts, r: *Raster, how: *const GlyphPaint, index: u32, x: f32, up: f32) void {
        if (f.catching) |c| {
            if (how.turn != null or c.n == c.out.len) return;
            // Where this glyph crossed this band before, as html.library
            // keeps it (`Outlines.crossings`): from its origin.
            const slot = crossingSlot(&how.face.font, index, how.s, up, c.top, c.bottom);
            const local = if (slot.font == @as(*const anyopaque, &how.face.font) and slot.index == index and slot.s == how.s and slot.up == up and slot.top == c.top and slot.bottom == c.bottom)
                (if (slot.crosses) slot.span else return)
            else found: {
                const segments = f.segmentsOf(&how.face.font, index) orelse return;
                const got = seam.Fonts.interceptOf(f.verbs[0..segments.verb_count], f.segment_points[0..segments.point_count], how.s, 0, up, c.top, c.bottom);
                slot.* = .{ .font = &how.face.font, .index = index, .s = how.s, .up = up, .top = c.top, .bottom = c.bottom, .crosses = got != null, .span = got orelse .{ 0, 0 } };
                break :found got orelse return;
            };
            const span = [2]f32{ x + local[0], x + local[1] };
            c.out[c.n] = .{ .from = @intFromFloat(@floor(span[0] * unit)), .to = @intFromFloat(@ceil(span[1] * unit)) };
            c.n += 1;
            return;
        }
        const y = how.baseline - up;
        const m = vector.Matrix{ .a = how.s, .d = -how.s, .e = x, .f = y };
        if (how.turn) |turn| return f.paintIn(r, how, index, turn.turned(m));
        if (x > @as(f32, @floatFromInt(r.width)) + 64 or y < -64 or y > @as(f32, @floatFromInt(r.height)) + 4096) return;
        f.paintIn(r, how, index, m);
    }

    /// The glyph `index` drawn through `m`, which takes the font's units
    /// to the raster's pixels.
    fn paintIn(f: *Fonts, r: *Raster, how: *const GlyphPaint, index: u32, m: vector.Matrix) void {
        const font = &how.face.font;
        // A colour picture (Noto Color Emoji's), scaled from its strike
        // to the em as truetype.library renders one: the strike's pixels
        // times the em over the strike's, its top from the baseline. On
        // a line that is not turned.
        if (font.strikes.colour and how.stroke == null) {
            if (m.b != 0 or m.c != 0) return;
            const held = f.pictureOf(font, index, how.face.em) orelse return;
            const em: f32 = @as(f32, @floatFromInt(how.face.em)) / unit;
            const across = em / @as(f32, @floatFromInt(held.found.strike.ppem_x));
            const down = em / @as(f32, @floatFromInt(held.found.strike.ppem_y));
            const metrics = held.found.metrics;
            const x0 = m.e + @as(f32, @floatFromInt(metrics.left)) * across;
            const y0 = m.f - @as(f32, @floatFromInt(metrics.top)) * down;
            const x1 = x0 + @as(f32, @floatFromInt(metrics.width)) * across;
            const y1 = y0 + @as(f32, @floatFromInt(metrics.rows)) * down;
            const whole = struct {
                fn of(v: f32) i32 {
                    return @intFromFloat(std.math.clamp(@round(v), -1e9, 1e9));
                }
            }.of;
            r.scaled(held.picture, whole(x0), whole(y0), whole(x1), whole(y1), true);
            return;
        }
        if (how.face.colour and how.stroke == null) {
            var direct: Direct = .{};
            var steps: ColourSteps = .{};
            var painter = colourglyph.Painter(Direct, ColourSteps, GlyphAdder){
                .vb = &direct,
                .tb = &steps,
                .canvas = @ptrCast(r.canvas),
                .path = @ptrCast(r.path),
                .memory = page_memory,
                .adder = .{ .fonts = f },
                .width = @floatFromInt(r.width),
                .height = @floatFromInt(r.height),
            };
            if (painter.paint(@ptrCast(@constCast(font)), index, m, how.paint.colour)) return;
        }
        r.path.clear();
        // A glyph filled on a line - or standing upright, in a column
        // or on a line turned with its frame - is a font image's on the
        // machine, rendered by truetype.library with its heights on
        // rows' edges (`render.Scale`): its points put there. So is one
        // turned a quarter with its line down a column, graphics
        // turning the image's rows (`drawColumn`; Chrome 159 sets a
        // sideways Ahem glyph's edges on whole pixels too). One stroked,
        // or turned otherwise, is the outline as it is.
        const upright = m.b == 0 and m.c == 0;
        const quarter = m.a == 0 and m.d == 0;
        const fit = if (how.stroke == null and (upright or quarter))
            tt.render.scaleOf(font, truetype.TTSIZE_EM | @as(u32, @intCast(@max(how.face.em, 0))))
        else
            null;
        // Drawn bolder: the outline grown at the em's pixels, filled
        // through `m` over the em's scale.
        if (how.face.bolder > 0 and how.stroke == null) {
            const s = how.face.scale();
            if (!(s > 0) or !f.addBolder(how.face, index, r.path, fit)) return;
            const at = vector.Matrix{ .a = m.a / s, .b = m.b / s, .c = m.c / s, .d = m.d / s, .e = m.e, .f = m.f };
            _ = r.canvas.fill(r.path, at, how.paint, vector.RULE_NONZERO);
            return;
        }
        if (fit) |scale| {
            if (!f.addFitted(font, index, r.path, scale)) return;
        } else if (!f.addGlyph(font, index, r.path)) return;
        if (how.stroke) |stroke| {
            _ = r.canvas.stroke(r.path, m, how.paint, &stroke);
        } else _ = r.canvas.fill(r.path, m, how.paint, vector.RULE_NONZERO);
    }

    /// The outline of `index` added to `path`, in the font's units, y up.
    fn addGlyph(f: *Fonts, font: *const tt.outline.Font, index: u32, path: *module.Path) bool {
        const segments = f.segmentsOf(font, index) orelse return false;
        _ = path.addSegments(f.verbs[0..segments.verb_count], f.segment_points[0..segments.point_count]);
        return true;
    }

    /// The outline of `index` added to `path` as truetype.library renders
    /// it at `scale`: in the font's units, y up, each point's height
    /// moved to where the scale's fitted heights put it (`Scale.above`).
    fn addFitted(f: *Fonts, font: *const tt.outline.Font, index: u32, path: *module.Path, scale: tt.render.Scale) bool {
        var hinted = false;
        const segments = f.segmentsHinted(font, index, &scale, &hinted) orelse return false;
        if (!hinted and scale.factor > 0) {
            for (f.segment_points[0..segments.point_count]) |*p| p.y = scale.above(p.y) / scale.factor;
        }
        _ = path.addSegments(f.verbs[0..segments.verb_count], f.segment_points[0..segments.point_count]);
        return true;
    }

    /// The segments of `index` in `f.verbs` and `f.segment_points`, in
    /// the font's units, y up; null for none.
    fn segmentsOf(f: *Fonts, font: *const tt.outline.Font, index: u32) ?truetype.Segments {
        var hinted = false;
        return f.segmentsHinted(font, index, null, &hinted);
    }

    /// The segments of `index` as `segmentsOf` has them, its points'
    /// heights hinted at `scale` where truetype.library hints them
    /// (`hinted` then set): in units of the scale's factor.
    fn segmentsHinted(f: *Fonts, font: *const tt.outline.Font, index: u32, scale: ?*const tt.render.Scale, hinted: *bool) ?truetype.Segments {
        var c = tt.outline.Contours{ .points = f.points, .ends = f.ends, .flags = f.flags };
        if (tt.outline.isVaried(font) and f.deltas.len != 0) c.vary = tt.variation.Scratch.within(f.deltas.ptr, font.max_points + 1);
        if (!tt.outline.contours(font, index, &c, .{ 1, 0, 0, 1, 0, 0 }, 0)) return null;
        if (scale) |s| {
            if (tt.autohint.hints(&font.hint, &s.hint, index)) {
                grow(u8, &f.hint_room, tt.autohint.roomOf(c.point_count, c.end_count));
                hinted.* = tt.autohint.hint(&font.hint, &s.hint, index, &c, s.factor, f.hint_room);
            }
        }
        var segments = truetype.Segments{
            .verbs = f.verbs.ptr,
            .points = f.segment_points.ptr,
            .verb_room = @intCast(f.verbs.len),
            .point_room = @intCast(f.segment_points.len),
        };
        if (tt.segments.write(&c, &segments) != truetype.TRUETYPE_OK or segments.verb_count == 0) return null;
        return segments;
    }

    /// The outline of `index` in `face` grown outward by `face.bolder`
    /// pixels as diskfont.library 1.25 grows it (`font/_embolden.zig`),
    /// added to `path` as lines, in pixels at the face's em, y up.
    fn addBolder(f: *Fonts, face: *const Face, index: u32, path: *module.Path, fit: ?tt.render.Scale) bool {
        const segments = f.segmentsOf(&face.font, index) orelse return false;
        const verbs = f.verbs[0..segments.verb_count];
        const room = embolden.roomOf(verbs);
        grow(embolden.P, &f.bold.points, segments.point_count + 2 * @as(usize, room.points));
        grow(u32, &f.bold.ends, 2 * @as(usize, room.ends));
        grow(u8, &f.bold.verbs, @as(usize, room.points) + 2 * @as(usize, room.ends));
        grow(vector.Point, &f.bold.path, room.points);
        if (f.bold.points.len < segments.point_count + 2 * @as(usize, room.points) or f.bold.ends.len < 2 * @as(usize, room.ends) or
            f.bold.verbs.len < @as(usize, room.points) + 2 * @as(usize, room.ends) or f.bold.path.len < room.points) return false;
        const s = face.scale();
        const at = f.bold.points[0..segments.point_count];
        // Its heights on rows' edges, as diskfont.library puts them
        // (`_embolden.Fit`, truetype.library's `Scale`).
        for (at, f.segment_points[0..segments.point_count]) |*p, q| p.* = .{ .x = q.x * s, .y = if (fit) |scale| scale.above(q.y) else q.y * s };
        const rest = f.bold.points[segments.point_count..];
        var flat = embolden.Polygons{ .points = rest[0..room.points], .ends = f.bold.ends[0..room.ends] };
        embolden.flatten(verbs, at, &flat);
        var grown = embolden.Polygons{ .points = rest[room.points..][0..room.points], .ends = f.bold.ends[room.ends..][0..room.ends] };
        embolden.embolden(&flat, face.bolder, &grown);
        if (grown.end_count == 0) return false;
        var verb_count: usize = 0;
        for (0..grown.end_count) |i| {
            const contour = grown.contour(@intCast(i));
            const first: usize = if (i == 0) 0 else grown.ends[i - 1];
            for (contour, 0..) |p, j| {
                f.bold.path[first + j] = .{ .x = p.x, .y = p.y };
                f.bold.verbs[verb_count] = if (j == 0) vector.SEG_MOVE else vector.SEG_LINE;
                verb_count += 1;
            }
            f.bold.verbs[verb_count] = vector.SEG_CLOSE;
            verb_count += 1;
        }
        _ = path.addSegments(f.bold.verbs[0..verb_count], f.bold.path[0..grown.point_count]);
        return true;
    }
};

/// Where a text's glyphs cross a band (`Fonts.interceptsOf`): the band
/// in pixels below the baseline, the spans found so far.
const Catching = struct {
    top: f32,
    bottom: f32,
    out: []seam.Fonts.Span,
    n: usize = 0,
};

/// A glyph's crossing of a band (`Fonts.paintGlyph` catching), from its
/// origin, kept: one in each slot, the last that came there.
const Crossing = struct {
    font: ?*const anyopaque = null,
    index: u32 = 0,
    s: f32 = 0,
    up: f32 = 0,
    top: f32 = 0,
    bottom: f32 = 0,
    crosses: bool = false,
    span: [2]f32 = .{ 0, 0 },
};

var crossings: [2048]Crossing = @splat(.{});

fn crossingSlot(font: *const anyopaque, index: u32, s: f32, up: f32, top: f32, bottom: f32) *Crossing {
    var key: u64 = @intFromPtr(font);
    for ([_]u32{ index, @bitCast(s), @bitCast(up), @bitCast(top), @bitCast(bottom) }) |v| key = (key ^ v) *% 0x9E3779B97F4A7C15;
    key ^= key >> 29;
    return &crossings[@intCast(key % crossings.len)];
}

/// How a text is drawn, run by run (`eachRun`): from the left on, or
/// read from right to left from its right end leftwards.
const Drawing = struct {
    fonts: *Fonts,
    r: *Raster,
    /// Where the next run starts - or, `rtl`, ends -, in 64ths.
    pen: i32,
    baseline: i32,
    colour: u32,
    spacing: seam.Spacing,
    rtl: bool,
    stroke: ?i32,

    fn run(d: *Drawing, face: *const Face, text: []const u8) void {
        const w = measureOne(face, text, d.spacing, d.rtl);
        d.fonts.drawOne(d.r, face, text, d.pen, d.baseline, d.colour, d.spacing, d.rtl, d.stroke, null);
        d.pen += if (d.rtl) -w else w;
    }
};

/// A text set in a column of vertical text (`measureColumn`,
/// `Fonts.drawColumn`), a part at a time: each part - the text of a
/// face of one font, as html.library hands graphics.library a run -
/// cut into its stretches as graphics cuts it (`column.cut`), each
/// stretch in the part's face and its fallback's, cluster by cluster,
/// as across. Laid along the line the column is turned from, from its
/// point: forwards, or read from right to left backwards from it.
const Setting = struct {
    orientation: column.Orientation,
    spacing: seam.Spacing,
    rtl: bool,
    /// Where it is drawn; null where it is measured.
    canvas: ?Canvas = null,
    /// How far along the column the parts so far reach, in 64ths.
    total: i32 = 0,
    /// Where along the line the point lies from the column's point, in
    /// 64ths: the point's fraction past the cursor.
    start: i32 = 0,

    const Canvas = struct {
        fonts: *Fonts,
        r: *Raster,
        /// The column's point, in pixels.
        x: f32,
        y: f32,
        colour: u32,
        stroke: ?i32,
    };

    fn part(s: *Setting, face: *const Face, text: []const u8) void {
        var stretches = column.cut(host_unicode, text, s.orientation);
        // The part's turned glyphs on its own line: its baseline off the
        // middle line by its face's measures, as graphics sets a run's.
        const turn: ?column.Turn = if (s.canvas) |c| .{
            .x = c.x,
            .y = c.y,
            .up = s.orientation.upward(),
            .shift = @as(f32, @floatFromInt(column.shiftOf(s.orientation, face.metrics.ascent, face.metrics.descent))) / unit,
        } else null;
        while (stretches.next()) |stretch| {
            var piece = Piece{ .setting = s, .upright = stretch.upright, .turn = if (turn) |*t| t else null };
            const bytes = text[stretch.start..stretch.end];
            if (face.fallback != null) eachFallbackRun(face, bytes, &piece) else piece.run(face, bytes);
        }
    }
};

/// A stretch of a column in the face of one font: turned with the line
/// - measured and drawn as across, the line turned -, or upright.
const Piece = struct {
    setting: *Setting,
    upright: bool,
    turn: ?*const column.Turn,

    fn run(p: *Piece, face: *const Face, text: []const u8) void {
        const s = p.setting;
        // Where it starts along the column - or, read from right to
        // left, ends -, from the point.
        const at = s.start + (if (s.rtl) -s.total else s.total);
        if (!p.upright) {
            if (s.canvas) |c| c.fonts.drawOne(c.r, face, text, at, 0, c.colour, s.spacing, s.rtl, c.stroke, p.turn);
            s.total += measureOne(face, text, s.spacing, s.rtl);
            return;
        }
        var glyphs: std.ArrayList(Standing) = .empty;
        defer glyphs.deinit(gpa);
        if (!standUp(face, text, s.spacing, &glyphs)) return;
        var length: i32 = 0;
        for (glyphs.items) |g| length += g.advance;
        if (s.canvas) |c| {
            const paint_ = Fonts.solidOf(c.colour);
            const how = Fonts.GlyphPaint{ .face = face, .paint = &paint_, .stroke = Fonts.strokeIn(face, c.stroke), .s = face.scale(), .baseline = 0 };
            // From the top of the stretch down: all its glyphs in their
            // order, or read from right to left a cluster at a time from
            // its last, the glyphs of each in their order.
            var pen = if (s.rtl) at - length else at;
            var end = glyphs.items.len;
            while (end > 0) {
                var from: usize = 0;
                if (s.rtl) {
                    from = end - 1;
                    while (from > 0 and glyphs.items[from - 1].cluster == glyphs.items[end - 1].cluster) from -= 1;
                }
                for (glyphs.items[from..end]) |g| {
                    if (g.glyph) |index| {
                        // Set from advances in 64ths, on the whole pixel
                        // its place down the column rounds to, as
                        // graphics.library 0.67 sets it.
                        const down: f32 = if (face.fractional)
                            @floatFromInt(wholePixels(@as(i64, pen) + @as(i64, @intFromFloat(@round(g.down * unit)))))
                        else
                            @as(f32, @floatFromInt(pen)) / unit + g.down;
                        const o = p.turn.?.upright(down, g.right);
                        c.fonts.paintIn(c.r, &how, index, .{ .a = how.s, .d = -how.s, .e = o.x, .f = o.y });
                    }
                    pen += g.advance;
                }
                end = from;
            }
        }
        s.total += length;
    }
};

/// A glyph standing upright in a column: the glyph - null for a cluster
/// with none -, the place of its cluster in the stretch, how far it
/// moves the point down the column in 64ths - with what the spacing
/// adds after its cluster -, and its origin from the point at the top
/// of its place, in pixels: down, and right of the middle line.
const Standing = struct { glyph: ?u32, cluster: u32, advance: i32, down: f32, right: f32 };

/// The glyphs of `text`, a stretch standing upright in a column, in the
/// face of one font `face`, into `out` - as graphics.library 0.65 sets
/// one in diskfont 1.20's size of the font: shaped down the column by
/// truetypeshaping's code where a size of the font shapes its text
/// (`column.shapes`), else each cluster in a cell as tall as the face's
/// line with the middle of its advance across on the middle line
/// (`column.cell`); each advance in whole pixels as across, and the
/// spacing added up as `Walk` adds it. Of a stretch of a text shaped
/// with the text around it (`around`), the glyphs of its own clusters,
/// the whole shaped down the column, as graphics.library 0.68 keeps them
/// (`_shaped.zig`'s `layOutAround`; html.library 1.69). False without
/// the memory.
fn standUp(face: *const Face, whole: []const u8, spacing: seam.Spacing, out: *std.ArrayList(Standing)) bool {
    const own = ownOf(whole);
    const text = whole[own[0]..own[1]];
    if (column.shapes(&face.font)) {
        var room: [look_mod.most_features + 6]tts.Feature = undefined;
        const all = column.shapeDown(&face.font, downOf(face, spacing, &room), whole, gpa) orelse return false;
        defer gpa.free(all);
        const glyphs = ownGlyphs(all, own);
        const s = face.scale();
        var total: i64 = 0;
        for (glyphs, 0..) |g, i| {
            out.append(gpa, .{
                .glyph = g.glyph,
                .cluster = g.cluster,
                .advance = face.advanceOf(g.advance) + spaced(face, glyphs, i, text, spacing, &total),
                .down = -@as(f32, @floatFromInt(g.y_offset)) * s,
                .right = @as(f32, @floatFromInt(g.x_offset)) * s,
            }) catch return false;
        }
        return true;
    }
    const height = @divFloor(face.metrics.ascent + face.metrics.descent, unit);
    const baseline = @divFloor(face.metrics.ascent, unit);
    var total: i64 = 0;
    var at: usize = 0;
    while (at < text.len) {
        const end = @max(unicode.clusterEnd(text, at), at + 1);
        var one = Walk{ .text = text[at..end], .spacing = spacing, .total = total };
        const first = out.items.len;
        // Across, as the line has them; and with the spacing.
        var wide: i32 = 0;
        var moved: i32 = 0;
        while (one.next(face)) |step| {
            moved += step.advance;
            const index = step.glyph orelse continue;
            out.append(gpa, .{ .glyph = index, .cluster = @intCast(at), .advance = 0, .down = 0, .right = @as(f32, @floatFromInt(wide)) / unit }) catch return false;
            wide += face.advance(index);
        }
        total = one.total;
        if (out.items.len > first) {
            const cell = column.cell(@divFloor(wide, unit), height, baseline);
            for (out.items[first..]) |*g| {
                g.down = @floatFromInt(-cell.y);
                g.right += @floatFromInt(cell.x);
            }
            out.items[out.items.len - 1].advance = cell.advance * unit + moved - wide;
        }
        at = end;
    }
    return true;
}

/// How `face`'s text is shaped down a column: as across, with its
/// features and language - and, letters spaced, without the ligatures
/// that are not needed (`featuresOf`) -, with the tool's memory.
fn downOf(face: *const Face, spacing: seam.Spacing, room: *[look_mod.most_features + 6]tts.Feature) column.Down {
    return .{
        .unicode_base = host_unicode,
        .memory = .{ .context = @ptrCast(&down_context), .allocFn = Fonts.lend, .freeFn = Fonts.giveBack },
        .features = featuresOf(face.shaping, spacing, room),
        .language = if (face.shaping) |how| how.language else tts.TTS_LANGUAGE_DEFAULT,
    };
}
var down_context: u8 = 0;

/// The column's orientation as the cut has it.
fn orientationOf(orientation: seam.Orientation) column.Orientation {
    return @enumFromInt(@intFromEnum(orientation));
}

/// How far `text` in `face` moves the point along a column set as
/// `orientation` says - down it, or up one read up -, in 64ths, read
/// from right to left where `rtl`: as graphics.library 0.65 sets it
/// (`RPTAG_TextOrientation`). Each part of it in its face (`eachRun`),
/// cut into its stretches by graphics' own code; a stretch turned with
/// the line as long as across, an upright one as `standUp` sets it.
fn measureColumn(face: *const Face, text: []const u8, spacing: seam.Spacing, orientation: column.Orientation, rtl: bool) i32 {
    if (face.em <= 0 or text.len == 0) return 0;
    var setting = Setting{ .orientation = orientation, .spacing = spacing, .rtl = rtl };
    eachRun(face, text, &setting);
    return setting.total;
}

/// What texts measured down a column came to (`Fonts.columnLength`),
/// kept for the run: by the face - which lives as long, and always
/// measures a text alike -, the spacing, the orientation, the direction
/// and the text's bytes. A layout measures each character of a line
/// down a column by itself, then the runs it is in, and each layout of
/// the page measures them all again: an upright stretch is shaped down
/// the column each time, with every lookup of the font's (Noto Sans
/// CJK's) tried at each glyph, where a line across in a face that
/// shapes nothing adds up advances. A text longer than `most_bytes` is
/// measured each time; at `most_kept` bytes of keys the kept are let go
/// and the keeping begins again.
const ColumnMeasures = struct {
    lengths: std.StringHashMapUnmanaged(i32) = .empty,
    kept: usize = 0,

    const most_bytes = 256;
    const head = @sizeOf(usize) + 2 * @sizeOf(i32) + 2;
    const most_key = head + most_bytes;
    const most_kept = 16 << 20;

    /// The key `text` is kept under, in `room`; null for a text too long.
    fn keyOf(room: *[most_key]u8, face: *const Face, text: []const u8, spacing: seam.Spacing, orientation: seam.Orientation, rtl: bool) ?[]const u8 {
        if (text.len > most_bytes) return null;
        const at = @intFromPtr(face);
        @memcpy(room[0..@sizeOf(usize)], mem.asBytes(&at));
        @memcpy(room[@sizeOf(usize)..][0..4], mem.asBytes(&spacing.letter));
        @memcpy(room[@sizeOf(usize) + 4 ..][0..4], mem.asBytes(&spacing.word));
        room[head - 2] = @intFromEnum(orientation);
        room[head - 1] = @intFromBool(rtl);
        @memcpy(room[head..][0..text.len], text);
        return room[0 .. head + text.len];
    }

    fn get(m: *const ColumnMeasures, key: []const u8) ?i32 {
        return m.lengths.get(key);
    }

    /// `length` kept under a copy of `key`; nothing without the memory.
    fn put(m: *ColumnMeasures, key: []const u8, length: i32) void {
        if (m.kept + key.len > most_kept) m.clear();
        const copy = gpa.dupe(u8, key) catch return;
        m.lengths.put(gpa, copy, length) catch {
            gpa.free(copy);
            return;
        };
        m.kept += copy.len;
    }

    fn clear(m: *ColumnMeasures) void {
        var keys = m.lengths.keyIterator();
        while (keys.next()) |key| gpa.free(key.*);
        m.lengths.clearRetainingCapacity();
        m.kept = 0;
    }
};

/// A text item's bytes as DrawPage draws them: with a zero width joiner
/// on each side whose letters join the block's text beside it
/// (`Item.join_before`, `join_after`, html.library 1.57); null where it
/// joins nothing - or without the memory -, for its own bytes.
fn joinedOf(item: *const paint.Item, before: bool, after: bool) ?[]const u8 {
    const join_before = item.join_before and before;
    const join_after = item.join_after and after;
    if (!join_before and !join_after) return null;
    var owned = false;
    return html.page_box.joinedText(page_memory, item.text, join_before, join_after, &.{}, &owned);
}

/// The text of a text item's block before it and after it that it is
/// shaped with, as DrawPage hands it graphics.library 0.68
/// (`page/drawpage.zig`'s `aroundOf`): none in a face drawn in several
/// but where one part draws it and them (`aroundShaped`).
fn aroundOf(face: *const Face, item: *const paint.Item) [2][]const u8 {
    if (item.around_before == 0 and item.around_after == 0) return .{ "", "" };
    const ls = item.lines orelse return .{ "", "" };
    const base = @intFromPtr(ls.text.ptr);
    const at = @intFromPtr(item.text.ptr);
    if (at < base or at + item.text.len > base + ls.text.len) return .{ "", "" };
    const start = at - base;
    const end = start + item.text.len;
    const beside: [2][]const u8 = .{
        if (item.around_before <= start) ls.text[start - item.around_before .. start] else "",
        if (end + item.around_after <= ls.text.len) ls.text[end .. end + item.around_after] else "",
    };
    if (!aroundShaped(face, &.{ beside[0], item.text, beside[1] })) return .{ "", "" };
    return beside;
}

/// Whether a text in `face` is shaped with the text around it, as
/// html.library 1.68 has graphics.library shape it (`_runs.aroundRun`):
/// in a face of its one font not painted in colour; in a page's own
/// font where one part draws each of `texts` - the text before it, it,
/// the text after it - whole.
fn aroundShaped(face: *const Face, texts: *const [3][]const u8) bool {
    if (face.colour) return false;
    const split = face.split orelse return true;
    if (split != .web) return false;
    var one: ?*const Face = null;
    for (texts) |text| {
        if (text.len == 0) continue;
        var parts = Parts{};
        eachRun(face, text, &parts);
        const part = parts.face orelse return false;
        if (parts.count != 1 or part.colour or part.split != null) return false;
        if (one) |o| {
            if (o != part) return false;
        } else one = part;
    }
    return one != null;
}

/// The faces of one font a text in a face drawn in several is drawn in
/// (`aroundShaped`): the first, and how many runs.
const Parts = struct {
    face: ?*const Face = null,
    count: u32 = 0,

    pub fn part(p: *Parts, face: *const Face, text: []const u8) void {
        _ = text;
        if (p.face == null) p.face = face;
        p.count += 1;
    }

    pub fn run(p: *Parts, face: *const Face, text: []const u8) void {
        p.part(face, text);
    }
};

/// A text item set down a column (`paint.Item.column`), as DrawPage
/// draws one: from its point (`paint.columnPoint`) down the column -
/// or up it -, its glyphs filled or with `stroke` stroked; the runs of
/// it marked in their marks' ink alone over their ground, the rest in
/// its own colour between them, as far across as its glyphs reach.
/// Shaped with the text of its run beside it, and with the zero width
/// joiners its letters join the text beside it with on another side, as
/// DrawPage draws it (html.library 1.69): the whole handed on, its own
/// part kept (`around`).
fn drawColumnItem(fonts: *Fonts, r: *Raster, item: *const paint.Item, index: usize, marks: [2][]const page_mod.Mark, mark_at: *[2]usize, stroke: ?i32, zoom: f32) void {
    const handle = item.font orelse return;
    const face: *const Face = @ptrCast(@alignCast(handle));
    const o: seam.Orientation = @enumFromInt(item.column);
    const point = paint.columnPoint(item);
    const px = pixels(point[0]);
    // In 64ths down the column, as html.library 1.50 hands it.
    const py = point[1];
    var spans: [16]page_mod.Mark = undefined;
    var count: usize = 0;
    for (marks, mark_at) |list, *at| {
        while (at.* < list.len and list[at.*].index < index) at.* += 1;
        while (at.* < list.len and list[at.*].index == index) : (at.* += 1) {
            if (count == spans.len) continue;
            spans[count] = scaledMark(list[at.*], zoom);
            count += 1;
        }
    }
    const beside = aroundOf(face, item);
    const joined = joinedOf(item, beside[0].len == 0, beside[1].len == 0) orelse item.text;
    defer if (joined.ptr != item.text.ptr) page_memory.free(u8, @constCast(joined));
    var whole_room: ?[]u8 = null;
    defer if (whole_room) |room| gpa.free(room);
    const was_around = around;
    defer around = was_around;
    const shown = if (beside[0].len == 0 and beside[1].len == 0) joined else shown: {
        const room = gpa.alloc(u8, beside[0].len + joined.len + beside[1].len) catch break :shown joined;
        whole_room = room;
        @memcpy(room[0..beside[0].len], beside[0]);
        @memcpy(room[beside[0].len..][0..joined.len], joined);
        @memcpy(room[beside[0].len + joined.len ..], beside[1]);
        around = .{ .whole = room, .from = beside[0].len, .to = beside[0].len + joined.len };
        break :shown room;
    };
    if (count == 0) {
        fonts.drawColumn(r, face, shown, px, py, item.colour, item.spacing, o, item.rtl, stroke);
        return;
    }
    const far = 1 << 28;
    var order: [16]u8 = undefined;
    for (0..count) |i| order[i] = @intCast(i);
    std.mem.sort(u8, order[0..count], spans[0..count], struct {
        fn less(all: []const page_mod.Mark, a: u8, b: u8) bool {
            return all[a].x0 < all[b].x0;
        }
    }.less);
    var from: i32 = -far;
    for (0..count + 1) |k| {
        const y0: i32 = if (k == count) far else pixels(item.y + spans[order[k]].x0);
        if (y0 > from) {
            r.pushClip(-far, from, far, y0);
            fonts.drawColumn(r, face, shown, px, py, item.colour, item.spacing, o, item.rtl, stroke);
            r.popClip();
        }
        if (k < count) from = @max(from, pixels(item.y + spans[order[k]].x1));
    }
    for (spans[0..count]) |m| {
        const y0 = pixels(item.y + m.x0);
        const y1 = pixels(item.y + m.x1);
        if (y1 <= y0) continue;
        r.fillRect(pixels(item.x), y0, pixels(item.x +| item.width), y1, m.ground);
        r.pushClip(-far, y0, far, y1);
        fonts.drawColumn(r, face, shown, px, py, m.ink, item.spacing, o, item.rtl, stroke);
        r.popClip();
    }
}

/// How wide a text is, run by run.
const Measuring = struct {
    spacing: seam.Spacing,
    rtl: bool,
    total: i32 = 0,

    fn run(m: *Measuring, face: *const Face, text: []const u8) void {
        m.total += measureOne(face, text, m.spacing, m.rtl);
    }
};

/// The faces other than its own a text's runs are drawn in, and their
/// lines (`Fonts.fallbacksOf`).
const Using = struct {
    own: *const Face,
    lines: []seam.Fonts.Line,
    seen: [8]*const Face = undefined,
    count: usize = 0,

    fn run(u: *Using, face: *const Face, text: []const u8) void {
        if (face == u.own or text.len == 0 or u.count == u.lines.len or u.count == u.seen.len) return;
        // A run of what is seen in no font - joiners, controls - is in
        // the face it falls back from.
        var at: usize = 0;
        while (at < text.len) {
            const read = utf8.read(text[at..]);
            at += @max(read.length, 1);
            if (!unseen(read.char)) break;
        } else return;
        for (u.seen[0..u.count]) |one| {
            if (one == face) return;
        }
        u.seen[u.count] = face;
        u.lines[u.count] = .{ .ascent = face.metrics.ascent, .descent = face.metrics.descent, .line_gap = face.metrics.line_gap, .em_ascent = face.metrics.em_ascent };
        u.count += 1;
    }
};

/// The reach of the ink of a text's runs (`Fonts.inkOf`).
const Inking = struct {
    rtl: bool,
    found: bool = false,
    ink: seam.Fonts.Ink = .{},

    fn run(i: *Inking, face: *const Face, text: []const u8) void {
        if (face.em <= 0 or face.font.units_per_em == 0) return;
        var at: usize = 0;
        while (at < text.len) {
            const read = utf8.read(text[at..]);
            at += @max(read.length, 1);
            if (unseen(read.char)) continue;
            var index = drawnGlyph(&face.font, read.char);
            if (i.rtl) {
                if (unicode.mirrorOf(read.char)) |mirror| {
                    const other = tt.outline.glyphIndex(&face.font, mirror);
                    if (other != 0) index = other;
                }
            }
            if (index >= face.font.glyph_count) continue;
            const b = tt.outline.boxOf(&face.font, index);
            if (b[2] <= b[0] or b[3] <= b[1]) continue;
            const ascent = scaledUnits(b[3], face.em, face.font.units_per_em, .nearest);
            const descent = -scaledUnits(b[1], face.em, face.font.units_per_em, .nearest);
            if (i.found) {
                i.ink.ascent = @max(i.ink.ascent, ascent);
                i.ink.descent = @max(i.ink.descent, descent);
            } else i.ink = .{ .ascent = ascent, .descent = descent };
            i.found = true;
        }
    }
};

/// A font's line as its `OS/2` table's bytes set it, where it asks to be
/// set so (bit 7 of `fsSelection`, `USE_TYPO_METRICS`): its typographic
/// ascender, descender and line gap, in its units, as Skia reads them
/// for Chrome; null else (`page/_page.zig`'s `typoOf`).
fn typoOf(os2: []const u8) ?[3]i32 {
    if (os2.len < 74) return null;
    if (mem.readInt(u16, os2[62..64], .big) & 0x80 == 0) return null;
    return .{
        mem.readInt(i16, os2[68..70], .big),
        mem.readInt(i16, os2[70..72], .big),
        mem.readInt(i16, os2[72..74], .big),
    };
}

/// A length in a font's units as 64ths at an em of `em` 64ths, its font
/// `upem` units to the em, worked out exactly: truncated (an advance),
/// or on the nearest 64th, the half away from 0 - as FreeType's
/// `FT_MulFix` scales an outline's points, whose box Chrome takes.
fn scaledUnits(v: i64, em: i64, upem: i64, comptime how: enum { trunc, nearest }) i32 {
    if (upem <= 0) return 0;
    const n = v * em;
    const r = switch (how) {
        .trunc => @divTrunc(n, upem),
        .nearest => if (n < 0) -@divTrunc(-n + @divTrunc(upem, 2), upem) else @divTrunc(n + @divTrunc(upem, 2), upem),
    };
    return @intCast(std.math.clamp(r, -1_000_000_000, 1_000_000_000));
}

/// The runs of `text` in `face`, each in the face of one font, handed to
/// `visitor.run` in the order they are read: a page's own font's pieces
/// each in the face that draws it, small capitals made as capitals in
/// their smaller face, and clusters the font has no glyphs for in its
/// fallback.
fn eachRun(face: *const Face, text: []const u8, visitor: anytype) void {
    const split = face.split orelse {
        // A visitor that takes the text of a face of one font whole -
        // with its fallback, as graphics.library is handed a run - is
        // handed it so (`Setting`).
        if (@hasDecl(@typeInfo(@TypeOf(visitor)).pointer.child, "part")) return visitor.part(face, text);
        if (face.fallback == null) return visitor.run(face, text);
        return eachFallbackRun(face, text, visitor);
    };
    switch (split) {
        .web => |c| {
            var at: usize = 0;
            while (at < text.len) {
                const start = at;
                const owner = c.ownerOf(decodeAt(text, &at));
                while (at < text.len) {
                    const before = at;
                    const char = decodeAt(text, &at);
                    if (joins(char)) continue;
                    if (c.ownerOf(char) != owner) {
                        at = before;
                        break;
                    }
                }
                eachRun(if (owner < c.count) c.parts[owner].face.? else c.rest, text[start..at], visitor);
            }
        },
        .caps => |caps| {
            var room: [192]u8 = undefined;
            var at: usize = 0;
            while (at < text.len) {
                const start = at;
                if (!isSmall(caps, decodeAt(text, &at))) {
                    while (at < text.len) {
                        const before = at;
                        const char = decodeAt(text, &at);
                        if (joins(char) or !isSmall(caps, char)) continue;
                        at = before;
                        break;
                    }
                    eachRun(caps.base, text[start..at], visitor);
                    continue;
                }
                // The capitals, as many as there is room for.
                at = start;
                var n: usize = 0;
                while (at < text.len and n + 16 <= room.len) {
                    const before = at;
                    const char = decodeAt(text, &at);
                    if (before != start and !joins(char) and !isSmall(caps, char)) {
                        at = before;
                        break;
                    }
                    var upper: [3]u32 = undefined;
                    upper[0] = char;
                    const written: []const u32 = if (joins(char)) upper[0..1] else unicode.upperFull(char, &upper);
                    for (written) |w| {
                        const code: u21 = std.math.cast(u21, w) orelse 0xFFFD;
                        n += std.unicode.utf8Encode(code, room[n..]) catch 0;
                    }
                }
                eachRun(caps.small, room[0..n], visitor);
            }
        },
    }
}

/// The runs of `text` in the face of one font `face` and its fallbacks,
/// as graphics.library draws a text whose font names fallbacks: each
/// cluster whole in the face of the chain that draws it (`faceFor`),
/// else in `face` - its mark of none -; neighbouring clusters of one
/// face one run.
fn eachFallbackRun(face: *const Face, text: []const u8, visitor: anytype) void {
    if (!asksForms(text) and hasCluster(face, text)) return visitor.run(face, text);
    var start: usize = 0;
    var owner = face;
    var at: usize = 0;
    while (at < text.len) {
        const end = @max(unicode.clusterEnd(text, at), at + 1);
        const cluster = text[at..end];
        const drawn_in = faceFor(face, cluster) orelse face;
        if (drawn_in != owner and at > start) {
            visitor.run(owner, text[start..at]);
            start = at;
        }
        owner = drawn_in;
        at = end;
    }
    if (text.len > start) visitor.run(owner, text[start..]);
}

/// Whether `char` is drawn as a small capital.
fn isSmall(caps: Caps, char: u32) bool {
    var into: [3]u32 = undefined;
    const upper = unicode.upperFull(char, &into);
    if (upper.len != 1 or upper[0] != char) return true;
    if (!caps.all) return false;
    const lower = unicode.lowerFull(char, false, &into);
    return lower.len != 1 or lower[0] != char;
}

/// The code point at `at.*`, `at` past it; a byte that starts none is
/// U+FFFD.
fn decodeAt(text: []const u8, at: *usize) u32 {
    const read = utf8.read(text[at.*..]);
    at.* += @max(read.length, 1);
    return read.char;
}

/// The faces of `family` CSS Fonts 4 §5.2 takes for `font`, into `out`,
/// the later rule first, as html.library 1.7 takes them: of those of the
/// nearest width, those of the nearest slant, and of them those of the
/// nearest weight. 0 where the page names no face of the family.
fn pickFaces(cascade: *style_.cascade.Cascade, family: []const u8, font: *const css.Font, out: []*const css.FontFace) usize {
    var all: [64]*const css.FontFace = undefined;
    var n: usize = 0;
    var index: u32 = 0;
    while (cascade.fontFace(index) catch null) |face| : (index += 1) {
        if (n == all.len) break;
        if (!ascii.eqlIgnoreCase(mem.span(face.family), family)) continue;
        all[n] = face;
        n += 1;
    }
    if (n == 0) return 0;
    var bounds: [2]f32 = faceSlopeOf(all[0]);
    for (all[1..n]) |face| {
        const r = faceSlopeOf(face);
        bounds = .{ @min(bounds[0], r[0]), @max(bounds[1], r[1]) };
    }
    const wanted_width = nearestFaces(all[0..n], font.width, 100, .width);
    n = keepFaces(all[0..n], wanted_width, .width);
    const order: [3]css.FontStyleKind = switch (font.style.kind) {
        .italic => .{ .italic, .oblique, .normal },
        .oblique => .{ .oblique, .italic, .normal },
        .normal => .{ .normal, .oblique, .italic },
    };
    for (order) |kind| {
        var m: usize = 0;
        for (all[0..n]) |face| {
            if ((if (face.auto.style) .normal else face.style) != kind) continue;
            all[m] = face;
            m += 1;
        }
        if (m > 0) {
            n = m;
            break;
        }
    }
    if (n > 1 and !all[0].auto.style and all[0].style == .oblique) {
        const wanted: f32 = switch (font.style.kind) {
            .oblique => font.style.angle,
            .italic => face_italic_slope,
            .normal => 0,
        };
        var best: f32 = std.math.inf(f32);
        for (all[0..n]) |face| best = @min(best, faceSlopeDistance(faceSlopeOf(face), wanted, bounds));
        var m: usize = 0;
        for (all[0..n]) |face| {
            if (faceSlopeDistance(faceSlopeOf(face), wanted, bounds) != best) continue;
            all[m] = face;
            m += 1;
        }
        n = m;
    }
    const wanted_weight = nearestFaces(all[0..n], font.weight, 0, .weight);
    n = keepFaces(all[0..n], wanted_weight, .weight);
    const count = @min(n, out.len);
    for (0..count) |i| out[i] = all[n - 1 - i];
    return count;
}

const FaceAxis = enum { width, weight };

/// Oblique faces are taken by the nearest angle as html.library 1.78
/// takes them (`page/_webfont.zig`'s `slopeDistance`).
const face_italic_slope: f32 = 20;

fn faceSlopeOf(face: *const css.FontFace) [2]f32 {
    if (face.auto.style) return .{ 0, 0 };
    return switch (face.style) {
        .oblique => face.angle,
        .italic => .{ face_italic_slope, face_italic_slope },
        .normal => .{ 0, 0 },
    };
}

fn faceSlopeDistance(r: [2]f32, wanted: f32, bounds: [2]f32) f32 {
    if (wanted >= r[0] and wanted <= r[1]) return 0;
    if (wanted >= face_italic_slope) {
        if (r[0] > wanted) return r[0] - wanted;
        return @max(wanted, bounds[1]) - r[1];
    }
    if (wanted >= 0) {
        if (r[1] >= 0 and r[1] < wanted) return wanted - r[1];
        if (r[0] > wanted) return r[0];
        return @max(wanted, bounds[1]) - r[1];
    }
    if (wanted > -face_italic_slope) {
        if (r[0] > wanted and r[0] <= 0) return r[0] - wanted;
        if (r[1] < wanted) return -r[1];
        return r[0] - @min(wanted, bounds[0]);
    }
    if (r[1] < wanted) return wanted - r[1];
    return r[0] - @min(wanted, bounds[0]);
}

fn axisRangeOf(face: *const css.FontFace, axis: FaceAxis) [2]f32 {
    return switch (axis) {
        .width => face.width,
        .weight => face.weight,
    };
}

/// The value of `axis` the faces are taken at for `wanted`, as CSS Fonts
/// 4 §5.2 looks for it (`page/_webfont.zig`'s `nearest`).
fn nearestFaces(faces: []const *const css.FontFace, wanted: f32, split: f32, axis: FaceAxis) f32 {
    var below: ?f32 = null;
    var above: ?f32 = null;
    var above_to_500: ?f32 = null;
    for (faces) |face| {
        const r = axisRangeOf(face, axis);
        if (wanted >= r[0] and wanted <= r[1]) return wanted;
        if (r[1] < wanted) below = if (below) |b| @max(b, r[1]) else r[1];
        if (r[0] > wanted) {
            above = if (above) |a| @min(a, r[0]) else r[0];
            if (r[0] <= 500) above_to_500 = if (above_to_500) |a| @min(a, r[0]) else r[0];
        }
    }
    switch (axis) {
        .width => {
            if (wanted <= split) return below orelse above.?;
            return above orelse below.?;
        },
        .weight => {
            if (wanted >= 400 and wanted <= 500) return above_to_500 orelse below orelse above.?;
            if (wanted < 400) return below orelse above.?;
            return above orelse below.?;
        },
    }
}

/// The faces whose range of `axis` holds `value`, at the front.
fn keepFaces(faces: []*const css.FontFace, value: f32, axis: FaceAxis) usize {
    var m: usize = 0;
    for (faces) |face| {
        const r = axisRangeOf(face, axis);
        if (value < r[0] or value > r[1]) continue;
        faces[m] = face;
        m += 1;
    }
    return m;
}

/// How a face of `look` is shaped: with the look's features and its
/// language, a page's own face and the system's alike - kerned unless
/// the features say otherwise (`font-kerning: none`), as diskfont.library
/// 1.19 shapes a face asked with them. `unkerned` (a system face of the
/// corpus, `unkerned_shaping`): its kerning off first, unless the
/// look's features say otherwise.
fn shapingOf(look: *const look_mod.Look, unkerned: bool) ?*const Shaping {
    const s = gpa.create(Shaping) catch return null;
    const own = look.features[0..look.feature_count];
    const features: []tts.Feature = if (!unkerned) gpa.dupe(tts.Feature, own) catch &.{} else made: {
        const all = gpa.alloc(tts.Feature, own.len + 1) catch break :made &.{};
        all[0] = unkerned_features[0];
        @memcpy(all[1..], own);
        break :made all;
    };
    s.* = .{
        .features = features,
        .language = if (look.has_language) tts.languageOf(mem.sliceTo(&look.language, 0)) else tts.TTS_LANGUAGE_DEFAULT,
    };
    return s;
}

/// Whether `face`'s font has all the features `tags` in its `GSUB`
/// table (`page/_runs.zig`'s `hasFeatures`).
fn hasFeatures(face: *const Face, tags: []const u32) bool {
    const table = tt.outline.findTableByTag(&face.font, truetype.tableTag("GSUB")) orelse return false;
    const gsub = (face.font.data + table.at)[0..table.len];
    if (gsub.len < 10) return false;
    const list: usize = mem.readInt(u16, gsub[6..8], .big);
    if (list + 2 > gsub.len) return false;
    const count: usize = mem.readInt(u16, gsub[list..][0..2], .big);
    for (tags) |tag| {
        for (0..count) |i| {
            const at = list + 2 + i * 6;
            if (at + 4 > gsub.len) break;
            if (mem.readInt(u32, gsub[at..][0..4], .big) == tag) break;
        } else return false;
    }
    return true;
}

fn tableOf(font: *const tt.outline.Font, comptime letters: *const [4]u8) []const u8 {
    const table = tt.outline.findTableByTag(font, truetype.tableTag(letters)) orelse return &.{};
    return (font.data + table.at)[0..table.len];
}

fn fontIn(context: *anyopaque) *const tt.outline.Font {
    return @ptrCast(@alignCast(context));
}
fn advanceIn(context: *anyopaque, glyph: u32) i32 {
    return tt.outline.advanceOf(fontIn(context), glyph);
}
fn kerningIn(context: *anyopaque, left: u32, right: u32) i32 {
    return tt.outline.kerningOf(fontIn(context), left, right);
}
fn glyphIn(context: *anyopaque, char: u32) u32 {
    return tt.outline.glyphIndex(fontIn(context), char);
}
fn variantIn(context: *anyopaque, char: u32, selector: u32) u32 {
    return tt.outline.glyphVariant(fontIn(context), char, selector);
}

/// `text` shaped in `face` as diskfont.library shapes a face's text
/// with truetypeshaping.library's `ShapeText`: in the face's language,
/// with its features - and, letters spaced, without the ligatures that
/// are not needed, as CSS Text asks; in the order drawn. Null without
/// the memory.
fn shape(face: *const Face, how: *const Shaping, text: []const u8, spacing: seam.Spacing, rtl: bool) ?[]tts.ShapedGlyph {
    var feature_room: [look_mod.most_features + 6]tts.Feature = undefined;
    const features = featuresOf(how, spacing, &feature_room);
    const context: *anyopaque = @ptrCast(@constCast(&face.font));
    var lender_context: u8 = 0;
    const request: shaping.text.Text = .{
        .memory = .{ .context = &lender_context, .allocFn = Fonts.lend, .freeFn = Fonts.giveBack },
        .unicode_base = host_unicode,
        .font = .{
            .gdef = .{ .bytes = tableOf(&face.font, "GDEF") },
            .gsub = .{ .bytes = tableOf(&face.font, "GSUB") },
            .gpos = .{ .bytes = tableOf(&face.font, "GPOS") },
            .context = context,
            .advanceFn = advanceIn,
            .kerningFn = kerningIn,
            .glyphFn = glyphIn,
            .variantFn = variantIn,
        },
        .bytes = text,
        .backward = rtl,
        .language = how.language,
        .features = features,
    };
    var room: usize = text.len + 8;
    while (true) {
        const glyphs = gpa.alloc(tts.ShapedGlyph, room) catch return null;
        var run = tts.ShapedRun{ .glyphs = glyphs.ptr, .room = @intCast(glyphs.len) };
        const answer = shaping.text.shapeText(&request, &run);
        if (answer == tts.TTS_OK and run.count <= glyphs.len) return glyphs[0..run.count];
        gpa.free(glyphs);
        if (answer != tts.TTSERR_ROOM or run.count <= room) return null;
        room = run.count;
    }
}

/// The features a face's text is shaped with, in `room`: its own - none
/// for a face not shaped across -, and, letters spaced, the ligatures
/// that are not needed switched off, as CSS Text asks.
fn featuresOf(how: ?*const Shaping, spacing: seam.Spacing, room: *[look_mod.most_features + 6]tts.Feature) []const tts.Feature {
    var n: usize = 0;
    if (how) |shaped| {
        for (shaped.features) |feature| {
            room[n] = feature;
            n += 1;
        }
    }
    if (spacing.letter != 0) {
        for ([_]*const [4]u8{ "liga", "clig", "dlig", "hlig", "calt" }) |letters| {
            room[n] = .{ .tag = truetype.tableTag(letters), .value = 0 };
            n += 1;
        }
    }
    return room[0..n];
}

/// What the spacing adds after the shaped glyph `i`, in 64ths: on the
/// last of a cluster, the letter spacing - and the word spacing after a
/// word separator - added up to its end in whole pixels, less what it
/// came to before, as `Walk` adds it.
fn spaced(face: *const Face, glyphs: []const tts.ShapedGlyph, i: usize, text: []const u8, spacing: seam.Spacing, total: *i64) i32 {
    if (spacing.letter == 0 and spacing.word == 0) return 0;
    // A mark the shaper names by its own byte is its letter's, as
    // graphics.library takes a glyph's cluster back to where the
    // grapheme cluster starts.
    const cluster = clusterOf(text, glyphs[i].cluster);
    if (i + 1 < glyphs.len and clusterOf(text, glyphs[i + 1].cluster) == cluster) return 0;
    const before = wholePixels(total.*);
    var added: i64 = if (letterSpaced(text, cluster)) spacing.letter else 0;
    if (cluster < text.len and isWordSeparator(utf8.read(text[cluster..]).char)) added += spacing.word;
    total.* += added;
    return if (face.fractional) @intCast(added) else (wholePixels(total.*) - before) * unit;
}

/// Where the grapheme cluster with byte `at` of `text` in it starts.
fn clusterOf(text: []const u8, at: u32) u32 {
    if (text.len == 0) return at;
    return @intCast(unicode.clusterStart(text, @min(at, text.len - 1)));
}

/// The whole text measured or drawn now - a run of it in one face is
/// spaced out against it (`letterSpaced`) as graphics.library spaces out
/// the whole text it is handed -; empty between.
var spacing_text: []const u8 = "";

/// The text being measured or drawn set (`spacing_text`); what it was
/// before is answered, for the caller to put back.
fn spacingText(text: []const u8) []const u8 {
    const was = spacing_text;
    spacing_text = text;
    return was;
}

/// The scripts whose letters CSS Text 3 calls cursive, by their four
/// letters, as graphics.library 0.68 has them (`_shaped.zig`'s
/// `cursive_scripts`).
const cursive_scripts = [_]u32{ 0x4172_6162, 0x526F_6867, 0x4D61_6E64, 0x4D6F_6E67, 0x4E6B_6F6F, 0x5068_6167, 0x5379_7263 };

/// Whether the letter spacing is put after the cluster at byte `at` of
/// `text`, as graphics.library 0.68 puts it (`_shaped.zig`'s
/// `letterSpaced`): not after a cluster of a cursive script, nor after
/// one of no script of its own in such a script's run - read in the
/// whole text `text` is part of (`spacing_text`) -; after a space and a
/// no-break space always.
fn letterSpaced(text: []const u8, at: usize) bool {
    var whole = text;
    var place = at;
    const base = @intFromPtr(spacing_text.ptr);
    const here = @intFromPtr(text.ptr);
    if (spacing_text.len > 0 and here >= base and here + text.len <= base + spacing_text.len) {
        whole = spacing_text;
        place = here - base + at;
    }
    if (place >= whole.len) return true;
    const char = utf8.read(whole[place..]).char;
    if (char == ' ' or char == 0xA0 or char == '\t' or char == '\n') return true;
    const own = scriptOf(char);
    if (own != sdk.unicode.SCRIPT_COMMON) return !cursiveScript(own);
    var back = place;
    var looked: usize = 0;
    while (back > 0 and looked < 32) : (looked += 1) {
        const last = utf8.readLast(whole[0..back]);
        back -= last.length;
        const script = scriptOf(last.char);
        if (script != sdk.unicode.SCRIPT_COMMON) return !cursiveScript(script);
    }
    var on = place + utf8.read(whole[place..]).length;
    looked = 0;
    while (on < whole.len and looked < 32) : (looked += 1) {
        const script = scriptOf(utf8.next(whole, &on));
        if (script != sdk.unicode.SCRIPT_COMMON) return !cursiveScript(script);
    }
    return true;
}

fn scriptOf(char: u32) u32 {
    if (char < 0x80) return if ((char | 0x20) >= 'a' and (char | 0x20) <= 'z') 0x4C61_746E else sdk.unicode.SCRIPT_COMMON;
    const script = host_unicode.CharScript(char, sdk.unicode.UNICODE_SCRIPT_NEIGHBOURS);
    return if (script == sdk.unicode.SCRIPT_INHERITED) sdk.unicode.SCRIPT_COMMON else script;
}

fn cursiveScript(script: u32) bool {
    return std.mem.indexOfScalar(u32, &cursive_scripts, script) != null;
}

/// How far shaped glyphs move the point, in 64ths.
fn shapedWidth(face: *const Face, glyphs: []const tts.ShapedGlyph, text: []const u8, spacing: seam.Spacing) i32 {
    var x: i32 = 0;
    var total: i64 = 0;
    if (face.snapped) {
        // As Blink's text is measured (`measureOne`): the advances, as
        // shaping placed them, added up as they are, the sum rounded up
        // to a 64th once.
        const upem: i64 = face.font.units_per_em;
        var exact: i64 = 0;
        for (glyphs, 0..) |g, i| {
            exact += @as(i64, g.advance) * face.em;
            x += spaced(face, glyphs, i, text, spacing, &total);
        }
        return @intCast(@divFloor(exact + upem - 1, upem) + x);
    }
    for (glyphs, 0..) |g, i| x += face.advanceOf(g.advance) + spaced(face, glyphs, i, text, spacing, &total);
    return x;
}

/// The glyphs of a text one by one, and how far each moves the point,
/// in 64ths: its advance, and on the last of a cluster what the spacing
/// added up to its end comes to in whole pixels, less what it came to
/// before - or, for a `fractional` face, the spacing itself. A cluster
/// of nothing a text shows (`unseen`: a bidi control, a soft hyphen)
/// has no spacing, as truetypeshaping takes such characters out and
/// graphics spaces out the clusters left.
const Walk = struct {
    text: []const u8,
    spacing: seam.Spacing,
    /// Read from right to left: a character Unicode mirrors is its
    /// mirror image where the font has that.
    rtl: bool = false,
    at: usize = 0,
    cluster_end: usize = 0,
    cluster_start: usize = 0,
    /// The cluster has a character that shows.
    seen: bool = false,
    total: i64 = 0,

    const Step = struct { glyph: ?u32, advance: i32 };

    fn next(w: *Walk, face: *const Face) ?Step {
        if (w.at >= w.text.len) return null;
        if (w.at >= w.cluster_end) {
            w.cluster_start = w.at;
            w.cluster_end = @max(unicode.clusterEnd(w.text, w.at), w.at + 1);
            w.seen = false;
        }
        const read = utf8.read(w.text[w.at..]);
        w.at += @max(read.length, 1);
        var step = Step{ .glyph = null, .advance = 0 };
        if (!unseen(read.char)) {
            w.seen = true;
            var index = drawnGlyph(&face.font, read.char);
            if (w.rtl) {
                if (unicode.mirrorOf(read.char)) |mirror| {
                    const other = tt.outline.glyphIndex(&face.font, mirror);
                    if (other != 0) index = other;
                }
            }
            step = .{ .glyph = index, .advance = face.advance(index) };
        }
        if (w.at >= w.cluster_end and w.seen and (w.spacing.letter != 0 or w.spacing.word != 0)) {
            const before = wholePixels(w.total);
            var added: i64 = if (letterSpaced(w.text, w.cluster_start)) w.spacing.letter else 0;
            if (isWordSeparator(utf8.read(w.text[w.cluster_start..]).char)) added += w.spacing.word;
            w.total += added;
            step.advance += if (face.fractional) @intCast(added) else (wholePixels(w.total) - before) * unit;
        }
        return step;
    }
};

/// A text measured or drawn with the text around it that it is shaped
/// with, as graphics.library 0.68 shapes one (`RPTAG_TextContext`): the
/// whole - the text before it, it, the text after it - handed to
/// `eachRun`, and of each run's glyphs those of the text's own
/// clusters, from `from` to `to` of the whole (`ownOf`, `ownGlyphs`).
/// Null between; each test runs in a process of its own.
var around: ?Around = null;

const Around = struct {
    whole: []const u8,
    from: usize,
    to: usize,
};

/// The part of `run` that is the text's own, from where to where in it:
/// all of a text measured by itself, the part of a run of `around`'s
/// whole that falls in its own text - none of one before it or after
/// it.
fn ownOf(run: []const u8) [2]usize {
    const a = around orelse return .{ 0, run.len };
    const base = @intFromPtr(a.whole.ptr);
    const at = @intFromPtr(run.ptr);
    if (at < base or at + run.len > base + a.whole.len) return .{ 0, run.len };
    const start = at - base;
    const from = std.math.clamp(a.from, start, start + run.len) - start;
    const to = std.math.clamp(a.to, start, start + run.len) - start;
    return .{ from, @max(from, to) };
}

/// Of the glyphs a run was shaped into, those of the clusters of its own
/// part `own` (`ownOf`), each cluster counted from the part's start, as
/// graphics.library 0.68 keeps them (`_shaped.zig`'s `layOutAround`).
fn ownGlyphs(glyphs: []tts.ShapedGlyph, own: [2]usize) []tts.ShapedGlyph {
    if (around == null) return glyphs;
    var n: usize = 0;
    for (glyphs) |g| {
        if (g.cluster < own[0] or g.cluster >= own[1]) continue;
        glyphs[n] = g;
        glyphs[n].cluster -= @intCast(own[0]);
        n += 1;
    }
    return glyphs[0..n];
}

/// `text` measured in `face` shaped with `before` and `after` it
/// (`around`): null where there is not the memory.
fn measureAround(face: *const Face, before: []const u8, text: []const u8, after: []const u8, spacing: seam.Spacing, rtl: bool) ?i32 {
    const whole = gpa.alloc(u8, before.len + text.len + after.len) catch return null;
    defer gpa.free(whole);
    @memcpy(whole[0..before.len], before);
    @memcpy(whole[before.len..][0..text.len], text);
    @memcpy(whole[before.len + text.len ..], after);
    const was = around;
    around = .{ .whole = whole, .from = before.len, .to = before.len + text.len };
    defer around = was;
    return measureRead(face, whole, spacing, rtl);
}

/// `text` measured down a column set as `orientation` says in `face`,
/// shaped with `before` and `after` it (`around`), as html.library 1.69
/// has graphics.library 0.68 set it (`page/_page.zig`'s
/// `columnAround`): null where there is not the memory.
fn measureColumnAround(face: *const Face, before: []const u8, text: []const u8, after: []const u8, spacing: seam.Spacing, orientation: column.Orientation, rtl: bool) ?i32 {
    const whole = gpa.alloc(u8, before.len + text.len + after.len) catch return null;
    defer gpa.free(whole);
    @memcpy(whole[0..before.len], before);
    @memcpy(whole[before.len..][0..text.len], text);
    @memcpy(whole[before.len + text.len ..], after);
    const was = around;
    around = .{ .whole = whole, .from = before.len, .to = before.len + text.len };
    defer around = was;
    return measureColumn(face, whole, spacing, orientation, rtl);
}

/// How far `text` moves the point in `face`, in 64ths.
fn measure(face: *const Face, text: []const u8, spacing: seam.Spacing) i32 {
    return measureRead(face, text, spacing, false);
}

/// How far `text` moves the point in `face`, in 64ths, read from right
/// to left where `rtl`: its runs each in its face.
fn measureRead(face: *const Face, text: []const u8, spacing: seam.Spacing, rtl: bool) i32 {
    if (face.em <= 0) return 0;
    if (face.split == null and face.fallback == null) return measureOne(face, text, spacing, rtl);
    var measuring = Measuring{ .spacing = spacing, .rtl = rtl };
    eachRun(face, text, &measuring);
    return measuring.total;
}

/// How far `text` moves the point in the face of one font `face`, in
/// 64ths, read from right to left where `rtl`: its mirrored characters
/// as their mirror images.
fn measureOne(face: *const Face, whole: []const u8, spacing: seam.Spacing, rtl: bool) i32 {
    if (face.em <= 0) return 0;
    // Of a run of a text shaped with the text around it (`around`), its
    // own part.
    const own = ownOf(whole);
    const text = whole[own[0]..own[1]];
    if (face.shaping) |how| {
        // Kept for the face and the text, unspaced: a page's words
        // shaped once each, as a face of diskfont's measures its text
        // at the speed it measures it on the machine, not each word
        // shaped again (html.library 1.72's kerned system faces).
        const kept = spacing.letter == 0 and spacing.word == 0 and whole.len <= Measured.Lines.room;
        if (kept) if (Measured.find(face, whole, own, rtl)) |width| return width;
        const all = shape(face, how, whole, spacing, rtl) orelse return 0;
        defer gpa.free(all);
        const width = shapedWidth(face, ownGlyphs(all, own), text, spacing);
        if (kept) Measured.keep(face, whole, own, rtl, width);
        return width;
    }
    var walk = Walk{ .text = text, .spacing = spacing, .rtl = rtl };
    if (face.snapped) {
        // As Blink's text is measured: its advances added up as they
        // are, the sum rounded up to a 64th once (`SnappedWidth`).
        const upem: i64 = face.font.units_per_em;
        var exact: i64 = 0;
        var spaced_: i64 = 0;
        while (walk.next(face)) |step| {
            if (step.glyph) |g| {
                exact += @as(i64, tt.outline.advanceOf(&face.font, g)) * face.em;
                spaced_ += step.advance - face.advance(g);
            } else spaced_ += step.advance;
        }
        return @intCast(@divFloor(exact + upem - 1, upem) + spaced_);
    }
    var x: i32 = 0;
    while (walk.next(face)) |step| x += step.advance;
    return x;
}

/// The widths of texts a shaped face measured unspaced (`measureOne`),
/// each thread's own: a face is never freed, and its address, the
/// text's bytes - its own part of them (`ownOf`) -, read as `rtl` says,
/// give the width. A word's in one table, a line's - as long as
/// html.library's `_measures.most_bytes` keeps on the machine - in
/// another (`Kept`): a page laid out again measures its lines again.
const Measured = struct {
    const Words = Kept(54, 1 << 15);
    const Lines = Kept(512, 1 << 12);

    fn find(face: *const Face, text: []const u8, own: [2]usize, rtl: bool) ?i32 {
        return if (text.len <= Words.room) Words.find(face, text, own, rtl) else Lines.find(face, text, own, rtl);
    }

    fn keep(face: *const Face, text: []const u8, own: [2]usize, rtl: bool, width: i32) void {
        if (text.len <= Words.room) Words.keep(face, text, own, rtl, width) else Lines.keep(face, text, own, rtl, width);
    }

    /// A table of `count` texts as long as `room` bytes.
    fn Kept(comptime room_: usize, comptime count: usize) type {
        return struct {
            face: ?*const Face = null,
            len: u16 = 0,
            own: [2]u16 = .{ 0, 0 },
            rtl: bool = false,
            text: [room]u8 = undefined,
            width: i32 = 0,

            const Entry = @This();
            const room = room_;
            threadlocal var kept: ?[]Entry = null;

            fn slot(face: *const Face, text: []const u8, own: [2]usize, rtl: bool) usize {
                var h: u64 = std.hash.Wyhash.hash(@intFromPtr(face), text);
                h ^= @intFromBool(rtl) | own[0] << 8 | own[1] << 24;
                h = std.hash.int(h);
                return @intCast(h % count);
            }

            fn find(face: *const Face, text: []const u8, own: [2]usize, rtl: bool) ?i32 {
                const all = kept orelse return null;
                const m = &all[slot(face, text, own, rtl)];
                if (m.face != face or m.rtl != rtl or m.own[0] != own[0] or m.own[1] != own[1] or !mem.eql(u8, m.text[0..m.len], text)) return null;
                return m.width;
            }

            fn keep(face: *const Face, text: []const u8, own: [2]usize, rtl: bool, width: i32) void {
                const all = kept orelse made: {
                    const made = gpa.alloc(Entry, count) catch return;
                    @memset(made, .{});
                    kept = made;
                    break :made made;
                };
                const m = &all[slot(face, text, own, rtl)];
                m.* = .{ .face = face, .len = @intCast(text.len), .own = .{ @intCast(own[0]), @intCast(own[1]) }, .rtl = rtl, .width = width };
                @memcpy(m.text[0..text.len], text);
            }
        };
    }
};

// --- drawing --------------------------------------------------------------------------

/// Pens, 0xAARRGGBB, and the canvas and path that fill glyphs on them.
const Raster = struct {
    width: u32,
    height: u32,
    pens: []u32,
    canvas: *module.Canvas,
    path: *module.Path,
    /// What is drawn is drawn within: left, top, right, bottom.
    clip: [4]i32 = .{ 0, 0, 0, 0 },
    /// The clips it is in, outermost first, and those set past them.
    clips: [64][4]i32 = undefined,
    depth: usize = 0,
    beyond: usize = 0,

    /// What follows drawn within the box from (`left`, `top`) to
    /// (`right`, `bottom`) too, the canvas's glyphs as well.
    fn pushClip(r: *Raster, left: i32, top: i32, right: i32, bottom: i32) void {
        if (r.depth == r.clips.len) {
            r.beyond += 1;
            return;
        }
        r.clips[r.depth] = r.clip;
        r.depth += 1;
        r.clip = .{ @max(r.clip[0], left), @max(r.clip[1], top), @min(r.clip[2], right), @min(r.clip[3], bottom) };
        r.clip[2] = @max(r.clip[2], r.clip[0]);
        r.clip[3] = @max(r.clip[3], r.clip[1]);
        r.path.clear();
        const f = struct {
            fn of(v: i32) f32 {
                return @floatFromInt(v);
            }
        }.of;
        r.path.moveTo(.{ .x = f(r.clip[0]), .y = f(r.clip[1]) });
        r.path.lineTo(.{ .x = f(r.clip[2]), .y = f(r.clip[1]) });
        r.path.lineTo(.{ .x = f(r.clip[2]), .y = f(r.clip[3]) });
        r.path.lineTo(.{ .x = f(r.clip[0]), .y = f(r.clip[3]) });
        r.path.close();
        _ = r.canvas.pushClip(r.path, .{}, vector.RULE_NONZERO | vector.RULEF_ALIASED);
    }

    fn popClip(r: *Raster) void {
        if (r.beyond > 0) {
            r.beyond -= 1;
            return;
        }
        if (r.depth == 0) return;
        r.depth -= 1;
        r.clip = r.clips[r.depth];
        r.canvas.popClip();
    }

    fn init(width: u32, height: u32) !Raster {
        const pens = try gpa.alloc(u32, @as(usize, width) * height);
        const canvas = module.Canvas.create(draw_memory, width, height) orelse return error.OutOfMemory;
        canvas.setPens(pens.ptr, width * 4);
        const path = module.Path.create(draw_memory) orelse return error.OutOfMemory;
        return .{ .width = width, .height = height, .pens = pens, .canvas = canvas, .path = path };
    }

    fn deinit(r: *Raster) void {
        r.path.destroy();
        r.canvas.destroy();
        gpa.free(r.pens);
    }

    /// `colour` over the pen at `i`, both straight.
    fn blend(r: *Raster, i: usize, colour: u32) void {
        const a = colour >> 24;
        if (a == 0) return;
        if (a == 255) {
            r.pens[i] = colour;
            return;
        }
        // Source over, both straight: what is under weighs its own
        // coverage less the colour's - a group's pens start clear.
        const under = r.pens[i];
        const keep = ((under >> 24) * (255 - a) + 127) / 255;
        const total = a + keep;
        if (total == 0) {
            r.pens[i] = 0;
            return;
        }
        var out: u32 = total << 24;
        inline for (.{ 0, 8, 16 }) |shift| {
            const s = (colour >> shift) & 0xFF;
            const d = (under >> shift) & 0xFF;
            out |= ((s * a + d * keep + total / 2) / total) << shift;
        }
        r.pens[i] = out;
    }

    fn fillRect(r: *Raster, left: i32, top: i32, right: i32, bottom: i32, colour: u32) void {
        const x0: usize = @intCast(std.math.clamp(left, r.clip[0], r.clip[2]));
        const x1: usize = @intCast(std.math.clamp(right, r.clip[0], r.clip[2]));
        const y0: usize = @intCast(std.math.clamp(top, r.clip[1], r.clip[3]));
        const y1: usize = @intCast(std.math.clamp(bottom, r.clip[1], r.clip[3]));
        if (x1 <= x0 or y1 <= y0) return;
        for (y0..y1) |y| {
            for (x0..x1) |x| r.blend(y * r.width + x, colour);
        }
    }

    /// A pixel of `picture` at (`fx`, `fy`) in its pixels, their centres
    /// at the halves: the nearest, or the four around it mixed; straight.
    fn sample(picture: *const pictures.Picture, fx: f32, fy: f32, smooth: bool) u32 {
        return sampleIn(picture, fx, fy, smooth, .{ 0, 0, @intCast(picture.width), @intCast(picture.height) });
    }

    /// A picture's colour at (`fx`, `fy`), only its pixels within `area`
    /// - left, top, right, bottom - read, as graphics reads within the
    /// part of a picture it is given.
    fn sampleIn(picture: *const pictures.Picture, fx: f32, fy: f32, smooth: bool, area: [4]i32) u32 {
        const lo_x = area[0];
        const lo_y = area[1];
        const w = area[2];
        const h = area[3];
        if (!smooth) {
            const x = std.math.clamp(@as(i32, @intFromFloat(@floor(fx))), lo_x, w - 1);
            const y = std.math.clamp(@as(i32, @intFromFloat(@floor(fy))), lo_y, h - 1);
            return pixelOf(picture, x, y);
        }
        const sx = fx - 0.5;
        const sy = fy - 0.5;
        const x0f = @floor(sx);
        const y0f = @floor(sy);
        const tx = sx - x0f;
        const ty = sy - y0f;
        const x0 = std.math.clamp(@as(i32, @intFromFloat(x0f)), lo_x, w - 1);
        const y0 = std.math.clamp(@as(i32, @intFromFloat(y0f)), lo_y, h - 1);
        const x1 = std.math.clamp(@as(i32, @intFromFloat(x0f)) + 1, lo_x, w - 1);
        const y1 = std.math.clamp(@as(i32, @intFromFloat(y0f)) + 1, lo_y, h - 1);
        const corners = [4]u32{ pixelOf(picture, x0, y0), pixelOf(picture, x1, y0), pixelOf(picture, x0, y1), pixelOf(picture, x1, y1) };
        const weights = [4]f32{ (1 - tx) * (1 - ty), tx * (1 - ty), (1 - tx) * ty, tx * ty };
        // Mixed with their coverage, so a clear pixel's colour is none.
        var sums = [4]f32{ 0, 0, 0, 0 };
        for (corners, weights) |p, wt| {
            const a: f32 = @floatFromInt(p >> 24);
            sums[3] += a * wt;
            sums[0] += @as(f32, @floatFromInt((p >> 16) & 0xFF)) * a * wt;
            sums[1] += @as(f32, @floatFromInt((p >> 8) & 0xFF)) * a * wt;
            sums[2] += @as(f32, @floatFromInt(p & 0xFF)) * a * wt;
        }
        if (sums[3] < 0.5) return 0;
        const channel = struct {
            fn of(v: f32) u32 {
                return @intFromFloat(std.math.clamp(@round(v), 0, 255));
            }
        }.of;
        return channel(sums[3]) << 24 | channel(sums[0] / sums[3]) << 16 | channel(sums[1] / sums[3]) << 8 | channel(sums[2] / sums[3]);
    }

    /// As `sampleIn`, smooth, but along a side whose copies meet
    /// (`wrap`) the pixels past one edge of `area` those of its other
    /// edge, and the place cut down to 16ths where they meet both ways:
    /// graphics' `TilePixelArray` since 0.71, as Chrome 159 filters a
    /// repeated background.
    fn sampleAround(picture: *const pictures.Picture, fx: f32, fy: f32, area: [4]i32, wrap: [2]bool) u32 {
        const lo = [2]i32{ area[0], area[1] };
        const hi = [2]i32{ area[2], area[3] };
        const at = [2]f32{ fx - 0.5, fy - 0.5 };
        var first: [2]i32 = undefined;
        var second: [2]i32 = undefined;
        var t: [2]f32 = undefined;
        for (0..2) |i| {
            const f = @floor(at[i]);
            const n: i32 = @intFromFloat(f);
            t[i] = at[i] - f;
            if (wrap[i]) {
                const size = hi[i] - lo[i];
                first[i] = lo[i] + @mod(n - lo[i], size);
                second[i] = lo[i] + @mod(n + 1 - lo[i], size);
                if (wrap[0] and wrap[1]) t[i] = @floor(t[i] * 16) / 16;
            } else {
                first[i] = std.math.clamp(n, lo[i], hi[i] - 1);
                second[i] = std.math.clamp(n + 1, lo[i], hi[i] - 1);
            }
        }
        const corners = [4]u32{ pixelOf(picture, first[0], first[1]), pixelOf(picture, second[0], first[1]), pixelOf(picture, first[0], second[1]), pixelOf(picture, second[0], second[1]) };
        const tx = t[0];
        const ty = t[1];
        const weights = [4]f32{ (1 - tx) * (1 - ty), tx * (1 - ty), (1 - tx) * ty, tx * ty };
        var sums = [4]f32{ 0, 0, 0, 0 };
        for (corners, weights) |p, wt| {
            const a: f32 = @floatFromInt(p >> 24);
            sums[3] += a * wt;
            sums[0] += @as(f32, @floatFromInt((p >> 16) & 0xFF)) * a * wt;
            sums[1] += @as(f32, @floatFromInt((p >> 8) & 0xFF)) * a * wt;
            sums[2] += @as(f32, @floatFromInt(p & 0xFF)) * a * wt;
        }
        if (sums[3] < 0.5) return 0;
        const channel = struct {
            fn of(v: f32) u32 {
                return @intFromFloat(std.math.clamp(@round(v), 0, 255));
            }
        }.of;
        return channel(sums[3]) << 24 | channel(sums[0] / sums[3]) << 16 | channel(sums[1] / sums[3]) << 8 | channel(sums[2] / sums[3]);
    }

    fn pixelOf(picture: *const pictures.Picture, x: i32, y: i32) u32 {
        const at = picture.rgba[(@as(usize, @intCast(y)) * picture.width + @as(usize, @intCast(x))) * 4 ..][0..4];
        return @as(u32, at[3]) << 24 | @as(u32, at[0]) << 16 | @as(u32, at[1]) << 8 | at[2];
    }

    /// `picture` scaled into the box from (`left`, `top`) to (`right`,
    /// `bottom`).
    fn scaled(r: *Raster, picture: *const pictures.Picture, left: i32, top: i32, right: i32, bottom: i32, smooth: bool) void {
        if (right <= left or bottom <= top) return;
        const across = @as(f32, @floatFromInt(picture.width)) / @as(f32, @floatFromInt(right - left));
        const down = @as(f32, @floatFromInt(picture.height)) / @as(f32, @floatFromInt(bottom - top));
        const x0 = @max(left, r.clip[0]);
        const x1 = @min(right, r.clip[2]);
        const y0 = @max(top, r.clip[1]);
        const y1 = @min(bottom, r.clip[3]);
        var y = y0;
        while (y < y1) : (y += 1) {
            var x = x0;
            while (x < x1) : (x += 1) {
                const fx = (@as(f32, @floatFromInt(x - left)) + 0.5) * across;
                const fy = (@as(f32, @floatFromInt(y - top)) + 0.5) * down;
                r.blend(@as(usize, @intCast(y)) * r.width + @as(usize, @intCast(x)), sample(picture, fx, fy, smooth));
            }
        }
    }

    /// Whether more than one copy `length` long every `step` from `at`
    /// (64ths) reaches the pixels `min` up to `max`.
    fn many(at: i64, length: i64, step: i64, min: i32, max: i32) bool {
        const lo = @as(i64, min) * unit;
        const first = @divFloor(lo - at - length, step) + 1;
        return at + first * step + length < @as(i64, max) * unit;
    }

    /// A background's copies of `picture` within the box from (`left`,
    /// `top`) to (`right`, `bottom`), `tile` in 64ths of the page's
    /// pixels.
    fn tiled(r: *Raster, picture: *const pictures.Picture, left: i32, top: i32, right: i32, bottom: i32, given: paint.Tile, smooth: bool, source: [4]f32) void {
        // The part each copy is made of, in the picture's pixels, and
        // where the copy is, as DrawPage takes them (`paint.partOf`).
        const part = paint.partOf(given, source, @intCast(picture.width), @intCast(picture.height), .{ left *| unit, top *| unit, (right -| left) *| unit, (bottom -| top) *| unit }) orelse return;
        const tile = part.tile;
        if (tile.width <= 0 or tile.height <= 0) return;
        const area = part.from;
        const aw: f32 = @floatFromInt(area[2] - area[0]);
        const ah: f32 = @floatFromInt(area[3] - area[1]);
        const x0 = @max(left, r.clip[0]);
        const x1 = @min(right, r.clip[2]);
        const y0 = @max(top, r.clip[1]);
        const y1 = @min(bottom, r.clip[3]);
        // Copies made larger that meet, mixed across their seams
        // (graphics 0.71): along a side with no room between copies
        // where more than one copy reaches the box, none where copies
        // are spaced either way.
        const wide: f32 = @floatFromInt(tile.width);
        const tall: f32 = @floatFromInt(tile.height);
        const apart = tile.step_x > tile.width or tile.step_y > tile.height;
        const meets = [2]bool{
            !apart and tile.step_x > 0 and many(tile.x, tile.width, tile.step_x, left, right),
            !apart and tile.step_y > 0 and many(tile.y, tile.height, tile.step_y, top, bottom),
        };
        const grows = aw * unit <= wide and ah * unit <= tall and (meets[0] and aw * unit < wide or meets[1] and ah * unit < tall);
        const wrap = if (smooth and grows) meets else [2]bool{ false, false };
        var y = y0;
        while (y < y1) : (y += 1) {
            var ry: i64 = @as(i64, y) * unit + unit / 2 - tile.y;
            if (tile.step_y > 0) ry = @mod(ry, tile.step_y);
            if (ry < 0 or ry >= tile.height) continue;
            var x = x0;
            while (x < x1) : (x += 1) {
                var rx: i64 = @as(i64, x) * unit + unit / 2 - tile.x;
                if (tile.step_x > 0) rx = @mod(rx, tile.step_x);
                if (rx < 0 or rx >= tile.width) continue;
                const fx = @as(f32, @floatFromInt(area[0])) + @as(f32, @floatFromInt(rx)) * aw / @as(f32, @floatFromInt(tile.width));
                const fy = @as(f32, @floatFromInt(area[1])) + @as(f32, @floatFromInt(ry)) * ah / @as(f32, @floatFromInt(tile.height));
                const pen = if (wrap[0] or wrap[1]) sampleAround(picture, fx, fy, area, wrap) else sampleIn(picture, fx, fy, smooth, area);
                r.blend(@as(usize, @intCast(y)) * r.width + @as(usize, @intCast(x)), pen);
            }
        }
    }
};

/// Whether an item's `source` is a part of its picture, as DrawPage
/// asks.
fn cutOff(source: [4]f32) bool {
    return source[0] != 0 or source[1] != 0 or source[2] != 1 or source[3] != 1;
}

/// 64ths of a pixel as the whole pixel an edge falls on, the half up:
/// html.library's `pixels`.
fn pixels(v: i32) i32 {
    return @divFloor(v +| unit / 2, unit);
}

/// The page's display list drawn as `DrawPage` draws it.
fn drawList(base: *Raster, fonts: *Fonts, items: []const paint.Item, store: *const effects.Store, view: [2]i32, marks: [2][]const page_mod.Mark) void {
    // The runs marked, as DrawPage draws them: a fragment's text found,
    // then what is marked over it.
    var mark_at = [2]usize{ 0, 0 };
    base.depth = 0;
    base.beyond = 0;
    base.clip = .{ 0, 0, @intCast(base.width), @intCast(base.height) };
    defer while (base.depth > 0) base.popClip();
    // The groups open, each drawn on a raster of its own as large as
    // what of it can show; those past the most, or too large, drawn as if
    // they were none, and those of which nothing shows passed by. Where
    // the page's corner is on the raster drawn on: (`ox`, `oy`).
    var groups: [most_groups]Group = undefined;
    var hidden: usize = 0;
    // Pictures as pens, for vector's module.
    var images: Images = .{};
    defer images.deinit();
    // The scale each group's layer is drawn at, as html.library 1.62
    // has it as the page is painted (`paint.rasterScales`); and where the
    // raster drawn on is drawn at one, or a fraction of a pixel along,
    // how the page's pixels land on it - the page's corner then at (0,
    // 0) of them (`ox`, `oy`).
    paint.rasterScales(items, @constCast(store), AllScale{});
    var zoom: ?effects.Zoom = null;
    var ox: i32 = 0;
    var oy: i32 = 0;
    var group_depth: usize = 0;
    var group_beyond: usize = 0;
    defer while (group_depth > 0) {
        group_depth -= 1;
        if (groups[group_depth].straight == null) groups[group_depth].raster.deinit();
    };
    // The 3D rendering contexts open, their planes on rasters of their
    // own, as DrawPage has them (`fx.Depth`).
    var planes3d = effects.Depth(Raster){ .memory = page_memory };
    defer {
        for (planes3d.planesFrom(0)) |*pl| if (pl.layer) |*l| l.deinit();
        planes3d.deinit();
    }
    var r = base;
    // The viewport scrolled to `view`: the page drawn moved up and to
    // the left by it, what is fixed to the viewport not.
    var shifts = paint.Shifts{ .viewport = .{ view[0], view[1], @as(i32, @intCast(base.width)) * unit, @as(i32, @intCast(base.height)) * unit } };
    for (items, 0..) |item_in, index| {
        if (shifts.take(&item_in)) continue;
        if (hidden > 0) {
            if (item_in.kind == .group) hidden += 1;
            if (item_in.kind == .ungroup) hidden -= 1;
            continue;
        }
        var item = item_in;
        const dx = shifts.x +| ox * unit -| view[0];
        const dy = shifts.y +| oy * unit -| view[1];
        item.x +|= dx;
        item.y +|= dy;
        // A column's baseline is a line across it.
        item.baseline +|= if (item.column != 0) dx else dy;
        item.tile.x +|= dx;
        item.tile.y +|= dy;
        // On a raster drawn at a scale, or a fraction along, as DrawPage
        // draws it there (html.library 1.62).
        if (zoom) |z| if (paint.draws(item.kind)) {
            drawZoomed(fonts, r, z, &item, &item_in, index, marks, &mark_at, store, &images);
            continue;
        };
        if (item.kind == .thumb) {
            // A bar's arrows and thumb, as DrawPage draws them.
            const Bar = struct {
                fn fill(raster: *Raster, x0: i32, y0: i32, x1: i32, y1: i32, colour: u32) void {
                    raster.fillRect(x0, y0, x1, y1, colour);
                }
            };
            paint.drawBar(&item_in, pixels(item.x), pixels(item.y), r, Bar.fill);
            continue;
        }
        var left = pixels(item.x);
        var top = pixels(item.y);
        var right = pixels(item.x +| item.width);
        var bottom = pixels(item.y +| item.height);
        // A clip's edges where they land on a raster drawn at a scale.
        if (zoom) |z| if (item.kind == .clip) {
            left = z.whole(0, left);
            top = z.whole(1, top);
            right = z.whole(0, right);
            bottom = z.whole(1, bottom);
        };
        switch (item.kind) {
            .rect => {
                const pieces = paint.piecesOf(store, &item_in);
                if (pieces.len == 0) {
                    r.fillRect(left, top, right, bottom, item.colour);
                    continue;
                }
                // A decoration's line in the pieces its text's ink leaves,
                // as DrawPage draws it (html.library 1.73).
                for (pieces) |piece| {
                    if (item.vertical)
                        r.fillRect(left, pixels(item.y +| piece[0]), right, pixels(item.y +| piece[1]), item.colour)
                    else
                        r.fillRect(pixels(item.x +| piece[0]), top, pixels(item.x +| piece[1]), bottom, item.colour);
                }
            },
            .text => {
                // Beyond the canvas: passed by, as DrawPage culls it - a
                // page as long as one may be ends where the places
                // saturate.
                const text_reach = @divTrunc(bottom -| top, 2) +| 1;
                if (right +| text_reach <= 0 or left -| text_reach >= @as(i32, @intCast(r.width)) or bottom +| text_reach <= 0 or top -| text_reach >= @as(i32, @intCast(r.height))) continue;
                drawTextItem(fonts, r, &item, index, marks, &mark_at, 1);
            },
            .stroke => drawStrokeItem(fonts, r, &item, index),
            .picture => {
                const handle = item.picture orelse continue;
                const shown = turnedPicture(handle, item.turn) orelse continue;
                // Cut off: what shows of it alone, as DrawPage draws it.
                if (cutOff(item.source)) {
                    r.tiled(shown, left, top, right, bottom, item.tile, item.smooth, item.source);
                    continue;
                }
                r.scaled(shown, left, top, right, bottom, item.smooth);
            },
            .film => {
                // The film's picture as it is now - its first, as
                // `film.zig` shows each film -, scaled as a picture is;
                // nothing where it has none.
                const handle = item.picture orelse continue;
                const shown: *const film.Film = @ptrCast(@alignCast(handle));
                if (shown.pictures == 0 or shown.rgba.len == 0) continue;
                const picture = pictures.Picture{ .width = shown.width, .height = shown.height, .rgba = shown.rgba };
                r.scaled(&picture, left, top, right, bottom, item.smooth);
            },
            .tiles => {
                const handle = item.picture orelse continue;
                r.tiled(turnedPicture(handle, item.turn) orelse continue, left, top, right, bottom, item.tile, item.smooth, item.source);
            },
            .clip => r.pushClip(left, top, right, bottom),
            .unclip => r.popClip(),
            .effect => {
                // As DrawPage draws it: on pens of its own as large as it
                // is within the clip, laid over what is there.
                const span = effects.Span{ @max(left, r.clip[0]), @max(top, r.clip[1]), @min(right, r.clip[2]), @min(bottom, r.clip[3]) };
                if (span[2] <= span[0] or span[3] <= span[1]) continue;
                var layer = Layer.init(span) orelse continue;
                defer layer.deinit();
                var direct: Direct = .{};
                effects.draw(&direct, layer.canvas(), layer.path(), store, &images, store.effects.items()[item.effect], @floatFromInt(span[0] - left), @floatFromInt(span[1] - top), layer.width, layer.height);
                layer.lay(r);
            },
            .group => {
                if (group_depth == most_groups) {
                    group_beyond += 1;
                    continue;
                }
                // Drawn on pens as large as what can show of it, as
                // DrawPage draws it.
                var grp = store.effects.items()[item.effect].group;
                // Doing nothing of its own, or moved by whole pixels alone
                // at the page's scale: what it holds drawn straight on
                // what it is in, that much along, as DrawPage draws it
                // (`fx.drawnStraight`, html.library 1.72).
                if (zoom == null) if (effects.drawnStraight(grp, store.backdrops)) |t| {
                    groups[group_depth] = .{ .raster = undefined, .under = r, .left = 0, .top = 0, .group = grp, .effect = item.effect, .source = undefined, .ox = ox, .oy = oy, .straight = r.depth };
                    group_depth += 1;
                    ox += t[0];
                    oy += t[1];
                    continue;
                };
                // Of a 3D rendering context: all it holds, unturned, laid
                // down with the context's planes at its end - a plane none
                // holds a group of its own, seen flat.
                var depth_of = store.spaceOf(grp);
                if (depth_of) |sp| if (!sp.root and !planes3d.any()) {
                    grp = effects.ownPlane(grp, sp);
                    depth_of = null;
                };
                // Where its corner lands on the raster it is drawn on -
                // which may be drawn at a scale -, and it as laid there.
                const seat = effects.seatOf(zoom, 0, 0, left, top);
                const laid = effects.laidOf(grp, seat.pre);
                const source = (if (depth_of != null) keptSourceOf(store, grp, left - ox, top - oy, base) else groupSourceOf(r, store, laid, seat.corner[0], seat.corner[1], left - ox, top - oy, base)) orelse {
                    hidden += 1;
                    continue;
                };
                // Its raster drawn at its scale where that is not too
                // large, else at the page's.
                var plan = effects.planOf(laid, grp.raster, source, grp.fixed);
                if (plan.r != 1 and plan.pixels() > 4096 * 4096) plan = effects.planOf(laid, 1, source, grp.fixed);
                const width: u32 = @intCast(plan.span[2] - plan.span[0]);
                const height: u32 = @intCast(plan.span[3] - plan.span[1]);
                if (@as(u64, width) * height > 4096 * 4096) {
                    group_beyond += 1;
                    continue;
                }
                var inner = Raster.init(width, height) catch {
                    group_beyond += 1;
                    continue;
                };
                @memset(inner.pens, 0);
                inner.clip = .{ 0, 0, @intCast(width), @intCast(height) };
                // What is under it filtered, the first it shows.
                if (effects.backdropSpan(grp)) |under| backdrop: {
                    // Past the clips it is in, as drawpage.zig reads it
                    // (html.library 1.74).
                    const b = effects.Span{ @max(0, left + under[0]), @max(0, top + under[1]), @min(@as(i32, @intCast(r.width)), left + under[2]), @min(@as(i32, @intCast(r.height)), top + under[3]) };
                    if (b[2] <= b[0] or b[3] <= b[1]) break :backdrop;
                    // Round it as far as the filter reads, mirrored.
                    const spread = effects.backdropReach(store, grp);
                    var copy = Layer.init(.{ b[0] - spread, b[1] - spread, b[2] + spread, b[3] + spread }) orelse break :backdrop;
                    defer copy.deinit();
                    const across: usize = @intCast(b[2] - b[0]);
                    // Past the groups it is in that only cut what they
                    // hold to a rounded box, as Chrome reads it
                    // (`fx.passesBackdrop`, html.library 1.74).
                    var low = group_depth;
                    while (low > 0) : (low -= 1) {
                        const o = &groups[low - 1];
                        if (o.straight != null) {
                            if (o.group.backdrop_root) break;
                            continue;
                        }
                        if (o.zoom != null or o.pre != null or o.at != null or o.scale != 1 or !effects.passesBackdrop(o.group)) break;
                    }
                    if (low < group_depth) {
                        var direct: Direct = .{};
                        // Where a pixel of `r` is on each raster down to
                        // the one the outermost is laid on.
                        var off = [2]i32{ 0, 0 };
                        var j = group_depth;
                        while (j > low) {
                            j -= 1;
                            if (groups[j].straight != null) continue;
                            off[0] += groups[j].left + groups[j].source[0];
                            off[1] += groups[j].top + groups[j].source[1];
                        }
                        const corner = [2]i32{ b[0] - spread, b[1] - spread };
                        const base_raster = groups[low].under;
                        effects.layUnder(&direct, copy.canvas(), copy.path(), base_raster.pens.ptr, base_raster.width, base_raster.height, base_raster.width * 4, @floatFromInt(-off[0] - corner[0]), @floatFromInt(-off[1] - corner[1]));
                        for (groups[low..group_depth]) |*o| {
                            if (o.straight != null) continue;
                            off[0] -= o.left + o.source[0];
                            off[1] -= o.top + o.source[1];
                            effects.layUnder(&direct, copy.canvas(), copy.path(), o.raster.pens.ptr, o.raster.width, o.raster.height, o.raster.width * 4, @floatFromInt(-off[0] - corner[0]), @floatFromInt(-off[1] - corner[1]));
                        }
                    } else for (0..@as(usize, @intCast(b[3] - b[1]))) |row| {
                        const from = (@as(usize, @intCast(b[1])) + row) * r.width + @as(usize, @intCast(b[0]));
                        const to = (row + @as(usize, @intCast(spread))) * copy.width + @as(usize, @intCast(spread));
                        @memcpy(copy.pens[to..][0..across], r.pens[from..][0..across]);
                    }
                    effects.mirrorEdges(copy.pens.ptr, copy.width, copy.height, copy.width * 4, .{ spread, spread, spread + @as(i32, @intCast(across)), b[3] - b[1] + spread });
                    var direct: Direct = .{};
                    effects.drawBackdrop(&direct, copy.canvas(), @ptrCast(inner.canvas), copy.path(), store, grp, copy.pens.ptr, copy.width, copy.height, copy.width * 4, @floatFromInt(b[0] - spread - left), @floatFromInt(b[1] - spread - top), @floatFromInt(source[0]), @floatFromInt(source[1]));
                }
                groups[group_depth] = .{ .raster = inner, .under = r, .left = seat.corner[0], .top = seat.corner[1], .group = grp, .effect = item.effect, .source = source, .ox = ox, .oy = oy, .zoom = zoom, .pre = seat.pre, .scale = plan.r, .at = if (plan.zoomed()) plan.at() else null };
                group_depth += 1;
                if (depth_of) |sp| planes3d.open(group_depth - 1, sp, left - ox, top - oy);
                r = &groups[group_depth - 1].raster;
                if (plan.zoomed()) {
                    zoom = .{ .r = plan.r, .a = .{ left - ox, top - oy }, .b = .{ plan.phase[0] - @as(f32, @floatFromInt(plan.span[0])), plan.phase[1] - @as(f32, @floatFromInt(plan.span[1])) } };
                    ox = 0;
                    oy = 0;
                } else {
                    zoom = null;
                    ox -= left + source[0];
                    oy -= top + source[1];
                }
            },
            .ungroup => {
                if (group_beyond > 0) {
                    group_beyond -= 1;
                    continue;
                }
                if (group_depth == 0) continue;
                group_depth -= 1;
                const g = &groups[group_depth];
                if (g.straight) |clips| {
                    while (r.depth > clips) r.popClip();
                    ox = g.ox;
                    oy = g.oy;
                    continue;
                }
                const in_depth = planes3d.isOpen(group_depth);
                defer if (!in_depth) g.raster.deinit();
                while (g.raster.depth > 0) g.raster.popClip();
                r = g.under;
                ox = g.ox;
                oy = g.oy;
                zoom = g.zoom;
                // A box of a 3D rendering context: kept, filtered, for
                // the context's end, where they are laid down in order.
                if (in_depth) {
                    filterRaster(store, g);
                    const inked = effects.inkedSpan(g.raster.pens.ptr, g.raster.width, g.raster.height, g.raster.width);
                    if (planes3d.close(g.raster, g.source, g.effect, inked)) |first| layDepth(&planes3d, first, r, store, g.left, g.top);
                    continue;
                }
                if (store.spaceOf(g.group)) |sp| g.group = effects.ownPlane(g.group, sp);
                // As it is laid on what it is in, its raster drawn at its
                // scale (html.library 1.62).
                g.group = effects.laidOf(g.group, g.pre);
                g.group.raster = g.scale;
                const pen_at = g.pensAt();
                // Its pixels laid down where they land within the clip,
                // as DrawPage lays them.
                const clip = effects.Span{ r.clip[0] - g.left, r.clip[1] - g.top, r.clip[2] - g.left, r.clip[3] - g.top };
                const source = g.source;
                const dest = effects.groupDestination(g.group, source, clip) orelse continue;
                var direct: Direct = .{};
                // Its filter first, run over its pixels where they are.
                if (g.group.filters[1] > 0) filtered: {
                    const made_canvas = module.Canvas.create(draw_memory, g.raster.width, g.raster.height) orelse break :filtered;
                    defer made_canvas.destroy();
                    made_canvas.setPens(g.raster.pens.ptr, g.raster.width * 4);
                    const made_path = module.Path.create(draw_memory) orelse break :filtered;
                    defer made_path.destroy();
                    effects.filterGroup(&direct, @ptrCast(made_canvas), @ptrCast(made_path), store, g.group, g.raster.pens.ptr, g.raster.width, g.raster.height, g.raster.width * 4, pen_at[0], pen_at[1]);
                }
                // Blended: drawn onto what is under it, in its place.
                if (g.group.blend != vector.BLEND_NORMAL) {
                    var passed = blendPassed(groups[0..group_depth], r, g, store, &images, dest);
                    defer if (passed) |*l| l.deinit();
                    var over = Over.init(r, .{ dest[0] + g.left, dest[1] + g.top, dest[2] + g.left, dest[3] + g.top }) orelse continue;
                    defer over.deinit();
                    effects.drawGroup(&direct, over.canvas(), over.path(), store, &images, g.raster.pens.ptr, g.raster.width, g.raster.height, g.raster.width * 4, pen_at[0], pen_at[1], g.group, @floatFromInt(dest[0]), @floatFromInt(dest[1]));
                    if (passed) |*l| layOpaque(r, l);
                    continue;
                }
                // Drawn at its scale, or a fraction along, and moved by
                // whole pixels as it was drawn: laid down from its raster
                // itself, as DrawPage lays it.
                if (g.pre != null or g.at != null) if (effects.laidWhole(g.group, pen_at[0], pen_at[1])) |k| {
                    if (layWhole(r, &g.raster, .{ dest[0] + g.left, dest[1] + g.top, dest[2] + g.left, dest[3] + g.top }, .{ dest[0] - k[0], dest[1] - k[1] })) continue;
                };
                var layer = Layer.init(.{ dest[0] + g.left, dest[1] + g.top, dest[2] + g.left, dest[3] + g.top }) orelse continue;
                defer layer.deinit();
                // The source: its raster's pens, from `source`'s corner.
                effects.drawGroup(&direct, layer.canvas(), layer.path(), store, &images, g.raster.pens.ptr, g.raster.width, g.raster.height, g.raster.width * 4, pen_at[0], pen_at[1], g.group, @floatFromInt(dest[0]), @floatFromInt(dest[1]));
                layer.lay(r);
            },
            .scroll, .fixed, .sticky, .unshift, .thumb => {},
        }
    }
}

/// A `text` item on a line - or a column's, or a MathML operator's
/// glyphs - drawn as DrawPage draws it; on a layer drawn at `zoom` (1.62)
/// its marks' runs as far along there. `item` is moved as it is drawn,
/// and in the face it is drawn in there.
fn drawTextItem(fonts: *Fonts, r: *Raster, item: *const paint.Item, index: usize, marks: [2][]const page_mod.Mark, mark_at: *[2]usize, zoom: f32) void {
    const handle = item.font orelse return;
    const left = pixels(item.x);
    const top = pixels(item.y);
    const right = pixels(item.x +| item.width);
    const bottom = pixels(item.y +| item.height);
    // A MathML operator's glyphs by their numbers, as
    // DrawPage draws them (html.library 1.53).
    if (item.glyphs.len > 0) {
        fonts.drawGlyphs(r, @ptrCast(@alignCast(handle)), item, zoom);
        return;
    }
    if (item.column != 0) {
        drawColumnItem(fonts, r, item, index, marks, mark_at, null, zoom);
        return;
    }
    // A run read from right to left from its right end; in
    // 64ths where text is set from advances in them, each
    // glyph on the whole pixel its place on the page rounds
    // to.
    const at_x = if (fonts.fractional) (if (item.rtl) item.x +| item.width else item.x) else (if (item.rtl) right else left) * unit;
    // The runs of it marked, as DrawPage draws them: in their
    // marks' ink alone, the rest in its own colour between
    // them, as far up and down as its glyphs reach.
    var spans: [16]page_mod.Mark = undefined;
    var count: usize = 0;
    for (marks, mark_at) |list, *at| {
        while (at.* < list.len and list[at.*].index < index) at.* += 1;
        while (at.* < list.len and list[at.*].index == index) : (at.* += 1) {
            if (count == spans.len) continue;
            spans[count] = scaledMark(list[at.*], zoom);
            count += 1;
        }
    }
    // Shaped with the text of its run beside it, and with the
    // zero width joiners its letters join the text beside it
    // with on another side, as DrawPage draws it (html.library
    // 1.57).
    const beside = aroundOf(@ptrCast(@alignCast(handle)), item);
    const joined = joinedOf(item, beside[0].len == 0, beside[1].len == 0) orelse item.text;
    defer if (joined.ptr != item.text.ptr) page_memory.free(u8, @constCast(joined));
    var whole_room: ?[]u8 = null;
    defer if (whole_room) |room| gpa.free(room);
    const was_around = around;
    defer around = was_around;
    const shown = if (beside[0].len == 0 and beside[1].len == 0) joined else shown: {
        const room = gpa.alloc(u8, beside[0].len + joined.len + beside[1].len) catch break :shown joined;
        whole_room = room;
        @memcpy(room[0..beside[0].len], beside[0]);
        @memcpy(room[beside[0].len..][0..joined.len], joined);
        @memcpy(room[beside[0].len + joined.len ..], beside[1]);
        around = .{ .whole = room, .from = beside[0].len, .to = beside[0].len + joined.len };
        break :shown room;
    };
    if (count == 0) {
        fonts.draw(r, @ptrCast(@alignCast(handle)), shown, at_x, pixels(item.baseline), item.colour, item.spacing, item.rtl, null);
        return;
    }
    const far = 1 << 28;
    var order: [16]u8 = undefined;
    for (0..count) |i| order[i] = @intCast(i);
    std.mem.sort(u8, order[0..count], spans[0..count], struct {
        fn less(all: []const page_mod.Mark, a: u8, b: u8) bool {
            return all[a].x0 < all[b].x0;
        }
    }.less);
    var from: i32 = -far;
    for (0..count + 1) |k| {
        const x0: i32 = if (k == count) far else pixels(item.x + spans[order[k]].x0);
        if (x0 > from) {
            r.pushClip(from, -far, x0, far);
            fonts.draw(r, @ptrCast(@alignCast(handle)), shown, at_x, pixels(item.baseline), item.colour, item.spacing, item.rtl, null);
            r.popClip();
        }
        if (k < count) from = @max(from, pixels(item.x + spans[order[k]].x1));
    }
    for (spans[0..count]) |m| {
        const x0 = pixels(item.x + m.x0);
        const x1 = pixels(item.x + m.x1);
        if (x1 <= x0) continue;
        r.fillRect(x0, top, x1, bottom, m.ground);
        r.pushClip(x0, -far, x1, far);
        fonts.draw(r, @ptrCast(@alignCast(handle)), shown, at_x, pixels(item.baseline), m.ink, item.spacing, item.rtl, null);
        r.popClip();
    }
}

/// A mark's run of a text item drawn on a layer at `zoom`, as DrawPage's
/// `scaledMark`.
fn scaledMark(m: page_mod.Mark, zoom: f32) page_mod.Mark {
    if (zoom == 1) return m;
    var out = m;
    out.x0 = @intFromFloat(std.math.clamp(@round(@as(f64, @floatFromInt(m.x0)) * zoom), -2147483647.0, 2147483647.0));
    out.x1 = @intFromFloat(std.math.clamp(@round(@as(f64, @floatFromInt(m.x1)) * zoom), -2147483647.0, 2147483647.0));
    return out;
}

/// A `stroke` item drawn as DrawPage draws it, `item` moved as it is
/// drawn and in the face it is drawn in.
fn drawStrokeItem(fonts: *Fonts, r: *Raster, item: *const paint.Item, index: usize) void {
    const handle = item.font orelse return;
    const left = pixels(item.x);
    const right = pixels(item.x +| item.width);
    if (item.column != 0) {
        var none = [2]usize{ 0, 0 };
        drawColumnItem(fonts, r, item, index, .{ &.{}, &.{} }, &none, item.stroke, 1);
        return;
    }
    const at_x = if (fonts.fractional) (if (item.rtl) item.x +| item.width else item.x) else (if (item.rtl) right else left) * unit;
    // Shaped as its fill is, as DrawPage strokes it
    // (html.library 1.57): with the text of its run beside
    // it, and the zero width joiners on another side.
    const beside = aroundOf(@ptrCast(@alignCast(handle)), item);
    const joined = joinedOf(item, beside[0].len == 0, beside[1].len == 0) orelse item.text;
    defer if (joined.ptr != item.text.ptr) page_memory.free(u8, @constCast(joined));
    var whole_room: ?[]u8 = null;
    defer if (whole_room) |room| gpa.free(room);
    const was_around = around;
    defer around = was_around;
    const shown = if (beside[0].len == 0 and beside[1].len == 0) joined else shown: {
        const room = gpa.alloc(u8, beside[0].len + joined.len + beside[1].len) catch break :shown joined;
        whole_room = room;
        @memcpy(room[0..beside[0].len], beside[0]);
        @memcpy(room[beside[0].len..][0..joined.len], joined);
        @memcpy(room[beside[0].len + joined.len ..], beside[1]);
        around = .{ .whole = room, .from = beside[0].len, .to = beside[0].len + joined.len };
        break :shown room;
    };
    fonts.draw(r, @ptrCast(@alignCast(handle)), shown, at_x, pixels(item.baseline), item.colour, item.spacing, item.rtl, item.stroke);
}

/// How deep groups are drawn in each other.
const most_groups = 16;

/// What of a group with its corner at `r`'s pixel (`left`, `top`) - the
/// page's (`page_left`, `page_top`) - can show within `r`'s clip, from
/// that corner - with what its filter draws in -, within the page and as
/// much again around it, as DrawPage has it.
fn groupSourceOf(r: *const Raster, store: *const effects.Store, g: effects.Group, left: i32, top: i32, page_left: i32, page_top: i32, page: *const Raster) ?effects.Span {
    const clip = effects.Span{ r.clip[0] - left, r.clip[1] - top, r.clip[2] - left, r.clip[3] - top };
    const w: i32 = @intCast(page.width);
    const h: i32 = @intCast(page.height);
    const room = effects.Span{ -w - page_left, -h - page_top, 2 * w - page_left, 2 * h - page_top };
    return effects.groupSource(g, clip, room, effects.filterReach(store, g));
}

/// All a group holds, unturned, as far round the page as a group is
/// drawn - a box of a 3D rendering context's, as DrawPage keeps it.
fn keptSourceOf(store: *const effects.Store, g: effects.Group, page_left: i32, page_top: i32, page: *const Raster) ?effects.Span {
    const w: i32 = @intCast(page.width);
    const h: i32 = @intCast(page.height);
    const room = effects.Span{ -w - page_left, -h - page_top, 2 * w - page_left, 2 * h - page_top };
    return effects.groupSource(g, .{ -(1 << 24), -(1 << 24), 1 << 24, 1 << 24 }, room, effects.filterReach(store, g));
}

/// A group that blends blended again past the groups open round it
/// (`open`) that only cut what they hold to a rounded box, as
/// drawpage.zig's `blendPassed` (html.library 1.76): what the outermost
/// is laid on with each one's raster over it, the group blended onto
/// that, to be put on `r` at each pixel that is opaque (`layOpaque`);
/// null where no group open passes it.
fn blendPassed(open: []Group, r: *Raster, g: *const Group, store: *const effects.Store, images: *Images, dest: effects.Span) ?Layer {
    var low = open.len;
    while (low > 0) : (low -= 1) {
        const o = &open[low - 1];
        if (o.straight != null) {
            if (o.group.backdrop_root) break;
            continue;
        }
        if (o.zoom != null or o.pre != null or o.at != null or o.scale != 1 or !effects.passesBackdrop(o.group)) break;
    }
    if (low == open.len) return null;
    const span = effects.Span{ dest[0] + g.left, dest[1] + g.top, dest[2] + g.left, dest[3] + g.top };
    if (span[0] < 0 or span[1] < 0 or span[2] > @as(i32, @intCast(r.width)) or span[3] > @as(i32, @intCast(r.height))) return null;
    var copy = Layer.init(span) orelse return null;
    var direct: Direct = .{};
    var off = [2]i32{ 0, 0 };
    for (open[low..]) |*o| {
        if (o.straight != null) continue;
        off[0] += o.left + o.source[0];
        off[1] += o.top + o.source[1];
    }
    const base_raster = open[low].under;
    effects.layUnder(&direct, copy.canvas(), copy.path(), base_raster.pens.ptr, base_raster.width, base_raster.height, base_raster.width * 4, @floatFromInt(-off[0] - span[0]), @floatFromInt(-off[1] - span[1]));
    for (open[low..]) |*o| {
        if (o.straight != null) continue;
        off[0] -= o.left + o.source[0];
        off[1] -= o.top + o.source[1];
        effects.layUnder(&direct, copy.canvas(), copy.path(), o.raster.pens.ptr, o.raster.width, o.raster.height, o.raster.width * 4, @floatFromInt(-off[0] - span[0]), @floatFromInt(-off[1] - span[1]));
    }
    const pen_at = g.pensAt();
    effects.drawGroup(&direct, copy.canvas(), copy.path(), store, images, g.raster.pens.ptr, g.raster.width, g.raster.height, g.raster.width * 4, pen_at[0], pen_at[1], g.group, @floatFromInt(dest[0]), @floatFromInt(dest[1]));
    return copy;
}

/// `copy`, made by `blendPassed`, put on `r` where it is opaque.
fn layOpaque(r: *Raster, copy: *const Layer) void {
    for (0..copy.height) |y| {
        const row = (@as(usize, @intCast(copy.span[1])) + y) * r.width + @as(usize, @intCast(copy.span[0]));
        for (0..copy.width) |x| {
            const pen = copy.pens[y * copy.width + x];
            if (pen >> 24 == 0xFF) r.pens[row + x] = pen;
        }
    }
}

/// A group being drawn: on `raster`, laid onto `under` when it ends,
/// its corner `under`'s pixel (`left`, `top`).
const Group = struct {
    raster: Raster,
    under: *Raster,
    left: i32,
    top: i32,
    group: effects.Group,
    effect: u32,
    /// What its raster holds, from its corner.
    source: effects.Span,
    /// Where the page's corner was on `under`.
    ox: i32,
    oy: i32,
    /// How the page's pixels landed on `under`, where that is drawn at a
    /// scale or a fraction along; what moves and scales it past its
    /// corner there, before its own transform; the scale its raster is
    /// drawn at, its pen (0, 0) at `at` of its pixels - `source`'s
    /// corner where null (html.library 1.62's DrawPage).
    zoom: ?effects.Zoom = null,
    pre: ?vector.Matrix = null,
    scale: f32 = 1,
    at: ?[2]f32 = null,
    /// Drawn straight on `under` (`fx.drawnStraight`): no raster, the
    /// clips `under` had open as it opened.
    straight: ?usize = null,

    fn pensAt(g: *const Group) [2]f32 {
        return g.at orelse .{ @floatFromInt(g.source[0]), @floatFromInt(g.source[1]) };
    }
};

/// `from`'s pens from (`at[0]`, `at[1]`) laid over `r`'s in `span` -
/// left, top, right, bottom -, each by its own coverage, as DrawPage
/// blends a layer's pixels as they are (`BlendPixelArray`); false where
/// they are not all in it.
fn layWhole(r: *Raster, from: *const Raster, span: effects.Span, at: [2]i32) bool {
    const w = span[2] - span[0];
    const h = span[3] - span[1];
    if (at[0] < 0 or at[1] < 0 or at[0] + w > @as(i32, @intCast(from.width)) or at[1] + h > @as(i32, @intCast(from.height))) return false;
    const x0 = @max(span[0], r.clip[0]);
    const y0 = @max(span[1], r.clip[1]);
    const x1 = @min(span[2], r.clip[2]);
    const y1 = @min(span[3], r.clip[3]);
    var y = y0;
    while (y < y1) : (y += 1) {
        var x = x0;
        while (x < x1) : (x += 1) {
            const sx: usize = @intCast(x - span[0] + at[0]);
            const sy: usize = @intCast(y - span[1] + at[1]);
            r.blend(@as(usize, @intCast(y)) * r.width + @as(usize, @intCast(x)), from.pens[sy * from.width + sx]);
        }
    }
    return true;
}

/// htmlcompare's faces, each of which is opened at any size: what
/// `paint.rasterScales` is told of them (`Fonts.zoomedFace` makes them as
/// they are drawn).
const AllScale = struct {
    pub fn scalable(_: AllScale, _: *const paint.Item) bool {
        return true;
    }
    pub fn need(_: AllScale, _: *const paint.Item, _: f32) bool {
        return true;
    }
};

/// An item that draws, on a raster drawn at a scale or a fraction of a
/// pixel along (`z`), as html.library 1.62's DrawPage draws it there
/// (`drawZoomed`): a box's edges on the page's whole pixels made that much
/// larger, the pixels its edges fall within covered by as much as they
/// hold; a picture in the box they make, rounded; a text from its point
/// as far along there, in its face at that size; an effect drawn that
/// much larger. `item` is `listed` moved as it is drawn - the page's
/// corner at (0, 0) of its pixels.
fn drawZoomed(fonts: *Fonts, r: *Raster, z: effects.Zoom, item: *const paint.Item, listed: *const paint.Item, index: usize, marks: [2][]const page_mod.Mark, mark_at: *[2]usize, store: *const effects.Store, images: *Images) void {
    const left = pixels(item.x);
    const top = pixels(item.y);
    const right = pixels(item.x +| item.width);
    const bottom = pixels(item.y +| item.height);
    const edges = [4]f32{ z.at(0, @floatFromInt(left)), z.at(1, @floatFromInt(top)), z.at(0, @floatFromInt(right)), z.at(1, @floatFromInt(bottom)) };
    const whole = [4]i32{ roundOf(edges[0]), roundOf(edges[1]), roundOf(edges[2]), roundOf(edges[3]) };
    switch (item.kind) {
        .rect => {
            const pieces = paint.piecesOf(store, listed);
            if (pieces.len == 0) return coverRect(r, edges, item.colour);
            for (pieces) |piece| {
                var at = edges;
                if (item.vertical) {
                    at[1] = z.at(1, @floatFromInt(pixels(item.y +| piece[0])));
                    at[3] = z.at(1, @floatFromInt(pixels(item.y +| piece[1])));
                } else {
                    at[0] = z.at(0, @floatFromInt(pixels(item.x +| piece[0])));
                    at[2] = z.at(0, @floatFromInt(pixels(item.x +| piece[1])));
                }
                coverRect(r, at, item.colour);
            }
        },
        .text, .stroke => {
            const handle = item.font orelse return;
            const face: *const Face = @ptrCast(@alignCast(handle));
            var zi = paint.zoomedItem(z, item);
            zi.font = @ptrCast(@constCast(fonts.zoomedFace(face, z.r)));
            if (item.kind == .text) return drawTextItem(fonts, r, &zi, index, marks, mark_at, z.r);
            drawStrokeItem(fonts, r, &zi, index);
        },
        .picture => {
            const handle = item.picture orelse return;
            const shown = turnedPicture(handle, item.turn) orelse return;
            if (cutOff(item.source)) {
                const zi = paint.zoomedItem(z, item);
                return r.tiled(shown, whole[0], whole[1], whole[2], whole[3], zi.tile, item.smooth, item.source);
            }
            r.scaled(shown, whole[0], whole[1], whole[2], whole[3], item.smooth);
        },
        .film => {
            const handle = item.picture orelse return;
            const shown: *const film.Film = @ptrCast(@alignCast(handle));
            if (shown.pictures == 0 or shown.rgba.len == 0) return;
            const picture = pictures.Picture{ .width = shown.width, .height = shown.height, .rgba = shown.rgba };
            r.scaled(&picture, whole[0], whole[1], whole[2], whole[3], item.smooth);
        },
        .tiles => {
            const handle = item.picture orelse return;
            const zi = paint.zoomedItem(z, item);
            r.tiled(turnedPicture(handle, item.turn) orelse return, whole[0], whole[1], whole[2], whole[3], zi.tile, item.smooth, item.source);
        },
        .thumb => {
            const Bar = struct {
                r: *Raster,
                z: effects.Zoom,
                left: i32,
                top: i32,
                fn fill(b: @This(), x0: i32, y0: i32, x1: i32, y1: i32, colour: u32) void {
                    if (x1 <= x0 or y1 <= y0) return;
                    coverRect(b.r, .{ b.z.at(0, @floatFromInt(b.left + x0)), b.z.at(1, @floatFromInt(b.top + y0)), b.z.at(0, @floatFromInt(b.left + x1)), b.z.at(1, @floatFromInt(b.top + y1)) }, colour);
                }
            };
            paint.drawBar(listed, 0, 0, Bar{ .r = r, .z = z, .left = left, .top = top }, Bar.fill);
        },
        .effect => {
            const span = effects.Span{ @max(floorOf(edges[0]), r.clip[0]), @max(floorOf(edges[1]), r.clip[1]), @min(ceilOf(edges[2]), r.clip[2]), @min(ceilOf(edges[3]), r.clip[3]) };
            if (span[2] <= span[0] or span[3] <= span[1]) return;
            var layer = Layer.init(span) orelse return;
            defer layer.deinit();
            var direct: Direct = .{};
            var zoomed = effects.Zoomed(*Direct){ .vb = &direct, .r = z.r };
            const across: u32 = @intFromFloat(@min(@ceil(@as(f32, @floatFromInt(layer.width)) / z.r) + 2, 1 << 24));
            const down: u32 = @intFromFloat(@min(@ceil(@as(f32, @floatFromInt(layer.height)) / z.r) + 2, 1 << 24));
            effects.draw(&zoomed, layer.canvas(), layer.path(), store, images, store.effects.items()[item.effect], (@as(f32, @floatFromInt(span[0])) - edges[0]) / z.r, (@as(f32, @floatFromInt(span[1])) - edges[1]) / z.r, across, down);
            layer.lay(r);
        },
        else => {},
    }
}

fn roundOf(v: f32) i32 {
    return @intFromFloat(std.math.clamp(@round(v), -(1 << 24), 1 << 24));
}

fn floorOf(v: f32) i32 {
    return @intFromFloat(std.math.clamp(@floor(v), -(1 << 24), 1 << 24));
}

fn ceilOf(v: f32) i32 {
    return @intFromFloat(std.math.clamp(@ceil(v), -(1 << 24), 1 << 24));
}

/// A box from (`at[0]`, `at[1]`) to (`at[2]`, `at[3]`) filled with
/// `colour`, the pixels its edges cross covered by as much as they hold
/// of each, as DrawPage's `coverRect` fills it.
fn coverRect(r: *Raster, at: [4]f32, colour: u32) void {
    if (colour >> 24 == 0) return;
    const x0 = @max(at[0], @as(f32, @floatFromInt(r.clip[0])));
    const y0 = @max(at[1], @as(f32, @floatFromInt(r.clip[1])));
    const x1 = @min(at[2], @as(f32, @floatFromInt(r.clip[2])));
    const y1 = @min(at[3], @as(f32, @floatFromInt(r.clip[3])));
    if (!(x1 > x0) or !(y1 > y0)) return;
    var across: [3]effects.Strip = undefined;
    var down: [3]effects.Strip = undefined;
    const na = effects.strips(x0, x1, &across);
    const nd = effects.strips(y0, y1, &down);
    const alpha: f32 = @floatFromInt(colour >> 24);
    for (down[0..nd]) |d| for (across[0..na]) |a| {
        const value: u32 = @intFromFloat(@min(@round(alpha * a.cover * d.cover), 255));
        if (value == 0) continue;
        r.fillRect(a.from, d.from, a.to, d.to, (colour & 0x00FF_FFFF) | value << 24);
    };
}

/// A group's filter run over its raster's pens.
fn filterRaster(store: *const effects.Store, g: *const Group) void {
    if (g.group.filters[1] == 0) return;
    var direct: Direct = .{};
    const made_canvas = module.Canvas.create(draw_memory, g.raster.width, g.raster.height) orelse return;
    defer made_canvas.destroy();
    made_canvas.setPens(g.raster.pens.ptr, g.raster.width * 4);
    const made_path = module.Path.create(draw_memory) orelse return;
    defer made_path.destroy();
    effects.filterGroup(&direct, @ptrCast(made_canvas), @ptrCast(made_path), store, g.group, g.raster.pens.ptr, g.raster.width, g.raster.height, g.raster.width * 4, @floatFromInt(g.source[0]), @floatFromInt(g.source[1]));
}

/// The planes of the 3D rendering context whose first is `first` laid
/// down in order onto `r`, the context's corner at its (`left`, `top`),
/// as DrawPage lays them; their rasters given back.
fn layDepth(d: *effects.Depth(Raster), first: usize, r: *Raster, store: *const effects.Store, left: i32, top: i32) void {
    defer {
        for (d.planesFrom(first)) |*pl| if (pl.layer) |*l| l.deinit();
        d.drop(first);
    }
    if (!d.arrange(first)) return;
    const within = effects.Span{ r.clip[0] - left, r.clip[1] - top, r.clip[2] - left, r.clip[3] - top };
    var direct: Direct = .{};
    for (0..d.pieceCount()) |n| {
        const piece = d.pieceAt(first, n, within) orelse continue;
        const pl = piece.plane;
        const from = pl.layer.?;
        const dest = piece.dest;
        var layer = Layer.init(.{ dest[0] + left, dest[1] + top, dest[2] + left, dest[3] + top }) orelse continue;
        defer layer.deinit();
        const g = store.effects.items()[pl.effect].group;
        const at = pl.drawn(from.pens.ptr, from.width);
        effects.drawPiece(&direct, layer.canvas(), layer.path(), at.pens, at.width, at.height, from.width * 4, at.x, at.y, g.opacity, pl.m.flat(), piece.points, piece.split, true, @floatFromInt(dest[0]), @floatFromInt(dest[1]));
        layer.lay(r);
    }
}

/// vector.library's calls onto its module, for html.library's effects.
const Direct = @import("vectordirect").Direct(draw_memory);

/// Pens of their own for an effect or a group laid down, clear at first,
/// over the page's pixels `span`: drawn on by vector's module, then laid
/// over a raster as graphics' `BlendPixelArray` lays them.
const Layer = struct {
    span: effects.Span,
    width: u32,
    height: u32,
    pens: []u32,
    made_canvas: *module.Canvas,
    made_path: *module.Path,

    fn init(span: effects.Span) ?Layer {
        const width: u32 = @intCast(span[2] - span[0]);
        const height: u32 = @intCast(span[3] - span[1]);
        const pens = gpa.alloc(u32, @as(usize, width) * height) catch return null;
        @memset(pens, 0);
        const made_canvas = module.Canvas.create(draw_memory, width, height) orelse {
            gpa.free(pens);
            return null;
        };
        made_canvas.setPens(pens.ptr, width * 4);
        const made_path = module.Path.create(draw_memory) orelse {
            made_canvas.destroy();
            gpa.free(pens);
            return null;
        };
        return .{ .span = span, .width = width, .height = height, .pens = pens, .made_canvas = made_canvas, .made_path = made_path };
    }

    fn deinit(l: *Layer) void {
        l.made_path.destroy();
        l.made_canvas.destroy();
        gpa.free(l.pens);
    }

    fn canvas(l: *Layer) *vector.Canvas {
        return @ptrCast(l.made_canvas);
    }

    fn path(l: *Layer) *vector.Path {
        return @ptrCast(l.made_path);
    }

    /// Its pens over `r`'s, each by its own coverage.
    fn lay(l: *Layer, r: *Raster) void {
        for (0..l.height) |y| {
            const ry: usize = @intCast(l.span[1] + @as(i32, @intCast(y)));
            for (0..l.width) |x| {
                const rx: usize = @intCast(l.span[0] + @as(i32, @intCast(x)));
                r.blend(ry * r.width + rx, l.pens[y * l.width + x]);
            }
        }
    }
};

/// The pictures drawn turned (`image-orientation: none`), each copy made
/// the first time it is drawn.
const TurnedCopy = struct { handle: *anyopaque, turn: u8, picture: pictures.Picture };
var turned_copies: std.ArrayList(TurnedCopy) = .empty;
/// The SVG files of the drawn pictures opened, by their handles: what
/// `openIn` draws them again from, as html.library keeps them.
const DrawnFile = struct { handle: *anyopaque, bytes: []u8, hit_boxes: bool = false, dark: bool = false, target: []u8 = &.{} };
var drawn_files: std.ArrayList(DrawnFile) = .empty;

/// The picture `handle` as an item draws it, turned by `turn`.
fn turnedPicture(handle: *anyopaque, turn: u8) ?*const pictures.Picture {
    const picture: *const pictures.Picture = @ptrCast(@alignCast(handle));
    if (turn <= 1) return picture;
    for (turned_copies.items) |*t| {
        if (t.handle == handle and t.turn == turn) return &t.picture;
    }
    const copy = pictures.turned(gpa, picture.*, turn) orelse return null;
    turned_copies.append(gpa, .{ .handle = handle, .turn = turn, .picture = copy }) catch {
        gpa.free(copy.rgba);
        return null;
    };
    return &turned_copies.items[turned_copies.items.len - 1].picture;
}

/// Pictures' pixels as pens, for vector's module (a mask's): made the
/// first time each is asked for.
const Images = struct {
    made: std.ArrayList(Made) = .empty,

    const Made = struct { handle: *anyopaque, turn: u8, pens: []u32, width: u32, height: u32 };

    fn deinit(i: *Images) void {
        for (i.made.items) |m| gpa.free(m.pens);
        i.made.deinit(gpa);
    }

    pub fn pixelsOf(i: *Images, handle: *anyopaque, turn: u8) ?effects.Image {
        for (i.made.items) |m| {
            if (m.handle == handle and m.turn == turn) return .{ .pens = m.pens.ptr, .width = m.width, .height = m.height, .bytes_per_row = m.width * 4 };
        }
        const picture = turnedPicture(handle, turn) orelse return null;
        if (picture.width == 0 or picture.height == 0) return null;
        const pens = gpa.alloc(u32, @as(usize, picture.width) * picture.height) catch return null;
        for (pens, 0..) |*pen, at| {
            const c = picture.rgba[at * 4 ..][0..4];
            pen.* = @as(u32, c[3]) << 24 | @as(u32, c[0]) << 16 | @as(u32, c[1]) << 8 | c[2];
        }
        i.made.append(gpa, .{ .handle = handle, .turn = turn, .pens = pens, .width = picture.width, .height = picture.height }) catch {
            gpa.free(pens);
            return null;
        };
        return .{ .pens = pens.ptr, .width = picture.width, .height = picture.height, .bytes_per_row = picture.width * 4 };
    }
};

/// A canvas over `span` of a raster's own pens, for what is drawn in
/// their place: a blend, a backdrop's filter.
const Over = struct {
    width: u32,
    height: u32,
    pens: [*]u32,
    made_canvas: *module.Canvas,
    made_path: *module.Path,

    fn init(r: *Raster, span: effects.Span) ?Over {
        if (span[2] <= span[0] or span[3] <= span[1]) return null;
        const width: u32 = @intCast(span[2] - span[0]);
        const height: u32 = @intCast(span[3] - span[1]);
        const pens = r.pens.ptr + @as(usize, @intCast(span[1])) * r.width + @as(usize, @intCast(span[0]));
        const made_canvas = module.Canvas.create(draw_memory, width, height) orelse return null;
        made_canvas.setPens(pens, r.width * 4);
        const made_path = module.Path.create(draw_memory) orelse {
            made_canvas.destroy();
            return null;
        };
        return .{ .width = width, .height = height, .pens = pens, .made_canvas = made_canvas, .made_path = made_path };
    }

    fn deinit(o: *Over) void {
        o.made_path.destroy();
        o.made_canvas.destroy();
    }

    fn canvas(o: *Over) *vector.Canvas {
        return @ptrCast(o.made_canvas);
    }

    fn path(o: *Over) *vector.Path {
        return @ptrCast(o.made_path);
    }
};

// --- what a page names ----------------------------------------------------------------

/// What the pages are read in.
const Context = struct {
    io: Io,
    /// The checkout.
    root: []const u8,
    fonts: Fonts = .{},
    /// unicode.library, which a page's layout asks (`unicodeOnHost`).
    unicode_base: *UnicodeBase,
    /// The page being drawn: its path from the top of the checkout.
    page: []const u8 = "/",
    width: u32 = view_width,
    height: u32 = view_height,
    /// Where the pictures of the tests go: --out.
    out: ?[]const u8 = null,
    time: i32 = default_time,
    /// `--boxes`: the boxes of a page drawn printed.
    boxes: bool = false,
    /// `--lines`: the lines of a page drawn printed, their text.
    lines: bool = false,
    /// `--act`: what is done to a page drawn first.
    act: ?[]const u8 = null,
    /// What SVG files named as pictures are drawn with, as svg.datatype
    /// draws them (`tools/svgdraw`): the fonts of --fonts.
    svg_sources: ?svgdraw.Sources = null,
    /// A picture's page being made (`drawForeign`): it reads only `data:`
    /// addresses, as a page's picture does.
    data_only: bool = false,
    /// `--hyphenation`: each of the sets of patterns there are
    /// (`sdk.locale.hyphenation.sets`), as locale.library reads it from
    /// LOCALE:Hyphenation; null for one not made. With none, no text is
    /// hyphenated by its language (`hyphens: auto`).
    hyphenation: ?[hyphenation.sets.len]?hyphenation.Patterns = null,

    /// The file at `path`, from the top of the checkout.
    fn read(ctx: *Context, path: []const u8) ?[]u8 {
        var room: [most_path * 2]u8 = undefined;
        const full = std.fmt.bufPrint(&room, "{s}{s}", .{ ctx.root, path }) catch return null;
        return Io.Dir.cwd().readFileAlloc(ctx.io, full, gpa, .limited(64 << 20)) catch null;
    }

    /// `address` read against `base` - itself read against the page's own
    /// address - as a path from the top of the checkout, into `into`;
    /// null for one that is not in it.
    fn locate(ctx: *Context, address: []const u8, base: ?[]const u8, into: []u8) ?[]const u8 {
        var based_room: [most_path]u8 = undefined;
        var dir = dirOf(ctx.page);
        if (base) |b| {
            if (locateIn(dir, b, &based_room)) |based| dir = dirOf(based);
        }
        return locateIn(dir, address, into);
    }

    fn fetcher(ctx: *Context) page_mod.Fetch {
        return .{ .context = ctx, .fetch = fetch, .release = release, .resolve = resolve };
    }

    fn fetch(context: *anyopaque, address: []const u8, base: ?[]const u8) ?[]const u8 {
        const ctx: *Context = @ptrCast(@alignCast(context));
        if (dataBytes(address)) |bytes| return bytes;
        if (ctx.data_only) return null;
        var room: [most_path]u8 = undefined;
        const path = ctx.locate(address, base, &room) orelse return null;
        return ctx.read(path);
    }

    fn release(_: *anyopaque, bytes: []const u8) void {
        gpa.free(bytes);
    }

    fn resolve(context: *anyopaque, address: []const u8, base: ?[]const u8, into: []u8) ?[:0]const u8 {
        const ctx: *Context = @ptrCast(@alignCast(context));
        if (into.len < 2) return null;
        const path = ctx.locate(address, base, into[0 .. into.len - 1]) orelse return null;
        into[path.len] = 0;
        return into[0..path.len :0];
    }

    /// Text hyphenated by its language as locale.library's `Hyphenate`
    /// hyphenates it, from the sets of `--hyphenation`; null without.
    fn hyphenationSeam(ctx: *Context) ?seam.Hyphenation {
        if (ctx.hyphenation == null) return null;
        return .{ .context = ctx, .vtable = &.{ .hyphenate = hyphenate } };
    }

    fn hyphenate(context: *anyopaque, language: []const u8, word: []const u8, points: []u8, before: u32, after: u32) u32 {
        const ctx: *Context = @ptrCast(@alignCast(context));
        const name = hyphenation.setOf(language) orelse return 0;
        const patterns = &(ctx.hyphenation.?[hyphenation.find(name) orelse return 0] orelse return 0);
        return patterns.hyphenate(word, points, before, after);
    }

    /// The sets of patterns made from hyph-utf8's files in `dir`
    /// (scripts/fetch-hyphenation.sh), as tools/hyphgen makes the disk's:
    /// each with its language's fewest letters, and its exceptions where
    /// it has a file of them.
    fn readHyphenation(ctx: *Context, arena: std.mem.Allocator, dir: []const u8) void {
        var made: [hyphenation.sets.len]?hyphenation.Patterns = @splat(null);
        for (hyphenation.sets, &made) |set, *into| {
            const pat = std.fmt.allocPrint(arena, "{s}/hyph-{s}.pat.txt", .{ dir, set.name }) catch fatal("no memory", .{});
            const patterns = Io.Dir.cwd().readFileAlloc(ctx.io, pat, arena, .limited(16 << 20)) catch fatal("{s}: not read", .{pat});
            var exceptions: []const u8 = "";
            if (set.exceptions) {
                const hyp = std.fmt.allocPrint(arena, "{s}/hyph-{s}.hyp.txt", .{ dir, set.name }) catch fatal("no memory", .{});
                exceptions = Io.Dir.cwd().readFileAlloc(ctx.io, hyp, arena, .limited(16 << 20)) catch fatal("{s}: not read", .{hyp});
            }
            const bytes = hyphenation.build(arena, patterns, exceptions, set.before, set.after) catch |e| fatal("{s}: {t}", .{ pat, e });
            into.* = hyphenation.Patterns.open(bytes) orelse fatal("{s}: not made", .{pat});
        }
        ctx.hyphenation = made;
    }

    fn pictureSeam(ctx: *Context) seam.Pictures {
        return .{ .context = ctx, .vtable = &.{ .open = openPicture, .close = closePicture, .openIn = openPictureIn, .alphaAt = pictureAlphaAt, .pixelAt = picturePixelAt } };
    }

    /// A picture's alpha at (`x`, `y`) of it shown `width` by `height`,
    /// in 64ths, as html.library's seam finds it.
    fn pictureAlphaAt(_: *anyopaque, handle: *anyopaque, width: i32, height: i32, x: i32, y: i32) u8 {
        const picture: *const pictures.Picture = @ptrCast(@alignCast(handle));
        if (width <= 0 or height <= 0 or x < 0 or y < 0 or x >= width or y >= height) return 0;
        if (picture.width == 0 or picture.height == 0) return 0;
        const px: u32 = @intCast(@divFloor(@as(i64, x) * picture.width, width));
        const py: u32 = @intCast(@divFloor(@as(i64, y) * picture.height, height));
        const at = @as(usize, @min(py, picture.height - 1)) * picture.width + @min(px, picture.width - 1);
        return picture.rgba[at * 4 + 3];
    }

    /// A picture's pixel at (`x`, `y`) of it shown `width` by `height`, in
    /// 64ths, as html.library's seam finds it: alpha, red, green, blue.
    fn picturePixelAt(_: *anyopaque, handle: *anyopaque, width: i32, height: i32, x: i32, y: i32) u32 {
        const picture: *const pictures.Picture = @ptrCast(@alignCast(handle));
        if (width <= 0 or height <= 0 or x < 0 or y < 0 or x >= width or y >= height) return 0;
        if (picture.width == 0 or picture.height == 0) return 0;
        const px: u32 = @intCast(@divFloor(@as(i64, x) * picture.width, width));
        const py: u32 = @intCast(@divFloor(@as(i64, y) * picture.height, height));
        const at = (@as(usize, @min(py, picture.height - 1)) * picture.width + @min(px, picture.width - 1)) * 4;
        const c = picture.rgba[at..][0..4];
        return @as(u32, c[3]) << 24 | @as(u32, c[0]) << 16 | @as(u32, c[1]) << 8 | c[2];
    }

    /// The paths boxes are moved along, measured by vector's module as
    /// vector.library measures them.
    fn pathSeam(ctx: *Context) seam.Paths {
        return .{ .context = ctx, .vtable = &.{ .measure = measurePath } };
    }

    fn measurePath(_: *anyopaque, data: []const u8, distance: f32, share: bool, closed: bool) ?seam.Paths.Place {
        var direct: Direct = .{};
        return seam.measureWith(&direct, data, distance, share, closed);
    }

    fn openPicture(context: *anyopaque, address: []const u8, base: ?[]const u8, size: *seam.Pictures.Size) ?*anyopaque {
        const ctx: *Context = @ptrCast(@alignCast(context));
        // The directory an SVG file's own pictures are found from.
        var directory: []const u8 = ctx.root;
        var dir_room: [most_path * 2]u8 = undefined;
        var path_room: [most_path]u8 = undefined;
        var path: ?[]const u8 = null;
        var bytes = dataBytes(address) orelse blk: {
            if (ctx.data_only) return null;
            path = ctx.locate(address, base, &path_room) orelse return null;
            directory = std.fmt.bufPrint(&dir_room, "{s}{s}", .{ ctx.root, dirOf(path.?) }) catch ctx.root;
            break :blk ctx.read(path.?) orelse return null;
        };
        defer gpa.free(bytes);
        // A frame's document's SVG picture: what it names in other files
        // copied in, as svg.datatype 1.28 does given html.library 1.79's
        // fetch hook (`Size.fetches`).
        if (size.fetches and path != null and std.mem.indexOf(u8, bytes[0..@min(bytes.len, 4096)], "<svg") != null) {
            if (externalOf(ctx, bytes, path.?)) |grown| {
                gpa.free(bytes);
                bytes = grown;
            }
        }
        // A PNG, GIF, JPEG or WebP, its size its natural one.
        if (pictures.read(gpa, bytes)) |picture| {
            const held = heldOf(picture) orelse return null;
            size.* = .{ .width = @as(i32, @intCast(picture.width)) * unit, .height = @as(i32, @intCast(picture.height)) * unit, .orientation = @intCast(picture.orientation) };
            return held;
        }
        // Else an SVG file as svg.datatype 1.10 makes a page's picture of
        // it: reading no file it names, its natural size and ratio its
        // own, drawn again at each size it is shown at.
        if (ctx.svg_sources == null) return null;
        const sources = &ctx.svg_sources.?;
        sources.directory = directory;
        sources.as_image = true;
        // An inline svg's file its graphics are found in: its texts as
        // their glyphs' cells (svg.datatype 1.21's `PDTA_HitBoxes`).
        const hit_boxes = size.hit_boxes;
        sources.hit_boxes = hit_boxes;
        defer sources.hit_boxes = false;
        // In a box whose used colour scheme is dark: drawn as in a dark
        // one (svg.datatype 1.26's `PDTA_Dark`).
        sources.dark = size.dark;
        defer sources.dark = false;
        // The element its address names after its `#` matches `:target`
        // (svg.datatype 1.28 given html.library 1.79's
        // `DTA_SourceAddress`).
        const target = pictureTarget(address);
        sources.target = target;
        defer sources.target = "";
        const natural = svgdraw.naturalOf(gpa, bytes) orelse return null;
        const held = heldOf(svgdraw.pictureOf(gpa, sources, bytes) orelse return null) orelse return null;
        const copy = gpa.dupe(u8, bytes) catch {
            closePicture(context, held);
            return null;
        };
        const target_copy = gpa.dupe(u8, target) catch {
            gpa.free(copy);
            closePicture(context, held);
            return null;
        };
        drawn_files.append(gpa, .{ .handle = held, .bytes = copy, .hit_boxes = hit_boxes, .dark = size.dark, .target = target_copy }) catch {
            gpa.free(copy);
            gpa.free(target_copy);
            closePicture(context, held);
            return null;
        };
        size.* = .{ .width = sixtyFourths(natural.width), .height = sixtyFourths(natural.height), .ratio = fixed16(natural.ratio), .drawn = true };
        return held;
    }

    /// `bytes` - the SVG file at `path` - with what they name in other
    /// files copied in (svg.datatype 1.28's `external`); null for none.
    fn externalOf(ctx: *Context, bytes: []const u8, path: []const u8) ?[]u8 {
        const ex = svgdraw.external;
        const Host = struct {
            fn resolve(context: *anyopaque, link: []const u8, from: []const u8, into: *[ex.most_address + 1]u8) ?usize {
                const c: *Context = @ptrCast(@alignCast(context));
                // As the page's fetch: another origin's file is read as a
                // path of the corpus, so it is refused as written.
                if (std.mem.indexOf(u8, link, "://") != null) return null;
                const got = c.locate(link, from, into[0..ex.most_address]) orelse return null;
                return got.len;
            }
            fn fetch(context: *anyopaque, at: [*:0]const u8) ?[]const u8 {
                const c: *Context = @ptrCast(@alignCast(context));
                return c.read(std.mem.span(at));
            }
            fn release(_: *anyopaque, b: []const u8) void {
                gpa.free(b);
            }
            fn alloc(_: *anyopaque, n: usize) ?[*]u8 {
                const m = gpa.alloc(u8, n + 8) catch return null;
                std.mem.writeInt(u64, m[0..8], n, .little);
                return m.ptr + 8;
            }
            fn free(_: *anyopaque, m: [*]u8) void {
                const start = m - 8;
                const n = std.mem.readInt(u64, start[0..8], .little);
                gpa.free(start[0 .. n + 8]);
            }
        };
        const e = gpa.create(ex.Expander) catch return null;
        defer gpa.destroy(e);
        e.* = .{ .host = .{ .context = ctx, .resolve = Host.resolve, .fetch = Host.fetch, .release = Host.release, .alloc = Host.alloc, .free = Host.free }, .source = path };
        const grown = ex.expand(e, bytes) orelse return null;
        defer Host.free(ctx, grown.ptr);
        return gpa.dupe(u8, grown) catch null;
    }

    /// A natural side in 64ths; 0 for none.
    fn sixtyFourths(side: ?f32) i32 {
        const v: f64 = side orelse return 0;
        return @intFromFloat(@round(@min(v, 1 << 20) * 64));
    }

    /// A natural ratio in 16.16 fixed point; 0 for none.
    fn fixed16(ratio: ?f32) u32 {
        const v: f64 = ratio orelse return 0;
        return @max(1, @as(u32, @intFromFloat(@min(v * 65536, 1 << 31))));
    }

    /// A drawn picture made again, drawn into a box `width` by `height`,
    /// in 64ths.
    /// The id a picture's address names after its `#`, as svg.datatype
    /// 1.28 reads it of `DTA_SourceAddress`; empty for none, and for a
    /// `data:` address.
    fn pictureTarget(address: []const u8) []const u8 {
        if (std.mem.startsWith(u8, address, "data:")) return "";
        const hash = std.mem.lastIndexOfScalar(u8, address, '#') orelse return "";
        return address[hash + 1 ..];
    }

    fn openPictureIn(context: *anyopaque, handle: *anyopaque, width: i32, height: i32) ?*anyopaque {
        const ctx: *Context = @ptrCast(@alignCast(context));
        if (ctx.svg_sources == null) return null;
        const sources = &ctx.svg_sources.?;
        for (drawn_files.items) |file| {
            if (file.handle != handle) continue;
            sources.as_image = true;
            sources.hit_boxes = file.hit_boxes;
            defer sources.hit_boxes = false;
            sources.dark = file.dark;
            defer sources.dark = false;
            sources.target = file.target;
            defer sources.target = "";
            const box = [2]f32{ @as(f32, @floatFromInt(width)) / unit, @as(f32, @floatFromInt(height)) / unit };
            return heldOf(svgdraw.pictureIn(gpa, sources, file.bytes, box) orelse return null);
        }
        return null;
    }

    /// What draws an SVG picture whose `foreignObject` holds something,
    /// as svg.datatype 1.18 has html.library draw it (`drawForeign`).
    fn foreignHook(ctx: *Context) svgdraw.Foreign {
        return .{ .context = ctx, .draw = drawForeign };
    }

    /// `text`, an SVG file, drawn as svg.datatype 1.18 has html.library
    /// draw one whose `foreignObject` holds something: read as XML, its
    /// root `svg` made `width` by `height` - `view` its `viewBox` where it
    /// has none, stretched to them -, its links taken off, laid out as a page of that size
    /// reading only `data:` addresses, in the standard's look, and drawn
    /// over nothing; R, G, B, A straight, or null where it is not.
    fn drawForeign(context: *anyopaque, into: std.mem.Allocator, text: []const u8, width: u32, height: u32, view: ?vector.Rect) ?[]u8 {
        const ctx: *Context = @ptrCast(@alignCast(context));
        const parsed = parse.parse(page_memory, text, .{ .xml = true }) catch return null;
        const doc = parsed.doc;
        defer doc.destroy();
        const root = doc.public.root orelse return null;
        if (root.space != tree.NS_SVG or !mem.eql(u8, tree.nameOf(root), "svg")) return null;
        if (!html.dom.setAttribute(doc, root, "width", "100%") or !html.dom.setAttribute(doc, root, "height", "100%")) return null;
        if (view) |v| {
            var room: [96]u8 = undefined;
            const box = svgdraw.foreign.viewBoxText(v.x, v.y, v.width, v.height, &room) orelse return null;
            if (!html.dom.setAttribute(doc, root, "viewBox", box)) return null;
            // Stretched to the page, as svg.datatype 1.19 has it.
            if (!html.dom.setAttribute(doc, root, "preserveAspectRatio", "none")) return null;
        }
        if (!svgdraw.foreign.unlink(root, doc, unlinkOne)) return null;
        // What the page it is a picture of was reading, kept: the picture's
        // page reads only `data:` addresses, its own pictures from the top.
        const was_data_only = ctx.data_only;
        ctx.data_only = true;
        defer ctx.data_only = was_data_only;
        const sources = &ctx.svg_sources.?;
        const was_directory = sources.directory;
        const was_image = sources.as_image;
        defer {
            sources.directory = was_directory;
            sources.as_image = was_image;
        }
        var styler = Styler{};
        const page = page_mod.Page.create(page_memory, &doc.public, .{
            .styler = styler.styler(),
            .fonts = ctx.fonts.fonts(),
            .unicode_base = ctx.unicode_base,
            .settings = .{ .font_hook = &ctx.fonts.hook, .workers = styling_workers },
            .fetch = ctx.fetcher(),
            .pictures = ctx.pictureSeam(),
            .paths = ctx.pathSeam(),
            .hyphenation = ctx.hyphenationSeam(),
        }) catch return null;
        defer page.destroy();
        const outer = ctx.fonts.page;
        const outer_generation = ctx.fonts.generation;
        ctx.fonts.enter(page);
        defer ctx.fonts.back(outer, outer_generation);
        page.layOut(width, height) catch return null;
        var r = Raster.init(width, height) catch return null;
        defer r.deinit();
        @memset(r.pens, 0);
        drawList(&r, &ctx.fonts, page.display.items(), &page.fx, page.view, .{ page.target_marks.items(), page.marks.items() });
        const rgba = into.alloc(u8, r.pens.len * 4) catch return null;
        for (r.pens, 0..) |p, at| rgba[at * 4 ..][0..4].* = .{ @truncate(p >> 16), @truncate(p >> 8), @truncate(p), @truncate(p >> 24) };
        return rgba;
    }

    fn unlinkOne(doc: *tree.Doc, element: *Node, name: [*:0]const u8, value: ?[*:0]const u8) bool {
        if (value) |v| return html.dom.setAttribute(doc, element, mem.span(name), mem.span(v));
        html.dom.removeAttribute(element, mem.span(name));
        return true;
    }

    /// A picture read kept where a page's picture is; null for one of no
    /// pixels.
    fn heldOf(picture: pictures.Picture) ?*pictures.Picture {
        if (picture.width == 0 or picture.height == 0) {
            gpa.free(picture.rgba);
            return null;
        }
        const held = gpa.create(pictures.Picture) catch {
            gpa.free(picture.rgba);
            return null;
        };
        held.* = picture;
        return held;
    }

    fn closePicture(_: *anyopaque, handle: *anyopaque) void {
        const held: *pictures.Picture = @ptrCast(@alignCast(handle));
        var i: usize = 0;
        while (i < turned_copies.items.len) {
            const t = turned_copies.items[i];
            if (t.handle != handle) {
                i += 1;
                continue;
            }
            gpa.free(t.picture.rgba);
            _ = turned_copies.swapRemove(i);
        }
        for (drawn_files.items, 0..) |file, at| {
            if (file.handle != handle) continue;
            gpa.free(file.bytes);
            gpa.free(file.target);
            _ = drawn_files.swapRemove(at);
            break;
        }
        gpa.free(held.rgba);
        gpa.destroy(held);
    }

    /// The films and sounds a page's `<video>` and `<audio>` name, read
    /// from the checkout as its pictures are and made as `film.zig`
    /// makes them: a WebM standing at its first picture.
    fn mediaSeam(ctx: *Context) seam.Media {
        return .{ .context = ctx, .vtable = &.{ .open = openFilm, .close = closeFilm, .state = filmState, .play = playFilm, .seek = seekFilm, .volume = filmVolume, .repeat = repeatFilm } };
    }

    fn openFilm(context: *anyopaque, address: []const u8, base: ?[]const u8, info: *seam.Media.Info) ?*anyopaque {
        const ctx: *Context = @ptrCast(@alignCast(context));
        const bytes = dataBytes(address) orelse blk: {
            var room: [most_path]u8 = undefined;
            const path = ctx.locate(address, base, &room) orelse return null;
            break :blk ctx.read(path) orelse return null;
        };
        defer gpa.free(bytes);
        const made = film.Film.open(gpa, bytes) orelse return null;
        info.* = .{
            .width = @as(i32, @intCast(made.natural_width)) * unit,
            .height = @as(i32, @intCast(made.natural_height)) * unit,
            .duration = made.duration,
            .sound = made.sound,
            .rate = made.rate,
        };
        return made;
    }

    fn filmOf(handle: *anyopaque) *film.Film {
        return @ptrCast(@alignCast(handle));
    }

    fn closeFilm(_: *anyopaque, handle: *anyopaque) void {
        filmOf(handle).close(gpa);
    }

    fn filmState(_: *anyopaque, handle: *anyopaque, state: *seam.Media.State) void {
        const f = filmOf(handle);
        state.* = .{ .time = f.time, .playing = f.playing, .ended = false, .pictures = f.pictures };
    }

    fn playFilm(_: *anyopaque, handle: *anyopaque, on: bool) void {
        filmOf(handle).playing = on;
    }

    fn seekFilm(_: *anyopaque, handle: *anyopaque, seconds: f64) void {
        filmOf(handle).seek(seconds);
    }

    fn filmVolume(_: *anyopaque, handle: *anyopaque, volume: f32) void {
        filmOf(handle).volume = volume;
    }

    fn repeatFilm(_: *anyopaque, handle: *anyopaque, on: bool) void {
        filmOf(handle).repeat = on;
    }
};

/// The directory of a path, with its slash.
fn dirOf(path: []const u8) []const u8 {
    const slash = mem.lastIndexOfScalar(u8, path, '/') orelse return "/";
    return path[0 .. slash + 1];
}

/// `written` read against the directory `dir`, both from the top of the
/// checkout, into `into`: an address with a scheme only when it is
/// http's, its host left out; the query and the fragment left out.
fn locateIn(dir: []const u8, written: []const u8, into: []u8) ?[]const u8 {
    var address = mem.trim(u8, written, " \t\n\r\x0C");
    if (mem.indexOfAny(u8, address, "?#")) |cut| address = address[0..cut];
    if (address.len == 0) return null;
    var joined: [most_path]u8 = undefined;
    const path = if (schemeEnd(address)) |colon| blk: {
        const scheme = address[0..colon];
        if (!ascii.eqlIgnoreCase(scheme, "http") and !ascii.eqlIgnoreCase(scheme, "https")) return null;
        break :blk afterHost(address[colon + 1 ..]) orelse return null;
    } else if (mem.startsWith(u8, address, "//"))
        afterHost(address) orelse return null
    else if (address[0] == '/')
        address
    else blk: {
        if (dir.len + address.len > joined.len) return null;
        @memcpy(joined[0..dir.len], dir);
        @memcpy(joined[dir.len..][0..address.len], address);
        break :blk joined[0 .. dir.len + address.len];
    };
    return normalized(path, into);
}

/// Where the path starts in `//host/path`.
fn afterHost(rest: []const u8) ?[]const u8 {
    if (!mem.startsWith(u8, rest, "//")) return null;
    const slash = mem.indexOfScalar(u8, rest[2..], '/') orelse return null;
    return rest[2 + slash ..];
}

/// Where an address's scheme ends, at its colon.
fn schemeEnd(address: []const u8) ?usize {
    if (address.len == 0 or !ascii.isAlphabetic(address[0])) return null;
    for (address[1..], 1..) |c, i| {
        if (c == ':') return i;
        if (!ascii.isAlphanumeric(c) and c != '+' and c != '-' and c != '.') return null;
    }
    return null;
}

/// `path` with its `.` and `..` taken out - none above the top - and its
/// `%XX` decoded, into `into`.
fn normalized(path: []const u8, into: []u8) ?[]const u8 {
    var n: usize = 0;
    var parts = mem.tokenizeAny(u8, path, "/\\");
    const directory = path.len > 0 and (path[path.len - 1] == '/' or path[path.len - 1] == '\\');
    var part_room: [most_path]u8 = undefined;
    while (parts.next()) |written| {
        const part = percentDecoded(written, &part_room) orelse return null;
        if (mem.eql(u8, part, ".")) continue;
        if (mem.eql(u8, part, "..")) {
            n = mem.lastIndexOfScalar(u8, into[0..n], '/') orelse 0;
            continue;
        }
        if (n + 1 + part.len > into.len) return null;
        into[n] = '/';
        @memcpy(into[n + 1 ..][0..part.len], part);
        n += 1 + part.len;
    }
    if (n == 0 or directory) {
        if (n + 1 > into.len) return null;
        into[n] = '/';
        n += 1;
    }
    return into[0..n];
}

fn percentDecoded(text: []const u8, into: []u8) ?[]const u8 {
    var n: usize = 0;
    var i: usize = 0;
    while (i < text.len) : (n += 1) {
        if (n >= into.len) return null;
        if (text[i] == '%' and i + 2 < text.len) {
            if (std.fmt.parseInt(u8, text[i + 1 .. i + 3], 16)) |byte| {
                into[n] = byte;
                i += 3;
                continue;
            } else |_| {}
        }
        into[n] = text[i];
        i += 1;
    }
    return into[0..n];
}

/// A `data:` address's bytes, decoded as html.library decodes them
/// (`html.data`); null for another address.
fn dataBytes(address: []const u8) ?[]u8 {
    const room = html.data.room(address) orelse return null;
    const into = gpa.alloc(u8, @max(room, 1)) catch return null;
    defer gpa.free(into);
    const bytes = html.data.decode(address, into) orelse return null;
    return gpa.dupe(u8, bytes) catch null;
}

// --- a page drawn ---------------------------------------------------------------------

/// An SVG document (`.svg`, since round 41) is read as XML too, its root
/// `svg` laid out and drawn as html.library draws a page's root.
fn isXml(path: []const u8) bool {
    return mem.endsWith(u8, path, ".xht") or mem.endsWith(u8, path, ".xhtml") or mem.endsWith(u8, path, ".xml") or mem.endsWith(u8, path, ".svg");
}

fn isPage(path: []const u8) bool {
    return isXml(path) or mem.endsWith(u8, path, ".html") or mem.endsWith(u8, path, ".htm");
}

/// `doc`, the page at `path`, laid out and drawn into `r`.
fn drawDoc(ctx: *Context, doc: *tree.Doc, path: []const u8, r: *Raster) !void {
    ctx.page = path;
    var styler = Styler{};
    const page = try page_mod.Page.create(page_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = ctx.fonts.fonts(),
        .unicode_base = ctx.unicode_base,
        .settings = .{ .font_hook = &ctx.fonts.hook, .workers = styling_workers },
        .fetch = ctx.fetcher(),
        .pictures = ctx.pictureSeam(),
        .media = ctx.mediaSeam(),
        .paths = ctx.pathSeam(),
        .hyphenation = ctx.hyphenationSeam(),
    });
    defer page.destroy();
    ctx.fonts.enter(page);
    defer ctx.fonts.enter(null);
    // Laid out as Chrome lays out its top page: less the viewport's bars
    // where its `overflow` scrolls (r41's review).
    const laid = try page_mod.nested.layOutTop(page, r.width, r.height);
    try marksOf(doc).scrolls.apply(doc, page);
    // A WebVTT reftest's track shown, its film paused where its scripts
    // take the picture.
    try marksOf(doc).media.apply(doc, page);
    // Animations on scroll or view timelines the scrolls moved shown
    // where they are now, boxes placed by anchors where those went, as
    // `LayoutPage` shows them.
    if (page.timelines_moved or page.stale) try page.layOutAsked(laid.size[0], laid.size[1]);
    if (ctx.act) |list| try act(doc, page, list);
    @memset(r.pens, 0xFFFFFFFF);
    drawList(r, &ctx.fonts, page.display.items(), &page.fx, page.view, .{ page.target_marks.items(), page.marks.items() });
    drawViewportBars(r, page, laid);
    if (ctx.boxes) {
        if (page.root) |root| dumpBox(root, root.x, root.y, 0);
    }
    if (ctx.lines) {
        if (page.root) |root| dumpLines(root);
    }
}

/// The viewport's bars of a page laid out by itself (`laid`), drawn at
/// the raster's right and bottom as a frame's are drawn in its holder
/// (`paint.barsOf`): its root's colours, its parts' styles where it has
/// them, the corner where they meet; the thumb where the page is
/// scrolled to. Chrome's screenshots have them.
fn drawViewportBars(r: *Raster, page: *const page_mod.Page, laid: page_mod.nested.Bars) void {
    if (!laid.bars[0] and !laid.bars[1]) return;
    const root = page.root orelse return;
    const bar_v: i32 = if (laid.bars[1]) @as(i32, @intCast(laid.thick[0])) * unit else 0;
    const bar_h: i32 = if (laid.bars[0]) @as(i32, @intCast(laid.thick[1])) * unit else 0;
    if (bar_v == 0 and bar_h == 0) return;
    var scroll = html.page_box.Scroll{
        .x = page.view[0],
        .y = page.view[1],
        .width = page.width,
        .height = page.height,
        .bar_v = bar_v,
        .bar_h = bar_h,
        .along_x = laid.bars[0],
        .along_y = laid.bars[1],
    };
    // A box the viewport's size in the root's style, as a frame's
    // holder takes its page's root's.
    const holder = html.page_box.Box{
        .kind = .block,
        .style = root.style,
        .width = @as(i32, @intCast(r.width)) * unit,
        .height = @as(i32, @intCast(r.height)) * unit,
        .scroll = &scroll,
        .custom_bars = root.custom_bars,
    };
    const colours = paint.barColours(&holder, false);
    const places = paint.barPlaces(&holder);
    const Bar = struct {
        fn fill(raster: *Raster, x0: i32, y0: i32, x1: i32, y1: i32, colour: u32) void {
            raster.fillRect(x0, y0, x1, y1, colour);
        }
    };
    // The canvas's background under them, as Chrome paints the root's
    // across the whole viewport - what bars not opaque show: each row's
    // last pixel carried across the vertical bar, each column's down the
    // horizontal one.
    const w: usize = r.width;
    const h_px: usize = r.height;
    const inner_w: usize = @min(w, laid.size[0]);
    const inner_h: usize = @min(h_px, laid.size[1]);
    if (inner_w > 0 and inner_w < w) for (0..h_px) |y| {
        const c = r.pens[y * w + inner_w - 1];
        for (inner_w..w) |x| r.pens[y * w + x] = c;
    };
    if (inner_h > 0 and inner_h < h_px) for (inner_h..h_px) |y| {
        @memcpy(r.pens[y * w ..][0..w], r.pens[(inner_h - 1) * w ..][0..w]);
    };
    const custom = holder.custom_bars != null;
    if (places.v) |v| {
        if (!custom) r.fillRect(pixels(v.x), pixels(v.y), pixels(v.x +| v.width), pixels(v.y +| v.height), colours.track);
        const item = paint.Item{ .kind = .thumb, .box = &holder, .x = v.x, .y = v.y, .width = v.width, .height = v.height, .colour = colours.thumb, .vertical = true };
        paint.drawBar(&item, pixels(v.x), pixels(v.y), r, Bar.fill);
    }
    if (places.h) |h| {
        if (!custom) r.fillRect(pixels(h.x), pixels(h.y), pixels(h.x +| h.width), pixels(h.y +| h.height), colours.track);
        const item = paint.Item{ .kind = .thumb, .box = &holder, .x = h.x, .y = h.y, .width = h.width, .height = h.height, .colour = colours.thumb };
        paint.drawBar(&item, pixels(h.x), pixels(h.y), r, Bar.fill);
    }
    if (places.corner) |c| {
        const colour = if (holder.custom_bars) |k| html.page_custom_bars.cornerColour(k, false) else colours.track;
        r.fillRect(pixels(c.x), pixels(c.y), pixels(c.x +| c.width), pixels(c.y +| c.height), colour);
    }
}

/// `--lines`: the lines of each box laid out in lines under `b`, a line
/// each - the `id` of the nearest element over it that has one, and
/// the line's text, a `-` after it where it ends with a hyphen.
fn dumpLines(b: *const html.page_box.Box) void {
    if (b.lines) |ls| {
        var id: []const u8 = "";
        var at: ?*const html.page_box.Box = b;
        find: while (at) |a| : (at = a.parent) {
            var node = a.node;
            while (node) |n| : (node = n.parent) {
                if (n.kind != tree.ELEMENT) continue;
                if (tree.attributeValue(n, "id")) |value| {
                    id = value;
                    break :find;
                }
            }
        }
        for (ls.lines) |line| {
            std.debug.print("{s}\t", .{id});
            for (ls.fragments[line.first..][0..line.count]) |f| {
                if (f.kind != .text) continue;
                if (f.hyphen) std.debug.print("-", .{}) else std.debug.print("{s}", .{ls.text[f.start..f.end]});
            }
            std.debug.print("\n", .{});
        }
    }
    if (b.kind == .text) return;
    var c = b.first;
    while (c) |k| : (c = k.next) dumpLines(k);
}

/// `--act`'s steps done to a page.
fn act(doc: *tree.Doc, page: *page_mod.Page, list: []const u8) !void {
    const api = sdk.html;
    var steps = mem.splitScalar(u8, list, ',');
    while (steps.next()) |step| {
        const eq = mem.indexOfScalar(u8, step, '=') orelse fatal("--act: {s}: no =", .{step});
        const what = step[0..eq];
        const value = step[eq + 1 ..];
        if (mem.eql(u8, what, "press")) {
            const node = tree.findId(doc.public.node, value) orelse fatal("--act: no #{s}", .{value});
            const r = page.nodeBox(node) orelse fatal("--act: #{s} has no box", .{value});
            _ = try page.activate(node, r.x + @divTrunc(r.width, 2), r.y + @divTrunc(r.height, 2));
        } else if (mem.eql(u8, what, "type")) {
            const view = std.unicode.Utf8View.init(value) catch fatal("--act: {s}: not UTF-8", .{value});
            var it = view.iterator();
            while (it.nextCodepoint()) |c| _ = try page.key(c);
        } else if (mem.eql(u8, what, "key")) {
            var name = value;
            var k: u32 = 0;
            if (mem.startsWith(u8, name, "shift-")) {
                k |= api.HTMLKEYF_SHIFT;
                name = name["shift-".len..];
            }
            const keys = [_]struct { []const u8, u32 }{
                .{ "tab", api.HTMLKEY_TAB },             .{ "enter", api.HTMLKEY_ENTER },   .{ "escape", api.HTMLKEY_ESCAPE },
                .{ "backspace", api.HTMLKEY_BACKSPACE }, .{ "delete", api.HTMLKEY_DELETE }, .{ "left", api.HTMLKEY_LEFT },
                .{ "right", api.HTMLKEY_RIGHT },         .{ "up", api.HTMLKEY_UP },         .{ "down", api.HTMLKEY_DOWN },
                .{ "home", api.HTMLKEY_HOME },           .{ "end", api.HTMLKEY_END },       .{ "space", ' ' },
            };
            const code = for (keys) |one| {
                if (mem.eql(u8, name, one[0])) break one[1];
            } else fatal("--act: no key {s}", .{name});
            k |= code;
            _ = try page.key(k);
        } else if (mem.eql(u8, what, "hit")) {
            const colon = mem.indexOfScalar(u8, value, ':') orelse fatal("--act: hit={s}: no :", .{value});
            const x = std.fmt.parseInt(i32, value[0..colon], 10) catch fatal("--act: hit={s}", .{value});
            const y = std.fmt.parseInt(i32, value[colon + 1 ..], 10) catch fatal("--act: hit={s}", .{value});
            const got = page.hit(x * 64, y * 64);
            const found = if (got) |h| h.node else null;
            var name_buf: [32]u8 = undefined;
            const name = if (found) |n| tree.attributeValue(n, "id") orelse std.ascii.upperString(&name_buf, tree.nameOf(n)[0..@min(32, tree.nameOf(n).len)]) else "none";
            // The place in the text found too: its text's start, and the
            // offset in it.
            const place = if (got) |h| h.place else sdk.html.Place{};
            const text: []const u8 = if (place.node) |n| (if (n.kind == tree.TEXT) (if (n.text) |t| mem.span(t) else "") else "") else "";
            std.debug.print("hit {s} {s} \"{s}\"@{d}\n", .{ value, name, text[0..@min(8, text.len)], place.offset });
        } else fatal("--act: {s}: not press, type, key or hit", .{what});
    }
}

/// A box and those in it, a line each, its place on the page in pixels:
/// `--boxes`.
fn dumpBox(b: *const html.page_box.Box, x: i32, y: i32, depth: usize) void {
    var name: []const u8 = "";
    if (b.node) |n| {
        if (n.kind == tree.ELEMENT) name = tree.nameOf(n);
    }
    const px = struct {
        fn of(v: i32) f64 {
            return @as(f64, @floatFromInt(v)) / 64;
        }
    }.of;
    std.debug.print("{[pad]s}{[kind]s}{[part]s} {[name]s}{[anon]s} {[x]d:.2},{[y]d:.2} {[w]d:.2}x{[h]d:.2}", .{
        .pad = ("                                                                ")[0..@min(64, depth * 2)],
        .kind = @tagName(b.kind),
        .part = if (b.part == .none) "" else @tagName(b.part),
        .name = name,
        .anon = if (b.flags.anonymous) " anon" else "",
        .x = px(x),
        .y = px(y),
        .w = px(b.width),
        .h = px(b.height),
    });
    if (b.kind == .text) std.debug.print(" \"{s}\"", .{b.text[b.text_from..@min(b.text.len, b.text_from + 30)]});
    if (b.lines) |ls| std.debug.print(" lines={d}", .{ls.lines.len});
    std.debug.print("\n", .{});
    if (b.kind == .text) return;
    var c = b.first;
    while (c) |k| : (c = k.next) {
        if (k.kind == .block or k.kind == .inline_block) dumpBox(k, x + k.x, y + k.y, depth + 1) else dumpBox(k, x, y, depth + 1);
    }
}

/// What a page says of itself as a test.
const Marks = struct {
    matches: [8][]const u8 = undefined,
    match_count: usize = 0,
    mismatches: [8][]const u8 = undefined,
    mismatch_count: usize = 0,
    fuzzy: [8][]const u8 = undefined,
    fuzzy_count: usize = 0,
    /// It has a script.
    scripted: bool = false,
    /// Its root waits for a script: `reftest-wait`.
    waits: bool = false,
    /// A script of it ends that wait once the fonts are ready, and does
    /// nothing else (`endsWaitForFonts`).
    fonts_end_wait: bool = false,
    /// What its scripts say, as a check-layout test's.
    calls: Calls = .{},
    /// What its scripts scroll, where that is all they do.
    scrolls: Scrolls = .{},
    /// What its scripts do with its films and their text tracks, where
    /// that is all they do.
    media: MediaScript = .{},
    /// Its first `<meta name="variant">`'s query (`?class=a,b`).
    variant: ?[]const u8 = null,
    /// It has web-platform-tests' `support/variant-class.js`, which puts
    /// a variant's query on its root (`applyVariant`).
    variant_class: bool = false,
};

/// What the scripts of a WebVTT reftest do (webvtt/rendering), where
/// they do only what those tests' scripts do: show the first track
/// (`document.getElementsByTagName('track')[0].track.mode =
/// 'showing'`), then take the picture once a cue is active
/// (`waitForActiveCueAndTakeScreenshot()`, common/reftest-wait.js) - the
/// first video paused at the start of its track's first cue -, or once
/// the film plays (a media element's `onplaying`): paused where it
/// starts, or moved to its `currentTime`.
const MediaScript = struct {
    /// The tracks shown, by their places among the document's `<track>`s.
    shows: u8 = 0,
    first_cue: bool = false,
    /// The element whose `onplaying` pauses it, and where it moves it.
    paused: ?*const Node = null,
    seek: ?f64 = null,
    /// A script, or a media element's handler, that does something else.
    other: bool = false,

    fn ok(s: *const MediaScript) bool {
        return !s.other and (s.first_cue or s.paused != null);
    }

    /// A `<script>`: common/reftest-wait.js, or statements of the cue
    /// tests'.
    fn script(s: *MediaScript, n: *const Node) void {
        if (tree.attributeValue(n, "src")) |src| {
            if (!mem.endsWith(u8, src, "/common/reftest-wait.js")) s.other = true;
            return;
        }
        const text = scriptText(n) orelse {
            s.other = true;
            return;
        };
        var room: [160]u8 = undefined;
        var statements = mem.tokenizeAny(u8, text, ";\n");
        while (statements.next()) |written| {
            const st = squeezed(written, &room) orelse {
                s.other = true;
                return;
            };
            if (st.len == 0) continue;
            if (shownTrack(st)) |k| {
                s.shows |= @as(u8, 1) << k;
            } else if (mem.eql(u8, st, "waitForActiveCueAndTakeScreenshot()")) {
                s.first_cue = true;
            } else s.other = true;
        }
    }

    /// A media element's handlers: `onplaying` pausing it and moving it,
    /// `onseeked` taking the picture; any other is something else.
    fn handlers(s: *MediaScript, n: *const Node) void {
        for (tree.attributesOf(n)) |a| {
            const name = mem.span(a.name);
            if (name.len < 2 or !ascii.eqlIgnoreCase(name[0..2], "on")) continue;
            const playing = ascii.eqlIgnoreCase(name, "onplaying");
            const seeked = ascii.eqlIgnoreCase(name, "onseeked");
            if (!playing and !seeked) {
                s.other = true;
                continue;
            }
            const value = a.value[0..a.length];
            var room: [160]u8 = undefined;
            var statements = mem.tokenizeAny(u8, value, ";\n");
            while (statements.next()) |written| {
                const st = squeezed(written, &room) orelse {
                    s.other = true;
                    return;
                };
                if (st.len == 0 or mem.eql(u8, st, "takeScreenshot()")) continue;
                if (mem.startsWith(u8, st, "takeScreenshotDelayed(") and mem.endsWith(u8, st, ")")) continue;
                if (playing and mem.eql(u8, st, "this.onplaying=null")) continue;
                if (seeked and mem.eql(u8, st, "this.onseeked=null")) continue;
                if (playing and mem.eql(u8, st, "this.pause()")) {
                    s.paused = n;
                } else if (playing and mem.startsWith(u8, st, "this.currentTime=")) {
                    s.seek = std.fmt.parseFloat(f64, st["this.currentTime=".len..]) catch {
                        s.other = true;
                        return;
                    };
                } else s.other = true;
            }
        }
    }

    /// Which of the document's tracks a statement shows
    /// (`document.getElementsByTagName('track')[n].track.mode =
    /// 'showing'`, n under 8); null for another statement.
    fn shownTrack(st: []const u8) ?u3 {
        for ([_]u8{ '\'', '"' }) |q| {
            const head = "document.getElementsByTagName(" ++ [_]u8{q} ++ "track" ++ [_]u8{q} ++ ")[";
            const tail = "].track.mode=" ++ [_]u8{q} ++ "showing" ++ [_]u8{q};
            if (!mem.startsWith(u8, st, head) or !mem.endsWith(u8, st, tail) or st.len <= head.len + tail.len) continue;
            const n = std.fmt.parseInt(u3, st[head.len .. st.len - tail.len], 10) catch return null;
            return n;
        }
        return null;
    }

    /// The statement without its white space; null where it is too long.
    fn squeezed(written: []const u8, room: []u8) ?[]const u8 {
        var n: usize = 0;
        for (written) |c| {
            if (ascii.isWhitespace(c)) continue;
            if (n == room.len) return null;
            room[n] = c;
            n += 1;
        }
        return room[0..n];
    }

    /// What the scripts do, done to the page laid out.
    fn apply(s: *const MediaScript, doc: *tree.Doc, page: *page_mod.Page) !void {
        if (!s.ok()) return;
        const top = doc.public.node;
        var n: u4 = 0;
        var at = nextNode(top, top);
        while (at) |node| : (at = nextNode(node, top)) {
            if (node.kind != tree.ELEMENT or !tree.isHtml(node, .track)) continue;
            if (n == 8) break;
            if (s.shows & (@as(u8, 1) << @intCast(n)) != 0) _ = try html.page_cues.show(page, node);
            n += 1;
        }
        if (s.first_cue) {
            const video = firstHtml(top, .video) orelse return;
            try html.page_media.setPaused(page, video, true);
            if (try html.page_cues.firstActive(page, video)) |t| try html.page_media.seek(page, video, t);
        } else if (s.paused) |node| {
            // It played (`onplaying`): its time has marched on, its cues
            // are shown (html.library 1.61).
            try html.page_media.setPaused(page, node, false);
            try html.page_media.setPaused(page, node, true);
            if (s.seek) |t| try html.page_media.seek(page, node, t);
        }
    }
};

/// The first HTML element of a tag in the document.
fn firstHtml(top: *const Node, tag: tree.Tag) ?*const Node {
    var at = nextNode(top, top);
    while (at) |n| : (at = nextNode(n, top)) {
        if (n.kind == tree.ELEMENT and tree.isHtml(n, tag)) return n;
    }
    return null;
}

/// The node after `n` in the tree under `top`, in document order.
fn nextNode(n: *const Node, top: *const Node) ?*Node {
    if (n.first) |child| return child;
    var at: *const Node = n;
    while (at != top) {
        if (at.next) |sibling| return sibling;
        at = at.parent orelse return null;
    }
    return null;
}

fn hasWord(list: []const u8, word: []const u8) bool {
    var words = mem.tokenizeAny(u8, list, " \t\n\r\x0C");
    while (words.next()) |w| {
        if (ascii.eqlIgnoreCase(w, word)) return true;
    }
    return false;
}

fn marksOf(doc: *tree.Doc) Marks {
    var m = Marks{};
    const top = doc.public.node;
    var at = nextNode(top, top);
    while (at) |n| : (at = nextNode(n, top)) {
        if (n.kind != tree.ELEMENT) continue;
        const name = if (n.name) |nm| mem.span(nm) else "";
        if (tree.isHtml(n, .video) or tree.isHtml(n, .audio)) m.media.handlers(n);
        if (ascii.eqlIgnoreCase(name, "script")) {
            // web-platform-tests' `support/variant-class.js` acts only on
            // a variant's query, which is done here (`applyVariant`): the
            // test is drawn as its first variant, as the manifest's first
            // test of the page is, its references given the same query.
            if (tree.attributeValue(n, "src")) |src| if (mem.eql(u8, std.fs.path.basename(src), "variant-class.js")) {
                m.variant_class = true;
                continue;
            };
            m.media.script(n);
            // One that does nothing but scroll is done as it is drawn; one
            // that ends the wait once the fonts are ready is done too: the
            // page's fonts are loaded before it is drawn.
            const own: ?[]const u8 = if (tree.attributeValue(n, "src") == null) scriptText(n) else null;
            const fonts = if (own) |text| endsWaitForFonts(text) else false;
            const scrolls = !fonts and if (own) |text| m.scrolls.read(text) else false;
            if (fonts) m.fonts_end_wait = true else if (!scrolls) m.scripted = true;
            if (tree.attributeValue(n, "src")) |src| {
                m.calls.source(src);
            } else if (scriptText(n)) |text| {
                m.calls.read(text, false);
            } else m.calls.foreign = true;
        }
        if (tree.attributeValue(n, "onload")) |handler| {
            m.calls.read(handler, true);
            _ = m.scrolls.read(handler);
        }
        if (tree.isHtml(n, .link)) {
            const rel = tree.attributeValue(n, "rel") orelse continue;
            const href = tree.attributeValue(n, "href") orelse continue;
            if (hasWord(rel, "match") and m.match_count < m.matches.len) {
                m.matches[m.match_count] = href;
                m.match_count += 1;
            }
            if (hasWord(rel, "mismatch") and m.mismatch_count < m.mismatches.len) {
                m.mismatches[m.mismatch_count] = href;
                m.mismatch_count += 1;
            }
        } else if (tree.isHtml(n, .meta)) {
            const meta_name = tree.attributeValue(n, "name") orelse continue;
            if (ascii.eqlIgnoreCase(meta_name, "variant")) {
                if (m.variant == null) m.variant = tree.attributeValue(n, "content");
                continue;
            }
            if (!ascii.eqlIgnoreCase(meta_name, "fuzzy")) continue;
            const content = tree.attributeValue(n, "content") orelse continue;
            if (m.fuzzy_count < m.fuzzy.len) {
                m.fuzzy[m.fuzzy_count] = content;
                m.fuzzy_count += 1;
            }
        }
    }
    if (doc.public.root) |root| {
        if (tree.attributeValue(root, "class")) |class| m.waits = hasWord(class, "reftest-wait") and !m.fonts_end_wait;
    }
    return m;
}

/// A variant's query (`?class=a,b&lang=ja`) put on `doc`'s root as
/// web-platform-tests' `support/variant-class.js` puts it: each `class`
/// value's comma-separated names added to the root's classes, the first
/// `lang` made its language.
fn applyVariant(doc: *tree.Doc, query: []const u8) void {
    const root = doc.public.root orelse return;
    if (query.len < 2 or query[0] != '?') return;
    var classes: [512]u8 = undefined;
    var n: usize = 0;
    if (tree.attributeValue(root, "class")) |old| if (old.len <= classes.len) {
        @memcpy(classes[0..old.len], old);
        n = old.len;
    };
    var added = false;
    var lang_set = false;
    var params = mem.splitScalar(u8, query[1..], '&');
    while (params.next()) |param| {
        const eq = mem.indexOfScalar(u8, param, '=') orelse param.len;
        const key = param[0..eq];
        const value = if (eq < param.len) param[eq + 1 ..] else "";
        if (mem.eql(u8, key, "class")) {
            var names = mem.tokenizeScalar(u8, value, ',');
            while (names.next()) |name| {
                if (n + 1 + name.len > classes.len) break;
                if (n != 0) {
                    classes[n] = ' ';
                    n += 1;
                }
                @memcpy(classes[n..][0..name.len], name);
                n += name.len;
                added = true;
            }
        } else if (mem.eql(u8, key, "lang") and value.len != 0 and !lang_set) {
            _ = doc.setAttribute(root, "lang", value);
            lang_set = true;
        }
    }
    if (added) _ = doc.setAttribute(root, "class", classes[0..n]);
}

/// Whether a script does nothing but end a reftest's wait once the fonts
/// are ready: `document.fonts.ready.then(() => {
/// document.documentElement.classList.remove("reftest-wait"); })`, as
/// web-platform-tests write it.
fn endsWaitForFonts(text: []const u8) bool {
    var room: [256]u8 = undefined;
    var n: usize = 0;
    for (text) |c| {
        if (ascii.isWhitespace(c)) continue;
        if (n == room.len) return false;
        room[n] = c;
        n += 1;
    }
    const all = mem.trimEnd(u8, room[0..n], ";");
    const open = "document.fonts.ready.then(";
    if (!mem.startsWith(u8, all, open) or !mem.endsWith(u8, all, ")")) return false;
    var inner = all[open.len .. all.len - 1];
    for ([_][2][]const u8{ .{ "()=>{", "}" }, .{ "function(){", "}" }, .{ "()=>", "" } }) |wrap| {
        if (mem.startsWith(u8, inner, wrap[0]) and mem.endsWith(u8, inner, wrap[1]) and inner.len >= wrap[0].len + wrap[1].len) {
            inner = mem.trimEnd(u8, inner[wrap[0].len .. inner.len - wrap[1].len], ";");
            for ([_][]const u8{
                "document.documentElement.classList.remove(\"reftest-wait\")",
                "document.documentElement.classList.remove('reftest-wait')",
                "document.documentElement.className=\"\"",
                "document.documentElement.className=''",
            }) |ends| {
                if (mem.eql(u8, inner, ends)) return true;
            }
            return false;
        }
    }
    return false;
}

// --- comparing ------------------------------------------------------------------------

/// How far two drawings are apart: the pixels that differ, and the most
/// a channel of one does.
const Difference = struct { pixels: u32 = 0, largest: u32 = 0 };

fn differenceOf(a: []const u32, b: []const u32) Difference {
    var d = Difference{};
    for (a, b) |x, y| {
        if (x == y) continue;
        d.pixels += 1;
        inline for (.{ 0, 8, 16, 24 }) |shift| {
            const p: i32 = @intCast((x >> shift) & 0xFF);
            const q: i32 = @intCast((y >> shift) & 0xFF);
            d.largest = @max(d.largest, @abs(p - q));
        }
    }
    return d;
}

/// What a `<meta name="fuzzy">` allows: the most a channel may differ
/// and how many pixels may, each from and to.
const Fuzzy = struct {
    channel: [2]u32 = .{ 0, 0 },
    pixels: [2]u32 = .{ 0, 0 },

    fn allows(f: Fuzzy, d: Difference) bool {
        if (d.pixels == 0) return true;
        return d.largest >= f.channel[0] and d.largest <= f.channel[1] and d.pixels >= f.pixels[0] and d.pixels <= f.pixels[1];
    }
};

/// A fuzzy's content - `[reference:]maxDifference=A[-B];totalPixels=C[-D]`,
/// or the two ranges alone - and the reference it is for, if it names one.
fn fuzzyOf(content: []const u8) ?struct { fuzzy: Fuzzy, reference: ?[]const u8 } {
    var text = mem.trim(u8, content, " \t\n\r");
    var reference: ?[]const u8 = null;
    if (mem.lastIndexOfScalar(u8, text, ':')) |colon| {
        reference = mem.trim(u8, text[0..colon], " ");
        text = text[colon + 1 ..];
    }
    var f = Fuzzy{};
    var parts = mem.splitScalar(u8, text, ';');
    var index: usize = 0;
    while (parts.next()) |raw| : (index += 1) {
        const part = mem.trim(u8, raw, " ");
        var value = part;
        var which = index;
        if (mem.indexOfScalar(u8, part, '=')) |eq| {
            const key = mem.trim(u8, part[0..eq], " ");
            value = mem.trim(u8, part[eq + 1 ..], " ");
            if (ascii.eqlIgnoreCase(key, "maxDifference")) which = 0 else if (ascii.eqlIgnoreCase(key, "totalPixels")) which = 1 else return null;
        }
        const range = rangeOf(value) orelse return null;
        switch (which) {
            0 => f.channel = range,
            1 => f.pixels = range,
            else => return null,
        }
    }
    return .{ .fuzzy = f, .reference = reference };
}

fn rangeOf(text: []const u8) ?[2]u32 {
    if (mem.indexOfScalar(u8, text, '-')) |dash| {
        const from = std.fmt.parseInt(u32, mem.trim(u8, text[0..dash], " "), 10) catch return null;
        const to = std.fmt.parseInt(u32, mem.trim(u8, text[dash + 1 ..], " "), 10) catch return null;
        return .{ from, to };
    }
    const only = std.fmt.parseInt(u32, text, 10) catch return null;
    return .{ only, only };
}

// --- a test ---------------------------------------------------------------------------

const Verdict = enum(u8) { none, pass, fail, skip, crash, timeout, @"error" };

/// What a test's process answers, through a pipe.
const Outcome = extern struct {
    verdict: Verdict = .none,
    pixels: u32 = 0,
    largest: u32 = 0,
    why_len: u32 = 0,
    why: [160]u8 = undefined,

    fn of(verdict: Verdict, why: []const u8) Outcome {
        var o = Outcome{ .verdict = verdict };
        o.say(why);
        return o;
    }

    fn say(o: *Outcome, why: []const u8) void {
        const n = @min(why.len, o.why.len);
        @memcpy(o.why[0..n], why[0..n]);
        o.why_len = @intCast(n);
        for (o.why[0..n]) |*c| {
            if (c.* == '\n' or c.* == '\r') c.* = ' ';
        }
    }

    fn reason(o: *const Outcome) []const u8 {
        return o.why[0..o.why_len];
    }
};

/// Whether the file `name` is a manual test, as web-platform-tests' manifest
/// tells one: its name's last part after a `-`, up to a `.`, is `manual`
/// (`foo-manual.html`, `foo-manual.sub.html`; not `hyphens-manual-010.html`).
fn isManual(name: []const u8) bool {
    const stem = name[0 .. mem.lastIndexOfScalar(u8, name, '.') orelse name.len];
    const dash = mem.lastIndexOfScalar(u8, stem, '-') orelse return false;
    const flag = stem[dash + 1 ..];
    return mem.eql(u8, flag[0 .. mem.indexOfScalar(u8, flag, '.') orelse flag.len], "manual");
}

/// The test at `path`, from the top of the checkout - with a variant's
/// query after it (`test.html?class=halt,vrl`), drawn as that variant
/// rather than its first.
fn runTest(ctx: *Context, asked_path: []const u8) Outcome {
    const query_at = mem.indexOfScalar(u8, asked_path, '?');
    const path = asked_path[0 .. query_at orelse asked_path.len];
    const asked: ?[]const u8 = if (query_at) |q| asked_path[q..] else null;
    const name = std.fs.path.basename(path);
    const bytes = ctx.read(path) orelse return .of(.@"error", "not read");
    defer gpa.free(bytes);
    const parsed = parse.parse(page_memory, bytes, .{ .xml = isXml(path) }) catch return .of(.@"error", "not parsed");
    const doc = parsed.doc;
    defer doc.destroy();
    const marks = marksOf(doc);
    if (marks.variant_class) if (asked orelse marks.variant) |query| applyVariant(doc, query);
    // A page that names no reference: a check-layout test, or none.
    const checks = marks.match_count + marks.mismatch_count == 0;
    if (checks and !marks.calls.loaded) return .{};
    if (isManual(name)) return .of(.skip, "manual");
    if (mem.indexOf(u8, name, ".sub.") != null) return .of(.skip, "sub");
    if (mem.indexOf(u8, name, "-print") != null or mem.indexOf(u8, path, "/print/") != null) return .of(.skip, "print");
    if (checks) {
        if (!marks.calls.runs()) return .of(.skip, "script");
        return checkLayout(ctx, doc, path, &marks.calls);
    }
    if (marks.waits and !marks.media.ok()) return .of(.skip, "reftest-wait");
    if (marks.scripted and !marks.media.ok()) return .of(.skip, "script");

    var drawn = Raster.init(ctx.width, ctx.height) catch return .of(.@"error", "no memory");
    defer drawn.deinit();
    drawDoc(ctx, doc, path, &drawn) catch |e| return .of(.@"error", @errorName(e));
    var reference = Raster.init(ctx.width, ctx.height) catch return .of(.@"error", "no memory");
    defer reference.deinit();

    var outcome = Outcome{ .verdict = .pass };
    // Drawn as one of the pages it matches: the first it is unlike kept
    // to be told where it is like none.
    var matched = marks.match_count == 0;
    var missed = Outcome{ .verdict = .pass };
    var shown = false;
    var room: [most_path]u8 = undefined;
    for (0..marks.match_count + marks.mismatch_count) |i| {
        const matches = i < marks.match_count;
        const href = if (matches) marks.matches[i] else marks.mismatches[i - marks.match_count];
        ctx.page = path;
        const ref_path = if (ascii.eqlIgnoreCase(mem.trim(u8, href, " "), "about:blank"))
            "about:blank"
        else
            ctx.locate(href, null, &room) orelse return .of(.skip, "reference not in the checkout");
        if (!mem.eql(u8, ref_path, "about:blank") and !isPage(ref_path)) return .of(.skip, "reference not a page");
        const kept_ref = gpa.dupe(u8, ref_path) catch return .of(.@"error", "no memory");
        defer gpa.free(kept_ref);
        const ref_bytes = if (mem.eql(u8, kept_ref, "about:blank")) gpa.dupe(u8, "") catch return .of(.@"error", "no memory") else ctx.read(kept_ref) orelse return .of(.@"error", "reference not read");
        defer gpa.free(ref_bytes);
        const ref_parsed = parse.parse(page_memory, ref_bytes, .{ .xml = isXml(kept_ref) }) catch return .of(.@"error", "reference not parsed");
        defer ref_parsed.doc.destroy();
        const ref_marks = marksOf(ref_parsed.doc);
        if (ref_marks.variant_class) if (asked orelse marks.variant) |query| applyVariant(ref_parsed.doc, query);
        if ((ref_marks.scripted or ref_marks.waits) and !ref_marks.media.ok()) return .of(.skip, "script in the reference");
        drawDoc(ctx, ref_parsed.doc, if (mem.eql(u8, kept_ref, "about:blank")) path else kept_ref, &reference) catch |e| return .of(.@"error", @errorName(e));
        // The fuzziness for this reference.
        var fuzzy = Fuzzy{};
        for (marks.fuzzy[0..marks.fuzzy_count]) |content| {
            const read = fuzzyOf(content) orelse continue;
            if (read.reference) |named| {
                var named_room: [most_path]u8 = undefined;
                ctx.page = path;
                const named_path = ctx.locate(named, null, &named_room) orelse continue;
                if (!mem.eql(u8, named_path, kept_ref)) continue;
            }
            fuzzy = read.fuzzy;
        }
        const d = differenceOf(drawn.pens, reference.pens);
        const same = fuzzy.allows(d);
        if (matches and same and !matched) {
            matched = true;
            if (ctx.out) |out| {
                showPair(ctx, out, name, &drawn, &reference);
                shown = true;
            }
        } else if (matches and !same and !matched and missed.verdict == .pass) {
            missed = .{ .verdict = .fail, .pixels = d.pixels, .largest = d.largest };
            var why_room: [200]u8 = undefined;
            missed.say(std.fmt.bufPrint(&why_room, "unlike {s}", .{std.fs.path.basename(kept_ref)}) catch "");
            if (ctx.out) |out| {
                showPair(ctx, out, name, &drawn, &reference);
                shown = true;
            }
        } else if (!matches and same and outcome.verdict == .pass) {
            outcome = .{ .verdict = .fail, .pixels = d.pixels, .largest = d.largest };
            var why_room: [200]u8 = undefined;
            outcome.say(std.fmt.bufPrint(&why_room, "like {s}", .{std.fs.path.basename(kept_ref)}) catch "");
            if (ctx.out) |out| {
                showPair(ctx, out, name, &drawn, &reference);
                shown = true;
            }
        }
        if (i == 0 and ctx.out != null and !shown) {
            // The first reference, shown where the test passes too.
            if (ctx.out) |out| showPair(ctx, out, name, &drawn, &reference);
        }
    }
    if (outcome.verdict == .pass and !matched) return missed;
    return outcome;
}

/// The test, the reference and where they differ, side by side, as
/// `out`/`name`.png.
fn showPair(ctx: *Context, out: []const u8, name: []const u8, drawn: *const Raster, reference: *const Raster) void {
    const w = drawn.width;
    const h = drawn.height;
    const rgba = gpa.alloc(u8, @as(usize, w) * 3 * h * 4) catch return;
    defer gpa.free(rgba);
    for (0..h) |y| {
        for (0..w) |x| {
            const a = drawn.pens[y * w + x];
            const b = reference.pens[y * w + x];
            const diff: u32 = if (a == b) 0xFFFFFFFF else 0xFFFF0000;
            for ([3]u32{ a, b, diff }, 0..) |p, panel| {
                const at = rgba[((y * w * 3) + panel * w + x) * 4 ..][0..4];
                at.* = .{ @truncate(p >> 16), @truncate(p >> 8), @truncate(p), 0xFF };
            }
        }
    }
    var path_room: [most_path]u8 = undefined;
    const png = std.fmt.bufPrint(&path_room, "{s}/{s}.png", .{ out, name }) catch return;
    pictures.writePng(gpa, ctx.io, png, w * 3, h, rgba) catch {};
}

/// The test at `path` run in a process of its own: its verdict, or how
/// its process ended.
fn runIsolated(ctx: *Context, path: []const u8) Outcome {
    var answer: [2]i32 = undefined;
    var errors: [2]i32 = undefined;
    if (linux.errno(linux.pipe(&answer)) != .SUCCESS) fatal("no pipe", .{});
    if (linux.errno(linux.pipe(&errors)) != .SUCCESS) fatal("no pipe", .{});
    const forked = linux.fork();
    if (linux.errno(forked) != .SUCCESS) fatal("no fork", .{});
    if (forked == 0) {
        _ = linux.close(answer[0]);
        _ = linux.close(errors[0]);
        _ = linux.dup2(errors[1], 2);
        const outcome = runTest(ctx, path);
        const bytes = mem.asBytes(&outcome);
        _ = linux.write(answer[1], bytes.ptr, bytes.len);
        linux.exit_group(0);
    }
    const pid: linux.pid_t = @intCast(forked);
    _ = linux.close(answer[1]);
    _ = linux.close(errors[1]);
    defer _ = linux.close(answer[0]);
    defer _ = linux.close(errors[0]);
    var outcome: Outcome = .{};
    var got: usize = 0;
    var waiting = [1]posix.pollfd{.{ .fd = answer[0], .events = posix.POLL.IN, .revents = 0 }};
    const ready = posix.poll(&waiting, ctx.time) catch 0;
    if (ready == 0) {
        _ = linux.kill(pid, .KILL);
        var status: u32 = 0;
        _ = linux.waitpid(pid, &status, 0);
        return .of(.timeout, "");
    }
    const into = mem.asBytes(&outcome);
    while (got < into.len) {
        const n = linux.read(answer[0], into[got..].ptr, into.len - got);
        if (linux.errno(n) != .SUCCESS or n == 0) break;
        got += n;
    }
    var status: u32 = 0;
    _ = linux.waitpid(pid, &status, 0);
    if (got == into.len) return outcome;
    // It ended without an answer: what it said as it did.
    var said: [8192]u8 = undefined;
    var said_len: usize = 0;
    while (said_len < said.len) {
        const n = linux.read(errors[0], said[said_len..].ptr, said.len - said_len);
        if (linux.errno(n) != .SUCCESS or n == 0) break;
        said_len += n;
    }
    var why: [200]u8 = undefined;
    return .of(.crash, crashReason(said[0..said_len], &why));
}

/// A panic's message and the first place of its trace outside the
/// standard library, as `message @ file.zig:line in function`, into
/// `room`.
fn crashReason(said: []const u8, room: []u8) []const u8 {
    var message: []const u8 = "";
    var lines = mem.splitScalar(u8, said, '\n');
    while (lines.next()) |line| {
        if (message.len == 0) {
            if (mem.indexOf(u8, line, "panic: ")) |at| message = line[at + "panic: ".len ..];
            continue;
        }
        // `/path/file.zig:12:34: 0x... in function (htmlcompare)`
        if (mem.indexOf(u8, line, "/lib/std/") != null) continue;
        const zig = mem.indexOf(u8, line, ".zig:") orelse continue;
        const in = mem.indexOf(u8, line, " in ") orelse continue;
        const start = if (mem.lastIndexOfScalar(u8, line[0..zig], '/')) |slash| slash + 1 else 0;
        var end = zig + ".zig:".len;
        while (end < line.len and ascii.isDigit(line[end])) end += 1;
        const function = line[in + " in ".len ..];
        const function_end = mem.indexOfScalar(u8, function, ' ') orelse function.len;
        return std.fmt.bufPrint(room, "{s} @ {s} in {s}", .{ message[0..@min(message.len, 60)], line[start..end], function[0..function_end] }) catch message;
    }
    if (message.len == 0) return "no answer";
    return std.fmt.bufPrint(room, "{s}", .{message[0..@min(message.len, 100)]}) catch "";
}

// --- the layout a page checks ---------------------------------------------------------

/// The `data-*` attributes check-layout-th.js reads, and the one it lets
/// be (`anchor_polyfill`). Any other but a `data-test*` one fails the
/// test: the script takes it for a typo.
const Key = enum {
    anchor_polyfill,
    width,
    height,
    offset_x,
    offset_y,
    client_width,
    client_height,
    scroll_width,
    scroll_height,
    rect_width,
    rect_height,
    total_x,
    total_y,
    display,
    padding_top,
    padding_bottom,
    padding_left,
    padding_right,
    margin_top,
    margin_bottom,
    margin_left,
    margin_right,

    const names = [_][]const u8{
        "data-anchor-polyfill",
        "data-expected-width",
        "data-expected-height",
        "data-offset-x",
        "data-offset-y",
        "data-expected-client-width",
        "data-expected-client-height",
        "data-expected-scroll-width",
        "data-expected-scroll-height",
        "data-expected-bounding-client-rect-width",
        "data-expected-bounding-client-rect-height",
        "data-total-x",
        "data-total-y",
        "data-expected-display",
        "data-expected-padding-top",
        "data-expected-padding-bottom",
        "data-expected-padding-left",
        "data-expected-padding-right",
        "data-expected-margin-top",
        "data-expected-margin-bottom",
        "data-expected-margin-left",
        "data-expected-margin-right",
    };

    fn of(name: []const u8) ?Key {
        for (names, 0..) |n, i| {
            if (mem.eql(u8, n, name)) return @enumFromInt(i);
        }
        return null;
    }
};

/// What a page's scripts say, read as a check-layout test's: the
/// selector lists its `checkLayout()` calls name. No script is run: a
/// page whose scripts do more than call it on load - change the page
/// first, wait for a frame, load a script the tool does not know - is
/// `foreign`.
const Calls = struct {
    /// It loads check-layout-th.js.
    loaded: bool = false,
    lists: [16][]const u8 = undefined,
    count: usize = 0,
    /// The functions its scripts define that do nothing but call
    /// `checkLayout()`, and those an `onload` calls.
    defined: [4][]const u8 = undefined,
    defined_count: usize = 0,
    called: [4][]const u8 = undefined,
    called_count: usize = 0,
    foreign: bool = false,

    /// Whether the page is a check-layout test that can be run.
    fn runs(c: *const Calls) bool {
        if (!c.loaded or c.foreign or c.count == 0) return false;
        for (c.called[0..c.called_count]) |name| {
            for (c.defined[0..c.defined_count]) |d| {
                if (mem.eql(u8, d, name)) break;
            } else return false;
        }
        return true;
    }

    /// A script's `src`: WPT's harness, check-layout-th.js, or foreign.
    fn source(c: *Calls, src: []const u8) void {
        const base = src[if (mem.lastIndexOfScalar(u8, src, '/')) |slash| slash + 1 else 0..];
        if (mem.eql(u8, base, "check-layout-th.js")) {
            c.loaded = true;
        } else if (!mem.eql(u8, base, "testharness.js") and !mem.eql(u8, base, "testharnessreport.js")) {
            c.foreign = true;
        }
    }

    /// A script's text, or an `onload`'s (`handler`): its calls taken
    /// out, and what is left - white space, semicolons, comments,
    /// `done()` and `setup({ explicit_done: true })` dropped - one of the
    /// few ways of making them on load.
    fn read(c: *Calls, text: []const u8, handler: bool) void {
        var room: [256]u8 = undefined;
        var rest: usize = 0;
        var i: usize = 0;
        while (i < text.len) {
            const at = text[i..];
            if (mem.startsWith(u8, at, "checkLayout(")) {
                i += "checkLayout(".len;
                while (i < text.len and ascii.isWhitespace(text[i])) i += 1;
                if (i == text.len or (text[i] != '\'' and text[i] != '"' and text[i] != '`')) {
                    c.foreign = true;
                    return;
                }
                const quote = text[i];
                const start = i + 1;
                i = start;
                while (i < text.len and text[i] != quote) : (i += 1) {
                    if (text[i] == '\\') i += 1;
                }
                if (i >= text.len or c.count == c.lists.len) {
                    c.foreign = true;
                    return;
                }
                c.lists[c.count] = text[start..i];
                c.count += 1;
                // Its other arguments, to its end.
                var depth: usize = 1;
                i += 1;
                while (i < text.len and depth > 0) : (i += 1) {
                    switch (text[i]) {
                        '(' => depth += 1,
                        ')' => depth -= 1,
                        else => {},
                    }
                }
                continue;
            }
            if (mem.startsWith(u8, at, "done()")) {
                i += "done()".len;
                continue;
            }
            // The harness told to wait for `done()`, which `checkLayout()`
            // calls.
            if (mem.startsWith(u8, at, "setup(")) {
                const close = mem.indexOfScalarPos(u8, text, i, ')') orelse text.len;
                var bare: [32]u8 = undefined;
                var n: usize = 0;
                for (text[i + "setup(".len .. close]) |ch| {
                    if (ascii.isWhitespace(ch)) continue;
                    if (n == bare.len) break;
                    bare[n] = ch;
                    n += 1;
                }
                if (!mem.eql(u8, bare[0..n], "{explicit_done:true}")) {
                    c.foreign = true;
                    return;
                }
                i = @min(text.len, close + 1);
                continue;
            }
            if (mem.startsWith(u8, at, "//")) {
                i = mem.indexOfScalarPos(u8, text, i, '\n') orelse text.len;
                continue;
            }
            if (mem.startsWith(u8, at, "/*")) {
                i = if (mem.indexOfPos(u8, text, i + 2, "*/")) |end| end + 2 else text.len;
                continue;
            }
            if (ascii.isWhitespace(text[i]) or text[i] == ';') {
                i += 1;
                continue;
            }
            if (rest == room.len) {
                c.foreign = true;
                return;
            }
            room[rest] = text[i];
            rest += 1;
            i += 1;
        }
        c.left(room[0..rest], text, handler);
    }

    /// What is left of a script, or of an `onload`, once its calls are
    /// out (`rest`): nothing, a function of them defined or called, or
    /// a wrapper that makes them on load, or once the fonts are.
    fn left(c: *Calls, rest: []const u8, text: []const u8, handler: bool) void {
        if (rest.len == 0) return;
        if (handler and mem.endsWith(u8, rest, "()") and isIdentifier(rest[0 .. rest.len - 2])) {
            if (c.called_count == c.called.len) {
                c.foreign = true;
                return;
            }
            c.called[c.called_count] = nameIn(text, rest[0 .. rest.len - 2]);
            c.called_count += 1;
            return;
        }
        if (!handler and mem.startsWith(u8, rest, "function") and mem.endsWith(u8, rest, "(){}")) {
            const name = rest["function".len .. rest.len - "(){}".len];
            if (isIdentifier(name) and c.defined_count < c.defined.len) {
                c.defined[c.defined_count] = nameIn(text, name);
                c.defined_count += 1;
                return;
            }
        }
        const wrappers = [_][2][]const u8{
            .{ "document.fonts.ready.then(", ")" },
            .{ "window.onload=", "" },
            .{ "onload=", "" },
            .{ "window.addEventListener('load',", ")" },
            .{ "window.addEventListener(\"load\",", ")" },
            .{ "addEventListener('load',", ")" },
            .{ "addEventListener(\"load\",", ")" },
        };
        const functions = [_][]const u8{ "()=>", "()=>{}", "function(){}" };
        for (wrappers) |w| {
            if (rest.len < w[0].len + w[1].len) continue;
            if (!mem.startsWith(u8, rest, w[0]) or !mem.endsWith(u8, rest, w[1])) continue;
            const inner = rest[w[0].len .. rest.len - w[1].len];
            for (functions) |f| {
                if (mem.eql(u8, inner, f)) return;
            }
        }
        c.foreign = true;
    }

    /// `name`, as the page's text holds it: what the calls' lists and
    /// names are kept as, and not the room they were read into.
    fn nameIn(text: []const u8, name: []const u8) []const u8 {
        const at = mem.indexOf(u8, text, name) orelse return "";
        return text[at..][0..name.len];
    }

    fn isIdentifier(name: []const u8) bool {
        if (name.len == 0 or ascii.isDigit(name[0])) return false;
        for (name) |ch| {
            if (!ascii.isAlphanumeric(ch) and ch != '_' and ch != '$') return false;
        }
        return true;
    }
};

/// What a script that does nothing but scroll asks, in its order: a box
/// scrolled by its element's id, the viewport by none - `scrollTop`,
/// `scrollLeft`, `scrollTo()` and `scroll()` of numbers as written, of
/// `getElementById()`'s element, `querySelector('#id')`'s, a name bound
/// to one, or an id as a name (the window's named properties); the
/// viewport `window`'s, the root's or the scrolling element's.
const Scrolls = struct {
    const Step = struct { id: []const u8, x: ?f32 = null, y: ?f32 = null };
    steps: [8]Step = undefined,
    count: usize = 0,
    names: [4][2][]const u8 = undefined,
    name_count: usize = 0,
    /// A fragment's text directives the page is shown at
    /// (`location.hash = "#:~:text=..."`): found, marked and scrolled to.
    fragment: ?[]const u8 = null,

    /// Whether `text` does nothing but scroll: its steps added where it
    /// does, none where it does not.
    fn read(s: *Scrolls, text: []const u8) bool {
        const kept = s.*;
        if (s.readAll(text)) return true;
        s.* = kept;
        return false;
    }

    fn readAll(s: *Scrolls, text: []const u8) bool {
        var any = false;
        var i: usize = 0;
        while (i < text.len) {
            if (mem.startsWith(u8, text[i..], "//")) {
                i = mem.indexOfScalarPos(u8, text, i, '\n') orelse text.len;
                continue;
            }
            if (mem.startsWith(u8, text[i..], "/*")) {
                i = if (mem.indexOfPos(u8, text, i + 2, "*/")) |end| end + 2 else text.len;
                continue;
            }
            if (ascii.isWhitespace(text[i]) or text[i] == ';') {
                i += 1;
                continue;
            }
            const end = mem.indexOfAnyPos(u8, text, i, ";\n") orelse text.len;
            if (!s.statement(mem.trim(u8, text[i..end], " \t\r"))) return false;
            any = true;
            i = end;
        }
        return any;
    }

    /// One statement: a name bound, or a box scrolled.
    fn statement(s: *Scrolls, written: []const u8) bool {
        var bind = false;
        var rest = written;
        for ([_][]const u8{ "var ", "let ", "const " }) |word| {
            if (mem.startsWith(u8, rest, word)) {
                bind = true;
                rest = rest[word.len..];
            }
        }
        var room: [160]u8 = undefined;
        var n: usize = 0;
        for (rest) |c| {
            if (ascii.isWhitespace(c)) continue;
            if (n == room.len) return false;
            room[n] = c;
            n += 1;
        }
        const st = room[0..n];
        if (bind) {
            const eq = mem.indexOfScalar(u8, st, '=') orelse return false;
            const name = st[0..eq];
            if (!Calls.isIdentifier(name) or s.name_count == s.names.len) return false;
            const id = s.target(st[eq + 1 ..], written) orelse return false;
            s.names[s.name_count] = .{ Calls.nameIn(written, name), id };
            s.name_count += 1;
            return true;
        }
        for ([_][]const u8{ "window.location.hash=", "document.location.hash=", "location.hash=" }) |property| {
            if (!mem.startsWith(u8, st, property)) continue;
            const q = mem.indexOfAny(u8, written, "\"'") orelse return false;
            const close = mem.lastIndexOfScalar(u8, written, written[q]) orelse return false;
            if (close <= q) return false;
            const value = written[q + 1 .. close];
            if (mem.indexOf(u8, value, ":~:") == null) return false;
            s.fragment = value;
            return true;
        }
        if (s.count == s.steps.len) return false;
        for ([_][]const u8{ ".scrollTop=", ".scrollLeft=" }, 0..) |property, along| {
            const at = mem.lastIndexOf(u8, st, property) orelse continue;
            const id = s.target(st[0..at], written) orelse return false;
            const v = std.fmt.parseFloat(f32, st[at + property.len ..]) catch return false;
            s.steps[s.count] = if (along == 0) .{ .id = id, .y = v } else .{ .id = id, .x = v };
            s.count += 1;
            return true;
        }
        if (!mem.endsWith(u8, st, ")")) return false;
        const open = mem.lastIndexOfScalar(u8, st, '(') orelse return false;
        const call = st[0..open];
        var id: []const u8 = "";
        if (!mem.eql(u8, call, "scrollTo") and !mem.eql(u8, call, "scroll")) {
            const dot = mem.lastIndexOfScalar(u8, call, '.') orelse return false;
            const method = call[dot + 1 ..];
            if (!mem.eql(u8, method, "scrollTo") and !mem.eql(u8, method, "scroll")) return false;
            id = s.target(call[0..dot], written) orelse return false;
        }
        const args = st[open + 1 .. st.len - 1];
        const comma = mem.indexOfScalar(u8, args, ',') orelse return false;
        const x = std.fmt.parseFloat(f32, args[0..comma]) catch return false;
        const y = std.fmt.parseFloat(f32, args[comma + 1 ..]) catch return false;
        s.steps[s.count] = .{ .id = id, .x = x, .y = y };
        s.count += 1;
        return true;
    }

    /// The id of the element `expression` names, as the page's text
    /// holds it; "" for the viewport; null for what is not read.
    fn target(s: *const Scrolls, expression: []const u8, written: []const u8) ?[]const u8 {
        for ([_][]const u8{ "window", "document.documentElement", "document.scrollingElement" }) |viewport| {
            if (mem.eql(u8, expression, viewport)) return "";
        }
        for ([_][]const u8{ "document.getElementById(", "document.querySelector(" }, 0..) |call, i| {
            if (!mem.startsWith(u8, expression, call) or !mem.endsWith(u8, expression, ")")) continue;
            var quoted = expression[call.len .. expression.len - 1];
            if (quoted.len < 2 or (quoted[0] != '\'' and quoted[0] != '"') or quoted[quoted.len - 1] != quoted[0]) return null;
            quoted = quoted[1 .. quoted.len - 1];
            if (i == 1) {
                if (quoted.len < 2 or quoted[0] != '#') return null;
                quoted = quoted[1..];
            }
            if (quoted.len == 0) return null;
            for (quoted) |c| {
                if (!ascii.isAlphanumeric(c) and c != '_' and c != '-') return null;
            }
            return Calls.nameIn(written, quoted);
        }
        if (!Calls.isIdentifier(expression)) return null;
        for (s.names[0..s.name_count]) |bound| {
            if (mem.eql(u8, bound[0], expression)) return bound[1];
        }
        return Calls.nameIn(written, expression);
    }

    /// The steps taken on `page`, laid out: each box scrolled as far as
    /// it may be.
    fn apply(s: *const Scrolls, doc: *tree.Doc, page: *page_mod.Page) !void {
        for (s.steps[0..s.count]) |step| {
            const node: ?*const Node = if (step.id.len == 0) null else elementById(doc, step.id) orelse continue;
            const now = page.nodeScroll(node) orelse continue;
            const x = if (step.x) |v| @as(i32, @intFromFloat(@round(v * unit))) else now.x;
            const y = if (step.y) |v| @as(i32, @intFromFloat(@round(v * unit))) else now.y;
            _ = try page.scrollNode(node, x, y);
        }
        if (s.fragment) |f| {
            const found = try page.targetText(f);
            // Its middle to the viewport's, as a browser scrolls to it.
            if (found.first) |r| {
                const v = page.viewportRect();
                _ = try page.scrollNode(null, page.view[0], r.y + @divTrunc(r.height, 2) - @divTrunc(v[3], 2));
            }
        }
    }
};

/// The first element in `doc` whose id is `id`.
fn elementById(doc: *tree.Doc, id: []const u8) ?*const Node {
    const top = doc.public.node;
    var at = nextNode(top, top);
    while (at) |n| : (at = nextNode(n, top)) {
        if (n.kind != tree.ELEMENT) continue;
        const own = tree.attributeValue(n, "id") orelse continue;
        if (mem.eql(u8, own, id)) return n;
    }
    return null;
}

/// A script element's text: its one text node's; null for one written
/// in pieces.
fn scriptText(n: *const Node) ?[]const u8 {
    const t = n.first orelse return "";
    if (t != n.last or t.kind != tree.TEXT) return null;
    const text = t.text orelse return "";
    return text[0..t.length];
}

/// The elements `selector` names in the document, as `querySelectorAll`
/// finds them (html.library's QueryHTMLAll, on the `css` module), into
/// `into`: how many there are. Null for a selector that is none.
fn selectAll(doc: *tree.Doc, selector: []const u8, into: []*Node) ?u32 {
    const list = (style_.cascade.parseSelector(css_memory, selector) catch return null) orelse return null;
    defer style_.cascade.disposeSelector(list);
    const c = style_.cascade.Cascade.init(css_memory, .{ .quirks = doc.public.quirks == sdk.html.HTMLQ_QUIRKS }) catch return null;
    defer c.deinit();
    c.addSelector(list) catch return null;
    var found = html.query.Found{ .into = into };
    html.query.query(page_memory, QueryCascade{ .c = c, .selector = list }, doc.public.node, &found) catch return null;
    return found.count;
}

/// css.library's calls, as the query walk makes them, made to the
/// module (as html.library's tests make them).
const QueryCascade = struct {
    c: *style_.cascade.Cascade,
    selector: *style_.cascade.Standalone,

    pub fn usesLookAhead(q: QueryCascade) bool {
        return q.c.usesLookAhead() catch false;
    }
    pub fn markWords(q: QueryCascade) u32 {
        return q.c.markWords() catch 0;
    }
    pub fn mark(q: QueryCascade, e: *const css.Element) bool {
        q.c.settings.mark_walk = true;
        _ = q.c.enter(e) catch return false;
        return true;
    }
    pub fn style(q: QueryCascade, e: *const css.Element) bool {
        return (q.c.enter(e) catch null) != null;
    }
    pub fn scope(q: QueryCascade) void {
        q.c.scopeElement();
    }
    pub fn matches(q: QueryCascade) bool {
        return q.c.matchStandalone(q.selector) catch false;
    }
    pub fn leave(q: QueryCascade) void {
        q.c.leave();
    }
    pub fn reset(q: QueryCascade) void {
        var settings = q.c.settings;
        settings.mark_walk = false;
        q.c.reset(settings);
    }
};

const Box = html.page_box.Box;
const side_top = html.page_box.top;
const side_right = html.page_box.right;
const side_bottom = html.page_box.bottom;
const side_left = html.page_box.left;

/// A length in 64ths in whole pixels as Chrome's `LayoutUnit` rounds it:
/// the half up.
fn roundPx(v: i32) i32 {
    return @divFloor(v + 32, 64);
}

/// A size in 64ths that starts at `at`, in whole pixels as Chrome snaps
/// `offsetWidth` and the like (`SnapSizeToPixel`): its far edge rounded
/// less its near one, from the fraction of a pixel it starts at; a size
/// of more than a few 64ths never 0.
fn snapSize(size: i32, at: i32) i32 {
    const fraction = @rem(at, 64);
    const snapped = roundPx(fraction + size) - roundPx(fraction);
    if (snapped == 0 and @abs(size) > 4) return if (size > 0) 1 else -1;
    return snapped;
}

/// An element's boxes on the page, as `Page.nodeBox` finds them: its
/// block's or atomic inline's border box, or each part of its inline
/// box joined, with the blocks that split it.
const Seen = struct {
    node: *const Node,
    rect: ?page_mod.Rect = null,
    /// The top left of its first part.
    first: [2]i32 = .{ 0, 0 },
    /// Its box: its block, its atomic inline, its inline box.
    box: ?*const Box = null,
    done: bool = false,
    /// The multi-column containers the walk is in, the innermost first:
    /// what is found in their flows shown where their pieces show it, as
    /// Chrome 159's first fragment of it is (multicol-nested-012).
    up: ?*const Up = null,
    /// The viewport, scrolled, for where the boxes positioned `sticky`
    /// are moved to.
    viewport: [4]i32 = .{ 0, 0, 0, 0 },

    const Up = struct { box: *const Box, x: i32, y: i32, up: ?*const Up };

    /// Where (`x`, `y`) in the flows of the multi-column containers the
    /// walk is in is shown.
    fn shown(s: *const Seen, x: i32, y: i32) [2]i32 {
        var at = [2]i32{ x, y };
        var u = s.up;
        while (u) |e| : (u = e.up) {
            const m = e.box.multicol orelse continue;
            const d = html.page_box.shiftOf(m, at[0] - e.x, at[1] - e.y);
            at = .{ at[0] + d[0], at[1] + d[1] };
        }
        return at;
    }

    /// The box round the fragments of a block from (`x`, `y`) in the
    /// flow of the innermost multi-column container the walk is in, as
    /// `getBoundingClientRect` joins them - each column's part of it
    /// shown where that column is, a spanner's piece none of it -; null
    /// where it is in none, or in one piece of it.
    fn fragments(s: *const Seen, x: i32, y: i32, width: i32, height: i32) ?page_mod.Rect {
        const e = s.up orelse return null;
        const m = e.box.multicol orelse return null;
        if (m.across or m.pieces.len < 2) return null;
        const top = y - e.y;
        const end = top + height;
        var r: ?page_mod.Rect = null;
        var count: usize = 0;
        for (m.pieces, 0..) |p, i| {
            if (p.height == 0) continue;
            const lo = if (i == 0) std.math.minInt(i32) else p.top;
            const hi = if (i + 1 == m.pieces.len) std.math.maxInt(i32) else p.bottom;
            const a = @max(top, lo);
            const b = @min(end, hi);
            if (b < a or (b == a and height > 0)) continue;
            count += 1;
            // Through the containers outside this one too.
            var outer = s.*;
            outer.up = e.up;
            const at = outer.shown(x + p.dx, e.y + a + p.dy);
            const part = page_mod.Rect{ .x = at[0], .y = at[1], .width = width, .height = b - a };
            if (r) |g| {
                const x0 = @min(g.x, part.x);
                const y0 = @min(g.y, part.y);
                r = .{ .x = x0, .y = y0, .width = @max(g.x + g.width, part.x + part.width) - x0, .height = @max(g.y + g.height, part.y + part.height) - y0 };
            } else r = part;
        }
        return if (count > 1) r else null;
    }

    /// Of the multi-column containers the walk is in, those a box
    /// positioned out of the flow is shown through: those its containing
    /// block is in, as layout's paint has it - the containing block
    /// layout's (`containingBlockOf`), up through the inline boxes a
    /// block is put out of (`Box.split_from`) as it walks.
    fn upFor(s: *const Seen, c: *const Box) ?*const Up {
        if (!c.out.absolutely()) return s.up;
        const holder: *const Box = html.page_position.containingBlockOf(c) orelse return null;
        var u = s.up;
        while (u) |e| : (u = e.up) {
            if (e.box == holder) continue;
            var at = holder.split_from orelse holder.parent;
            while (at) |a| : (at = a.split_from orelse a.parent) {
                if (a == e.box) return u;
            }
        }
        return null;
    }

    fn of(page: *const page_mod.Page, node: *const Node) Seen {
        var s = Seen{ .node = node, .viewport = page.viewportRect() };
        const root = page.root orelse return s;
        s.visit(root, root.x, root.y);
        return s;
    }

    fn add(s: *Seen, box: ?*const Box, flow_r: page_mod.Rect) void {
        const at = s.shown(flow_r.x, flow_r.y);
        const r = page_mod.Rect{ .x = at[0], .y = at[1], .width = flow_r.width, .height = flow_r.height };
        if (s.rect) |g| {
            const x0 = @min(g.x, r.x);
            const y0 = @min(g.y, r.y);
            s.rect = .{ .x = x0, .y = y0, .width = @max(g.x + g.width, r.x + r.width) - x0, .height = @max(g.y + g.height, r.y + r.height) - y0 };
        } else {
            s.rect = r;
            s.first = .{ r.x, r.y };
        }
        if (s.box == null) s.box = box;
    }

    fn visit(s: *Seen, box: *const Box, x_in: i32, y_in: i32) void {
        if (s.done) return;
        // One positioned `sticky` where its scroll container holds it,
        // with what it holds, as `offsetTop` sees it.
        var x = x_in;
        var y = y_in;
        if (box.sticky != null) {
            const d = html.page_position.stickyOffset(box, s.viewport);
            x += d[0];
            y += d[1];
        }
        if (box.pseudo == .none and !box.flags.anonymous and box.node == s.node and (box.kind == .block or box.kind == .inline_block)) {
            const at = s.shown(x, y);
            s.rect = s.fragments(x, y, box.width, box.height) orelse .{ .x = at[0], .y = at[1], .width = box.width, .height = box.height };
            s.first = at;
            s.box = box;
            s.done = true;
            return;
        }
        if (box.kind == .block and splits(box, s.node)) s.add(null, .{ .x = x, .y = y, .width = box.width, .height = box.height });
        const was = s.up;
        defer s.up = was;
        var mine: Up = undefined;
        if (box.multicol != null) {
            mine = .{ .box = box, .x = x, .y = y, .up = was };
            s.up = &mine;
        }
        if (box.lines) |ls| {
            const cx = x + box.border[side_left] + box.padding[side_left];
            const cy = y + box.border[side_top] + box.padding[side_top];
            for (ls.lines) |ln| {
                for (ls.fragments[ln.first..][0..ln.count]) |frag| {
                    const b = ls.items[frag.item].box;
                    switch (frag.kind) {
                        .atomic, .out => {
                            const line_up = s.up;
                            s.up = s.upFor(b);
                            s.visit(b, x + b.x, y + b.y);
                            s.up = line_up;
                        },
                        .box => if (b.node == s.node and b.pseudo == .none) s.add(b, .{ .x = cx + frag.x, .y = cy + ln.top + frag.y, .width = frag.width, .height = frag.height }),
                        .text => {},
                    }
                    if (s.done) return;
                }
            }
            return;
        }
        const inner = s.up;
        var child = box.first;
        while (child) |c| : (child = c.next) {
            if (c.kind == .block) {
                s.up = s.upFor(c);
                s.visit(c, x + c.x, y + c.y);
                s.up = inner;
            }
            if (s.done) return;
        }
    }
};

/// Whether `block` splits `node`'s inline box: is in it, in a block
/// that is not.
fn splits(block: *const Box, node: *const Node) bool {
    const own = block.node orelse return false;
    if (own == node or !tree.isInclusiveAncestor(node, own)) return false;
    const parent = block.parent orelse return false;
    const container = parent.node orelse return false;
    return !tree.isInclusiveAncestor(node, container);
}

/// The box a table's wrapper holds its borders in: the table box; any
/// other box itself.
fn edgesBox(b: *const Box) *const Box {
    if (b.part != .wrapper) return b;
    var child = b.first;
    while (child) |c| : (child = c.next) {
        if (c.part == .table) return c;
    }
    return b;
}

/// Whether a box is the containing block of those positioned absolutely
/// in it, as `offsetParent` asks (layout's `holdsAbsolute`).
fn holdsAbsolute(b: *const Box) bool {
    const st = b.style;
    return st.layout.position != .static or st.box.transform_count > 0 or st.box.filter_count > 0 or
        st.layout.will_change.fixed_container or st.layout.will_change.absolute_container;
}

/// Whether a box is the containing block of those positioned `fixed` in
/// it (layout's `holdsFixed`).
fn holdsFixed(b: *const Box) bool {
    const st = b.style;
    const e = st.effects;
    return st.box.transform_count > 0 or !e.translate.none or !e.rotate.none or !e.scale.none or
        e.offset_path.kind != .none or st.box.filter_count > 0 or st.layout.will_change.fixed_container;
}

/// How far what `b` holds reaches on the page, right and down, its own
/// border box first: its scrollable overflow where it does not scroll.
fn reach(b: *const Box, x: i32, y: i32, far: *[2]i32) void {
    far[0] = @max(far[0], x + b.width);
    far[1] = @max(far[1], y + b.height);
    if (b.scroll != null or b.flags.clips) return;
    if (b.lines) |ls| {
        const cx = x + b.border[side_left] + b.padding[side_left];
        const cy = y + b.border[side_top] + b.padding[side_top];
        for (ls.lines) |ln| {
            for (ls.fragments[ln.first..][0..ln.count]) |frag| {
                const k = ls.items[frag.item].box;
                switch (frag.kind) {
                    .atomic, .out => reach(k, x + k.x, y + k.y, far),
                    .box => {
                        far[0] = @max(far[0], cx + frag.x + frag.width);
                        far[1] = @max(far[1], cy + ln.top + frag.y + frag.height);
                    },
                    .text => {
                        far[0] = @max(far[0], cx + frag.x + frag.width);
                        far[1] = @max(far[1], cy + ln.top + ln.height);
                    },
                }
            }
        }
        return;
    }
    var child = b.first;
    while (child) |c| : (child = c.next) {
        if (c.kind == .block) reach(c, x + c.x, y + c.y, far);
    }
}

/// How far what `b` holds reaches on the page leftwards: a `vertical-rl`
/// box's scrollable overflow, whose blocks follow one another that way.
fn reachLeft(b: *const Box, x: i32, near: *i32) void {
    near.* = @min(near.*, x);
    if (b.scroll != null or b.flags.clips) return;
    if (b.lines) |ls| {
        const cx = x + b.border[side_left] + b.padding[side_left];
        for (ls.lines) |ln| {
            for (ls.fragments[ln.first..][0..ln.count]) |frag| {
                const k = ls.items[frag.item].box;
                switch (frag.kind) {
                    .atomic, .out => reachLeft(k, x + k.x, near),
                    .box, .text => near.* = @min(near.*, cx + frag.x),
                }
            }
        }
        return;
    }
    var child = b.first;
    while (child) |c| : (child = c.next) {
        if (c.kind == .block) reachLeft(c, x + c.x, near);
    }
}

/// `display` as `getComputedStyle` writes it.
fn displayText(d: css.Display) []const u8 {
    if (d.box == .none) return "none";
    if (d.box == .contents) return "contents";
    switch (d.internal) {
        .none => {},
        .table_row_group => return "table-row-group",
        .table_header_group => return "table-header-group",
        .table_footer_group => return "table-footer-group",
        .table_row => return "table-row",
        .table_cell => return "table-cell",
        .table_column_group => return "table-column-group",
        .table_column => return "table-column",
        .table_caption => return "table-caption",
        .ruby_base => return "ruby-base",
        .ruby_text => return "ruby-text",
        .ruby_base_container => return "ruby-base-container",
        .ruby_text_container => return "ruby-text-container",
    }
    if (d.list_item) return if (d.outside == .block) "list-item" else "inline list-item";
    return switch (d.outside) {
        .block => switch (d.inside) {
            .flow => "block",
            .flow_root => "flow-root",
            .table => "table",
            .flex => "flex",
            .grid => "grid",
            .ruby => "block ruby",
            .math => "block math",
        },
        .@"inline" => switch (d.inside) {
            .flow => "inline",
            .flow_root => "inline-block",
            .table => "inline-table",
            .flex => "inline-flex",
            .grid => "inline-grid",
            .ruby => "ruby",
            .math => "math",
        },
        .run_in => "run-in",
    };
}

/// A length in 64ths as `getComputedStyle` writes it, less its `px`: at
/// most six significant digits, no zeros at the end.
fn pxText(v: i32, room: []u8) []const u8 {
    if (@rem(v, 64) == 0) return std.fmt.bufPrint(room, "{d}", .{@divExact(v, 64)}) catch "";
    const f = @as(f64, @floatFromInt(v)) / 64;
    var digits: usize = 0;
    var w = @abs(f);
    while (w >= 1) : (w /= 10) digits += 1;
    var places: usize = if (digits >= 6) 0 else 6 - digits;
    if (digits == 0) {
        var x = @abs(f);
        while (x < 0.1 and places < 12) : (x *= 10) places += 1;
    }
    var text: []const u8 = std.fmt.bufPrint(room, "{[v]d:.[p]}", .{ .v = f, .p = places }) catch return "";
    if (mem.indexOfScalar(u8, text, '.') != null) {
        text = mem.trimEnd(u8, text, "0");
        text = mem.trimEnd(u8, text, ".");
    }
    return text;
}

/// An element as a failure names it: its name, and its id or its first
/// class.
fn labelOf(n: *const Node, room: []u8) []const u8 {
    const name = tree.nameOf(n);
    if (tree.attributeValue(n, "id")) |id| return std.fmt.bufPrint(room, "{s}#{s}", .{ name, id }) catch name;
    if (tree.attributeValue(n, "class")) |class| {
        var words = mem.tokenizeAny(u8, class, " \t\n\r\x0C");
        if (words.next()) |word| return std.fmt.bufPrint(room, "{s}.{s}", .{ name, word }) catch name;
    }
    return name;
}

/// A check-layout test's values held against the page laid out, as
/// check-layout-th.js measures it, the ones that are not counted.
const Check = struct {
    page: *page_mod.Page,
    doc: *tree.Doc,
    /// The values that are not as the page has them.
    failed: u32 = 0,
    /// The most one is off, in whole pixels.
    largest: u32 = 0,
    /// The first that is not, told.
    told: [160]u8 = undefined,
    told_len: usize = 0,
    /// Every one that is not printed (`--boxes`).
    verbose: bool = false,

    fn outcome(c: *const Check) Outcome {
        if (c.failed == 0) return .{ .verdict = .pass };
        var o = Outcome{ .verdict = .fail, .pixels = c.failed, .largest = c.largest };
        o.say(c.told[0..c.told_len]);
        return o;
    }

    fn fail(c: *Check, n: *const Node, name: []const u8, comptime fmt: []const u8, args: anytype) void {
        c.failed += 1;
        var label_room: [64]u8 = undefined;
        var room: [160]u8 = undefined;
        const short = if (mem.startsWith(u8, name, "data-expected-")) name["data-expected-".len..] else if (mem.startsWith(u8, name, "data-")) name["data-".len..] else name;
        var what_room: [96]u8 = undefined;
        const what = std.fmt.bufPrint(&what_room, fmt, args) catch "";
        const text = std.fmt.bufPrint(&room, "{s} {s} {s}", .{ labelOf(n, &label_room), short, what }) catch room[0..0];
        if (c.told_len == 0) {
            @memcpy(c.told[0..text.len], text);
            c.told_len = text.len;
        }
        if (c.verbose) std.debug.print("{s}\n", .{text});
    }

    /// `n` and every element it holds.
    fn subtree(c: *Check, n: *const Node) void {
        c.element(n);
        var child = n.first;
        while (child) |k| : (child = k.next) {
            if (k.kind == tree.ELEMENT) c.subtree(k);
        }
    }

    /// `n`'s `data-*` values.
    fn element(c: *Check, n: *const Node) void {
        const attributes = n.attributes orelse return;
        for (attributes[0..n.attribute_count]) |a| {
            const name = mem.span(a.name);
            if (!mem.startsWith(u8, name, "data-") or mem.startsWith(u8, name, "data-test")) continue;
            const key = Key.of(name) orelse {
                c.fail(n, name, "is no key check-layout-th.js knows", .{});
                continue;
            };
            const written = a.value[0..a.length];
            if (written.len == 0 or key == .anchor_polyfill) continue;
            c.value(n, name, key, written);
        }
    }

    fn value(c: *Check, n: *const Node, name: []const u8, key: Key, expected: []const u8) void {
        switch (key) {
            .display => {
                const s = Seen.of(c.page, n);
                const b = s.box orelse return c.fail(n, name, "has no box", .{});
                const got = displayText(b.style.box.display);
                if (!mem.eql(u8, got, expected)) c.fail(n, name, "{s} not {s}", .{ got, expected });
                return;
            },
            .padding_top, .padding_bottom, .padding_left, .padding_right, .margin_top, .margin_bottom, .margin_left, .margin_right => {
                const s = Seen.of(c.page, n);
                const b = s.box orelse return c.fail(n, name, "has no box", .{});
                const v = switch (key) {
                    .padding_top => b.padding[side_top],
                    .padding_bottom => b.padding[side_bottom],
                    .padding_left => b.padding[side_left],
                    .padding_right => b.padding[side_right],
                    .margin_top => b.margin[side_top],
                    .margin_bottom => b.margin[side_bottom],
                    .margin_left => b.margin[side_left],
                    else => b.margin[side_right],
                };
                var room: [32]u8 = undefined;
                const got = pxText(v, &room);
                if (!mem.eql(u8, got, expected)) c.fail(n, name, "{s} not {s}", .{ got, expected });
                return;
            },
            else => {},
        }
        const want = std.fmt.parseFloat(f64, mem.trim(u8, expected, " \t\n\r\x0C")) catch std.math.nan(f64);
        const got = c.measure(n, key) orelse return c.fail(n, name, "undefined not {s}", .{expected});
        if (!std.math.isNan(want) and @abs(got - want) < 1) return;
        if (!std.math.isNan(want)) c.largest = @max(c.largest, @as(u32, @intFromFloat(@min(1e6, @round(@abs(got - want))))));
        c.fail(n, name, "{d} not {s}", .{ got, expected });
    }

    /// What the script reads for `key` on `n`; null where it reads
    /// `undefined`: `offsetWidth` and its kin are an HTML element's.
    fn measure(c: *Check, n: *const Node, key: Key) ?f64 {
        const html_element = n.space == tree.NS_HTML;
        const s = Seen.of(c.page, n);
        const px = struct {
            fn of(v: i32) f64 {
                return @floatFromInt(v);
            }
        }.of;
        switch (key) {
            .width, .height, .offset_x, .offset_y => {
                if (!html_element) return null;
                const r = s.rect orelse return 0;
                const at = c.offset(n, &s);
                return px(switch (key) {
                    .width => snapSize(r.width, at[0]),
                    .height => snapSize(r.height, at[1]),
                    .offset_x => roundPx(at[0]),
                    else => roundPx(at[1]),
                });
            },
            .client_width, .client_height => {
                const size = c.client(n, &s);
                return px(if (key == .client_width) size[0] else size[1]);
            },
            .scroll_width, .scroll_height => {
                const size = c.scrollSize(n, &s);
                return px(if (key == .scroll_width) size[0] else size[1]);
            },
            .rect_width, .rect_height => {
                const r = s.rect orelse return 0;
                return @as(f64, @floatFromInt(if (key == .rect_width) r.width else r.height)) / 64;
            },
            .total_x, .total_y => {
                if (!html_element) return null;
                const at = c.offset(n, &s);
                var edge: i32 = 0;
                if (s.box) |b| {
                    if (b.kind != .@"inline") {
                        const e = edgesBox(b);
                        edge = if (key == .total_x) e.border[side_left] + barLeft(e) else e.border[side_top];
                    }
                }
                return px(roundPx(edge) + roundPx(if (key == .total_x) at[0] else at[1]));
            },
            else => return null,
        }
    }

    fn barLeft(b: *const Box) i32 {
        const sc = b.scroll orelse return 0;
        return if (sc.bar_left) sc.bar_v else 0;
    }

    /// Whether `n` is what the viewport's sizes are read from: the root,
    /// or in quirks mode the body.
    fn isViewport(c: *const Check, n: *const Node) bool {
        if (c.doc.public.quirks == sdk.html.HTMLQ_QUIRKS) return tree.isHtml(n, .body);
        return c.doc.public.root == n;
    }

    /// `offsetParent`, as Chrome finds it: the nearest element above
    /// that holds boxes positioned absolutely, the body, or for one not
    /// positioned a table or a cell; none for the root and the body; for
    /// one `fixed` the element that holds it - a transformed one -, none
    /// where that is the viewport.
    fn offsetParent(c: *Check, n: *const Node, own: *const Seen) ?*const Node {
        if (c.doc.public.root == n or tree.isHtml(n, .body)) return null;
        const box = own.box orelse return null;
        const position = box.style.layout.position;
        if (position == .fixed) {
            var up = n.parent;
            while (up) |a| : (up = a.parent) {
                if (a.kind != tree.ELEMENT) return null;
                const s = Seen.of(c.page, a);
                if (s.box) |b| {
                    if (holdsFixed(b)) return a;
                }
            }
            return null;
        }
        var at = n.parent;
        while (at) |a| : (at = a.parent) {
            if (a.kind != tree.ELEMENT) return null;
            const s = Seen.of(c.page, a);
            if (s.box) |b| {
                if (holdsAbsolute(b)) return a;
            }
            if (tree.isHtml(a, .body)) return a;
            if (position == .static and (tree.isHtml(a, .table) or tree.isHtml(a, .td) or tree.isHtml(a, .th))) return a;
        }
        return null;
    }

    /// `offsetLeft` and `offsetTop` in 64ths, not rounded: from the
    /// offset parent's padding box, as Chrome has them - from the root's
    /// border box for a body not positioned, from the first part of an
    /// inline box.
    fn offset(c: *Check, n: *const Node, own: *const Seen) [2]i32 {
        if (tree.isHtml(n, .body)) return .{ 0, 0 };
        if (own.rect == null) return .{ 0, 0 };
        const at = own.first;
        const parent = c.offsetParent(n, own) orelse return at;
        const p = Seen.of(c.page, parent);
        const pb = p.box orelse return at;
        if (tree.isHtml(parent, .body)) {
            if (pb.style.layout.position == .static) {
                const root_node = c.doc.public.root orelse return at;
                const r = Seen.of(c.page, root_node);
                return .{ at[0] - r.first[0], at[1] - r.first[1] };
            }
            return .{ at[0] - p.first[0], at[1] - p.first[1] };
        }
        if (pb.kind == .@"inline") return .{ at[0] - p.first[0], at[1] - p.first[1] };
        const e = edgesBox(pb);
        return .{ at[0] - p.first[0] - e.border[side_left], at[1] - p.first[1] - e.border[side_top] };
    }

    /// `clientWidth` and `clientHeight`: the padding box less the scroll
    /// bars, snapped; a table's border box, as Chrome has it; the
    /// viewport's for the root.
    fn client(c: *Check, n: *const Node, s: *const Seen) [2]i32 {
        if (c.isViewport(n)) {
            const v = c.page.nodeScroll(null) orelse return .{ 0, 0 };
            return .{ roundPx(v.view_width), roundPx(v.view_height) };
        }
        const size = clientSize(s) orelse return .{ 0, 0 };
        return .{ snapSize(size[0], size[2]), snapSize(size[1], size[3]) };
    }

    /// The client box's size and where it starts, in 64ths.
    fn clientSize(s: *const Seen) ?[4]i32 {
        const b = s.box orelse return null;
        if (b.kind == .@"inline") return null;
        const r = s.rect.?;
        if (b.part == .wrapper) return .{ r.width, r.height, r.x, r.y };
        const bar_v = if (b.scroll) |sc| sc.bar_v else 0;
        const bar_h = if (b.scroll) |sc| sc.bar_h else 0;
        return .{
            b.width - b.border[side_left] - b.border[side_right] - bar_v,
            b.height - b.border[side_top] - b.border[side_bottom] - bar_h,
            r.x + b.border[side_left] + barLeft(b),
            r.y + b.border[side_top],
        };
    }

    /// `scrollWidth` and `scrollHeight`: the scrollable overflow - what
    /// a box that scrolls keeps of it, how far what one that does not
    /// holds reaches from its padding box -, at least its client box;
    /// the page's for the root.
    fn scrollSize(c: *Check, n: *const Node, s: *const Seen) [2]i32 {
        if (c.isViewport(n)) {
            const v = c.page.nodeScroll(null) orelse return .{ 0, 0 };
            return .{ roundPx(v.width), roundPx(v.height) };
        }
        const size = clientSize(s) orelse return .{ 0, 0 };
        const b = edgesBox(s.box.?);
        var w = size[0];
        var h = size[1];
        if (b.scroll) |sc| {
            w = @max(w, sc.width);
            h = @max(h, sc.height);
        } else {
            const r = s.rect.?;
            const bx = if (b == s.box.?) r.x else r.x + b.x;
            const by = if (b == s.box.?) r.y else r.y + b.y;
            var far = [2]i32{ bx + b.width, by + b.height };
            reach(b, bx, by, &far);
            w = @max(w, far[0] - (bx + b.border[side_left]));
            h = @max(h, far[1] - (by + b.border[side_top]));
            // A `vertical-rl` box's overflow is scrolled to leftwards,
            // from its padding box's right.
            if (b.frame == .rl) {
                var near = bx;
                reachLeft(b, bx, &near);
                w = @max(size[0], bx + b.width - b.border[side_right] - near);
            }
        }
        return .{ snapSize(w, size[2]), snapSize(h, size[3]) };
    }
};

/// A check-layout test: the page laid out once, and the `data-*` values
/// of the elements each `checkLayout()` names - each, its parent, and
/// every element it holds - held against it. It passes when every value
/// is within a pixel, a computed style's the same.
fn checkLayout(ctx: *Context, doc: *tree.Doc, path: []const u8, calls: *const Calls) Outcome {
    ctx.page = path;
    var styler = Styler{};
    const page = page_mod.Page.create(page_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = ctx.fonts.fonts(),
        .unicode_base = ctx.unicode_base,
        .settings = .{ .font_hook = &ctx.fonts.hook, .workers = styling_workers },
        .fetch = ctx.fetcher(),
        .pictures = ctx.pictureSeam(),
        .media = ctx.mediaSeam(),
        .paths = ctx.pathSeam(),
        .hyphenation = ctx.hyphenationSeam(),
    }) catch |e| return .of(.@"error", @errorName(e));
    defer page.destroy();
    ctx.fonts.enter(page);
    defer ctx.fonts.enter(null);
    page.layOut(ctx.width, ctx.height) catch |e| return .of(.@"error", @errorName(e));
    if (ctx.boxes) {
        if (page.root) |root| dumpBox(root, root.x, root.y, 0);
    }
    var check = Check{ .page = page, .doc = doc, .verbose = ctx.boxes };
    for (calls.lists[0..calls.count]) |list| {
        const count = selectAll(doc, list, &.{}) orelse return .of(.@"error", "selector not read");
        const found = gpa.alloc(*Node, count) catch return .of(.@"error", "no memory");
        defer gpa.free(found);
        _ = selectAll(doc, list, found);
        for (found) |n| {
            if (n.parent) |p| {
                if (p.kind == tree.ELEMENT) check.element(p);
            }
            check.subtree(n);
        }
    }
    return check.outcome();
}

// --- a folder -------------------------------------------------------------------------

fn earlierName(_: void, one: []const u8, other: []const u8) bool {
    return mem.lessThan(u8, one, other);
}

/// Whether a file is to be looked at as a test: a page outside the
/// directories of what tests share, that names a reference or loads
/// check-layout-th.js.
fn maybeTest(dir_path: []const u8, name: []const u8, bytes: []const u8) bool {
    if (!isPage(name)) return false;
    var parts = mem.tokenizeScalar(u8, dir_path, '/');
    while (parts.next()) |part| {
        for ([_][]const u8{ "support", "reference", "resources", "crashtests", "tools" }) |shared| {
            if (mem.eql(u8, part, shared)) return false;
        }
    }
    return containsMatch(bytes) or mem.indexOf(u8, bytes, "check-layout-th.js") != null;
}

/// Whether `bytes` say `match` in any case: a page that names no
/// reference does not.
fn containsMatch(bytes: []const u8) bool {
    if (bytes.len < 5) return false;
    for (0..bytes.len - 4) |at| {
        if (ascii.eqlIgnoreCase(bytes[at..][0..5], "match")) return true;
    }
    return false;
}

fn runFolder(ctx: *Context, arena: std.mem.Allocator, folder: []const u8, report_path: []const u8) !void {
    const cwd = Io.Dir.cwd();
    const start = try std.fs.path.join(arena, &.{ ctx.root, folder });
    var dir = cwd.openDir(ctx.io, start, .{ .iterate = true }) catch |e| fatal("{s}: {t}", .{ start, e });
    defer dir.close(ctx.io);
    var names: std.ArrayList([]const u8) = .empty;
    var walker = try dir.walk(arena);
    defer walker.deinit();
    while (try walker.next(ctx.io)) |entry| {
        if (entry.kind != .file or !isPage(entry.basename)) continue;
        try names.append(arena, try arena.dupe(u8, entry.path));
    }
    mem.sort([]const u8, names.items, {}, earlierName);

    var report: std.ArrayList(u8) = .empty;
    try report.print(arena, "# {s}\n", .{folder});
    for (names.items) |name| {
        const path = try std.fmt.allocPrint(arena, "/{s}/{s}", .{ folder, name });
        const bytes = ctx.read(path) orelse continue;
        const candidate = maybeTest(std.fs.path.dirname(name) orelse "", std.fs.path.basename(name), bytes);
        gpa.free(bytes);
        if (!candidate) continue;
        const outcome = runIsolated(ctx, path);
        if (outcome.verdict == .none) continue;
        try report.print(arena, "{t} {d} {d} {s} {s}\n", .{ outcome.verdict, outcome.pixels, outcome.largest, path[1..], outcome.reason() });
    }
    cwd.writeFile(ctx.io, .{ .sub_path = report_path, .data = report.items }) catch |e| fatal("{s}: {t}", .{ report_path, e });
}

// --- the summary ----------------------------------------------------------------------

const Count = struct {
    name: []const u8,
    pass: u32 = 0,
    fail: u32 = 0,
    skip: u32 = 0,
    broken: u32 = 0,
    /// The tests run that Chrome passes, and of them those that pass.
    chrome_run: u32 = 0,
    chrome_pass: u32 = 0,

    fn run(c: Count) u32 {
        return c.pass + c.fail + c.broken;
    }
};

/// The Chrome whose verdicts `--chrome`'s list holds.
const chrome_version = "159";

fn percent(part: u32, whole: u32) f64 {
    if (whole == 0) return 0;
    return @as(f64, @floatFromInt(part)) * 100 / @as(f64, @floatFromInt(whole));
}

fn earlierCount(_: void, one: Count, other: Count) bool {
    return mem.lessThan(u8, one.name, other.name);
}

fn summarize(io: Io, arena: std.mem.Allocator, list_path: []const u8, chrome_path: ?[]const u8, reports_path: []const u8, write: bool) !void {
    const cwd = Io.Dir.cwd();
    const list = cwd.readFileAlloc(io, list_path, arena, .limited(16 << 20)) catch "";
    // The tests Chrome fails, set aside in the second count.
    var chrome_fails: std.StringHashMapUnmanaged(void) = .empty;
    if (chrome_path) |path| {
        const fails = cwd.readFileAlloc(io, path, arena, .limited(16 << 20)) catch |e| fatal("{s}: {t}", .{ path, e });
        var fail_lines = mem.tokenizeAny(u8, fails, "\r\n");
        while (fail_lines.next()) |line| {
            const test_path = mem.trim(u8, line, " \t");
            if (test_path.len == 0 or test_path[0] == '#') continue;
            try chrome_fails.put(arena, test_path, {});
        }
    }
    var known: std.StringHashMapUnmanaged(bool) = .empty;
    var header: std.ArrayList(u8) = .empty;
    var lines = mem.tokenizeAny(u8, list, "\r\n");
    while (lines.next()) |line| {
        const path = mem.trim(u8, line, " \t");
        if (path.len == 0) continue;
        if (path[0] == '#') {
            try header.appendSlice(arena, line);
            try header.append(arena, '\n');
            continue;
        }
        try known.put(arena, path, false);
    }

    var counts: std.ArrayList(Count) = .empty;
    var worse: std.ArrayList([]const u8) = .empty;
    var better: std.ArrayList([]const u8) = .empty;
    var broken: std.ArrayList([]const u8) = .empty;
    var passing: std.ArrayList([]const u8) = .empty;
    var total = Count{ .name = "" };
    var reports = cwd.openDir(io, reports_path, .{ .iterate = true }) catch |e| fatal("{s}: {t}", .{ reports_path, e });
    defer reports.close(io);
    var walker = try reports.walk(arena);
    defer walker.deinit();
    while (try walker.next(io)) |entry| {
        if (entry.kind != .file) continue;
        const report = reports.readFileAlloc(io, entry.path, arena, .limited(64 << 20)) catch |e| fatal("{s}: {t}", .{ entry.path, e });
        var report_lines = mem.tokenizeScalar(u8, report, '\n');
        var count = Count{ .name = try arena.dupe(u8, entry.basename) };
        while (report_lines.next()) |line| {
            if (line[0] == '#') {
                count.name = mem.trim(u8, line[1..], " ");
                continue;
            }
            var fields = mem.splitScalar(u8, line, ' ');
            const verdict = std.meta.stringToEnum(Verdict, fields.first()) orelse continue;
            _ = fields.next();
            _ = fields.next();
            const path = fields.next() orelse continue;
            switch (verdict) {
                .pass => {
                    count.pass += 1;
                    try passing.append(arena, path);
                },
                .fail => count.fail += 1,
                .skip, .none => count.skip += 1,
                .crash, .timeout, .@"error" => {
                    count.broken += 1;
                    try broken.append(arena, line);
                },
            }
            if (verdict != .skip and verdict != .none and !chrome_fails.contains(path)) {
                count.chrome_run += 1;
                if (verdict == .pass) count.chrome_pass += 1;
            }
            if (known.getPtr(path)) |seen| {
                seen.* = true;
                if (verdict != .pass and verdict != .skip) try worse.append(arena, line);
            } else if (verdict == .pass) {
                try better.append(arena, path);
            }
        }
        total.pass += count.pass;
        total.fail += count.fail;
        total.skip += count.skip;
        total.broken += count.broken;
        total.chrome_run += count.chrome_run;
        total.chrome_pass += count.chrome_pass;
        try counts.append(arena, count);
    }
    mem.sort(Count, counts.items, {}, earlierCount);
    std.debug.print("{d} of {d} reftests pass, {d} not run ({d} crashed, timed out or in error)\n", .{ total.pass, total.run(), total.skip, total.broken });
    if (chrome_path != null) std.debug.print("{d} of {d} reftests Chrome " ++ chrome_version ++ " passes pass ({d:.1} %)\n", .{ total.chrome_pass, total.chrome_run, percent(total.chrome_pass, total.chrome_run) });
    for (counts.items) |c| {
        std.debug.print("  {s:<32} {d:>5} of {d:>5}  {d:>5.1}%   {d:>4} not run", .{ c.name, c.pass, c.run(), percent(c.pass, c.run()), c.skip });
        if (chrome_path != null) std.debug.print("   {d:>5} of {d:>5} Chrome passes  {d:>5.1}%", .{ c.chrome_pass, c.chrome_run, percent(c.chrome_pass, c.chrome_run) });
        std.debug.print("\n", .{});
    }
    if (broken.items.len != 0) {
        std.debug.print("crashed, timed out or in error:\n", .{});
        for (broken.items) |line| std.debug.print("  {s}\n", .{line});
    }
    if (write) {
        mem.sort([]const u8, passing.items, {}, earlierName);
        var out: std.ArrayList(u8) = .empty;
        try out.appendSlice(arena, header.items);
        for (passing.items) |path| try out.print(arena, "{s}\n", .{path});
        cwd.writeFile(io, .{ .sub_path = list_path, .data = out.items }) catch |e| fatal("{s}: {t}", .{ list_path, e });
        std.debug.print("{s}: {d} tests that pass\n", .{ list_path, passing.items.len });
        return;
    }
    if (better.items.len != 0) {
        std.debug.print("{d} pass now and are not on {s} (--write puts them there):\n", .{ better.items.len, list_path });
        for (better.items[0..@min(better.items.len, 40)]) |path| std.debug.print("  {s}\n", .{path});
        if (better.items.len > 40) std.debug.print("  ... and {d} more\n", .{better.items.len - 40});
    }
    var stale = known.iterator();
    var named_stale = false;
    while (stale.next()) |entry| {
        if (entry.value_ptr.*) continue;
        if (!named_stale) std.debug.print("on {s} and in no report:\n", .{list_path});
        named_stale = true;
        std.debug.print("  {s}\n", .{entry.key_ptr.*});
    }
    if (worse.items.len != 0) {
        std.debug.print("on {s} and passing no more - verdict, pixels, largest difference, test, why:\n", .{list_path});
        for (worse.items) |line| std.debug.print("  {s}\n", .{line});
        std.process.exit(1);
    }
}

// --- the corpus -----------------------------------------------------------------------

/// An element's box as Chrome had it, in pixels.
const Chromed = struct {
    name: []const u8,
    display: []const u8,
    float: []const u8,
    box: [4]f64,
};

/// How near a page of the corpus came to Chrome's.
const Near = struct {
    /// The elements in both trees, those with a box in either, and those
    /// whose box is within a pixel of Chrome's on each side.
    elements: u32 = 0,
    boxed: u32 = 0,
    within: u32 = 0,
    /// What the page uses that a later row lays out, by Chrome's styles.
    floats: u32 = 0,
    flex: u32 = 0,
    grid: u32 = 0,
    tables: u32 = 0,
    /// The element at which the two trees part, where they do.
    parted: ?usize = null,
};

/// The element after `n` under `top` in document order, as Chrome's
/// `getElementsByTagName('*')` has them: a template's contents and a
/// shadow root's are not in the document's tree.
fn nextElement(n: *const Node, top: *const Node) ?*Node {
    var at: *const Node = n;
    var down = n == top or (n.kind == tree.ELEMENT and !tree.isHtml(n, .template));
    while (true) {
        if (down) {
            if (at.first) |child| {
                if (child.kind == tree.ELEMENT) return child;
                at = child;
                down = false;
                continue;
            }
        }
        while (at != top) {
            if (at.next) |sibling| {
                at = sibling;
                break;
            }
            at = at.parent orelse return null;
        } else return null;
        if (at.kind == tree.ELEMENT) return @constCast(at);
        down = false;
    }
}

/// The page in `dir` laid out as Chrome laid it out - at its size, its
/// text measured as Chrome measured it - and its elements' boxes held
/// against Chrome's (`boxes.txt`, scripts/fetch-html-corpus.py).
/// `--sizes`: `--detail` names the boxes whose size is not within a
/// pixel of Chrome's as well.
var detail_sizes = false;

fn nearOf(ctx: *Context, arena: std.mem.Allocator, dir: []const u8, detail: bool) !Near {
    const cwd = Io.Dir.cwd();
    const boxes_path = try std.fs.path.join(arena, &.{ dir, "boxes.txt" });
    const text = try cwd.readFileAlloc(ctx.io, boxes_path, arena, .limited(64 << 20));
    var lines = mem.tokenizeScalar(u8, text, '\n');
    var size = [2]u32{ 1280, 1000 };
    var chromed: std.ArrayList(Chromed) = .empty;
    while (lines.next()) |line| {
        var fields = mem.tokenizeScalar(u8, line, ' ');
        const first = fields.next() orelse continue;
        if (mem.eql(u8, first, "#")) {
            size[0] = std.fmt.parseInt(u32, fields.next() orelse "1280", 10) catch 1280;
            size[1] = std.fmt.parseInt(u32, fields.next() orelse "1000", 10) catch 1000;
            continue;
        }
        var c = Chromed{ .name = fields.next() orelse "", .display = fields.next() orelse "", .float = fields.next() orelse "", .box = .{ 0, 0, 0, 0 } };
        for (&c.box) |*v| v.* = std.fmt.parseFloat(f64, fields.next() orelse "0") catch 0;
        try chromed.append(arena, c);
    }

    ctx.root = dir;
    ctx.page = "/page.html";
    const bytes = ctx.read("/page.html") orelse fatal("{s}/page.html: not read", .{dir});
    defer gpa.free(bytes);
    const parsed = try parse.parse(page_memory, bytes, .{});
    const doc = parsed.doc;
    defer doc.destroy();
    var styler = Styler{};
    const page = try page_mod.Page.create(page_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = ctx.fonts.fonts(),
        .unicode_base = ctx.unicode_base,
        .settings = .{ .font_hook = &ctx.fonts.hook, .workers = styling_workers },
        .fetch = ctx.fetcher(),
        .pictures = ctx.pictureSeam(),
        .media = ctx.mediaSeam(),
        .paths = ctx.pathSeam(),
        .hyphenation = ctx.hyphenationSeam(),
    });
    defer page.destroy();
    ctx.fonts.enter(page);
    defer ctx.fonts.enter(null);
    try page.layOut(size[0], size[1]);

    var near = Near{};
    var shown: u32 = 0;
    var sized_shown: u32 = 0;
    const top = doc.public.node;
    var index: usize = 0;
    var at = nextElement(top, top);
    while (at) |n| : ({
        at = nextElement(n, top);
        index += 1;
    }) {
        const name = if (n.name) |nm| mem.span(nm) else "";
        if (index >= chromed.items.len or !ascii.eqlIgnoreCase(name, chromed.items[index].name)) {
            near.parted = index;
            if (detail) std.debug.print("    the trees part at element {d}: ours <{s}>, Chrome's <{s}>\n", .{ index, name, if (index < chromed.items.len) chromed.items[index].name else "" });
            break;
        }
        const c = chromed.items[index];
        near.elements += 1;
        if (mem.eql(u8, c.float, "left") or mem.eql(u8, c.float, "right")) near.floats += 1;
        if (mem.endsWith(u8, c.display, "flex")) near.flex += 1;
        if (mem.endsWith(u8, c.display, "grid")) near.grid += 1;
        if (mem.eql(u8, c.display, "table")) near.tables += 1;
        var ours = [4]f64{ 0, 0, 0, 0 };
        if (page.nodeSeenBox(n)) |r| {
            for (&ours, [4]i32{ r.x, r.y, r.width, r.height }) |*o, v| o.* = @as(f64, @floatFromInt(v)) / unit;
        }
        const has_box = c.box[2] > 0 or c.box[3] > 0 or ours[2] > 0 or ours[3] > 0;
        if (!has_box) continue;
        near.boxed += 1;
        var close = true;
        for (ours, c.box) |o, t| {
            if (@abs(o - t) > 1) close = false;
        }
        const sized = @abs(ours[2] - c.box[2]) <= 1 and @abs(ours[3] - c.box[3]) <= 1;
        if (close) {
            near.within += 1;
        } else if (detail and detail_sizes and !sized and sized_shown < 40) {
            sized_shown += 1;
            std.debug.print("    size #{d} <{s}> {s}: ours {d:.1} {d:.1} {d:.1} {d:.1}, Chrome's {d:.1} {d:.1} {d:.1} {d:.1}\n", .{ index, name, c.display, ours[0], ours[1], ours[2], ours[3], c.box[0], c.box[1], c.box[2], c.box[3] });
        } else if (detail and shown < 12) {
            shown += 1;
            std.debug.print("    #{d} <{s}> {s}: ours {d:.1} {d:.1} {d:.1} {d:.1}, Chrome's {d:.1} {d:.1} {d:.1} {d:.1}\n", .{ index, name, c.display, ours[0], ours[1], ours[2], ours[3], c.box[0], c.box[1], c.box[2], c.box[3] });
        }
    }
    return near;
}

/// --corpus: every page of the corpus in `dir` that Chrome laid out, a
/// line each: its boxes within a pixel of Chrome's, and what it uses
/// that a later row lays out.
/// `--memory`: what a page holds and how long it takes, part by part,
/// and its first links hovered, in place of its boxes against Chrome's.
var corpus_memory = false;
/// `--hover-all`: with `--memory`, every element hovered.
var hover_all = false;

/// The time for the engine's `Options.clock`.
var clock_io: Io = undefined;

/// unicode.library on the host's exec, which the shaping of a text and
/// its levels ask what each character is: `Context.unicode_base`, for
/// the font calls that get no context.
var host_unicode: *UnicodeBase = undefined;

fn hostClock() u64 {
    return @intCast(Io.Timestamp.now(clock_io, .awake).nanoseconds);
}

fn kib(bytes: usize) f64 {
    return @as(f64, @floatFromInt(bytes)) / 1024;
}

fn ms(ns: u64) f64 {
    return @as(f64, @floatFromInt(ns)) / 1e6;
}

/// The bytes a list's room takes.
fn roomOf(list: anytype) usize {
    return list.room.len * @sizeOf(@typeInfo(@TypeOf(list.room)).pointer.child);
}

/// A corpus page read, made a page and laid out at the size Chrome laid
/// it out at, twice: the memory each part holds - the document's tree,
/// the style sheets, the styles, the boxes, what layout leaves, the
/// display list, the pictures - and the time each step takes. The host's
/// fonts are not counted.
fn memoryOf(ctx: *Context, arena: std.mem.Allocator, dir: []const u8, name: []const u8) !void {
    const cwd = Io.Dir.cwd();
    const boxes_path = try std.fs.path.join(arena, &.{ dir, "boxes.txt" });
    const text = try cwd.readFileAlloc(ctx.io, boxes_path, arena, .limited(64 << 20));
    var size = [2]u32{ 1280, 1000 };
    if (mem.startsWith(u8, text, "# ")) {
        var fields = mem.tokenizeAny(u8, text[2..], " \n");
        size[0] = std.fmt.parseInt(u32, fields.next() orelse "1280", 10) catch 1280;
        size[1] = std.fmt.parseInt(u32, fields.next() orelse "1000", 10) catch 1000;
    }
    ctx.root = dir;
    ctx.page = "/page.html";
    const bytes = ctx.read("/page.html") orelse fatal("{s}/page.html: not read", .{dir});
    defer gpa.free(bytes);
    const base = [3]usize{ page_live, css_live, draw_live };

    var t = hostClock();
    const parsed = try parse.parse(page_memory, bytes, .{});
    const parse_ns = hostClock() - t;
    const doc = parsed.doc;
    defer doc.destroy();
    const in_tree = page_live - base[0];

    var styler = Styler{};
    t = hostClock();
    const page = try page_mod.Page.create(page_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = ctx.fonts.fonts(),
        .unicode_base = ctx.unicode_base,
        .settings = .{ .font_hook = &ctx.fonts.hook, .workers = styling_workers },
        .fetch = ctx.fetcher(),
        .pictures = ctx.pictureSeam(),
        .media = ctx.mediaSeam(),
        .paths = ctx.pathSeam(),
        .hyphenation = ctx.hyphenationSeam(),
        .clock = hostClock,
    });
    const create_ns = hostClock() - t;
    defer page.destroy();
    const sheets = css_live - base[1];
    const made = page_live - base[0] - in_tree;
    ctx.fonts.enter(page);
    defer ctx.fonts.enter(null);

    t = hostClock();
    try page.layOut(size[0], size[1]);
    const first_ns = hostClock() - t;
    const first = page.took;
    t = hostClock();
    try page.layOut(size[0], size[1]);
    const again_ns = hostClock() - t;
    const again = page.took;

    const styles = css_live - base[1] - sheets;
    const boxes = page.boxes.held();
    const results = page.results.held();
    const display = roomOf(page.display) + roomOf(page.fx.effects) + roomOf(page.fx.stops) + roomOf(page.fx.filters) + roomOf(page.fx.points) + roomOf(page.fx.masks) + roomOf(page.units) + roomOf(page.unit_links);
    const laid = page_live - base[0] - in_tree - made;
    const other = laid -| (boxes + results + display);
    std.debug.print("  {s:<18} {d}x{d}: {d} bytes, {d} items in the display list\n", .{ name, size[0], size[1], bytes.len, page.display.len });
    std.debug.print("    memory, KB: tree {d:.0}, sheets {d:.0} (page {d:.0}), styles {d:.0}, boxes {d:.0}, layout's {d:.0}, display list {d:.0}, else {d:.0}, pictures {d:.0}; in all {d:.0}\n", .{
        kib(in_tree),             kib(sheets),                                                         kib(made), kib(styles), kib(boxes), kib(results), kib(display), kib(other),
        kib(draw_live - base[2]), kib(page_live - base[0] + css_live - base[1] + draw_live - base[2]),
    });
    std.debug.print("    time, ms: parsed {d:.1}, page made {d:.1}; laid out {d:.1} (styled {d:.1}, laid out {d:.1}, painted {d:.1}), again {d:.1} ({d:.1}, {d:.1}, {d:.1})\n", .{
        ms(parse_ns), ms(create_ns), ms(first_ns), ms(first[0]), ms(first[1]), ms(first[2]),
        ms(again_ns), ms(again[0]),  ms(again[1]), ms(again[2]),
    });
    try hoverLinks(ctx, page, &doc.public);
}

/// The first links of a page hovered one after another, as a reader's
/// pointer goes over them, and left: how long each took, and how many
/// were painted again, laid out again, or changed nothing drawn
/// (`Page.setState`). Each part damaged held against the display lists
/// before and after compared whole, and where it is less than theirs,
/// against the viewport drawn before and after.
fn hoverLinks(ctx: *Context, page: *page_mod.Page, document: *const html.tree.Document) !void {
    const most: usize = if (hover_all) std.math.maxInt(usize) else 30;
    var counts = [3]usize{ 0, 0, 0 };
    var took = [3]u64{ 0, 0, 0 };
    // Of those painted again, how many damaged a part, and how high.
    var parts: usize = 0;
    var unchanged: usize = 0;
    var rows: i64 = 0;
    // The lists compared whole: as large, larger than they say, what
    // they cannot say, and less; how long they took. Of those less or
    // not said, the pixels drawn: as they were outside, or not.
    var held = [4]usize{ 0, 0, 0, 0 };
    var whole_ns: u64 = 0;
    var drawn = [2]usize{ 0, 0 };
    // Of those painted again, how many had their groups set as they are,
    // and of those, how many drew otherwise than laid out again.
    var set_count: usize = 0;
    var set_unlike: usize = 0;
    const v = page.viewport orelse return;
    var rasters = [2]Raster{ try Raster.init(v[0], v[1]), try Raster.init(v[0], v[1]) };
    defer for (&rasters) |*r| r.deinit();
    var last: ?*const html.tree.Node = null;
    var hovered: usize = 0;
    var at: ?*const html.tree.Node = document.node;
    while (at) |n| : (at = tree.nextInTree(n, document.node)) {
        if (hovered == most) break;
        if (n.kind != tree.ELEMENT) continue;
        if (!hover_all and (tree.tagIn(n) != .a or tree.attributeValue(n, "href") == null)) continue;
        // Every element: the viewport scrolled to it, its pixels drawn.
        if (hover_all) if (page.nodeSeenBox(n)) |r| {
            _ = try page.scrollNode(null, 0, @max(0, r.y - 100 * 64) & ~@as(i32, 63));
        };
        // The list drawn before: the one kept to compare with where the
        // page is painted again (`Page.repaint`).
        const drawn_before = page.display.items();
        const t = hostClock();
        _ = try page.setState(n, sdk.html.HTMLSTATE_HOVER, sdk.html.HTMLSTATE_HOVER);
        const i = @intFromEnum(page.redrawn);
        // The list kept is the one drawn before where the page was
        // painted again; where it was only set in place (`Page.moved`),
        // one painted earlier.
        const spare_fresh = drawn_before.len == 0 or (page.spare.items().ptr == drawn_before.ptr and page.spare.items().len == drawn_before.len);
        counts[i] += 1;
        took[i] += hostClock() - t;
        if (page.redrawn == .painted and page.moves.count > 0) {
            // Its groups set as they are: drawn as they were and as they
            // are, and held against the page laid out again whole.
            set_count += 1;
            const outside = changedOutside(ctx, page, &rasters);
            drawn[@intFromBool(outside != null)] += 1;
            if (outside) |o| std.debug.print("      MISSED hovering <{s} id={s} class={s}> {d}: groups set, {any}; a pixel changed at {d},{d}, {d} in all\n", .{
                tree.nameOf(n), tree.attributeValue(n, "id") orelse "", tree.attributeValue(n, "class") orelse "", hovered, page.changed, o[0], o[1], o[2],
            });
            try page.layOut(v[0], v[1]);
            @memset(rasters[0].pens, 0xFFFFFFFF);
            drawList(&rasters[0], &ctx.fonts, page.display.items(), &page.fx, page.view, .{ &.{}, &.{} });
            if (!mem.eql(u32, rasters[0].pens, rasters[1].pens)) {
                set_unlike += 1;
                std.debug.print("      MISSED hovering <{s} id={s} class={s}> {d}: groups set otherwise than the page laid out again draws them\n", .{
                    tree.nameOf(n), tree.attributeValue(n, "id") orelse "", tree.attributeValue(n, "class") orelse "", hovered,
                });
            }
        } else if (page.redrawn == .painted and page.moved_apart and !spare_fresh) {
            // The list set in place with no group in it to set
            // (`Page.moved`) and not painted again: nothing in it drawn
            // otherwise - the list kept from before is one painted
            // earlier, not the one before (`Page.repaint`). Where the
            // state painted it again and a transition it started was set
            // in place, the lists are compared as below.
            unchanged += 1;
            held[0] += 1;
        } else if (page.redrawn == .painted) {
            switch (page.changed) {
                .part => |p| {
                    parts += 1;
                    rows += p[3] - p[1];
                },
                .nothing => unchanged += 1,
                .all => {},
            }
            const w = hostClock();
            const whole = page_mod.damage_mod.between(page.spare.items(), &page.spare_fx, page.display.items(), &page.fx, page.viewportRect());
            whole_ns += hostClock() - w;
            const k = heldAgainst(page.changed, whole);
            held[k] += 1;
            if (k >= 2) {
                const outside = changedOutside(ctx, page, &rasters);
                drawn[@intFromBool(outside != null)] += 1;
                if (outside) |o| std.debug.print("      MISSED hovering <{s} id={s} class={s}> {d}: {any}, the lists whole {any}; a pixel changed at {d},{d}, {d} in all\n", .{
                    tree.nameOf(n), tree.attributeValue(n, "id") orelse "", tree.attributeValue(n, "class") orelse "", hovered, page.changed, whole, o[0], o[1], o[2],
                });
            }
        }
        hovered += 1;
        last = n;
    }
    if (last) |n| _ = try page.setState(n, sdk.html.HTMLSTATE_HOVER, 0);
    if (hovered == 0) return;
    std.debug.print("    {d} {s} hovered: {d} changed nothing drawn ({d:.2} ms each), {d} painted again ({d:.2} ms), {d} laid out again ({d:.1} ms)\n", .{
        hovered,
        if (hover_all) "elements" else "links",
        counts[0],
        ms(took[0]) / @as(f64, @floatFromInt(@max(counts[0], 1))),
        counts[1],
        ms(took[1]) / @as(f64, @floatFromInt(@max(counts[1], 1))),
        counts[2],
        ms(took[2]) / @as(f64, @floatFromInt(@max(counts[2], 1))),
    });
    if (counts[1] > 0) std.debug.print("      of those painted again, {d} damaged a part, {d} pixels high on average, {d} drew the same after all, {d} the whole page\n", .{ parts, @divTrunc(rows, @as(i64, @intCast(@max(parts, 1)))), unchanged, counts[1] - parts - unchanged });
    if (counts[1] > 0) std.debug.print("      held against the lists compared whole ({d:.2} ms each): {d} as large, {d} larger, {d} where they cannot say, {d} less; of those two, drawn: {d} as they were outside, {d} MISSED\n", .{
        ms(whole_ns) / @as(f64, @floatFromInt(counts[1])), held[0], held[1], held[2], held[3], drawn[0], drawn[1],
    });
    if (set_count > 0) std.debug.print("      of those, {d} set their groups as they are, not painted again; {d} drew otherwise than laid out again\n", .{ set_count, set_unlike });
}

/// The viewport drawn as the page's display list before its last
/// `repaint` drew it (`Page.spare`, or its groups as they were where it
/// set them as they are: `Page.moves`) and as it draws it now: the
/// first pixel that changed outside the part it damaged, in the page's
/// pixels, and how many did; null where none.
fn changedOutside(ctx: *Context, page: *page_mod.Page, rasters: *[2]Raster) ?[3]i32 {
    if (page.moves.count > 0) {
        // The groups as they were first, then as they are again.
        for (rasters) |*r| {
            swapMoves(page);
            @memset(r.pens, 0xFFFFFFFF);
            drawList(r, &ctx.fonts, page.display.items(), &page.fx, page.view, .{ &.{}, &.{} });
        }
    } else {
        const lists = [2][]const paint.Item{ page.spare.items(), page.display.items() };
        const stores = [2]*const effects.Store{ &page.spare_fx, &page.fx };
        for (rasters, lists, stores) |*r, list, store| {
            @memset(r.pens, 0xFFFFFFFF);
            drawList(r, &ctx.fonts, list, store, page.view, .{ &.{}, &.{} });
        }
    }
    const part: [4]i32 = switch (page.changed) {
        .all => return null,
        .nothing => .{ 0, 0, 0, 0 },
        .part => |p| p,
    };
    const vx = @divFloor(page.view[0], 64);
    const vy = @divFloor(page.view[1], 64);
    var first: ?[3]i32 = null;
    var count: i32 = 0;
    const w = rasters[0].width;
    for (0..rasters[0].height) |y| {
        for (0..w) |x| {
            const i = y * w + x;
            if (rasters[0].pens[i] == rasters[1].pens[i]) continue;
            const px = vx + @as(i32, @intCast(x));
            const py = vy + @as(i32, @intCast(y));
            if (px >= part[0] and px < part[2] and py >= part[1] and py < part[3]) continue;
            if (first == null) first = .{ px, py, 0 };
            count += 1;
        }
    }
    if (first) |*f| f[2] = count;
    return first;
}

/// The groups a page set as they are (`Page.moves`) swapped with what
/// they did before, and what holds them measured again.
fn swapMoves(page: *page_mod.Page) void {
    const items = page.display.items();
    const all = page.fx.effects.items();
    for (page.moves.at[0..page.moves.count]) |*m| {
        const g = &all[items[m.index].effect].group;
        std.mem.swap(f32, &g.opacity, &m.opacity);
        std.mem.swap(?vector.Matrix, &g.matrix, &m.matrix);
        std.mem.swap(?vector.Projective, &g.seen, &m.seen);
        std.mem.swap(bool, &g.turned_away, &m.turned_away);
    }
    page.inkOfGroups();
}

/// What a page painted again damaged (`Page.changed`) held against what
/// its display lists compared whole say (`damage.between`): 0 as large,
/// 1 larger, 2 where they say all of it, 3 where it misses some.
fn heldAgainst(got: page_mod.damage_mod.Changed, whole: page_mod.damage_mod.Changed) usize {
    return switch (whole) {
        .nothing => if (got == .nothing) 0 else 1,
        .all => if (got == .all) 0 else 2,
        .part => |w| switch (got) {
            .all => 1,
            .nothing => 3,
            .part => |g| if (g[0] > w[0] or g[1] > w[1] or g[2] < w[2] or g[3] < w[3]) 3 else if (std.meta.eql(g, w)) 0 else 1,
        },
    };
}

fn runCorpus(ctx: *Context, arena: std.mem.Allocator, dir_path: []const u8, detail: bool) !void {
    ctx.fonts.snapped = true;
    const cwd = Io.Dir.cwd();
    var dir = cwd.openDir(ctx.io, dir_path, .{ .iterate = true }) catch |e| fatal("{s}: {t} - scripts/fetch-html-corpus.py fetches the corpus", .{ dir_path, e });
    defer dir.close(ctx.io);
    var names: std.ArrayList([]const u8) = .empty;
    var it = dir.iterate();
    while (try it.next(ctx.io)) |entry| {
        if (entry.kind != .directory) continue;
        const boxes = try std.fs.path.join(arena, &.{ dir_path, entry.name, "boxes.txt" });
        cwd.access(ctx.io, boxes, .{}) catch continue;
        try names.append(arena, try arena.dupe(u8, entry.name));
    }
    mem.sort([]const u8, names.items, {}, earlierName);
    if (corpus_memory) {
        clock_io = ctx.io;
        for (names.items) |name| try memoryOf(ctx, arena, try std.fs.path.join(arena, &.{ dir_path, name }), name);
        printChecked();
        return;
    }
    var total = Near{};
    for (names.items) |name| {
        const near = try nearOf(ctx, arena, try std.fs.path.join(arena, &.{ dir_path, name }), detail);
        const share = if (near.boxed == 0) 0 else @as(f64, @floatFromInt(near.within)) * 100 / @as(f64, @floatFromInt(near.boxed));
        std.debug.print("  {s:<18} {d:>5} of {d:>5} boxes within a pixel  {d:>5.1}%   floats {d}, flex {d}, grid {d}, tables {d}{s}\n", .{ name, near.within, near.boxed, share, near.floats, near.flex, near.grid, near.tables, if (near.parted != null) " - the trees part" else "" });
        total.within += near.within;
        total.boxed += near.boxed;
    }
    const share = if (total.boxed == 0) 0 else @as(f64, @floatFromInt(total.within)) * 100 / @as(f64, @floatFromInt(total.boxed));
    std.debug.print("{d} of {d} boxes within a pixel of Chrome's ({d:.1}%)\n", .{ total.within, total.boxed, share });
    printChecked();
}

/// With `--check-ahead`, how many elements styled ahead were held
/// against the walk's style of them, and how many were not the same.
fn printChecked() void {
    if (!check_ahead) return;
    std.debug.print("styled ahead and checked: {d} elements, {d} not as the walk styles them\n", .{ ahead_checked, ahead_mismatches });
}

// --- main -----------------------------------------------------------------------------

/// unicode.library as the system has it, laid out by hand on the host
/// (exec stands on the host only in a test): what each character is,
/// for a text's shaping and a page's layout.
fn unicodeOnHost() !*UnicodeBase {
    const block = try std.heap.page_allocator.alignedAlloc(u8, .@"8", host_rom.unicode.host_size);
    return host_rom.unicode.makeOnHost(block[0..host_rom.unicode.host_size]);
}

/// `--hint-dump FONT EM64 TEXT`, the check against FreeType's light
/// autofitter: the font's blue zones at an em of `EM64` 64ths of a pixel,
/// then each character of `TEXT`'s glyph's points' heights, hinted, in
/// 26.6 pixels above the baseline (as `FT_LOAD_TARGET_LIGHT` loads them).
fn hintDump(io: Io, path: []const u8, em64: []const u8, text: []const u8) !void {
    const bytes = Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(64 << 20)) catch fatal("{s}: not read", .{path});
    var font: tt.outline.Font = undefined;
    if (!tt.outline.open(&font, bytes.ptr, @intCast(bytes.len), 0, null, 0)) fatal("not a font", .{});
    const points = try gpa.alloc(tt.outline.Point, font.max_points + 1);
    const ends = try gpa.alloc(u32, font.max_contours + 1);
    const flags = try gpa.alloc(u8, font.max_points + 1);
    var room = try gpa.alloc(u8, tt.autohint.roomOf(font.max_points + 1, font.max_contours + 1));
    const coverage = try gpa.alignedAlloc(u8, .of(u64), tt.autohint.coverageBytes(font.glyph_count));
    var c = tt.outline.Contours{ .points = points, .ends = ends, .flags = flags };
    tt.autohint.init(&font, &c, .within(&room), coverage);
    const em = std.fmt.parseInt(u32, em64, 10) catch fatal("em", .{});
    const scale = tt.render.scaleOf(&font, truetype.TTSIZE_EM | em) orelse fatal("scale", .{});
    const g = &font.hint;
    std.debug.print("on {} blues {d} widths {d} std {d} scale {d}/{d}\n", .{ g.on, g.blue_count, g.width_count, g.standard_width, scale.hint.scale, @as(i64, @intFromFloat(@round(@as(f64, scale.factor) * 64 * 65536))) });
    for (g.blues[0..g.blue_count], 0..) |b, k| std.debug.print("  blue {d}: ref {d} shoot {d} asc {d} desc {d} flags {d} fit {d}/{d} active {}\n", .{ k, b.ref, b.shoot, b.ascender, b.descender, b.flags, scale.hint.ref_fit[k], scale.hint.shoot_fit[k], scale.hint.active[k] });
    var it = (std.unicode.Utf8View.init(text) catch fatal("utf8", .{})).iterator();
    while (it.nextCodepoint()) |cp| {
        const glyph = tt.outline.glyphIndex(&font, cp);
        c = .{ .points = points, .ends = ends, .flags = flags };
        if (!tt.outline.contours(&font, glyph, &c, .{ 1, 0, 0, 1, 0, 0 }, 0)) continue;
        const hinted = tt.autohint.hint(&font.hint, &scale.hint, glyph, &c, scale.factor, room);
        std.debug.print("U+{X:0>4} g{d} n{d}{s}:", .{ cp, glyph, c.point_count, if (hinted) "" else " (fitted)" });
        for (c.points[0..c.point_count]) |p| {
            const y = if (hinted) p.y * scale.factor else scale.above(p.y);
            std.debug.print(" {d}", .{@as(i64, @intFromFloat(@round(y * 64)))});
        }
        std.debug.print("\n", .{});
    }
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const arena = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena);
    if (args.len >= 5 and mem.eql(u8, args[1], "--hint-dump")) return hintDump(io, args[2], args[3], args[4]);
    host_unicode = try unicodeOnHost();
    var ctx = Context{ .io = io, .root = ".", .unicode_base = host_unicode };
    var report: ?[]const u8 = null;
    var summary: ?[]const u8 = null;
    var chrome: ?[]const u8 = null;
    var draw: ?[]const u8 = null;
    var corpus: ?[]const u8 = null;
    var detail = false;
    var write = false;
    var fonts: ?[]const u8 = null;
    var fallbacks: std.ArrayList([]const u8) = .empty;
    var named: std.ArrayList([]const u8) = .empty;
    var math_font: ?[]const u8 = null;
    var hyphenation_dir: ?[]const u8 = null;
    var files: std.ArrayList([]const u8) = .empty;
    var i: usize = 1;
    while (i < args.len) : (i += 1) {
        const arg = args[i];
        const has_value = i + 1 < args.len;
        if (mem.eql(u8, arg, "--wpt") and has_value) {
            i += 1;
            ctx.root = mem.trimEnd(u8, args[i], "/");
        } else if (mem.eql(u8, arg, "--fonts") and has_value) {
            i += 1;
            fonts = args[i];
        } else if (mem.eql(u8, arg, "--fallback") and has_value) {
            i += 1;
            try fallbacks.append(arena, args[i]);
        } else if (mem.eql(u8, arg, "--named") and has_value) {
            i += 1;
            try named.append(arena, args[i]);
        } else if (mem.eql(u8, arg, "--math") and has_value) {
            i += 1;
            math_font = args[i];
        } else if (mem.eql(u8, arg, "--hyphenation") and has_value) {
            i += 1;
            hyphenation_dir = args[i];
        } else if (mem.eql(u8, arg, "--workers") and has_value) {
            i += 1;
            styling_workers = std.fmt.parseInt(u32, args[i], 10) catch fatal("{s}: not a number of workers", .{args[i]});
            if (styling_workers == 0) fatal("{s}: not a number of workers", .{args[i]});
        } else if (mem.eql(u8, arg, "--check-ahead")) {
            check_ahead = true;
        } else if (mem.eql(u8, arg, "--out") and has_value) {
            i += 1;
            ctx.out = args[i];
        } else if (mem.eql(u8, arg, "--report") and has_value) {
            i += 1;
            report = args[i];
        } else if (mem.eql(u8, arg, "--summary") and has_value) {
            i += 1;
            summary = args[i];
        } else if (mem.eql(u8, arg, "--chrome") and has_value) {
            i += 1;
            chrome = args[i];
        } else if (mem.eql(u8, arg, "--draw") and has_value) {
            i += 1;
            draw = args[i];
        } else if (mem.eql(u8, arg, "--act") and has_value) {
            i += 1;
            ctx.act = args[i];
        } else if (mem.eql(u8, arg, "--time") and has_value) {
            i += 1;
            ctx.time = std.fmt.parseInt(i32, args[i], 10) catch fatal("{s}: not milliseconds", .{args[i]});
        } else if (mem.eql(u8, arg, "--size") and has_value) {
            i += 1;
            var sides = mem.splitScalar(u8, args[i], 'x');
            ctx.width = std.fmt.parseInt(u32, sides.first(), 10) catch fatal("{s}: not a size", .{args[i]});
            ctx.height = std.fmt.parseInt(u32, sides.next() orelse "", 10) catch fatal("{s}: not a size", .{args[i]});
            if (ctx.width == 0 or ctx.width > 8192 or ctx.height == 0 or ctx.height > 16384) fatal("{s}: not a size", .{args[i]});
        } else if (mem.eql(u8, arg, "--corpus") and has_value) {
            i += 1;
            corpus = args[i];
        } else if (mem.eql(u8, arg, "--detail")) {
            detail = true;
        } else if (mem.eql(u8, arg, "--sizes")) {
            detail_sizes = true;
        } else if (mem.eql(u8, arg, "--memory")) {
            corpus_memory = true;
        } else if (mem.eql(u8, arg, "--hover-all")) {
            hover_all = true;
        } else if (mem.eql(u8, arg, "--boxes")) {
            ctx.boxes = true;
        } else if (mem.eql(u8, arg, "--lines")) {
            ctx.lines = true;
        } else if (mem.eql(u8, arg, "--write")) {
            write = true;
        } else try files.append(arena, arg);
    }
    // An SVG picture's generic families as the page's: Liberation's.
    ctx.svg_sources = .{ .io = io, .unicode_base = ctx.unicode_base, .fonts = fonts, .generic_families = &.{ "Liberation Serif", "Liberation Sans", "Liberation Mono", "Liberation Sans", "Liberation Sans" }, .foreign = ctx.foreignHook() };
    if (summary) |list| {
        if (files.items.len != 1) fatal("usage: htmlcompare --summary LIST [--chrome FAILS] <directory of reports> [--write]", .{});
        return summarize(io, arena, list, chrome, files.items[0], write);
    }
    if (fonts) |dir| ctx.fonts.addDirectory(io, dir);
    const ahem = try std.fs.path.join(arena, &.{ ctx.root, "fonts/Ahem.ttf" });
    ctx.fonts.addFile(io, ahem);
    if (math_font) |file| ctx.fonts.addFile(io, file);
    for (fallbacks.items) |list| ctx.fonts.addFallback(io, list);
    for (named.items) |file| ctx.fonts.addNamed(io, file);
    if (hyphenation_dir) |dir| ctx.readHyphenation(arena, dir);

    if (corpus) |dir| return runCorpus(&ctx, arena, dir, detail);
    if (draw) |file| {
        const out = ctx.out orelse fatal("usage: htmlcompare [--fonts DIR] [--size WxH] --draw FILE --out PNG", .{});
        // The page's directory as the top: what it names beside it is
        // found.
        ctx.root = std.fs.path.dirname(file) orelse ".";
        const path = try std.fmt.allocPrint(arena, "/{s}", .{std.fs.path.basename(file)});
        const bytes = ctx.read(path) orelse fatal("{s}: not read", .{file});
        const parsed = try parse.parse(page_memory, bytes, .{ .xml = isXml(path) });
        var r = try Raster.init(ctx.width, ctx.height);
        try drawDoc(&ctx, parsed.doc, path, &r);
        const rgba = try gpa.alloc(u8, r.pens.len * 4);
        for (r.pens, 0..) |p, at| rgba[at * 4 ..][0..4].* = .{ @truncate(p >> 16), @truncate(p >> 8), @truncate(p), 0xFF };
        try pictures.writePng(gpa, io, out, r.width, r.height, rgba);
        return;
    }
    if (report) |report_path| {
        if (files.items.len != 1) fatal("usage: htmlcompare --wpt DIR [--fonts DIR] --report FILE <folder>", .{});
        return runFolder(&ctx, arena, mem.trim(u8, files.items[0], "/"), report_path);
    }
    if (files.items.len == 0) fatal("usage: htmlcompare --wpt DIR [--fonts DIR] [--out DIR] <test> ...", .{});
    var failed = false;
    for (files.items) |file| {
        var relative = file;
        if (mem.startsWith(u8, relative, ctx.root)) relative = relative[ctx.root.len..];
        const path = try std.fmt.allocPrint(arena, "/{s}", .{mem.trimStart(u8, relative, "/")});
        // With `--boxes`, in this process, for what it prints.
        const outcome = if (ctx.boxes) runTest(&ctx, path) else runIsolated(&ctx, path);
        if (outcome.verdict == .none) {
            std.debug.print("none {s}: not a reftest or a check-layout test\n", .{path[1..]});
            continue;
        }
        if (outcome.verdict != .pass) failed = true;
        std.debug.print("{t} {d} {d} {s} {s}\n", .{ outcome.verdict, outcome.pixels, outcome.largest, path[1..], outcome.reason() });
    }
    if (failed) std.process.exit(1);
}
