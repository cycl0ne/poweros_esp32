// SPDX-License-Identifier: MIT
//! audiocodec.library's ROM tag, its init and its Expunge. Open and Close
//! are exec's standard ones: every opener shares the one base.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const ExecBase = sdk.interface.exec.ExecBase;
const _base = @import("audiocodec_base.zig");
const _modules = @import("modules/_modules.zig");
const AudioCodecBase = _base.AudioCodecBase;
const audiocodec_lvo = @import("audiocodec_lvo.zig");

pub const LIBRARY_NAME = sdk.audiocodec.AUDIOCODECNAME;
pub const LIBRARY_VERSION = 1;
pub const LIBRARY_REVISION = 22;
const BUILD_DATE = "12.12.2026";
pub const LIBRARY_VERSION_STRING =
    "\x00$VER: " ++ LIBRARY_NAME ++ " " ++
    std.fmt.comptimePrint("{d}.{d}", .{ LIBRARY_VERSION, LIBRARY_REVISION }) ++
    " (" ++ BUILD_DATE ++ ")\r\n";

/// The first revision of compression.library with Crc32Ogg.
const ogg_crc_revision = 3;

/// The base filled in, dos.library and utility.library opened. Without
/// them there is no library: null, and exec frees the base.
/// compression.library is opened after them when the disk has one that
/// checks an Ogg page (1.3): without it the library is made all the same,
/// and only an Ogg file is not read.
fn init(lib: *exec.Library, seg_list: ?*anyopaque, sys_base: *ExecBase) callconv(.c) ?*exec.Library {
    const base = _base.audioCodecBase(lib);
    const header = lib.*;
    const utility_lib = sys_base.OpenLibrary(sdk.interface.utility.NAME, 1) orelse return null;
    const dos_lib = sys_base.OpenLibrary(sdk.dos.DOSNAME, 0) orelse {
        sys_base.CloseLibrary(utility_lib);
        return null;
    };
    var compression_lib = sys_base.OpenLibrary(sdk.compression.COMPRESSIONNAME, 1);
    if (compression_lib) |opened| {
        if (opened.version == 1 and opened.revision < ogg_crc_revision) {
            sys_base.CloseLibrary(opened);
            compression_lib = null;
        }
    }
    base.* = .{
        .lib = header,
        .sys_base = sys_base,
        .seg_list = seg_list,
        .dos_base = @ptrCast(dos_lib),
        .utility_base = @ptrCast(utility_lib),
        .compression_base = @ptrCast(compression_lib),
    };
    lib.revision = LIBRARY_REVISION;
    return lib;
}

/// The library goes when nobody has it open: the libraries it opened
/// closed, the base freed, and the file it was loaded from handed back.
fn expunge(lib: *exec.Library) callconv(.c) ?*anyopaque {
    if (lib.open_cnt != 0) {
        lib.flags |= exec.LIBF_DELEXP;
        return null;
    }
    const base = _base.audioCodecBase(lib);
    const sys = base.sys_base;
    const seg_list = base.seg_list;
    // The table of the modules on the disk, if one was ever read.
    _modules.forget(base);
    sys.CloseLibrary(@ptrCast(@alignCast(base.dos_base)));
    sys.CloseLibrary(@ptrCast(@alignCast(base.utility_base)));
    if (base.compression_base) |opened| sys.CloseLibrary(opened.lib());
    sys.DetachLibrary(lib);
    const start: *anyopaque = @ptrFromInt(@intFromPtr(lib) - lib.neg_size);
    sys.FreeMem(start, @as(usize, lib.neg_size) + lib.pos_size);
    return seg_list;
}

pub const expungeVector = expunge;

const init_table = exec.InitTable{
    .data_size = @sizeOf(AudioCodecBase),
    .vectors = &audiocodec_lvo.vectors,
    .vector_count = audiocodec_lvo.vectors.len,
    .init = &init,
};

/// AUTOINIT: the library is on the disk, in LIBS:, and is made when
/// something opens it - ramlib loads the file and hands this tag to
/// InitResident. In `.resident`, which program.ld KEEPs.
pub export const audiocodec_library_tag: exec.Resident linksection(".resident") = .{
    .match_tag = &audiocodec_library_tag,
    .flags = exec.RTF_AUTOINIT,
    .version = LIBRARY_VERSION,
    .type = .library,
    .pri = 0,
    .name = LIBRARY_NAME,
    .id_string = LIBRARY_VERSION_STRING[1..], // past the NUL: a C string
    .init = &init_table,
};
