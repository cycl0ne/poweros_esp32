// SPDX-License-Identifier: MIT
//! A text in a face, split into the runs of it each drawn in one font
//! (since 1.7): a page's own font's pieces each in the face its
//! `unicode-range` gives it (`_webfont.zig`), and small capitals made
//! where a font has none (`Caps`).
//!
//! **Small capitals made**: where `font-variant-caps` asks for small or
//! petite capitals - all of them or the small letters' - and the font
//! has no feature that draws them (`smcp`, `c2sc` for capitals as well;
//! for petite ones `pcap` and `c2pc`, small ones standing in for them
//! where it has those), CSS Fonts 4 §6.5 makes them as the browsers do,
//! unless `font-synthesis-small-caps` is `none`: a letter that has a
//! capital (and for all of them a capital too) is drawn as its capital
//! in the same font at 70% of its size; the rest as they are. A mark that
//! joins a letter is drawn with it.

const std = @import("std");
const sdk = @import("sdk");
const css = sdk.css;
const graphics = sdk.graphics;
const truetype = sdk.truetype;
const unicode = sdk.unicode;
const UnicodeBase = sdk.interface.unicode.UnicodeBase;
const _page = @import("_page.zig");
const _webfont = @import("_webfont.zig");
const Held = _page.Held;
const Face = _page.Face;
const seam = _page.seam;

/// What a made small capital is of the em - its size rounded to the
/// nearest pixel since 1.62, as Blink makes the face.
pub const small_scale: f32 = 0.7;

/// A face whose small capitals are made: its text in `base`, its small
/// letters (all its letters where `all`) as capitals in `small`.
pub const Caps = struct {
    base: *Face,
    small: *Face,
    all: bool,
    /// Which letters have a capital, and what it is.
    unicode_base: *UnicodeBase,
};

/// A stretch of a text drawn in one font.
pub const Run = struct {
    font: *graphics.TextFont,
    text: []const u8,
    /// The font has glyphs in colour (`COLR`), to be painted.
    colour: bool = false,
    /// The bold and italic drawn over the font (`Face.soft`).
    soft: graphics.FontStyle = 0,
};

/// What a stretch of a text is drawn in: a font, or a face split again.
const Step = union(enum) {
    run: Run,
    face: struct { face: *const Face, text: []const u8 },
};

/// A text split by its small letters: each stretch in the base face or,
/// as capitals written into `room`, in the small one.
const CapsSplit = struct {
    caps: *const Caps,
    text: []const u8,
    at: usize = 0,
    room: [192]u8 = undefined,

    fn next(s: *CapsSplit) ?Step {
        if (s.at >= s.text.len) return null;
        const start = s.at;
        const small = s.isSmall(s.decode());
        if (!small) {
            while (s.at < s.text.len) {
                const before = s.at;
                const cp = s.decode();
                if (_webfont.joins(cp) or !s.isSmall(cp)) continue;
                s.at = before;
                break;
            }
            return .{ .face = .{ .face = s.caps.base, .text = s.text[start..s.at] } };
        }
        // The capitals, as many as there is room for.
        s.at = start;
        var n: usize = 0;
        while (s.at < s.text.len and n + 16 <= s.room.len) {
            const before = s.at;
            const cp = s.decode();
            if (before != start and !_webfont.joins(cp) and !s.isSmall(cp)) {
                s.at = before;
                break;
            }
            var upper: [3]u32 = undefined;
            const written = if (_webfont.joins(cp)) one(cp, &upper) else upper[0..s.caps.unicode_base.FullCase(cp, unicode.UNICODE_UPPER, &upper)];
            for (written) |c| {
                const code: u21 = std.math.cast(u21, c) orelse 0xFFFD;
                n += std.unicode.utf8Encode(code, s.room[n..]) catch 0;
            }
        }
        return .{ .face = .{ .face = s.caps.small, .text = s.room[0..n] } };
    }

    fn one(cp: u21, into: *[3]u32) []const u32 {
        into[0] = cp;
        return into[0..1];
    }

    /// Whether `cp` is drawn as a small capital.
    fn isSmall(s: *const CapsSplit, cp: u21) bool {
        var into: [3]u32 = undefined;
        const unicode_base = s.caps.unicode_base;
        if (unicode_base.FullCase(cp, unicode.UNICODE_UPPER, &into) != 1 or into[0] != cp) return true;
        if (!s.caps.all) return false;
        return unicode_base.FullCase(cp, unicode.UNICODE_LOWER, &into) != 1 or into[0] != cp;
    }

    fn decode(s: *CapsSplit) u21 {
        const first = s.text[s.at];
        const len = std.unicode.utf8ByteSequenceLength(first) catch {
            s.at += 1;
            return 0xFFFD;
        };
        if (s.at + len > s.text.len) {
            s.at = s.text.len;
            return 0xFFFD;
        }
        const cp = std.unicode.utf8Decode(s.text[s.at..][0..len]) catch 0xFFFD;
        s.at += len;
        return cp;
    }
};

const Frame = union(enum) {
    pieces: _webfont.Pieces,
    caps: CapsSplit,
};

/// The runs of a text in a face, in the order they are read.
pub const Runs = struct {
    h: *Held,
    /// As the page is drawn (`drawn`): a part of a page's own font not
    /// yet opened is not opened now.
    drawing: bool = false,
    stack: [most_depth]Frame = undefined,
    depth: usize = 0,
    plain: ?Run = null,

    const most_depth = 4;

    pub fn next(r: *Runs) ?Run {
        if (r.plain) |p| {
            r.plain = null;
            return p;
        }
        while (r.depth > 0) {
            const top = &r.stack[r.depth - 1];
            const step: Step = switch (top.*) {
                .pieces => |*p| if (p.next()) |piece| (if (piece.font) |tf| Step{ .run = .{ .font = tf, .text = piece.text, .colour = piece.colour, .soft = piece.soft } } else Step{ .face = .{ .face = piece.rest.?, .text = piece.text } }) else null,
                .caps => |*c| c.next(),
            } orelse {
                r.depth -= 1;
                continue;
            };
            switch (step) {
                .run => |run| return run,
                .face => |f| {
                    if (f.text.len == 0) continue;
                    if (r.push(f.face, f.text)) |run| return run;
                },
            }
        }
        return null;
    }

    /// `text` in `face` split where it is split - its frame pushed -,
    /// or its one run.
    fn push(r: *Runs, face: *const Face, text: []const u8) ?Run {
        if (r.depth < most_depth) {
            if (face.caps) |c| {
                r.stack[r.depth] = .{ .caps = .{ .caps = c, .text = text } };
                r.depth += 1;
                return null;
            }
            if (face.web) |c| {
                r.stack[r.depth] = .{ .pieces = _webfont.pieces(r.h, c, text, r.drawing) };
                r.depth += 1;
                return null;
            }
        }
        return .{ .font = face.font, .text = text, .colour = face.colour, .soft = face.soft };
    }
};

/// Whether a face's text is drawn in more than its one font.
pub fn split(face: *const Face) bool {
    return face.web != null or face.caps != null;
}

/// The graphics.library that shapes a text with the text around it
/// (`RPTAG_TextContext`).
pub const GRAPHICS_CONTEXT_REVISION = 68;

/// Whether the RastPort a page is drawn through draws the ink of its
/// glyphs above and below their line's rows, where graphics.library is
/// 0.68 or later (`RPTAG_InkOverflow`; since 1.57): a kasra, a mark a
/// fallback font puts under or over a letter, as a browser draws them.
pub fn inkOverflows(gb: *sdk.interface.graphics.GraphicsBase) bool {
    const gfx = gb.lib();
    return gfx.version != graphics.GRAPHICS_VERSION or gfx.revision >= GRAPHICS_CONTEXT_REVISION;
}

/// Whether a text in `face` is shaped with the text around it that the
/// layout gives it (`seam.Fonts.widthAround`, `paint.Item.around_before`;
/// since 1.57): a face drawn in its one font, not painted in colour, on
/// a graphics.library of 0.68 or later. Any other is measured and drawn
/// with a zero width joiner on a side whose letters join.
pub fn shapedAround(gb: *sdk.interface.graphics.GraphicsBase, face: *const Face) bool {
    if (face.none or split(face) or face.colour) return false;
    const gfx = gb.lib();
    return gfx.version != graphics.GRAPHICS_VERSION or gfx.revision >= GRAPHICS_CONTEXT_REVISION;
}

/// The run a text in `face` is shaped in with the text `before` and
/// `after` it (`shapedAround`): its face's one font; or, in a page's own
/// font, the one part that draws it and the text around it whole, not
/// in colour - since 1.67 for a text of fullwidth punctuation alone
/// (`seam.Fonts.scriptless`): a fullwidth colon `text-spacing-trim`
/// sets apart shaped as Han beside its ideographs, in the language's
/// forms, as Blink shapes it; since 1.68 any text, its letters joined,
/// kerned and ligated across the cut as in a system font (truetypeshaping
/// 1.17 keeps a text's own glyphs where a zero width joiner stands at
/// the cut read from right to left). Null where it is shaped without
/// them; the run's `text` is empty.
pub fn aroundRun(h: *Held, face: *const Face, before: []const u8, text: []const u8, after: []const u8, drawing: bool) ?Run {
    if (face.none or face.colour or face.caps != null) return null;
    const gfx = h.gb.lib();
    if (gfx.version == graphics.GRAPHICS_VERSION and gfx.revision < GRAPHICS_CONTEXT_REVISION) return null;
    if (!split(face)) return .{ .font = face.font, .text = "", .soft = face.soft };
    var found: ?Run = null;
    for ([_][]const u8{ before, text, after }) |piece| {
        if (piece.len == 0) continue;
        var r = if (drawing) drawn(h, face, piece) else runs(h, face, piece);
        const run = r.next() orelse return null;
        if (run.text.len != piece.len or run.colour or r.next() != null) return null;
        if (found) |f| {
            if (f.font != run.font or f.soft != run.soft) return null;
        } else found = run;
    }
    var run = found orelse return null;
    run.text = "";
    return run;
}

pub fn runs(h: *Held, face: *const Face, text: []const u8) Runs {
    var r = Runs{ .h = h };
    r.plain = r.push(face, text);
    return r;
}

/// The runs of a text as it is drawn (1.23): split as `runs` splits it,
/// but in the parts of a page's own font its layout opened, opening
/// none - a part opened reads its file, and several tasks may draw the
/// page at once. The layout measured each text through the parts it
/// holds, so none it draws in is left to open.
pub fn drawn(h: *Held, face: *const Face, text: []const u8) Runs {
    var r = Runs{ .h = h, .drawing = true };
    r.plain = r.push(face, text);
    return r;
}

/// How far `text` moves the point in a split face: each run measured in
/// its font.
pub fn measure(h: *Held, face: *const Face, text: []const u8, spacing: seam.Spacing, rtl: bool) i32 {
    var total: i32 = 0;
    var it = runs(h, face, text);
    while (it.next()) |run| total += _page.measureIn(h, run.font, run.soft, run.text, spacing, rtl);
    return total;
}

// --- whether a font has its own --------------------------------------------------------

/// Whether the font `tf` has the features `tags` in its `GSUB` table, all
/// of them; false for one that is no outline.
pub fn hasFeatures(h: *Held, tf: *graphics.TextFont, tags: []const u32) bool {
    const tb = h.tb orelse return false;
    const name = tf.node.name orelse return false;
    if (tf.tags == null) return false;
    const held = h.db.OpenOutlineFontTagList(name, tf.tags) orelse return false;
    defer h.db.CloseOutlineFont(held);
    var length: u32 = 0;
    const table = tb.FontTable(held.outline, truetype.tableTag("GSUB"), &length) orelse return false;
    return featuresIn(table[0..length], tags);
}

fn featuresIn(gsub: []const u8, tags: []const u32) bool {
    if (gsub.len < 10) return false;
    const list: usize = std.mem.readInt(u16, gsub[6..8], .big);
    if (list + 2 > gsub.len) return false;
    const count: usize = std.mem.readInt(u16, gsub[list..][0..2], .big);
    for (tags) |tag| {
        var found = false;
        for (0..count) |i| {
            const at = list + 2 + i * 6;
            if (at + 4 > gsub.len) break;
            if (std.mem.readInt(u32, gsub[at..][0..4], .big) == tag) {
                found = true;
                break;
            }
        }
        if (!found) return false;
    }
    return true;
}

test "a GSUB table's features found by their tags" {
    // Version 1.0, the feature list at 10: two features.
    const gsub = [_]u8{ 0, 1, 0, 0, 0, 0, 0, 10, 0, 0, 0, 2, 's', 'm', 'c', 'p', 0, 0, 'l', 'i', 'g', 'a', 0, 0 };
    try std.testing.expect(featuresIn(&gsub, &.{truetype.tableTag("smcp")}));
    try std.testing.expect(featuresIn(&gsub, &.{ truetype.tableTag("liga"), truetype.tableTag("smcp") }));
    try std.testing.expect(!featuresIn(&gsub, &.{ truetype.tableTag("smcp"), truetype.tableTag("c2sc") }));
    try std.testing.expect(!featuresIn(gsub[0..8], &.{truetype.tableTag("smcp")}));
}
