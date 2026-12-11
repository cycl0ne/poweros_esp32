// SPDX-License-Identifier: MIT
//! A stream: where its bytes come from, the bytes read ahead of the
//! decoder, what it is, and its kind's own state.
//!
//! **The source** is a file the stream opened, one the program has open,
//! the program's bytes in memory (SINCE 1.19), or the program's read
//! function. A file and bytes in memory can seek, and their streams do; a
//! read function's is read once, front to back. Bytes in memory are read
//! as a file is, from where `in` ends (`position` + `stop`): copied out of
//! the program's block into the read-ahead, so a kind's code never knows
//! which it has.
//!
//! **Read ahead**: `in` holds the next bytes, `start` to `stop`, and
//! `position` is where `in[0]` lies in the source. A kind takes bytes from
//! the front (`consume`) and `fill` moves what is left to the front and
//! reads behind it until the buffer is full or the source ends - so an MP3
//! frame is always whole in it, and the next one's header with it.
//!
//! **The end of a file** may be tags rather than sound - ID3v1, APE - and
//! a decoder that read them as sound would lose the frame before them:
//! the frame's length is only believed when the next frame's header
//! agrees. So a file's tail is looked at first (`scanTail`), and reading
//! stops where the tags begin (`end`). An ID3v1 tag's names are kept, for
//! a file whose own tags at the front say nothing.
//!
//! **The tags** are kept at full length in `tags`: ID3v1's first, then
//! what ID3v2, a WAV's INFO list or Vorbis comments say over them. The
//! info's names are cut from them once the kind's header is read
//! (`nameInfo`). A picture is kept only when the program asked for it, in
//! a block of its own. The next link of a chained Ogg stream brings tags
//! of its own (`clearTags`): the texts are written again where they are,
//! the chapters into the same block, and the picture handed out before
//! stays until the link after, for a program that still reads it.
//!
//! **A container** - an MP4, a Matroska file - is read through
//! media.library (`_media.zig`): the stream then holds the file and the
//! track, and its kind's code decodes the track's packets.
//!
//! **A kind's code** is a module (sdk/libs/audiocodec/acodec.zig): this
//! file is compiled into the library and into each of them, and the
//! stream's layout is the SDK's. Its state is memory of its own (`state`).
//!
//! The stream is one allocation, cleared: every field's starting value is
//! zero, so nothing large is ever built on a stack. A FLAC's blocks and an
//! Ogg Vorbis stream's setup are memory of their own, given back with it.

const sdk = @import("sdk");
const exec = sdk.exec;
const utf8 = sdk.utility.utf8;
const dos = sdk.dos;
const ac = sdk.audiocodec;
const acodec = sdk.acodec;
const AudioCodecBase = @import("../audiocodec_base.zig").AudioCodecBase;
const _modules = @import("../modules/_modules.zig");
const ACodecBase = sdk.interface.acodec.ACodecBase;
const mp3 = @import("../mp3/_mp3.zig");
const _media = @import("_media.zig");

/// How many bytes are read ahead: enough to find an MP3's first frame -
/// it has to agree with the frames after it - and a WAV's header. The
/// SDK says it to programs, which keep that much ready for a read
/// function.
pub const input_bytes = ac.AUDIO_READ_AHEAD;

/// The longest a name is kept, and a comment; a frame's text read whole,
/// at most.
pub const name_bytes = acodec.ACODEC_NAME_BYTES;
pub const comment_bytes = acodec.ACODEC_COMMENT_BYTES;
pub const frame_text_bytes = acodec.ACODEC_FRAME_TEXT_BYTES;

/// A stream and its tags, as the library and its module share them.
pub const Tags = acodec.ACodecTags;
pub const Stream = acodec.ACodecStream;

/// The stream given back: the file it opened closed, its memory freed.
pub fn destroy(stream: *Stream) void {
    const base = stream.base;
    if (moduleOf(stream)) |module| module.CloseACodec(stream);
    _media.free(stream);
    if (stream.owns_file) {
        if (stream.file) |file| _ = base.dos_base.Close(file);
    }
    if (stream.tags.picture_block) |block| base.sys_base.FreeVec(block);
    if (stream.tags.spent_picture) |block| base.sys_base.FreeVec(block);
    if (stream.tags.chapters) |list| base.sys_base.FreeVec(list);
    if (moduleOf(stream)) |module| base.sys_base.CloseLibrary(module.lib());
    base.sys_base.FreeVec(stream);
}

/// The stream's module, as its calls are made.
pub fn moduleOf(stream: *Stream) ?*ACodecBase {
    return @ptrCast(stream.module);
}

/// The module of `codec` opened for the stream, unless it has one: null
/// when no module on the disk decodes it.
///
/// Which module that is comes from the modules' own tags
/// (`modules/_modules.zig`), in the order they are tried; the first that
/// opens is the stream's. A module that opens and then refuses the stream
/// is the caller's to answer for - `dropModule` lets it go and
/// `openNextModule` gives the stream the next.
pub fn openModule(base: *AudioCodecBase, stream: *Stream, codec: u32) ?*ACodecBase {
    if (moduleOf(stream)) |module| return module;
    var tried: u32 = 0;
    return openNextModule(base, stream, codec, &tried);
}

/// The next module for `codec` opened for the stream, which must have
/// none: `tried` is how many have been passed over, and is left past the
/// one opened, so calling again gives the one after it. Null when there is
/// no further module.
pub fn openNextModule(base: *AudioCodecBase, stream: *Stream, codec: u32, tried: *u32) ?*ACodecBase {
    const sys = base.sys_base;
    while (_modules.nth(base, codec, tried.*)) |found| : (tried.* += 1) {
        if (sys.OpenLibrary(@ptrCast(&found.name), 1)) |module| {
            tried.* += 1;
            stream.module = module;
            return moduleOf(stream);
        }
    }
    return null;
}

/// The module let go after it refused the stream, so the next can be
/// given it: what the module made handed back (`CloseACodec` frees its
/// state), the module closed, and the stream as it was handed to it - the
/// tags it read dropped, the samples it decoded forgotten, its info put
/// back to `info`. The bytes are the caller's to wind back (`seekSource`).
pub fn dropModule(base: *AudioCodecBase, stream: *Stream, info: ac.AudioStreamInfo) void {
    const module = moduleOf(stream) orelse return;
    module.CloseACodec(stream);
    base.sys_base.CloseLibrary(module.lib());
    stream.module = null;
    clearTags(stream);
    stream.pcm_start = 0;
    stream.pcm_stop = 0;
    stream.info = info;
}

/// The kind's state, cleared, in memory of its own: made once, and given
/// back at CloseACodec. Null when there is no memory for it.
pub fn stateOf(stream: *Stream, comptime T: type) ?*T {
    const made = stream.state orelse stream.base.sys_base.AllocVec(@sizeOf(T), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return null;
    stream.state = made;
    return @ptrCast(@alignCast(made));
}

/// The tags emptied for the next link of a chain, which brings its own:
/// the texts and numbers cleared, no chapters - their block kept for the
/// link's - and no picture. The one handed out is kept until the next
/// link, a program may still be reading it; the one before it is given
/// back.
pub fn clearTags(stream: *Stream) void {
    const tags = &stream.tags;
    if (tags.spent_picture) |block| stream.base.sys_base.FreeVec(block);
    tags.spent_picture = tags.picture_block;
    tags.picture_block = null;
    const texts = [_][]u8{ &tags.title, &tags.artist, &tags.album, &tags.album_artist, &tags.composer, &tags.genre, &tags.comment };
    for (texts) |text| @memset(text, 0);
    tags.plain_comment = false;
    tags.year = 0;
    tags.track = 0;
    tags.tracks = 0;
    tags.chapter_count = 0;
}

pub fn streamOf(public: *ac.AudioStream) *Stream {
    return @ptrCast(@alignCast(public));
}

pub fn publicOf(stream: *Stream) *ac.AudioStream {
    return @ptrCast(stream);
}

/// Up to `into.len` bytes from the source, which is at `at` - a file's
/// own place, the offset into bytes in memory: how many, 0 at the end,
/// below 0 when it fails.
fn readSource(stream: *Stream, at: u64, into: []u8) isize {
    if (stream.memory) |bytes| {
        if (at >= stream.memory_size) return 0;
        const count: usize = @intCast(@min(@as(u64, into.len), stream.memory_size - at));
        @memcpy(into[0..count], bytes[@intCast(at)..][0..count]);
        return @intCast(count);
    }
    if (stream.file) |file| {
        return stream.base.dos_base.Read(file, into.ptr, @intCast(into.len));
    }
    const read = stream.read_fn orelse return -1;
    return read(stream.read_data, into.ptr, @intCast(into.len));
}

/// Whether the source can be read anywhere: a file, or bytes in memory
/// (SINCE 1.19). A read function's is read once, front to back.
pub fn seekable(stream: *const Stream) bool {
    return stream.file != null or stream.memory != null;
}

/// What is left moved to the front, and the buffer filled behind it until
/// it is full or the source ends.
pub fn fill(stream: *Stream) void {
    if (stream.start != 0) {
        const left = stream.stop - stream.start;
        @memmove(stream.in[0..left], stream.in[stream.start..stream.stop]);
        stream.position += stream.start;
        stream.stop = left;
        stream.start = 0;
    }
    while (stream.stop < stream.in.len and !stream.eof) {
        var want: usize = stream.in.len - stream.stop;
        if (stream.has_end) {
            const at = stream.position + stream.stop;
            if (at >= stream.end) {
                stream.eof = true;
                break;
            }
            want = @intCast(@min(@as(u64, want), stream.end - at));
        }
        const got = readSource(stream, stream.position + stream.stop, stream.in[stream.stop..][0..want]);
        if (got < 0) {
            stream.failed = true;
            stream.eof = true;
            break;
        }
        if (got == 0) {
            stream.eof = true;
            break;
        }
        stream.stop += @intCast(got);
    }
}

/// The bytes read ahead.
pub fn available(stream: *Stream) []const u8 {
    return stream.in[stream.start..stream.stop];
}

pub fn consume(stream: *Stream, count: usize) void {
    stream.start += @min(count, stream.stop - stream.start);
}

/// Where the next byte comes from in the source.
pub fn tell(stream: *Stream) u64 {
    return stream.position + stream.start;
}

/// The source moved to `offset` - a file's, or bytes in memory - and what
/// was read ahead dropped. False for a source that cannot seek.
pub fn seekSource(stream: *Stream, offset: u64) bool {
    if (stream.memory != null) {
        if (offset > stream.memory_size) return false;
    } else {
        const file = stream.file orelse return false;
        if (offset > 0x7fff_ffff) return false;
        if (stream.base.dos_base.Seek(file, @intCast(offset), dos.OFFSET_BEGINNING) < 0) return false;
    }
    stream.position = offset;
    stream.start = 0;
    stream.stop = 0;
    stream.eof = false;
    stream.failed = false;
    return true;
}

/// `count` bytes passed over: out of the buffer, then by seeking a file
/// or bytes in memory, or reading through the rest.
pub fn skip(stream: *Stream, count: u64) void {
    const here: u64 = stream.stop - stream.start;
    if (count <= here) {
        consume(stream, @intCast(count));
        return;
    }
    const target = tell(stream) + count;
    if (seekable(stream) and seekSource(stream, target)) return;
    var left = count - here;
    stream.start = stream.stop;
    while (left > 0 and !stream.eof) {
        fill(stream);
        const now: u64 = stream.stop - stream.start;
        if (now == 0) break;
        const taken = @min(now, left);
        consume(stream, @intCast(taken));
        left -= taken;
    }
}

/// A file's tail looked at before anything is read: an ID3v1 tag in its
/// last 128 bytes, an APE tag before it or at the very end - reading
/// stops where they begin. The ID3v1 tag's names go into the info, for
/// tags at the front to replace. The file is left at its start. Bytes in
/// memory (SINCE 1.19) are looked at the same way.
pub fn scanTail(stream: *Stream) void {
    var end: u64 = 0;
    if (stream.memory != null) {
        end = stream.memory_size;
    } else {
        const file = stream.file orelse return;
        var fib: dos.FileInfoBlock = .{};
        if (!stream.base.dos_base.ExamineFH(file, &fib)) return;
        if (fib.size > 0x7fff_ffff) return;
        end = fib.size;
    }

    var tail: [128]u8 = undefined;
    if (end >= 128 and readAt(stream, end - 128, &tail)) {
        if (tail[0] == 'T' and tail[1] == 'A' and tail[2] == 'G') {
            mp3.id3v1(&tail, &stream.tags);
            end -= 128;
        }
    }
    // An APE tag's footer: "APETAGEX", its version, its size (footer
    // included, header not), its count and its flags; a header before it
    // when bit 31 of the flags says so.
    var footer: [32]u8 = undefined;
    if (end >= 32 and readAt(stream, end - 32, &footer)) {
        if (same(footer[0..8], "APETAGEX")) {
            const size = le32(footer[12..16]);
            const flags = le32(footer[20..24]);
            const whole: u64 = @as(u64, size) + (if (flags & 0x8000_0000 != 0) @as(u64, 32) else 0);
            if (whole <= end) end -= whole;
        }
    }
    stream.end = end;
    stream.has_end = true;
    _ = seekSource(stream, 0);
}

/// `into.len` bytes from `offset` of the stream's file or bytes in
/// memory, whole or not at all.
fn readAt(stream: *Stream, offset: u64, into: []u8) bool {
    if (stream.memory) |bytes| {
        if (offset > stream.memory_size or stream.memory_size - offset < into.len) return false;
        @memcpy(into, bytes[@intCast(offset)..][0..into.len]);
        return true;
    }
    const file = stream.file orelse return false;
    const dl = stream.base.dos_base;
    if (offset > 0x7fff_ffff) return false;
    if (dl.Seek(file, @intCast(offset), dos.OFFSET_BEGINNING) < 0) return false;
    return dl.Read(file, into.ptr, @intCast(into.len)) == @as(isize, @intCast(into.len));
}

pub fn same(bytes: []const u8, comptime word: []const u8) bool {
    if (bytes.len < word.len) return false;
    for (word, 0..) |char, i| {
        if (bytes[i] != char) return false;
    }
    return true;
}

pub fn le32(bytes: []const u8) u32 {
    return @as(u32, bytes[0]) | @as(u32, bytes[1]) << 8 | @as(u32, bytes[2]) << 16 | @as(u32, bytes[3]) << 24;
}

pub fn le16(bytes: []const u8) u16 {
    return @as(u16, bytes[0]) | @as(u16, bytes[1]) << 8;
}

/// A NUL-terminated copy of `text`, UTF-8, into a name, cut at its first
/// NUL or where a character no longer fits, trailing blanks dropped.
pub fn copyName(into: []u8, text: []const u8) void {
    endName(into, utf8.copyCut(upToNul(text), into[0 .. into.len - 1]));
}

/// The same for text that does not say what it is written in - an ID3v1
/// tag, a WAV file's names: UTF-8 when the whole of it is, else read as
/// Latin-1.
pub fn copyForeign(into: []u8, text: []const u8) void {
    endName(into, utf8.fromForeign(upToNul(text), into[0 .. into.len - 1]));
}

fn endName(into: []u8, written: usize) void {
    var length = written;
    while (length > 0 and into[length - 1] == ' ') length -= 1;
    into[length] = 0;
}

/// The info's title, artist and album cut from the tags: once the kind's
/// header is read, and the tags say all they will.
pub fn nameInfo(stream: *Stream) void {
    copyName(&stream.info.title, &stream.tags.title);
    copyName(&stream.info.artist, &stream.tags.artist);
    copyName(&stream.info.album, &stream.tags.album);
}

/// A year's first four digits, 0 when there are none: "2004",
/// "2004-05-12".
pub fn yearOf(text: []const u8) u32 {
    var year: u32 = 0;
    var digits: usize = 0;
    for (text) |char| {
        if (char < '0' or char > '9' or digits == 4) break;
        year = year * 10 + (char - '0');
        digits += 1;
    }
    return if (digits == 4) year else 0;
}

/// A track's number and the album's count of them: "3", "3/12".
pub fn trackOf(text: []const u8, track: *u32, tracks: *u32) void {
    var number: u32 = 0;
    var at: usize = 0;
    while (at < text.len and text[at] >= '0' and text[at] <= '9') : (at += 1) number = number *| 10 +| (text[at] - '0');
    track.* = number;
    tracks.* = 0;
    if (at < text.len and text[at] == '/') {
        at += 1;
        var count: u32 = 0;
        while (at < text.len and text[at] >= '0' and text[at] <= '9') : (at += 1) count = count *| 10 +| (text[at] - '0');
        tracks.* = count;
    }
}

/// A string's bytes up to its NUL: a name in a buffer, or a C string.
pub fn upToNul(text: anytype) []const u8 {
    const T = @TypeOf(text);
    if (T == [*:0]const u8) {
        var length: usize = 0;
        while (text[length] != 0) length += 1;
        return text[0..length];
    }
    var length: usize = 0;
    while (length < text.len and text[length] != 0) length += 1;
    return text[0..length];
}
