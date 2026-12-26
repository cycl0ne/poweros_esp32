// SPDX-License-Identifier: MIT
//! StylePseudo: a pseudo-element of the element entered last.

const std = @import("std");
const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// A pseudo-element of the element entered last (CSSPE_BEFORE ...); null
/// when it makes none.
///
/// SYNOPSIS:
/// ```zig
/// fn StylePseudo(cb: *CSSBase, cascade: *css.Cascade, pseudo: u32) ?*const css.Style
/// ```
///
/// SINCE: 1.0. LVO -64.
///
/// INPUTS:
/// - `cascade` - the cascade, an element entered and not yet left.
/// - `pseudo` - which: `CSSPE_BEFORE`, `CSSPE_AFTER`, `CSSPE_MARKER`,
///   `CSSPE_FIRST_LINE`, `CSSPE_FIRST_LETTER`, `CSSPE_PLACEHOLDER`,
///   `CSSPE_SELECTION`, `CSSPE_BACKDROP`, `CSSPE_FILE_SELECTOR_BUTTON`,
///   `CSSPE_DETAILS_CONTENT`, `CSSPE_TARGET_TEXT`,
///   `CSSPE_SPELLING_ERROR`, `CSSPE_GRAMMAR_ERROR`, (since 1.31)
///   `CSSPE_CUE` or (since 1.47) `CSSPE_PICKER_SELECT`,
///   `CSSPE_PICKER_ICON`, `CSSPE_CHECKMARK`, `CSSPE_PERMISSION_ICON`
///   and the scroll markers' and buttons' numbers, or (since 1.48)
///   `CSSPE_BEFORE_MARKER`, `CSSPE_AFTER_MARKER`.
///
/// RESULT:
/// The pseudo-element's computed style; null for `::before` and
/// `::after` when no rule gives them content - they make no box then -,
/// for a number that is no pseudo-element, when no element is entered,
/// in a walk that looks ahead (`MarkElement`), and when there was not
/// the memory.
///
/// BEHAVIOR:
/// The rules whose selectors end in the pseudo-element and match the
/// element are cascaded as `StyleElement` cascades an element's, with
/// the element's style as the parent's: its custom properties are the
/// element's, those its rules declare worked out over them, in its own
/// `custom` group. A pseudo-element no rule names
/// still has a style: the element's inherited values, the rest initial
/// - and the system's sheet's rules for it, such as `::marker`'s.
///
/// Since 1.7 `::first-line` and `::first-letter` take only the
/// properties that apply to them (CSS Pseudo 4), as Blink has them: the
/// fonts, the colour, opacity, the backgrounds, the spacing,
/// `text-transform`, the decorations, `line-height`, `vertical-align`
/// and `visibility`; the first letter its margins, paddings, borders
/// and `float` besides. 1.6 took every property.
///
/// Since 1.31 `CSSPE_CUE` styles the root of each WebVTT cue of a
/// `<video>` - the `::cue` rules with no compound -, inheriting from the
/// element; `StyleCue` styles the nodes in it. It takes only what a cue
/// takes, as Chrome applies it: the colour, opacity, visibility, the
/// text's decorations and shadows, the backgrounds, the outline, the
/// fonts but `font-variant`, `line-height` and `white-space`. Its cues
/// are laid out in a box of the element's own in Chrome, which
/// `StyleOver` styles them over. Since 1.33 with the rules of the sheets
/// `AttachCueSheets` attached to them, where a style attribute's
/// declarations stand.
///
/// Since 1.48 `CSSPE_BEFORE_MARKER` and `CSSPE_AFTER_MARKER` style the
/// marker of the element's `::before` or `::after` where that is a list
/// item: the rules that end in `::before::marker` or `::after::marker`,
/// over the `::before`'s or `::after`'s style as the parent's - null
/// where that has none -, as Chrome 159 styles them; `::marker` alone,
/// and `::before` or `::after` alone, do not reach them. They take what
/// a `::marker` takes.
///
/// Since 1.48 too, an element in a link the program says was visited
/// (`ElementState.visited`) - the link or one in it - is styled twice:
/// as unvisited, `:link` rules matching and `:visited` none, then as
/// visited, the other way round; it takes the second's colours, each
/// with its alpha from the first, and the rest from the first
/// (`ElementState.visited`). A pseudo-element of it inherits them.
///
/// Since 1.15 its `@container` conditions and `cq` units ask the
/// containers from its element on: the element may be its
/// pseudo-element's container.
///
/// CONTEXT:
/// - Waits: only if the font hook waits.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The style is the cascade's, as `StyleElement`'s is.
///
/// NOTES:
/// It runs on the cascade's own stack, through exec's `StackRun`: of
/// the caller's it takes no more than the call. The font hook is called
/// there too.
///
/// In the walk after `StyleAheadTagList` (1.30), a pseudo-element it
/// styled ahead (`CSSA_Pseudos`) is answered as it was styled; any other
/// is styled here, the element's rules matched then - and so is a cue's
/// root with a track's sheets attached (1.33).
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `StyleElement`, `LeaveElement`, `StyleOver`, `StyleCue`,
/// `AttachCueSheets`
///
/// EXAMPLES:
/// ```zig
/// node.style = cb.StyleElement(cascade, &node.element);
/// node.before = cb.StylePseudo(cascade, css.CSSPE_BEFORE);
/// node.after = cb.StylePseudo(cascade, css.CSSPE_AFTER);
/// ```
pub fn StylePseudo(cb: *CSSBase, cascade: *css.Cascade, pseudo: u32) ?*const css.Style {
    const which = std.enums.fromInt(css.Pseudo, pseudo) orelse return null;
    return _base.onCascadeStack(cb, cascade, stylePseudo, .{ _base.cascadeOf(cascade), which });
}

fn stylePseudo(c: *style.cascade.Cascade, which: css.Pseudo) ?*const css.Style {
    return c.stylePseudo(which) catch null;
}
