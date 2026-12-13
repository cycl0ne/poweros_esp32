// SPDX-License-Identifier: MIT
//! A page's faces at the sizes its layers drawn at a scale draw them
//! (`engine.page_fx.Group.raster`, since html.library 1.62).
//!
//! A transform that scales a box up has what the box holds drawn that
//! much larger on the box's layer, as Chrome draws it through the
//! transform: its text in its face opened at that many times its size,
//! its glyphs placed as far along there. Those faces are opened as the
//! page is painted (`DrawPage`'s `ready`) - a drawing opens nothing -,
//! kept while the page draws text at that scale, and closed when a
//! painting draws none so any more, or when the page is disposed of.
//! A face is opened again from what it was opened with: a system's face
//! from its contents file, its weight, width and slant and its look's
//! features, language, palette and axes (`_page.Face.look`) at the em
//! made larger; a page's own font (`@font-face`) from its font group at
//! that size; small capitals made of two faces, each of them so. The
//! ROM's face is not (`canScale`): a layer that draws it is drawn at no
//! scale of its own, as before.

const std = @import("std");
const sdk = @import("sdk");
const graphics = sdk.graphics;
const diskfont = sdk.diskfont;
const utility = sdk.utility;
const engine = @import("html");
const _page = @import("_page.zig");
const _look = @import("_look.zig");
const _runs = @import("_runs.zig");
const _webfont = @import("_webfont.zig");
const _base = @import("../html_base.zig");
const Held = _page.Held;
const Face = _page.Face;
const seam = _page.seam;
const paint = engine.page_paint;

/// The most faces at other sizes a page keeps; past them a text is drawn
/// in its own face, at its own size.
pub const most = 48;

/// The faces at other sizes a page keeps (`Held.zoomed`).
pub const Zoomed = struct {
    entries: [most]Entry = @splat(.{}),

    const Entry = struct {
        /// The face it is of - what that was opened as, for one opened
        /// where a face closed was -, and how many times as large it is.
        base: ?*const Face = null,
        signature: u64 = 0,
        zoom: f32 = 1,
        face: ?*Face = null,
        /// Drawn at by the painting being made ready.
        used: bool = false,
    };
};

/// Whether a face can be opened at another size: all but the ROM's.
pub fn canScale(face: *const Face) bool {
    if (face.none) return true;
    if (face.caps) |c| return canScale(c.base) and canScale(c.small);
    if (face.web != null) return true;
    return face.file_len > 0 and face.key.em > 0;
}

/// `face` as drawn on a layer drawn at `zoom`: its face at that many
/// times its size, as the painting made it ready - `face` itself at 1,
/// one of no size, or where none could be made.
pub fn faceAt(h: *const Held, face: *const Face, zoom: f32) *const Face {
    if (zoom == 1 or face.none) return face;
    for (&h.zoomed.entries) |*e| {
        if (e.base == face and e.zoom == zoom) return e.face orelse face;
    }
    return face;
}

/// A painting begun: no face is drawn at yet.
pub fn begin(h: *Held) void {
    for (&h.zoomed.entries) |*e| e.used = false;
}

/// `face` at `zoom` times its size made ready for the painting, where it
/// is not yet: opened, where there is room; the face drawn, or null.
pub fn make(h: *Held, face: *const Face, zoom: f32) ?*const Face {
    if (zoom == 1 or face.none) return face;
    const signature = signatureOf(face);
    var free: ?*Zoomed.Entry = null;
    for (&h.zoomed.entries) |*e| {
        if (e.base == face and e.zoom == zoom) {
            if (e.signature == signature) {
                e.used = true;
                return e.face;
            }
            // Of a face closed, where this one was opened since.
            if (e.face) |f| _page.closeFace(h, f);
            e.* = .{};
        }
        if (free == null and e.base == null) free = e;
    }
    const e = free orelse return null;
    e.* = .{ .base = face, .signature = signature, .zoom = zoom, .face = open(h, face, zoom), .used = true };
    return e.face;
}

/// The painting made ready: the faces it draws at no more closed.
pub fn end(h: *Held) void {
    for (&h.zoomed.entries) |*e| {
        if (e.base == null or e.used) continue;
        if (e.face) |f| _page.closeFace(h, f);
        e.* = .{};
    }
}

/// All of them closed, as the page is disposed of.
pub fn closeAll(h: *Held) void {
    for (&h.zoomed.entries) |*e| {
        if (e.face) |f| _page.closeFace(h, f);
        e.* = .{};
    }
}

/// What a face was opened as.
fn signatureOf(face: *const Face) u64 {
    var hasher = std.hash.Wyhash.init(0);
    feed(&hasher, face);
    return hasher.final();
}

fn feed(hasher: *std.hash.Wyhash, face: *const Face) void {
    hasher.update(std.mem.asBytes(&@intFromPtr(face.font)));
    if (face.caps) |c| {
        hasher.update("caps");
        hasher.update(std.mem.asBytes(&c.all));
        feed(hasher, c.base);
        feed(hasher, c.small);
    } else if (face.web) |w| {
        hasher.update("web");
        hasher.update(std.mem.span(w.name));
        hasher.update(std.mem.asBytes(&w.em));
        hasher.update(std.mem.asBytes(&w.weight));
        hasher.update(std.mem.asBytes(&w.width));
        hasher.update(std.mem.asBytes(&w.italic));
        feed(hasher, w.rest);
    } else {
        const k = face.key;
        hasher.update(face.file[0..face.file_len]);
        hasher.update(std.mem.asBytes(&k.em));
        hasher.update(std.mem.asBytes(&k.weight));
        hasher.update(std.mem.asBytes(&k.stretch));
        hasher.update(std.mem.asBytes(&k.italic));
        hasher.update(std.mem.asBytes(&k.look));
        hasher.update(std.mem.asBytes(&k.synthesis));
    }
}

/// `face` opened at `zoom` times its em, kept by nobody but the page's
/// `zoomed`; null where it cannot be.
fn open(h: *Held, face: *const Face, zoom: f32) ?*Face {
    const memory = _base.memoryOf(h.hb);
    if (face.caps) |c| {
        const base = open(h, c.base, zoom) orelse return null;
        const small = open(h, c.small, zoom) orelse {
            _page.closeFace(h, base);
            return null;
        };
        const split = memory.create(_runs.Caps) orelse {
            _page.closeFace(h, base);
            _page.closeFace(h, small);
            return null;
        };
        const out = memory.create(Face) orelse {
            memory.destroy(_runs.Caps, split);
            _page.closeFace(h, base);
            _page.closeFace(h, small);
            return null;
        };
        split.* = c.*;
        split.base = base;
        split.small = small;
        out.* = .{ .font = base.font, .caps = split, .scales = face.scales };
        return out;
    }
    // A page's own font: its font group at that size.
    if (face.web) |w| {
        var metrics: seam.Metrics = undefined;
        const size = @as(f32, @floatFromInt(w.em)) / @as(f32, @floatFromInt(seam.unit)) * zoom;
        return _webfont.open(h, &w.font, size, &metrics);
    }
    if (!canScale(face)) return null;
    const key = face.key;
    const em_wide = @round(@as(f64, @floatFromInt(key.em)) * zoom);
    const em: u32 = @intFromFloat(std.math.clamp(em_wide, 1, 1 << 24));
    var name: [@sizeOf(@TypeOf(face.file)) + 1]u8 = undefined;
    @memcpy(name[0..face.file_len], face.file[0..face.file_len]);
    name[face.file_len] = 0;
    var dfa: [6 + _look.Look.most_tags]utility.TagItem = undefined;
    dfa[0..4].* = .{
        .{ .tag = diskfont.DFA_Weight, .data = key.weight },
        .{ .tag = diskfont.DFA_Stretch, .data = key.stretch },
        .{ .tag = diskfont.DFA_Italic, .data = key.italic },
        .{ .tag = diskfont.DFA_Em, .data = em },
    };
    const extra = if (face.look) |look| look.tags(dfa[4..]) else dfa[4..4];
    dfa[4 + extra.len] = .{};
    const attr = graphics.TextAttr{
        .name = @ptrCast(&name),
        .y_size = @intCast(std.math.clamp((em + 32) / 64, 1, std.math.maxInt(u16))),
        .tags = &dfa,
    };
    const tf = h.db.OpenDiskFont(&attr) orelse return null;
    // Drawn bolder as the face it stands for is (`_page.bolderFace`).
    var soft = _page.softOf(h, tf, key.synthesis, key.weight, key.italic != 0);
    const drawn = _page.bolderFace(h, attr, &dfa, 4 + extra.len, tf, &soft);
    const out = memory.create(Face) orelse {
        h.gb.CloseFont(drawn);
        return null;
    };
    out.* = .{ .font = drawn, .colour = face.colour, .scales = face.scales, .soft = soft };
    return out;
}

/// What `DrawPage`'s `ready` tells `paint.rasterScales` of a page's
/// faces: which can be drawn at another size, and each text drawn at
/// one, its face at that size made ready - and what drawing it takes
/// besides, through `prepare.ready(item, face)` -, or not where there is
/// no room for it or it cannot be opened.
pub fn Faces(comptime Prepare: type) type {
    return struct {
        h: *Held,
        prepare: Prepare,

        pub fn scalable(f: @This(), item: *const paint.Item) bool {
            _ = f;
            const handle = item.font orelse return true;
            const face: *const Face = @ptrCast(@alignCast(handle));
            return canScale(face);
        }

        /// False where its face cannot be made at that size.
        pub fn need(f: @This(), item: *const paint.Item, zoom: f32) bool {
            const handle = item.font orelse return true;
            const face: *const Face = @ptrCast(@alignCast(handle));
            const at = make(f.h, face, zoom) orelse return false;
            if (at != face) f.prepare.ready(item, at);
            return true;
        }
    };
}
