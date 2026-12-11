// SPDX-License-Identifier: MIT
//! Remux: a film's packets copied into another container - an MP4 or a
//! Matroska file - as they are, nothing decoded. Built against the SDK
//! only.
//!
//!   Remux FROM/A,TO/A,KIND/K
//!
//! KIND is MP4 or MKV (WEBM and MKA say MKV too); without it, TO's name
//! says: .mkv, .mka and .webm make a Matroska file, any other an MP4.
//! Every track media.library writes into that kind is copied, with the
//! film's tags; a track it cannot carry is named and left out. The
//! packets are handed over in the order they are decoded, the tracks side
//! by side: a packet of each track is held, and the one decoded first is
//! written. What was copied is said at the end - the tracks, the packets
//! and the bytes. Ctrl-C stops it, and the file written so far is
//! finished.

const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const media = sdk.media;
const TagItem = sdk.utility.TagItem;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const MediaBase = sdk.interface.media.MediaBase;
const Printf = dos.stdio.Printf;

pub const COMMAND_NAME = "Remux";
const VERSION_STRING = "\x00$VER: Remux 1.0 (10.12.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

const template = "FROM/A,TO/A,KIND/K";
const arg_from = 0;
const arg_to = 1;
const arg_kind = 2;

/// media.library's revision that writes.
const writing_revision = 13;

const none = ~@as(u32, 0);

/// The most tracks copied: as many as a file is written with.
const most_tracks = 16;

fn lower(letter: u8) u8 {
    return if (letter >= 'A' and letter <= 'Z') letter + 32 else letter;
}

/// Whether `text` is `word`, big or small letters alike.
fn sameWord(text: []const u8, word: []const u8) bool {
    if (text.len != word.len) return false;
    for (text, word) |a, b| {
        if (lower(a) != lower(b)) return false;
    }
    return true;
}

fn span(text: [*:0]const u8) []const u8 {
    var length: usize = 0;
    while (text[length] != 0) length += 1;
    return text[0..length];
}

/// The kind KIND names, or TO's name says; MEDIA_UNKNOWN for a KIND that
/// is none.
fn kindOf(kind: ?[*:0]const u8, to: []const u8) u32 {
    if (kind) |given| {
        const word = span(given);
        if (sameWord(word, "mp4")) return media.MEDIA_MP4;
        if (sameWord(word, "mkv") or sameWord(word, "webm") or sameWord(word, "mka")) return media.MEDIA_MKV;
        return media.MEDIA_UNKNOWN;
    }
    for ([_][]const u8{ ".mkv", ".mka", ".webm" }) |ending| {
        if (to.len > ending.len and sameWord(to[to.len - ending.len ..], ending)) return media.MEDIA_MKV;
    }
    return media.MEDIA_MP4;
}

fn kindName(kind: u32) [*:0]const u8 {
    return switch (kind) {
        media.MTRACK_VIDEO => "pictures",
        media.MTRACK_AUDIO => "sound",
        media.MTRACK_TEXT => "text",
        else => "other",
    };
}

fn stopped(sys: *ExecBase) bool {
    return sys.SetSignal(0, exec.SIGBREAKF_CTRL_C) & exec.SIGBREAKF_CTRL_C != 0;
}

/// The film's tags as GetMediaAttrs hands them out, ready for
/// OpenMediaWriter.
const Tags = struct {
    title: [*:0]const u8 = "",
    artist: [*:0]const u8 = "",
    album: [*:0]const u8 = "",
    album_artist: [*:0]const u8 = "",
    composer: [*:0]const u8 = "",
    genre: [*:0]const u8 = "",
    comment: [*:0]const u8 = "",
    year: u32 = 0,
    track: u32 = 0,
    tracks: u32 = 0,
};

fn copy(sys: *ExecBase, dl: *DosBase, mb: *MediaBase, from: [*:0]const u8, to: [*:0]const u8, kind: u32) i32 {
    var err: i32 = 0;
    const film = mb.OpenMedia(&[_]TagItem{
        .{ .tag = media.MDA_Name, .data = @intFromPtr(from) },
        .{},
    }, &err) orelse {
        _ = Printf(dl, "%s: %s\n", .{ from, mb.MediaErrorText(err) });
        return dos.RETURN_ERROR;
    };
    defer mb.CloseMedia(film);
    var info: media.MediaInfo = .{};
    mb.GetMediaInfo(film, &info);

    var kept: Tags = .{};
    _ = mb.GetMediaAttrs(film, &[_]TagItem{
        .{ .tag = media.MDA_Title, .data = @intFromPtr(&kept.title) },
        .{ .tag = media.MDA_Artist, .data = @intFromPtr(&kept.artist) },
        .{ .tag = media.MDA_Album, .data = @intFromPtr(&kept.album) },
        .{ .tag = media.MDA_AlbumArtist, .data = @intFromPtr(&kept.album_artist) },
        .{ .tag = media.MDA_Composer, .data = @intFromPtr(&kept.composer) },
        .{ .tag = media.MDA_Genre, .data = @intFromPtr(&kept.genre) },
        .{ .tag = media.MDA_Comment, .data = @intFromPtr(&kept.comment) },
        .{ .tag = media.MDA_Year, .data = @intFromPtr(&kept.year) },
        .{ .tag = media.MDA_Track, .data = @intFromPtr(&kept.track) },
        .{ .tag = media.MDA_Tracks, .data = @intFromPtr(&kept.tracks) },
        .{},
    });
    const writer = mb.OpenMediaWriter(&[_]TagItem{
        .{ .tag = media.MDA_Name, .data = @intFromPtr(to) },
        .{ .tag = media.MDA_Kind, .data = kind },
        .{ .tag = media.MDA_Title, .data = @intFromPtr(kept.title) },
        .{ .tag = media.MDA_Artist, .data = @intFromPtr(kept.artist) },
        .{ .tag = media.MDA_Album, .data = @intFromPtr(kept.album) },
        .{ .tag = media.MDA_AlbumArtist, .data = @intFromPtr(kept.album_artist) },
        .{ .tag = media.MDA_Composer, .data = @intFromPtr(kept.composer) },
        .{ .tag = media.MDA_Genre, .data = @intFromPtr(kept.genre) },
        .{ .tag = media.MDA_Comment, .data = @intFromPtr(kept.comment) },
        .{ .tag = media.MDA_Year, .data = kept.year },
        .{ .tag = media.MDA_Track, .data = kept.track },
        .{ .tag = media.MDA_Tracks, .data = kept.tracks },
        .{},
    }, &err) orelse {
        _ = Printf(dl, "%s: %s\n", .{ to, mb.MediaErrorText(err) });
        return dos.RETURN_ERROR;
    };

    // Each track the kind takes, numbered in the copy.
    var into: [most_tracks]u32 = @splat(none);
    const count = @min(info.tracks, into.len);
    var copied: u32 = 0;
    for (0..count) |n| {
        var track: media.MediaTrack = .{};
        if (mb.GetMediaTrack(film, @intCast(n), &track) != media.MERR_OK) continue;
        const number = mb.AddMediaTrack(writer, &track);
        if (number < 0) {
            _ = Printf(dl, "track %u (%s) left out: %s\n", .{ @as(u32, @intCast(n)), kindName(track.kind), mb.MediaErrorText(number) });
            continue;
        }
        into[n] = @intCast(number);
        copied += 1;
    }

    // A packet of each track held; the one decoded first written, and the
    // track's next read - a packet's bytes stay until its track's next.
    var held: [most_tracks]media.MediaPacket = @splat(.{});
    var has: [most_tracks]bool = @splat(false);
    for (0..count) |n| {
        if (into[n] != none) has[n] = mb.ReadMediaPacket(film, @intCast(n), &held[n]) == media.MERR_OK;
    }
    var packets: u32 = 0;
    var bytes: u64 = 0;
    var result: i32 = dos.RETURN_OK;
    while (true) {
        var next: ?usize = null;
        for (0..count) |n| {
            if (!has[n]) continue;
            if (next == null or held[n].dts < held[next.?].dts) next = n;
        }
        const n = next orelse break;
        if (stopped(sys)) {
            _ = Printf(dl, "***Break\n", .{});
            result = dos.RETURN_WARN;
            break;
        }
        const wrote = mb.WriteMediaPacket(writer, into[n], &held[n]);
        if (wrote != media.MERR_OK) {
            _ = Printf(dl, "%s: %s\n", .{ to, mb.MediaErrorText(wrote) });
            result = dos.RETURN_ERROR;
            break;
        }
        packets += 1;
        bytes += held[n].size;
        const got = mb.ReadMediaPacket(film, @intCast(n), &held[n]);
        has[n] = got == media.MERR_OK;
        if (got != media.MERR_OK and got != media.MERR_END) {
            _ = Printf(dl, "%s: track %u: %s\n", .{ from, @as(u32, @intCast(n)), mb.MediaErrorText(got) });
            result = dos.RETURN_WARN;
        }
    }
    const closed = mb.CloseMediaWriter(writer);
    if (closed != media.MERR_OK) {
        _ = Printf(dl, "%s: %s\n", .{ to, mb.MediaErrorText(closed) });
        return dos.RETURN_ERROR;
    }
    _ = Printf(dl, "%u tracks, %u packets, %lu bytes\n", .{ copied, packets, bytes });
    return result;
}

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(lib);
    const dl: *DosBase = @ptrCast(lib);
    var argv: [3]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_ERROR;
    };
    defer dl.FreeArgs(rda);
    const from: [*:0]const u8 = @ptrFromInt(argv[arg_from]);
    const to: [*:0]const u8 = @ptrFromInt(argv[arg_to]);
    const named: ?[*:0]const u8 = if (argv[arg_kind] != 0) @ptrFromInt(argv[arg_kind]) else null;
    const kind = kindOf(named, span(to));
    if (kind == media.MEDIA_UNKNOWN) {
        _ = Printf(dl, "KIND is MP4 or MKV\n", .{});
        return dos.RETURN_ERROR;
    }

    const media_lib = sys.OpenLibrary(media.MEDIANAME, 1) orelse {
        _ = Printf(dl, "No %s\n", .{media.MEDIANAME});
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(media_lib);
    if (media_lib.revision < writing_revision) {
        _ = Printf(dl, "%s 1.%u does not write; 1.%u does\n", .{ media.MEDIANAME, @as(u32, media_lib.revision), @as(u32, writing_revision) });
        return dos.RETURN_FAIL;
    }
    return copy(sys, dl, @ptrCast(media_lib), from, to, kind);
}
