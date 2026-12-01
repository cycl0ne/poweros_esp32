// SPDX-License-Identifier: MIT
//! ParseDeclarations: a declaration block read on its own.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// A declaration block on its own - a `style` attribute, an element's
/// presentational hints - read; null without the memory.
///
/// SYNOPSIS:
/// ```zig
/// fn ParseDeclarations(cb: *CSSBase, text: [*]const u8, length: usize) ?*css.Declarations
/// ```
///
/// SINCE: 1.0. LVO -36.
///
/// INPUTS:
/// - `text`, `length` - the declarations, in UTF-8, without braces:
///   `color: red; margin: 0 auto`.
///
/// RESULT:
/// The declarations, or null when there was not the memory for them.
///
/// BEHAVIOR:
/// The text is read as CSS Syntax 3 reads a `style` attribute's: each
/// declaration a property and its value, `!important` or not; one that
/// is no CSS, or whose value the library does not take, is passed over.
/// A program hands the block to `StyleElement` in `css.Element.style`,
/// where it counts as the element's own, above every sheet's rules but
/// the important ones; or in `css.Element.hints`, where it counts as the
/// page's but below every rule of its sheets, as an HTML attribute such
/// as `bgcolor` or an SVG presentation attribute does.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The block is the caller's until `DisposeDeclarations`, and may be
/// handed to cascades of several tasks: it is not changed. The text is
/// read here and not kept.
///
/// NOTES:
/// It reads on the library's stack, 256 KiB through exec's `StackRun`,
/// however deep the text nests: of the caller's it takes no more than
/// the call, and nothing is allocated for it after the first time. While
/// another task reads on that stack, it reads on one of its own, through
/// `NewStackRun`. Without the memory for a stack it answers null too.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `DisposeDeclarations`, `StyleElement`
///
/// EXAMPLES:
/// ```zig
/// const attribute = "color: red; margin: 0 auto";
/// const block = cb.ParseDeclarations(attribute.ptr, attribute.len) orelse return error.NoMemory;
/// defer cb.DisposeDeclarations(block);
/// element.style = block;
/// ```
pub fn ParseDeclarations(cb: *CSSBase, text: [*]const u8, length: usize) ?*css.Declarations {
    return _base.onReadStack(cb, parse, .{ _base.memoryOf(cb), text[0..length] }, null);
}

fn parse(memory: style.memory.Memory, text: []const u8) ?*css.Declarations {
    return @ptrCast(style.sheet.parseDeclarations(memory, text) catch return null);
}
