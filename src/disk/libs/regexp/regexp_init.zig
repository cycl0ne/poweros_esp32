// SPDX-License-Identifier: MIT
//! regexp.library's ROM tag, its init and its Expunge. Open and Close are
//! exec's standard ones: every opener shares the one base. The init
//! opens unicode.library, which the base keeps until the expunge.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const regexp = sdk.regexp;
const unicode = sdk.unicode;
const ExecBase = sdk.interface.exec.ExecBase;
const _base = @import("regexp_base.zig");
const RegExpBase = _base.RegExpBase;
const regexp_lvo = @import("regexp_lvo.zig");

pub const LIBRARY_NAME = regexp.REGEXPNAME;
pub const LIBRARY_VERSION = 1;
// 0: patterns compiled - CompileRegExp, FreeRegExp, CountRegExpGroups,
//    GetRegExpGroupName and Fault.
// 1: patterns matched - MatchRegExp, FindRegExpGroup.
// 2: matches replaced - SubstituteRegExp, ReplaceRegExp, EscapeRegExp.
// 3: the parser leaves 4 KiB of the stack below its levels, not 8.
pub const LIBRARY_REVISION = 3;
const BUILD_DATE = "09.12.2026";
pub const LIBRARY_VERSION_STRING =
    "\x00$VER: " ++ LIBRARY_NAME ++ " " ++
    std.fmt.comptimePrint("{d}.{d}", .{ LIBRARY_VERSION, LIBRARY_REVISION }) ++
    " (" ++ BUILD_DATE ++ ")\r\n";

/// The base filled in, unicode.library opened; no library without it.
fn init(lib: *exec.Library, seg_list: ?*anyopaque, sys_base: *ExecBase) callconv(.c) ?*exec.Library {
    const base = _base.regexpBase(lib);
    const header = lib.*;
    const unicode_base: *sdk.interface.unicode.UnicodeBase = @ptrCast(sys_base.OpenLibrary(unicode.UNICODENAME, 1) orelse return null);
    base.* = .{ .lib = header, .sys_base = sys_base, .unicode_base = unicode_base, .seg_list = seg_list };
    lib.revision = LIBRARY_REVISION;
    return lib;
}

/// The library goes when nobody has it open: unicode.library closed, the
/// base freed, and the file it was loaded from handed back.
fn expunge(lib: *exec.Library) callconv(.c) ?*anyopaque {
    if (lib.open_cnt != 0) {
        lib.flags |= exec.LIBF_DELEXP;
        return null;
    }
    const base = _base.regexpBase(lib);
    const sys = base.sys_base;
    const seg_list = base.seg_list;
    sys.CloseLibrary(base.unicode_base.lib());
    sys.DetachLibrary(lib);
    const start: *anyopaque = @ptrFromInt(@intFromPtr(lib) - lib.neg_size);
    sys.FreeMem(start, @as(usize, lib.neg_size) + lib.pos_size);
    return seg_list;
}

pub const expungeVector = expunge;

const init_table = exec.InitTable{
    .data_size = @sizeOf(RegExpBase),
    .vectors = &regexp_lvo.vectors,
    .vector_count = regexp_lvo.vectors.len,
    .init = &init,
};

/// AUTOINIT: the library is in LIBS:, and is made when it is first
/// opened - ramlib loads the file and hands this tag to InitResident. In
/// `.resident`, which program.ld KEEPs.
pub export const regexp_library_tag: exec.Resident linksection(".resident") = .{
    .match_tag = &regexp_library_tag,
    .flags = exec.RTF_AUTOINIT,
    .version = LIBRARY_VERSION,
    .type = .library,
    .pri = 0,
    .name = LIBRARY_NAME,
    .id_string = LIBRARY_VERSION_STRING[1..], // past the NUL: a C string
    .init = &init_table,
};
