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
/// 53: MathML laid out as Chrome lays it out (MathML Core): its sheet
/// and its attributes as hints, strict as Chrome reads them; rows,
/// their operators spaced by the dictionary and stretched to them,
/// tokens as high as their text's ink, a single letter of an `<mi>` in
/// its mathematical italic (`text-transform: math-auto`), fractions,
/// radicals, scripts, under and over, `mspace`, `mpadded` and tables
/// (an `<mtd>`'s `columnspan` and `rowspan`), right to left mirrored,
/// by the font's MATH table or Chrome's fallbacks. MathML's operators
/// as Chrome draws them: a font's OpenType MATH table read through the
/// font seam (truetype.library's tables, glyph numbers and glyph
/// boxes), its constants each truncated to a 64th; Blink's operator
/// dictionary; a stretchy operator drawn as the first of its glyph's
/// variants tall or wide enough, or as an assembly of its parts, a
/// large one in a display as tall as DisplayOperatorMinHeight, its
/// glyphs drawn by number (DrawPage fills their outlines through
/// vector.library); `font-size: math` scaled by the font's
/// scriptPercentScaleDown (css.library 1.26); the generic family `math`
/// diskfont.library 1.23's mathematics font, the serif where the disk
/// has none. Lines of Chinese text, and of Japanese and Korean text
/// with `line-break: normal` or `loose`, break as ICU's rules for the
/// two languages break them, as Chrome asks for them by the text's
/// language (unicode.library 1.10's `LineTailoring.cjk`): `〜` and `゠`
/// may start a line there only, `“ ”` open and close, and with `loose`
/// the hyphens after an ideograph, the marks in the middle of a cell
/// and the wide prefixes and suffixes part. Korean with `line-break:
/// strict` is broken normally, as in Chrome. A MathML box's children
/// painted in its own phases, all their backgrounds before all their
/// text, as Chrome paints them; a glyph's box scaled to its em exactly,
/// each side on the nearest 64th as FreeType scales it (an operator
/// stretched to 1500 pixels is 1500 tall, not 1501); a font whose
/// `OS/2` table asks for `USE_TYPO_METRICS` has its line's ascent,
/// descent and gap from that table, as Chrome sets it. A MathML
/// length in any of CSS's units, read and resolved by the layout as by
/// the hints (an `<mspace>` `1rlh` high has its baseline there); a
/// formula's sizes saturated as Chrome's are, however large the page or
/// the font makes them; MathML's sheet read for a page that holds
/// MathML only - added where MathML is put in later, as Chrome adds
/// it -. `text-align`'s
/// `-webkit-left`, `-webkit-right` and `-webkit-center` (css.library
/// 1.26) as Chrome lays them out: a line's content as by `left`,
/// `right` and `center`, and the box's block-level children without
/// `auto` margins moved to that side - beside floats within the room
/// they leave, where `auto` margins share that room too -; HTML's
/// `<center>`, a caption, a `<div>`'s, a `<p>`'s and a table part's
/// `align` give them as Chrome's sheet and hints do, any other
/// element's `align` its plain `text-align`; an `<mtd>`'s row moved by
/// them alone. A text's language looked for once for its element.
/// `justify-self` on a block-level box in block layout as Chrome 158
/// has it: its own, or for `auto` its parent's `justify-items`
/// (`legacy` inherited), ahead of a `-webkit-` `text-align`; unsafe
/// unless `safe`; an `auto` width as its content asks (fit-content)
/// but for `normal` and `stretch`, which alone widens a table, a
/// picture and an aspect-ratio box; beside floats in the room they
/// leave; and on a box positioned absolutely between two insets, its
/// own alone, kept in its containing block unless `unsafe`. A
/// `<center>`'s and a caption's `-webkit-center` from the sheet, which
/// `align="revert"` goes back to. Boxes of paddings, margins, borders
/// and widths past 32 bits of 64ths laid out and painted saturating, as
/// Blink's `LayoutUnit`s are, not overflowing; flex containers, grids
/// and columns too, and the hit tests, scrolling and scroll sizes over
/// them. A box positioned absolutely with neither inset across put at
/// its static position by its `justify-self` as Chrome 158 puts it:
/// one that was block-level about its block's content box (`auto` the
/// block's `justify-items`), fit-content in the room that leaves it,
/// unsafe unless its own is `safe`; one on a line about its point by
/// its own alone; in a flex container or a grid `safe` by its own
/// `justify-self` and `align-self` alone. Down, with neither inset
/// there, by its own `align-self` as Chrome 158 puts it: about the point
/// it is met at in block layout, in its line box on a line - one that
/// was block-level after the line's content, an empty inline box ending
/// before it too, in a room as high below that -, `stretch` its start,
/// unsafe unless `safe`, `self-start` and `self-end` by its own sides. Beside floats a box of its
/// own formatting context fits where its border box is no wider than
/// the room they leave and stays within it on the sides they take, its
/// margins reaching over them or past the room as Chrome lets them,
/// its `auto` margins sharing that room within its other margin.
pub const LIBRARY_REVISION = 53;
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
