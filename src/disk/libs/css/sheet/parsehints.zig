// SPDX-License-Identifier: MIT
//! ParseHints: an element's presentational hints read into a declaration
//! block.

const std = @import("std");
const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// An element's presentational hints - SVG's presentation attributes, the
/// values HTML's and MathML's attributes map to (`math-depth: add(1)` for
/// `scriptlevel="+1"`, since 1.26) - read into a declaration block, each
/// value on its own as its property's.
///
/// SYNOPSIS:
/// ```zig
/// fn ParseHints(cb: *CSSBase, hints: [*]const css.Hint, count: u32) ?*css.Declarations
/// ```
///
/// SINCE: 1.2. LVO -104.
///
/// INPUTS:
/// - `hints`, `count` - the hints: each a property's name, in lower case,
///   and its value as the attribute holds it, in UTF-8 (`css.Hint`).
///
/// RESULT:
/// The declarations, or null when there was not the memory for them.
///
/// BEHAVIOR:
/// Each value is read as the whole value of its property, as SVG 2 reads
/// a presentation attribute: without `!important`, and with a number
/// without a unit a length in pixels where the property takes a length
/// (`font-size="48"`, `stroke-width="2"`). A `;` in a value is no end of
/// it but a value the property does not take, where `ParseDeclarations`
/// would begin another declaration. Since 1.49 `d`'s value is a
/// `<path>`'s `d` attribute, SVG's path data: read as `path()`'s, up to
/// its first error as SVG draws it, `none` where it starts with one; the
/// caller gives the geometry properties' hints only for the elements
/// whose attributes they are (`css.Shape`). A hint whose property the library
/// does not know, a custom property's, or one whose value its property
/// does not take is passed over; a shorthand's sets its longhands. A
/// program hands the block to `StyleElement` in `css.Element.hints`,
/// where it counts as the page's but below every rule of its sheets.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The block is the caller's until `DisposeDeclarations`, and may be
/// handed to cascades of several tasks: it is not changed. The hints are
/// read here and not kept.
///
/// NOTES:
/// It reads on the library's stack, as `ParseDeclarations` does: of the
/// caller's it takes no more than the call. Without the memory for a
/// stack it answers null too.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ParseDeclarations`, `DisposeDeclarations`, `StyleElement`
///
/// EXAMPLES:
/// ```zig
/// const hints = [_]css.Hint{
///     .{ .name = "fill", .value = "red", .length = 3 },
///     .{ .name = "stroke-width", .value = "2", .length = 1 },
/// };
/// const block = cb.ParseHints(&hints, hints.len) orelse return error.NoMemory;
/// defer cb.DisposeDeclarations(block);
/// element.hints = block;
/// ```
pub fn ParseHints(cb: *CSSBase, hints: [*]const css.Hint, count: u32) ?*css.Declarations {
    return _base.onReadStack(cb, parse, .{ _base.memoryOf(cb), hints, count }, null);
}

fn parse(memory: style.memory.Memory, hints: [*]const css.Hint, count: u32) ?*css.Declarations {
    return @ptrCast(style.sheet.parseHints(memory, count, hints, hintAt) catch return null);
}

fn hintAt(hints: [*]const css.Hint, i: usize) style.sheet.Hint {
    return .{ .name = std.mem.span(hints[i].name), .value = hints[i].value[0..hints[i].length] };
}
