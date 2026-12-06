// SPDX-License-Identifier: MIT
//! The outlines diskfont.library has opened (since 1.4): a face's
//! font file read whole and opened by truetype.library, shared by
//! everyone who asks for it.
//!
//! **A record is one allocation**, the `OutlineFont` the caller is given
//! first, then its link on the library's list, how many hold it, the
//! file, and what it was found by, which is how it is found again: the
//! contents file and the entry of it - a file and a place on the file's
//! axes. One nobody holds stays, for the next to ask, until memory runs
//! short: the low-memory handler frees it after the fonts nobody holds.
//!
//! **A variable font is a record a place** (since 1.13). The entries of
//! one file at several places - regular, bold - are opened each as an
//! outline of its own, and all of them read the one copy of the file:
//! the bytes are freed with the last record that has them.
//!
//! **A collection is a record a font** (since 1.14). An entry says
//! which font of its file it is, and the families of one collection -
//! contents files side by side whose entries name the one file - read
//! the one copy of it too.
//!
//! **A palette is a record too** (since 1.19). An entry opened in
//! another palette of its font, or with colours of it replaced, is an
//! outline of its own that reads the one copy of the file; the colours
//! are kept behind the record, in its allocation, and a record is found
//! again by them as they are, in their order.
//!
//! **A font added from memory is a record too** (since 1.19): its
//! file is the bytes `AddFontData` keeps (`data/_data.zig`), which the
//! record reads and does not free; it is found by the font it is of,
//! never by a family's path, and as it goes it tells the font, which
//! goes with the last of its outlines once it was removed.
//!
//! **A size rendered from an outline holds it** (since 1.9), for as long
//! as the size is in memory: the glyphs its image lacks are made from
//! the outline as they are drawn (`font/_font.zig`).

const sdk = @import("sdk");
const exec = sdk.exec;
const graphics = sdk.graphics;
const diskfont = sdk.diskfont;
const fontfile = sdk.diskfont.fontfile;
const truetype = sdk.truetype;
const utility = sdk.utility;
const _base = @import("../diskfont_base.zig");
const DiskfontBase = _base.DiskfontBase;
const _font = @import("../font/_font.zig");
const _data = @import("../data/_data.zig");
const opendiskfont = @import("../font/opendiskfont.zig");

pub const OutlineRecord = extern struct {
    font: diskfont.OutlineFont,
    link: exec.Node = .{},
    /// How many have it open.
    holders: u32 = 0,
    /// The font file; the outline reads it in place. The records of
    /// one file at several places have the same.
    file: ?*anyopaque = null,
    file_size: u32 = 0,
    /// The styles this record was the answer for, when its family was
    /// asked by name: bit n for the bold and italic bits n. It saves
    /// reading the contents file to find the entry again.
    asked: u32 = 0,
    /// The entry it was opened from: the file, which font of it, and the
    /// place.
    entry: fontfile.FontContents = .{},
    /// The family's contents file it came from: "FONTS:sans-bold.font".
    key: [256:0]u8 = @splat(0),
    /// The palette it was opened in, and the colours of it replaced,
    /// which follow the record (since 1.19).
    palette: u32 = 0,
    colours: ?[*]const truetype.PaletteColour = null,
    colour_count: u32 = 0,
    /// The font added from memory it is of (since 1.19), whose bytes
    /// `file` is; null for a family's file.
    data: ?*_data.FontDataRecord = null,
};

/// How an outline is opened besides its entry (since 1.19): the palette
/// its glyphs in colour are painted in, and colours of it replaced.
pub const Look = struct {
    palette: u32 = 0,
    colours: []const truetype.PaletteColour = &.{},
};

/// The most colours of a palette an outline is opened with.
pub const most_colours = 256;

/// The family `name`'s outline, the one of its faces drawn in the most
/// of `style`'s bold and italic first, opened for the caller. The caller
/// holds the load lock.
pub fn open(dfb: *DiskfontBase, name: [*:0]const u8, style: graphics.FontStyle) ?*diskfont.OutlineFont {
    if (style & opendiskfont.face_styles != 0) {
        for (opendiskfont.faces) |face| {
            if (style & face.style != face.style) continue;
            var face_name: [256:0]u8 = @splat(0);
            if (!opendiskfont.faceName(name, face.suffix, &face_name)) continue;
            if (openFamily(dfb, &face_name, style)) |font| return font;
        }
    }
    return openFamily(dfb, name, style);
}

/// One family's outline nearest `style`: held already, or its file read
/// and opened.
fn openFamily(dfb: *DiskfontBase, name: [*:0]const u8, style: graphics.FontStyle) ?*diskfont.OutlineFont {
    var path: [256:0]u8 = @splat(0);
    opendiskfont.contentsPath(dfb, name, &path);
    const asked = @as(u32, 1) << @intCast(style & opendiskfont.face_styles);
    if (findAsked(dfb, &path, asked)) |record| {
        record.holders += 1;
        return &record.font;
    }
    var contents = _font.readContents(dfb, &path);
    defer contents.free(dfb);
    const entry = opendiskfont.outlineOf(&contents, style) orelse return null;
    const font = openEntry(dfb, &path, &contents, entry, &.{}) orelse return null;
    const record: *OutlineRecord = @fieldParentPtr("font", font);
    record.asked |= asked;
    return font;
}

/// The outline of one entry of the family whose contents file, at
/// `path`, is `contents`, in `look`: held already, or its file read - or
/// taken from a record of the same file at another place or in another
/// look - and opened at the entry's place in that look. The caller holds
/// the load lock, and gives the outline back with `close`.
///
/// INPUTS:
/// - `dfb` - the library.
/// - `path` - the contents file, as `contentsPath` makes it.
/// - `contents` - what it holds.
/// - `entry` - one of its outline entries.
/// - `look` - the palette and its colours replaced; `.{}` for the
///   font's own first palette. Past `most_colours` colours the rest are
///   passed over.
///
/// RESULT:
/// The outline, held once more; null if its file cannot be read or
/// opened.
pub fn openEntry(dfb: *DiskfontBase, path: *const [256:0]u8, contents: *const _font.Contents, entry: *const fontfile.FontContents, look: *const Look) ?*diskfont.OutlineFont {
    const colours = look.colours[0..@min(look.colours.len, most_colours)];
    const sys = dfb.sys_base;
    var shared: ?*OutlineRecord = null;
    var at = dfb.outlines.first();
    while (at) |node| : (at = node.next()) {
        const record: *OutlineRecord = @fieldParentPtr("link", node);
        if (record.data != null or !sameFile(&record.entry, entry)) continue;
        if (!samePath(&record.key, path)) {
            // Another family whose contents file is beside this one: the
            // same path from there is the same file.
            if (sameDrawer(&record.key, path)) shared = record;
            continue;
        }
        if (samePlace(&record.entry, entry) and sameLook(record, look.palette, colours)) {
            record.holders += 1;
            return &record.font;
        }
        shared = record;
    }
    const tb = _font.trueType(dfb) orelse return null;
    // The system's, not the task's that opened it first: it is shared.
    const flags = exec.MEMF_ANY | exec.MEMF_SYSTEM;
    var data: []u8 = undefined;
    if (shared) |record| {
        const bytes: [*]u8 = @ptrCast(record.file.?);
        data = bytes[0..record.file_size];
    } else {
        data = _font.readWhole(dfb, contents.dir, @ptrCast(&entry.path), flags) orelse return null;
    }
    const outline = openAt(tb, data, entry, look.palette, colours) orelse {
        if (shared == null) sys.FreeVec(data.ptr);
        return null;
    };
    const record = keep(dfb, outline, data, entry, look.palette, colours) orelse {
        tb.CloseOutline(outline);
        if (shared == null) sys.FreeVec(data.ptr);
        return null;
    };
    record.key = path.*;
    return &record.font;
}

/// The font of `data` that `entry` names, at its place, opened in
/// `palette` with `colours` replaced; the values are read at the opening
/// and not kept.
fn openAt(tb: *sdk.interface.truetype.TrueTypeBase, data: []u8, entry: *const fontfile.FontContents, palette: u32, colours: []const truetype.PaletteColour) ?*truetype.Outline {
    const tags = [_]utility.TagItem{
        .{ .tag = truetype.TTA_FontIndex, .data = entry.face },
        .{ .tag = truetype.TTA_Axes, .data = @intFromPtr(&entry.axes) },
        .{ .tag = truetype.TTA_AxisCount, .data = entry.axis_count },
        .{ .tag = truetype.TTA_Palette, .data = palette },
        .{ .tag = truetype.TTA_PaletteColours, .data = @intFromPtr(colours.ptr) },
        .{ .tag = truetype.TTA_PaletteColourCount, .data = colours.len },
        .{ .tag = utility.TAG_DONE, .data = 0 },
    };
    return tb.OpenOutline(data.ptr, @intCast(data.len), &tags);
}

/// A record of `outline`, opened from `data` at `entry` in `palette`
/// with `colours` replaced - which follow it, in its allocation - held
/// once and on the library's list; null without memory. Its key is left
/// empty.
fn keep(dfb: *DiskfontBase, outline: *truetype.Outline, data: []u8, entry: *const fontfile.FontContents, palette: u32, colours: []const truetype.PaletteColour) ?*OutlineRecord {
    const sys = dfb.sys_base;
    // The system's, not the task's that opened it first: it is shared.
    const flags = exec.MEMF_ANY | exec.MEMF_SYSTEM;
    const memory = sys.AllocVec(@sizeOf(OutlineRecord) + colours.len * @sizeOf(truetype.PaletteColour), flags) orelse return null;
    const record: *OutlineRecord = @ptrCast(@alignCast(memory));
    record.* = .{
        .font = .{ .outline = outline, .style = entry.style & opendiskfont.face_styles },
        .holders = 1,
        .file = data.ptr,
        .file_size = @intCast(data.len),
        .entry = entry.*,
        .palette = palette,
    };
    if (colours.len != 0) {
        const kept: [*]truetype.PaletteColour = @ptrCast(@alignCast(@as([*]u8, @ptrCast(memory)) + @sizeOf(OutlineRecord)));
        @memcpy(kept[0..colours.len], colours);
        record.colours = kept;
        record.colour_count = @intCast(colours.len);
    }
    sys.AddTail(&dfb.outlines, &record.link);
    return record;
}

/// The outline of the font added from memory `data` - of a collection
/// its first -, at its default place (`entry` null) or at the place
/// `entry` names, in `look`: held already, or opened from the bytes the
/// font keeps. The entry of its default place says the styles, weight
/// and width the font says it is drawn in. The caller holds the load
/// lock, and gives the outline back with `close`.
pub fn openData(dfb: *DiskfontBase, data: *_data.FontDataRecord, entry: ?*const fontfile.FontContents, look: *const Look) ?*diskfont.OutlineFont {
    const colours = look.colours[0..@min(look.colours.len, most_colours)];
    const default = fontfile.outlineEntry("", graphics.FS_NORMAL, .{}, 0, 0, 0);
    const place = entry orelse &default;
    var at = dfb.outlines.first();
    while (at) |node| : (at = node.next()) {
        const record: *OutlineRecord = @fieldParentPtr("link", node);
        if (record.data != data or !samePlace(&record.entry, place) or !sameLook(record, look.palette, colours)) continue;
        record.holders += 1;
        return &record.font;
    }
    const tb = _font.trueType(dfb) orelse return null;
    const bytes = data.bytes[0..data.size];
    const outline = openAt(tb, bytes, place, look.palette, colours) orelse return null;
    var made = place.*;
    if (entry == null) {
        var metrics: truetype.FontMetrics = .{};
        tb.FontMetrics(outline, &metrics);
        made = fontfile.outlineEntry("", truetype.styleOfFont(bytes, 0), .{}, 0, metrics.weight, metrics.stretch);
    }
    const record = keep(dfb, outline, bytes, &made, look.palette, colours) orelse {
        tb.CloseOutline(outline);
        return null;
    };
    record.data = data;
    return &record.font;
}

/// The font added from memory an outline is of, if it is.
pub fn dataOf(font: *const diskfont.OutlineFont) ?*_data.FontDataRecord {
    const record: *const OutlineRecord = @fieldParentPtr("font", font);
    return record.data;
}

/// Whether an outline reads the font added from memory `data`.
pub fn dataHeld(dfb: *DiskfontBase, data: *const _data.FontDataRecord) bool {
    var at = dfb.outlines.first();
    while (at) |node| : (at = node.next()) {
        const record: *OutlineRecord = @fieldParentPtr("link", node);
        if (record.data == data) return true;
    }
    return false;
}

/// Every outline of the font added from memory `data` that nobody
/// holds, closed and freed. The caller holds the load lock.
pub fn freeOf(dfb: *DiskfontBase, data: *const _data.FontDataRecord) void {
    var at = dfb.outlines.first();
    while (at) |node| {
        at = node.next();
        const record: *OutlineRecord = @fieldParentPtr("link", node);
        if (record.data != data or record.holders != 0) continue;
        dfb.sys_base.Remove(&record.link);
        dfb.truetype_base.?.CloseOutline(record.font.outline);
        dfb.sys_base.FreeVec(record);
    }
}

/// Whether a record was opened in the palette `palette` with the colours
/// `colours` replaced, the same ones in the same order.
fn sameLook(record: *const OutlineRecord, palette: u32, colours: []const truetype.PaletteColour) bool {
    if (record.palette != palette or record.colour_count != colours.len) return false;
    const own = record.colours orelse return colours.len == 0;
    for (own[0..record.colour_count], colours) |a, b| {
        if (a.index != b.index or a.rgba != b.rgba) return false;
    }
    return true;
}

/// How an outline was opened: its palette and the colours of it
/// replaced, as the record keeps them.
pub fn lookOf(font: *const diskfont.OutlineFont) Look {
    const record: *const OutlineRecord = @fieldParentPtr("font", font);
    const colours = record.colours orelse return .{ .palette = record.palette };
    return .{ .palette = record.palette, .colours = colours[0..record.colour_count] };
}

/// The record that was the answer when the family whose contents file
/// is at `path` was asked for the styles of the bit `asked`, if there is
/// one. Such a record is in the font's own first palette.
fn findAsked(dfb: *DiskfontBase, path: *const [256:0]u8, asked: u32) ?*OutlineRecord {
    var at = dfb.outlines.first();
    while (at) |node| : (at = node.next()) {
        const record: *OutlineRecord = @fieldParentPtr("link", node);
        if (record.data == null and record.asked & asked != 0 and samePath(&record.key, path)) return record;
    }
    return null;
}

/// Whether two entries of one contents file name the same file.
fn sameFile(a: *const fontfile.FontContents, b: *const fontfile.FontContents) bool {
    for (a.path, b.path) |x, y| {
        if (lower(x) != lower(y)) return false;
        if (x == 0) return true;
    }
    return true;
}

/// Whether two entries are the same font of their file at the same
/// place on its axes: the same axes named, in the same order, with the
/// same values.
fn samePlace(a: *const fontfile.FontContents, b: *const fontfile.FontContents) bool {
    if (a.face != b.face or a.axis_count != b.axis_count) return false;
    for (a.axes[0..a.axis_count], b.axes[0..b.axis_count]) |x, y| {
        if (x.tag != y.tag) return false;
        if (@as(u32, @bitCast(x.value)) != @as(u32, @bitCast(y.value))) return false;
    }
    return true;
}

/// The same path, letters of either case alike, as the disk has them.
fn samePath(a: *const [256:0]u8, b: *const [256:0]u8) bool {
    for (a, b) |x, y| {
        if (lower(x) != lower(y)) return false;
        if (x == 0) return true;
    }
    return true;
}

/// Whether two contents files are in the same directory: the same path
/// up to its last part.
fn sameDrawer(a: *const [256:0]u8, b: *const [256:0]u8) bool {
    const end = drawerEnd(a);
    if (end != drawerEnd(b)) return false;
    for (a[0..end], b[0..end]) |x, y| {
        if (lower(x) != lower(y)) return false;
    }
    return true;
}

/// How many bytes of a path come before its last part.
fn drawerEnd(path: *const [256:0]u8) usize {
    var end: usize = 0;
    for (path, 0..) |c, i| {
        if (c == 0) break;
        if (c == '/' or c == ':') end = i + 1;
    }
    return end;
}

fn lower(c: u8) u8 {
    return if (c >= 'A' and c <= 'Z') c + 32 else c;
}

/// Whether a record on the list reads the file at `file`.
fn fileHeld(dfb: *DiskfontBase, file: ?*anyopaque) bool {
    var at = dfb.outlines.first();
    while (at) |node| : (at = node.next()) {
        const record: *OutlineRecord = @fieldParentPtr("link", node);
        if (record.file == file) return true;
    }
    return false;
}

/// The entry an outline was opened from: its file, which font of it,
/// its place on the file's axes, and the weight, the width and the
/// styles it is drawn in there.
pub fn entryOf(font: *const diskfont.OutlineFont) *const fontfile.FontContents {
    const record: *const OutlineRecord = @fieldParentPtr("font", font);
    return &record.entry;
}

/// One holder fewer. The caller holds the load lock.
pub fn close(font: *diskfont.OutlineFont) void {
    const record: *OutlineRecord = @fieldParentPtr("font", font);
    if (record.holders > 0) record.holders -= 1;
}

/// One outline nobody holds, closed and freed. The caller holds the load
/// lock.
///
/// RESULT:
/// Whether there was one.
pub fn freeOne(dfb: *DiskfontBase) bool {
    const sys = dfb.sys_base;
    var at = dfb.outlines.first();
    while (at) |node| : (at = node.next()) {
        const record: *OutlineRecord = @fieldParentPtr("link", node);
        if (record.holders != 0) continue;
        sys.Remove(&record.link);
        // Opened only once truetype.library was.
        dfb.truetype_base.?.CloseOutline(record.font.outline);
        // The file's bytes go with the last record that reads them; a
        // font added from memory keeps its own, and goes with the last
        // record of it once it was removed.
        if (record.data) |data| {
            sys.FreeVec(record);
            _data.released(dfb, data);
            return true;
        }
        if (!fileHeld(dfb, record.file)) sys.FreeVec(record.file);
        sys.FreeVec(record);
        return true;
    }
    return false;
}
