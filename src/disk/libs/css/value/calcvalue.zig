// SPDX-License-Identifier: MIT
//! CalcValue: a calculation of a style worked out.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// A calculation of a style worked out, its percentages of `basis`, in
/// pixels.
///
/// SYNOPSIS:
/// ```zig
/// fn CalcValue(cb: *CSSBase, calc: *const css.Calc, basis: f32) f32
/// ```
///
/// SINCE: 1.0. LVO -100.
///
/// INPUTS:
/// - `calc` - the `expression` of a length a style holds where its two
///   numbers cannot (`kind` `.expression`): `min(10%, 3em)`,
///   `clamp(1rem, 2.5vw + 1%, 2rem)`, a `round()` of a percentage.
/// - `basis` - what its percentages are of, in pixels: what the
///   property's percentages refer to, as the layout knows it.
///
/// RESULT:
/// The length in pixels; 0 when there was not the memory to work it
/// out.
///
/// BEHAVIOR:
/// All but the percentages was worked out when the style was computed:
/// the units of the font, the root and the viewport, `var()`, the
/// sibling functions. What is left is worked out here with the
/// percentages known - a `min()` of a percentage and a length is the
/// smaller once the percentage is pixels -, as `LengthPercentage.of`
/// does for the plain sum of the two.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The calculation is the cascade's, as the style that holds it is: it
/// lasts until `ResetCascade` or `DisposeCascade`.
///
/// NOTES:
/// A calculation no more than four nodes deep - as deep as written ones
/// go - is worked out on the caller's stack; a deeper one on the stack
/// the library reads on, 256 KiB through exec's `StackRun` - or, while
/// another task reads on that, on one of its own through `NewStackRun`.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `StyleElement`
///
/// EXAMPLES:
/// ```zig
/// const width = s.box.width.value;
/// const px = switch (width.kind) {
///     .expression => cb.CalcValue(width.expression.?, containing_width),
///     else => width.of(containing_width),
/// };
/// ```
pub fn CalcValue(cb: *CSSBase, calc: *const css.Calc, basis: f32) f32 {
    // As deep as calculations written by hand go: here; deeper, on a
    // stack of its own.
    if (style.computed.calcDepth(calc) <= _base.calc_direct_depth) return value(calc, basis, _base.memoryOf(cb));
    return _base.onReadStack(cb, value, .{ calc, basis, _base.memoryOf(cb) }, 0);
}

fn value(calc: *const css.Calc, basis: f32, memory: style.memory.Memory) f32 {
    return @floatCast(style.computed.calcValue(calc, basis, memory));
}
