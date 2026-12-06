// SPDX-License-Identifier: MIT
//! StartTransitions: an element's transitions kept up as its style
//! changes.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// An element's transitions kept up as its style changes (CSS
/// Transitions 1 §3): for a program that styles an element again - a
/// state changed, a class, the page's size - and is to show its values
/// going over from the old style to the new.
///
/// SYNOPSIS:
/// ```zig
/// fn StartTransitions(cb: *CSSBase, cascade: *css.Cascade, element: *css.Element, before: *const css.Style, after: *const css.Style) bool
/// ```
///
/// SINCE: 1.17. LVO -152.
///
/// INPUTS:
/// - `cascade` - the cascade that styled the element.
/// - `element` - the element as it was styled: `time` the time the
///   change happens at, in seconds on the page's clock; `transitions`
///   the transitions this call left it, or null.
/// - `before` - the style the element had, as it was shown: its
///   transitions in it.
/// - `after` - the style the cascade answered it now.
///
/// RESULT:
/// True while one of its transitions runs: the element is to be styled
/// again as its time goes on.
///
/// BEHAVIOR:
/// The transitions done by `time` end. With `before` the same as `after`
/// that is all; otherwise those of properties `after`'s
/// `transition-property` no longer names are cancelled, and each
/// property it names (`all` every one that animates, a shorthand its
/// longhands) whose value changed starts one from its value in `before`
/// to that in `after`, after `transition-delay`, over
/// `transition-duration`, eased by `transition-timing-function` - but
/// where the two are not interpolated and `transition-behavior` is not
/// `allow-discrete`, where its duration and delay together are not more
/// than 0, and for a property one of `after`'s animations gives (CSS
/// Animations 1 §4: an animation's change starts none). A transition
/// still running goes on while its end is the property's value; one
/// whose property changed again is replaced, by one from where it was,
/// a reversal shortened as much as the one before had run (CSS
/// Transitions 1 §3's reversing shortening factor). `element.transitions`
/// is made, changed, or given back when none is left.
///
/// The cascade shows each transition when it styles the element: at
/// `element.time`, between its two values, while the value the element
/// would have without it is still its end; before its delay is over its
/// first value (a transition fills backwards). Transitions are put over
/// animations and every declaration (CSS Cascade 5 §6.1).
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The transitions are the library's, the values they go between
/// copied: they outlive the styles, and a `ResetCascade`. They are given
/// back by this call once none is left, or with `FreeTransitions` -
/// before the cascade is disposed of.
///
/// NOTES:
/// It runs on the cascade's own stack, through exec's `StackRun`. A
/// value with a calculation or a gradient in it is not copied: such a
/// property does not transition. Without the memory for one, no
/// transition starts. An element first styled transitions from its
/// starting style: styled before with `css.ElementFlags.starting_style`,
/// as `@starting-style` rules hold for it.
///
/// BUGS:
/// Transforms of different functions are not mixed through a matrix;
/// they go over half way.
///
/// SEE ALSO:
/// `FreeTransitions`, `StyleElement`, `RestartCascade`
///
/// EXAMPLES:
/// ```zig
/// element.time = clock.seconds();
/// const now = styleAgain(node);
/// if (cb.StartTransitions(cascade, &element, node.style, now)) schedule(node);
/// node.style = now;
/// ```
pub fn StartTransitions(cb: *CSSBase, cascade: *css.Cascade, element: *css.Element, before: *const css.Style, after: *const css.Style) bool {
    return _base.onCascadeStack(cb, cascade, startTransitions, .{ _base.cascadeOf(cascade), element, before, after });
}

fn startTransitions(c: *style.cascade.Cascade, element: *css.Element, before: *const css.Style, after: *const css.Style) bool {
    return c.startTransitions(element, before, after) catch (element.transitions != null);
}
