// SPDX-License-Identifier: MIT
//! json.library's ROM tag, its init and its Expunge. Open and Close are
//! exec's standard ones: every opener shares the one base. The init
//! opens numeral.library, which the numbers are read and written with
//! (`numeral`, numeral's `numbers.zig`; since 1.1), and the Expunge
//! closes it.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const json = sdk.json;
const ExecBase = sdk.interface.exec.ExecBase;
const _base = @import("json_base.zig");
const JSONBase = _base.JSONBase;
const json_lvo = @import("json_lvo.zig");
const numeral = @import("numeral");

pub const LIBRARY_NAME = json.JSONNAME;
pub const LIBRARY_VERSION = 1;
// 0: JSON read into a tree, looked through, built, changed and written.
// 1: numbers read and written by numeral.library: each read to the
//    nearest double as before, written in the fewest digits that read
//    back - at a power of two now those above it where the ones below
//    are too far (5.960464477539063e-8 for 2^-24, not
//    5.9604644775390625e-8), as JavaScript writes them; no memory asked
//    for a number, so FormatJSON and WriteJSONFile no longer fail for
//    want of it.
pub const LIBRARY_REVISION = 1;
const BUILD_DATE = "10.12.2026";
pub const LIBRARY_VERSION_STRING =
    "\x00$VER: " ++ LIBRARY_NAME ++ " " ++
    std.fmt.comptimePrint("{d}.{d}", .{ LIBRARY_VERSION, LIBRARY_REVISION }) ++
    " (" ++ BUILD_DATE ++ ")\r\n";

/// The base filled in.
fn init(lib: *exec.Library, seg_list: ?*anyopaque, sys_base: *ExecBase) callconv(.c) ?*exec.Library {
    const base = _base.jsonBase(lib);
    if (numeral.through_library) numeral.base = @ptrCast(sys_base.OpenLibrary(sdk.numeral.NUMERALNAME, 1) orelse return null);
    const header = lib.*;
    base.* = .{ .lib = header, .sys_base = sys_base, .seg_list = seg_list };
    lib.revision = LIBRARY_REVISION;
    return lib;
}

/// The library goes when nobody has it open: the base freed, and the
/// file it was loaded from handed back.
fn expunge(lib: *exec.Library) callconv(.c) ?*anyopaque {
    if (lib.open_cnt != 0) {
        lib.flags |= exec.LIBF_DELEXP;
        return null;
    }
    const base = _base.jsonBase(lib);
    const sys = base.sys_base;
    const seg_list = base.seg_list;
    if (numeral.base) |nb| sys.CloseLibrary(nb.lib());
    numeral.base = null;
    sys.DetachLibrary(lib);
    const start: *anyopaque = @ptrFromInt(@intFromPtr(lib) - lib.neg_size);
    sys.FreeMem(start, @as(usize, lib.neg_size) + lib.pos_size);
    return seg_list;
}

pub const expungeVector = expunge;

const init_table = exec.InitTable{
    .data_size = @sizeOf(JSONBase),
    .vectors = &json_lvo.vectors,
    .vector_count = json_lvo.vectors.len,
    .init = &init,
};

/// AUTOINIT: the library is in LIBS:, and is made when it is first
/// opened - ramlib loads the file and hands this tag to InitResident. In
/// `.resident`, which program.ld KEEPs.
pub export const json_library_tag: exec.Resident linksection(".resident") = .{
    .match_tag = &json_library_tag,
    .flags = exec.RTF_AUTOINIT,
    .version = LIBRARY_VERSION,
    .type = .library,
    .pri = 0,
    .name = LIBRARY_NAME,
    .id_string = LIBRARY_VERSION_STRING[1..], // past the NUL: a C string
    .init = &init_table,
};
