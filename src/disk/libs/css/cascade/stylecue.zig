// SPDX-License-Identifier: MIT
//! StyleCue: a node of a WebVTT cue of the media element entered last.

const std = @import("std");
const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// A node of a WebVTT cue of the media element entered last - its `c`,
/// `i`, `b`, `u`, `v`, `lang`, `ruby` or `rt` - styled by the `::cue()`
/// rules, over `parent`.
///
/// SYNOPSIS:
/// ```zig
/// fn StyleCue(cb: *CSSBase, cascade: *css.Cascade, node: *const css.Element, parent: *const css.Style) ?*const css.Style
/// ```
///
/// SINCE: 1.31. LVO -168.
///
/// INPUTS:
/// - `cascade` - the cascade, the `<video>` or `<audio>` whose cue it is
///   entered and not yet left.
/// - `node` - the node as the selectors see it: `name` its tag (`c`,
///   `i`, `b`, `u`, `v`, `lang`, `ruby` or `rt`), `namespace` the empty
///   string - a cue's nodes are in none -, its classes, the cue's
///   identifier as its `id`, a `v`'s voice as its `voice` attribute and
///   a `lang`'s language as its `lang`, the language it is in as
///   `lang` too where it is inside a `lang`, and in `state` whether the
///   film has passed its time (`past`) or has yet to reach it
///   (`future`). `index`, `count`, `type_index` and `type_count` its
///   place among its siblings, for `:first-child` and its kin; nothing
///   else of it is read. Its strings need last only the call.
/// - `parent` - the style it inherits from: its cue's root - the
///   style `StyleOver` gave `CSSPE_CUE` - or the node it is in.
///
/// RESULT:
/// Its computed style; null with no element entered, in a walk that
/// looks ahead (`MarkElement`) or gathers (`GatherElement`), and without
/// the memory. A node no rule names is styled all the same: it inherits
/// from `parent`, the rest initial.
///
/// BEHAVIOR:
/// The rules matched are those whose selector ends in `::cue()`, whose
/// compound in it matches the node and whose part before it matches the
/// element entered last, as Blink matches them: `video::cue(b)`,
/// `::cue(.yellow)`, `::cue(v[voice="Esme"])`, `::cue(:past)`. `::cue`
/// with no compound styles a cue's root, not its nodes: `StylePseudo`
/// and `StyleOver` with `CSSPE_CUE` answer it. `::cue(*)` and
/// `::cue(#id)` match every node of the cue, not its root; `:root` none.
/// They are cascaded as an element's rules are - origins, layers,
/// `!important`, specificity, order - and take only what a cue takes,
/// as Chrome applies it: `color`, `opacity`, `visibility`, the text's
/// decorations and `text-shadow`, the backgrounds, the outline,
/// `font-family`, `font-size`, `font-style`, `font-weight` and
/// `font-stretch` (not `font-variant`), `line-height` and `white-space`;
/// declarations of any other property are passed over, as they are on
/// `::cue`.
///
/// Since 1.33 the rules of the sheets `AttachCueSheets` attached to the
/// element's cues are cascaded with the page's, where a style
/// attribute's declarations stand, what is before their `::cue` matched
/// against an element with no name outside the tree.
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
/// It runs on the cascade's own stack, through exec's `StackRun`, as
/// `StyleElement` does. A node is matched alone: `::cue()` takes a
/// compound, never a combinator, so nothing above it is asked.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `StylePseudo`, `StyleOver`, `AttachCueSheets`, `css.CSSPE_CUE`,
/// `css.ElementState`
///
/// EXAMPLES:
/// ```zig
/// // <video> entered; a cue "<b.loud>Hi</b>" of identifier "c1".
/// const root = cb.StyleOver(cascade, css.CSSPE_CUE, 0, container_style).?;
/// const classes = [_][*:0]const u8{"loud"};
/// const b = css.Element{ .name = "b", .namespace = "", .id = "c1", .classes = &classes, .class_count = 1 };
/// const bold = cb.StyleCue(cascade, &b, root);
/// ```
pub fn StyleCue(cb: *CSSBase, cascade: *css.Cascade, node: *const css.Element, parent: *const css.Style) ?*const css.Style {
    return _base.onCascadeStack(cb, cascade, styleCue, .{ _base.cascadeOf(cascade), node, parent });
}

fn styleCue(c: *style.cascade.Cascade, node: *const css.Element, parent: *const css.Style) ?*const css.Style {
    return c.styleCue(node, parent) catch null;
}
