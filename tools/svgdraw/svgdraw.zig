// SPDX-License-Identifier: MIT
//! svgdraw: SVG files drawn on the host as svg.datatype draws them -
//! its own reading and drawing (`classes/datatypes/svg/`) and
//! vector.library's module, styled by css.library's, its text in the
//! fonts of a directory read by truetype.library's code and shaped by
//! truetypeshaping.library's, its pictures read as the datatypes read
//! them (`tools/pictures`). Shared by svgcompare, which compares such
//! drawings with another renderer's, and htmlcompare, whose pages name
//! SVG files as pictures.
//!
//! A file whose `foreignObject` holds something is drawn by the hook a
//! program gives (`Foreign`), as svg.datatype 1.18 hands one to
//! html.library: htmlcompare's draws it as a page with its own engine;
//! svgcompare gives none, and such a file is drawn here, a
//! `foreignObject` drawing nothing.

const std = @import("std");
const sdk = @import("sdk");
const vector = sdk.vector;
const module = @import("vector");
const svg = @import("svg");
/// svg.datatype 1.28's copies of what a document names in other files.
pub const external = svg.external;
const style_ = @import("css");
const css = sdk.css;
const utility = sdk.utility;
const tt = @import("truetype");
const shaping = @import("shaping");
const truetype = sdk.truetype;
const tts = sdk.truetypeshaping;
const UnicodeBase = sdk.interface.unicode.UnicodeBase;
const diskfont = sdk.diskfont;
const graphics = sdk.graphics;
const document = svg.document;
const pictures = @import("pictures");
const Io = std.Io;

/// css.library's calls by their names, straight onto its module, for
/// `svg.draw` to call as it calls the library: on the caller's stack,
/// in the host's memory, each call as the library's wrapper of it makes
/// it.
pub const DirectCss = struct {
    const Cascade = style_.cascade.Cascade;

    /// The module's memory on the host, and svg's host sort.
    const css_memory = style_.memory.Memory{ .allocFn = alloc, .freeFn = free, .sorter = .{ .sortFn = document.host_sorter.sortFn } };

    fn alloc(_: ?*anyopaque, bytes: usize) ?[*]align(8) u8 {
        const block = std.heap.smp_allocator.alignedAlloc(u8, .@"8", bytes) catch return null;
        return block.ptr;
    }

    fn free(_: ?*anyopaque, block: [*]align(8) u8, bytes: usize) void {
        std.heap.smp_allocator.free(block[0..bytes]);
    }

    fn cascadeOf(cascade: anytype) *Cascade {
        return @ptrCast(@alignCast(@constCast(cascade)));
    }

    /// The tags svg.datatype gives a cascade, over `settings`.
    fn settingsOf(tags: ?[*]const utility.TagItem, settings: style_.cascade.Settings) style_.cascade.Settings {
        var s = settings;
        const list = tags orelse return s;
        var i: usize = 0;
        while (list[i].tag != utility.TAG_DONE) : (i += 1) switch (list[i].tag) {
            css.CSSA_Width => s.width = @floatFromInt(list[i].data),
            css.CSSA_Height => s.height = @floatFromInt(list[i].data),
            css.CSSA_Scheme => s.dark = list[i].data == @intFromEnum(css.Scheme.dark),
            else => {},
        };
        return s;
    }

    fn textOf(data: usize) ?[]const u8 {
        if (data == 0) return null;
        const text: [*:0]const u8 = @ptrFromInt(data);
        return std.mem.span(text);
    }

    pub fn CreateCascadeTagList(_: *DirectCss, tags: ?[*]const utility.TagItem) ?*css.Cascade {
        return @ptrCast(Cascade.init(css_memory, settingsOf(tags, .{})) catch return null);
    }
    pub fn DisposeCascade(_: *DirectCss, cascade: ?*css.Cascade) void {
        if (cascade) |c| cascadeOf(c).deinit();
    }
    pub fn AddSheet(_: *DirectCss, cascade: *css.Cascade, sheet: *css.Sheet) bool {
        cascadeOf(cascade).addSheet(@ptrCast(@alignCast(sheet))) catch return false;
        return true;
    }
    pub fn ResetCascade(_: *DirectCss, cascade: *css.Cascade, tags: ?[*]const utility.TagItem) void {
        const c = cascadeOf(cascade);
        var settings = settingsOf(tags, c.settings);
        settings.mark_walk = false;
        c.reset(settings);
    }
    pub fn CascadeUsesHas(_: *DirectCss, cascade: *const css.Cascade) bool {
        return cascadeOf(cascade).usesLookAhead() catch false;
    }
    pub fn CascadeMarkWords(_: *DirectCss, cascade: *const css.Cascade) u32 {
        return cascadeOf(cascade).markWords() catch 0;
    }
    pub fn StyleElement(_: *DirectCss, cascade: *css.Cascade, element: *const css.Element) ?*const css.Style {
        return cascadeOf(cascade).enter(element) catch null;
    }
    pub fn MarkElement(_: *DirectCss, cascade: *css.Cascade, element: *const css.Element) bool {
        return cascadeOf(cascade).mark(element);
    }
    pub fn LeaveElement(_: *DirectCss, cascade: *css.Cascade) void {
        cascadeOf(cascade).leave();
    }
    pub fn EnterShadowTree(_: *DirectCss, cascade: *css.Cascade, host: ?*const css.Style) bool {
        cascadeOf(cascade).enterShadow(host) catch return false;
        return true;
    }
    pub fn LeaveShadowTree(_: *DirectCss, cascade: *css.Cascade) void {
        cascadeOf(cascade).leaveShadow();
    }
    pub fn ParseSheetTagList(_: *DirectCss, text: [*]const u8, length: usize, tags: ?[*]const utility.TagItem) ?*css.Sheet {
        var options = style_.sheet.Options{};
        if (tags) |list| {
            var i: usize = 0;
            while (list[i].tag != utility.TAG_DONE) : (i += 1) switch (list[i].tag) {
                css.CSSA_Origin => options.origin = switch (list[i].data) {
                    @intFromEnum(css.Origin.user_agent) => .user_agent,
                    @intFromEnum(css.Origin.user) => .user,
                    else => .author,
                },
                css.CSSA_Media => options.media = textOf(list[i].data),
                else => {},
            };
        }
        return @ptrCast(style_.sheet.parse(css_memory, text[0..length], options) catch return null);
    }
    pub fn DisposeSheet(_: *DirectCss, sheet: ?*css.Sheet) void {
        if (sheet) |it| style_.sheet.dispose(@ptrCast(@alignCast(it)));
    }
    pub fn ParseDeclarations(_: *DirectCss, text: [*]const u8, length: usize) ?*css.Declarations {
        return @ptrCast(style_.sheet.parseDeclarations(css_memory, text[0..length]) catch return null);
    }
    pub fn ParseHints(_: *DirectCss, hints: [*]const css.Hint, count: u32) ?*css.Declarations {
        return @ptrCast(style_.sheet.parseHints(css_memory, count, hints, hintAt) catch return null);
    }
    fn hintAt(hints: [*]const css.Hint, i: usize) style_.sheet.Hint {
        return .{ .name = std.mem.span(hints[i].name), .value = hints[i].value[0..hints[i].length] };
    }
    pub fn DisposeDeclarations(_: *DirectCss, declarations: ?*css.Declarations) void {
        if (declarations) |it| style_.sheet.disposeDeclarations(@ptrCast(@alignCast(it)));
    }
};

/// vector.library's calls by their names, straight onto its module, for
/// `svg.draw` to call as it calls the library.
pub const Direct = @import("vectordirect").Direct(memory);

/// What draws a file whose `foreignObject` holds something, as
/// svg.datatype 1.18 has html.library draw it: `draw` is handed the
/// file's text, the size of the picture in pixels and the `viewBox` its
/// root is given where it has none (`svg.pageView`) - its
/// `preserveAspectRatio` then none, as svg.datatype 1.19 has it -, and answers the
/// picture's pixels, R, G, B, A straight, `width` by `height`, in
/// memory of `gpa`'s - laid out as a page of that size from the file
/// read as XML, its root `svg` filling it, its links taken off, nothing
/// but `data:` addresses read, drawn over nothing -, or null where it
/// cannot, and the file is drawn here.
pub const Foreign = struct {
    context: *anyopaque,
    draw: *const fn (context: *anyopaque, gpa: std.mem.Allocator, text: []const u8, width: u32, height: u32, view: ?vector.Rect) ?[]u8,
};

/// What svg.datatype 1.18 edits a file's tree with before its page is
/// laid out - its root's `viewBox` as text, its links taken off -, for
/// a program's `Foreign` to do the same.
pub const foreign = svg.foreign;

/// How many of the pages `Foreign` draws a thread makes inside one
/// another: as svg.datatype counts a task's (`svg.foreign.max_depth`).
threadlocal var pages_deep: u32 = 0;

/// Fonts and pictures for `svg.draw`, as svg.datatype has them from
/// diskfont.library, truetype.library, truetypeshaping.library and
/// datatypes.library: the faces of Liberation's files, read by
/// truetype.library's code and shaped by truetypeshaping.library's, and
/// PNGs.
pub const Sources = struct {
    io: Io,
    /// unicode.library on the host's exec, which the shaping asks what
    /// each character is.
    unicode_base: *UnicodeBase,
    /// Liberation's directory; null for no text.
    fonts: ?[]const u8,
    /// The directory of the SVG file being drawn, which the relative
    /// addresses of its pictures start at.
    directory: []const u8 = ".",
    /// Made as a page's picture (`PDTA_AsImage`): a `data:` address read
    /// alone.
    as_image: bool = false,
    /// Its texts drawn as their glyphs' cells (`PDTA_HitBoxes`, svg.datatype
    /// 1.21): a page's file it finds a point on in.
    hit_boxes: bool = false,
    /// Drawn as in a dark colour scheme (`PDTA_Dark`, svg.datatype 1.26):
    /// a page's picture in a box whose used colour scheme is dark.
    dark: bool = false,
    /// The id of the element the picture's address names after its `#`
    /// (`x.svg#id`): it matches `:target`, as svg.datatype 1.28 reads
    /// `DTA_SourceAddress`; empty for none.
    target: []const u8 = "",
    /// The families of CSS's generic ones - serif, sans-serif,
    /// monospace, cursive, fantasy -: resvg's tests' unless a program
    /// gives its own (htmlcompare: Liberation's, as its pages').
    generic_families: []const []const u8 = &generics,
    /// What draws a file whose `foreignObject` holds something; none,
    /// and it is drawn here (svgcompare's).
    foreign: ?Foreign = null,
    opened: std.ArrayList(Opened) = .empty,
    files: ?[]const FontFile = null,

    /// One font file of --fonts, as diskfont.library lists it: the
    /// family its fonts give themselves, how heavy and how wide it is
    /// drawn, and whether it leans.
    const FontFile = struct {
        family: []const u8,
        bytes: []const u8,
        weight: u16,
        stretch: u16,
        italic: bool,
    };

    /// The faces opened, by the family and what was asked.
    const Opened = struct {
        family: []const u8,
        want: svg.Want,
        face: ?*diskfont.OutlineFont,
    };

    /// The generic families as resvg's tests set them.
    const generics = [_][]const u8{ "Noto Serif", "Noto Sans", "Noto Mono", "Yellowtail", "Sedgwick Ave Display" };
    /// The disk's own names of the three, a disk without the others'
    /// fallen back to.
    const disk_families = [_]struct { font: []const u8, family: []const u8 }{
        .{ .font = "serif", .family = "Noto Serif" },
        .{ .font = "sans", .family = "Noto Sans" },
        .{ .font = "mono", .family = "Noto Mono" },
    };

    fn fontOf(outline: *truetype.Outline) *const tt.outline.Font {
        return @ptrCast(@alignCast(outline));
    }

    /// The font files of --fonts, read the first time they are asked
    /// for.
    fn fontFiles(s: *Sources) []const FontFile {
        if (s.files) |files| return files;
        s.files = &.{};
        const dir_path = s.fonts orelse return &.{};
        const gpa = std.heap.page_allocator;
        var list: std.ArrayList(FontFile) = .empty;
        var dir = Io.Dir.cwd().openDir(s.io, dir_path, .{ .iterate = true }) catch return &.{};
        defer dir.close(s.io);
        var it = dir.iterate();
        while (it.next(s.io) catch null) |entry| {
            if (entry.kind != .file) continue;
            if (!std.mem.endsWith(u8, entry.name, ".ttf") and !std.mem.endsWith(u8, entry.name, ".otf")) continue;
            const bytes = dir.readFileAlloc(s.io, entry.name, gpa, .limited(32 << 20)) catch continue;
            const font = gpa.create(tt.outline.Font) catch continue;
            if (!tt.outline.open(font, bytes.ptr, @intCast(bytes.len), 0, null, 0)) continue;
            var called: [64]u8 = undefined;
            var len = tt.names.nameOf(font, truetype.TTNAME_TYPO_FAMILY, &called, called.len);
            if (len == 0) len = tt.names.nameOf(font, truetype.TTNAME_FAMILY, &called, called.len);
            if (len == 0) continue;
            const family = gpa.dupe(u8, called[0..@min(len, called.len - 1)]) catch continue;
            list.append(gpa, .{
                .family = family,
                .bytes = bytes,
                .weight = font.weight,
                .stretch = font.stretch,
                .italic = font.style & graphics.FSF_ITALIC != 0,
            }) catch continue;
        }
        s.files = list.items;
        return list.items;
    }

    /// A family by its fonts' name, as diskfont.library's `FindFamily`
    /// finds it: its name and ".font".
    pub fn FindFamily(s: *Sources, name: [*:0]const u8, into: [*]u8, size: u32) bool {
        const asked = std.mem.span(name);
        for (s.fontFiles()) |file| {
            if (std.ascii.eqlIgnoreCase(file.family, asked)) return named(file.family, into, size);
        }
        return false;
    }

    /// The generic families resvg's tests are drawn with, or the
    /// program's.
    pub fn GenericFamily(s: *Sources, generic: u32, into: [*]u8, size: u32) bool {
        if (generic >= s.generic_families.len) return false;
        return named(s.generic_families[generic], into, size);
    }

    fn named(family: []const u8, into: [*]u8, size: u32) bool {
        const suffix = ".font";
        if (size < family.len + suffix.len + 1) return false;
        @memcpy(into[0..family.len], family);
        @memcpy(into[family.len..][0..suffix.len], suffix);
        into[family.len + suffix.len] = 0;
        return true;
    }

    /// A family's face nearest `want`, as diskfont.library's
    /// `OpenOutlineFontTagList` chooses it, opened once and kept.
    pub fn OpenFace(s: *Sources, name: [*:0]const u8, want: *const svg.Want) ?*diskfont.OutlineFont {
        const n = std.mem.span(name);
        for (s.opened.items) |o| {
            if (o.want.same(want) and std.mem.eql(u8, o.family, n)) return o.face;
        }
        const gpa = std.heap.page_allocator;
        const face = s.load(n, want);
        s.opened.append(gpa, .{ .family = gpa.dupe(u8, n) catch return null, .want = want.*, .face = face }) catch return null;
        return face;
    }

    fn load(s: *Sources, name: []const u8, want: *const svg.Want) ?*diskfont.OutlineFont {
        const gpa = std.heap.page_allocator;
        if (s.fonts == null) return null;
        for (fallbacks) |family| {
            if (!std.mem.eql(u8, family.font, name)) continue;
            const path = std.fmt.allocPrint(gpa, "{s}/{s}", .{ s.fonts.?, family.file }) catch return null;
            const bytes = Io.Dir.cwd().readFileAlloc(s.io, path, gpa, .limited(16 << 20)) catch return null;
            return outlineOf(bytes, want, 400);
        }
        var family = if (std.mem.endsWith(u8, name, ".font")) name[0 .. name.len - 5] else name;
        for (disk_families) |own| {
            if (std.mem.eql(u8, own.font, family)) family = own.family;
        }
        // CSS's choice: the nearest width, the slant, the nearest weight.
        var best: ?*const FontFile = null;
        var best_rank: u64 = 0;
        for (s.fontFiles()) |*file| {
            if (!std.ascii.eqlIgnoreCase(file.family, family)) continue;
            const rank = rankOf(want, file);
            if (best != null and rank >= best_rank) continue;
            best = file;
            best_rank = rank;
        }
        const file = best orelse return null;
        return outlineOf(file.bytes, want, file.weight);
    }

    fn rankOf(want: *const svg.Want, file: *const FontFile) u64 {
        const stretch: u64 = stretchRank(want.stretch, file.stretch);
        const slant: u64 = if (file.italic == want.italic) 0 else 1;
        const weight: u64 = weightRank(want.weight, file.weight);
        return (stretch << 34) | (slant << 33) | weight;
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

    /// A font file's bytes read as an outline, a variable one set where
    /// `want` asks - the weight and width first, then its own values,
    /// the later winning - and told bold and italic as diskfont.library
    /// tells them.
    fn outlineOf(bytes: []const u8, want: *const svg.Want, weight: u16) ?*diskfont.OutlineFont {
        const gpa = std.heap.page_allocator;
        var listed: [svg.max_axes + 1]truetype.AxisValue = undefined;
        const listed_count = want.axesInto(&listed);
        var values: [svg.max_axes + 3]truetype.AxisValue = undefined;
        values[0] = .{ .tag = truetype.tableTag("wght"), .value = @floatFromInt(want.weight) };
        values[1] = .{ .tag = truetype.tableTag("wdth"), .value = @as(f32, @floatFromInt(want.stretch)) / 10 };
        var count: usize = 2;
        for (listed[0..listed_count]) |one| {
            const at = for (values[0..count], 0..) |have, index| {
                if (have.tag == one.tag) break index;
            } else count;
            values[at] = one;
            if (at == count) count += 1;
        }
        const font = gpa.create(tt.outline.Font) catch return null;
        if (!tt.outline.open(font, bytes.ptr, @intCast(bytes.len), 0, &values, @intCast(count))) return null;
        var style = font.style & graphics.FSF_ITALIC;
        const axes = font.vary.axis_count;
        var drawn_weight = weight;
        for (0..axes) |index| {
            const axis = tt.variation.axisOf(font, @intCast(index));
            if (axis.tag == truetype.tableTag("wght")) drawn_weight = font.weight;
            if (axis.tag == truetype.tableTag("slnt") and axis.value != 0) style |= graphics.FSF_ITALIC;
            if (axis.tag == truetype.tableTag("ital") and axis.value >= 0.5) style |= graphics.FSF_ITALIC;
        }
        if (drawn_weight >= 600) style |= graphics.FSF_BOLD;
        const outline = gpa.create(diskfont.OutlineFont) catch return null;
        outline.* = .{ .outline = @ptrCast(font), .style = style };
        return outline;
    }

    pub fn FontAxes(_: *Sources, outline: *truetype.Outline, axes: ?[*]truetype.Axis, room: u32) u32 {
        const font = fontOf(outline);
        const count = font.vary.axis_count;
        if (axes) |into| {
            var index: u32 = 0;
            while (index < count and index < room) : (index += 1) into[index] = tt.variation.axisOf(font, index);
        }
        return count;
    }

    pub fn CloseFace(_: *Sources, _: *diskfont.OutlineFont) void {}

    /// The families a character is looked for in that its font lacks,
    /// as a disk's font.prefs might name them, each one of the test
    /// fonts.
    const fallbacks = [_]struct { font: []const u8, file: []const u8 }{
        .{ .font = "devanagari.font", .file = "NotoSansDevanagari-Regular.ttf" },
        .{ .font = "cjk-jp.font", .file = "MPLUS1p-Regular.ttf" },
        .{ .font = "arabic.font", .file = "Amiri-Regular.ttf" },
        .{ .font = "malayalam.font", .file = "NotoSansMalayalam-Regular.ttf" },
    };

    pub fn FallbackFamily(_: *Sources, index: u32, name: [*]u8, size: u32) bool {
        if (index >= fallbacks.len) return false;
        const family = fallbacks[index].font;
        if (size < family.len + 1) return false;
        @memcpy(name[0..family.len], family);
        name[family.len] = 0;
        return true;
    }
    pub fn GlyphIndex(_: *Sources, outline: *truetype.Outline, code: u32) u32 {
        return tt.outline.glyphIndex(fontOf(outline), code);
    }
    /// English, as the tests are drawn for.
    pub fn UserLanguage(_: *Sources, index: u32) ?[*:0]const u8 {
        return if (index == 0) "en" else null;
    }
    /// Whether a `foreignObject`'s content is drawn - `requiredExtensions`
    /// asks -: where the program gives what draws it.
    pub fn DrawsForeign(s: *Sources) bool {
        return s.foreign != null;
    }

    /// A block's length is kept in the 16 bytes before it.
    const block_header = 16;

    fn allocate(_: *anyopaque, bytes: usize) ?[*]u8 {
        const block = std.heap.page_allocator.alignedAlloc(u8, .@"16", bytes + block_header) catch return null;
        const length: *usize = @ptrCast(block.ptr);
        length.* = block.len;
        return block.ptr + block_header;
    }
    fn release(_: *anyopaque, block: [*]u8) void {
        const start: [*]align(16) u8 = @alignCast(block - block_header);
        const length: *usize = @ptrCast(start);
        std.heap.page_allocator.free(start[0..length.*]);
    }
    fn fontIn(context: *anyopaque) *const tt.outline.Font {
        return @ptrCast(@alignCast(context));
    }
    fn advanceOf(context: *anyopaque, glyph: u32) i32 {
        return tt.outline.advanceOf(fontIn(context), glyph);
    }
    fn kerningOf(context: *anyopaque, left: u32, right: u32) i32 {
        return tt.outline.kerningOf(fontIn(context), left, right);
    }
    fn glyphOf(context: *anyopaque, char: u32) u32 {
        return tt.outline.glyphIndex(fontIn(context), char);
    }
    fn variantOf(context: *anyopaque, char: u32, selector: u32) u32 {
        return tt.outline.glyphVariant(fontIn(context), char, selector);
    }
    /// A glyph's measures upright in a column, as truetype.library's
    /// `GlyphVerticalMetrics` gives them to a column's shaping.
    fn columnOf(context: *anyopaque, glyph: u32) truetype.VerticalMetrics {
        const font = fontIn(context);
        if (glyph >= font.glyph_count) return .{};
        var box: truetype.GlyphMetrics = .{ .advance = tt.outline.advanceOf(font, glyph) };
        if (tt.vertical.needsBox(font)) {
            const b = tt.outline.boxOf(font, glyph);
            box.left_bearing = tt.outline.leftBearingOf(font, glyph);
            box.x_min = b[0];
            box.y_min = b[1];
            box.x_max = b[2];
            box.y_max = b[3];
        }
        const measures: truetype.FontMetrics = .{ .units_per_em = font.units_per_em, .ascender = font.ascender, .descender = font.descender };
        return tt.vertical.measure(font, glyph, &box, &measures);
    }
    fn tableOf(font: *const tt.outline.Font, comptime letters: *const [4]u8) []const u8 {
        const table = tt.outline.findTableByTag(font, truetype.tableTag(letters)) orelse return &.{};
        return (font.data + table.at)[0..table.len];
    }

    /// A text shaped as truetypeshaping.library's `ShapeText` shapes it,
    /// with the font's tables and what truetype.library's code reads
    /// from it.
    pub fn ShapeText(s: *Sources, outline: *truetype.Outline, text: []const u8, direction: u32, language: u32, features: ?[*]const tts.Feature, run: *tts.ShapedRun) i32 {
        const font = fontOf(outline);
        const context: *anyopaque = @ptrCast(@constCast(font));
        var feature_count: usize = 0;
        if (features) |list| {
            while (list[feature_count].tag != 0) feature_count += 1;
        }
        const request: shaping.text.Text = .{
            .memory = .{ .context = context, .allocFn = allocate, .freeFn = release },
            .unicode_base = s.unicode_base,
            .font = .{
                .gdef = .{ .bytes = tableOf(font, "GDEF") },
                .gsub = .{ .bytes = tableOf(font, "GSUB") },
                .gpos = .{ .bytes = tableOf(font, "GPOS") },
                .context = context,
                .advanceFn = advanceOf,
                .kerningFn = kerningOf,
                .glyphFn = glyphOf,
                .variantFn = variantOf,
                .columnFn = columnOf,
            },
            .bytes = text,
            .backward = direction == tts.TTS_RIGHT_TO_LEFT,
            // A stretch upright down a column, as the library shapes one
            // (`TTS_TOP_TO_BOTTOM`): svg.datatype 1.24's `vhal`.
            .down = direction == tts.TTS_TOP_TO_BOTTOM,
            .language = language,
            .features = if (features) |list| list[0..feature_count] else &.{},
        };
        return shaping.text.shapeText(&request, run);
    }
    /// A text's bidirectional levels as truetypeshaping.library's
    /// `BidiLevels` finds them.
    pub fn BidiLevels(s: *Sources, text: []const u8, direction: u32, levels: []u8) i32 {
        const base: shaping.bidi.Base = switch (direction) {
            tts.TTS_LEFT_TO_RIGHT => .left_to_right,
            tts.TTS_RIGHT_TO_LEFT => .right_to_left,
            else => .first_strong,
        };
        var context: u8 = 0;
        const lender: shaping.buffer.Memory = .{ .context = &context, .allocFn = allocate, .freeFn = release };
        if (!shaping.bidi.resolve(lender, s.unicode_base, text, base, levels)) return tts.TTSERR_NOMEM;
        return tts.TTS_OK;
    }
    pub fn GlyphMetrics(_: *Sources, outline: *truetype.Outline, glyph: u32, metrics: *truetype.GlyphMetrics) bool {
        const font = fontOf(outline);
        metrics.* = .{};
        if (glyph >= font.glyph_count) return false;
        const box = tt.outline.boxOf(font, glyph);
        metrics.* = .{
            .advance = tt.outline.advanceOf(font, glyph),
            .left_bearing = tt.outline.leftBearingOf(font, glyph),
            .x_min = box[0],
            .y_min = box[1],
            .x_max = box[2],
            .y_max = box[3],
        };
        return true;
    }
    pub fn GlyphVerticalMetrics(s: *Sources, outline: *truetype.Outline, glyph: u32, metrics: *truetype.VerticalMetrics) bool {
        const font = fontOf(outline);
        metrics.* = .{};
        var box: truetype.GlyphMetrics = undefined;
        if (!s.GlyphMetrics(outline, glyph, &box)) return false;
        var measures: truetype.FontMetrics = undefined;
        s.FontMetrics(outline, &measures);
        metrics.* = tt.vertical.measure(font, glyph, &box, &measures);
        return true;
    }
    pub fn CharOrientation(s: *Sources, code: u32) sdk.unicode.VerticalOrientation {
        return s.unicode_base.CharOrientation(code);
    }
    pub fn GlyphSegments(_: *Sources, outline: *truetype.Outline, glyph: u32, out: *truetype.Segments) i32 {
        const font = fontOf(outline);
        out.verb_count = 0;
        out.point_count = 0;
        if (glyph >= font.glyph_count) return truetype.TRUETYPEERR_GLYPH;
        const gpa = std.heap.page_allocator;
        const points = gpa.alloc(tt.outline.Point, font.max_points + 1) catch return truetype.TRUETYPEERR_NOMEM;
        defer gpa.free(points);
        const ends = gpa.alloc(u32, font.max_contours + 1) catch return truetype.TRUETYPEERR_NOMEM;
        defer gpa.free(ends);
        const flags = gpa.alloc(u8, font.max_points + 1) catch return truetype.TRUETYPEERR_NOMEM;
        defer gpa.free(flags);
        var c = tt.outline.Contours{ .points = points, .ends = ends, .flags = flags };
        // A varied glyph reads its deltas in room of their own.
        const scratch = gpa.alignedAlloc(u8, .of(f32), if (tt.outline.isVaried(font)) tt.variation.Scratch.bytes(font.max_points + 1) else 0) catch return truetype.TRUETYPEERR_NOMEM;
        defer gpa.free(scratch);
        if (scratch.len != 0) c.vary = tt.variation.Scratch.within(scratch.ptr, font.max_points + 1);
        if (!tt.outline.contours(font, glyph, &c, .{ 1, 0, 0, 1, 0, 0 }, 0)) return truetype.TRUETYPEERR_GLYPH;
        return tt.segments.write(&c, out);
    }
    pub fn FontMetrics(_: *Sources, outline: *truetype.Outline, metrics: *truetype.FontMetrics) void {
        const font = fontOf(outline);
        const most = tt.segments.mostOf(font);
        metrics.* = .{
            .units_per_em = font.units_per_em,
            .glyph_count = font.glyph_count,
            .ascender = font.ascender,
            .descender = font.descender,
            .line_gap = font.line_gap,
            .x_height = font.x_height,
            .cap_height = font.cap_height,
            .underline_position = font.underline_position,
            .underline_thickness = font.underline_thickness,
            .strikeout_position = font.strikeout_position,
            .strikeout_thickness = font.strikeout_thickness,
            .subscript_offset = font.subscript_offset,
            .superscript_offset = font.superscript_offset,
            .most_verbs = most[0],
            .most_points = most[1],
            .style = font.style,
            .weight = font.weight,
            .stretch = font.stretch,
        };
    }

    pub fn GlyphPaints(_: *Sources, outline: *truetype.Outline, glyph: u32, steps: ?[*]truetype.PaintStep, room: u32) u32 {
        const font = fontOf(outline);
        if (glyph >= font.glyph_count) return 0;
        return tt.colour.stepsOf(font, glyph, steps, room);
    }
    pub fn GlyphPicture(_: *Sources, outline: *truetype.Outline, glyph: u32, picture: *truetype.Picture) bool {
        picture.* = tt.picture.pictureOf(fontOf(outline), glyph) orelse return false;
        return true;
    }
    pub fn GlyphDocument(_: *Sources, outline: *truetype.Outline, glyph: u32, glyph_document: *truetype.Document) bool {
        glyph_document.* = tt.document.documentOf(fontOf(outline), glyph) orelse return false;
        return true;
    }

    /// Room for a glyph the drawing's work block is too short for.
    pub fn AllocRoom(_: *Sources, bytes: usize) ?svg.Room {
        return std.heap.page_allocator.alignedAlloc(u8, .of(vector.Point), bytes) catch null;
    }
    pub fn FreeRoom(_: *Sources, room: svg.Room) void {
        std.heap.page_allocator.free(room);
    }

    /// The picture of a `data:` address, or of the file an address
    /// names from the SVG file's directory: an SVG document's text, or
    /// pens.
    pub fn OpenImage(s: *Sources, href: []const u8) ?svg.Image {
        const gpa = std.heap.page_allocator;
        if (svg.data.payloadOf(href)) |payload| {
            const room = gpa.alloc(u8, svg.data.payloadMost(payload)) catch return null;
            defer gpa.free(room);
            return imageOf(svg.data.decodePayload(payload, room) orelse return null);
        }
        if (s.as_image) return null;
        const place = svg.address.placeOf(href) orelse return null;
        var path_room: [4096]u8 = undefined;
        const path = svg.address.hostPath(place, s.directory, &path_room) orelse return null;
        const bytes = Io.Dir.cwd().readFileAlloc(s.io, path, gpa, .limited(64 << 20)) catch return null;
        defer gpa.free(bytes);
        return imageOf(bytes);
    }

    /// The picture a file in memory is, as `OpenImage` gives one.
    pub fn OpenImageBytes(_: *Sources, bytes: []const u8) ?svg.Image {
        return imageOf(bytes);
    }

    /// The picture `bytes` are: an SVG document, unpacked when packed,
    /// as the datatype gives one, or a PNG, GIF or JPEG as pens.
    fn imageOf(bytes: []const u8) ?svg.Image {
        const gpa = std.heap.page_allocator;
        if (bytes.len >= 2 and bytes[0] == 0x1F and bytes[1] == 0x8B) {
            var reader: Io.Reader = .fixed(bytes);
            var whole: Io.Writer.Allocating = .init(gpa);
            var unpacker: std.compress.flate.Decompress = .init(&reader, .gzip, &.{});
            _ = unpacker.reader.streamRemaining(&whole.writer) catch return null;
            const unpacked = whole.toOwnedSlice() catch return null;
            if (!svg.document.startsSvg(unpacked)) return null;
            return .{ .document = unpacked, .handle = null };
        }
        if (svg.document.startsSvg(bytes)) {
            const copy = gpa.dupe(u8, bytes) catch return null;
            return .{ .document = copy, .handle = null };
        }
        const picture = pictures.readPng(gpa, bytes) catch pictures.readGif(gpa, bytes) catch pictures.readJpeg(gpa, bytes) catch pictures.readWebp(gpa, bytes) catch return null;
        defer gpa.free(picture.rgba);
        const pens = gpa.alloc(graphics.Pen, @as(usize, picture.width) * picture.height) catch return null;
        for (pens, 0..) |*pen, i| {
            const p = picture.rgba[i * 4 ..][0..4];
            pen.* = @as(u32, p[3]) << 24 | @as(u32, p[0]) << 16 | @as(u32, p[1]) << 8 | p[2];
        }
        return .{ .pens = pens.ptr, .width = picture.width, .height = picture.height, .bytes_per_row = picture.width * 4, .handle = @ptrCast(pens.ptr) };
    }
    pub fn CloseImage(_: *Sources, image: svg.Image) void {
        const gpa = std.heap.page_allocator;
        if (image.document) |text| return gpa.free(text);
        const pens: [*]graphics.Pen = @ptrCast(@alignCast(image.handle.?));
        std.heap.page_allocator.free(pens[0 .. @as(usize, image.width) * image.height]);
    }
};

/// The module's memory from the host's.
pub const memory = module.Memory{ .allocFn = hostAlloc, .freeFn = hostFree };

fn hostAlloc(_: ?*anyopaque, bytes: usize) ?[*]align(8) u8 {
    const block = std.heap.page_allocator.alignedAlloc(u8, .@"8", bytes) catch return null;
    return block.ptr;
}

fn hostFree(_: ?*anyopaque, block: [*]align(8) u8, bytes: usize) void {
    std.heap.page_allocator.free(block[0..bytes]);
}

pub const Picture = pictures.Picture;

/// `text` drawn `size` by `size`; null when it is not SVG.
pub fn drawSvg(gpa: std.mem.Allocator, sources: *Sources, file_text: []u8, width: u32, height: u32) !?Picture {
    return drawInto(gpa, sources, file_text, width, height, null);
}

/// `text` drawn `width` by `height`: its own size stretched to it, or
/// drawn into the box `box` and that stretched to it, as svg.datatype
/// draws one at `PDTA_ViewportWidth` and `-Height` (`svg.intrinsicIn`).
fn drawInto(gpa: std.mem.Allocator, sources: *Sources, file_text: []u8, width: u32, height: u32, box: ?[2]f32) !?Picture {
    // A DOCTYPE's entities put in, as the datatype does.
    var text = file_text;
    if (svg.entity.declared(text)) |declared| {
        if (svg.entity.expandedSize(text, &declared)) |size| {
            const grown = try gpa.alloc(u8, size);
            text = svg.entity.expand(file_text, &declared, grown);
        }
    }
    defer if (text.ptr != file_text.ptr) gpa.free(text);
    const counts = document.count(text) orelse return null;
    // A file the program's hook may draw, kept as it is for it: reading
    // it here undoes its references in place.
    const page_text: ?[]u8 = if (counts.foreign and sources.foreign != null) try gpa.dupe(u8, text) else null;
    defer if (page_text) |kept| gpa.free(kept);
    const bytes = document.bytesFor(counts);
    const block = try gpa.alignedAlloc(u8, .@"8", @max(bytes, 8));
    defer gpa.free(block);
    const doc = document.build(text, counts, block[0..bytes], document.host_sorter);
    if (page_text) |kept| {
        if (pageOf(gpa, sources.foreign.?, &doc, kept, width, height, box != null)) |picture| return picture;
    }
    const pens = try gpa.alloc(sdk.graphics.Pen, @as(usize, width) * height);
    defer gpa.free(pens);
    @memset(pens, 0);
    const canvas = module.Canvas.create(memory, width, height) orelse return error.OutOfMemory;
    defer canvas.destroy();
    canvas.setPens(pens.ptr, width * 4);
    const path = module.Path.create(memory) orelse return error.OutOfMemory;
    defer path.destroy();
    const work = try gpa.create(svg.Work);
    defer gpa.destroy(work);
    const intrinsic = if (box) |b| svg.intrinsicIn(&doc, b[0], b[1]) else svg.intrinsic(&doc);
    var direct = Direct{};
    var direct_css = DirectCss{};
    const media = svg.styles.Media{ .width = @floatFromInt(width), .height = @floatFromInt(height), .hit_boxes = sources.hit_boxes, .dark = sources.dark, .target = sources.target };
    if (!intrinsic.empty) svg.draw(&direct, sources, &direct_css, &doc, @ptrCast(canvas), .{ width, height }, @ptrCast(path), work, svg.baseMatrix(intrinsic, width, height), intrinsic.viewport, media);
    const rgba = try gpa.alloc(u8, pens.len * 4);
    for (pens, 0..) |pen, i| {
        rgba[i * 4 + 0] = @truncate(pen >> 16);
        rgba[i * 4 + 1] = @truncate(pen >> 8);
        rgba[i * 4 + 2] = @truncate(pen);
        rgba[i * 4 + 3] = @truncate(pen >> 24);
    }
    return .{ .width = width, .height = height, .rgba = rgba };
}

/// `text`, whose `doc` was read from a copy, drawn by `hook` `width` by
/// `height`; null where it is not, or this thread makes
/// `svg.foreign.max_depth` such pages already, or the file draws nothing.
fn pageOf(gpa: std.mem.Allocator, hook: Foreign, doc: *const document.Document, text: []const u8, width: u32, height: u32, boxed: bool) ?Picture {
    const size = if (boxed) svg.intrinsicIn(doc, @floatFromInt(width), @floatFromInt(height)) else svg.intrinsic(doc);
    if (size.empty or pages_deep >= svg.foreign.max_depth) return null;
    pages_deep += 1;
    defer pages_deep -= 1;
    const box: ?[2]f32 = if (boxed) .{ @floatFromInt(width), @floatFromInt(height) } else null;
    const rgba = hook.draw(hook.context, gpa, text, width, height, svg.pageView(doc, box)) orelse return null;
    if (rgba.len != @as(usize, width) * height * 4) {
        gpa.free(rgba);
        return null;
    }
    return .{ .width = width, .height = height, .rgba = rgba };
}

/// The picture an SVG file is, as datatypes.library makes one of it
/// with svg.datatype: drawn at its own size - its root's `width` and
/// `height`, its `viewBox`'s shape for what they leave out, else 300 by
/// 150 (`svg.wantedSize`) -, packed files (`.svgz`) unpacked; null for
/// bytes that are no SVG.
pub fn pictureOf(gpa: std.mem.Allocator, sources: *Sources, bytes: []const u8) ?Picture {
    return pictureIn(gpa, sources, bytes, null);
}

/// The picture as `pictureOf` makes it, or - `box` - drawn into a box
/// that size in pixels, a fraction of one too, as svg.datatype draws one
/// at `PDTA_ViewportWidth` and `-Height`: a side of 0 from the other by
/// the picture's ratio; its pixels the box's size to the nearest whole
/// pixel, the box stretched to them.
pub fn pictureIn(gpa: std.mem.Allocator, sources: *Sources, bytes: []const u8, box: ?[2]f32) ?Picture {
    const text = fileText(gpa, bytes) orelse return null;
    defer gpa.free(text);
    // Its size, read as the datatype reads it - from a copy, which the
    // reading writes in -, and the box it is drawn into.
    var boxed: ?[2]f32 = null;
    const size = size: {
        const copy = gpa.dupe(u8, text) catch return null;
        defer gpa.free(copy);
        const counts = document.count(copy) orelse return null;
        const doc_bytes = document.bytesFor(counts);
        const block = gpa.alignedAlloc(u8, .@"8", @max(doc_bytes, 8)) catch return null;
        defer gpa.free(block);
        const doc = document.build(copy, counts, block[0..doc_bytes], document.host_sorter);
        const b = box orelse break :size svg.wantedSize(svg.intrinsic(&doc), 0, 0);
        const most: f32 = svg.max_side;
        var w: f32 = @min(b[0], most);
        var h: f32 = @min(b[1], most);
        if (!(w > 0) and !(h > 0)) break :size svg.wantedSize(svg.intrinsic(&doc), 0, 0);
        if (!(w > 0) or !(h > 0)) {
            const own = svg.intrinsic(&doc);
            const ratio = svg.natural(&doc).ratio orelse own.width / own.height;
            if (!(w > 0)) w = @min(h * ratio, most) else h = @min(w / ratio, most);
        }
        boxed = .{ w, h };
        break :size svg.fullSize(svg.intrinsicIn(&doc, w, h));
    };
    return drawInto(gpa, sources, text, size[0], size[1], boxed) catch null;
}

/// What CSS sizes an SVG file's picture by, as svg.datatype answers
/// `PDTA_NaturalWidth`, `-Height` and `-Ratio`; null for bytes that are
/// no SVG.
pub fn naturalOf(gpa: std.mem.Allocator, bytes: []const u8) ?svg.Natural {
    const text = fileText(gpa, bytes) orelse return null;
    defer gpa.free(text);
    const counts = document.count(text) orelse return null;
    const doc_bytes = document.bytesFor(counts);
    const block = gpa.alignedAlloc(u8, .@"8", @max(doc_bytes, 8)) catch return null;
    defer gpa.free(block);
    const doc = document.build(text, counts, block[0..doc_bytes], document.host_sorter);
    return svg.natural(&doc);
}

/// An SVG file's text, of its own, unpacked when it is packed with gzip;
/// null for bytes that are no SVG.
fn fileText(gpa: std.mem.Allocator, bytes: []const u8) ?[]u8 {
    if (bytes.len >= 2 and bytes[0] == 0x1F and bytes[1] == 0x8B) {
        var reader: Io.Reader = .fixed(bytes);
        var whole: Io.Writer.Allocating = .init(gpa);
        var unpacker: std.compress.flate.Decompress = .init(&reader, .gzip, &.{});
        _ = unpacker.reader.streamRemaining(&whole.writer) catch {
            whole.deinit();
            return null;
        };
        const unpacked = whole.toOwnedSlice() catch return null;
        if (!document.startsSvg(unpacked)) {
            gpa.free(unpacked);
            return null;
        }
        return unpacked;
    }
    if (!document.startsSvg(bytes)) return null;
    return gpa.dupe(u8, bytes) catch null;
}
