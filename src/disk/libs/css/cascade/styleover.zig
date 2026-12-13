// SPDX-License-Identifier: MIT
//! StyleOver: the element entered last, its `::before`, `::after`,
//! `::selection` or `::target-text`, or a first line's or a first
//! letter's pseudo-element, styled over another parent.

const std = @import("std");
const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// The element entered last styled again (`CSSPE_NONE`) or its
/// `::before`, `::after`, `::selection` or `::target-text`, or the
/// `::first-line` or
/// `::first-letter` of the element `up` levels above it, as if what it
/// inherits came from `parent`.
///
/// SYNOPSIS:
/// ```zig
/// fn StyleOver(cb: *CSSBase, cascade: *css.Cascade, pseudo: u32, up: u32, parent: *const css.Style) ?*const css.Style
/// ```
///
/// SINCE: 1.7. LVO -128.
///
/// INPUTS:
/// - `cascade` - the cascade, an element entered and not yet left.
/// - `pseudo` - `CSSPE_NONE` for the element itself, `CSSPE_BEFORE`,
///   `CSSPE_AFTER`, `CSSPE_SELECTION`, `CSSPE_TARGET_TEXT` (since 1.11),
///   `CSSPE_CUE` (since 1.31), `CSSPE_FIRST_LINE` or
///   `CSSPE_FIRST_LETTER`.
/// - `up` - which element: 0 the one entered last, 1 the one it is in
///   ...; 0 for `CSSPE_NONE`, `CSSPE_BEFORE`, `CSSPE_AFTER`,
///   `CSSPE_SELECTION`, `CSSPE_TARGET_TEXT` and `CSSPE_CUE`.
/// - `parent` - the style it inherits from, in place of its element's
///   or its parent's: a style of this cascade.
///
/// RESULT:
/// The style; null where no rule names that pseudo-element for that
/// element - `::before` and `::after` where no rule gives them content,
/// as `StylePseudo` has them; `::selection` where the sheets name none
/// for it, so that a page's text is marked in the system's colours
/// (`CSSSC_HIGHLIGHT`) without a style made for each element, and
/// `::target-text` likewise, in `CSSSC_MARK` -, for
/// `CSSPE_NONE` once an element has
/// been left since the one entered last was, for `CSSPE_NONE` with
/// `css.ElementFlags.starting_style` where no `@starting-style` rule
/// holds for the element (since 1.17: it has no starting style), for any other `pseudo` or
/// an `up` past the elements entered, in a walk that looks ahead
/// (`MarkElement`), and when there was not the memory.
///
/// BEHAVIOR:
/// What CSS Pseudo 4 asks of the first line and the first letter, as
/// Blink and Gecko style them:
/// - The part of an inline element on a block's first line inherits
///   from the block's `::first-line`: `CSSPE_NONE` styles the element
///   entered last again by its own rules, its `style` attribute and its
///   hints, over its parent's style on that line; `CSSPE_BEFORE` and
///   `CSSPE_AFTER` its `::before` and `::after` over its own style there.
/// - A block's `::first-line` applies to the first line of the first
///   block inside it where that is its own first line, over that
///   block's style: `CSSPE_FIRST_LINE` with `up` the levels between.
/// - `::first-letter` inherits from the element its letter is in, on
///   the first line its style there: `CSSPE_FIRST_LETTER` with `up`
///   from that element to the block whose pseudo-element it is.
///
/// `::first-line` and `::first-letter` take only the properties that
/// apply to them, as `StylePseudo` does: the fonts, the colour,
/// opacity, the backgrounds, the spacing, `text-transform`, the
/// decorations, `line-height`, `vertical-align` and `visibility`; the
/// first letter its margins, paddings, borders and `float` besides.
/// Custom properties are the element entered last's, or for
/// `CSSPE_NONE` its parent's.
///
/// Since 1.17, `CSSPE_NONE` styles the element for its starting style
/// where the `css.Element` it was entered with has
/// `flags.starting_style`, set by the caller now: the rules under
/// `@starting-style` hold too (CSS Transitions 2 §3.1), over `parent` -
/// the style its parent had before -, its custom properties, which its
/// children take, left as its own style made them.
///
/// Since 1.31 `CSSPE_CUE` styles the root of each WebVTT cue of the
/// media element entered last, as `StylePseudo` does, over `parent`: the
/// style of the box its cues are laid out in, which Chrome makes of the
/// element's, with the font 5% of the smaller side of its content box,
/// `sans-serif`, white. Always a style, as `StylePseudo`'s. Since 1.33
/// with the rules of the sheets `AttachCueSheets` attached to the cues.
///
/// `::after` is styled as the element is entered, as `StylePseudo`
/// styles it: what the element holds is entered and left before its
/// `::after` is made.
///
/// CONTEXT:
/// - Waits: only if the font hook waits.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The style is the cascade's, as `StyleElement`'s is. For
/// `CSSPE_NONE` the `style` and `hints` declarations of the element
/// given to `StyleElement` are read again: they must still be there.
///
/// NOTES:
/// It runs on the cascade's own stack, through exec's `StackRun`, as
/// `StyleElement` does.
///
/// In the walk after `StyleAheadTagList` (1.30), a pseudo-element styled
/// ahead over the element's own style is answered as it was styled - a
/// cue's root too since 1.33, which 1.30 to 1.32 answered null; one
/// with a track's sheets attached is styled here -; any other is styled
/// here, the element's rules matched then.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `StyleElement`, `StylePseudo`, `StyleCue`, `AttachCueSheets`
///
/// EXAMPLES:
/// ```zig
/// // <p><em>Hello</em></p>: the em on p's first line, and the H.
/// const p_line = cb.StylePseudo(cascade, css.CSSPE_FIRST_LINE);
/// const em = cb.StyleElement(cascade, &em_element);
/// const em_line = cb.StyleOver(cascade, css.CSSPE_NONE, 0, p_line.?);
/// const letter = cb.StyleOver(cascade, css.CSSPE_FIRST_LETTER, 1, em_line.?);
/// ```
pub fn StyleOver(cb: *CSSBase, cascade: *css.Cascade, pseudo: u32, up: u32, parent: *const css.Style) ?*const css.Style {
    const which: ?css.Pseudo = if (pseudo == css.CSSPE_NONE) null else std.enums.fromInt(css.Pseudo, pseudo) orelse return null;
    return _base.onCascadeStack(cb, cascade, styleOver, .{ _base.cascadeOf(cascade), which, up, parent });
}

fn styleOver(c: *style.cascade.Cascade, which: ?css.Pseudo, up: u32, parent: *const css.Style) ?*const css.Style {
    return c.styleOver(which, up, parent) catch null;
}
