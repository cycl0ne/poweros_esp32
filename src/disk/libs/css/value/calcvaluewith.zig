// SPDX-License-Identifier: MIT
//! CalcValueWith: a calculation of a style worked out with its anchors.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// A calculation of a style worked out as `CalcValue` does, its
/// `anchor()` and `anchor-size()` functions answered by the layout.
///
/// SYNOPSIS:
/// ```zig
/// fn CalcValueWith(cb: *CSSBase, calc: *const css.Calc, basis: f32, anchors: ?*const css.AnchorQuery) f32
/// ```
///
/// SINCE: 1.42. LVO -180.
///
/// INPUTS:
/// - `calc` - the `expression` of a length a style holds, as for
///   `CalcValue`: one of an inset, a size or a margin of a box positioned
///   absolutely may hold anchor functions (`css.Position.anchored`).
/// - `basis` - what its percentages are of, in pixels: for an inset the
///   containing block's size on the inset's axis.
/// - `anchors` - what the anchor functions ask of the layout: the
///   function that answers, its context, and which value it is - an
///   inset on `axis` (`side` 0 to 3: top, right, bottom, left), or a
///   size or margin (`side` 4). Null works the calculation out as
///   `CalcValue` does.
///
/// RESULT:
/// The length in pixels; NaN where an anchor function with no fallback
/// had no anchor - the value is invalid at computed-value time, and the
/// layout takes the property's initial value (`auto`, or 0 for a
/// margin) -; 0 when there was not the memory.
///
/// BEHAVIOR:
/// As CSS Anchor Positioning 1 §3 and Chrome 159 have it. Each anchor
/// function asks `anchors.function` once, with its anchor's name as the
/// style keeps it - null for `anchor()` or `anchor-size()` without one,
/// which is the box's default anchor (`position-anchor`) - and a
/// `css.AnchorAsk`: for `anchor()` the place along the anchor's box on
/// the axis, as a percentage of the way from its left or top edge,
/// `kind` `side`; for `anchor-size()` its width or height (`vertical`),
/// `kind` `size`. The function answers the place from the containing
/// block's left or top edge, or the size, in pixels; or null where the
/// name finds no anchor the box may use. Then the function's fallback
/// is taken, and with none the whole value is invalid.
///
/// The side is read as the element's writing mode and direction have
/// it when it was styled: `start` and `end`, `self-start`, `self-end`
/// and a percentage from the start on the axis's start side;
/// `inside` and `outside` by the inset's own side; a physical side of
/// the other axis - `anchor(left)` in `top` - takes the fallback.
/// `anchor()` in a size or margin (`side` 4) takes its fallback too,
/// as it is not read there. An answer for `right` and `bottom` is turned
/// into the distance from the containing block's right or bottom edge
/// (`basis` less the place).
///
/// CONTEXT:
/// - Waits: only if `anchors.function` waits.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The calculation is the cascade's, as for `CalcValue`; the query and
/// its answers stay the caller's: an answer is read before the function
/// is asked again.
///
/// NOTES:
/// A calculation no more than four nodes deep is worked out on the
/// caller's stack, a deeper one on the library's, as `CalcValue` does.
///
/// BUGS:
/// `css.AnchorQuery.rtl` and `vertical_lr` are not read: the writing mode
/// of each anchor function is the element's as it was styled.
///
/// SEE ALSO:
/// `CalcValue`, `css.AnchorQuery`, `css.Position`
///
/// EXAMPLES:
/// ```zig
/// var query = css.AnchorQuery{ .function = &anchorOf, .context = page, .axis = 1, .side = 0 };
/// const top = cb.CalcValueWith(s.position.inset[0].value.expression.?, cb_height, &query);
/// if (std.math.isNan(top)) {
///     // top: auto
/// }
/// ```
pub fn CalcValueWith(cb: *CSSBase, calc: *const css.Calc, basis: f32, anchors: ?*const css.AnchorQuery) f32 {
    if (style.computed.calcDepth(calc) <= _base.calc_direct_depth) return value(calc, basis, anchors, _base.memoryOf(cb));
    return _base.onReadStack(cb, value, .{ calc, basis, anchors, _base.memoryOf(cb) }, 0);
}

fn value(calc: *const css.Calc, basis: f32, anchors: ?*const css.AnchorQuery, memory: style.memory.Memory) f32 {
    return @floatCast(style.anchors.calcValueWith(calc, basis, anchors, memory));
}
