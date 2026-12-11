// SPDX-License-Identifier: MIT
//! StyleAheadTagList: the gathered elements styled on several cores.

const sdk = @import("sdk");
const css = sdk.css;
const utility = sdk.utility;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// The elements gathered since the walk began styled on the cascade's
/// workers, and the walk begun again to be answered from them.
///
/// SYNOPSIS:
/// ```zig
/// fn StyleAheadTagList(cb: *CSSBase, cascade: *css.Cascade, tags: ?[*]const utility.TagItem) u32
/// ```
///
/// SINCE: 1.30. LVO -164.
///
/// INPUTS:
/// - `cascade` - the cascade, a walk that gathers open in it
///   (`GatherElement`, or `MarkElement` on a cascade of more than one
///   worker).
/// - `tags` - `CSSA_Pseudos`: the pseudo-elements styled with each
///   element (`1 << CSSPE_BEFORE | ...`; ::before, ::after and ::marker
///   by default). `CSSA_Workers`: fewer workers for this call than the
///   cascade's.
///
/// RESULT:
/// How many elements were styled ahead; 0 without the memory, with one
/// worker - one core, `CSSA_Workers` 1, or fewer than 512 elements
/// gathered -, or with nothing gathered. The walk after it styles what
/// was not styled ahead itself, as before.
///
/// BEHAVIOR:
/// The root down, each element against its parent's style, as
/// `StyleElement` would style it there: once an element is styled, its
/// children's subtrees are styled by whichever worker is free - the
/// caller's task one of them; exec's workers taken by `PostWork`, one
/// helper a core and no more than one a 256 elements gathered - a
/// helper takes a while to begin, its caches filled with the sheets'
/// rules -, each taking subtrees from the cascade's queue. A worker that
/// hands an element's children out goes on with the one with the most
/// elements below it itself. With each element, the pseudo-elements
/// `CSSA_Pseudos` names that may be asked of it: ::before and ::after
/// always; ::marker of a list item; ::placeholder of an input or a
/// textarea, ::file-selector-button of an input, ::details-content of a
/// details and ::backdrop of an element in the top layer - modal, an
/// open popover or fullscreen -, each where a rule names it; any other
/// where a rule names it. A subtree under an element of `display: none`
/// is not styled.
///
/// The walk that gathered is then closed, and one begun as
/// `RestartCascade` begins it: `StyleElement` handed an element with
/// `flags.ordered` and an `order` styled ahead answers its style without
/// matching it again. Its gathered copy is what the selectors of it and
/// of later elements see: of an element gathered the caller need hand no
/// more than `order`, `flags.ordered`, `style`, `hints`, `transitions`,
/// `time` and the animation times - and `flags.starting_style`, which,
/// other than it was gathered with, has the element styled in the walk.
/// `StylePseudo`, and `StyleOver` of a pseudo-element over the element's
/// own style, answer what was styled ahead; any other `StyleOver` - the
/// element over another's first line, a first line over another's, its
/// starting style - and a pseudo-element not styled ahead match the
/// element's rules then, from its gathered copy. An element handed
/// without `flags.ordered`, or with an `order` not gathered, is styled
/// in the walk from what it is handed, as before; an element gathered
/// that the walk never reaches was styled for nothing, and changes
/// nothing else.
///
/// The styles are the ones one task makes, the same pointers: a group
/// is one group whichever worker made it first.
///
/// CONTEXT:
/// - Waits: yes, for the helpers; the font hook may.
/// - Interrupts: no.
/// - Locks: the cascade's spinlock, a moment at a time, while a style
///   is kept.
/// - Process: a Task will do; a font hook that opens fonts wants a
///   Process, as for `StyleElement`.
/// The font hook (`CSSA_FontHook`) is called on the caller's task
/// alone, one call at a time: a helper that needs a font's measures asks
/// the caller and waits for the answer, and each font's measures are
/// asked once a call.
///
/// OWNERSHIP:
/// The styles are the cascade's until `ResetCascade` or
/// `DisposeCascade`. What was gathered and styled ahead - some hundred
/// bytes an element - is given back by the next `ResetCascade` or
/// `RestartCascade`, the memory it was kept in with it, and by the next
/// walk that gathers: a program restarts the cascade once the walk that
/// was answered is over, not to hold it until the next. Each worker's
/// heap is kept by the cascade for the next call and given back with
/// it, and the styles it made; its stack (256 KiB) is taken for the
/// call, and it and what a worker styles with - room a rule and a custom
/// property of the sheets - are given back as the call ends.
///
/// NOTES:
/// No other call on the cascade while it runs: it returns once all is
/// styled. The sheets added must stay, as for any walk. A
/// `RestartCascade` between it and the walk gives back what it styled:
/// the walk then styles every element itself.
///
/// BUGS:
/// A page that makes more than 512 colours from `currentcolor` keeps the
/// first 512 met (`computed.MadeColours`): which those are may differ
/// from one task's order.
///
/// SEE ALSO:
/// `GatherElement`, `MarkElement`, `StyleElement`, `StylePseudo`,
/// `StyleOver`, `CSSA_Workers`, `CSSA_Pseudos`
///
/// EXAMPLES:
/// ```zig
/// const tags = [_]utility.TagItem{
///     .{ .tag = css.CSSA_Pseudos, .data = 1 << css.CSSPE_BEFORE | 1 << css.CSSPE_AFTER | 1 << css.CSSPE_MARKER },
///     .{ .tag = utility.TAG_DONE, .data = 0 },
/// };
/// _ = cb.StyleAheadTagList(cascade, &tags);
/// ```
pub fn StyleAheadTagList(cb: *CSSBase, cascade: *css.Cascade, tags: ?[*]const utility.TagItem) u32 {
    var pseudos: u32 = style.cascade.default_pseudos;
    var workers: u32 = 0;
    var walk = _base.Tags{ .at = tags };
    while (walk.next()) |item| switch (item.tag) {
        css.CSSA_Pseudos => pseudos = @truncate(item.data),
        css.CSSA_Workers => workers = @intCast(@max(1, @min(item.data, style.cascade.most_workers))),
        else => {},
    };
    return _base.onCascadeStack(cb, cascade, style.cascade.Cascade.styleAheadAsked, .{ _base.cascadeOf(cascade), pseudos, workers });
}
