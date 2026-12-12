// SPDX-License-Identifier: MIT
//! OpenMediaWriter: a container file opened to be written.

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const media = sdk.media;
const utility = sdk.utility;
const MediaBase = @import("../media_base.zig").MediaBase;
const _writer = @import("_writer.zig");
const _modules = @import("../modules/_modules.zig");
const _file = @import("../file/_file.zig");
const Writer = _writer.Writer;

/// Opens a container file to be written - an MP4, a Matroska file, a
/// WebM or an Ogg Opus file - with the tags it is to carry.
///
/// SYNOPSIS:
/// ```zig
/// fn OpenMediaWriter(base: *MediaBase, tags: ?[*]const utility.TagItem, err: ?*i32) ?*media.MediaWriter
/// ```
///
/// SINCE: 1.13. LVO -56.
///
/// INPUTS:
/// - `tags`: where the bytes go - one of `MDA_Name` (a file to make, or
///   to write over), `MDA_FileHandle` (a file the program has open, the
///   container beginning where it is) or `MDA_WriteFunc` with
///   `MDA_WriteData` (a function of the program's) - and `MDA_Kind`,
///   `MEDIA_MP4` (the default), `MEDIA_MKV`, or (SINCE 1.15) `MEDIA_WEBM`
///   or `MEDIA_OGG`. The texts `MDA_Title`,
///   `MDA_Artist`, `MDA_Album`, `MDA_AlbumArtist`, `MDA_Composer`,
///   `MDA_Genre` and `MDA_Comment` (each a `[*:0]const u8`, UTF-8) and the
///   numbers `MDA_Year`, `MDA_Track` and `MDA_Tracks` are the file's tags.
/// - `err`: where why it failed goes (MERR_*), or null.
///
/// RESULT:
/// The writer, or null - and `err` says why: MERR_OPEN without a place
/// for the bytes or when the file could not be made, MERR_UNKNOWN for a
/// kind of `MEDIA_UNKNOWN`, MERR_UNSUPPORTED when no module on this disk
/// writes the kind, MERR_NOMEMORY.
///
/// BEHAVIOR:
/// The kind's code is a module of its own in LIBS:codecs/, as for
/// reading: the first that says in its tag that it writes the kind, the
/// higher priority first - mp4.container writes MP4, mkv.container
/// Matroska and WebM, ogg.container Ogg Opus. Nothing is written yet: the
/// file's head is written once its tracks are known, with the first
/// packet or at `CloseMediaWriter`.
///
/// An MP4 is written in fragments - a fragment at each key picture, or
/// every two seconds of a file of sound - each its own index (`moof`)
/// and its packets (`mdat`), so a file cut off keeps every fragment
/// written before; the fragments' index for seeking (`mfra`) goes at its
/// end. A Matroska file's clusters start at each key picture too; its
/// cues and its length are written at the end, and where it can go back,
/// the sizes of its segment and its clusters and where the cues lie
/// (`MDA_WriteFunc` cannot: they are left not known, which a reader of a
/// recording takes). Matroska's DocType is "webm" for a file of VP8, VP9
/// or AV1 with Opus or Vorbis. A WebM is such a Matroska file, which
/// takes those codecs alone: `AddMediaTrack` refuses any other.
///
/// An Ogg Opus file (`.opus`, RFC 7845) holds one track of Opus - its
/// setup the dOps - in Ogg's pages: the OpusHead and the OpusTags,
/// which carry the file's tags, each on a page of its own, then the
/// packets, a page ending once it holds a second of them. Its pages'
/// granule positions count the sound's samples at 48 kHz, the pre-skip
/// among them, and the last page's leaves out what the last packet was
/// filled up with (its `padding_ns`) - or what lies past the track's
/// `length` - so the sound is held to the sample. audiocodec.library
/// reads it.
///
/// CONTEXT:
/// - Waits: yes, on the file.
/// - Interrupts: no.
/// - Locks: no spinlock may be held.
/// - Process: a process for a file (MDA_Name, MDA_FileHandle); a task will
///   do with MDA_WriteFunc.
///
/// OWNERSHIP:
/// The writer is the caller's, finished and freed with
/// `CloseMediaWriter`. A file made with MDA_Name is closed with it; a
/// handle given with MDA_FileHandle stays the program's, and must stay
/// open until then. The tags' texts are copied.
///
/// NOTES:
/// A file made for a writer that could not be opened is deleted again. A
/// writer takes 64 KiB for its buffer, and an MP4 writer holds a
/// fragment's packets - a key picture's interval of the film - until the
/// fragment is written.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `AddMediaTrack`, `WriteMediaPacket`, `CloseMediaWriter`, `OpenMedia`
///
/// EXAMPLES:
/// ```zig
/// var err: i32 = 0;
/// const copy = mb.OpenMediaWriter(&[_]utility.TagItem{
///     .{ .tag = media.MDA_Name, .data = @intFromPtr("RAM:trip.mkv") },
///     .{ .tag = media.MDA_Kind, .data = media.MEDIA_MKV },
///     .{ .tag = media.MDA_Title, .data = @intFromPtr("Trip") },
///     .{},
/// }, &err) orelse return;
/// ```
pub fn OpenMediaWriter(base: *MediaBase, tags: ?[*]const utility.TagItem, err: ?*i32) ?*media.MediaWriter {
    const sys = base.sys_base;
    const ub = base.utility_base;
    const dl = base.dos_base;
    const name: ?[*:0]const u8 = @ptrFromInt(ub.GetTagData(media.MDA_Name, 0, tags));
    const handle: ?*dos.FileHandle = @ptrFromInt(ub.GetTagData(media.MDA_FileHandle, 0, tags));
    const write_fn: ?media.WriteFn = @ptrFromInt(ub.GetTagData(media.MDA_WriteFunc, 0, tags));
    const write_data: ?*anyopaque = @ptrFromInt(ub.GetTagData(media.MDA_WriteData, 0, tags));
    const kind: u32 = @truncate(ub.GetTagData(media.MDA_Kind, media.MEDIA_MP4, tags));
    if (kind == media.MEDIA_UNKNOWN) return failed(err, media.MERR_UNKNOWN);

    // Cleared: every field of a writer starts at zero.
    const memory = sys.AllocVec(@sizeOf(Writer), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return failed(err, media.MERR_NOMEMORY);
    const writer: *Writer = @ptrCast(@alignCast(memory));
    writer.layout = sdk.mcontainer.MCONTAINER_LAYOUT;
    writer.base = .{ .sys_base = sys, .dos_base = dl, .utility_base = ub };
    writer.kind = kind;
    takeTags(base, writer, tags);
    writer.buffer = @ptrCast(sys.AllocVec(_writer.out_buffer, exec.MEMF_ANY) orelse {
        sys.FreeVec(memory);
        return failed(err, media.MERR_NOMEMORY);
    });
    writer.buffer_size = _writer.out_buffer;

    if (name) |path| {
        writer.file = dl.Open(path, dos.MODE_NEWFILE) orelse {
            _ = _writer.destroy(writer);
            return failed(err, media.MERR_OPEN);
        };
        writer.owns_file = true;
    } else if (handle) |given| {
        writer.file = given;
        const here = dl.Seek(given, 0, dos.OFFSET_CURRENT);
        if (here > 0) writer.origin = @intCast(here);
    } else if (write_fn) |write| {
        writer.write_fn = write;
        writer.write_data = write_data;
    } else {
        _ = _writer.destroy(writer);
        return failed(err, media.MERR_OPEN);
    }

    const result = openKind(base, writer);
    if (result != media.MERR_OK) {
        _ = _writer.destroy(writer);
        if (name) |path| _ = dl.DeleteFile(path);
        return failed(err, result);
    }
    if (err) |out| out.* = media.MERR_OK;
    return _writer.publicOf(writer);
}

/// The writer taken by the first module that writes its kind, the higher
/// priority first: MERR_UNSUPPORTED when no module on this disk writes
/// it, else the first refusal that was not plain MERR_UNSUPPORTED.
fn openKind(base: *MediaBase, writer: *Writer) i32 {
    const sys = base.sys_base;
    var at: u32 = 0;
    var why: i32 = media.MERR_UNSUPPORTED;
    while (_modules.nth(base, writer.kind, at, true)) |found| : (at += 1) {
        writer.module = sys.OpenLibrary(@ptrCast(&found.name), 1);
        const module = _writer.moduleOf(writer) orelse continue;
        const result = module.OpenContainerWriter(writer);
        if (result == media.MERR_OK) return media.MERR_OK;
        if (why == media.MERR_UNSUPPORTED) why = result;
        sys.CloseLibrary(module.lib());
        writer.module = null;
        writer.failed = media.MERR_OK;
    }
    return why;
}

/// The tags the file is to carry, the texts copied - cut where a
/// character starts.
fn takeTags(base: *MediaBase, writer: *Writer, tags: ?[*]const utility.TagItem) void {
    const kept = &writer.tags;
    var list = tags;
    while (base.utility_base.NextTagItem(&list)) |item| {
        const data = item.data;
        switch (item.tag) {
            media.MDA_Title => textOf(&kept.title, data),
            media.MDA_Artist => textOf(&kept.artist, data),
            media.MDA_Album => textOf(&kept.album, data),
            media.MDA_AlbumArtist => textOf(&kept.album_artist, data),
            media.MDA_Composer => textOf(&kept.composer, data),
            media.MDA_Genre => textOf(&kept.genre, data),
            media.MDA_Comment => textOf(&kept.comment, data),
            media.MDA_Year => kept.year = @truncate(data),
            media.MDA_Track => kept.track = @truncate(data),
            media.MDA_Tracks => kept.tracks = @truncate(data),
            else => {},
        }
    }
}

fn textOf(into: []u8, data: usize) void {
    if (data == 0) return;
    const text: [*:0]const u8 = @ptrFromInt(data);
    var length: usize = 0;
    while (text[length] != 0) length += 1;
    _file.copyName(into, text[0..length]);
}

fn failed(err: ?*i32, code: i32) ?*media.MediaWriter {
    if (err) |out| out.* = code;
    return null;
}
