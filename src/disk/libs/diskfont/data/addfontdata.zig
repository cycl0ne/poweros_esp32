// SPDX-License-Identifier: MIT
//! AddFontData: a font from memory, added for `DFA_FontData` to name.

const sdk = @import("sdk");
const diskfont = sdk.diskfont;
const truetype = sdk.truetype;
const utility = sdk.utility;
const _base = @import("../diskfont_base.zig");
const DiskfontBase = _base.DiskfontBase;
const _font = @import("../font/_font.zig");
const _data = @import("_data.zig");

/// A font from memory, added for `DFA_FontData` to name in place of a
/// family's files.
///
/// SYNOPSIS:
/// ```zig
/// fn AddFontData(dfb: *DiskfontBase, data: [*]const u8, length: u32, tags: ?[*]const utility.TagItem) ?*diskfont.FontData
/// ```
///
/// SINCE: 1.19. LVO -64.
///
/// INPUTS:
/// - `data` - the font's file as it came: TrueType, OpenType (`OTTO`),
///   a collection (`ttcf`), WOFF or WOFF2.
/// - `length` - its length in bytes.
/// - `tags` - none are read yet; null.
///
/// RESULT:
/// The font, for `DFA_FontData` in the tags of `OpenDiskFont` and
/// `OpenOutlineFontTagList`; null for bytes of none of the five kinds,
/// a file that is not sound or whose first font truetype.library does
/// not open, one that unpacks past 64 MiB, or without the memory or the
/// libraries it takes.
///
/// BEHAVIOR:
/// The library keeps a copy of the file, in memory of the system's: a
/// TrueType or OpenType file and a collection as they are; a WOFF file
/// with each table unpacked by zlib where it was packed; a WOFF2 file's
/// stream unpacked by Brotli and its transformed tables written out
/// again - the glyphs of a transformed `glyf` as TrueType glyphs with
/// `loca` made for them, a transformed `hmtx` with the side bearings it
/// left out read from the glyphs' boxes -, a collection of WOFF2 as a
/// collection. compression.library unpacks them (1.2 for Brotli),
/// opened with the first such font and kept. A file's metadata and its
/// private block are not read. The first font of the file is opened
/// once, to know it is one; a collection is taken as its first font.
///
/// A font named by `DFA_FontData` is the one face there is: no family
/// is read, and the face is the font moved on its axes to the weight and
/// width asked, as a family's face is. The sizes and the outlines made
/// of it read the copy in place.
///
/// CONTEXT:
/// - Waits: yes: for another task loading a font, and while
///   truetype.library and compression.library are loaded the first
///   time.
/// - Interrupts: no.
/// - Locks: no spinlock may be held.
/// - Process: a Process, the first time, for the libraries; a Task will
///   do after.
///
/// OWNERSHIP:
/// `data` is the caller's again when the call returns. The font is the
/// library's; the caller gives it back with `RemFontData`, once and only
/// once.
///
/// NOTES:
/// Of what was removed, what nobody holds is freed at each call.
///
/// BUGS:
/// A font of a collection other than the first cannot be named. On a
/// machine of 32 bits compression.library has no Brotli (it keeps the
/// dictionary on 64 bits only), and a WOFF2 font is not added.
///
/// SEE ALSO:
/// `RemFontData`, `OpenDiskFont`, `OpenOutlineFontTagList`
///
/// EXAMPLES:
/// ```zig
/// const font = dfb.AddFontData(bytes.ptr, @intCast(bytes.len), null) orelse return error.NotAFont;
/// defer dfb.RemFontData(font);
/// const tags = [_]utility.TagItem{
///     .{ .tag = diskfont.DFA_FontData, .data = @intFromPtr(font) },
///     .{ .tag = diskfont.DFA_Em, .data = 16 * 64 },
///     .{ .tag = utility.TAG_DONE, .data = 0 },
/// };
/// const size = dfb.OpenDiskFont(&.{ .name = "Page Sans", .y_size = 16, .tags = &tags }) orelse return;
/// defer gb.CloseFont(size);
/// ```
pub fn AddFontData(dfb: *DiskfontBase, data: [*]const u8, length: u32, tags: ?[*]const utility.TagItem) ?*diskfont.FontData {
    _ = tags;
    const sys = dfb.sys_base;
    sys.ObtainSemaphore(&dfb.load_lock);
    defer sys.ReleaseSemaphore(&dfb.load_lock);
    _data.sweep(dfb);
    const tb = _font.trueType(dfb) orelse return null;
    const bytes = _data.unpack(dfb, data[0..length]) orelse return null;
    // A font truetype.library opens.
    const outline = tb.OpenOutline(bytes.ptr, @intCast(bytes.len), null) orelse {
        sys.FreeVec(bytes.ptr);
        return null;
    };
    tb.CloseOutline(outline);
    const memory = sys.AllocVec(@sizeOf(_data.FontDataRecord), sdk.exec.MEMF_ANY | sdk.exec.MEMF_SYSTEM) orelse {
        sys.FreeVec(bytes.ptr);
        return null;
    };
    const record: *_data.FontDataRecord = @ptrCast(@alignCast(memory));
    record.* = .{ .bytes = bytes.ptr, .size = @intCast(bytes.len) };
    sys.AddTail(&dfb.datas, &record.link);
    return @ptrCast(record);
}
