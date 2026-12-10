// SPDX-License-Identifier: MPL-2.0
//! unicode.library's ROM tag, and the init routine it names.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const ExecBase = sdk.interface.exec.ExecBase;
const unicode_lvo = @import("unicode_lvo.zig");
const UnicodeBase = @import("unicode_base.zig").UnicodeBase;

/// The name it is opened by. The SDK's.
pub const LIBRARY_NAME = sdk.unicode.UNICODENAME;
pub const LIBRARY_VERSION = 1;
/// 0: case, classes, widths, emoji, compositions, base letters, mirrors,
/// clusters, folded compares, line and word breaks.
/// 5: made before utility.library, which opens it.
/// 7: its tables and the code that reads them its own (`tables/`).
/// 8: how a character stands in a column of vertical text
/// (`CharOrientation`).
/// 9: lines break as the browsers break them (`NextLineBreak`, Chrome
/// 158's rules: after spaces, Blink's own ASCII and Latin-1 tables,
/// ICU 78's rules and loose, `break-all` and `keep-all` as Blink has
/// them).
/// 10: Chinese and Japanese text broken as ICU's rules for the two break
/// it (`LineTailoring.cjk`): `〜` and `゠` start a line there only, `“`
/// and `”` open and close, and breaking loosely the hyphens after an
/// ideograph, the marks in the middle of a cell and the wide prefixes
/// and suffixes part as Chrome 158 parts them.
pub const LIBRARY_REVISION = 10;
const BUILD_DATE = "10.12.2026";
const LIBRARY_VERSION_STRING =
    "\x00$VER: " ++ LIBRARY_NAME ++ " " ++
    std.fmt.comptimePrint("{d}.{d}", .{ LIBRARY_VERSION, LIBRARY_REVISION }) ++
    " (" ++ BUILD_DATE ++ ")\r\n";

fn unicodeBase(lib: *exec.Library) *UnicodeBase {
    return @alignCast(@fieldParentPtr("lib", lib));
}

/// LibInit: SysBase kept; the tables need nothing made.
///
/// INPUTS:
/// - `lib` - the base exec made from the init table.
/// - `seg_list` - null: a module in the ROM has no segments.
/// - `sys_base` - SysBase, kept in the base.
///
/// RESULT:
/// The base; nothing here can fail.
///
/// CONTEXT:
/// - Waits: no. - Interrupts: no; it runs on the exec task at cold start.
/// - Locks: none needed. - Process: a Task will do.
fn init(lib: *exec.Library, seg_list: ?*anyopaque, sys_base: *ExecBase) callconv(.c) ?*exec.Library {
    _ = seg_list;
    const ub = unicodeBase(lib);
    lib.revision = LIBRARY_REVISION;
    ub.sys_base = sys_base;
    return lib;
}

const init_table = exec.InitTable{
    .data_size = @sizeOf(UnicodeBase),
    .vectors = &unicode_lvo.vectors,
    .vector_count = unicode_lvo.vectors.len,
    .init = &init,
};

/// Cold start, before utility.library (103): it needs nothing, and
/// everything that draws, writes or compares text - utility.library,
/// keymap, the console, graphics, the handlers - opens it.
pub export const unicode_library_tag: exec.Resident linksection(".resident") = .{
    .match_tag = &unicode_library_tag,
    .flags = exec.RTF_COLDSTART | exec.RTF_AUTOINIT,
    .version = LIBRARY_VERSION,
    .pri = 104,
    .type = .library,
    .name = LIBRARY_NAME,
    .id_string = LIBRARY_VERSION_STRING[1..],
    .init = &init_table,
};
