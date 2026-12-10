// SPDX-License-Identifier: MIT
//! html.library's ROM tag, its init and its Expunge. Open and Close are
//! exec's standard ones: every opener shares the one base.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const html = sdk.html;
const ExecBase = sdk.interface.exec.ExecBase;
const _base = @import("html_base.zig");
const HTMLBase = _base.HTMLBase;
const html_lvo = @import("html_lvo.zig");

pub const LIBRARY_NAME = html.HTMLNAME;
pub const LIBRARY_VERSION = 1;
/// 52: shadow trees from markup laid out, each in place of its host's
/// children with its slots filled (the flat tree), styled by its own
/// sheets (css.library 1.25's `CSSA_Tree`); counters, the states'
/// chains, Tab, hits and marked text along the flat tree. Lines break
/// where unicode.library 1.9 breaks them as Chrome does, and a line may
/// break between a wrapping box's space and white space kept in a box
/// that does not wrap, as Blink ends the run of spaces at the box.
pub const LIBRARY_REVISION = 52;
const BUILD_DATE = "10.12.2026";
pub const LIBRARY_VERSION_STRING =
    "\x00$VER: " ++ LIBRARY_NAME ++ " " ++
    std.fmt.comptimePrint("{d}.{d}", .{ LIBRARY_VERSION, LIBRARY_REVISION }) ++
    " (" ++ BUILD_DATE ++ ")\r\n";

/// The base filled in.
fn init(lib: *exec.Library, seg_list: ?*anyopaque, sys_base: *ExecBase) callconv(.c) ?*exec.Library {
    const base = _base.htmlBase(lib);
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
    const base = _base.htmlBase(lib);
    const sys = base.sys_base;
    const seg_list = base.seg_list;
    sys.DetachLibrary(lib);
    const start: *anyopaque = @ptrFromInt(@intFromPtr(lib) - lib.neg_size);
    sys.FreeMem(start, @as(usize, lib.neg_size) + lib.pos_size);
    return seg_list;
}

pub const expungeVector = expunge;

const init_table = exec.InitTable{
    .data_size = @sizeOf(HTMLBase),
    .vectors = &html_lvo.vectors,
    .vector_count = html_lvo.vectors.len,
    .init = &init,
};

/// AUTOINIT: the library is in LIBS:, and is made when it is first
/// opened - ramlib loads the file and hands this tag to InitResident. In
/// `.resident`, which program.ld KEEPs.
pub export const html_library_tag: exec.Resident linksection(".resident") = .{
    .match_tag = &html_library_tag,
    .flags = exec.RTF_AUTOINIT,
    .version = LIBRARY_VERSION,
    .type = .library,
    .pri = 0,
    .name = LIBRARY_NAME,
    .id_string = LIBRARY_VERSION_STRING[1..], // past the NUL: a C string
    .init = &init_table,
};
