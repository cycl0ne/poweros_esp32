// SPDX-License-Identifier: MIT
//! The media seam of a page made with `HPA_Media` (since 1.58): the
//! films and sounds its `<video>` and `<audio>` elements name, fetched
//! through the program's hook and made objects by datatypes.library from
//! the bytes (`DTST_MEMORY`) - a movie (videocodec.datatype 1.3) or a
//! sound (audiocodec.datatype 1.2 under sound.datatype) -, each played
//! on a process of its own, its sound through audio.device; a film's
//! picture drawn by the object itself into the page's RastPort
//! (`DrawDTObjectA` with `VDTA_Fill`), stretched over the box the page
//! placed it in by its `object-fit`. Played at a rate (since 1.66) with
//! `VDTA_PlaybackRate` (videocodec.datatype 1.4) and `SDTA_PlaybackRate`
//! (sound.datatype 1.2), which stretch the sound at its own pitch.

const std = @import("std");
const sdk = @import("sdk");
const graphics = sdk.graphics;
const utility = sdk.utility;
const intuition = sdk.intuition;
const datatypes = sdk.datatypes;
const dtc = datatypes.datatypesclass;
const vdt = datatypes.movieclass;
const sdt = datatypes.soundclass;
const audio = sdk.devices.audio;
const classusr = intuition.classusr;
const engine = @import("html");
const seam = engine.page_seam;
const _base = @import("../html_base.zig");
const _page = @import("_page.zig");

const Held = _page.Held;

/// A film or a sound as the page keeps it: the object datatypes.library
/// made, and what kind.
const Played = struct {
    object: *classusr.Object,
    /// A sound.datatype object; else a movie.
    sound: bool,
    /// A sound's frames a second.
    sample_rate: u32 = 0,
};

/// The media seam: none without the hook to fetch with, or without
/// `HPA_Media`.
pub fn media(h: *Held) ?seam.Media {
    if (!h.media or h.fetch == null) return null;
    return .{ .context = h, .vtable = &vtable };
}

const vtable = seam.Media.VTable{
    .open = open,
    .close = close,
    .state = state,
    .play = play,
    .seek = seek,
    .volume = volume,
    .repeat = repeat,
    .rate = playbackRate,
};

fn heldOf(context: *anyopaque) *Held {
    return @ptrCast(@alignCast(context));
}

fn playedOf(media_handle: *anyopaque) *Played {
    return @ptrCast(@alignCast(media_handle));
}

fn get(h: *Held, object: *classusr.Object, tag: utility.Tag) ?usize {
    const dt = h.dt orelse return null;
    var value: usize = 0;
    const tags = [_]utility.TagItem{ .{ .tag = tag, .data = @intFromPtr(&value) }, .{} };
    if (dt.GetDTAttrsA(object, &tags) != 1) return null;
    return value;
}

fn set(h: *Held, object: *classusr.Object, tag: utility.Tag, value: usize) void {
    const dt = h.dt orelse return;
    const tags = [_]utility.TagItem{ .{ .tag = tag, .data = value }, .{} };
    _ = dt.SetDTAttrsA(object, null, null, &tags);
}

fn trigger(h: *Held, object: *classusr.Object, function: u32, data: usize) void {
    const dt = h.dt orelse return;
    var msg = dtc.DtTrigger{ .function = function, .data = @ptrFromInt(data) };
    _ = dt.DoDTMethodA(object, null, null, @ptrCast(&msg));
}

/// The film or sound at `address` fetched, and made an object from its
/// bytes - which the class copies -; a movie's player begun, paused at
/// its start, its first picture put up. Null where it cannot be had, or
/// is neither, or is a movie of a videocodec.datatype before 1.3, which
/// cannot draw itself into a box the page placed.
fn open(context: *anyopaque, address: []const u8, base: ?[]const u8, info: *seam.Media.Info) ?*anyopaque {
    const h = heldOf(context);
    const dt = _page.datatypesOf(h) orelse return null;
    const bytes = _page.fetchBytes(h, address, base) orelse return null;
    defer _page.releaseBytes(h, bytes);
    if (bytes.len == 0) return null;
    const made_tags = [_]utility.TagItem{
        .{ .tag = dtc.DTA_SourceType, .data = dtc.DTST_MEMORY },
        .{ .tag = dtc.DTA_Handle, .data = @intFromPtr(bytes.ptr) },
        .{ .tag = dtc.DTA_SourceSize, .data = bytes.len },
        .{},
    };
    // Its file's name, for the kind: a WebM, a Matroska film and a
    // Matroska sound begin alike, and only the name tells them apart.
    var room: [name_most + 1]u8 = undefined;
    const object = dt.NewDTObjectA(nameOf(address, &room), &made_tags) orelse return null;
    const group = get(h, object, dtc.DTA_GroupID) orelse 0;
    var played = Played{ .object = object, .sound = group == datatypes.GID_SOUND };
    if (group == datatypes.GID_MOVIE) {
        // VDTA_Picture answered: videocodec.datatype 1.3.
        if (get(h, object, vdt.VDTA_Picture) == null) {
            dt.DisposeDTObject(object);
            return null;
        }
        const w = get(h, object, vdt.VDTA_Width) orelse 0;
        const ht = get(h, object, vdt.VDTA_Height) orelse 0;
        const ms = get(h, object, vdt.VDTA_Duration) orelse 0;
        info.* = .{
            .width = @intCast(@min(w, 1 << 16) * seam.unit),
            .height = @intCast(@min(ht, 1 << 16) * seam.unit),
            .duration = if (ms > 0) @as(f64, @floatFromInt(ms)) / 1000 else std.math.nan(f64),
            .sound = (get(h, object, vdt.VDTA_SoundCodec) orelse 0) != 0,
            .rate = @floatFromInt(get(h, object, vdt.VDTA_FramesPerSecond) orelse 0),
        };
        // Told something in no window, the object begins its player,
        // which puts the picture of the place up (videocodec.datatype
        // 1.3): its start, standing. Not `STM_PAUSE`, which plays a
        // film that stands.
        trigger(h, object, dtc.STM_LOCATE, 0);
    } else if (group == datatypes.GID_SOUND) {
        const frames = get(h, object, sdt.SDTA_Frames) orelse 0;
        const rate = get(h, object, sdt.SDTA_SampleRate) orelse 0;
        played.sample_rate = @intCast(@min(rate, std.math.maxInt(u32)));
        info.* = .{
            .duration = if (frames > 0 and rate > 0) @as(f64, @floatFromInt(frames)) / @as(f64, @floatFromInt(rate)) else std.math.nan(f64),
            .sound = true,
        };
    } else {
        dt.DisposeDTObject(object);
        return null;
    }
    const kept = _base.memoryOf(h.hb).create(Played) orelse {
        dt.DisposeDTObject(object);
        return null;
    };
    kept.* = played;
    return kept;
}

/// The longest file name passed for the kind.
const name_most = 107;

/// The last part of `address`'s path - its file's name, without a query
/// or a fragment -, with a NUL, in `room`; null for none, or one too
/// long. A `data:` address names no file: the name is one its type
/// gives (`dataName`).
fn nameOf(address: []const u8, room: *[name_most + 1]u8) ?[*:0]const u8 {
    if (std.ascii.startsWithIgnoreCase(address, "data:")) return dataName(address);
    var path = address;
    if (std.mem.indexOfAny(u8, path, "?#")) |end| path = path[0..end];
    const name = if (std.mem.lastIndexOfScalar(u8, path, '/')) |slash| path[slash + 1 ..] else path;
    if (name.len == 0 or name.len > name_most or std.mem.indexOfScalar(u8, name, 0) != null) return null;
    @memcpy(room[0..name.len], name);
    room[name.len] = 0;
    return room[0..name.len :0];
}

/// The name a `data:` film or sound is made with, for its kind, as
/// Chrome takes it by its type (since 1.65): `video/webm` a WebM film,
/// `audio/webm` a Matroska sound - the two begin alike, and the end of
/// a name read by a base64 `/` was taken for the kind before -; null
/// for a type not here, which is then told by what it holds.
fn dataName(address: []const u8) ?[*:0]const u8 {
    const head = address[5 .. std.mem.indexOfScalar(u8, address, ',') orelse address.len];
    const mime = std.mem.trim(u8, head[0 .. std.mem.indexOfScalar(u8, head, ';') orelse head.len], " \t");
    const table = [_]struct { []const u8, [*:0]const u8 }{
        .{ "video/webm", "film.webm" },         .{ "audio/webm", "sound.mka" },      .{ "video/x-matroska", "film.mkv" },
        .{ "audio/x-matroska", "sound.mka" },   .{ "video/mp4", "film.mp4" },        .{ "audio/mp4", "sound.m4a" },
        .{ "audio/x-m4a", "sound.m4a" },        .{ "audio/mpeg", "sound.mp3" },      .{ "audio/mp3", "sound.mp3" },
        .{ "audio/ogg", "sound.ogg" },          .{ "audio/opus", "sound.opus" },     .{ "audio/flac", "sound.flac" },
        .{ "audio/wav", "sound.wav" },          .{ "audio/x-wav", "sound.wav" },     .{ "audio/wave", "sound.wav" },
        .{ "audio/aac", "sound.aac" },          .{ "video/quicktime", "film.mov" },
    };
    for (table) |t| if (std.ascii.eqlIgnoreCase(mime, t[0])) return t[1];
    return null;
}

test "dataName: a data: film's kind by its type" {
    try std.testing.expectEqualStrings("film.webm", std.mem.span(dataName("data:video/webm;base64,GkXf/a/b").?));
    try std.testing.expectEqualStrings("sound.mka", std.mem.span(dataName("DATA:Audio/WebM;codecs=opus,xx").?));
    try std.testing.expectEqual(@as(?[*:0]const u8, null), dataName("data:,plain"));
    var room: [name_most + 1]u8 = undefined;
    try std.testing.expectEqualStrings("film.webm", std.mem.span(nameOf("data:video/webm;base64,AAAA/BBBB", &room).?));
    try std.testing.expectEqualStrings("a.webm", std.mem.span(nameOf("http://x/y/a.webm?q#f", &room).?));
}

fn close(context: *anyopaque, media_handle: *anyopaque) void {
    const h = heldOf(context);
    const p = playedOf(media_handle);
    if (h.dt) |dt| dt.DisposeDTObject(p.object);
    _base.memoryOf(h.hb).destroy(Played, p);
}

fn state(context: *anyopaque, media_handle: *anyopaque, out: *seam.Media.State) void {
    const h = heldOf(context);
    const p = playedOf(media_handle);
    if (p.sound) {
        const at = get(h, p.object, sdt.SDTA_Position) orelse 0;
        const frames = get(h, p.object, sdt.SDTA_Frames) orelse 0;
        const playing = (get(h, p.object, sdt.SDTA_Playing) orelse 0) != 0;
        out.* = .{
            .time = if (p.sample_rate > 0) @as(f64, @floatFromInt(at)) / @as(f64, @floatFromInt(p.sample_rate)) else 0,
            .playing = playing,
            .ended = !playing and frames > 0 and at >= frames,
        };
        return;
    }
    const ms = get(h, p.object, vdt.VDTA_Position) orelse 0;
    const length = get(h, p.object, vdt.VDTA_Duration) orelse 0;
    const playing = (get(h, p.object, vdt.VDTA_Playing) orelse 0) != 0;
    out.* = .{
        .time = @as(f64, @floatFromInt(ms)) / 1000,
        .playing = playing,
        .ended = !playing and length > 0 and ms >= length,
        .pictures = @intCast(@min(get(h, p.object, vdt.VDTA_Picture) orelse 0, std.math.maxInt(u32))),
    };
}

/// Played, or paused: `STM_PAUSE` plays what stands as it pauses what
/// plays, in sound.datatype and videocodec.datatype alike, so it is
/// given only to one that plays.
fn play(context: *anyopaque, media_handle: *anyopaque, on: bool) void {
    const h = heldOf(context);
    const p = playedOf(media_handle);
    if (on) {
        trigger(h, p.object, dtc.STM_PLAY, 0);
        return;
    }
    const playing = get(h, p.object, if (p.sound) sdt.SDTA_Playing else vdt.VDTA_Playing) orelse 0;
    if (playing != 0) trigger(h, p.object, dtc.STM_PAUSE, 0);
}

fn seek(context: *anyopaque, media_handle: *anyopaque, seconds: f64) void {
    const h = heldOf(context);
    const p = playedOf(media_handle);
    const t = @max(0, seconds);
    if (p.sound) {
        const frame: usize = @intFromFloat(@min(t * @as(f64, @floatFromInt(p.sample_rate)), 4e9));
        set(h, p.object, sdt.SDTA_Position, frame);
        return;
    }
    const ms: usize = @intFromFloat(@min(t * 1000, 4e9));
    trigger(h, p.object, dtc.STM_LOCATE, ms);
}

fn volume(context: *anyopaque, media_handle: *anyopaque, v: f32) void {
    const h = heldOf(context);
    const p = playedOf(media_handle);
    const share: f64 = std.math.clamp(v, 0, 1);
    if (p.sound) {
        set(h, p.object, sdt.SDTA_Volume, @intFromFloat(share * @as(f64, @floatFromInt(audio.AUDIO_VOLUME_UNITY))));
        return;
    }
    // A film's sound in percent (videocodec.datatype's VDTA_Volume).
    set(h, p.object, vdt.VDTA_Volume, @intFromFloat(@round(share * 100)));
}

fn repeat(context: *anyopaque, media_handle: *anyopaque, on: bool) void {
    const h = heldOf(context);
    const p = playedOf(media_handle);
    if (p.sound) {
        set(h, p.object, sdt.SDTA_Cycles, if (on) 0 else 1);
        return;
    }
    set(h, p.object, dtc.DTA_Repeat, @intFromBool(on));
}

/// Played at `rate` (since 1.66): 16.16, a quarter to twice, as the
/// classes take it - a class before videocodec.datatype 1.4 or
/// sound.datatype 1.2 passes the tag by, and plays as recorded.
fn playbackRate(context: *anyopaque, media_handle: *anyopaque, rate: f64) void {
    const h = heldOf(context);
    const p = playedOf(media_handle);
    const fixed: usize = @intFromFloat(@round(std.math.clamp(rate, 0.25, 2.0) * 65536));
    set(h, p.object, if (p.sound) sdt.SDTA_PlaybackRate else vdt.VDTA_PlaybackRate, fixed);
}

/// The program's hooks for what a film's controls ask of it (since
/// 1.65); none where it gave none of them.
pub fn hooks(h: *Held) ?seam.MediaHooks {
    if (h.pip_hook == null and h.download_hook == null and h.captions_hook == null) return null;
    return .{
        .context = h,
        .picture = if (h.pip_hook != null) pictureInPicture else null,
        .download = if (h.download_hook != null) download else null,
        .captions = if (h.captions_hook != null) captionSettings else null,
    };
}

fn pictureInPicture(context: *anyopaque, node: *const sdk.html.Node, open_it: bool) bool {
    const h = heldOf(context);
    const hook = h.pip_hook orelse return false;
    return hook.function(hook, @ptrCast(h), node, open_it);
}

fn download(context: *anyopaque, address: [:0]const u8, name: [:0]const u8) void {
    const h = heldOf(context);
    const hook = h.download_hook orelse return;
    hook.function(hook, address.ptr, name.ptr);
}

fn captionSettings(context: *anyopaque) void {
    const h = heldOf(context);
    const hook = h.captions_hook orelse return;
    hook.function(hook);
}

/// A film's picture as it is up drawn into `rp`, stretched over the box
/// at (`left`, `top`), `width` by `height` pixels (`VDTA_Fill`): nothing
/// where none is up yet.
pub fn draw(h: *Held, rp: *graphics.RastPort, media_handle: *anyopaque, left: i32, top: i32, width: i32, height: i32) void {
    const p = playedOf(media_handle);
    if (p.sound or width <= 0 or height <= 0) return;
    const dt = h.dt orelse return;
    const tags = [_]utility.TagItem{ .{ .tag = vdt.VDTA_Fill, .data = 1 }, .{} };
    _ = dt.DrawDTObjectA(rp, p.object, left, top, width, height, 0, 0, &tags);
}
