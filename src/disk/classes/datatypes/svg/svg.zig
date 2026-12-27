// SPDX-License-Identifier: MIT
//! svg.datatype: an SVG file as a picture.
//!
//! A picture.datatype subclass, laid out as png.datatype is: the file is
//! read whole in `OM_NEW` (`xml.zig`, `document.zig`), drawn by
//! vector.library onto pens of its own (`draw.zig`), and handed to the
//! superclass a row at a time with `PDTM_WRITEPIXELARRAY`. Everything
//! after that is the superclass's, and nothing of the file is kept.
//!
//! **The size** is the root's `width` and `height`; what it leaves out
//! comes from its `viewBox`, and without that from CSS's 300 by 150.
//! Since 1.1 a program may want another (`PDTA_WantedWidth`,
//! `PDTA_WantedHeight` at `OM_NEW`): the picture is drawn to fit inside
//! it, its shape kept, so an icon is as sharp at 40 pixels as at the 48
//! its file gives. A
//! picture larger than `draw.max_side` either way is drawn smaller to fit,
//! and one larger than memory holds is drawn at a half, a quarter or an
//! eighth of its size: drawn small, rather than drawn large and thinned.
//! What is not drawn on is clear, so the picture is shown over what is
//! under it.
//!
//! **What is drawn** is SVG's static pictures: see `draw.zig`. Since
//! 1.2 clips and masks are drawn, `use` and
//! `symbol`, and the rules of the file's `style` elements. Since 1.3
//! text is, in the fonts of `FONTS:` - diskfont.library's outlines,
//! drawn by truetype.library's glyphs - and blurs, and pictures in the
//! file: an `image` of a `data:` address is made a picture by
//! datatypes.library from its bytes. Since 1.4 a text is shaped by its
//! font, through truetypeshaping.library: kerned, its ligatures joined,
//! its marks put on their letters, and since 1.5 a glyph of any number
//! of points is drawn. Since 1.7 every filter primitive is drawn
//! (`filter.zig`), patterns, markers and context paint, blend modes,
//! text along a path, in columns, on its baselines and in both
//! directions - Arabic's letters joined, through truetypeshaping.library
//! 1.11 - and a picture of an SVG file inside another; the CSS of
//! `style` elements takes the selectors 1.7 read, the entities of
//! a DOCTYPE are put in (`entity.zig`), and references that close a
//! loop are dropped (`loops.zig`). Without those libraries, or a font,
//! the text or the picture is left out and the rest is drawn. Since 1.7
//! an `image` whose address names a file reads it (`address.zig`): one
//! from a relative address is found from the directory of the file the
//! picture was made from - the source's lock; a picture made from memory
//! reads only one of an address with a volume's name. No address on a
//! network is followed. Since 1.9
//! the styles are css.library's (`styles.zig`): the `style` elements'
//! sheets with all CSS's selectors, `@media` - the picture's size, and
//! `prefers-color-scheme` the ground of the screen `PDTA_Screen` names,
//! else of the default public screen -, `!important`, `var()`, and what
//! a `use` draws styled as its shadow tree. Without css.library at
//! revision 2 no picture is made. Since 1.21 a picture drawn here is
//! drawn on a stack of its own (`draw_stack`): its styles ask the
//! fonts' measures through css.library and diskfont.library, deeper than
//! a program's stack bears under datatypes.library's calls.
//!
//! **As a page's picture** (since 1.10): a page sizes an SVG picture as
//! CSS Images 4 does, by its natural size and ratio, which the file need
//! not give (`PDTA_NaturalWidth`, `-Height`, `-Ratio`, read only), and
//! draws it again at the size it shows it (`PDTA_ViewportWidth`,
//! `-Height` at `OM_NEW`: the box its viewport, the root's `width` and
//! `height` given way, `draw.intrinsicIn`) - since 1.19 a root without
//! a `viewBox` stretched to it from its `width` by its `height`, each a
//! percentage of the box where it is one, the box's where it has none -
//! a unit a pixel where one is 0 or less -, as Chrome 158 draws such a
//! picture (`draw.synthesized`); one made as a page's picture
//! (`PDTA_AsImage`) reads no file, only `data:` addresses. The root's
//! `background-color` covers all of the picture, and a `viewBox` of no
//! width or no height draws nothing. Since 1.12 such a picture's
//! `prefers-color-scheme` is light unless `PDTA_Screen` names a screen:
//! the default public screen is not looked up, as the task that makes
//! it - a page's layout - may be one a program waits for with the
//! screens held.
//!
//! **Transforms as CSS has them** (since 1.11): an element's `transform`
//! comes after its `translate`, `rotate` and `scale`, about its
//! `transform-origin` - the attribute a presentation attribute, an
//! element's own 0 0 by default as SVG 2's sheet has it - in the box its
//! `transform-box` names: the viewport's, or what it draws, with its
//! stroke or without (css.library 1.9's `css.Effects`). Since 1.13 a
//! function with depth (css.library 1.20's `matrix3d()`, `rotateX()`,
//! `translate3d()` ...) draws by its part across and down, as a browser
//! flattens one in an SVG picture: before, it drew as none.
//!
//! **`foreignObject`** (since 1.18): a file whose `foreignObject`, in
//! the tree that is drawn, holds something - an element, or text - is
//! drawn by html.library 1.59 where it is there (the 64-bit machines'
//! disks): read as XML (`HTMLA_XML`), its root `svg` made as large as
//! the picture - its `width` and `height` 100%, a `viewBox` written where
//! it has none, with a `preserveAspectRatio` of none since 1.19, so the
//! root fills it as the picture's own drawing would (`draw.pageView`) -,
//! every `a`'s `href` taken away - a picture's
//! links are text, as Chrome draws them -, laid out as a page of the
//! picture's size - its `@media` asks that - and drawn onto the
//! picture's pens, which keep what it draws over nothing clear (a page
//! whose root is `svg` lays no ground; graphics.library 0.63's
//! `PIXMAPF_ALPHA`). The page fetches nothing, as a page's picture
//! reads nothing: only `data:` addresses are read. Its natural size and
//! ratio are the file's, as before. The page's root is laid out as a
//! page's inline `svg` is: its graphics come back to be drawn here, in
//! files whose `foreignObject`s are empty. That runs on a stack of its
//! own (`page_stack`), and a task makes such pages no more than
//! `foreign.max_depth` inside one another - a picture in a
//! `foreignObject`'s content in a picture's -; past it, without
//! html.library, a picture drawn smaller for memory, or where the page
//! cannot be made, the file is drawn as before, a `foreignObject`
//! drawing nothing. `requiredExtensions` asks for XHTML's and MathML's
//! namespaces, which are had where html.library 1.59 opens
//! (`Sources.DrawsForeign`). Such a file with a `viewBox` drawn at a
//! wanted size (`PDTA_WantedWidth`) of another shape than its own is
//! fitted as its `preserveAspectRatio` says, where the file drawn here is
//! stretched; one without is stretched as well (since 1.19).
//!
//! **.svgz** (since 1.2): a file packed with gzip is unpacked whole by
//! compression.library first, into as much memory as gzip's trailer
//! says it holds - one that holds more is not an SVG file.
//!
//! The library's recognise call accepts a file whose first element,
//! after the declaration, comments and a DOCTYPE, is `svg` - unpacked
//! first, as far as `recognise_most` bytes, for one packed with gzip.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const utility = sdk.utility;
const graphics = sdk.graphics;
const intuition = sdk.intuition;
const classes = intuition.classes;
const classusr = intuition.classusr;
const gadgets = sdk.gadgets;
const datatypes = sdk.datatypes;
const subclass = datatypes.subclass;
const pic = datatypes.pictureclass;
const vector = sdk.vector;
const css = sdk.css;
const compression = sdk.compression;
const truetype = sdk.truetype;
const tts = sdk.truetypeshaping;
const diskfont = sdk.diskfont;
const locale = sdk.locale;
const dtc = datatypes.datatypesclass;
const xml = @import("xml.zig");
const document = @import("document.zig");
const draw = @import("draw.zig");
const data = @import("data.zig");
const address = @import("address.zig");
const foreign = @import("foreign.zig");
const external = @import("external.zig");
const numeral = @import("numeral");
const html = sdk.html;
const rtg = sdk.rtg;
const DosBase = sdk.interface.dos.DosBase;
const ExecBase = sdk.interface.exec.ExecBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const UnicodeBase = sdk.interface.unicode.UnicodeBase;
const IntuitionBase = sdk.interface.intuition.IntuitionBase;
const CSSBase = sdk.interface.css.CSSBase;
const VectorBase = sdk.interface.vector.VectorBase;
const CompressionBase = sdk.interface.compression.CompressionBase;
const TrueTypeBase = sdk.interface.truetype.TrueTypeBase;
const TrueTypeShapingBase = sdk.interface.truetypeshaping.TrueTypeShapingBase;
const DiskfontBase = sdk.interface.diskfont.DiskfontBase;
const LocaleBase = sdk.interface.locale.LocaleBase;
const DataTypesBase = sdk.interface.datatypes.DataTypesBase;
const HTMLBase = sdk.interface.html.HTMLBase;
const Class = classes.Class;
const Object = classes.Object;
const TagItem = utility.TagItem;
const Base = gadgets.Base;
const Pen = graphics.Pen;

/// The library the class is in; its ROM tag is `Library.resident_tag`.
/// Its one call, after the standard four, is the recognise function
/// datatypes.library asks.
pub const Library = gadgets.ClassLibrary(.{
    .name = "svg.datatype",
    .version = 1,
    .revision = 28,
    .date = "27.12.2026",
    .super = pic.PICTUREDTCLASS,
    .opens = &.{ pic.PICTURE_LIBRARY, vector.VECTORNAME, compression.COMPRESSIONNAME, sdk.numeral.NUMERALNAME },
    .Instance = Data,
    .dispatch = dispatch,
    .functions = &.{exec.libraries.vec(recognise)},
});
comptime {
    _ = Library;
}

/// vector.library, opened by the library's init (`.opens`, the second).
fn vectorBase(base: *const Base) *VectorBase {
    return @ptrCast(base.opened[1].?);
}

/// compression.library, opened by the library's init (the third).
fn compressionBase(base: *const Base) *CompressionBase {
    return @ptrCast(base.opened[2].?);
}

/// numeral.library, opened by the library's init (the fourth), which
/// reads the numbers (since 1.16): handed to the calls the drawing makes
/// through it (`numbers.zig`) before each method.
fn useNumeral(base: *const Base) void {
    if (numeral.through_library) numeral.base = @ptrCast(base.opened[3].?);
}

/// The vector.library revision the class needs: filters, blend modes
/// and a path's vertices are 1.5's, `TransformPath` - a non-scaling
/// stroke laid on the screen - 1.11's.
const vector_revision = 11;
/// The revisions text needs: truetype.library's glyphs, a font's weight
/// and a glyph's measures in a column, truetypeshaping.library's
/// `ShapeText`, diskfont's outlines, the families a character missing
/// from its font is looked for in, and the face nearest a weight, a
/// width and a slant of a family found by its name.
const truetype_revision = 17;
const shaping_revision = 11;
const diskfont_revision = 16;
/// locale.library's `LanguageCode`: the user's languages, which
/// `systemLanguage` is held to.
const locale_revision = 7;
/// unicode.library's `CharOrientation`: how a character stands in a
/// column of vertical text.
const unicode_revision = 8;
/// css.library's presentational hints, shadow trees, `transform` and
/// SVG 1.1's values (1.2: E22 to E25); `translate`, `rotate`, `scale`
/// and `transform-box` (1.9's `css.Effects`).
const css_revision = 9;

/// graphics.library's surfaces that keep their alpha (`PIXMAPF_ALPHA`,
/// 0.63), which a page is drawn onto the picture's pens through.
const alpha_revision = 63;
/// The stack a picture's page is read, laid out and drawn on (since
/// 1.18), as html.datatype lays a page out: its boxes are laid out by
/// calls in calls, as deep as its elements are in each other - far
/// deeper than a program's 32 KiB under datatypes.library's calls.
/// Made for the page (`NewStackRun`) and given back after it.
const page_stack = 512 * 1024;
/// The pages of pictures each task makes inside one another (since
/// 1.18): the library's, for every task.
var depths: foreign.Depths = .{};

/// How much of a file recognise reads to find its first element.
const recognise_most = 16 << 10;
/// The most coverage a canvas keeps, vector.library's band.
const band_bytes = 512 << 10;

/// svg.datatype's part of an object: what CSS sizes the picture by
/// (since 1.10; `PDTA_NaturalWidth`, `-Height`, `-Ratio`), in pixels as
/// 16.16 fixed point, 0 for none. The picture is the superclass's the
/// moment it has been drawn.
pub const Data = extern struct {
    natural_width: u32 = 0,
    natural_height: u32 = 0,
    natural_ratio: u32 = 0,
};

fn dataOf(cl: *Class, o: *Object) *Data {
    return intuition.instData(Data, cl, o);
}

/// A size or a ratio as 16.16 fixed point, at least its least step -
/// a `viewBox` a pixel wide and 2147483647 high has a ratio -; 0 for
/// none.
fn fixed(v: ?f32) u32 {
    const given: f64 = v orelse return 0;
    if (!(given > 0)) return 0;
    return @max(1, @as(u32, @intFromFloat(@min(given * 65536, std.math.maxInt(u32)))));
}

/// The size a program wants the picture at, from `OM_NEW`'s tags; 0
/// for a side not given. Whether the screen it is for has a dark
/// ground, which `prefers-color-scheme` asks (since 1.9). The box it is
/// drawn into, in pixels as 16.16 fixed point, 0 for a side not given,
/// and whether it is made as a page's picture, reading only `data:`
/// addresses (since 1.10). Whether its texts are drawn as their glyphs'
/// cells (`PDTA_HitBoxes`, since 1.21). Whether it is drawn as in a
/// dark colour scheme is what the program says where it does
/// (`PDTA_Dark`, since 1.26).
const Wanted = struct {
    width: u32 = 0,
    height: u32 = 0,
    dark: bool = false,
    viewport_width: u32 = 0,
    viewport_height: u32 = 0,
    as_image: bool = false,
    hit_boxes: bool = false,
    /// How what the file names in other files is fetched, and the
    /// address it is read against (`DTA_FetchHook`, `DTA_SourceAddress`;
    /// since 1.28): null for none, which loads nothing (`external`).
    fetch: ?*const dtc.FetchHook = null,
    /// Its `#` fragment names the element that matches `:target`
    /// (`targetOf`, since 1.28), with no hook as well: a page's picture
    /// `x.svg#id`.
    source: ?[*:0]const u8 = null,
};

/// What `external.expand` has the files through: a program's fetch hook,
/// an address read as http.library reads a page's (since 1.28).
const ExternalHost = struct {
    sys: *ExecBase,
    ub: *UtilityBase,
    hook: *const dtc.FetchHook,
    from: sdk.http.address.Location = .{},
    into: sdk.http.address.Location = .{},
    expander: external.Expander,

    fn resolve(context: *anyopaque, link: []const u8, from: []const u8, into: *[external.most_address + 1]u8) ?usize {
        const h: *ExternalHost = @ptrCast(@alignCast(context));
        // A `data:` address is its own.
        const got = if (std.ascii.startsWithIgnoreCase(std.mem.trim(u8, link, " \t\n\r"), "data:")) std.mem.trim(u8, link, " \t\n\r") else got: {
            if (!h.from.take(from)) return null;
            break :got switch (sdk.http.address.resolve(h.ub, &h.from, link, &h.into)) {
                .there => h.into.slice(),
                .here, .nowhere => return null,
            };
        };
        if (got.len > external.most_address) return null;
        @memcpy(into[0..got.len], got);
        return got.len;
    }

    fn fetch(context: *anyopaque, at: [*:0]const u8) ?[]const u8 {
        const h: *ExternalHost = @ptrCast(@alignCast(context));
        var length: usize = 0;
        const bytes = h.hook.fetch(h.hook, at, &length) orelse return null;
        return bytes[0..length];
    }

    fn release(context: *anyopaque, bytes: []const u8) void {
        const h: *ExternalHost = @ptrCast(@alignCast(context));
        h.hook.release(h.hook, bytes.ptr, bytes.len);
    }

    fn alloc(context: *anyopaque, size: usize) ?[*]u8 {
        const h: *ExternalHost = @ptrCast(@alignCast(context));
        if (!subclass.roomFor(h.sys, size)) return null;
        return @ptrCast(h.sys.AllocVec(size, exec.MEMF_ANY) orelse return null);
    }

    fn free(context: *anyopaque, memory: [*]u8) void {
        const h: *ExternalHost = @ptrCast(@alignCast(context));
        h.sys.FreeVec(memory);
    }
};

/// The id `source` names after its `#` - `x.svg#id` -, the element
/// that matches `:target` (since 1.28); empty for none.
fn targetOf(source: ?[*:0]const u8) []const u8 {
    const named = std.mem.span(source orelse return "");
    if (std.mem.startsWith(u8, named, "data:")) return "";
    const hash = std.mem.lastIndexOfScalar(u8, named, '#') orelse return "";
    return named[hash + 1 ..];
}

/// `bytes` with the elements of other files they name copied in
/// (`external`), in memory given back with FreeVec; null where there is
/// no hook, they name none, or there is no memory for it.
fn withExternal(base: *Base, bytes: []const u8, wanted: Wanted) ?[]u8 {
    const hook = wanted.fetch orelse return null;
    const source = std.mem.span(wanted.source orelse return null);
    const sys = base.sys_base;
    const memory = sys.AllocVec(@sizeOf(ExternalHost), exec.MEMF_ANY) orelse return null;
    defer sys.FreeVec(memory);
    const h: *ExternalHost = @ptrCast(@alignCast(memory));
    h.* = .{ .sys = sys, .ub = base.utility_base, .hook = hook, .expander = .{ .host = undefined, .source = source } };
    h.expander.host = .{ .context = h, .resolve = ExternalHost.resolve, .fetch = ExternalHost.fetch, .release = ExternalHost.release, .alloc = ExternalHost.alloc, .free = ExternalHost.free };
    return external.expand(&h.expander, bytes);
}

/// The box the picture is drawn into, in pixels, where the program gives
/// one (16.16 fixed point): a side not given from the other by the
/// picture's natural ratio, else by the shape of its own size.
fn viewportOf(doc: *const document.Document, wanted: Wanted) ?[2]f32 {
    if (wanted.viewport_width == 0 and wanted.viewport_height == 0) return null;
    const most: f32 = draw.max_side;
    var w: f32 = @min(@as(f32, @floatFromInt(wanted.viewport_width)) / 65536, most);
    var h: f32 = @min(@as(f32, @floatFromInt(wanted.viewport_height)) / 65536, most);
    if (w == 0 or h == 0) {
        const own = draw.intrinsic(doc);
        const ratio = draw.natural(doc).ratio orelse own.width / own.height;
        if (w == 0) w = @min(h * ratio, most) else h = @min(w / ratio, most);
    }
    return .{ w, h };
}

/// Whether a screen's ground is dark: its `BACKGROUNDPEN`'s brightness,
/// red, green and blue weighed as the eye weighs them, below half - as
/// text.datatype tells it. The screen `screen`, else the default public
/// screen; none is light.
fn darkGround(ib: *IntuitionBase, screen: ?*intuition.Screen) bool {
    const on = screen orelse ib.LockPubScreen(null) orelse return false;
    defer if (screen == null) ib.UnlockPubScreen(null, on);
    const dri = ib.GetScreenDrawInfo(on);
    defer ib.FreeScreenDrawInfo(on, dri);
    const ground = dri.pens[intuition.screens.BACKGROUNDPEN];
    const red = (ground >> 16) & 0xFF;
    const green = (ground >> 8) & 0xFF;
    const blue = ground & 0xFF;
    return red * 299 + green * 587 + blue * 114 < 128 * 1000;
}

/// utility.library's SortArray, which puts a document's ids in order.
fn sortArray(context: ?*anyopaque, array: [*]u8, length: usize, size: usize, hook: *utility.Hook) void {
    const ub: *UtilityBase = @ptrCast(@alignCast(context.?));
    ub.SortArray(array, length, size, hook);
}

/// The file read, drawn and handed over, the files its `image`s name
/// read from `directory`, the directory of the file it was read from, if
/// any. What went wrong, or 0.
fn readFile(base: *Base, cl: *Class, o: *Object, file_bytes: []u8, wanted: Wanted, dl: *DosBase, directory: ?*dos.FileLock) i32 {
    const sys = base.sys_base;
    const vb = vectorBase(base);
    const vector_lib = vb.lib();
    if (vector_lib.version == 1 and vector_lib.revision < vector_revision) return dos.ERROR_INVALID_RESIDENT_LIBRARY;
    // numeral.library 1.3 (since 1.17), which reads the float nearest a
    // number's text.
    if (numeral.through_library and !numeral.usable(base.opened[3].?)) return dos.ERROR_INVALID_RESIDENT_LIBRARY;
    // The styles are css.library's, opened for the picture: its stacks
    // are given back once no one has it open.
    const css_lib = sys.OpenLibrary(css.CSSNAME, css.CSS_VERSION) orelse return dos.ERROR_INVALID_RESIDENT_LIBRARY;
    defer sys.CloseLibrary(css_lib);
    if (css_lib.version == 1 and css_lib.revision < css_revision) return dos.ERROR_INVALID_RESIDENT_LIBRARY;
    const cb: *CSSBase = @ptrCast(css_lib);
    var bytes = file_bytes;
    var unpacked: ?[]u8 = null;
    defer if (unpacked) |text| sys.FreeVec(text.ptr);
    if (isGzip(file_bytes)) {
        unpacked = switch (gunzip(base, file_bytes)) {
            .got => |text| text,
            .too_large => return datatypes.DTERROR_TOO_LARGE,
            .bad => return datatypes.DTERROR_INVALID_DATA,
        };
        bytes = unpacked.?;
    }
    // The entities its DOCTYPE declares put in: a text of its own.
    var grown: ?[]u8 = null;
    defer if (grown) |text| sys.FreeVec(text.ptr);
    if (draw.entity.declared(bytes)) |declared| {
        if (draw.entity.expandedSize(bytes, &declared)) |size| {
            if (!subclass.roomFor(sys, size)) return datatypes.DTERROR_TOO_LARGE;
            const memory = sys.AllocVec(@max(size, 1), exec.MEMF_ANY) orelse return datatypes.DTERROR_NOT_ENOUGH_DATA;
            const text: [*]u8 = @ptrCast(memory);
            grown = draw.entity.expand(bytes, &declared, text[0..size]);
            bytes = grown.?;
        }
    }
    // What it names of other files copied in, for a document a program
    // gives a fetch hook (since 1.28).
    var expanded: ?[]u8 = null;
    defer if (expanded) |text| sys.FreeVec(text.ptr);
    if (withExternal(base, bytes, wanted)) |text| {
        expanded = text;
        bytes = text;
    }
    const counts = document.count(bytes) orelse return datatypes.DTERROR_INVALID_DATA;
    // A file html.library may draw, kept as it is for it to read (since
    // 1.18): reading it here undoes its references in place.
    var page_text: ?[]u8 = null;
    defer if (page_text) |text| sys.FreeVec(text.ptr);
    if (counts.foreign and subclass.roomFor(sys, bytes.len)) {
        if (sys.AllocVec(@max(bytes.len, 1), exec.MEMF_ANY)) |memory| {
            const text = @as([*]u8, @ptrCast(memory))[0..bytes.len];
            @memcpy(text, bytes);
            page_text = text;
        }
    }
    const doc_bytes = document.bytesFor(counts);
    const block_memory = sys.AllocVec(@max(doc_bytes, 8), exec.MEMF_ANY) orelse return datatypes.DTERROR_NOT_ENOUGH_DATA;
    defer sys.FreeVec(block_memory);
    const block: [*]align(8) u8 = @ptrCast(@alignCast(block_memory));
    const doc = document.build(bytes, counts, block[0..doc_bytes], .{ .context = base.utility_base, .sortFn = sortArray });
    const n = draw.natural(&doc);
    dataOf(cl, o).* = .{ .natural_width = fixed(n.width), .natural_height = fixed(n.height), .natural_ratio = fixed(n.ratio) };
    const box = viewportOf(&doc, wanted);
    const intrinsic = if (box) |b| draw.intrinsicIn(&doc, b[0], b[1]) else draw.intrinsic(&doc);
    var full = if (box != null) draw.fullSize(intrinsic) else draw.wantedSize(intrinsic, wanted.width, wanted.height);
    const work_memory = sys.AllocVec(@sizeOf(draw.Work), exec.MEMF_ANY) orelse return datatypes.DTERROR_NOT_ENOUGH_DATA;
    defer sys.FreeVec(work_memory);
    const work: *draw.Work = @ptrCast(@alignCast(work_memory));
    var sources = Sources.open(base, dl, directory);
    defer sources.close();
    sources.as_image = wanted.as_image;
    // A file shown by itself - not a page's picture, at no size asked
    // for -: its root's `zoom` makes it that many times larger where
    // its `width` and `height` are its own, as Chrome 159 shows an SVG
    // document (since 1.22).
    if (!wanted.as_image and box == null and wanted.width == 0 and wanted.height == 0 and !intrinsic.empty) {
        var zoom_job = ZoomJob{ .sources = &sources, .cb = cb, .doc = &doc, .work = work, .media = .{ .width = @floatFromInt(full[0]), .height = @floatFromInt(full[1]), .dark = wanted.dark, .target = targetOf(wanted.source) } };
        if (sys.NewStackRun(&zoomOn, &zoom_job, draw_stack) != 1) zoom_job.run();
        full = draw.zoomedSize(&doc, full, zoom_job.zoom);
    }

    // Drawn the size it is, or smaller where there is no room for its
    // pens twice - the canvas's and the superclass's - and a band.
    var by: u32 = 1;
    var width: u32 = full[0];
    var height: u32 = full[1];
    while (true) : (by *= 2) {
        if (by > 8) return datatypes.DTERROR_TOO_LARGE;
        width = subclass.shrunk(full[0], by);
        height = subclass.shrunk(full[1], by);
        const pens = subclass.pictureBytes(width, height);
        const band = @min(band_bytes, (@as(usize, width) + 2) * height * 4);
        if (subclass.roomFor(sys, 2 * pens + band + @sizeOf(draw.Work))) break;
    }

    const pens_memory = sys.AllocVec(@as(usize, width) * height * @sizeOf(Pen), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse
        return datatypes.DTERROR_NOT_ENOUGH_DATA;
    defer sys.FreeVec(pens_memory);
    const pens: [*]Pen = @ptrCast(@alignCast(pens_memory));
    const canvas_tags = [_]TagItem{
        .{ .tag = vector.VCA_Width, .data = width },
        .{ .tag = vector.VCA_Height, .data = height },
        .{ .tag = vector.VCA_Pens, .data = @intFromPtr(pens) },
        .{ .tag = vector.VCA_BytesPerRow, .data = width * @sizeOf(Pen) },
        .{},
    };
    const canvas = vb.CreateCanvasTagList(&canvas_tags) orelse return datatypes.DTERROR_NOT_ENOUGH_DATA;
    defer vb.DisposeCanvas(canvas);
    const path = vb.CreatePath() orelse return datatypes.DTERROR_NOT_ENOUGH_DATA;
    defer vb.DisposePath(path);
    // Its media queries see the size it is drawn at, before any shrink
    // for memory.
    const media = draw.styles.Media{ .width = @floatFromInt(full[0]), .height = @floatFromInt(full[1]), .dark = wanted.dark, .hit_boxes = wanted.hit_boxes, .target = targetOf(wanted.source) };
    // One whose `foreignObject` holds something drawn by html.library,
    // at the size it is (since 1.18); else, or where it cannot be, here.
    const paged = if (page_text) |text|
        by == 1 and !intrinsic.empty and drawPage(base, text, pens, width, height, draw.pageView(&doc, box), wanted.dark)
    else
        false;
    if (!paged and !intrinsic.empty) {
        // On a stack of its own (since 1.21): its styles' `ex`, `ch`,
        // `cap`, `ic` and `font-size-adjust` call css.library, which
        // asks the fonts of the picture's face (`draw.measureFont`) and
        // diskfont.library opens them, deeper than a program's 32 KiB
        // under datatypes.library's calls; where there is no memory for
        // it, on the caller's, as before.
        var job = DrawJob{ .vb = vb, .sources = &sources, .cb = cb, .doc = &doc, .canvas = canvas, .size = .{ width, height }, .path = path, .work = work, .base = draw.baseMatrix(intrinsic, width, height), .viewport = intrinsic.viewport, .media = media };
        if (sys.NewStackRun(&drawOn, &job, draw_stack) != 1) job.run();
    }

    const header = pic.BitMapHeader{
        .width = @intCast(width),
        .height = @intCast(height),
        .depth = 32,
        .masking = pic.mskHasAlpha,
        .x_aspect = 1,
        .y_aspect = 1,
        .page_width = @intCast(width),
        .page_height = @intCast(height),
    };
    subclass.setSource(base.intuition_base, cl, o, full[0], full[1], by);
    if (!subclass.setPicture(base.intuition_base, cl, o, &header, pic.PBPAFMT_RGBA)) return datatypes.DTERROR_NOT_ENOUGH_DATA;

    const row_memory = sys.AllocVec(@as(usize, width) * 4, exec.MEMF_ANY) orelse return datatypes.DTERROR_NOT_ENOUGH_DATA;
    defer sys.FreeVec(row_memory);
    const row: [*]u8 = @ptrCast(row_memory);
    for (0..height) |y| {
        const from = pens + y * width;
        for (0..width) |x| {
            const pen = from[x];
            row[x * 4 + 0] = @truncate(pen >> 16);
            row[x * 4 + 1] = @truncate(pen >> 8);
            row[x * 4 + 2] = @truncate(pen);
            row[x * 4 + 3] = @truncate(pen >> 24);
        }
        subclass.putRow(base.intuition_base, cl, o, 0, @intCast(y), width, row);
    }
    return 0;
}

/// `text`, an SVG file whose `foreignObject` holds something, drawn by
/// html.library onto `pens`, `width` by `height`, as the file's picture
/// (since 1.18): its root filling them, `view` its `viewBox` where it
/// has none (`draw.pageView`) - stretched to them, its
/// `preserveAspectRatio` none (since 1.19) -, on a screen of a dark ground where
/// `dark`. False where it is not - no html.library 1.59, no
/// graphics.library 0.63, this task making `foreign.max_depth` pages
/// already, no memory, no page -, the pens then clear.
fn drawPage(base: *Base, text: []const u8, pens: [*]Pen, width: u32, height: u32, view: ?vector.Rect, dark: bool) bool {
    const sys = base.sys_base;
    const gb = base.graphics_base;
    const graphics_lib = gb.lib();
    if (graphics_lib.version == 0 and graphics_lib.revision < alpha_revision) return false;
    const me = sys.FindTask(null) orelse return false;
    if (!depths.enter(me)) return false;
    defer depths.leave(me);
    const html_lib = sys.OpenLibrary(html.HTMLNAME, html.HTML_VERSION) orelse return false;
    defer sys.CloseLibrary(html_lib);
    if (!foreign.usable(html_lib.version, html_lib.revision)) return false;
    // The pens as a surface that keeps its alpha: what the page draws
    // over nothing stays clear, and a pen is 0xAARRGGBB as vector.library
    // leaves it (`bgra32`).
    var surface = rtg.Surface{
        .pixels = @ptrCast(pens),
        .width = width,
        .height = height,
        .pitch = width * @sizeOf(Pen),
        .size_bytes = @as(usize, width) * height * @sizeOf(Pen),
        .format = .bgra32,
        .flags = rtg.bitmaps.PIXMAPF_ALPHA,
    };
    const rp = gb.CreateRastPortTagList(&[_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) }, .{} }) orelse return false;
    defer gb.FreeRastPort(rp);
    var job = PageJob{ .hb = @ptrCast(html_lib), .text = text, .rp = rp, .width = width, .height = height, .view = view, .dark = dark };
    if (sys.NewStackRun(&pageOn, &job, page_stack) == 1) return true;
    @memset(pens[0 .. @as(usize, width) * height], 0);
    return false;
}

/// The stack a picture drawn here is drawn on (since 1.21): its
/// cascade's calls into css.library and through the font hook into
/// diskfont.library, as deep as a file's elements are in each other.
/// Made for the drawing (`NewStackRun`) and given back after it.
const draw_stack = 128 * 1024;

/// What `drawOn` is handed: `draw.draw`'s arguments.
const DrawJob = struct {
    vb: *VectorBase,
    sources: *Sources,
    cb: *CSSBase,
    doc: *const document.Document,
    canvas: *vector.Canvas,
    size: [2]u32,
    path: *vector.Path,
    work: *draw.Work,
    base: vector.Matrix,
    viewport: [2]f32,
    media: draw.styles.Media,

    fn run(job: *const DrawJob) void {
        draw.draw(job.vb, job.sources, job.cb, job.doc, job.canvas, job.size, job.path, job.work, job.base, job.viewport, job.media);
    }
};

/// What `zoomOn` is handed: the file whose root's `zoom` its styles
/// are worked out for (`draw.rootZoomOf`), and the answer.
const ZoomJob = struct {
    sources: *Sources,
    cb: *CSSBase,
    doc: *const document.Document,
    work: *draw.Work,
    media: draw.styles.Media,
    zoom: f32 = 1,

    fn run(job: *ZoomJob) void {
        job.zoom = draw.rootZoomOf(job.sources, job.cb, job.doc, job.work, job.media);
    }
};

fn zoomOn(arg: ?*anyopaque) callconv(.c) i32 {
    const job: *ZoomJob = @ptrCast(@alignCast(arg.?));
    job.run();
    return 1;
}

fn drawOn(arg: ?*anyopaque) callconv(.c) i32 {
    const job: *const DrawJob = @ptrCast(@alignCast(arg.?));
    job.run();
    return 1;
}

/// What `pageOn` is handed on the page's stack.
const PageJob = struct {
    hb: *HTMLBase,
    text: []const u8,
    rp: *graphics.RastPort,
    width: u32,
    height: u32,
    view: ?vector.Rect,
    dark: bool,

    /// The page read, its root made the picture's, laid out and drawn;
    /// false where it is not.
    fn run(job: *const PageJob) bool {
        const hb = job.hb;
        const document_tags = [_]TagItem{ .{ .tag = html.HTMLA_XML, .data = 1 }, .{} };
        const parsed = hb.ParseHTMLTagList(job.text.ptr, job.text.len, &document_tags) orelse return false;
        defer hb.DisposeHTMLDocument(parsed);
        const root = parsed.root orelse return false;
        const name = root.name orelse return false;
        if (root.space != html.HTMLNS_SVG or !std.mem.eql(u8, std.mem.span(name), "svg")) return false;
        if (!hb.SetHTMLAttribute(root, "width", "100%") or !hb.SetHTMLAttribute(root, "height", "100%")) return false;
        if (job.view) |v| {
            var room: [96]u8 = undefined;
            const box = foreign.viewBoxText(v.x, v.y, v.width, v.height, &room) orelse return false;
            if (!hb.SetHTMLAttribute(root, "viewBox", box.ptr)) return false;
            if (!hb.SetHTMLAttribute(root, "preserveAspectRatio", "none")) return false;
        }
        if (!foreign.unlink(root, hb, setAttribute)) return false;
        // The standard's look, which a picture's style is written for; a
        // dark screen's ground for `prefers-color-scheme`.
        const screen = html.Screen{ .ground = 0xFF00_0000 };
        const page_tags = [_]TagItem{
            .{ .tag = html.HPA_Look, .data = html.HTMLLOOK_STANDARD },
            .{ .tag = if (job.dark) html.HPA_Screen else utility.TAG_IGNORE, .data = @intFromPtr(&screen) },
            .{},
        };
        const page = hb.CreatePageTagList(parsed, &page_tags) orelse return false;
        defer hb.DisposePage(page);
        if (hb.LayoutPage(page, job.width, job.height) != html.HTML_OK) return false;
        const area = graphics.Rect{ .max_x = @intCast(job.width), .max_y = @intCast(job.height) };
        hb.DrawPage(page, job.rp, 0, 0, &area);
        return true;
    }

    fn setAttribute(hb: *HTMLBase, element: *html.Node, name: [*:0]const u8, value: ?[*:0]const u8) bool {
        return hb.SetHTMLAttribute(element, name, value);
    }
};

fn pageOn(arg: ?*anyopaque) callconv(.c) i32 {
    const job: *const PageJob = @ptrCast(@alignCast(arg.?));
    return @intFromBool(job.run());
}

/// Where text's fonts and an `image`'s pictures come from: the libraries
/// opened for one picture, each null when it is not there or too old.
/// Text needs its three together: diskfont.library, which gives the
/// fonts, is opened only beside the other two.
const Sources = struct {
    base: *Base,
    /// For the files an `image` names, and the directory of the file the
    /// picture was read from, which a relative address starts at: null
    /// for a picture made from memory. The lock is the caller's.
    dl: *DosBase,
    directory: ?*dos.FileLock,
    tb: ?*TrueTypeBase = null,
    sb: ?*TrueTypeShapingBase = null,
    dfb: ?*DiskfontBase = null,
    dt: ?*DataTypesBase = null,
    lb: ?*LocaleBase = null,
    loc: ?*locale.Locale = null,
    unicode_base: ?*UnicodeBase = null,
    /// Made as a page's picture (`PDTA_AsImage`): a `data:` address read
    /// alone.
    as_image: bool = false,
    /// html.library 1.59, opened the first time `DrawsForeign` asks
    /// (since 1.18): null where it is not there, or older.
    html_lib: ?*exec.Library = null,
    html_asked: bool = false,

    fn open(base: *Base, dl: *DosBase, directory: ?*dos.FileLock) Sources {
        const sys = base.sys_base;
        var s = Sources{ .base = base, .dl = dl, .directory = directory };
        s.tb = @ptrCast(openAt(sys, truetype.TRUETYPENAME, truetype_revision));
        if (s.tb != null) s.sb = @ptrCast(openAt(sys, tts.TRUETYPESHAPINGNAME, shaping_revision));
        if (s.sb != null) s.dfb = @ptrCast(openAt(sys, diskfont.DISKFONTNAME, diskfont_revision));
        s.dt = @ptrCast(sys.OpenLibrary(datatypes.DATATYPESNAME, 0));
        s.lb = @ptrCast(openAt(sys, locale.LOCALENAME, locale_revision));
        if (s.lb) |lb| s.loc = lb.OpenLocale(null);
        s.unicode_base = @ptrCast(openAt(sys, sdk.unicode.UNICODENAME, unicode_revision));
        return s;
    }

    fn close(s: *Sources) void {
        const sys = s.base.sys_base;
        if (s.dfb) |l| sys.CloseLibrary(l.lib());
        if (s.sb) |l| sys.CloseLibrary(l.lib());
        if (s.tb) |l| sys.CloseLibrary(l.lib());
        if (s.dt) |l| sys.CloseLibrary(l.lib());
        if (s.unicode_base) |l| sys.CloseLibrary(l.lib());
        if (s.html_lib) |l| sys.CloseLibrary(l);
        if (s.lb) |lb| {
            lb.CloseLocale(s.loc);
            sys.CloseLibrary(lb.lib());
        }
    }

    /// A library of version 1 at `revision` at least, or a later version.
    fn openAt(sys: *ExecBase, name: [*:0]const u8, revision: u16) ?*exec.Library {
        const lib = sys.OpenLibrary(name, 1) orelse return null;
        if (lib.version == 1 and lib.revision < revision) {
            sys.CloseLibrary(lib);
            return null;
        }
        return lib;
    }

    /// The face of the family `name` nearest what `want` asks, as
    /// diskfont.library chooses it.
    pub fn OpenFace(s: *Sources, name: [*:0]const u8, want: *const draw.Want) ?*diskfont.OutlineFont {
        const dfb = s.dfb orelse return null;
        var axes: [draw.max_axes + 1]truetype.AxisValue = undefined;
        const count = want.axesInto(&axes);
        const tags = [_]TagItem{
            .{ .tag = diskfont.DFA_Weight, .data = want.weight },
            .{ .tag = diskfont.DFA_Stretch, .data = want.stretch },
            .{ .tag = diskfont.DFA_Italic, .data = @intFromBool(want.italic) },
            .{ .tag = diskfont.DFA_Axes, .data = @intFromPtr(&axes) },
            .{ .tag = diskfont.DFA_AxisCount, .data = count },
            .{ .tag = utility.TAG_DONE, .data = 0 },
        };
        return dfb.OpenOutlineFontTagList(name, &tags);
    }
    pub fn FindFamily(s: *Sources, name: [*:0]const u8, into: [*]u8, size: u32) bool {
        const dfb = s.dfb orelse return false;
        return dfb.FindFamily(name, into, size);
    }
    pub fn GenericFamily(s: *Sources, generic: u32, into: [*]u8, size: u32) bool {
        const dfb = s.dfb orelse return false;
        return dfb.GenericFamily(generic, into, size);
    }
    pub fn FontAxes(s: *Sources, outline: *truetype.Outline, axes: ?[*]truetype.Axis, room: u32) u32 {
        return s.tb.?.FontAxes(outline, axes, room);
    }
    pub fn CloseFace(s: *Sources, font: *diskfont.OutlineFont) void {
        s.dfb.?.CloseOutlineFont(font);
    }
    pub fn FallbackFamily(s: *Sources, index: u32, name: [*]u8, size: u32) bool {
        const dfb = s.dfb orelse return false;
        return dfb.FallbackFamily(index, name, size);
    }
    pub fn GlyphIndex(s: *Sources, outline: *truetype.Outline, code: u32) u32 {
        return s.tb.?.GlyphIndex(outline, code);
    }
    /// The user's language `index`, in the order preferred, as its
    /// ISO 639-1 code; English alone without a locale.
    pub fn UserLanguage(s: *Sources, index: u32) ?[*:0]const u8 {
        const lb = s.lb orelse return if (index == 0) "en" else null;
        const loc = s.loc orelse return if (index == 0) "en" else null;
        if (index >= loc.pref_languages.len) return null;
        const name = loc.pref_languages[index] orelse return if (index == 0) lb.LanguageCode(loc.language_name) orelse "en" else null;
        return lb.LanguageCode(name) orelse "";
    }
    /// Whether a `foreignObject`'s content is drawn (since 1.18): where
    /// html.library 1.59 opens, which draws a file whose
    /// `foreignObject` holds something and decides the conditions of the
    /// files it hands back - `requiredExtensions` asks it.
    pub fn DrawsForeign(s: *Sources) bool {
        if (!s.html_asked) {
            s.html_asked = true;
            const sys = s.base.sys_base;
            if (sys.OpenLibrary(html.HTMLNAME, html.HTML_VERSION)) |lib| {
                if (foreign.usable(lib.version, lib.revision)) s.html_lib = lib else sys.CloseLibrary(lib);
            }
        }
        return s.html_lib != null;
    }
    /// A stretch of text shaped by its font, read in `direction`.
    pub fn ShapeText(s: *Sources, outline: *truetype.Outline, text: []const u8, direction: u32, language: u32, features: ?[*]const tts.Feature, run: *tts.ShapedRun) i32 {
        return s.sb.?.ShapeText(outline, text.ptr, @intCast(text.len), direction, language, features, run);
    }
    /// The bidirectional level of each byte of a chunk's text.
    pub fn BidiLevels(s: *Sources, text: []const u8, direction: u32, levels: []u8) i32 {
        return s.sb.?.BidiLevels(text.ptr, @intCast(text.len), direction, levels.ptr);
    }
    pub fn GlyphMetrics(s: *Sources, outline: *truetype.Outline, glyph: u32, metrics: *truetype.GlyphMetrics) bool {
        return s.tb.?.GlyphMetrics(outline, glyph, metrics);
    }
    pub fn GlyphVerticalMetrics(s: *Sources, outline: *truetype.Outline, glyph: u32, metrics: *truetype.VerticalMetrics) bool {
        return s.tb.?.GlyphVerticalMetrics(outline, glyph, metrics);
    }
    pub fn CharOrientation(s: *Sources, code: u32) sdk.unicode.VerticalOrientation {
        const unicode_base = s.unicode_base orelse return .rotated;
        return unicode_base.CharOrientation(code);
    }
    pub fn GlyphSegments(s: *Sources, outline: *truetype.Outline, glyph: u32, segments: *truetype.Segments) i32 {
        return s.tb.?.GlyphSegments(outline, glyph, segments);
    }
    pub fn FontMetrics(s: *Sources, outline: *truetype.Outline, metrics: *truetype.FontMetrics) void {
        s.tb.?.FontMetrics(outline, metrics);
    }
    pub fn GlyphPaints(s: *Sources, outline: *truetype.Outline, glyph: u32, steps: ?[*]truetype.PaintStep, room: u32) u32 {
        return s.tb.?.GlyphPaints(outline, glyph, steps, room);
    }
    pub fn GlyphPicture(s: *Sources, outline: *truetype.Outline, glyph: u32, picture: *truetype.Picture) bool {
        return s.tb.?.GlyphPicture(outline, glyph, picture);
    }
    pub fn GlyphDocument(s: *Sources, outline: *truetype.Outline, glyph: u32, glyph_document: *truetype.Document) bool {
        return s.tb.?.GlyphDocument(outline, glyph, glyph_document);
    }
    /// Memory for a glyph the work block is too short for; null when
    /// there is none.
    pub fn AllocRoom(s: *Sources, bytes: usize) ?draw.Room {
        const memory = s.base.sys_base.AllocVec(@max(bytes, 1), exec.MEMF_ANY) orelse return null;
        const room: [*]align(@alignOf(vector.Point)) u8 = @ptrCast(@alignCast(memory));
        return room[0..bytes];
    }
    pub fn FreeRoom(s: *Sources, room: draw.Room) void {
        s.base.sys_base.FreeVec(room.ptr);
    }

    /// The picture an `image`'s address holds: the bytes of a `data:`
    /// address, or of the file it names, found from the directory of the
    /// picture's own file. An SVG document's text, unpacked when it is
    /// packed, or a picture datatypes.library makes pens of. Null for no
    /// such file, bytes no datatype reads, or no memory.
    pub fn OpenImage(s: *Sources, href: []const u8) ?draw.Image {
        const read = s.readAddress(href) orelse return null;
        return s.imageOf(read.memory, read.bytes);
    }

    /// The bytes of a `data:` address, or of the file it names, in
    /// memory of AllocVec's; null for none.
    fn readAddress(s: *Sources, href: []const u8) ?struct { memory: *anyopaque, bytes: []u8 } {
        const sys = s.base.sys_base;
        const dl = s.dl;
        if (data.payloadOf(href)) |payload| {
            const most = data.payloadMost(payload);
            const memory = sys.AllocVec(@max(most, 1), exec.MEMF_ANY) orelse return null;
            const bytes = data.decodePayload(payload, @as([*]u8, @ptrCast(memory))[0..most]) orelse {
                sys.FreeVec(memory);
                return null;
            };
            return .{ .memory = memory, .bytes = bytes };
        }
        if (s.as_image) return null;
        const place = address.placeOf(href) orelse return null;
        var path_room: [512]u8 = undefined;
        const path = address.dosPath(place, &path_room) orelse return null;
        // A relative path, and one from the root of a volume, start at
        // the picture's directory; one of a volume's name at that.
        const lock = if (s.directory) |directory| found: {
            const before = dl.CurrentDir(directory);
            defer _ = dl.CurrentDir(before);
            break :found dl.Lock(path.ptr, dos.SHARED_LOCK);
        } else if (place.kind == .volume) dl.Lock(path.ptr, dos.SHARED_LOCK) else null;
        const file = lock orelse return null;
        defer dl.UnLock(file);
        const bytes = switch (subclass.readWhole(sys, dl, file)) {
            .got => |whole| whole,
            .too_large, .no_file => return null,
        };
        return .{ .memory = bytes.ptr, .bytes = bytes };
    }

    /// The picture a file in memory is - a font's picture of a glyph, or
    /// the SVG document that draws one - as `OpenImage` gives the one an
    /// address holds; the bytes stay the caller's.
    pub fn OpenImageBytes(s: *Sources, bytes: []const u8) ?draw.Image {
        const sys = s.base.sys_base;
        const memory = sys.AllocVec(@max(bytes.len, 1), exec.MEMF_ANY) orelse return null;
        const copy = @as([*]u8, @ptrCast(memory))[0..bytes.len];
        @memcpy(copy, bytes);
        return s.imageOf(memory, copy);
    }

    /// The picture `bytes` are, in the memory `memory` AllocVec gave,
    /// which is kept or freed: an SVG document's text, unpacked when it
    /// is packed, or a picture datatypes.library makes pens of.
    fn imageOf(s: *Sources, memory: *anyopaque, bytes: []u8) ?draw.Image {
        const sys = s.base.sys_base;
        const ib = s.base.intuition_base;
        const bytes_memory = memory;
        var kept = false;
        defer if (!kept) sys.FreeVec(bytes_memory);
        if (bytes.len == 0) return null;
        if (isGzip(bytes)) {
            const unpacked = switch (gunzip(s.base, bytes)) {
                .got => |whole| whole,
                .too_large, .bad => return null,
            };
            if (!document.startsSvg(unpacked)) {
                sys.FreeVec(unpacked.ptr);
                return null;
            }
            return .{ .document = unpacked, .handle = unpacked.ptr };
        }
        if (document.startsSvg(bytes)) {
            kept = true;
            return .{ .document = bytes, .handle = bytes_memory };
        }
        const dt = s.dt orelse return null;
        const picture = dt.NewDTObjectA(null, &[_]TagItem{
            .{ .tag = dtc.DTA_SourceType, .data = dtc.DTST_MEMORY },
            .{ .tag = dtc.DTA_Handle, .data = @intFromPtr(bytes.ptr) },
            .{ .tag = dtc.DTA_SourceSize, .data = bytes.len },
            .{ .tag = dtc.DTA_GroupID, .data = datatypes.GID_PICTURE },
            .{},
        }) orelse return null;
        defer dt.DisposeDTObject(picture);
        var shape: usize = 0;
        _ = dt.GetDTAttrsA(picture, &[_]TagItem{ .{ .tag = pic.PDTA_BitMapHeader, .data = @intFromPtr(&shape) }, .{} });
        if (shape == 0) return null;
        const header: *const pic.BitMapHeader = @ptrFromInt(shape);
        const width: u32 = header.width;
        const height: u32 = header.height;
        if (width == 0 or height == 0) return null;
        const size = @as(usize, width) * height * @sizeOf(Pen);
        if (!subclass.roomFor(sys, size)) return null;
        const pens_memory = sys.AllocVec(size, exec.MEMF_ANY) orelse return null;
        const pens: [*]Pen = @ptrCast(@alignCast(pens_memory));
        var read = pic.PdtBlitPixelArray{
            .method_id = pic.PDTM_READPIXELARRAY,
            .pixel_data = @ptrCast(pens),
            .format = pic.PBPAFMT_ARGB,
            .bytes_per_row = width * @sizeOf(Pen),
            .top = 0,
            .width = width,
            .height = height,
        };
        if (ib.SendMessage(picture, @ptrCast(&read)) == 0) {
            sys.FreeVec(pens_memory);
            return null;
        }
        // A, R, G, B in memory: a pen as the machine reads one.
        for (pens[0 .. @as(usize, width) * height]) |*pen| pen.* = std.mem.bigToNative(u32, pen.*);
        return .{ .pens = pens, .width = width, .height = height, .bytes_per_row = width * @sizeOf(Pen), .handle = pens_memory };
    }
    pub fn CloseImage(s: *Sources, image: draw.Image) void {
        s.base.sys_base.FreeVec(image.handle);
    }
};

/// gzip's first two bytes, and room for its header and trailer.
fn isGzip(bytes: []const u8) bool {
    return bytes.len >= 18 and bytes[0] == 0x1F and bytes[1] == 0x8B;
}

const Unpacked = union(enum) { got: []u8, too_large, bad };

/// A file packed with gzip unpacked whole into memory of its own, as
/// much as its trailer says it holds.
fn gunzip(base: *Base, bytes: []const u8) Unpacked {
    const sys = base.sys_base;
    const size = @as(u32, bytes[bytes.len - 4]) | @as(u32, bytes[bytes.len - 3]) << 8 |
        @as(u32, bytes[bytes.len - 2]) << 16 | @as(u32, bytes[bytes.len - 1]) << 24;
    if (size == 0) return .bad;
    if (!subclass.roomFor(sys, size)) return .too_large;
    const memory = sys.AllocVec(size, exec.MEMF_ANY) orelse return .too_large;
    const text: [*]u8 = @ptrCast(memory);
    var stream = compression.Stream{ .next_in = bytes.ptr, .avail_in = @intCast(bytes.len), .next_out = text, .avail_out = size };
    if (compressionBase(base).Uncompress(&stream, compression.FORMAT_GZIP) != compression.COMPRESS_OK or stream.total_out != size) {
        sys.FreeVec(memory);
        return .bad;
    }
    return .{ .got = text[0..size] };
}

/// Whether the start of a file packed with gzip, unpacked as far as
/// `recognise_most` bytes, is an SVG file's.
fn packedStartsSvg(base: *Base, bytes: []const u8) bool {
    const sys = base.sys_base;
    const cb = compressionBase(base);
    const memory = sys.AllocVec(recognise_most, exec.MEMF_ANY) orelse return false;
    defer sys.FreeVec(memory);
    const text: [*]u8 = @ptrCast(memory);
    var stream = compression.Stream{ .next_in = bytes.ptr, .avail_in = @intCast(bytes.len), .next_out = text, .avail_out = recognise_most };
    if (cb.InitInflate(&stream, compression.FORMAT_GZIP) != compression.COMPRESS_OK) return false;
    defer cb.EndInflate(&stream);
    if (cb.Inflate(&stream, compression.FLUSH_NONE) < 0) return false;
    return document.startsSvg(text[0 .. recognise_most - stream.avail_out]);
}

/// The start of a file: an SVG file's, or one packed with gzip whose is.
fn startsSvg(base: *Base, bytes: []const u8) bool {
    if (bytes.len >= 2 and bytes[0] == 0x1F and bytes[1] == 0x8B) return packedStartsSvg(base, bytes);
    return document.startsSvg(bytes);
}

/// datatypes.library's question: whether the file's first element is
/// `svg`, once it is unpacked when it is packed.
fn recognise(base: *Base, context: *datatypes.DTHookContext) callconv(.c) bool {
    const sys = base.sys_base;
    const dl: *DosBase = @ptrCast(@alignCast(context.dos_base));
    const fib = context.fib orelse return false;
    if (fib.size == 0) return false;
    // Bytes in memory are in the buffer, whole.
    const file = context.file orelse {
        const whole = context.buffer orelse return false;
        return startsSvg(base, whole[0..@min(context.buffer_length, recognise_most)]);
    };
    const length: usize = @intCast(@min(fib.size, recognise_most));
    const memory = sys.AllocVec(length, exec.MEMF_ANY) orelse return false;
    defer sys.FreeVec(memory);
    const text: [*]u8 = @ptrCast(memory);
    const got = dl.Read(file, text, @intCast(length));
    if (got <= 0) return false;
    return startsSvg(base, text[0..@intCast(got)]);
}

fn dispatch(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const cl: *Class = @ptrCast(hook);
    const base = gadgets.baseOf(cl);
    useNumeral(base);
    const ib = base.intuition_base;
    const sys = base.sys_base;
    const msg: *classusr.Msg = @ptrCast(@alignCast(message orelse return 0));
    const o: ?*Object = @ptrCast(object);

    switch (msg.method_id) {
        classusr.OM_NEW => {
            const new: *classusr.OpSet = @ptrCast(@alignCast(msg));
            const ub = base.utility_base;
            const screen: ?*intuition.Screen = @ptrFromInt(ub.GetTagData(pic.PDTA_Screen, 0, new.attr_list));
            const as_image = ub.GetTagData(pic.PDTA_AsImage, 0, new.attr_list) != 0;
            var wanted = Wanted{
                .width = @truncate(ub.GetTagData(pic.PDTA_WantedWidth, 0, new.attr_list)),
                .height = @truncate(ub.GetTagData(pic.PDTA_WantedHeight, 0, new.attr_list)),
                // A page's picture is made on its layout's task, which a
                // program may wait for with the screens held (an object
                // disposed of in SetGadgetAttrsTagList): no public screen
                // locked there.
                .dark = if (ub.FindTagItem(pic.PDTA_Dark, new.attr_list)) |given| given.data != 0 else if (as_image and screen == null) false else darkGround(ib, screen),
                .viewport_width = @truncate(ub.GetTagData(pic.PDTA_ViewportWidth, 0, new.attr_list)),
                .viewport_height = @truncate(ub.GetTagData(pic.PDTA_ViewportHeight, 0, new.attr_list)),
                .as_image = as_image,
                .hit_boxes = ub.GetTagData(pic.PDTA_HitBoxes, 0, new.attr_list) != 0,
            };
            const made = ib.SendSuperMessage(cl, o, msg);
            if (made == 0) return 0;
            const obj: *Object = @ptrFromInt(made);
            // A document a program fetches for (since 1.28): what it names
            // in other files read; a picture given none reads nothing.
            wanted.fetch = @ptrFromInt(subclass.superAsk(ib, cl, obj, dtc.DTA_FetchHook));
            wanted.source = @ptrFromInt(subclass.superAsk(ib, cl, obj, dtc.DTA_SourceAddress));
            const dos_lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse {
                ib.DisposeObject(obj);
                return 0;
            };
            const dl: *DosBase = @ptrCast(dos_lib);
            defer sys.CloseLibrary(dos_lib);
            // The directory of the file it is read from, for the files
            // its `image`s name.
            const directory: ?*dos.FileLock = if (subclass.superAsk(ib, cl, obj, dtc.DTA_SourceType) == dtc.DTST_FILE)
                dl.ParentDir(@ptrFromInt(subclass.superAsk(ib, cl, obj, dtc.DTA_Handle)))
            else
                null;
            defer if (directory) |lock| dl.UnLock(lock);
            const failure = switch (subclass.readSource(sys, dl, ib, cl, obj)) {
                .got => |bytes| failed: {
                    defer sys.FreeVec(bytes.ptr);
                    break :failed readFile(base, cl, obj, bytes, wanted, dl, directory);
                },
                .too_large => datatypes.DTERROR_TOO_LARGE,
                .no_file => datatypes.DTERROR_COULDNT_OPEN,
            };
            if (failure != 0) {
                _ = dl.SetIoErr(failure);
                ib.DisposeObject(obj);
                return 0;
            }
            return made;
        },
        classusr.OM_GET => {
            const get: *classusr.OpGet = @ptrCast(@alignCast(msg));
            const d = dataOf(cl, o.?);
            get.storage.* = switch (get.attr_id) {
                pic.PDTA_NaturalWidth => d.natural_width,
                pic.PDTA_NaturalHeight => d.natural_height,
                pic.PDTA_NaturalRatio => d.natural_ratio,
                else => return ib.SendSuperMessage(cl, o, msg),
            };
            return 1;
        },
        else => return ib.SendSuperMessage(cl, o, msg),
    }
}
