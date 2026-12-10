// SPDX-License-Identifier: MIT
//! StateEffects: whose styles a change of an element's states may
//! change.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// The elements whose styles a change of some states of an element may
/// change, by the rules of the cascade's sheets: for a program that
/// gives an element a state - the pointer over it, the focus - and
/// styles again only what that reaches.
///
/// SYNOPSIS:
/// ```zig
/// fn StateEffects(cb: *CSSBase, cascade: *css.Cascade, element: *const css.Element, states: *const css.ElementState) u32
/// ```
///
/// SINCE: 1.14. LVO -144.
///
/// INPUTS:
/// - `cascade` - the cascade, with its sheets added.
/// - `element` - the element whose states change, described as for
///   `StyleElement`: its name, id, classes and attributes are read, its
///   own states not.
/// - `states` - the states that change, each given otherwise than
///   `css.ElementState`'s default: `hover`, `focus` ... true, `defined`
///   false.
///
/// RESULT:
/// `css.CSSSE_*` or'd: `CSSSE_SELF` the element and its
/// pseudo-elements, `CSSSE_DESCENDANTS` the elements inside it,
/// `CSSSE_SIBLINGS` its later siblings and those inside them,
/// `CSSSE_ANCESTORS` elements above it or before it - any element of the
/// tree. 0 where no rule's style can change with them. All four without
/// the memory to put the sheets in order.
///
/// BEHAVIOR:
/// The sheets are put in order here if they were not yet, and the first
/// call finds, among the selectors of the rules that hold, each compound
/// that tests one of the states with a pseudo-class (`:hover`,
/// `:focus-within`, `:checked` ...; `:read-only` and `:any-link` test
/// `read_write` and `link`), in the selector itself, in a list one of
/// its compounds holds (`:is()`, `:not()`, `:nth-child(... of S)`) or
/// through `&` in the rule it is nested in.
///
/// A compound answers when the element may match it: its name, id,
/// classes and attributes' names are those the compound names, in any
/// case - its own, and those of a subject of its `:is()` and `:where()`
/// and of the rule `&` names -, its other pseudo-classes taken to match.
/// The subject of a selector in `:is()`, `:not()`, `:where()` or in the
/// rule `&` names is of the same element as the compound that holds it,
/// which the element must then match too.
///
/// What it answers is what an element it matches reaches: itself where
/// it is the selector's subject, what is inside it where a descendant
/// or child combinator follows it, its later siblings where a sibling
/// combinator does; in a list a compound holds, what that compound
/// reaches where it is the list's subject, and in `:nth-child(... of S)`
/// the later siblings too. A compound in `:has()`, in
/// `:nth-last-child(... of S)`, in `@scope`'s roots and limits or in
/// `::cue()` reaches any element - an element above the one it matches,
/// or before it, may be styled by it -: `CSSSE_ANCESTORS` and the rest.
///
/// The rules of every shadow tree are asked (1.25), the element taken to
/// be in any of them. What stands before `::part()` and `::slotted()` is
/// of the host or the slot - its states reach what that holds in the
/// flat tree, `CSSSE_DESCENDANTS`, the parts and the elements put in the
/// slot -; what follows `::part()` and the compound in `::slotted()` are
/// of the element they reach, which a state of its own reaches as a
/// subject's. `:host()`'s compound is of the host, `:host-context()`'s
/// of the host or an element above it: what that holds too.
///
/// The answer may name more than changes - a rule whose other
/// conditions do not hold for the element -, never less, for the rules
/// that hold now: added sheets, or a screen of other media
/// (`ResetCascade`), are asked about again.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing the caller gives is kept. What the first call finds is the
/// cascade's until its sheets are put in order again.
///
/// NOTES:
/// It runs on the cascade's own stack, through exec's `StackRun`; it may
/// be called between walks, or in one. html.library 1.9 styles again,
/// for a state the user gives an element, only the elements this
/// answers for - `CSSSE_ANCESTORS` the whole page.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `StyleElement`, `css.ElementState`
///
/// EXAMPLES:
/// ```zig
/// const link = css.Element{ .name = "a", .attribute_count = 1, .attributes = &.{.{ .name = "href", .value = "/" }} };
/// const reach = cb.StateEffects(cascade, &link, &.{ .hover = true });
/// if (reach & css.CSSSE_ANCESTORS != 0) restyleAll() else if (reach != 0) restyleFrom(link, reach);
/// ```
pub fn StateEffects(cb: *CSSBase, cascade: *css.Cascade, element: *const css.Element, states: *const css.ElementState) u32 {
    return _base.onCascadeStack(cb, cascade, stateEffects, .{ _base.cascadeOf(cascade), element, states.* });
}

fn stateEffects(c: *style.cascade.Cascade, element: *const css.Element, states: css.ElementState) u32 {
    return c.stateEffects(element, states) catch (css.CSSSE_SELF | css.CSSSE_DESCENDANTS | css.CSSSE_SIBLINGS | css.CSSSE_ANCESTORS);
}
