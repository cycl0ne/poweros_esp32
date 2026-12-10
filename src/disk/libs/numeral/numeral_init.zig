// SPDX-License-Identifier: MIT
//! numeral.library's ROM tag, its init and its Expunge. Open and Close
//! are exec's standard ones: every opener shares the one base.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const numeral = sdk.numeral;
const ExecBase = sdk.interface.exec.ExecBase;
const _base = @import("numeral_base.zig");
const NumeralBase = _base.NumeralBase;
const numeral_lvo = @import("numeral_lvo.zig");

pub const LIBRARY_NAME = numeral.NUMERALNAME;
pub const LIBRARY_VERSION = 1;
// 0: numbers written and read - FormatDouble, ParseDouble.
// 1: whole numbers of 64 bits written - FormatInteger.
// 2: NUMERALF_SHORTEST at a power of two, whose double below is nearer
//    than the one above, the shortest digits that read back - those
//    above the power too (5.960464477539063e-8 for 2^-24, not
//    5.9604644775390625e-8) - as JavaScript and Ryu write it.
// 3: floats and C's ties: NUMERALF_SINGLE writes a float's fewest digits
//    (0.1, not 0.10000000149011612; as Ryu and Zig write an f32),
//    NUMERALPF_SINGLE reads the float nearest a text, rounded once from
//    its digits, and NUMERALF_TIEEVEN rounds an exact tie of
//    NUMERALF_PRECISION and NUMERALF_FRACTION to the even digit as C's
//    printf does (0.125 to two places 0.12). Without them every number
//    is written and read as before.
pub const LIBRARY_REVISION = 3;
const BUILD_DATE = "10.12.2026";
pub const LIBRARY_VERSION_STRING =
    "\x00$VER: " ++ LIBRARY_NAME ++ " " ++
    std.fmt.comptimePrint("{d}.{d}", .{ LIBRARY_VERSION, LIBRARY_REVISION }) ++
    " (" ++ BUILD_DATE ++ ")\r\n";

/// The base filled in.
fn init(lib: *exec.Library, seg_list: ?*anyopaque, sys_base: *ExecBase) callconv(.c) ?*exec.Library {
    const base = _base.numeralBase(lib);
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
    const base = _base.numeralBase(lib);
    const sys = base.sys_base;
    const seg_list = base.seg_list;
    sys.DetachLibrary(lib);
    const start: *anyopaque = @ptrFromInt(@intFromPtr(lib) - lib.neg_size);
    sys.FreeMem(start, @as(usize, lib.neg_size) + lib.pos_size);
    return seg_list;
}

pub const expungeVector = expunge;

const init_table = exec.InitTable{
    .data_size = @sizeOf(NumeralBase),
    .vectors = &numeral_lvo.vectors,
    .vector_count = numeral_lvo.vectors.len,
    .init = &init,
};

/// AUTOINIT: the library is in LIBS:, and is made when it is first
/// opened - ramlib loads the file and hands this tag to InitResident. In
/// `.resident`, which program.ld KEEPs.
pub export const numeral_library_tag: exec.Resident linksection(".resident") = .{
    .match_tag = &numeral_library_tag,
    .flags = exec.RTF_AUTOINIT,
    .version = LIBRARY_VERSION,
    .type = .library,
    .pri = 0,
    .name = LIBRARY_NAME,
    .id_string = LIBRARY_VERSION_STRING[1..], // past the NUL: a C string
    .init = &init_table,
};
