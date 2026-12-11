// SPDX-License-Identifier: MIT
//! ResetCascade: a cascade made ready to style a page again.

const sdk = @import("sdk");
const css = sdk.css;
const utility = sdk.utility;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// The styles given back and the walk begun again, the sheets kept, the
/// settings changed by the tags given.
///
/// SYNOPSIS:
/// ```zig
/// fn ResetCascade(cb: *CSSBase, cascade: *css.Cascade, tags: ?[*]const utility.TagItem) void
/// ```
///
/// SINCE: 1.0. LVO -72.
///
/// INPUTS:
/// - `cascade` - the cascade.
/// - `tags` - what changed, as `CreateCascadeTagList` takes them; the
///   settings not given stay as they were.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// A page is restyled: after a window is resized, the user's scheme has
/// changed, an element's state or class has, or a sheet was added. Every
/// style the cascade answered is given back, any walk still open is
/// closed, and the next `StyleElement` begins a tree. The media queries
/// are asked again of the new settings. The sheets stay added, and the
/// memory the cascade grew is kept for the next walk.
///
/// It also ends a walk that looks ahead (`MarkElement`): the questions
/// about the roots are answered in their marks, and the walk after it
/// styles. What a walk gathered (`GatherElement`) and `StyleAheadTagList`
/// styled from it is given back with the rest (1.30), and - unlike the
/// rest - the memory it was kept in. `CSSA_Workers` changes how many
/// tasks style ahead from now on.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The styles the cascade answered are gone: none may be used again.
///
/// NOTES:
/// It runs on the cascade's own stack, through exec's `StackRun`: of
/// the caller's it takes no more than the call.
///
/// The colours made from `currentcolor` are numbered from 1 again
/// (`css.Colour.made`) where no element's transitions are left - those
/// `StartTransitions` made and `FreeTransitions` has not given back -,
/// whose values hold their numbers; while some are, they are kept
/// (1.29).
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CreateCascadeTagList`, `StyleElement`, `MarkElement`
///
/// EXAMPLES:
/// ```zig
/// const tags = [_]utility.TagItem{
///     .{ .tag = css.CSSA_Width, .data = new_width },
///     .{},
/// };
/// cb.ResetCascade(cascade, &tags);
/// styleTree(cascade, root);
/// ```
pub fn ResetCascade(cb: *CSSBase, cascade: *css.Cascade, tags: ?[*]const utility.TagItem) void {
    const c = _base.cascadeOf(cascade);
    var settings = _base.settingsOf(tags, c.settings);
    // The walk after it styles, whichever this one was.
    settings.mark_walk = false;
    _base.onCascadeStack(cb, cascade, style.cascade.Cascade.reset, .{ c, settings });
}
