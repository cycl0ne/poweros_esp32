// SPDX-License-Identifier: MIT
//! CounterStyle: the counter style a name names for a cascade.

const std = @import("std");
const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// The counter style a `list-style-type`, a `counter()` or a
/// `counters()` names: what a list item's marker and a counter's text are
/// written in.
///
/// SYNOPSIS:
/// ```zig
/// fn CounterStyle(cb: *CSSBase, cascade: *css.Cascade, name: [*:0]const u8) ?*const css.CounterStyle
/// ```
///
/// SINCE: 1.41. LVO -176.
///
/// INPUTS:
/// - `cascade` - the cascade, with its sheets added.
/// - `name` - the style's name as a computed style holds it
///   (`css.ListStyleType.name`, `css.ContentItem.style`): a predefined
///   style's in lower case, an author's as written, or a `symbols()`
///   function.
///
/// RESULT:
/// The style, its `extends` and its fallbacks worked out; null for a
/// name nothing defines - `none` too -, which the caller writes as
/// `decimal`, and without the memory.
///
/// BEHAVIOR:
/// As CSS Counter Styles 3 and Chrome 159 have it. The style is the
/// sheets' `@counter-style` rule of the name that holds - at the top of
/// a sheet or in `@media`, `@supports` and `@layer` whose conditions
/// hold, a shadow tree's left out - in the strongest layer, of those the
/// last, whose system can do with its symbols: at least one for
/// `cyclic`, `fixed` and `symbolic` (the system a rule names none of),
/// two for `numeric` and `alphabetic`, an additive symbol for
/// `additive`, none of either for `extends`. Else it is the predefined
/// style of the name, as Blink defines them: CSS Counter Styles 3 §6
/// and §7 with `square` U+25A0, the Japanese styles additive, the
/// Chinese and Korean longhand styles and Ethiopic numbering by their
/// algorithms over every value, `hebrew` (0 to 999999), `armenian`,
/// `upper-armenian` and `lower-armenian` (1 to 99999999) by Blink's,
/// and `ethiopic-halehame`,
/// `ethiopic-halehame-am`, `-ti-er`, `-ti-et`, `hangul`,
/// `hangul-consonant` and `urdu`. A rule may not define `none`,
/// `decimal`, `disc`, `square`, `circle`, `disclosure-open` nor
/// `disclosure-closed`; it may another predefined style.
///
/// A descriptor that does not read is as if it were not written; of two
/// the later counts. `extends` takes the extended style's system,
/// symbols and the descriptors the rule does not write; a style nothing
/// defines is `decimal`, and styles whose `extends` go round in a loop
/// all extend `decimal`. `fallback` is followed from the style on: each
/// style of the chain a copy of its own, the chain ended - `fallback`
/// null - by `decimal`, by a name nothing defines, and by a style met
/// again in it. A `symbols()` function is the anonymous style of §6.1:
/// its system, `symbolic` where it names none; its strings; no prefix
/// and a space after; `fixed` from 1; the fallback decimal.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The style is the cascade's: it stays until the sheets are put in
/// order again - `AddSheet`, `AddSelector`, `ResetCascade` with a screen
/// of other media or quirks - or the cascade is disposed of. `name` stays
/// the caller's.
///
/// NOTES:
/// It runs on the cascade's own stack, through exec's `StackRun`. A
/// predefined style is read the first time it is asked for, and a style
/// once worked out is answered again from what was kept.
/// `symbol_marker` is set for `disc`, `circle`, `square`,
/// `disclosure-open` and `disclosure-closed`, and for a rule that
/// extends one of the two triangles, as Chrome 159 paints their markers
/// as shapes; not for a rule that extends `disc`, `circle` or `square`,
/// whose markers Chrome writes as text. `speak_as` is the descriptor's,
/// `auto` where neither the rule nor what it extends writes one.
///
/// BUGS:
/// `speak-as` naming a style is answered `auto`.
///
/// SEE ALSO:
/// `css.CounterStyle`, `css.ListStyleType`, `css.ContentItem`
///
/// EXAMPLES:
/// ```zig
/// const name = std.mem.span(item_style.list.list_style_type.name);
/// if (cb.CounterStyle(cascade, name)) |cs| {
///     // cs.prefix, the representation of the value, cs.suffix
/// } else {
///     // decimal
/// }
/// ```
pub fn CounterStyle(cb: *CSSBase, cascade: *css.Cascade, name: [*:0]const u8) ?*const css.CounterStyle {
    return _base.onCascadeStack(cb, cascade, counterStyle, .{ _base.cascadeOf(cascade), name });
}

fn counterStyle(c: *style.cascade.Cascade, name: [*:0]const u8) ?*const css.CounterStyle {
    return c.counterStyle(std.mem.span(name)) catch null;
}
