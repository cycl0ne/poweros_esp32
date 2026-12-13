// SPDX-License-Identifier: MIT
//! AttachCueSheets: a WebVTT track's own sheets attached to the cues of
//! the media element entered last.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// The sheets of a WebVTT track - its file's `STYLE` blocks - attached
/// to the cues of the element entered last until it is left or this is
/// called again: `StyleCue`, and `StylePseudo` and `StyleOver` with
/// `CSSPE_CUE`, cascade their rules where a style attribute's
/// declarations stand.
///
/// SYNOPSIS:
/// ```zig
/// fn AttachCueSheets(cb: *CSSBase, cascade: *css.Cascade, sheets: ?[*]const *css.Sheet, count: u32) bool
/// ```
///
/// SINCE: 1.33. LVO -172.
///
/// INPUTS:
/// - `cascade` - the cascade, the `<video>` whose track it is entered
///   and not yet left.
/// - `sheets` - the track's sheets (`ParseSheetTagList`), in the order
///   of its file; null with `count` 0.
/// - `count` - how many; 0 attaches none, and lets those attached
///   before go.
///
/// RESULT:
/// True where they are attached; false with no element entered, in a
/// walk that looks ahead (`MarkElement`) or gathers (`GatherElement`),
/// and without the memory - none attached then.
///
/// BEHAVIOR:
/// As Chrome cascades a track's rules (Blink's `MatchVTTRules`): the
/// author's, matched after the page's `::cue` and `::cue()` rules, with
/// the bit a style attribute sets. So for a cue's root and its nodes,
/// from the weakest up: the user agent's sheet; the page's rules -
/// layered, then unlayered, by specificity - `::cue()`'s compound adds
/// none -, then order; the track's; the page's `!important` - unlayered,
/// then layered -; the track's `!important`; the user agent's
/// `!important`. A track's rule set wins over a page's whatever its
/// layer and specificity, and loses to a page's `!important` - but for
/// its own `!important`.
///
/// The track's rules are in one level: every `@layer` of theirs is
/// passed over, their rules in none - `revert-layer` in them goes back
/// to the page's rules -, and among them the higher specificity wins,
/// then the later sheet, then the later rule. `revert` goes back to the
/// user agent's: they are the page's origin. `@media` and `@supports`
/// are asked as the page's are; a rule under `@container` is asked of
/// each cue, as the page's `::cue` rules are; those under `@scope` or
/// `@starting-style` are left out, and `@import`, `@font-face`,
/// `@property` and `@keyframes` are not read. A sheet's own
/// `CSSA_Origin` and `CSSA_Tree` are not read: its rules are cascaded
/// as the page's, in the media element's tree.
///
/// Their rules' subjects are `::cue` and `::cue()`, as the page's; what
/// is before `::cue` is matched against an element with no name, in no
/// namespace and outside the tree - not the root, with no parent, no
/// siblings and no children -, as Chrome matches it: `video::cue` and
/// `:root::cue` match nothing there, `::cue`, `*::cue`,
/// `:not(video)::cue`, `:empty::cue` and `:first-child::cue` match;
/// `:has()` matches nothing.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The sheets stay the caller's: they must last until the element is
/// left or this is called again. The styles made of them are the
/// cascade's, as `StyleElement`'s are; they hold nothing of the sheets.
///
/// NOTES:
/// It runs on the cascade's own stack, through exec's `StackRun`, as
/// `StyleElement` does. Call it once for a track, before its cues are
/// styled, and again for the next track of the same element; its rules
/// are filed once then, not for each cue. A cue's root or node styled
/// with rules of a track is not shared with another's style.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `StyleCue`, `StylePseudo`, `StyleOver`, `css.CSSPE_CUE`,
/// `ParseSheetTagList`
///
/// EXAMPLES:
/// ```zig
/// // <video> entered; the track's two STYLE blocks read.
/// const sheets = [_]*css.Sheet{ first, second };
/// _ = cb.AttachCueSheets(cascade, &sheets, sheets.len);
/// const root = cb.StyleOver(cascade, css.CSSPE_CUE, 0, display_style).?;
/// const bold = cb.StyleCue(cascade, &b, root);
/// _ = cb.AttachCueSheets(cascade, null, 0);
/// ```
pub fn AttachCueSheets(cb: *CSSBase, cascade: *css.Cascade, sheets: ?[*]const *css.Sheet, count: u32) bool {
    const list: []const *const style.sheet.Sheet = if (sheets) |s| @as([*]const *const style.sheet.Sheet, @ptrCast(s))[0..count] else &.{};
    return _base.onCascadeStack(cb, cascade, attachCueSheets, .{ _base.cascadeOf(cascade), list });
}

fn attachCueSheets(c: *style.cascade.Cascade, sheets: []const *const style.sheet.Sheet) bool {
    return c.attachCueSheets(sheets) catch false;
}
