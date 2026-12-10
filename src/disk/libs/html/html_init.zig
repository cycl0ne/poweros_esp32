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
/// 54: a box positioned absolutely between two insets down put by its
/// own `align-self` as Chrome 158 puts it, as its `justify-self` puts
/// it across: `normal` (`auto`, whatever the parent's `align-items`) as
/// CSS 2 has it, any other value but `stretch` an `auto` height as its
/// content asks; `stretch` alone stretching a picture - its width of
/// its ratio -, a table and an aspect-ratio box, whose `auto` height is
/// else of its width; moved back into the room its insets leave and its
/// containing block unless `unsafe`, at that block's start where `safe`;
/// past the sides a containing block that scrolls lets what it holds
/// run past - its end sides by its writing mode and direction, a flex
/// container's start side along a reversed main axis and across lines
/// wrapped in reverse - and the initial one's end sides, not the
/// viewport's; no room where the insets leave less, the end side's
/// giving way. Both ways too for a box placed across
/// frames, by its containing block's sides; `self-start` and `self-end`
/// by the box's own sides, an orthogonal box's too. `flow-start` and
/// `flow-end` (css.library 1.27) laid out as `flex-start` and
/// `flex-end`, as Chrome 158 lays them out: in flex boxes along and
/// across - reversed, wrapped in reverse, and a box positioned
/// absolutely there at its static position -, in grids' tracks and
/// items, and by blocks' `justify-self` and `justify-items`.
/// `align-content` on block containers as Chrome 158 has it: their
/// content moved down as a whole - lines, blocks, floats, the static
/// positions of boxes positioned absolutely, baselines, a multi-column
/// container's columns - by `center`, `end`, `flex-end`, `flow-end`,
/// `space-around` and `space-evenly` as `center`, the rest at the start;
/// safe unless `unsafe`, a scroller's overflow the less for it; any value
/// but `normal` a formatting context of its own - a pseudo-element's
/// block and a details element's content too; a table cell's
/// `vertical-align` given way to it; not a button's. A fieldset's
/// rendered legend in its block-start border, its content below - across
/// by its `auto` margins, its `text-align` and `align` -, not cut off by
/// the fieldset's overflow, the border drawn around where it stands,
/// not where it is positioned relatively; where the fieldset has
/// columns, in its border, not in the first column; what is positioned
/// absolutely in the fieldset in its padding box below the legend, what
/// is in the legend in the fieldset's; a fieldset with one a formatting
/// context of its own.
pub const LIBRARY_REVISION = 54;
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
