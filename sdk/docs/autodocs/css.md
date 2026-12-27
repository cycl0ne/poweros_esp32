# css.library

css.library's functions: style sheets read, matched against the
elements a program walks it through, and cascaded into each one's
computed style (sdk.css). Open it with OpenLibrary("css.library", 1).

Generated from the source by `./zig build autodoc`.

## Index

- [AddSelector](#addselector) - A selector list whose questions about what comes after an element the walk that looks ahead answers with the sheets', so that `MatchSelector` answers them.
- [AddSheet](#addsheet) - A sheet added after those added before it; false without the memory.
- [AttachCueSheets](#attachcuesheets) - The sheets of a WebVTT track - its file's `STYLE` blocks - attached to the cues of the element entered last until it is left or this is called again: `StyleCue`, and `StylePseudo` and `StyleOver` with `CSSPE_CUE`, cascade their rules where a style attribute's declarations stand.
- [CalcValue](#calcvalue) - A calculation of a style worked out, its percentages of `basis`, in pixels.
- [CalcValueWith](#calcvaluewith) - A calculation of a style worked out as `CalcValue` does, its `anchor()` and `anchor-size()` functions answered by the layout.
- [CascadeMarkWords](#cascademarkwords) - The words of marks each element keeps for the walk that looks ahead.
- [CascadeUsesHas](#cascadeuseshas) - Whether the sheets added ask what only a look ahead tells - `:has()` and the like -, or the selectors added, so that a tree is walked twice.
- [CounterStyle](#counterstyle) - The counter style a `list-style-type`, a `counter()` or a `counters()` names: what a list item's marker and a counter's text are written in.
- [CreateCascadeTagList](#createcascadetaglist) - A cascade for a screen; null without the memory.
- [DisposeCascade](#disposecascade) - A cascade and every style it made given back; its sheets stay the caller's. Null does nothing.
- [DisposeDeclarations](#disposedeclarations) - A declaration block given back. Null does nothing.
- [DisposeSelector](#disposeselector) - A selector list given back. Null does nothing.
- [DisposeSheet](#disposesheet) - A sheet given back with the sheets imported into it. Null does nothing.
- [EnterShadowTree](#entershadowtree) - A shadow tree entered: the elements styled until it is left are its, the selectors see nothing outside it, and its top elements inherit from its host.
- [FontFace](#fontface) - A face of the cascade's `@font-face` rules: the fonts a page brings, for the program to fetch and to match the families of `css.Font` against before the system's.
- [FreeTransitions](#freetransitions) - An element's transitions given back: for a program that drops the element, or the page, while some still run.
- [GatherElement](#gatherelement) - The element reached in a walk that gathers, kept with its declarations for `StyleAheadTagList` to style.
- [ImportSheet](#importsheet) - The sheet the caller fetched for a sheet's `index`-th @import, which the sheet then holds; false past the last.
- [LeaveElement](#leaveelement) - The element entered last and not yet left, left, once its children are done.
- [LeaveShadowTree](#leaveshadowtree) - The shadow tree entered last and not yet left, left: the walk goes on where it was entered.
- [MarkElement](#markelement) - The element reached in the walk that looks ahead: its answers to the sheets' questions about what comes after it set in its marks.
- [MatchMediaA](#matchmediaa) - Whether a media query list holds for the screen the cascade was made with: its width and height, its colour scheme, its dots per inch, the font size its `em` is.
- [MatchSelector](#matchselector) - Whether the element entered last is one the selector list names.
- [ParseColour](#parsecolour) - A CSS colour into `colour` as 0xAARRGGBB in sRGB; false when the text is none.
- [ParseDeclarations](#parsedeclarations) - A declaration block on its own - a `style` attribute, an element's presentational hints - read; null without the memory.
- [ParseHints](#parsehints) - An element's presentational hints - SVG's presentation attributes, the values HTML's and MathML's attributes map to (`math-depth: add(1)` for `scriptlevel="+1"`, since 1.26) - read into a declaration block, each value on its own as its property's.
- [ParseSelector](#parseselector) - A selector list read on its own; null when it is none or without the memory.
- [ParseSheetTagList](#parsesheettaglist) - `length` bytes of CSS read into a sheet; null without the memory.
- [ResetCascade](#resetcascade) - The styles given back and the walk begun again, the sheets kept, the settings changed by the tags given.
- [RestartCascade](#restartcascade) - The walk begun again, the styles the cascade answered kept: for a program that styles some elements of a tree again - those a state reaches (`StateEffects`) - while what it made of the old styles still holds them.
- [ScopeElement](#scopeelement) - The element entered last made `:scope` to `MatchSelector` until it is left.
- [SheetImport](#sheetimport) - The address of a sheet's `index`-th @import, from 0, as the sheet writes it; null past the last.
- [SourceSizeA](#sourcesizea) - The width a `sizes` attribute gives a picture on the cascade's screen, in CSS pixels, as HTML's 4.8.4.3.11 reads the attribute.
- [StartTransitions](#starttransitions) - An element's transitions kept up as its style changes (CSS Transitions 1 §3): for a program that styles an element again - a state changed, a class, the page's size - and is to show its values going over from the old style to the new.
- [StateEffects](#stateeffects) - The elements whose styles a change of some states of an element may change, by the rules of the cascade's sheets: for a program that gives an element a state - the pointer over it, the focus - and styles again only what that reaches.
- [StyleAheadTagList](#styleaheadtaglist) - The elements gathered since the walk began styled on the cascade's workers, and the walk begun again to be answered from them.
- [StyleCue](#stylecue) - A node of a WebVTT cue of the media element entered last - its `c`, `i`, `b`, `u`, `v`, `lang`, `ruby` or `rt` - styled by the `::cue()` rules, over `parent`.
- [StyleElement](#styleelement) - The element reached: matched, cascaded and computed against the one it is in; null without the memory.
- [StyleOver](#styleover) - The element entered last styled again (`CSSPE_NONE`) or its `::before`, `::after`, `::selection` or `::target-text`, or the `::first-line` or `::first-letter` of the element `up` levels above it, as if what it inherits came from `parent`.
- [StylePositionTry](#stylepositiontry) - The element entered last styled with the `index`th option of its `position-try-fallbacks`: what the layout tries where the box overflows its containing block.
- [StylePseudo](#stylepseudo) - A pseudo-element of the element entered last (CSSPE_BEFORE ...); null when it makes none.
- [SystemColour](#systemcolour) - A system colour as the element styled `element` has it: the cascade's palette, light or dark as the element's colour scheme is used.

## AddSelector

A selector list whose questions about what comes after an element the walk that looks ahead answers with the sheets', so that `MatchSelector` answers them.

**SYNOPSIS**

```zig
fn AddSelector(cb: *CSSBase, cascade: *css.Cascade, selector: *const css.Selector) bool
```

**SINCE**

1.3. LVO -116.

**INPUTS**

- `cascade` - the cascade.
- `selector` - what `ParseSelector` answered.

**RESULT**

True, or false when there was not the memory to add it.

**BEHAVIOR**

`:has()`, and `:nth-last-child()` and `:nth-last-of-type()` with
`of`, ask what comes after an element, which only the walk that
looks ahead (`MarkElement`) learns. A selector list added here asks
them in that walk as the sheets' rules do: `CascadeUsesHas` says
true, `CascadeMarkWords` counts its questions, and in the walk that
styles after it `MatchSelector` answers them from the marks. A list
that asks nothing ahead is matched without, and adding it does
nothing; one added twice counts once. A program finds what
`querySelectorAll()` would find, `:has()` and all, by adding the
list, walking the tree twice when `CascadeUsesHas` says so, and
asking `MatchSelector` after each `StyleElement` of the second walk.
A list added after the walk that looks ahead counts from the next
one on.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The selector stays the caller's, and must last until the cascade is
given back; it is not changed. One selector may be added to several
cascades, of several tasks.

**NOTES**

It runs on the cascade's own stack, through exec's `StackRun`: of
the caller's it takes no more than the call.

**BUGS**

None known.

**SEE ALSO**

`ParseSelector`, `MatchSelector`, `CascadeUsesHas`, `MarkElement`,
`AddSheet`

**EXAMPLES**

```zig
const query = cb.ParseSelector(text, text.len) orelse return error.NoSelector;
if (!cb.AddSelector(cascade, query)) return error.NoMemory;
if (cb.CascadeUsesHas(cascade)) {
    giveMarks(root, cb.CascadeMarkWords(cascade));
    markTree(cascade, root); // MarkElement ... LeaveElement
    cb.ResetCascade(cascade, null);
}
findIn(cascade, root, query); // StyleElement, MatchSelector, LeaveElement
```

## AddSheet

A sheet added after those added before it; false without the memory.

**SYNOPSIS**

```zig
fn AddSheet(cb: *CSSBase, cascade: *css.Cascade, sheet: *css.Sheet) bool
```

**SINCE**

1.0. LVO -52.

**INPUTS**

- `cascade` - the cascade.
- `sheet` - a sheet, with its imports handed in.

**RESULT**

True, or false when there was not the memory to add it.

**BEHAVIOR**

The sheets count in the order they were added, each after its
imports: of two rules of the same origin, layer, nearness of scope
and specificity, the later one wins. The sheet's origin
(`CSSA_Origin`) puts it among the system's, the user's or the page's,
whatever the order. Its layers join those of the same name in the
other sheets of its origin. A sheet added after elements were styled
counts from the next element on; a page restyled with it is walked
again after `ResetCascade`.

Since 1.25 a page's sheet is of the tree its `CSSA_Tree` names: the
document's, or a shadow tree's, whose elements alone it styles - its
host with `:host`, the elements put in its slots with `::slotted()`,
the parts of its hosts' trees with `::part()` (`EnterShadowTree`) -,
its layers joining those of the page's sheets of that tree alone. The
system's and the user's sheets style every tree.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The sheet stays the caller's, and must last until the cascade is
given back; it is not changed. One sheet may be added to several
cascades, of several tasks.

**NOTES**

It runs on the cascade's own stack, through exec's `StackRun`: of
the caller's it takes no more than the call.

**BUGS**

None known.

**SEE ALSO**

`CreateCascadeTagList`, `ParseSheetTagList`, `ImportSheet`

**EXAMPLES**

```zig
if (!cb.AddSheet(cascade, system_sheet)) return error.NoMemory;
if (!cb.AddSheet(cascade, page_sheet)) return error.NoMemory;
```

## AttachCueSheets

The sheets of a WebVTT track - its file's `STYLE` blocks - attached to the cues of the element entered last until it is left or this is called again: `StyleCue`, and `StylePseudo` and `StyleOver` with `CSSPE_CUE`, cascade their rules where a style attribute's declarations stand.

**SYNOPSIS**

```zig
fn AttachCueSheets(cb: *CSSBase, cascade: *css.Cascade, sheets: ?[*]const *css.Sheet, count: u32) bool
```

**SINCE**

1.33. LVO -172.

**INPUTS**

- `cascade` - the cascade, the `<video>` whose track it is entered
  and not yet left.
- `sheets` - the track's sheets (`ParseSheetTagList`), in the order
  of its file; null with `count` 0.
- `count` - how many; 0 attaches none, and lets those attached
  before go.

**RESULT**

True where they are attached; false with no element entered, in a
walk that looks ahead (`MarkElement`) or gathers (`GatherElement`),
and without the memory - none attached then.

**BEHAVIOR**

As Chrome cascades a track's rules (Blink's `MatchVTTRules`): the
author's, matched after the page's `::cue` and `::cue()` rules, with
the bit a style attribute sets. So for a cue's root and its nodes,
from the weakest up: the user agent's sheet; the page's rules -
layered, then unlayered, by specificity - `::cue()`'s compound adds
none -, then order; the track's; the page's `!important` - unlayered,
then layered -; the track's `!important`; the user agent's
`!important`. A track's rule set wins over a page's whatever its
layer and specificity, and loses to a page's `!important` - but for
its own `!important`.

The track's rules are in one level: every `@layer` of theirs is
passed over, their rules in none - `revert-layer` in them goes back
to the page's rules -, and among them the higher specificity wins,
then the later sheet, then the later rule. `revert` goes back to the
user agent's: they are the page's origin. `@media` and `@supports`
are asked as the page's are; a rule under `@container` is asked of
each cue, as the page's `::cue` rules are; those under `@scope` or
`@starting-style` are left out, and `@import`, `@font-face`,
`@property` and `@keyframes` are not read. A sheet's own
`CSSA_Origin` and `CSSA_Tree` are not read: its rules are cascaded
as the page's, in the media element's tree.

Their rules' subjects are `::cue` and `::cue()`, as the page's; what
is before `::cue` is matched against an element with no name, in no
namespace and outside the tree - not the root, with no parent, no
siblings and no children -, as Chrome matches it: `video::cue` and
`:root::cue` match nothing there, `::cue`, `*::cue`,
`:not(video)::cue`, `:empty::cue` and `:first-child::cue` match;
`:has()` matches nothing.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The sheets stay the caller's: they must last until the element is
left or this is called again. The styles made of them are the
cascade's, as `StyleElement`'s are; they hold nothing of the sheets.

**NOTES**

It runs on the cascade's own stack, through exec's `StackRun`, as
`StyleElement` does. Call it once for a track, before its cues are
styled, and again for the next track of the same element; its rules
are filed once then, not for each cue. A cue's root or node styled
with rules of a track is not shared with another's style.

**BUGS**

None known.

**SEE ALSO**

`StyleCue`, `StylePseudo`, `StyleOver`, `css.CSSPE_CUE`,
`ParseSheetTagList`

**EXAMPLES**

```zig
// <video> entered; the track's two STYLE blocks read.
const sheets = [_]*css.Sheet{ first, second };
_ = cb.AttachCueSheets(cascade, &sheets, sheets.len);
const root = cb.StyleOver(cascade, css.CSSPE_CUE, 0, display_style).?;
const bold = cb.StyleCue(cascade, &b, root);
_ = cb.AttachCueSheets(cascade, null, 0);
```

## CalcValue

A calculation of a style worked out, its percentages of `basis`, in pixels.

**SYNOPSIS**

```zig
fn CalcValue(cb: *CSSBase, calc: *const css.Calc, basis: f32) f32
```

**SINCE**

1.0. LVO -100.

**INPUTS**

- `calc` - the `expression` of a length a style holds where its two
  numbers cannot (`kind` `.expression`): `min(10%, 3em)`,
  `clamp(1rem, 2.5vw + 1%, 2rem)`, a `round()` of a percentage.
- `basis` - what its percentages are of, in pixels: what the
  property's percentages refer to, as the layout knows it.

**RESULT**

The length in pixels; 0 when there was not the memory to work it
out.

**BEHAVIOR**

All but the percentages was worked out when the style was computed:
the units of the font, the root and the viewport, `var()`, the
sibling functions. What is left is worked out here with the
percentages known - a `min()` of a percentage and a length is the
smaller once the percentage is pixels -, as `LengthPercentage.of`
does for the plain sum of the two.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The calculation is the cascade's, as the style that holds it is: it
lasts until `ResetCascade` or `DisposeCascade`.

**NOTES**

A calculation no more than four nodes deep - as deep as written ones
go - is worked out on the caller's stack; a deeper one on the stack
the library reads on, 256 KiB through exec's `StackRun` - or, while
another task reads on that, on one of its own through `NewStackRun`.

**BUGS**

None known.

**SEE ALSO**

`StyleElement`

**EXAMPLES**

```zig
const width = s.box.width.value;
const px = switch (width.kind) {
    .expression => cb.CalcValue(width.expression.?, containing_width),
    else => width.of(containing_width),
};
```

## CalcValueWith

A calculation of a style worked out as `CalcValue` does, its `anchor()` and `anchor-size()` functions answered by the layout.

**SYNOPSIS**

```zig
fn CalcValueWith(cb: *CSSBase, calc: *const css.Calc, basis: f32, anchors: ?*const css.AnchorQuery) f32
```

**SINCE**

1.42. LVO -180.

**INPUTS**

- `calc` - the `expression` of a length a style holds, as for
  `CalcValue`: one of an inset, a size or a margin of a box positioned
  absolutely may hold anchor functions (`css.Position.anchored`).
- `basis` - what its percentages are of, in pixels: for an inset the
  containing block's size on the inset's axis.
- `anchors` - what the anchor functions ask of the layout: the
  function that answers, its context, and which value it is - an
  inset on `axis` (`side` 0 to 3: top, right, bottom, left), or a
  size or margin (`side` 4). Null works the calculation out as
  `CalcValue` does.

**RESULT**

The length in pixels; NaN where an anchor function with no fallback
had no anchor - the value is invalid at computed-value time, and the
layout takes the property's initial value (`auto`, or 0 for a
margin) -; 0 when there was not the memory.

**BEHAVIOR**

As CSS Anchor Positioning 1 §3 and Chrome 159 have it. Each anchor
function asks `anchors.function` once, with its anchor's name as the
style keeps it - null for `anchor()` or `anchor-size()` without one,
which is the box's default anchor (`position-anchor`) - and a
`css.AnchorAsk`: for `anchor()` the place along the anchor's box on
the axis, as a percentage of the way from its left or top edge,
`kind` `side`; for `anchor-size()` its width or height (`vertical`),
`kind` `size`. The function answers the place from the containing
block's left or top edge, or the size, in pixels; or null where the
name finds no anchor the box may use. Then the function's fallback
is taken, and with none the whole value is invalid.

The side is read as the element's writing mode and direction have
it when it was styled: `start` and `end`, `self-start`, `self-end`
and a percentage from the start on the axis's start side;
`inside` and `outside` by the inset's own side; a physical side of
the other axis - `anchor(left)` in `top` - takes the fallback.
`anchor()` in a size or margin (`side` 4) takes its fallback too,
as it is not read there. An answer for `right` and `bottom` is turned
into the distance from the containing block's right or bottom edge
(`basis` less the place).

**CONTEXT**

- Waits: only if `anchors.function` waits.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The calculation is the cascade's, as for `CalcValue`; the query and
its answers stay the caller's: an answer is read before the function
is asked again.

**NOTES**

A calculation no more than four nodes deep is worked out on the
caller's stack, a deeper one on the library's, as `CalcValue` does.

**BUGS**

`css.AnchorQuery.rtl` and `vertical_lr` are not read: the writing mode
of each anchor function is the element's as it was styled.

**SEE ALSO**

`CalcValue`, `css.AnchorQuery`, `css.Position`

**EXAMPLES**

```zig
var query = css.AnchorQuery{ .function = &anchorOf, .context = page, .axis = 1, .side = 0 };
const top = cb.CalcValueWith(s.position.inset[0].value.expression.?, cb_height, &query);
if (std.math.isNan(top)) {
    // top: auto
}
```

## CascadeMarkWords

The words of marks each element keeps for the walk that looks ahead.

**SYNOPSIS**

```zig
fn CascadeMarkWords(cb: *CSSBase, cascade: *const css.Cascade) u32
```

**SINCE**

1.0. LVO -96.

**INPUTS**

- `cascade` - the cascade, its sheets added.

**RESULT**

How many 32-bit words `css.Element.marks` points at for each element;
0 when the sheets ask nothing ahead, and when there was not the
memory to put them in order.

**BEHAVIOR**

The sheets are put in order here if they were not yet, and their
questions about what comes after an element counted: what `:has()`,
and `:nth-last-child()` and `:nth-last-of-type()` with `of`, ask. The
number holds until a sheet is added, or `ResetCascade` changes what
the media queries answer or the quirks; it is asked again before each
walk that looks ahead.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands. The words are the caller's to keep, zeroed
before each walk that looks ahead; what is in them is the library's.

**NOTES**

It runs on the cascade's own stack, through exec's `StackRun`: of
the caller's it takes no more than the call.

**BUGS**

None known.

**SEE ALSO**

`MarkElement`, `CascadeUsesHas`

**EXAMPLES**

```zig
const words = cb.CascadeMarkWords(cascade);
for (nodes) |*node| {
    node.marks = marks[node.index * words ..][0..words];
    @memset(node.marks, 0);
    node.element.marks = if (words > 0) node.marks.ptr else null;
}
```

## CascadeUsesHas

Whether the sheets added ask what only a look ahead tells - `:has()` and the like -, or the selectors added, so that a tree is walked twice.

**SYNOPSIS**

```zig
fn CascadeUsesHas(cb: *CSSBase, cascade: *const css.Cascade) bool
```

**SINCE**

1.0. LVO -56.

**INPUTS**

- `cascade` - the cascade, with its sheets added.

**RESULT**

True when a rule of a sheet added, or a selector list added with
`AddSelector` (1.3), asks about an element's descendants or later
siblings: `:has()`, or `:nth-last-child()` and `:nth-last-of-type()`
with `of`. False when none does, and when there was not the memory
to put the sheets in order.

**BEHAVIOR**

The sheets are put in order here if they were not yet. A tree is
walked once when the answer is false. When it is true, it is walked
twice: first with `MarkElement`, which learns for each element which
of the sheets' questions about what comes after it hold and sets that
in the `CascadeMarkWords` words of `css.Element.marks`, then, after
`ResetCascade`, with `StyleElement`, which reads it there. Walked once
all the same, such a selector matches no element.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

It runs on the cascade's own stack, through exec's `StackRun`: of
the caller's it takes no more than the call.

**BUGS**

None known.

**SEE ALSO**

`MarkElement`, `CascadeMarkWords`, `StyleElement`, `AddSheet`,
`AddSelector`

**EXAMPLES**

```zig
if (cb.CascadeUsesHas(cascade)) {
    giveMarks(root, cb.CascadeMarkWords(cascade));
    markTree(cascade, root); // MarkElement ... LeaveElement
    cb.ResetCascade(cascade, null);
}
styleTree(cascade, root);
```

## CounterStyle

The counter style a `list-style-type`, a `counter()` or a `counters()` names: what a list item's marker and a counter's text are written in.

**SYNOPSIS**

```zig
fn CounterStyle(cb: *CSSBase, cascade: *css.Cascade, name: [*:0]const u8) ?*const css.CounterStyle
```

**SINCE**

1.41. LVO -176.

**INPUTS**

- `cascade` - the cascade, with its sheets added.
- `name` - the style's name as a computed style holds it
  (`css.ListStyleType.name`, `css.ContentItem.style`): a predefined
  style's in lower case, an author's as written, or a `symbols()`
  function.

**RESULT**

The style, its `extends` and its fallbacks worked out; null for a
name nothing defines - `none` too -, which the caller writes as
`decimal`, and without the memory.

**BEHAVIOR**

As CSS Counter Styles 3 and Chrome 159 have it. The style is the
sheets' `@counter-style` rule of the name that holds - at the top of
a sheet or in `@media`, `@supports` and `@layer` whose conditions
hold, a shadow tree's left out - in the strongest layer, of those the
last, whose system can do with its symbols: at least one for
`cyclic`, `fixed` and `symbolic` (the system a rule names none of),
two for `numeric` and `alphabetic`, an additive symbol for
`additive`, none of either for `extends`. Else it is the predefined
style of the name, as Blink defines them: CSS Counter Styles 3 §6
and §7 with `square` U+25A0, the Japanese styles additive, the
Chinese and Korean longhand styles and Ethiopic numbering by their
algorithms over every value, `hebrew` (0 to 999999), `armenian`,
`upper-armenian` and `lower-armenian` (1 to 99999999) by Blink's,
and `ethiopic-halehame`,
`ethiopic-halehame-am`, `-ti-er`, `-ti-et`, `hangul`,
`hangul-consonant` and `urdu`. A rule may not define `none`,
`decimal`, `disc`, `square`, `circle`, `disclosure-open` nor
`disclosure-closed`; it may another predefined style.

A descriptor that does not read is as if it were not written; of two
the later counts. `extends` takes the extended style's system,
symbols and the descriptors the rule does not write; a style nothing
defines is `decimal`, and styles whose `extends` go round in a loop
all extend `decimal`. `fallback` is followed from the style on: each
style of the chain a copy of its own, the chain ended - `fallback`
null - by `decimal`, by a name nothing defines, and by a style met
again in it. A `symbols()` function is the anonymous style of §6.1:
its system, `symbolic` where it names none; its strings; no prefix
and a space after; `fixed` from 1; the fallback decimal.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The style is the cascade's: it stays until the sheets are put in
order again - `AddSheet`, `AddSelector`, `ResetCascade` with a screen
of other media or quirks - or the cascade is disposed of. `name` stays
the caller's.

**NOTES**

It runs on the cascade's own stack, through exec's `StackRun`. A
predefined style is read the first time it is asked for, and a style
once worked out is answered again from what was kept.
`symbol_marker` is set for `disc`, `circle`, `square`,
`disclosure-open` and `disclosure-closed`, and for a rule that
extends one of the two triangles, as Chrome 159 paints their markers
as shapes; not for a rule that extends `disc`, `circle` or `square`,
whose markers Chrome writes as text. `speak_as` is the descriptor's,
`auto` where neither the rule nor what it extends writes one.

**BUGS**

`speak-as` naming a style is answered `auto`.

**SEE ALSO**

`css.CounterStyle`, `css.ListStyleType`, `css.ContentItem`

**EXAMPLES**

```zig
const name = std.mem.span(item_style.list.list_style_type.name);
if (cb.CounterStyle(cascade, name)) |cs| {
    // cs.prefix, the representation of the value, cs.suffix
} else {
    // decimal
}
```

## CreateCascadeTagList

A cascade for a screen; null without the memory.

**SYNOPSIS**

```zig
fn CreateCascadeTagList(cb: *CSSBase, tags: ?[*]const utility.TagItem) ?*css.Cascade
```

**SINCE**

1.0, `CSSA_MonospaceSize` since 1.4, `CSSA_ReducedMotion`
since 1.17, `CSSA_Workers` since 1.30. LVO -44.

**INPUTS**

- `tags` - what the page is shown on:
  - `CSSA_Width`, `CSSA_Height` - the viewport in CSS pixels (1024 by
    768): `vw` and `vh`, and what media queries ask.
  - `CSSA_Scheme` - the colour scheme the user prefers, a
    `css.Scheme` (light).
  - `CSSA_Dpi` - the screen's dots per CSS inch (96: a pixel a CSS
    pixel), for `resolution`.
  - `CSSA_FontSize` - `medium` in pixels (16), what `rem` and `em`
    come to at the root.
  - `CSSA_MonospaceSize` - `medium` in pixels for a text whose
    `font-family` is `monospace` alone (13), as browsers keep it: a
    `<pre>` on a page that sets no size is 13 pixels.
  - `CSSA_Palette` - the system's colours, a `*const css.Palette`, for
    `Canvas`, `LinkText` and the rest; the library's own without it.
  - `CSSA_FontHook` - a `*const css.FontHook`, which the cascade asks
    for a font's measures: `ex`, `cap`, `ch` and `ic`, and
    `font-size-adjust`; since 1.26 for the parent's font's MATH
    scales, which `font-size: math` scales the size by. Without it
    they are CSS's fallbacks (0.71 a level of `math-depth`).
  - `CSSA_Quirks` - the document is in quirks mode (false), as its
    doctype says: ids and classes are matched in any case.
  - `CSSA_Language` - the document's language where its root names
    none (`[*:0]const u8`, none), HTTP's `Content-Language`, for
    `:lang()`.
  - `CSSA_ReducedMotion` - the user prefers less motion (false):
    `prefers-reduced-motion: reduce`.
  - `CSSA_Workers` - how many tasks may style for it at once, the
    caller's among them (1): exec's workers for `StyleAheadTagList`,
    no more than `CoreCount()`.

**RESULT**

The cascade, or null when there was not the memory for it and its
stack.

**BEHAVIOR**

A cascade puts the sheets added to it in order and walks a tree with
them: `StyleElement` as each element is entered, in document order,
`LeaveElement` once its children are done. It keeps the open
elements and the siblings before each, so every selector is matched
without calling back into the caller's tree, and the styles it made
until it is reset or given back. Media queries are asked of what the
tags say, when the first element is styled. Each cascade has a stack
of its own, 256 KiB, which every call on it runs on, through exec's
`StackRun`: styling takes no more of the caller's stack than the
call, however deep the sheets nest.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The cascade is the caller's until `DisposeCascade`, and one task's at
a time: the library holds no lock for it. The workers
`StyleAheadTagList` styles with (1.30) work for that task while it
waits for them. The palette, the hook and
the language must last as long as the cascade.

**NOTES**

The hook is called while an element is styled, on the caller's task:
it may wait for a font to be opened. It is called on the cascade's
stack, where styling leaves it more than 100 KiB; a hook that needs
more takes a stack of its own with `NewStackRun`.

**BUGS**

None known.

**SEE ALSO**

`DisposeCascade`, `AddSheet`, `StyleElement`, `ResetCascade`

**EXAMPLES**

```zig
const tags = [_]utility.TagItem{
    .{ .tag = css.CSSA_Width, .data = 800 },
    .{ .tag = css.CSSA_Height, .data = 600 },
    .{ .tag = css.CSSA_Scheme, .data = @intFromEnum(css.Scheme.dark) },
    .{},
};
const cascade = cb.CreateCascadeTagList(&tags) orelse return error.NoMemory;
defer cb.DisposeCascade(cascade);
```

## DisposeCascade

A cascade and every style it made given back; its sheets stay the caller's. Null does nothing.

**SYNOPSIS**

```zig
fn DisposeCascade(cb: *CSSBase, cascade: ?*css.Cascade) void
```

**SINCE**

1.0. LVO -48.

**INPUTS**

- `cascade` - what `CreateCascadeTagList` answered, or null.

**RESULT**

Nothing.

**BEHAVIOR**

The cascade's memory goes back: its stack, its order of the sheets,
the walk, and every `css.Style` it answered. A walk still open is closed. The
sheets added to it are left as they are.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The cascade is gone, and with it the styles it made: neither the
handle nor any style it answered may be used again. The sheets are the
caller's to give back, now that this cascade no longer points at them.

**BUGS**

None known.

**SEE ALSO**

`CreateCascadeTagList`, `DisposeSheet`

**EXAMPLES**

```zig
cb.DisposeCascade(cascade);
```

## DisposeDeclarations

A declaration block given back. Null does nothing.

**SYNOPSIS**

```zig
fn DisposeDeclarations(cb: *CSSBase, declarations: ?*css.Declarations) void
```

**SINCE**

1.0. LVO -40.

**INPUTS**

- `declarations` - what `ParseDeclarations` answered, or null.

**RESULT**

Nothing.

**BEHAVIOR**

The block's memory goes back. Styles made with it stay as they are:
they hold its values, not the block.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The block is gone: the handle must not be used again, nor handed to
`StyleElement` in an element.

**BUGS**

None known.

**SEE ALSO**

`ParseDeclarations`

**EXAMPLES**

```zig
cb.DisposeDeclarations(block);
```

## DisposeSelector

A selector list given back. Null does nothing.

**SYNOPSIS**

```zig
fn DisposeSelector(cb: *CSSBase, selector: ?*css.Selector) void
```

**SINCE**

1.0. LVO -80.

**INPUTS**

- `selector` - what `ParseSelector` answered, or null.

**RESULT**

Nothing.

**BEHAVIOR**

The list's memory goes back.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The list is gone: the handle must not be used again.

**BUGS**

None known.

**SEE ALSO**

`ParseSelector`

**EXAMPLES**

```zig
cb.DisposeSelector(selector);
```

## DisposeSheet

A sheet given back with the sheets imported into it. Null does nothing.

**SYNOPSIS**

```zig
fn DisposeSheet(cb: *CSSBase, sheet: ?*css.Sheet) void
```

**SINCE**

1.0. LVO -24.

**INPUTS**

- `sheet` - what `ParseSheetTagList` answered, or null.

**RESULT**

Nothing.

**BEHAVIOR**

The sheet's rules and memory go back, and with them every sheet
`ImportSheet` handed in for its imports, and theirs.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The sheet is gone: the handle must not be used again, nor those of the
sheets imported into it. A cascade the sheet was added to keeps
pointing at it, so the cascades go first (`DisposeCascade`).

**BUGS**

None known.

**SEE ALSO**

`ParseSheetTagList`, `ImportSheet`, `DisposeCascade`

**EXAMPLES**

```zig
cb.DisposeCascade(cascade);
cb.DisposeSheet(sheet);
```

## EnterShadowTree

A shadow tree entered: the elements styled until it is left are its, the selectors see nothing outside it, and its top elements inherit from its host.

**SYNOPSIS**

```zig
fn EnterShadowTree(cb: *CSSBase, cascade: *css.Cascade, host: ?*const css.Style) bool
```

**SINCE**

1.2. LVO -108.

**INPUTS**

- `cascade` - the cascade.
- `host` - the style of a host outside the walk, made by this cascade
  or another; null for the element entered last, or for none when no
  element is open. Null after an element whose `shadow_tree` is set
  enters that shadow tree (1.25).

**RESULT**

True; false without the memory, and the tree is not entered.

**BEHAVIOR**

The tree is walked as a document is, with `StyleElement` and
`LeaveElement`, its top elements one after another. A selector is
matched in it alone, as CSS Scoping 1 has it: its top elements have
no parent nor siblings outside it, and an element outside it is no
ancestor of one inside - a rule `g rect` does not style a `rect` at
the top of it. Its top elements inherit from the host - its values
and its custom properties - and `rem` stays of the document's root,
the top element styled last outside a shadow tree. A shadow tree may
be entered in another. In a walk that looks ahead (`MarkElement`) it
is entered the same way.

Which sheets style it (1.25): entered with null after an element
whose `css.Element.shadow_tree` is n - a page's shadow root, from a
declarative `<template shadowrootmode>` - it is tree n, styled as
Blink styles one. The page's sheets of tree n (`CSSA_Tree`) and the
user agent's and the user's style its elements, the page's of other
trees not; the host stands above its top elements to those rules,
featureless - matched by `:host`, `:host()`, `:host-context()`,
`:scope` and `:host:has()` alone, as CSS Scoping 1 says -, and tree
n's `:host` rules styled the host when it was entered. Its layers are
its own, and its `@keyframes` are for its own rules. An element with
`flags.slotted` entered in a slot of it - the slot's assigned nodes,
in the order of the slot's list - is the host's child to the rules of
the host's tree (as the page's are), its siblings there the host's
children put in slots before it; tree n's `::slotted()` styles it,
and those of the trees of the slots that slot is put in, each further
in; and it inherits from the slot. A slot of a shadow tree put in a
slot is none of that slot's `::slotted()`, as in Blink; a `slot` of
the document's is an element as any. What it holds is walked inside
it as ever, in its tree. An element of tree n with a `part` attribute is
styled by the `::part()` rules of the tree the host is in - and of
tree n, after `:host` -, and through each host whose `exportparts`
passes the name on, by those of the trees further out. The rules of
each tree are a context of CSS Cascade 5 §6.1: of the page's normal
declarations the further out win, of its important ones the further
in; the style attribute is of its element's tree. Entered with a host
style, or after an element whose `shadow_tree` is 0, the tree is
styled by the sheets of the tree it is entered in, with nothing above
it: SVG 2 styles what a `use` draws so, as a shadow tree of the
`use`.

A caller walks a page in the flat tree's order: `StyleElement` of the
host with its `shadow_tree` set; `EnterShadowTree` with null; the
tree's elements; at each slot its assigned elements with
`flags.slotted` - a slot put in another slot too - and what they hold,
or else the slot's own children; `LeaveElement` of each,
`LeaveShadowTree`, and `LeaveElement` of the host. A walk that looks
ahead goes the same way with `MarkElement`, the same flags set.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

`host` is read here and must stay until the tree is left; its custom
properties are copied.

**NOTES**

It runs on the cascade's own stack, through exec's `StackRun`: of
the caller's it takes no more than the call. `LeaveShadowTree` pairs
with it however it answered: after false it does nothing.

A tree's number is the caller's, from 1, the same in its sheets'
`CSSA_Tree` and its host's `shadow_tree`; a sheet of a number no
host has styles nothing. The elements put in a tree's slots are kept
by the cascade until the outermost shadow tree is left.

**BUGS**

The selectors of an element put in a slot see among the host's
children only those put in slots before it, in the order of the
host's children: one put in no slot, or in a slot further on, is no
sibling before it to `+`, `~` and `:nth-child(... of S)` - and none
that is not walked is a descendant to the page's `:has()` -, where
Blink sees them all (`:nth-child()` alone counts them, from
`css.Element.index`). A tree entered with a host style is of no
number: it is styled as SVG's `use` is.

**SEE ALSO**

`LeaveShadowTree`, `StyleElement`, `LeaveElement`

**EXAMPLES**

```zig
const use_style = cb.StyleElement(cascade, &use_element);
_ = cb.EnterShadowTree(cascade, null);
const instance = cb.StyleElement(cascade, &referenced);
cb.LeaveElement(cascade);
cb.LeaveShadowTree(cascade);
cb.LeaveElement(cascade);
```

## FontFace

A face of the cascade's `@font-face` rules: the fonts a page brings, for the program to fetch and to match the families of `css.Font` against before the system's.

**SYNOPSIS**

```zig
fn FontFace(cb: *CSSBase, cascade: *css.Cascade, index: u32) ?*const css.FontFace
```

**SINCE**

1.12. LVO -140.

**INPUTS**

- `cascade` - the cascade, with its sheets added.
- `index` - which face, from 0.

**RESULT**

The `index`th face, in the order of the rules in the sheets as they
were added - a sheet's imports before its own rules -; null past the
last, and when there was not the memory to put the sheets in order.

**BEHAVIOR**

The sheets are put in order here if they were not yet, and their
`@font-face` rules read as CSS Fonts 4 §4 reads them. A rule counts
where it holds: at the top of its sheet or in a group rule whose
condition holds for the cascade's screen - `@media`, `@supports`,
`@layer` (not `@container`, which nothing is laid out for here) - in
a sheet whose media hold. It is a face when it has a family and a
source: `src`'s entries are read each on its own, and one that is
none, or that asks a format or a technology the library does not
answer for (`@supports font-format()`, `font-tech()`: TrueType,
OpenType, collections, WOFF and WOFF2; OpenType's features,
variations, palettes and each kind of glyphs in colour), is left out.
The other descriptors are read when they are sound, as if they were
not written when not: ranges in order, the lower first; `auto` noted
in `css.FontFace.auto`, matched as the initial value;
`unicode-range`'s ranges as written. A face's `url()`s are read
against its sheet's address (`base`).

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The face is the cascade's: it stays until the sheets are put in
order again - `AddSheet`, `AddSelector`, `ResetCascade` with a screen
of other media or quirks - or the cascade is disposed of.

**NOTES**

It runs on the cascade's own stack, through exec's `StackRun`. CSS
Fonts 4 §5.1 picks among the faces of a family the nearest in width,
style and weight, in that order, and of two as near the later. The
faces a family's text takes are those whose `unicode-range` holds its
characters; one is fetched only when such a text is drawn.

**BUGS**

None known.

**SEE ALSO**

`StyleElement`, `css.FontFace`, diskfont.library's `AddFontData`

**EXAMPLES**

```zig
var index: u32 = 0;
while (cb.FontFace(cascade, index)) |face| : (index += 1) {
    const family = std.mem.span(face.family);
    for (face.sources[0..face.source_count]) |source| {
        if (source.kind == .url) fetchFont(family, face.base, source.text);
    }
}
```

## FreeTransitions

An element's transitions given back: for a program that drops the element, or the page, while some still run.

**SYNOPSIS**

```zig
fn FreeTransitions(cb: *CSSBase, cascade: *css.Cascade, transitions: ?*css.Transitions) void
```

**SINCE**

1.17. LVO -156.

**INPUTS**

- `cascade` - the cascade whose `StartTransitions` made them.
- `transitions` - `css.Element.transitions`; null is none.

**RESULT**

Nothing.

**BEHAVIOR**

The transitions and the values they kept are given back.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

`transitions` is not to be used after it; the caller sets the
element's to null.

**NOTES**

Before `DisposeCascade`: the transitions are in the cascade's memory.

**BUGS**

None known.

**SEE ALSO**

`StartTransitions`

**EXAMPLES**

```zig
cb.FreeTransitions(cascade, element.transitions);
element.transitions = null;
```

## GatherElement

The element reached in a walk that gathers, kept with its declarations for `StyleAheadTagList` to style.

**SYNOPSIS**

```zig
fn GatherElement(cb: *CSSBase, cascade: *css.Cascade, element: *const css.Element) bool
```

**SINCE**

1.30. LVO -160.

**INPUTS**

- `cascade` - the cascade, its sheets added.
- `element` - the element as `StyleElement` takes it, with
  `flags.ordered` set and `order` its place among the elements in the
  order of the walk, from 0.

**RESULT**

True when the element was gathered; false without the memory for it,
and when another walk is open - one that styles, or one that looks
ahead without gathering.

**BEHAVIOR**

A walk that begins with `GatherElement` after `CreateCascadeTagList`,
`ResetCascade` or `RestartCascade` - or after the walk a
`StyleAheadTagList` answers - gathers: the elements are entered and
left in the flat tree's order as in a walk that styles
(`LeaveElement`, `EnterShadowTree` and `LeaveShadowTree` as in any
walk), each kept with where it stands - the elements above it and the
siblings before it, which is all a selector reads. No style is made
and no mark set: `StyleElement` and `StylePseudo` answer null in it.
It may be a part of a tree: the elements above those to be styled,
the siblings before each, and the subtrees wanted, as a restyle walks
them. It may hold elements the walk after it never reaches.
`StyleAheadTagList` ends it.

`MarkElement`, on a cascade of more than one worker
(`CSSA_Workers`), gathers as well as it marks, so a page whose sheets
ask `:has()` is walked once before it is styled, as before 1.30.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The element's strings are copied. Its `style` and `hints`
declarations, `transitions`, `animation_times` and `marks` are the
caller's and must stay until the walk after `StyleAheadTagList` has
passed the element. What is gathered is given back by the next
`ResetCascade`, `RestartCascade` or walk that gathers, and with the
cascade; the memory it is kept in - some hundred bytes an element -
by `ResetCascade`, `RestartCascade` and `DisposeCascade`.

**NOTES**

Every `GatherElement` is followed by its `LeaveElement`, also when it
answered false - unless the caller stops gathering there: then
`RestartCascade` or `ResetCascade` closes the walk, whatever is still
open in it, and begins the cascade again for the walk that styles.
Without one of them, after a false answer the walk goes on to its end
and `StyleAheadTagList`, which answers 0; until then `StyleElement`
answers null. It runs on the cascade's own stack, through exec's
`StackRun`.

**BUGS**

An element or a shadow tree that could not be gathered - there was
not the memory - leaves the whole walk unstyled ahead, the first
element gathered too: `StyleAheadTagList` answers 0 and the walk
after it styles every element itself.

**SEE ALSO**

`StyleAheadTagList`, `MarkElement`, `StyleElement`, `LeaveElement`,
`CSSA_Workers`

**EXAMPLES**

```zig
var order: u32 = 0;
gatherTree(cb, cascade, root, &order); // GatherElement ... LeaveElement
_ = cb.StyleAheadTagList(cascade, null);
order = 0;
styleTree(cb, cascade, root, &order); // StyleElement, the same orders
```

## ImportSheet

The sheet the caller fetched for a sheet's `index`-th @import, which the sheet then holds; false past the last.

**SYNOPSIS**

```zig
fn ImportSheet(cb: *CSSBase, sheet: *css.Sheet, index: u32, imported: *css.Sheet) bool
```

**SINCE**

1.0. LVO -32.

**INPUTS**

- `sheet` - the sheet that imports.
- `index` - which of its imports, as `SheetImport` numbers them.
- `imported` - the sheet read from what that import names.

**RESULT**

True when the sheet took it. False when it has no import of that
number, when `imported` is `sheet` itself or imports it - a sheet is
never in itself -, or when it would put an import more than 16 deep:
a sheet's import is one deep, an import of that two. The caller
keeps `imported` then.

**BEHAVIOR**

The imported sheet's rules count where the `@import` stands: before
the sheet's own, in the import's layer, under the import's media. A
sheet handed in for an import that had one already replaces it, and
the one before is given back. Imports whose sheets are never handed
in count as empty sheets.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

On true, `imported` is the sheet's: `DisposeSheet` of the sheet gives
it back, and the caller must not. The sheet is changed, so this comes
before it is added to a cascade.

**BUGS**

None known.

**SEE ALSO**

`SheetImport`, `ParseSheetTagList`, `DisposeSheet`

**EXAMPLES**

```zig
if (!cb.ImportSheet(sheet, index, imported)) cb.DisposeSheet(imported);
```

## LeaveElement

The element entered last and not yet left, left, once its children are done.

**SYNOPSIS**

```zig
fn LeaveElement(cb: *CSSBase, cascade: *css.Cascade) void
```

**SINCE**

1.0. LVO -68.

**INPUTS**

- `cascade` - the cascade.

**RESULT**

Nothing.

**BEHAVIOR**

The element is closed: the next `StyleElement` is its next sibling,
or, after its parent is left as well, its parent's. It stays among
the siblings before the next, and what the cascade kept of its
children goes back. In a walk that looks ahead (`MarkElement`), the
questions about its children are answered in their marks and its
own. With no element open it does nothing.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The styles made stay the cascade's.

**NOTES**

It runs on the cascade's own stack, through exec's `StackRun`: of
the caller's it takes no more than the call.

**BUGS**

None known.

**SEE ALSO**

`StyleElement`, `MarkElement`

**EXAMPLES**

```zig
cb.LeaveElement(cascade);
```

## LeaveShadowTree

The shadow tree entered last and not yet left, left: the walk goes on where it was entered.

**SYNOPSIS**

```zig
fn LeaveShadowTree(cb: *CSSBase, cascade: *css.Cascade) void
```

**SINCE**

1.2. LVO -112.

**INPUTS**

- `cascade` - the cascade.

**RESULT**

Nothing.

**BEHAVIOR**

Elements of the tree still open are left with it. The next
`StyleElement` is a child of the element that was open when the tree
was entered, after the children styled before it, and what the
cascade kept of the tree goes back. After an `EnterShadowTree` that
answered false, it does nothing; with no tree entered, nothing. An
element left with a shadow tree of it still entered leaves the tree
first. The elements put in the tree's slots stop being its host's
children to the selectors of what follows (1.25).

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The styles made stay the cascade's.

**NOTES**

It runs on the cascade's own stack, through exec's `StackRun`: of
the caller's it takes no more than the call.

**BUGS**

None known.

**SEE ALSO**

`EnterShadowTree`, `LeaveElement`

**EXAMPLES**

```zig
cb.LeaveShadowTree(cascade);
```

## MarkElement

The element reached in the walk that looks ahead: its answers to the sheets' questions about what comes after it set in its marks.

**SYNOPSIS**

```zig
fn MarkElement(cb: *CSSBase, cascade: *css.Cascade, element: *const css.Element) bool
```

**SINCE**

1.0, gathering since 1.30. LVO -92.

**INPUTS**

- `cascade` - the cascade, its sheets added.
- `element` - the element, as `StyleElement` takes it, its `marks`
  pointing at the `CascadeMarkWords` words the caller keeps on the
  node, zeroed before this walk.

**RESULT**

True when the element was entered; false when there was not the
memory for it, and when a walk that styles is open.

**BEHAVIOR**

The first of the two walks a tree needs when `CascadeUsesHas` says
its sheets ask what only a look ahead tells - `:has()`, and
`:nth-last-child()` and `:nth-last-of-type()` with `of`. A walk that
begins with `MarkElement`, after `CreateCascadeTagList` or
`ResetCascade`, looks ahead: the elements are entered and left in
document order as in a walk that styles, and once what a question
asks about has been walked - an element's children at its
`LeaveElement`, the roots at `ResetCascade` - its answer is set in
the marks of the element it is asked of. No style is made in it:
`StyleElement` and `StylePseudo` answer null, `MatchSelector` false.
`ResetCascade` ends it; the next walk, given the same marks, styles,
and reads the answers from them.

A page with shadow trees (1.25) is walked so in the flat tree's
order, as the walk that styles goes: the host with its `shadow_tree`
set, `EnterShadowTree` with null, at each slot its assigned elements
with `flags.slotted`, `LeaveShadowTree`; the same calls in both walks.
A host's marks answer the questions of the rules about it from
outside and of its tree's `:host:has()`; what the page's `:has()`
asks about a host's children is answered by the children walked, in
the slots they are put in.

On a cascade of more than one worker (1.30, `CSSA_Workers`), the
walk that looks ahead gathers as well (`GatherElement`): the marks
are set when `StyleAheadTagList` ends it, which then styles the
elements on the workers; `ResetCascade` or `RestartCascade` ends it
as before, with what was gathered given back.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The marks are the caller's: the library writes them during this walk
and reads them during the next, and keeps them no longer than the
element it was handed with them.

**NOTES**

Every MarkElement is followed by its LeaveElement, also when it
answered false. The tree must be the same in both walks: an element
added, removed or moved, or a class, id or attribute changed, wants
both walks again.

It runs on the cascade's own stack, through exec's `StackRun`: of
the caller's it takes no more than the call.

**BUGS**

None known.

**SEE ALSO**

`CascadeMarkWords`, `CascadeUsesHas`, `StyleElement`, `LeaveElement`,
`ResetCascade`, `GatherElement`, `StyleAheadTagList`

**EXAMPLES**

```zig
if (cb.CascadeUsesHas(cascade)) {
    giveMarks(root, cb.CascadeMarkWords(cascade)); // zeroed, per node
    markTree(cb, cascade, root);
    cb.ResetCascade(cascade, null);
}
styleTree(cb, cascade, root);

fn markTree(cb: *CSSBase, cascade: *css.Cascade, node: *Node) void {
    _ = cb.MarkElement(cascade, &node.element);
    for (node.children) |child| markTree(cb, cascade, child);
    cb.LeaveElement(cascade);
}
```

## MatchMediaA

Whether a media query list holds for the screen the cascade was made with: its width and height, its colour scheme, its dots per inch, the font size its `em` is.

**SYNOPSIS**

```zig
fn MatchMediaA(cb: *CSSBase, cascade: *css.Cascade, query: [*:0]const u8) bool
```

**SINCE**

1.9. LVO -132.

**INPUTS**

- `cascade` - the cascade whose screen is asked about.
- `query` - a media query list as `<source media>`, `<link media>`
  or `matchMedia()` writes one, in UTF-8: `(min-width: 600px)`,
  `screen and (prefers-color-scheme: dark), print`.

**RESULT**

True where one of its queries holds, and for an empty list; false
where none does, for a list it cannot read, and when there was not
the memory.

**BEHAVIOR**

The list is read and matched as a sheet's `@media` is
(`CSSA_Media`): a query that comes to unknown - a feature it does not
know - does not hold, nor does one it cannot read, while the others
of the list still may. Math functions are worked out against the
screen: `calc(30em + 10vw)`.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands: `query` is read during the call alone.

**NOTES**

It runs on the cascade's own stack, through exec's `StackRun`, as
`StyleElement` does. html.library asks it of a `<picture>`'s
`<source media>`.

**BUGS**

None known.

**SEE ALSO**

`SourceSizeA`, `CreateCascadeTagList`, `ResetCascade`

**EXAMPLES**

```zig
// <source media="(min-width: 800px)" srcset="wide.jpg">
if (cb.MatchMediaA(cascade, "(min-width: 800px)")) choose("wide.jpg");
```

## MatchSelector

Whether the element entered last is one the selector list names.

**SYNOPSIS**

```zig
fn MatchSelector(cb: *CSSBase, cascade: *css.Cascade, selector: *const css.Selector) bool
```

**SINCE**

1.0. LVO -84.

**INPUTS**

- `cascade` - a cascade walking a tree, an element entered and not yet
  left.
- `selector` - what `ParseSelector` answered.

**RESULT**

True when one of the list's selectors matches the element; false
when none does, when no element is entered, in a walk that looks
ahead (`MarkElement`), and when there was not the memory to look.

**BEHAVIOR**

The element is matched where it stands in the walk, as a sheet's
rules are: against the open elements above it and the siblings left
before it. A program finds the elements a selector names - as
`querySelectorAll()` does - by asking after each `StyleElement`.
`:has()`, and `:nth-last-child()` and `:nth-last-of-type()` with
`of`, ask what comes after the element: they are answered from its
marks where the list was added with `AddSelector` (1.3) before the
walk that looked ahead, and match no element otherwise. `:scope` is
the element `ScopeElement` (1.3) made it, else the root.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

It runs on the cascade's own stack, through exec's `StackRun`: of
the caller's it takes no more than the call.

**BUGS**

Before 1.3, `:has()`, and `:nth-last-child()` and
`:nth-last-of-type()` with `of`, matched no element: there was no
`AddSelector`.

**SEE ALSO**

`ParseSelector`, `StyleElement`, `AddSelector`, `ScopeElement`

**EXAMPLES**

```zig
node.style = cb.StyleElement(cascade, &node.element);
if (cb.MatchSelector(cascade, external)) node.flags.external = true;
```

## ParseColour

A CSS colour into `colour` as 0xAARRGGBB in sRGB; false when the text is none.

**SYNOPSIS**

```zig
fn ParseColour(cb: *CSSBase, text: [*]const u8, length: usize, colour: *u32) bool
```

**SINCE**

1.0. LVO -88.

**INPUTS**

- `text`, `length` - the colour, in UTF-8: `red`, `#336699`,
  `rgb(0 128 0 / 50%)`, `oklch(70% 0.1 200)`, `color-mix(...)` -
  anything CSS Color 4 and 5 read as a colour, white space around it
  allowed.
- `colour` - where the colour goes.

**RESULT**

True with the colour in `colour`, alpha in the top byte, not
premultiplied. False, and `colour` untouched, when the text is not
one colour, or when there was not the memory to read it.

**BEHAVIOR**

A colour outside sRGB is brought into it as CSS Color 4 maps a colour
the screen cannot show - its chroma lowered in Oklch until it fits -
and then rounded to 8 bits a channel. The system's colours (`Canvas`,
`LinkText` ...) are the library's light palette's; `currentcolor` is
`CanvasText`, and `light-dark()` its light half.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The text is read here and not kept.

**NOTES**

It reads on the library's stack, 256 KiB through exec's `StackRun`,
however deep the text nests: of the caller's it takes no more than
the call, and nothing is allocated for it after the first time. While
another task reads on that stack, it reads on one of its own, through
`NewStackRun`. Without the memory for a stack it answers false too.

**BUGS**

None known.

**SEE ALSO**

`ParseDeclarations`

**EXAMPLES**

```zig
var argb: u32 = 0;
const text = "rebeccapurple";
if (cb.ParseColour(text.ptr, text.len, &argb)) pen = argb;
```

## ParseDeclarations

A declaration block on its own - a `style` attribute, an element's presentational hints - read; null without the memory.

**SYNOPSIS**

```zig
fn ParseDeclarations(cb: *CSSBase, text: [*]const u8, length: usize) ?*css.Declarations
```

**SINCE**

1.0. LVO -36.

**INPUTS**

- `text`, `length` - the declarations, in UTF-8, without braces:
  `color: red; margin: 0 auto`.

**RESULT**

The declarations, or null when there was not the memory for them.

**BEHAVIOR**

The text is read as CSS Syntax 3 reads a `style` attribute's: each
declaration a property and its value, `!important` or not; one that
is no CSS, or whose value the library does not take, is passed over.
A program hands the block to `StyleElement` in `css.Element.style`,
where it counts as the element's own, above every sheet's rules but
the important ones; or in `css.Element.hints`, where it counts as the
page's but below every rule of its sheets, as an HTML attribute such
as `bgcolor` or an SVG presentation attribute does.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The block is the caller's until `DisposeDeclarations`, and may be
handed to cascades of several tasks: it is not changed. The text is
read here and not kept.

**NOTES**

It reads on the library's stack, 256 KiB through exec's `StackRun`,
however deep the text nests: of the caller's it takes no more than
the call, and nothing is allocated for it after the first time. While
another task reads on that stack, it reads on one of its own, through
`NewStackRun`. Without the memory for a stack it answers null too.

**BUGS**

None known.

**SEE ALSO**

`DisposeDeclarations`, `StyleElement`

**EXAMPLES**

```zig
const attribute = "color: red; margin: 0 auto";
const block = cb.ParseDeclarations(attribute.ptr, attribute.len) orelse return error.NoMemory;
defer cb.DisposeDeclarations(block);
element.style = block;
```

## ParseHints

An element's presentational hints - SVG's presentation attributes, the values HTML's and MathML's attributes map to (`math-depth: add(1)` for `scriptlevel="+1"`, since 1.26) - read into a declaration block, each value on its own as its property's.

**SYNOPSIS**

```zig
fn ParseHints(cb: *CSSBase, hints: [*]const css.Hint, count: u32) ?*css.Declarations
```

**SINCE**

1.2. LVO -104.

**INPUTS**

- `hints`, `count` - the hints: each a property's name, in lower case,
  and its value as the attribute holds it, in UTF-8 (`css.Hint`).

**RESULT**

The declarations, or null when there was not the memory for them.

**BEHAVIOR**

Each value is read as the whole value of its property, as SVG 2 reads
a presentation attribute: without `!important`, and with a number
without a unit a length in pixels where the property takes a length
(`font-size="48"`, `stroke-width="2"`). A `;` in a value is no end of
it but a value the property does not take, where `ParseDeclarations`
would begin another declaration. Since 1.49 `d`'s value is a
`<path>`'s `d` attribute, SVG's path data: read as `path()`'s, up to
its first error as SVG draws it, `none` where it starts with one; the
caller gives the geometry properties' hints only for the elements
whose attributes they are (`css.Shape`). A hint whose property the library
does not know, a custom property's, or one whose value its property
does not take is passed over; a shorthand's sets its longhands. A
program hands the block to `StyleElement` in `css.Element.hints`,
where it counts as the page's but below every rule of its sheets.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The block is the caller's until `DisposeDeclarations`, and may be
handed to cascades of several tasks: it is not changed. The hints are
read here and not kept.

**NOTES**

It reads on the library's stack, as `ParseDeclarations` does: of the
caller's it takes no more than the call. Without the memory for a
stack it answers null too.

**BUGS**

None known.

**SEE ALSO**

`ParseDeclarations`, `DisposeDeclarations`, `StyleElement`

**EXAMPLES**

```zig
const hints = [_]css.Hint{
    .{ .name = "fill", .value = "red", .length = 3 },
    .{ .name = "stroke-width", .value = "2", .length = 1 },
};
const block = cb.ParseHints(&hints, hints.len) orelse return error.NoMemory;
defer cb.DisposeDeclarations(block);
element.hints = block;
```

## ParseSelector

A selector list read on its own; null when it is none or without the memory.

**SYNOPSIS**

```zig
fn ParseSelector(cb: *CSSBase, text: [*]const u8, length: usize) ?*css.Selector
```

**SINCE**

1.0. LVO -76.

**INPUTS**

- `text`, `length` - the selectors, in UTF-8, separated by commas:
  `nav > a:hover, .menu li:has(> ul)`.

**RESULT**

The selector list, or null: the text is not a selector list the
library reads, or there was not the memory for it.

**BEHAVIOR**

The text is read as `querySelector()` reads one, by Selectors 4:
every selector of a rule, a namespace prefix excepted, since the list
has no sheet to declare one. One selector of the list that is none
makes the whole list none. A pseudo-element in a selector means it
matches no element.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The list is the caller's until `DisposeSelector`, and may be matched
in cascades of several tasks: matching does not change it. The text
is read here and not kept.

**NOTES**

It reads on the library's stack, 256 KiB through exec's `StackRun`,
however deep the text nests: of the caller's it takes no more than
the call, and nothing is allocated for it after the first time. While
another task reads on that stack, it reads on one of its own, through
`NewStackRun`. Without the memory for a stack it answers null too.

**BUGS**

None known.

**SEE ALSO**

`DisposeSelector`, `MatchSelector`

**EXAMPLES**

```zig
const text = "a[href^='http']:not([href*='example.org'])";
const external = cb.ParseSelector(text.ptr, text.len) orelse return error.NoSelector;
defer cb.DisposeSelector(external);
```

## ParseSheetTagList

`length` bytes of CSS read into a sheet; null without the memory.

**SYNOPSIS**

```zig
fn ParseSheetTagList(cb: *CSSBase, text: [*]const u8, length: usize, tags: ?[*]const utility.TagItem) ?*css.Sheet
```

**SINCE**

1.0. LVO -20.

**INPUTS**

- `text`, `length` - the sheet's bytes, as fetched: any encoding CSS
  Syntax 3 reads.
- `tags` - what the sheet is:
  - `CSSA_Origin` - whose it is, a `css.Origin`: the system's
    (`user_agent`), the user's or the page's (`author`, the default).
  - `CSSA_Address` - the address it came from (`[*:0]const u8`), kept
    with it for what it names: since 1.6 a background's picture has
    it with its own address (`css.BackgroundImage.base`), as its
    `url()` is read against it.
  - `CSSA_Media` - the media it is for (`[*:0]const u8`), a media query
    list as `<link media>` gives it; all when not given.
  - `CSSA_Charset` - the encoding the protocol names, HTTP's `charset`
    (`[*:0]const u8`).
  - `CSSA_DocumentCharset` - the encoding of the document that refers
    to the sheet (`[*:0]const u8`).
  - `CSSA_Tree` - since 1.25, the shadow tree whose sheet it is (u32),
    as the caller numbers its trees from 1 (`css.Element.shadow_tree`
    of the host); 0, the default, the document's. A page's sheet of a
    shadow tree styles that tree's elements, its host (`:host`,
    `:host()`, `:host-context()`), the elements assigned to its slots
    (`::slotted()`) and its own parts (`:host::part()`) - nothing
    else -, and through `::part()` the parts of the shadow trees of
    its hosts; its `@keyframes` are for its own rules alone, and its
    `@font-face`, `@font-feature-values`, `@font-palette-values` and
    `@property` are left out, as Blink leaves them out. The user
    agent's and the user's sheets style every tree whatever it says.

**RESULT**

The sheet, or null when there was not the memory for it.

**BEHAVIOR**

The bytes are decoded as CSS Syntax 3 decodes a sheet: a byte order
mark first, then `CSSA_Charset`, then the sheet's own `@charset`, then
`CSSA_DocumentCharset`, and UTF-8 when none of them says. The sheet is
read as CSS Syntax 3 and CSS Nesting read one: its rules, nested rules
put in order after their parent, its `@layer`s, `@media`, `@scope`,
`@container` and `@starting-style` blocks, `@property` registrations
and `@import`s. `@supports` is answered here, once: a block the
library cannot take is left out. Whatever is no CSS, or CSS the
library does not read, is passed over as a browser passes over it;
the rest of the sheet still counts.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The sheet is the caller's until `DisposeSheet`. It is not changed by
a cascade, so it may be added to cascades of several tasks; it is
changed only by `ImportSheet`, before it is added to any. The bytes
and the tags' strings are read here and not kept.

**NOTES**

A sheet's imports are fetched by the caller: `SheetImport` names each
and `ImportSheet` hands it in.

It reads on the library's stack, 256 KiB through exec's `StackRun`,
however deep the text nests: of the caller's it takes no more than
the call, and nothing is allocated for it after the first time. While
another task reads on that stack, it reads on one of its own, through
`NewStackRun`. Without the memory for a stack it answers null too.

**BUGS**

None known.

**SEE ALSO**

`DisposeSheet`, `SheetImport`, `ImportSheet`, `AddSheet`

**EXAMPLES**

```zig
const tags = [_]utility.TagItem{
    .{ .tag = css.CSSA_Origin, .data = @intFromEnum(css.Origin.author) },
    .{ .tag = css.CSSA_Media, .data = @intFromPtr("screen and (min-width: 40em)") },
    .{},
};
const sheet = cb.ParseSheetTagList(bytes.ptr, bytes.len, &tags) orelse return error.NoMemory;
defer cb.DisposeSheet(sheet);
```

## ResetCascade

The styles given back and the walk begun again, the sheets kept, the settings changed by the tags given.

**SYNOPSIS**

```zig
fn ResetCascade(cb: *CSSBase, cascade: *css.Cascade, tags: ?[*]const utility.TagItem) void
```

**SINCE**

1.0. LVO -72.

**INPUTS**

- `cascade` - the cascade.
- `tags` - what changed, as `CreateCascadeTagList` takes them; the
  settings not given stay as they were.

**RESULT**

Nothing.

**BEHAVIOR**

A page is restyled: after a window is resized, the user's scheme has
changed, an element's state or class has, or a sheet was added. Every
style the cascade answered is given back, any walk still open is
closed, and the next `StyleElement` begins a tree. The media queries
are asked again of the new settings. The sheets stay added, and the
memory the cascade grew is kept for the next walk.

It also ends a walk that looks ahead (`MarkElement`): the questions
about the roots are answered in their marks, and the walk after it
styles. What a walk gathered (`GatherElement`) and `StyleAheadTagList`
styled from it is given back with the rest (1.30), and - unlike the
rest - the memory it was kept in. `CSSA_Workers` changes how many
tasks style ahead from now on.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The styles the cascade answered are gone: none may be used again.

**NOTES**

It runs on the cascade's own stack, through exec's `StackRun`: of
the caller's it takes no more than the call.

The colours made from `currentcolor` are numbered from 1 again
(`css.Colour.made`) where no element's transitions are left - those
`StartTransitions` made and `FreeTransitions` has not given back -,
whose values hold their numbers; while some are, they are kept
(1.29).

**BUGS**

None known.

**SEE ALSO**

`CreateCascadeTagList`, `StyleElement`, `MarkElement`

**EXAMPLES**

```zig
const tags = [_]utility.TagItem{
    .{ .tag = css.CSSA_Width, .data = new_width },
    .{},
};
cb.ResetCascade(cascade, &tags);
styleTree(cascade, root);
```

## RestartCascade

The walk begun again, the styles the cascade answered kept: for a program that styles some elements of a tree again - those a state reaches (`StateEffects`) - while what it made of the old styles still holds them.

**SYNOPSIS**

```zig
fn RestartCascade(cb: *CSSBase, cascade: *css.Cascade) void
```

**SINCE**

1.14. LVO -148.

**INPUTS**

- `cascade` - the cascade.

**RESULT**

Nothing.

**BEHAVIOR**

Any walk still open is closed, as `ResetCascade` closes it - one that
looks ahead (`MarkElement`) with its roots' questions answered -, and
the next `StyleElement` begins a tree: its elements are entered from
the root down, each after the siblings before it, as in the first
walk. The settings, the sheets and every style answered stay: an
element styled as it was before is answered the same style, the same
pointer, so that a program sees what changed by comparing them. The
marks of the walk that looked ahead last are the caller's, to be
handed in again (`css.Element.marks`). What a walk gathered
(`GatherElement`) and `StyleAheadTagList` styled from it is given back
(1.30), and the memory it was kept in: the walk after it styles every
element itself. A program that styled ahead restarts once the walk
answered is over, so as not to hold that memory until the next walk.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The styles answered before stay the cascade's, and valid, until
`ResetCascade` or `DisposeCascade`. The styles a walk after it makes
that are not among them are kept with them: a program that restarts
often resets now and then, when it styles the whole tree again.

**NOTES**

It runs on the cascade's own stack, through exec's `StackRun`.
html.library 1.9 restarts its page's cascade where `SetNodeState`
styles again only what a state reaches.

**BUGS**

None known.

**SEE ALSO**

`ResetCascade`, `StateEffects`, `StyleElement`

**EXAMPLES**

```zig
const was = styleOf(link);
cb.RestartCascade(cascade);
const now = styleAgain(link); // its ancestors and the siblings before them entered first
if (now != was) repaint(link, now);
```

## ScopeElement

The element entered last made `:scope` to `MatchSelector` until it is left.

**SYNOPSIS**

```zig
fn ScopeElement(cb: *CSSBase, cascade: *css.Cascade) void
```

**SINCE**

1.3. LVO -120.

**INPUTS**

- `cascade` - a cascade walking a tree, the element entered with
  `StyleElement` and not yet left.

**RESULT**

None.

**BEHAVIOR**

`querySelector()` reads `:scope` as the element it is asked of:
`:scope > p` finds that element's `p` children. A program that finds
the elements in an element a selector names enters that element,
calls this, and asks `MatchSelector` of each element it enters
inside it. `:scope` is that element until `LeaveElement` leaves it,
or another call makes another element it; before and after, it is
the root, as in a sheet. In a shadow tree entered inside it, whose
selectors see nothing outside it, `:scope` matches no element.
Nothing changes in the walk that looks ahead (`MarkElement`), nor
where the element entered last could not be entered; a sheet's
rules are not touched: their `:scope` is `@scope`'s root, or the
root.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

It runs on the cascade's own stack, through exec's `StackRun`: of
the caller's it takes no more than the call.

**BUGS**

None known.

**SEE ALSO**

`MatchSelector`, `StyleElement`, `LeaveElement`, `AddSelector`

**EXAMPLES**

```zig
_ = cb.StyleElement(cascade, &from.element);
cb.ScopeElement(cascade); // `:scope > p`: from's p children
findIn(cascade, from, query); // StyleElement, MatchSelector, LeaveElement
cb.LeaveElement(cascade);
```

## SheetImport

The address of a sheet's `index`-th @import, from 0, as the sheet writes it; null past the last.

**SYNOPSIS**

```zig
fn SheetImport(cb: *CSSBase, sheet: *const css.Sheet, index: u32) ?[*:0]const u8
```

**SINCE**

1.0. LVO -28.

**INPUTS**

- `sheet` - the sheet.
- `index` - which of its imports, from 0, in the sheet's order.

**RESULT**

The address, ended by a zero, or null when the sheet has no import of
that number.

**BEHAVIOR**

The imports counted are those a browser would fetch: an `@import`
before the sheet's other rules, with an address, and with a
`supports()` condition, if any, that holds. Those that do not count
are not numbered. The address is as the sheet writes it: the caller
reads it against the sheet's own address, fetches it, reads it with
`ParseSheetTagList` and hands it in with `ImportSheet`. The import's
media and layer are the sheet's to apply.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The address is the sheet's, and lasts as long as it does.

**BUGS**

None known.

**SEE ALSO**

`ImportSheet`, `ParseSheetTagList`

**EXAMPLES**

```zig
var index: u32 = 0;
while (cb.SheetImport(sheet, index)) |address| : (index += 1) {
    const bytes = try fetch(address);
    const imported = cb.ParseSheetTagList(bytes.ptr, bytes.len, null) orelse continue;
    if (!cb.ImportSheet(sheet, index, imported)) cb.DisposeSheet(imported);
}
```

## SourceSizeA

The width a `sizes` attribute gives a picture on the cascade's screen, in CSS pixels, as HTML's 4.8.4.3.11 reads the attribute.

**SYNOPSIS**

```zig
fn SourceSizeA(cb: *CSSBase, cascade: *css.Cascade, sizes: [*:0]const u8) f32
```

**SINCE**

1.9. LVO -136.

**INPUTS**

- `cascade` - the cascade whose screen the lengths and the
  conditions are worked out for.
- `sizes` - an `<img>`'s or a `<source>`'s `sizes`, in UTF-8:
  `(max-width: 600px) 100vw, 50vw`.

**RESULT**

The length of the first entry whose media condition holds - or that
has none -, in CSS pixels; -1 where no entry does, and when there was
not the memory: the caller then takes the viewport's width, `100vw`,
as HTML does.

**BEHAVIOR**

The attribute is split at its commas. An entry is a media condition
- not a media type: `screen and (...)` is no entry - and a length
after it, or a length alone. An entry whose length is not one - a
percentage, a negative length, a word - is passed over, and so is
`auto`, which HTML gives the width the picture is laid out at only
where it is loaded lazily. Lengths relative to the viewport (`vw`)
and the font (`em`) and math functions are worked out against the
screen the cascade was made with.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands: `sizes` is read during the call alone.

**NOTES**

It runs on the cascade's own stack, through exec's `StackRun`.
html.library divides the widths of a `srcset`'s `w` candidates by
it to have their densities.

**BUGS**

None known.

**SEE ALSO**

`MatchMediaA`

**EXAMPLES**

```zig
// 1024 pixels wide: 50vw is 512.
const width = cb.SourceSizeA(cascade, "(max-width: 600px) 100vw, 50vw");
const shown = if (width >= 0) width else viewport_width;
```

## StartTransitions

An element's transitions kept up as its style changes (CSS Transitions 1 §3): for a program that styles an element again - a state changed, a class, the page's size - and is to show its values going over from the old style to the new.

**SYNOPSIS**

```zig
fn StartTransitions(cb: *CSSBase, cascade: *css.Cascade, element: *css.Element, before: *const css.Style, after: *const css.Style) bool
```

**SINCE**

1.17. LVO -152.

**INPUTS**

- `cascade` - the cascade that styled the element.
- `element` - the element as it was styled: `time` the time the
  change happens at, in seconds on the page's clock; `transitions`
  the transitions this call left it, or null.
- `before` - the style the element had, as it was shown: its
  transitions in it.
- `after` - the style the cascade answered it now.

**RESULT**

True while one of its transitions runs: the element is to be styled
again as its time goes on.

**BEHAVIOR**

The transitions done by `time` end. With `before` the same as `after`
that is all; otherwise those of properties `after`'s
`transition-property` no longer names are cancelled, and each
property it names (`all` every one that animates, a shorthand its
longhands) whose value changed starts one from its value in `before`
to that in `after`, after `transition-delay`, over
`transition-duration`, eased by `transition-timing-function` - but
where the two are not interpolated and `transition-behavior` is not
`allow-discrete`, where its duration and delay together are not more
than 0, and for a property one of `after`'s animations gives (CSS
Animations 1 §4: an animation's change starts none). A transition
still running goes on while its end is the property's value; one
whose property changed again is replaced, by one from where it was,
a reversal shortened as much as the one before had run (CSS
Transitions 1 §3's reversing shortening factor). `element.transitions`
is made, changed, or given back when none is left.

The cascade shows each transition when it styles the element: at
`element.time`, between its two values, while the value the element
would have without it is still its end; before its delay is over its
first value (a transition fills backwards). Transitions are put over
animations and every declaration (CSS Cascade 5 §6.1).

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The transitions are the library's, the values they go between
copied: they outlive the styles, and a `ResetCascade`. They are given
back by this call once none is left, or with `FreeTransitions` -
before the cascade is disposed of.

**NOTES**

It runs on the cascade's own stack, through exec's `StackRun`. A
value with a calculation or a gradient in it is not copied: such a
property does not transition. Without the memory for one, no
transition starts. An element first styled transitions from its
starting style: styled before with `css.ElementFlags.starting_style`,
as `@starting-style` rules hold for it.

**BUGS**

Transforms of different functions are not mixed through a matrix;
they go over half way.

**SEE ALSO**

`FreeTransitions`, `StyleElement`, `RestartCascade`

**EXAMPLES**

```zig
element.time = clock.seconds();
const now = styleAgain(node);
if (cb.StartTransitions(cascade, &element, node.style, now)) schedule(node);
node.style = now;
```

## StateEffects

The elements whose styles a change of some states of an element may change, by the rules of the cascade's sheets: for a program that gives an element a state - the pointer over it, the focus - and styles again only what that reaches.

**SYNOPSIS**

```zig
fn StateEffects(cb: *CSSBase, cascade: *css.Cascade, element: *const css.Element, states: *const css.ElementState) u32
```

**SINCE**

1.14. LVO -144.

**INPUTS**

- `cascade` - the cascade, with its sheets added.
- `element` - the element whose states change, described as for
  `StyleElement`: its name, id, classes and attributes are read, its
  own states not.
- `states` - the states that change, each given otherwise than
  `css.ElementState`'s default: `hover`, `focus` ... true, `defined`
  false.

**RESULT**

`css.CSSSE_*` or'd: `CSSSE_SELF` the element and its
pseudo-elements, `CSSSE_DESCENDANTS` the elements inside it,
`CSSSE_SIBLINGS` its later siblings and those inside them,
`CSSSE_ANCESTORS` elements above it or before it - any element of the
tree. 0 where no rule's style can change with them. All four without
the memory to put the sheets in order.

**BEHAVIOR**

The sheets are put in order here if they were not yet, and the first
call finds, among the selectors of the rules that hold, each compound
that tests one of the states with a pseudo-class (`:hover`,
`:focus-within`, `:checked` ...; `:read-only` and `:any-link` test
`read_write` and `link`), in the selector itself, in a list one of
its compounds holds (`:is()`, `:not()`, `:nth-child(... of S)`) or
through `&` in the rule it is nested in.

A compound answers when the element may match it: its name, id,
classes and attributes' names are those the compound names, in any
case - its own, and those of a subject of its `:is()` and `:where()`
and of the rule `&` names -, its other pseudo-classes taken to match.
The subject of a selector in `:is()`, `:not()`, `:where()` or in the
rule `&` names is of the same element as the compound that holds it,
which the element must then match too.

What it answers is what an element it matches reaches: itself where
it is the selector's subject, what is inside it where a descendant
or child combinator follows it, its later siblings where a sibling
combinator does; in a list a compound holds, what that compound
reaches where it is the list's subject, and in `:nth-child(... of S)`
the later siblings too. A compound in `:has()`, in
`:nth-last-child(... of S)`, in `@scope`'s roots and limits or in
`::cue()` reaches any element - an element above the one it matches,
or before it, may be styled by it -: `CSSSE_ANCESTORS` and the rest.

The rules of every shadow tree are asked (1.25), the element taken to
be in any of them. What stands before `::part()` and `::slotted()` is
of the host or the slot - its states reach what that holds in the
flat tree, `CSSSE_DESCENDANTS`, the parts and the elements put in the
slot -; what follows `::part()` and the compound in `::slotted()` are
of the element they reach, which a state of its own reaches as a
subject's. `:host()`'s compound is of the host, `:host-context()`'s
of the host or an element above it: what that holds too.

The answer may name more than changes - a rule whose other
conditions do not hold for the element -, never less, for the rules
that hold now: added sheets, or a screen of other media
(`ResetCascade`), are asked about again.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing the caller gives is kept. What the first call finds is the
cascade's until its sheets are put in order again.

**NOTES**

It runs on the cascade's own stack, through exec's `StackRun`; it may
be called between walks, or in one. html.library 1.9 styles again,
for a state the user gives an element, only the elements this
answers for - `CSSSE_ANCESTORS` the whole page.

**BUGS**

None known.

**SEE ALSO**

`StyleElement`, `css.ElementState`

**EXAMPLES**

```zig
const link = css.Element{ .name = "a", .attribute_count = 1, .attributes = &.{.{ .name = "href", .value = "/" }} };
const reach = cb.StateEffects(cascade, &link, &.{ .hover = true });
if (reach & css.CSSSE_ANCESTORS != 0) restyleAll() else if (reach != 0) restyleFrom(link, reach);
```

## StyleAheadTagList

The elements gathered since the walk began styled on the cascade's workers, and the walk begun again to be answered from them.

**SYNOPSIS**

```zig
fn StyleAheadTagList(cb: *CSSBase, cascade: *css.Cascade, tags: ?[*]const utility.TagItem) u32
```

**SINCE**

1.30. LVO -164.

**INPUTS**

- `cascade` - the cascade, a walk that gathers open in it
  (`GatherElement`, or `MarkElement` on a cascade of more than one
  worker).
- `tags` - `CSSA_Pseudos`: the pseudo-elements styled with each
  element (`1 << CSSPE_BEFORE | ...`; ::before, ::after and ::marker
  by default). `CSSA_Workers`: fewer workers for this call than the
  cascade's.

**RESULT**

How many elements were styled ahead; 0 without the memory, with one
worker - one core, `CSSA_Workers` 1, or fewer than 512 elements
gathered -, or with nothing gathered. The walk after it styles what
was not styled ahead itself, as before.

**BEHAVIOR**

The root down, each element against its parent's style, as
`StyleElement` would style it there: once an element is styled, its
children's subtrees are styled by whichever worker is free - the
caller's task one of them; exec's workers taken by `PostWork`, one
helper a core and no more than one a 256 elements gathered - a
helper takes a while to begin, its caches filled with the sheets'
rules -, each taking subtrees from the cascade's queue. A worker that
hands an element's children out goes on with the one with the most
elements below it itself. With each element, the pseudo-elements
`CSSA_Pseudos` names that may be asked of it: ::before and ::after
always; ::marker of a list item; ::placeholder of an input or a
textarea, ::file-selector-button of an input, ::details-content of a
details and ::backdrop of an element in the top layer - modal, an
open popover or fullscreen -, each where a rule names it; any other
where a rule names it. A subtree under an element of `display: none`
is not styled.

The walk that gathered is then closed, and one begun as
`RestartCascade` begins it: `StyleElement` handed an element with
`flags.ordered` and an `order` styled ahead answers its style without
matching it again. Its gathered copy is what the selectors of it and
of later elements see: of an element gathered the caller need hand no
more than `order`, `flags.ordered`, `style`, `hints`, `transitions`,
`time` and the animation times - and `flags.starting_style`, which,
other than it was gathered with, has the element styled in the walk.
`StylePseudo`, and `StyleOver` of a pseudo-element over the element's
own style, answer what was styled ahead; any other `StyleOver` - the
element over another's first line, a first line over another's, its
starting style - and a pseudo-element not styled ahead match the
element's rules then, from its gathered copy. An element handed
without `flags.ordered`, or with an `order` not gathered, is styled
in the walk from what it is handed, as before; an element gathered
that the walk never reaches was styled for nothing, and changes
nothing else.

The styles are the ones one task makes, the same pointers: a group
is one group whichever worker made it first.

**CONTEXT**

- Waits: yes, for the helpers; the font hook may.
- Interrupts: no.
- Locks: the cascade's spinlock, a moment at a time, while a style
  is kept.
- Process: a Task will do; a font hook that opens fonts wants a
  Process, as for `StyleElement`.
The font hook (`CSSA_FontHook`) is called on the caller's task
alone, one call at a time: a helper that needs a font's measures asks
the caller and waits for the answer, and each font's measures are
asked once a call.

**OWNERSHIP**

The styles are the cascade's until `ResetCascade` or
`DisposeCascade`. What was gathered and styled ahead - some hundred
bytes an element - is given back by the next `ResetCascade` or
`RestartCascade`, the memory it was kept in with it, and by the next
walk that gathers: a program restarts the cascade once the walk that
was answered is over, not to hold it until the next. Each worker's
heap is kept by the cascade for the next call and given back with
it, and the styles it made; its stack (256 KiB) is taken for the
call, and it and what a worker styles with - room a rule and a custom
property of the sheets - are given back as the call ends.

**NOTES**

No other call on the cascade while it runs: it returns once all is
styled. The sheets added must stay, as for any walk. A
`RestartCascade` between it and the walk gives back what it styled:
the walk then styles every element itself.

**BUGS**

A page that makes more than 512 colours from `currentcolor` keeps the
first 512 met (`computed.MadeColours`): which those are may differ
from one task's order.

**SEE ALSO**

`GatherElement`, `MarkElement`, `StyleElement`, `StylePseudo`,
`StyleOver`, `CSSA_Workers`, `CSSA_Pseudos`

**EXAMPLES**

```zig
const tags = [_]utility.TagItem{
    .{ .tag = css.CSSA_Pseudos, .data = 1 << css.CSSPE_BEFORE | 1 << css.CSSPE_AFTER | 1 << css.CSSPE_MARKER },
    .{ .tag = utility.TAG_DONE, .data = 0 },
};
_ = cb.StyleAheadTagList(cascade, &tags);
```

## StyleCue

A node of a WebVTT cue of the media element entered last - its `c`, `i`, `b`, `u`, `v`, `lang`, `ruby` or `rt` - styled by the `::cue()` rules, over `parent`.

**SYNOPSIS**

```zig
fn StyleCue(cb: *CSSBase, cascade: *css.Cascade, node: *const css.Element, parent: *const css.Style) ?*const css.Style
```

**SINCE**

1.31. LVO -168.

**INPUTS**

- `cascade` - the cascade, the `<video>` or `<audio>` whose cue it is
  entered and not yet left.
- `node` - the node as the selectors see it: `name` its tag (`c`,
  `i`, `b`, `u`, `v`, `lang`, `ruby` or `rt`), `namespace` the empty
  string - a cue's nodes are in none -, its classes, the cue's
  identifier as its `id`, a `v`'s voice as its `voice` attribute and
  a `lang`'s language as its `lang`, the language it is in as
  `lang` too where it is inside a `lang`, and in `state` whether the
  film has passed its time (`past`) or has yet to reach it
  (`future`). `index`, `count`, `type_index` and `type_count` its
  place among its siblings, for `:first-child` and its kin; nothing
  else of it is read. Its strings need last only the call.
- `parent` - the style it inherits from: its cue's root - the
  style `StyleOver` gave `CSSPE_CUE` - or the node it is in.

**RESULT**

Its computed style; null with no element entered, in a walk that
looks ahead (`MarkElement`) or gathers (`GatherElement`), and without
the memory. A node no rule names is styled all the same: it inherits
from `parent`, the rest initial.

**BEHAVIOR**

The rules matched are those whose selector ends in `::cue()`, whose
compound in it matches the node and whose part before it matches the
element entered last, as Blink matches them: `video::cue(b)`,
`::cue(.yellow)`, `::cue(v[voice="Esme"])`, `::cue(:past)`. `::cue`
with no compound styles a cue's root, not its nodes: `StylePseudo`
and `StyleOver` with `CSSPE_CUE` answer it. `::cue(*)` and
`::cue(#id)` match every node of the cue, not its root; `:root` none.
They are cascaded as an element's rules are - origins, layers,
`!important`, specificity, order - and take only what a cue takes,
as Chrome applies it: `color`, `opacity`, `visibility`, the text's
decorations and `text-shadow`, the backgrounds, the outline,
`font-family`, `font-size`, `font-style`, `font-weight` and
`font-stretch` (not `font-variant`), `line-height` and `white-space`;
declarations of any other property are passed over, as they are on
`::cue`.

Since 1.33 the rules of the sheets `AttachCueSheets` attached to the
element's cues are cascaded with the page's, where a style
attribute's declarations stand, what is before their `::cue` matched
against an element with no name outside the tree.

**CONTEXT**

- Waits: only if the font hook waits.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The style is the cascade's, as `StyleElement`'s is.

**NOTES**

It runs on the cascade's own stack, through exec's `StackRun`, as
`StyleElement` does. A node is matched alone: `::cue()` takes a
compound, never a combinator, so nothing above it is asked.

**BUGS**

None known.

**SEE ALSO**

`StylePseudo`, `StyleOver`, `AttachCueSheets`, `css.CSSPE_CUE`,
`css.ElementState`

**EXAMPLES**

```zig
// <video> entered; a cue "<b.loud>Hi</b>" of identifier "c1".
const root = cb.StyleOver(cascade, css.CSSPE_CUE, 0, container_style).?;
const classes = [_][*:0]const u8{"loud"};
const b = css.Element{ .name = "b", .namespace = "", .id = "c1", .classes = &classes, .class_count = 1 };
const bold = cb.StyleCue(cascade, &b, root);
```

## StyleElement

The element reached: matched, cascaded and computed against the one it is in; null without the memory.

**SYNOPSIS**

```zig
fn StyleElement(cb: *CSSBase, cascade: *css.Cascade, element: *const css.Element) ?*const css.Style
```

**SINCE**

1.0. LVO -60.

**INPUTS**

- `cascade` - the cascade, its sheets added.
- `element` - the element, as the caller's tree has it: its name and
  namespace, id, classes and attributes; its `style` attribute and its
  presentational hints, each a `css.Declarations`; its state (hover,
  focus, checked ...); its place among its siblings and among those of
  its name, and how many there are; its language; the marks of the
  walk that looked ahead; for a size container laid out, its
  content box (`container_width`, `container_height` and
  `flags.container_laid`, 1.15); and since 1.25 the shadow tree it
  hosts (`shadow_tree`), and whether it is put in the slot it is
  entered in (`flags.slotted`).

**RESULT**

The element's computed style; null when there was not the memory for
it, and in a walk that looks ahead (`MarkElement`), which makes no
style.

**BEHAVIOR**

The element is a child of the one entered last and not yet left, or
a root when none is open; it comes after the siblings left before it.
It is matched against every rule of the sheets of its tree (1.25: the
page's of the document, or of the shadow tree it is in, and the
system's and the user's); one that hosts a shadow tree by that tree's
`:host` rules too, one put in a slot by `::slotted()`, a part by
`::part()` (`EnterShadowTree`). The rules that apply are put in order
as CSS Cascade 5 and 6 order them - origin and importance, context
(the tree a rule is of), the `style` attribute, layer, nearness of
scope, specificity, order -, and for each property the value on top
wins, `revert`, `revert-layer` and `revert-rule` looking further
down. Logical properties go to the sides the element's writing mode
and direction make them. Custom properties are worked out and `var()`
put in, a cycle invalid; one registered by `@property` is computed as
its syntax says once the element's font and colour are - `2em` the
pixels of the element's font -, and that computed value is what its
children inherit and `var()` puts in. The style's `custom` group holds
them all, sorted by name. The values are computed against the
parent's style, inherited where nothing is declared and the property
inherits, initial where it does not.

Since 1.15 a rule under `@container` applies where its condition
holds for the element: each condition of its list asks the nearest
element above it with the name it gives, and a size container
(`container-type`) on each axis its query asks the size of - its
content box as given when it was entered -; `style()` asks that
element's custom properties. The `cq` units are of the nearest size
container above the element on their axis, the small viewport's
without. A query or unit that asks a container not yet laid out is
unknown, or the small viewport's, and the style's
`containment.queried` says it asked: the caller styles the element
again once the container is laid out.

Since 1.26 MathML Core's properties are computed - `math-depth`,
`math-style` and `math-shift` (`css.Text`) - and `font-size: math`
scales the parent's size from its `math-depth` to the element's, by
the scales of the parent's font's MATH table the font hook gives
(0.71 a level without them). `display: math` and `block math` are
kept on an element of MathML's namespace (`namespace`); on any other
element, and on a pseudo-element, they compute to `inline` and
`block`. A math box's children are blocks, as a flex box's are -
`block math` for `math` -, as Blink has them.

**CONTEXT**

- Waits: only if the font hook waits.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The style is the cascade's, its custom properties' names and values
too: it lasts until `ResetCascade` or `DisposeCascade`, and must not
be changed. Each group of it is shared with every element whose
values in that group are the same, so two styles may be compared
group by group by their pointers. The element
and its strings are read here; those the selectors of later elements
look at are kept by the cascade until the element's parent is left.

**NOTES**

Every StyleElement is followed by its LeaveElement, also when it
answered null.

It runs on the cascade's own stack, through exec's `StackRun`: of
the caller's it takes no more than the call. The font hook is called
there too.

In the walk after `StyleAheadTagList` (1.30), an element with
`flags.ordered` whose `order` was styled ahead is answered that style
without being matched again; the element gathered stands for it in
the walk, so of the element no more than `order`, `flags`, `style`,
`hints`, `transitions`, `time` and the animation times are read.

**BUGS**

None known.

**SEE ALSO**

`LeaveElement`, `StylePseudo`, `MarkElement`, `CascadeUsesHas`,
`ParseDeclarations`

**EXAMPLES**

```zig
fn walk(cb: *CSSBase, cascade: *css.Cascade, node: *Node) void {
    node.style = cb.StyleElement(cascade, &node.element);
    for (node.children) |child| walk(cb, cascade, child);
    cb.LeaveElement(cascade);
}
```

## StyleOver

The element entered last styled again (`CSSPE_NONE`) or its `::before`, `::after`, `::selection` or `::target-text`, or the `::first-line` or `::first-letter` of the element `up` levels above it, as if what it inherits came from `parent`.

**SYNOPSIS**

```zig
fn StyleOver(cb: *CSSBase, cascade: *css.Cascade, pseudo: u32, up: u32, parent: *const css.Style) ?*const css.Style
```

**SINCE**

1.7. LVO -128.

**INPUTS**

- `cascade` - the cascade, an element entered and not yet left.
- `pseudo` - `CSSPE_NONE` for the element itself, `CSSPE_BEFORE`,
  `CSSPE_AFTER`, `CSSPE_SELECTION`, `CSSPE_TARGET_TEXT` (since 1.11),
  `CSSPE_CUE` (since 1.31), `CSSPE_FIRST_LINE` or
  `CSSPE_FIRST_LETTER`.
- `up` - which element: 0 the one entered last, 1 the one it is in
  ...; 0 for `CSSPE_NONE`, `CSSPE_BEFORE`, `CSSPE_AFTER`,
  `CSSPE_SELECTION`, `CSSPE_TARGET_TEXT` and `CSSPE_CUE`.
- `parent` - the style it inherits from, in place of its element's
  or its parent's: a style of this cascade.

**RESULT**

The style; null where no rule names that pseudo-element for that
element - `::before` and `::after` where no rule gives them content,
as `StylePseudo` has them; `::selection` where the sheets name none
for it, so that a page's text is marked in the system's colours
(`CSSSC_HIGHLIGHT`) without a style made for each element, and
`::target-text` likewise, in `CSSSC_MARK` -, for
`CSSPE_NONE` once an element has
been left since the one entered last was, for `CSSPE_NONE` with
`css.ElementFlags.starting_style` where no `@starting-style` rule
holds for the element (since 1.17: it has no starting style), for any other `pseudo` or
an `up` past the elements entered, in a walk that looks ahead
(`MarkElement`), and when there was not the memory.

**BEHAVIOR**

What CSS Pseudo 4 asks of the first line and the first letter, as
Blink and Gecko style them:
- The part of an inline element on a block's first line inherits
  from the block's `::first-line`: `CSSPE_NONE` styles the element
  entered last again by its own rules, its `style` attribute and its
  hints, over its parent's style on that line; `CSSPE_BEFORE` and
  `CSSPE_AFTER` its `::before` and `::after` over its own style there.
- A block's `::first-line` applies to the first line of the first
  block inside it where that is its own first line, over that
  block's style: `CSSPE_FIRST_LINE` with `up` the levels between.
- `::first-letter` inherits from the element its letter is in, on
  the first line its style there: `CSSPE_FIRST_LETTER` with `up`
  from that element to the block whose pseudo-element it is.

`::first-line` and `::first-letter` take only the properties that
apply to them, as `StylePseudo` does: the fonts, the colour,
opacity, the backgrounds, the spacing, `text-transform`, the
decorations, `line-height`, `vertical-align` and `visibility`; the
first letter its margins, paddings, borders and `float` besides.
Custom properties are the element entered last's, or for
`CSSPE_NONE` its parent's.

Since 1.17, `CSSPE_NONE` styles the element for its starting style
where the `css.Element` it was entered with has
`flags.starting_style`, set by the caller now: the rules under
`@starting-style` hold too (CSS Transitions 2 §3.1), over `parent` -
the style its parent had before -, its custom properties, which its
children take, left as its own style made them.

Since 1.31 `CSSPE_CUE` styles the root of each WebVTT cue of the
media element entered last, as `StylePseudo` does, over `parent`: the
style of the box its cues are laid out in, which Chrome makes of the
element's, with the font 5% of the smaller side of its content box,
`sans-serif`, white. Always a style, as `StylePseudo`'s. Since 1.33
with the rules of the sheets `AttachCueSheets` attached to the cues.

`::after` is styled as the element is entered, as `StylePseudo`
styles it: what the element holds is entered and left before its
`::after` is made.

**CONTEXT**

- Waits: only if the font hook waits.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The style is the cascade's, as `StyleElement`'s is. For
`CSSPE_NONE` the `style` and `hints` declarations of the element
given to `StyleElement` are read again: they must still be there.

**NOTES**

It runs on the cascade's own stack, through exec's `StackRun`, as
`StyleElement` does.

In the walk after `StyleAheadTagList` (1.30), a pseudo-element styled
ahead over the element's own style is answered as it was styled - a
cue's root too since 1.33, which 1.30 to 1.32 answered null; one
with a track's sheets attached is styled here -; any other is styled
here, the element's rules matched then.

**BUGS**

None known.

**SEE ALSO**

`StyleElement`, `StylePseudo`, `StyleCue`, `AttachCueSheets`

**EXAMPLES**

```zig
// <p><em>Hello</em></p>: the em on p's first line, and the H.
const p_line = cb.StylePseudo(cascade, css.CSSPE_FIRST_LINE);
const em = cb.StyleElement(cascade, &em_element);
const em_line = cb.StyleOver(cascade, css.CSSPE_NONE, 0, p_line.?);
const letter = cb.StyleOver(cascade, css.CSSPE_FIRST_LETTER, 1, em_line.?);
```

## StylePositionTry

The element entered last styled with the `index`th option of its `position-try-fallbacks`: what the layout tries where the box overflows its containing block.

**SYNOPSIS**

```zig
fn StylePositionTry(cb: *CSSBase, cascade: *css.Cascade, style: *const css.Style, index: u32) ?*const css.Style
```

**SINCE**

1.42. LVO -184.

**INPUTS**

- `cascade` - the cascade, an element entered and not yet left.
- `style` - the element's style as `StyleElement` answered it.
- `index` - the option, from 0 to `style.position.try_count` less
  one.

**RESULT**

The element's style with the option applied; null past the last
option, for an option that names no `@position-try` rule of the
element's tree, for `style` not the element entered last's, once an
element has been left since it was entered, in a walk that looks
ahead (`MarkElement`), and when there was not the memory.

**BEHAVIOR**

As CSS Anchor Positioning 1 §5 and Chrome 159 have it. An option is
an `@position-try` rule's name, try tactics, both, or a
`position-area`:
- The rule - of those of the name whose conditions hold, the one in
  the strongest layer, the last of them - keeps only declarations of
  the insets, the margins, the sizes, `align-self`, `justify-self`,
  `place-self`, `position-anchor` and `position-area`, none
  `!important`. They are cascaded over every normal declaration of
  the page's, its `style` attribute's too, and under the important
  ones.
- The tactics, one after the other as written: `flip-block` swaps
  the block axis's start and end insets and margins, `flip-inline`
  the inline axis's, `flip-x` and `flip-y` the physical axes', and
  `flip-start` the block-start values with the inline-start ones -
  the width with the height, `align-self` with `justify-self`. The
  anchor functions in the values swapped are flipped with them
  (`anchor(top)` in `top` is `anchor(bottom)` in `bottom`; a
  percentage turned over), `start` turns `end` in an axis turned
  over, and so does `position-area`.
- A `position-area` is put in place of the element's own.
What the element's children inherit stays its own style's.

**CONTEXT**

- Waits: only if the font hook waits.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The style is the cascade's, as `StyleElement`'s is: it stays until
the sheets are put in order again. The `style` and `hints`
declarations of the element given to `StyleElement` are read again:
they must still be there.

**NOTES**

It runs on the cascade's own stack, through exec's `StackRun`, as
`StyleElement` does. Each option is styled anew: the layout asks for
those it tries, as the box is laid out.

**BUGS**

A `position-try-fallbacks` the element inherits (`inherit`) is not
read: its options answer null.

**SEE ALSO**

`StyleElement`, `CalcValueWith`, `css.Position`

**EXAMPLES**

```zig
const own = cb.StyleElement(cascade, &element).?;
var i: u32 = 0;
while (i < own.position.try_count) : (i += 1) {
    const option = cb.StylePositionTry(cascade, own, i) orelse continue;
    // laid out with `option` where `own` overflows
}
```

## StylePseudo

A pseudo-element of the element entered last (CSSPE_BEFORE ...); null when it makes none.

**SYNOPSIS**

```zig
fn StylePseudo(cb: *CSSBase, cascade: *css.Cascade, pseudo: u32) ?*const css.Style
```

**SINCE**

1.0. LVO -64.

**INPUTS**

- `cascade` - the cascade, an element entered and not yet left.
- `pseudo` - which: `CSSPE_BEFORE`, `CSSPE_AFTER`, `CSSPE_MARKER`,
  `CSSPE_FIRST_LINE`, `CSSPE_FIRST_LETTER`, `CSSPE_PLACEHOLDER`,
  `CSSPE_SELECTION`, `CSSPE_BACKDROP`, `CSSPE_FILE_SELECTOR_BUTTON`,
  `CSSPE_DETAILS_CONTENT`, `CSSPE_TARGET_TEXT`,
  `CSSPE_SPELLING_ERROR`, `CSSPE_GRAMMAR_ERROR`, (since 1.31)
  `CSSPE_CUE` or (since 1.47) `CSSPE_PICKER_SELECT`,
  `CSSPE_PICKER_ICON`, `CSSPE_CHECKMARK`, `CSSPE_PERMISSION_ICON`
  and the scroll markers' and buttons' numbers, or (since 1.48)
  `CSSPE_BEFORE_MARKER`, `CSSPE_AFTER_MARKER`.

**RESULT**

The pseudo-element's computed style; null for `::before` and
`::after` when no rule gives them content - they make no box then -,
for a number that is no pseudo-element, when no element is entered,
in a walk that looks ahead (`MarkElement`), and when there was not
the memory.

**BEHAVIOR**

The rules whose selectors end in the pseudo-element and match the
element are cascaded as `StyleElement` cascades an element's, with
the element's style as the parent's: its custom properties are the
element's, those its rules declare worked out over them, in its own
`custom` group. A pseudo-element no rule names
still has a style: the element's inherited values, the rest initial
- and the system's sheet's rules for it, such as `::marker`'s.

Since 1.7 `::first-line` and `::first-letter` take only the
properties that apply to them (CSS Pseudo 4), as Blink has them: the
fonts, the colour, opacity, the backgrounds, the spacing,
`text-transform`, the decorations, `line-height`, `vertical-align`
and `visibility`; the first letter its margins, paddings, borders
and `float` besides. 1.6 took every property.

Since 1.31 `CSSPE_CUE` styles the root of each WebVTT cue of a
`<video>` - the `::cue` rules with no compound -, inheriting from the
element; `StyleCue` styles the nodes in it. It takes only what a cue
takes, as Chrome applies it: the colour, opacity, visibility, the
text's decorations and shadows, the backgrounds, the outline, the
fonts but `font-variant`, `line-height` and `white-space`. Its cues
are laid out in a box of the element's own in Chrome, which
`StyleOver` styles them over. Since 1.33 with the rules of the sheets
`AttachCueSheets` attached to them, where a style attribute's
declarations stand.

Since 1.48 `CSSPE_BEFORE_MARKER` and `CSSPE_AFTER_MARKER` style the
marker of the element's `::before` or `::after` where that is a list
item: the rules that end in `::before::marker` or `::after::marker`,
over the `::before`'s or `::after`'s style as the parent's - null
where that has none -, as Chrome 159 styles them; `::marker` alone,
and `::before` or `::after` alone, do not reach them. They take what
a `::marker` takes.

Since 1.48 too, an element in a link the program says was visited
(`ElementState.visited`) - the link or one in it - is styled twice:
as unvisited, `:link` rules matching and `:visited` none, then as
visited, the other way round; it takes the second's colours, each
with its alpha from the first, and the rest from the first
(`ElementState.visited`). A pseudo-element of it inherits them.

Since 1.15 its `@container` conditions and `cq` units ask the
containers from its element on: the element may be its
pseudo-element's container.

**CONTEXT**

- Waits: only if the font hook waits.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The style is the cascade's, as `StyleElement`'s is.

**NOTES**

It runs on the cascade's own stack, through exec's `StackRun`: of
the caller's it takes no more than the call. The font hook is called
there too.

In the walk after `StyleAheadTagList` (1.30), a pseudo-element it
styled ahead (`CSSA_Pseudos`) is answered as it was styled; any other
is styled here, the element's rules matched then - and so is a cue's
root with a track's sheets attached (1.33).

**BUGS**

None known.

**SEE ALSO**

`StyleElement`, `LeaveElement`, `StyleOver`, `StyleCue`,
`AttachCueSheets`

**EXAMPLES**

```zig
node.style = cb.StyleElement(cascade, &node.element);
node.before = cb.StylePseudo(cascade, css.CSSPE_BEFORE);
node.after = cb.StylePseudo(cascade, css.CSSPE_AFTER);
```

## SystemColour

A system colour as the element styled `element` has it: the cascade's palette, light or dark as the element's colour scheme is used.

**SYNOPSIS**

```zig
fn SystemColour(cb: *CSSBase, cascade: *const css.Cascade, element: ?*const css.Style, colour: u32) u32
```

**SINCE**

1.5. LVO -124.

**INPUTS**

- `cascade` - the cascade whose palette (`CSSA_Palette`) and whose
  user's scheme (`CSSA_Scheme`) are asked.
- `element` - an element's style, from `StyleElement` or
  `StylePseudo` of this cascade; null for the scheme the user
  prefers.
- `colour` - which: `CSSSC_CANVAS`, `CSSSC_CANVAS_TEXT`,
  `CSSSC_LINK_TEXT` ... (`css.SystemColour`).

**RESULT**

The colour, 0xAARRGGBB, alpha in the top byte; 0 for a `colour` the
library does not know.

**BEHAVIOR**

The colour is the one `Canvas`, `LinkText` and the rest are in the
element's style: of the palette the cascade was made with, or the
library's own - white `Canvas` and black `CanvasText`, `#121212`
and white in the dark -, light or dark as CSS Color Adjust 1 uses
the element's scheme: dark where its `color-scheme` allows `dark`
alone, or `light` and `dark` and the user prefers dark; light for
`normal`, which an element has unless its page says otherwise.

A program that draws a page asks it for the canvas: where the root
and the body have no background, a browser draws the root's
scheme's `Canvas` - white on a page that names no scheme, even for a
user who prefers dark.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

It reads what the cascade and the style hold, on the caller's stack:
nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`CreateCascadeTagList`, `StyleElement`, `ParseColour`

**EXAMPLES**

```zig
const root_style = cb.StyleElement(cascade, &root).?;
const canvas = cb.SystemColour(cascade, root_style, css.CSSSC_CANVAS);
```
