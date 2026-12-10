// SPDX-License-Identifier: MIT
//! MatchMediaA: whether a media query list holds for a cascade's
//! screen.

const std = @import("std");
const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// Whether a media query list holds for the screen the cascade was made
/// with: its width and height, its colour scheme, its dots per inch, the
/// font size its `em` is.
///
/// SYNOPSIS:
/// ```zig
/// fn MatchMediaA(cb: *CSSBase, cascade: *css.Cascade, query: [*:0]const u8) bool
/// ```
///
/// SINCE: 1.9. LVO -132.
///
/// INPUTS:
/// - `cascade` - the cascade whose screen is asked about.
/// - `query` - a media query list as `<source media>`, `<link media>`
///   or `matchMedia()` writes one, in UTF-8: `(min-width: 600px)`,
///   `screen and (prefers-color-scheme: dark), print`.
///
/// RESULT:
/// True where one of its queries holds, and for an empty list; false
/// where none does, for a list it cannot read, and when there was not
/// the memory.
///
/// BEHAVIOR:
/// The list is read and matched as a sheet's `@media` is
/// (`CSSA_Media`): a query that comes to unknown - a feature it does not
/// know - does not hold, nor does one it cannot read, while the others
/// of the list still may. Math functions are worked out against the
/// screen: `calc(30em + 10vw)`.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing changes hands: `query` is read during the call alone.
///
/// NOTES:
/// It runs on the cascade's own stack, through exec's `StackRun`, as
/// `StyleElement` does. html.library asks it of a `<picture>`'s
/// `<source media>`.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `SourceSizeA`, `CreateCascadeTagList`, `ResetCascade`
///
/// EXAMPLES:
/// ```zig
/// // <source media="(min-width: 800px)" srcset="wide.jpg">
/// if (cb.MatchMediaA(cascade, "(min-width: 800px)")) choose("wide.jpg");
/// ```
pub fn MatchMediaA(cb: *CSSBase, cascade: *css.Cascade, query: [*:0]const u8) bool {
    return _base.onCascadeStack(cb, cascade, matchMedia, .{ _base.cascadeOf(cascade), std.mem.span(query) });
}

fn matchMedia(c: *style.cascade.Cascade, query: []const u8) bool {
    return c.matchMedia(query) catch false;
}
