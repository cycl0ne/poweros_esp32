// SPDX-License-Identifier: MIT
//! What the page calls share: a page as the library holds it - the
//! module's page (`engine/page/`), the libraries it was made with, open
//! for as long as it lives, and the two seams over them: css.library's
//! calls for its styles, and diskfont.library's fonts, measured and
//! drawn by graphics.library, for its text.
//!
//! **A font** is the one a style's `font-family` list asks for, found as
//! svg.datatype finds it: CSS's generic families as font.prefs names
//! them (`GenericFamily`), any other by its fonts' own name or its
//! contents file's (`FindFamily`), and Arial, Helvetica, Times New Roman
//! and Courier New - and their stand-ins' names - as the generic family
//! the disk's fonts are drawn to the widths of, where the disk has no
//! family of the name. When the list names nothing the disk has, the
//! page's text is in the serif family, as a browser's is. It is opened
//! as a TextFont at the size the style asks, to the 64th of a pixel,
//! in the face its weight, width and slant ask (`OpenDiskFont` with
//! `DFA_Em`), and every width is graphics' own, so what is laid out is
//! what is drawn. The gap between lines, the heights of an x and a
//! capital and the lines a text is decorated with are its outline's,
//! from truetype.library. Where the disk has no font for a text at all,
//! not even a serif, it is in the ROM's font, at 8 or 16 rows.

const std = @import("std");
const mem = std.mem;
const sdk = @import("sdk");
const css = sdk.css;
const html = sdk.html;
const graphics = sdk.graphics;
const diskfont = sdk.diskfont;
const truetype = sdk.truetype;
const utility = sdk.utility;
const http = sdk.http;
const exec = sdk.exec;
const rtg = sdk.rtg;
const CSSBase = sdk.interface.css.CSSBase;
const GraphicsBase = sdk.interface.graphics.GraphicsBase;
const DiskfontBase = sdk.interface.diskfont.DiskfontBase;
const TrueTypeBase = sdk.interface.truetype.TrueTypeBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const engine = @import("html");
const seam = engine.page_seam;
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;

/// The first revisions with what a page takes: css.library's
/// `monospace` size (1.4), diskfont.library's faces at an em (1.17),
/// graphics.library's fonts described by tags (0.59).
pub const CSS_REVISION = 4;
pub const DISKFONT_REVISION = 17;
pub const GRAPHICS_REVISION = 59;

/// A page as the library holds it.
pub const Held = struct {
    hb: *HTMLBase,
    document: *const html.Document,
    page: *engine.page.Page,
    cb: *CSSBase,
    gb: *GraphicsBase,
    db: *DiskfontBase,
    /// For the measures only an outline has; null without truetype.library.
    tb: ?*TrueTypeBase,
    ub: *UtilityBase,
    /// What text is measured on: a RastPort on a pixel of its own.
    rp: *graphics.RastPort,
    pixel: u32 = 0,
    surface: rtg.Surface = .{},
    screen: html.Screen = .{},
    fetch: ?*const html.FetchHook = null,
    look: u32 = html.HTMLLOOK_SYSTEM,
    /// The user's sheet, copied.
    user_sheet: ?[]u8 = null,
    font_hook: css.FontHook = .{ .function = fontHook },
};

pub fn heldOf(page: *html.Page) *Held {
    return @ptrCast(@alignCast(page));
}

pub fn heldOfConst(page: *const html.Page) *const Held {
    return @ptrCast(@alignCast(page));
}

/// The libraries a page takes opened, each at the revision it needs;
/// false, with none left open, where one cannot be.
pub fn openLibraries(h: *Held) bool {
    const sys = h.hb.sys_base;
    const css_lib = sys.OpenLibrary(css.CSSNAME, css.CSS_VERSION) orelse return false;
    const gfx_lib = sys.OpenLibrary(graphics.GRAPHICSNAME, graphics.GRAPHICS_VERSION) orelse {
        sys.CloseLibrary(css_lib);
        return false;
    };
    const df_lib = sys.OpenLibrary(diskfont.DISKFONTNAME, diskfont.DISKFONT_VERSION) orelse {
        sys.CloseLibrary(gfx_lib);
        sys.CloseLibrary(css_lib);
        return false;
    };
    const ut_lib = sys.OpenLibrary(utility.UTILITYNAME, 0) orelse {
        sys.CloseLibrary(df_lib);
        sys.CloseLibrary(gfx_lib);
        sys.CloseLibrary(css_lib);
        return false;
    };
    const too_old = (css_lib.version == css.CSS_VERSION and css_lib.revision < CSS_REVISION) or
        (gfx_lib.version == graphics.GRAPHICS_VERSION and gfx_lib.revision < GRAPHICS_REVISION) or
        (df_lib.version == diskfont.DISKFONT_VERSION and df_lib.revision < DISKFONT_REVISION);
    if (too_old) {
        sys.CloseLibrary(ut_lib);
        sys.CloseLibrary(df_lib);
        sys.CloseLibrary(gfx_lib);
        sys.CloseLibrary(css_lib);
        return false;
    }
    h.cb = @ptrCast(css_lib);
    h.gb = @ptrCast(gfx_lib);
    h.db = @ptrCast(df_lib);
    h.ub = @ptrCast(ut_lib);
    h.tb = if (sys.OpenLibrary(truetype.TRUETYPENAME, truetype.TRUETYPE_VERSION)) |l| @ptrCast(l) else null;
    return true;
}

pub fn closeLibraries(h: *Held) void {
    const sys = h.hb.sys_base;
    if (h.tb) |tb| sys.CloseLibrary(@ptrCast(@alignCast(tb)));
    sys.CloseLibrary(@ptrCast(@alignCast(h.ub)));
    sys.CloseLibrary(@ptrCast(@alignCast(h.db)));
    sys.CloseLibrary(@ptrCast(@alignCast(h.gb)));
    sys.CloseLibrary(@ptrCast(@alignCast(h.cb)));
}

/// The RastPort text is measured on: a pixel of the Held's own.
pub fn makeMeasurer(h: *Held) bool {
    h.surface = .{ .pixels = @ptrCast(&h.pixel), .width = 1, .height = 1, .pitch = 4, .size_bytes = 4, .format = .bgra32 };
    const tags = [_]utility.TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&h.surface) },
        .{},
    };
    h.rp = h.gb.CreateRastPortTagList(&tags) orelse return false;
    return true;
}

// --- the styling seam ----------------------------------------------------------

pub fn styler(h: *Held) seam.Styler {
    return .{ .context = h, .vtable = &styler_vtable };
}

const styler_vtable = seam.Styler.VTable{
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
    .leave = leave,
    .reset = reset,
    .calc = calc,
};

fn cssOf(context: *anyopaque) *CSSBase {
    const h: *Held = @ptrCast(@alignCast(context));
    return h.cb;
}

fn parseSheet(context: *anyopaque, bytes: []const u8, origin: css.Origin, address: ?[*:0]const u8, media: ?[]const u8) ?*css.Sheet {
    var media_z: [256:0]u8 = undefined;
    var tags: [4]utility.TagItem = undefined;
    var n: usize = 0;
    tags[n] = .{ .tag = css.CSSA_Origin, .data = @intFromEnum(origin) };
    n += 1;
    if (address) |a| {
        tags[n] = .{ .tag = css.CSSA_Address, .data = @intFromPtr(a) };
        n += 1;
    }
    if (media) |m| {
        // A list too long for the room is taken as one for every medium.
        if (m.len < media_z.len) {
            @memcpy(media_z[0..m.len], m);
            media_z[m.len] = 0;
            tags[n] = .{ .tag = css.CSSA_Media, .data = @intFromPtr(&media_z) };
            n += 1;
        }
    }
    tags[n] = .{};
    return cssOf(context).ParseSheetTagList(bytes.ptr, bytes.len, &tags);
}
fn disposeSheet(context: *anyopaque, sheet: *css.Sheet) void {
    cssOf(context).DisposeSheet(sheet);
}
fn parseDeclarations(context: *anyopaque, text: []const u8) ?*css.Declarations {
    return cssOf(context).ParseDeclarations(text.ptr, text.len);
}
fn parseHints(context: *anyopaque, hints: []const css.Hint) ?*css.Declarations {
    return cssOf(context).ParseHints(hints.ptr, @intCast(hints.len));
}
fn disposeDeclarations(context: *anyopaque, d: *css.Declarations) void {
    cssOf(context).DisposeDeclarations(d);
}

/// A cascade's tags from what the page is styled for.
fn cascadeTags(settings: *const seam.Settings, tags: *[10]utility.TagItem) void {
    tags.* = .{
        .{ .tag = css.CSSA_Width, .data = @intFromFloat(@max(0, settings.width)) },
        .{ .tag = css.CSSA_Height, .data = @intFromFloat(@max(0, settings.height)) },
        .{ .tag = css.CSSA_Scheme, .data = @intFromEnum(if (settings.dark) css.Scheme.dark else css.Scheme.light) },
        .{ .tag = css.CSSA_Dpi, .data = @intFromFloat(@max(1, settings.dpi)) },
        .{ .tag = css.CSSA_FontSize, .data = @intFromFloat(@max(1, settings.font_size)) },
        .{ .tag = css.CSSA_MonospaceSize, .data = @intFromFloat(@max(1, settings.monospace_size)) },
        .{ .tag = css.CSSA_Quirks, .data = @intFromBool(settings.quirks) },
        if (settings.palette) |p| .{ .tag = css.CSSA_Palette, .data = @intFromPtr(p) } else .{ .tag = utility.TAG_IGNORE, .data = 0 },
        if (settings.font_hook) |f| .{ .tag = css.CSSA_FontHook, .data = @intFromPtr(f) } else .{ .tag = utility.TAG_IGNORE, .data = 0 },
        .{},
    };
}

fn createCascade(context: *anyopaque, settings: *const seam.Settings) ?*css.Cascade {
    var tags: [10]utility.TagItem = undefined;
    cascadeTags(settings, &tags);
    return cssOf(context).CreateCascadeTagList(&tags);
}
fn disposeCascade(context: *anyopaque, c: *css.Cascade) void {
    cssOf(context).DisposeCascade(c);
}
fn addSheet(context: *anyopaque, c: *css.Cascade, sheet: *css.Sheet) bool {
    return cssOf(context).AddSheet(c, sheet);
}
fn usesHas(context: *anyopaque, c: *css.Cascade) bool {
    return cssOf(context).CascadeUsesHas(c);
}
fn markWords(context: *anyopaque, c: *css.Cascade) u32 {
    return cssOf(context).CascadeMarkWords(c);
}
fn mark(context: *anyopaque, c: *css.Cascade, e: *const css.Element) bool {
    return cssOf(context).MarkElement(c, e);
}
fn style(context: *anyopaque, c: *css.Cascade, e: *const css.Element) ?*const css.Style {
    return cssOf(context).StyleElement(c, e);
}
fn stylePseudo(context: *anyopaque, c: *css.Cascade, pseudo: css.Pseudo) ?*const css.Style {
    return cssOf(context).StylePseudo(c, @intFromEnum(pseudo));
}
fn leave(context: *anyopaque, c: *css.Cascade) void {
    cssOf(context).LeaveElement(c);
}
fn reset(context: *anyopaque, c: *css.Cascade, settings: *const seam.Settings) void {
    var tags: [10]utility.TagItem = undefined;
    cascadeTags(settings, &tags);
    cssOf(context).ResetCascade(c, &tags);
}
fn calc(context: *anyopaque, e: *const css.Calc, basis: f32) f32 {
    return cssOf(context).CalcValue(e, basis);
}

// --- the text seam ---------------------------------------------------------------

pub fn fonts(h: *Held) seam.Fonts {
    return .{ .context = h, .vtable = &fonts_vtable };
}

const fonts_vtable = seam.Fonts.VTable{ .open = openFont, .close = closeFont, .width = widthOf };

/// The generic families diskfont.library's `GenericFamily` numbers, by
/// CSS's: `system-ui` and the `ui-` ones as the nearest of them.
fn genericOf(g: css.Generic) ?u32 {
    return switch (g) {
        .none, .emoji => null,
        .serif, .ui_serif, .math, .fangsong => diskfont.GENERIC_SERIF,
        .sans_serif, .system_ui, .ui_sans_serif, .ui_rounded => diskfont.GENERIC_SANS,
        .monospace, .ui_monospace => diskfont.GENERIC_MONO,
        .cursive => diskfont.GENERIC_CURSIVE,
        .fantasy => diskfont.GENERIC_FANTASY,
    };
}

/// The names the disk's generic families are drawn to the widths of, as
/// svg.datatype takes them.
const stand_ins = [_]struct { []const u8, u32 }{
    .{ "arial", diskfont.GENERIC_SANS },
    .{ "arialmt", diskfont.GENERIC_SANS },
    .{ "helvetica", diskfont.GENERIC_SANS },
    .{ "helvetica neue", diskfont.GENERIC_SANS },
    .{ "arimo", diskfont.GENERIC_SANS },
    .{ "times", diskfont.GENERIC_SERIF },
    .{ "times new roman", diskfont.GENERIC_SERIF },
    .{ "timesnewromanpsmt", diskfont.GENERIC_SERIF },
    .{ "tinos", diskfont.GENERIC_SERIF },
    .{ "courier", diskfont.GENERIC_MONO },
    .{ "courier new", diskfont.GENERIC_MONO },
    .{ "couriernewpsmt", diskfont.GENERIC_MONO },
    .{ "cousine", diskfont.GENERIC_MONO },
};

fn standInOf(name: []const u8) ?u32 {
    for (stand_ins) |s| {
        if (std.ascii.eqlIgnoreCase(s[0], name)) return s[1];
    }
    return null;
}

/// The contents file of the family `font` asks for, and a NUL, into
/// `into`; false where the disk has not even a serif.
fn familyOf(h: *Held, font: *const css.Font, into: []u8) bool {
    const room: u32 = @intCast(into.len);
    for (font.families[0..font.family_count]) |f| {
        if (genericOf(f.generic)) |g| {
            if (h.db.GenericFamily(g, into.ptr, room)) return true;
            continue;
        }
        if (f.generic != .none) continue;
        if (h.db.FindFamily(f.name, into.ptr, room)) return true;
        if (standInOf(mem.span(f.name))) |g| {
            if (h.db.GenericFamily(g, into.ptr, room)) return true;
        }
    }
    return h.db.GenericFamily(diskfont.GENERIC_SERIF, into.ptr, room);
}

/// A font the page opened: diskfont's, and whether it is drawn at all
/// (a size below a 64th of a pixel is not).
pub const Face = struct {
    font: *graphics.TextFont,
    none: bool = false,
};

fn openFont(context: *anyopaque, font: *const css.Font, metrics: *seam.Metrics) ?*anyopaque {
    const h: *Held = @ptrCast(@alignCast(context));
    return openFace(h, font, font.size, metrics);
}

/// `font` at `size` pixels opened, and its measures into `metrics`.
fn openFace(h: *Held, font: *const css.Font, size: f32, metrics: *seam.Metrics) ?*Face {
    const memory = _base.memoryOf(h.hb);
    var name: [128]u8 = undefined;
    const em = seam.fromPx(size);
    const none = em <= 0;
    const used: u32 = @intCast(if (none) seam.unit else em);
    if (!familyOf(h, font, &name)) return romFace(h, used, none, metrics);
    const dfa = [_]utility.TagItem{
        .{ .tag = diskfont.DFA_Weight, .data = @intFromFloat(std.math.clamp(font.weight, 1, 1000)) },
        .{ .tag = diskfont.DFA_Stretch, .data = @intFromFloat(std.math.clamp(font.width * 10, 500, 2000)) },
        .{ .tag = diskfont.DFA_Italic, .data = @intFromBool(font.style.kind != .normal) },
        .{ .tag = diskfont.DFA_Em, .data = used },
        .{},
    };
    const attr = graphics.TextAttr{
        .name = @ptrCast(&name),
        .y_size = @intCast(std.math.clamp((used + 32) / 64, 1, std.math.maxInt(u16))),
        .tags = &dfa,
    };
    const tf = h.db.OpenDiskFont(&attr) orelse return romFace(h, used, none, metrics);
    const face = memory.create(Face) orelse {
        h.gb.CloseFont(tf);
        return null;
    };
    face.* = .{ .font = tf, .none = none };
    const image = tf.image;
    metrics.* = .{
        .ascent = @as(i32, image.baseline) * seam.unit,
        .descent = (@as(i32, image.height) - @as(i32, image.baseline)) * seam.unit,
    };
    if (none) {
        metrics.* = .{ .ascent = 0, .descent = 0 };
        return face;
    }
    // The outline's measures, at the em.
    if (h.tb) |tb| {
        if (h.db.OpenOutlineFontTagList(@ptrCast(&name), &dfa)) |outline| {
            defer h.db.CloseOutlineFont(outline);
            var fm: truetype.FontMetrics = .{};
            tb.FontMetrics(outline.outline, &fm);
            if (fm.units_per_em > 0) {
                const scale = struct {
                    fn of(v: i32, e: i32, upem: u32) i32 {
                        return @intCast(@divTrunc(@as(i64, v) * e, upem));
                    }
                }.of;
                metrics.line_gap = scale(fm.line_gap, em, fm.units_per_em);
                metrics.x_height = scale(fm.x_height, em, fm.units_per_em);
                metrics.cap_height = scale(fm.cap_height, em, fm.units_per_em);
                metrics.underline_offset = -scale(fm.underline_position, em, fm.units_per_em);
                metrics.underline_thickness = scale(fm.underline_thickness, em, fm.units_per_em);
                metrics.strikeout_offset = scale(fm.strikeout_position, em, fm.units_per_em);
                metrics.strikeout_thickness = scale(fm.strikeout_thickness, em, fm.units_per_em);
            }
        }
    }
    metrics.space = measure(h, face, " ", .{});
    metrics.zero = measure(h, face, "0", .{});
    metrics.ideograph = measure(h, face, "\u{6C34}", .{});
    return face;
}

/// The ROM's font, at its size nearest the em, where the disk has no
/// font at all for a text: a page is read in it rather than not at all.
fn romFace(h: *Held, em: u32, none: bool, metrics: *seam.Metrics) ?*Face {
    const rows: u16 = if (em >= 12 * seam.unit) 16 else 8;
    const tf = h.gb.OpenFont(&.{ .name = graphics.POSPAZNAME, .y_size = rows }) orelse return null;
    const face = _base.memoryOf(h.hb).create(Face) orelse {
        h.gb.CloseFont(tf);
        return null;
    };
    face.* = .{ .font = tf, .none = none };
    const image = tf.image;
    metrics.* = .{
        .ascent = @as(i32, image.baseline) * seam.unit,
        .descent = (@as(i32, image.height) - @as(i32, image.baseline)) * seam.unit,
    };
    if (none) {
        metrics.* = .{ .ascent = 0, .descent = 0 };
        return face;
    }
    metrics.space = measure(h, face, " ", .{});
    metrics.zero = measure(h, face, "0", .{});
    return face;
}

fn closeFont(context: *anyopaque, font: *anyopaque) void {
    const h: *Held = @ptrCast(@alignCast(context));
    const face: *Face = @ptrCast(@alignCast(font));
    h.gb.CloseFont(face.font);
    _base.memoryOf(h.hb).destroy(Face, face);
}

fn widthOf(context: *anyopaque, font: *anyopaque, text: []const u8, spacing: seam.Spacing) i32 {
    const h: *Held = @ptrCast(@alignCast(context));
    return measure(h, @ptrCast(@alignCast(font)), text, spacing);
}

/// How far `text` moves the point in `face`, in 64ths: graphics' whole
/// pixels.
fn measure(h: *Held, face: *const Face, text: []const u8, spacing: seam.Spacing) i32 {
    if (face.none or text.len == 0) return 0;
    const tags = [_]utility.TagItem{
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(face.font) },
        .{ .tag = graphics.RPTAG_LetterSpacing, .data = @bitCast(@as(isize, spacing.letter)) },
        .{ .tag = graphics.RPTAG_WordSpacing, .data = @bitCast(@as(isize, spacing.word)) },
        .{},
    };
    h.gb.SetRPAttrs(h.rp, &tags);
    return h.gb.TextLength(h.rp, text.ptr, @intCast(text.len)) * seam.unit;
}

/// The cascade's hook for the units of a font (`ex`, `cap`, `ch`, `ic`).
fn fontHook(hook: *const css.FontHook, font: *const css.Font, size: f32, out: *css.FontMetrics) callconv(.c) bool {
    const h: *Held = @fieldParentPtr("font_hook", @constCast(hook));
    var metrics: seam.Metrics = undefined;
    const face = openFace(h, font, size, &metrics) orelse return false;
    defer closeFont(h, face);
    const px = struct {
        fn of(v: i32) f32 {
            return @as(f32, @floatFromInt(v)) / seam.unit;
        }
    }.of;
    out.* = .{
        .x_height = px(metrics.x_height),
        .cap_height = px(metrics.cap_height),
        .zero_advance = px(metrics.zero),
        .ideograph_advance = px(metrics.ideograph),
    };
    return true;
}

// --- fetching ---------------------------------------------------------------------

pub fn fetcher(h: *Held) ?engine.page.Fetch {
    if (h.fetch == null) return null;
    return .{ .context = h, .fetch = fetch, .release = release };
}

/// `address` read against the page's `<base>`, itself read against the
/// page's own address, and fetched through the program's hook.
fn fetch(context: *anyopaque, address: []const u8, base: ?[]const u8) ?[]const u8 {
    const h: *Held = @ptrCast(@alignCast(context));
    const hook = h.fetch orelse return null;
    var from: http.address.Location = .{};
    if (h.document.address) |a| {
        if (!from.take(mem.span(a))) return null;
    }
    if (base) |b| {
        var based: http.address.Location = .{};
        switch (http.address.resolve(h.ub, &from, b, &based)) {
            .there => from = based,
            else => {},
        }
    }
    var into: http.address.Location = .{};
    switch (http.address.resolve(h.ub, &from, address, &into)) {
        .there => {},
        else => return null,
    }
    var length: usize = 0;
    const bytes = hook.fetch(hook, into.name(), &length) orelse return null;
    return bytes[0..length];
}

fn release(context: *anyopaque, bytes: []const u8) void {
    const h: *Held = @ptrCast(@alignCast(context));
    const hook = h.fetch orelse return;
    hook.release(hook, bytes.ptr, bytes.len);
}

/// 64ths of a pixel to whole pixels, the half up, as a browser snaps
/// what it draws.
pub fn pixels(v: i32) i32 {
    return @divFloor(v + seam.unit / 2, seam.unit);
}
