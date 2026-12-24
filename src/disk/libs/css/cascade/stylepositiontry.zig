// SPDX-License-Identifier: MIT
//! StylePositionTry: the element entered last styled with an option of
//! its `position-try-fallbacks`.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// The element entered last styled with the `index`th option of its
/// `position-try-fallbacks`: what the layout tries where the box
/// overflows its containing block.
///
/// SYNOPSIS:
/// ```zig
/// fn StylePositionTry(cb: *CSSBase, cascade: *css.Cascade, style: *const css.Style, index: u32) ?*const css.Style
/// ```
///
/// SINCE: 1.42. LVO -184.
///
/// INPUTS:
/// - `cascade` - the cascade, an element entered and not yet left.
/// - `style` - the element's style as `StyleElement` answered it.
/// - `index` - the option, from 0 to `style.position.try_count` less
///   one.
///
/// RESULT:
/// The element's style with the option applied; null past the last
/// option, for an option that names no `@position-try` rule of the
/// element's tree, for `style` not the element entered last's, once an
/// element has been left since it was entered, in a walk that looks
/// ahead (`MarkElement`), and when there was not the memory.
///
/// BEHAVIOR:
/// As CSS Anchor Positioning 1 §5 and Chrome 159 have it. An option is
/// an `@position-try` rule's name, try tactics, both, or a
/// `position-area`:
/// - The rule - of those of the name whose conditions hold, the one in
///   the strongest layer, the last of them - keeps only declarations of
///   the insets, the margins, the sizes, `align-self`, `justify-self`,
///   `place-self`, `position-anchor` and `position-area`, none
///   `!important`. They are cascaded over every normal declaration of
///   the page's, its `style` attribute's too, and under the important
///   ones.
/// - The tactics, one after the other as written: `flip-block` swaps
///   the block axis's start and end insets and margins, `flip-inline`
///   the inline axis's, `flip-x` and `flip-y` the physical axes', and
///   `flip-start` the block-start values with the inline-start ones -
///   the width with the height, `align-self` with `justify-self`. The
///   anchor functions in the values swapped are flipped with them
///   (`anchor(top)` in `top` is `anchor(bottom)` in `bottom`; a
///   percentage turned over), `start` turns `end` in an axis turned
///   over, and so does `position-area`.
/// - A `position-area` is put in place of the element's own.
/// What the element's children inherit stays its own style's.
///
/// CONTEXT:
/// - Waits: only if the font hook waits.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The style is the cascade's, as `StyleElement`'s is: it stays until
/// the sheets are put in order again. The `style` and `hints`
/// declarations of the element given to `StyleElement` are read again:
/// they must still be there.
///
/// NOTES:
/// It runs on the cascade's own stack, through exec's `StackRun`, as
/// `StyleElement` does. Each option is styled anew: the layout asks for
/// those it tries, as the box is laid out.
///
/// BUGS:
/// A `position-try-fallbacks` the element inherits (`inherit`) is not
/// read: its options answer null.
///
/// SEE ALSO:
/// `StyleElement`, `CalcValueWith`, `css.Position`
///
/// EXAMPLES:
/// ```zig
/// const own = cb.StyleElement(cascade, &element).?;
/// var i: u32 = 0;
/// while (i < own.position.try_count) : (i += 1) {
///     const option = cb.StylePositionTry(cascade, own, i) orelse continue;
///     // laid out with `option` where `own` overflows
/// }
/// ```
pub fn StylePositionTry(cb: *CSSBase, cascade: *css.Cascade, own: *const css.Style, index: u32) ?*const css.Style {
    return _base.onCascadeStack(cb, cascade, stylePositionTry, .{ _base.cascadeOf(cascade), own, index });
}

fn stylePositionTry(c: *style.cascade.Cascade, own: *const css.Style, index: u32) ?*const css.Style {
    return c.stylePositionTry(own, index) catch null;
}
