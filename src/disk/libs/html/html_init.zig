// SPDX-License-Identifier: MIT
//! html.library's ROM tag, its init and its Expunge. Open and Close are
//! exec's standard ones: every opener shares the one base. The init
//! opens numeral.library, which the pages' numbers are written and read
//! with (`numeral`, numeral's `numbers.zig`), and the Expunge closes it.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const html = sdk.html;
const ExecBase = sdk.interface.exec.ExecBase;
const _base = @import("html_base.zig");
const HTMLBase = _base.HTMLBase;
const html_lvo = @import("html_lvo.zig");
const numeral = @import("numeral");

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
/// 55: `display: -webkit-box` as Chrome 158 lays it out, by its own
/// properties (css.library 1.28): reversed by `-webkit-box-direction`,
/// packed by `-webkit-box-pack` (`justify` as `space-between`), its
/// items placed across by `-webkit-box-align` (`baseline` the start in
/// a column), neither safe; in the order of `-webkit-box-ordinal-group`
/// taken as an i32, grown and shrunk by `-webkit-box-flex`, a negative
/// one none; without an automatic least size; one whose `flex-basis`
/// and width are `auto` based on its fit-content width. `order`,
/// `flex-grow`, `flex-shrink`, `flex-direction`, `flex-wrap`,
/// `justify-content`, `align-items`, `align-self` and `align-content`
/// count for nothing there, gaps and `auto` margins do. Its children
/// are not made blocks: a run of its inline-level ones - with the
/// anonymous tables of table parts and a block that splits an inline
/// box - one anonymous item, which flexes not; a float an item. A box
/// positioned absolutely there at its static position by the box's
/// pack and align. A flex box's scroll origin where its content
/// starts, as Chrome 158 puts it: at its right for `row-reverse`, a
/// column's `wrap-reverse` and a reversed `-webkit-box` - a
/// `row-reverse` right to left at its left -, at its bottom for
/// `column-reverse`, a row's `wrap-reverse` and a reversed vertical
/// `-webkit-box`; scrolled there at first, what it holds past that side
/// as far as one may scroll, past the other side nowhere. Where one
/// scrolled it, kept as far from that origin as Chrome 158 keeps it
/// when what it holds grows or shrinks - from its bottom too -, held
/// in by how far it may be scrolled then.
/// Every fieldset a formatting context of its own, as Chrome 158 has
/// it, with a rendered legend or without; its `display` as Chrome maps
/// it: an inline-level one an inline block, a table, a part of one, a
/// list item (no marker, no count) and the rest a block formatting
/// context, `contents` its children. Flex and grid fieldsets' rendered
/// legends no items: the anonymous box below the legend the container,
/// its heights and its least and greatest less the legend's, at least
/// as wide as the legend. A scrolling fieldset's anonymous box below
/// its legend scrolled: its scroll bars there, its scroll sizes its
/// own, the legend not in them, the legend as wide as the fieldset's
/// content box whatever the bars; its inline margins kept where it
/// scrolls at its least width. Fieldsets and other formatting contexts
/// of their own broken across columns as Chrome 158 breaks them -
/// `display: flow-root`, `overflow: clip` and paint containment too; a
/// scroller, an orthogonal flow and a fieldset's rendered legend whole
/// -, a break between the legend and the content below it taken only
/// where there is no other. What is at a point found within the
/// stacking contexts it is painted in as well as its own chain, as
/// Chrome 158 finds it: what a sticky box with a `z-index` holds - in
/// boxes positioned in it, as GitHub's header over a file holds its Raw
/// button - found where the box is held, not where it would be unstuck;
/// likewise within a stacking context's clips, scrolling and `fixed`.
/// Borders, outlines, column rules and collapsed table borders in
/// double, groove, ridge, inset and outset drawn as Chrome 158 draws
/// them: Blink's shades and bands, its side painter with mitres and
/// alpha groups for borders, currentcolor in a 3D style as #EEEEEE
/// outside tables; collapsed borders' joints, paint order and right-to-
/// left start sides as Blink's, inset and outset collapsed as ridge and
/// groove; corners of no radius beside rounded ones square; hr's color
/// attribute as Chrome maps it.
/// A fieldset's rendered legend blockified as Chrome makes it - a
/// table's or a ruby's part, an inline box, an inline flex box, grid or
/// list item a block - and painted in its fieldset's phases, its
/// background under what follows it; columns a legend is higher than:
/// the legend shown whole past the column, the next beginning below it,
/// what is positioned absolutely in them broken by the columns' height
/// alone (css-break/fieldset-004, -009); a scroll container laid out
/// again at its scroll origin until the page puts back where it was
/// scrolled. Dashes and dots laid as Blink lays them (square sides,
/// outlines, collapsed table edges, column rules); dots shaped as Skia
/// draws them; hard miters cut as Blink's clipped sides; vertical
/// tables positioned absolutely sized in the room below their top.
/// Numbers read and written by numeral.library - number fields, a
/// range's value and steps, srcset densities, shape-outside paths,
/// inline SVG's styles, the monospace share - the same digits as
/// before; a number field's value as ECMAScript's ToString (an exponent
/// below 1e-6 and from 1e21, no sign on a zero). A box's least and
/// greatest widths kept for the layout (`Box.sizes`, as Blink keeps its
/// MinMaxSizes), not measured again at each flex box around it:
/// GitHub's esp32 page laid out in 40% of the time (491 -> 193 ms on
/// the host, again 225 -> 76).
/// Layout and paint saturate where 1.55's paths meet a page's far end:
/// multicol paint and hit, lines' least and greatest widths, scroll
/// bars below a fieldset's legend, borders' and outlines' effect items,
/// the lines of a block at a saturated top; DrawPage culls items there
/// without overflowing. Collapsed borders painted in Blink's order
/// without a list sorted at each paint. Inline SVG's numbers written
/// whole however long they are (a matrix of six tiny floats was
/// dropped).
pub const LIBRARY_REVISION = 55;
const BUILD_DATE = "10.12.2026";
pub const LIBRARY_VERSION_STRING =
    "\x00$VER: " ++ LIBRARY_NAME ++ " " ++
    std.fmt.comptimePrint("{d}.{d}", .{ LIBRARY_VERSION, LIBRARY_REVISION }) ++
    " (" ++ BUILD_DATE ++ ")\r\n";

/// The base filled in.
fn init(lib: *exec.Library, seg_list: ?*anyopaque, sys_base: *ExecBase) callconv(.c) ?*exec.Library {
    const base = _base.htmlBase(lib);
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
    const base = _base.htmlBase(lib);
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
