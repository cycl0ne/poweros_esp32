// SPDX-License-Identifier: MIT
//! A family's face as CSS chooses it (since 1.16): of the family's
//! outline entries and those of its faces' families, the nearest width,
//! then the slant, then the nearest weight, and a variable font moved
//! to what was asked. `OpenOutlineFontTagList` answers the outline
//! itself; `OpenDiskFont` makes a size of it (since 1.17). Since 1.19 a
//! face is asked in a palette, which the outline is opened in, and with
//! features and a language, which a size of it shapes by; and a face may
//! be a font added from memory (`DFA_FontData`), which is the only face
//! there is to take, moved on its axes like any other.

const sdk = @import("sdk");
const graphics = sdk.graphics;
const diskfont = sdk.diskfont;
const fontfile = sdk.diskfont.fontfile;
const truetype = sdk.truetype;
const truetypeshaping = sdk.truetypeshaping;
const utility = sdk.utility;
const _base = @import("../diskfont_base.zig");
const DiskfontBase = _base.DiskfontBase;
const _font = @import("../font/_font.zig");
const opendiskfont = @import("../font/opendiskfont.zig");
const _outline = @import("_outline.zig");
const _data = @import("../data/_data.zig");

/// What is asked of a face.
pub const Asked = struct {
    weight: u16 = 400,
    stretch: u16 = 1000,
    italic: bool = false,
    axes: ?[*]const truetype.AxisValue = null,
    axis_count: u32 = 0,
    /// The palette and the colours of it replaced (since 1.19).
    look: _outline.Look = .{},
    /// The features and the language its texts are shaped with (since
    /// 1.19): the caller's, read during the call.
    features: []const truetypeshaping.Feature = &.{},
    language: []const u8 = "",
    /// The font added from memory asked for in place of the family's
    /// files, as the caller named it (since 1.19).
    data: ?*const anyopaque = null,
    /// Whether a size of it is drawn bolder than its outline (since
    /// 1.25, `DFA_Embolden`): not, so, or where the face taken is drawn
    /// lighter than 600 - a bold face's fallback.
    embolden: Embolden = .no,
    /// The weight its fallbacks are asked at, and the styles that may be
    /// made for them (since 1.26, `DFA_FallbackWeight` and
    /// `DFA_FallbackSynthesis`).
    fallback_weight: u16 = 400,
    fallback_synthesis: graphics.FontStyle = synthesis_all,
    /// Whether it is asked as another face's fallback (since 1.26): it
    /// is then drawn as in the styles it is asked in that may not be
    /// made for it (`marksOf`).
    fallback: bool = false,
};

/// The styles that may be made for a face's fallbacks where nothing
/// else is asked: bold and italic.
pub const synthesis_all: graphics.FontStyle = graphics.FSF_BOLD | graphics.FSF_ITALIC;

/// The styles a size of `held`, the face taken for `asked`, says it is
/// drawn in besides its entry's (since 1.26): bold where it is drawn
/// bolder; and for a face asked as a fallback the styles it is asked in
/// that may not be made for it - a bold where its weight is 600 or more
/// and `fallback_synthesis` has no `FSF_BOLD`, an italic where it is
/// asked italic and has no `FSF_ITALIC` -, so graphics, which draws the
/// line's own styles over a fallback the fallback is not drawn in, draws
/// none of them over it, as Chrome makes none of them.
pub fn marksOf(asked: *const Asked, bolder: bool) graphics.FontStyle {
    var marks: graphics.FontStyle = if (bolder) graphics.FSF_BOLD else 0;
    if (!asked.fallback) return marks;
    if (asked.fallback_weight >= 600 and asked.fallback_synthesis & graphics.FSF_BOLD == 0) marks |= graphics.FSF_BOLD;
    if (asked.italic and asked.fallback_synthesis & graphics.FSF_ITALIC == 0) marks |= graphics.FSF_ITALIC;
    return marks;
}

/// Whether a face is drawn bolder than its outline.
pub const Embolden = enum { no, yes, lighter };

/// Whether a size of `held`, the face taken for `asked`, is drawn
/// bolder than its outline.
pub fn bolderOf(asked: *const Asked, held: *const diskfont.OutlineFont) bool {
    return switch (asked.embolden) {
        .no => false,
        .yes => true,
        .lighter => fontfile.weightOf(_outline.entryOf(held)) < 600,
    };
}

/// The `DFA_` tags a face is asked by, besides the size.
pub const face_tags = [_]utility.Tag{
    diskfont.DFA_Weight,
    diskfont.DFA_Stretch,
    diskfont.DFA_Italic,
    diskfont.DFA_Axes,
    diskfont.DFA_AxisCount,
    diskfont.DFA_Features,
    diskfont.DFA_Language,
    diskfont.DFA_Palette,
    diskfont.DFA_PaletteColours,
    diskfont.DFA_FontData,
    diskfont.DFA_Embolden,
    diskfont.DFA_FallbackWeight,
    diskfont.DFA_FallbackSynthesis,
};

/// The most features of a face's list read, and the most bytes of its
/// language.
const most_features_read = 256;
pub const most_language = 35;

/// What `tags` ask of a face, and what they do not say taken from
/// `style`: bold is 700, and italic italic.
pub fn askedOf(ub: *sdk.interface.utility.UtilityBase, tags: ?[*]const utility.TagItem, style: graphics.FontStyle) Asked {
    const weight: usize = if (style & graphics.FSF_BOLD != 0) 700 else 400;
    const italic: usize = @intFromBool(style & graphics.FSF_ITALIC != 0);
    var asked: Asked = .{
        .weight = @intCast(@max(1, @min(1000, ub.GetTagData(diskfont.DFA_Weight, weight, tags)))),
        .stretch = @intCast(@max(1, @min(65535, ub.GetTagData(diskfont.DFA_Stretch, 1000, tags)))),
        .italic = ub.GetTagData(diskfont.DFA_Italic, italic, tags) != 0,
        .axes = @ptrFromInt(ub.GetTagData(diskfont.DFA_Axes, 0, tags)),
        .axis_count = @intCast(@min(256, ub.GetTagData(diskfont.DFA_AxisCount, 0, tags))),
        .data = @ptrFromInt(ub.GetTagData(diskfont.DFA_FontData, 0, tags)),
        .embolden = if (ub.GetTagData(diskfont.DFA_Embolden, 0, tags) != 0) .yes else .no,
    };
    // The fallbacks' weight is the face's as asked where it is not
    // given (since 1.26).
    asked.fallback_weight = @intCast(@max(1, @min(1000, ub.GetTagData(diskfont.DFA_FallbackWeight, asked.weight, tags))));
    asked.fallback_synthesis = @intCast(ub.GetTagData(diskfont.DFA_FallbackSynthesis, synthesis_all, tags) & synthesis_all);
    // A list is looked at only when it has a length.
    const palette = ub.GetTagData(diskfont.DFA_Palette, 0, tags);
    asked.look.palette = if (palette > 0xFFFF_FFFF) 0 else @intCast(palette);
    const colour_count = @min(_outline.most_colours, ub.GetTagData(diskfont.DFA_PaletteColourCount, 0, tags));
    const colours: ?[*]const truetype.PaletteColour = @ptrFromInt(ub.GetTagData(diskfont.DFA_PaletteColours, 0, tags));
    if (colours) |list| {
        if (colour_count != 0) asked.look.colours = list[0..colour_count];
    }
    const feature_count = @min(most_features_read, ub.GetTagData(diskfont.DFA_FeatureCount, 0, tags));
    const features: ?[*]const truetypeshaping.Feature = @ptrFromInt(ub.GetTagData(diskfont.DFA_Features, 0, tags));
    if (features) |list| {
        if (feature_count != 0) asked.features = list[0..feature_count];
    }
    const language: ?[*:0]const u8 = @ptrFromInt(ub.GetTagData(diskfont.DFA_Language, 0, tags));
    if (language) |text| {
        var length: usize = 0;
        while (length < most_language and text[length] != 0) length += 1;
        asked.language = text[0..length];
    }
    return asked;
}

/// The family and its faces' families: their contents files read, and
/// where each is.
const families = 1 + opendiskfont.faces.len;

/// The face nearest `asked` of the family `name` and its faces, opened
/// and moved to what was asked; null when none of them has an outline,
/// or the one chosen cannot be read or opened. The caller holds the
/// load lock, and gives the outline back with `_outline.close`.
pub fn openNearest(dfb: *DiskfontBase, name: [*:0]const u8, asked: *const Asked) ?*diskfont.OutlineFont {
    if (asked.data) |handle| return openData(dfb, handle, asked);
    var paths: [families][256:0]u8 = @splat(@splat(0));
    var contents: [families]_font.Contents = @splat(.{});
    defer for (&contents) |*one| one.free(dfb);
    opendiskfont.contentsPath(dfb, name, &paths[0]);
    contents[0] = _font.readContents(dfb, &paths[0]);
    for (opendiskfont.faces, 1..) |face, index| {
        var face_name: [256:0]u8 = @splat(0);
        if (!opendiskfont.faceName(name, face.suffix, &face_name)) continue;
        opendiskfont.contentsPath(dfb, &face_name, &paths[index]);
        contents[index] = _font.readContents(dfb, &paths[index]);
    }

    var best: ?*const fontfile.FontContents = null;
    var best_family: usize = 0;
    var best_rank: u64 = 0;
    for (&contents, 0..) |*family, index| {
        for (family.entries()) |*entry| {
            if (entry.outline == 0) continue;
            const rank = rankOf(asked, entry);
            if (best != null and rank >= best_rank) continue;
            best = entry;
            best_family = index;
            best_rank = rank;
        }
    }
    const entry = best orelse return null;
    const font = _outline.openEntry(dfb, &paths[best_family], &contents[best_family], entry, &asked.look) orelse return null;
    const moved = movedEntry(dfb, font.outline, entry, asked) orelse return font;
    // The file is read once: the record moved shares it.
    const at = _outline.openEntry(dfb, &paths[best_family], &contents[best_family], &moved, &asked.look) orelse return font;
    _outline.close(font);
    return at;
}

/// The font added from memory `handle` names, opened and moved to what
/// was asked; null for a handle the library does not have or has as
/// removed, or a font that does not open.
fn openData(dfb: *DiskfontBase, handle: *const anyopaque, asked: *const Asked) ?*diskfont.OutlineFont {
    const data = _data.find(dfb, handle) orelse return null;
    const font = _outline.openData(dfb, data, null, &asked.look) orelse return null;
    const moved = movedEntry(dfb, font.outline, _outline.entryOf(font), asked) orelse return font;
    // The bytes are the font's: the record moved reads them too.
    const at = _outline.openData(dfb, data, &moved, &asked.look) orelse return font;
    _outline.close(font);
    return at;
}

/// How far an entry is from what was asked, as CSS orders the faces:
/// the width's rank first, then the slant's, then the weight's; the
/// lowest is the nearest.
fn rankOf(asked: *const Asked, entry: *const fontfile.FontContents) u64 {
    const stretch: u64 = stretchRank(asked.stretch, fontfile.stretchOf(entry));
    const leans = entry.style & graphics.FSF_ITALIC != 0;
    const slant: u64 = if (leans == asked.italic) 0 else 1;
    const weight: u64 = weightRank(asked.weight, fontfile.weightOf(entry));
    return (stretch << 34) | (slant << 33) | weight;
}

/// A width's rank: for a width asked at or below normal, the narrower
/// ones first, nearest first, then the wider ones; above normal the
/// other way round.
fn stretchRank(asked: u16, have: u16) u32 {
    const narrower_first = asked <= 1000;
    if (have == asked) return 0;
    if ((have < asked) == narrower_first) return distance(asked, have);
    return 0x10000 + distance(asked, have);
}

/// A weight's rank, as CSS orders them for the weight asked.
fn weightRank(asked: u16, have: u16) u32 {
    if (asked >= 400 and asked <= 500) {
        if (have >= asked and have <= 500) return distance(asked, have);
        if (have < asked) return 0x1000 + distance(asked, have);
        return 0x2000 + distance(asked, have);
    }
    if (asked < 400) {
        if (have <= asked) return distance(asked, have);
        return 0x1000 + distance(asked, have);
    }
    if (have >= asked) return distance(asked, have);
    return 0x1000 + distance(asked, have);
}

fn distance(a: u16, b: u16) u32 {
    return if (a > b) a - b else b - a;
}

/// The entry `entry` moved on the axes of its font, `outline`, to the
/// weight and width asked and then to the values the caller names; null
/// for a font without axes, or one that is where it is asked already.
fn movedEntry(dfb: *DiskfontBase, outline: *truetype.Outline, entry: *const fontfile.FontContents, asked: *const Asked) ?fontfile.FontContents {
    const tb = _font.trueType(dfb) orelse return null;
    var axes: [16]truetype.Axis = undefined;
    const axis_count = tb.FontAxes(outline, &axes, axes.len);
    if (axis_count == 0 or axis_count > axes.len) return null;
    const own = axes[0..axis_count];
    var place = fontfile.placeOfEntry(entry);
    var weight = fontfile.weightOf(entry);
    var stretch = fontfile.stretchOf(entry);
    for (own) |*axis| {
        if (axis.tag == truetype.tableTag("wght")) _ = fontfile.move(&place, axis, @floatFromInt(asked.weight));
        if (axis.tag == truetype.tableTag("wdth")) _ = fontfile.move(&place, axis, @as(f32, @floatFromInt(asked.stretch)) / 10);
    }
    if (asked.axes) |values| {
        for (values[0..asked.axis_count]) |value| {
            for (own) |*axis| {
                if (axis.tag == value.tag) _ = fontfile.move(&place, axis, value.value);
            }
        }
    }
    // The weight and width it is drawn at now, and whether it leans, as
    // its axes say.
    var style = entry.style & ~graphics.FSF_BOLD;
    for (own) |*axis| {
        const value = valueAt(&place, axis);
        if (axis.tag == truetype.tableTag("wght")) weight = @intFromFloat(@max(1, @min(1000, @round(value))));
        if (axis.tag == truetype.tableTag("wdth")) stretch = @intFromFloat(@max(1, @min(65535, @round(value * 10))));
        if (axis.tag == truetype.tableTag("slnt") and value != 0) style |= graphics.FSF_ITALIC;
        if (axis.tag == truetype.tableTag("ital") and value >= 0.5) style |= graphics.FSF_ITALIC;
    }
    if (weight >= 600) style |= graphics.FSF_BOLD;
    const moved = fontfile.outlineEntry(fontfile.pathOf(entry), style, place, entry.face, weight, stretch);
    if (sameAxes(&moved, entry) and moved.style == entry.style) return null;
    return moved;
}

/// Where `place` is on `axis`: the value it names, or the default.
fn valueAt(place: *const fontfile.Place, axis: *const truetype.Axis) f32 {
    for (place.axes[0..place.count]) |one| {
        if (one.tag == axis.tag) return one.value;
    }
    return axis.default;
}

/// Whether two entries are at one place: the same axes at the same
/// values, in any order.
fn sameAxes(a: *const fontfile.FontContents, b: *const fontfile.FontContents) bool {
    if (a.axis_count != b.axis_count) return false;
    for (a.axes[0..a.axis_count]) |one| {
        const found = for (b.axes[0..b.axis_count]) |other| {
            if (other.tag == one.tag) break other.value == one.value;
        } else false;
        if (!found) return false;
    }
    return true;
}
