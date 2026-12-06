// SPDX-License-Identifier: MIT
//! The fonts added from memory (since 1.19): what `AddFontData` made of
//! a program's bytes - a page's `@font-face` - and `DFA_FontData` names
//! in place of a family's files.
//!
//! **A record holds the font's file**, unpacked where it came as WOFF
//! or WOFF2, in memory of the system's: its outlines read it in place,
//! as they read a file from `FONTS:` (`outline/_outline.zig`, whose
//! records of it say so). The record is on the library's list from
//! `AddFontData` to `RemFontData`, and a handle is looked for there
//! before it is used: one the list does not have, or has as removed,
//! opens nothing.
//!
//! **Removed, it goes with the last font of it.** `RemFontData` marks
//! it, and frees at once every size of it and every outline nobody
//! holds; what is still held keeps the bytes until it goes - closed and
//! then freed when memory runs short, or at the next `AddFontData` or
//! `RemFontData`, which free what nobody holds of every removed record
//! again. A handle's memory is not given back while anything made of it
//! is, so no record that names it can be taken for another's.

const sdk = @import("sdk");
const exec = sdk.exec;
const diskfont = sdk.diskfont;
const _base = @import("../diskfont_base.zig");
const DiskfontBase = _base.DiskfontBase;
const _font = @import("../font/_font.zig");
const _outline = @import("../outline/_outline.zig");
const _woff = @import("_woff.zig");
const _woff2 = @import("_woff2.zig");

pub const FontDataRecord = extern struct {
    link: exec.Node = .{},
    /// The font file, the library's, of `size` bytes.
    bytes: [*]u8,
    size: u32,
    /// Whether `RemFontData` was called: it goes with the last of it.
    removed: bool = false,
};

/// The record `handle` is, if the library has it and it was not
/// removed. The caller holds the load lock.
pub fn find(dfb: *DiskfontBase, handle: ?*const anyopaque) ?*FontDataRecord {
    const wanted = handle orelse return null;
    var at = dfb.datas.first();
    while (at) |node| : (at = node.next()) {
        const record: *FontDataRecord = @fieldParentPtr("link", node);
        if (@as(*const anyopaque, record) == wanted) return if (record.removed) null else record;
    }
    return null;
}

/// The font file of `data`: TrueType or OpenType as it is, a collection
/// as it is, WOFF and WOFF2 unpacked; in memory of the system's the
/// caller frees with FreeVec. Null for bytes of none of these, a file
/// that is not sound or unpacks past `_font.max_outline_file`, or
/// without memory or compression.library.
pub fn unpack(dfb: *DiskfontBase, data: []const u8) ?[]u8 {
    const sys = dfb.sys_base;
    const flags = exec.MEMF_ANY | exec.MEMF_SYSTEM;
    const most: u32 = _font.max_outline_file;
    if (data.len < 12 or data.len > most) return null;
    const mark = @as(u32, data[0]) << 24 | @as(u32, data[1]) << 16 | @as(u32, data[2]) << 8 | data[3];
    switch (mark) {
        _woff.signature => return _woff.unpack(sys, compressionOf(dfb) orelse return null, data, flags, most),
        _woff2.signature => return _woff2.unpack(sys, compressionOf(dfb) orelse return null, data, flags, most),
        // TrueType, 'true', 'OTTO', a collection.
        0x0001_0000, 0x7472_7565, 0x4F54_544F, 0x7474_6366 => {
            const memory = sys.AllocVec(@intCast(data.len), flags) orelse return null;
            const bytes: [*]u8 = @ptrCast(memory);
            @memcpy(bytes[0..data.len], data);
            return bytes[0..data.len];
        },
        else => return null,
    }
}

/// compression.library, opened the first time a font is unpacked and
/// kept until expunge; null if it cannot be opened. One before 1.2 has
/// no Brotli, and refuses a WOFF2 file's stream.
fn compressionOf(dfb: *DiskfontBase) ?*sdk.interface.compression.CompressionBase {
    if (dfb.compression_base) |cb| return cb;
    const lib = dfb.sys_base.OpenLibrary(sdk.compression.COMPRESSIONNAME, 1) orelse return null;
    dfb.compression_base = @ptrCast(lib);
    return dfb.compression_base;
}

/// What nobody holds of every removed record freed: its sizes, its
/// outlines, and the record itself once no outline reads it. The caller
/// holds the load lock.
pub fn sweep(dfb: *DiskfontBase) void {
    var at = dfb.datas.first();
    while (at) |node| {
        at = node.next();
        const record: *FontDataRecord = @fieldParentPtr("link", node);
        if (!record.removed) continue;
        _font.freeOf(dfb, record);
        _outline.freeOf(dfb, record);
        released(dfb, record);
    }
}

/// `record` freed if it was removed and no outline reads it any more:
/// what an outline of it calls as it goes. The caller holds the load
/// lock.
pub fn released(dfb: *DiskfontBase, record: *FontDataRecord) void {
    if (!record.removed or _outline.dataHeld(dfb, record)) return;
    dfb.sys_base.Remove(&record.link);
    dfb.sys_base.FreeVec(record.bytes);
    dfb.sys_base.FreeVec(record);
}

/// Every record freed, removed or not: the library goes, and nothing of
/// any of them is left. The caller holds the load lock.
pub fn freeAll(dfb: *DiskfontBase) void {
    while (dfb.datas.first()) |node| {
        const record: *FontDataRecord = @fieldParentPtr("link", node);
        dfb.sys_base.Remove(&record.link);
        dfb.sys_base.FreeVec(record.bytes);
        dfb.sys_base.FreeVec(record);
    }
}
