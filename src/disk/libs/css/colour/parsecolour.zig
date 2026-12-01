// SPDX-License-Identifier: MIT
//! ParseColour: a CSS colour read on its own.

const sdk = @import("sdk");
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// A CSS colour into `colour` as 0xAARRGGBB in sRGB; false when the text
/// is none.
///
/// SYNOPSIS:
/// ```zig
/// fn ParseColour(cb: *CSSBase, text: [*]const u8, length: usize, colour: *u32) bool
/// ```
///
/// SINCE: 1.0. LVO -88.
///
/// INPUTS:
/// - `text`, `length` - the colour, in UTF-8: `red`, `#336699`,
///   `rgb(0 128 0 / 50%)`, `oklch(70% 0.1 200)`, `color-mix(...)` -
///   anything CSS Color 4 and 5 read as a colour, white space around it
///   allowed.
/// - `colour` - where the colour goes.
///
/// RESULT:
/// True with the colour in `colour`, alpha in the top byte, not
/// premultiplied. False, and `colour` untouched, when the text is not
/// one colour, or when there was not the memory to read it.
///
/// BEHAVIOR:
/// A colour outside sRGB is brought into it as CSS Color 4 maps a colour
/// the screen cannot show - its chroma lowered in Oklch until it fits -
/// and then rounded to 8 bits a channel. The system's colours (`Canvas`,
/// `LinkText` ...) are the library's light palette's; `currentcolor` is
/// `CanvasText`, and `light-dark()` its light half.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The text is read here and not kept.
///
/// NOTES:
/// It reads on the library's stack, 256 KiB through exec's `StackRun`,
/// however deep the text nests: of the caller's it takes no more than
/// the call, and nothing is allocated for it after the first time. While
/// another task reads on that stack, it reads on one of its own, through
/// `NewStackRun`. Without the memory for a stack it answers false too.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ParseDeclarations`
///
/// EXAMPLES:
/// ```zig
/// var argb: u32 = 0;
/// const text = "rebeccapurple";
/// if (cb.ParseColour(text.ptr, text.len, &argb)) pen = argb;
/// ```
pub fn ParseColour(cb: *CSSBase, text: [*]const u8, length: usize, colour: *u32) bool {
    return _base.onReadStack(cb, parse, .{ _base.memoryOf(cb), text[0..length], colour }, false);
}

fn parse(memory: style.memory.Memory, text: []const u8, colour: *u32) bool {
    colour.* = (style.colour.parseText(memory, text) catch return false) orelse return false;
    return true;
}
