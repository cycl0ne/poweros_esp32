// SPDX-License-Identifier: MIT
//! StyleElement: an element entered and styled.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// The element reached: matched, cascaded and computed against the one
/// it is in; null without the memory.
///
/// SYNOPSIS:
/// ```zig
/// fn StyleElement(cb: *CSSBase, cascade: *css.Cascade, element: *const css.Element) ?*const css.Style
/// ```
///
/// SINCE: 1.0. LVO -60.
///
/// INPUTS:
/// - `cascade` - the cascade, its sheets added.
/// - `element` - the element, as the caller's tree has it: its name and
///   namespace, id, classes and attributes; its `style` attribute and its
///   presentational hints, each a `css.Declarations`; its state (hover,
///   focus, checked ...); its place among its siblings and among those of
///   its name, and how many there are; its language; the marks of the
///   walk that looked ahead; for a size container laid out, its
///   content box (`container_width`, `container_height` and
///   `flags.container_laid`, 1.15); and since 1.25 the shadow tree it
///   hosts (`shadow_tree`), and whether it is put in the slot it is
///   entered in (`flags.slotted`).
///
/// RESULT:
/// The element's computed style; null when there was not the memory for
/// it, and in a walk that looks ahead (`MarkElement`), which makes no
/// style.
///
/// BEHAVIOR:
/// The element is a child of the one entered last and not yet left, or
/// a root when none is open; it comes after the siblings left before it.
/// It is matched against every rule of the sheets of its tree (1.25: the
/// page's of the document, or of the shadow tree it is in, and the
/// system's and the user's); one that hosts a shadow tree by that tree's
/// `:host` rules too, one put in a slot by `::slotted()`, a part by
/// `::part()` (`EnterShadowTree`). The rules that apply are put in order
/// as CSS Cascade 5 and 6 order them - origin and importance, context
/// (the tree a rule is of), the `style` attribute, layer, nearness of
/// scope, specificity, order -, and for each property the value on top
/// wins, `revert`, `revert-layer` and `revert-rule` looking further
/// down. Logical properties go to the sides the element's writing mode
/// and direction make them. Custom properties are worked out and `var()`
/// put in, a cycle invalid; one registered by `@property` is computed as
/// its syntax says once the element's font and colour are - `2em` the
/// pixels of the element's font -, and that computed value is what its
/// children inherit and `var()` puts in. The style's `custom` group holds
/// them all, sorted by name. The values are computed against the
/// parent's style, inherited where nothing is declared and the property
/// inherits, initial where it does not.
///
/// Since 1.15 a rule under `@container` applies where its condition
/// holds for the element: each condition of its list asks the nearest
/// element above it with the name it gives, and a size container
/// (`container-type`) on each axis its query asks the size of - its
/// content box as given when it was entered -; `style()` asks that
/// element's custom properties. The `cq` units are of the nearest size
/// container above the element on their axis, the small viewport's
/// without. A query or unit that asks a container not yet laid out is
/// unknown, or the small viewport's, and the style's
/// `containment.queried` says it asked: the caller styles the element
/// again once the container is laid out.
///
/// Since 1.26 MathML Core's properties are computed - `math-depth`,
/// `math-style` and `math-shift` (`css.Text`) - and `font-size: math`
/// scales the parent's size from its `math-depth` to the element's, by
/// the scales of the parent's font's MATH table the font hook gives
/// (0.71 a level without them). `display: math` and `block math` are
/// kept on an element of MathML's namespace (`namespace`); on any other
/// element, and on a pseudo-element, they compute to `inline` and
/// `block`. A math box's children are blocks, as a flex box's are -
/// `block math` for `math` -, as Blink has them.
///
/// CONTEXT:
/// - Waits: only if the font hook waits.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The style is the cascade's, its custom properties' names and values
/// too: it lasts until `ResetCascade` or `DisposeCascade`, and must not
/// be changed. Each group of it is shared with every element whose
/// values in that group are the same, so two styles may be compared
/// group by group by their pointers. The element
/// and its strings are read here; those the selectors of later elements
/// look at are kept by the cascade until the element's parent is left.
///
/// NOTES:
/// Every StyleElement is followed by its LeaveElement, also when it
/// answered null.
///
/// It runs on the cascade's own stack, through exec's `StackRun`: of
/// the caller's it takes no more than the call. The font hook is called
/// there too.
///
/// In the walk after `StyleAheadTagList` (1.30), an element with
/// `flags.ordered` whose `order` was styled ahead is answered that style
/// without being matched again; the element gathered stands for it in
/// the walk, so of the element no more than `order`, `flags`, `style`,
/// `hints`, `transitions`, `time` and the animation times are read.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `LeaveElement`, `StylePseudo`, `MarkElement`, `CascadeUsesHas`,
/// `ParseDeclarations`
///
/// EXAMPLES:
/// ```zig
/// fn walk(cb: *CSSBase, cascade: *css.Cascade, node: *Node) void {
///     node.style = cb.StyleElement(cascade, &node.element);
///     for (node.children) |child| walk(cb, cascade, child);
///     cb.LeaveElement(cascade);
/// }
/// ```
pub fn StyleElement(cb: *CSSBase, cascade: *css.Cascade, element: *const css.Element) ?*const css.Style {
    return _base.onCascadeStack(cb, cascade, styleElement, .{ _base.cascadeOf(cascade), element });
}

fn styleElement(c: *style.cascade.Cascade, element: *const css.Element) ?*const css.Style {
    return c.enter(element) catch null;
}
