// SPDX-License-Identifier: MIT
//! SourceSizeA: the width a `sizes` attribute gives a picture.

const std = @import("std");
const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// The width a `sizes` attribute gives a picture on the cascade's
/// screen, in CSS pixels, as HTML's 4.8.4.3.11 reads the attribute.
///
/// SYNOPSIS:
/// ```zig
/// fn SourceSizeA(cb: *CSSBase, cascade: *css.Cascade, sizes: [*:0]const u8) f32
/// ```
///
/// SINCE: 1.9. LVO -136.
///
/// INPUTS:
/// - `cascade` - the cascade whose screen the lengths and the
///   conditions are worked out for.
/// - `sizes` - an `<img>`'s or a `<source>`'s `sizes`, in UTF-8:
///   `(max-width: 600px) 100vw, 50vw`.
///
/// RESULT:
/// The length of the first entry whose media condition holds - or that
/// has none -, in CSS pixels; -1 where no entry does, and when there was
/// not the memory: the caller then takes the viewport's width, `100vw`,
/// as HTML does.
///
/// BEHAVIOR:
/// The attribute is split at its commas. An entry is a media condition
/// - not a media type: `screen and (...)` is no entry - and a length
/// after it, or a length alone. An entry whose length is not one - a
/// percentage, a negative length, a word - is passed over, and so is
/// `auto`, which HTML gives the width the picture is laid out at only
/// where it is loaded lazily. Lengths relative to the viewport (`vw`)
/// and the font (`em`) and math functions are worked out against the
/// screen the cascade was made with.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing changes hands: `sizes` is read during the call alone.
///
/// NOTES:
/// It runs on the cascade's own stack, through exec's `StackRun`.
/// html.library divides the widths of a `srcset`'s `w` candidates by
/// it to have their densities.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `MatchMediaA`
///
/// EXAMPLES:
/// ```zig
/// // 1024 pixels wide: 50vw is 512.
/// const width = cb.SourceSizeA(cascade, "(max-width: 600px) 100vw, 50vw");
/// const shown = if (width >= 0) width else viewport_width;
/// ```
pub fn SourceSizeA(cb: *CSSBase, cascade: *css.Cascade, sizes: [*:0]const u8) f32 {
    return _base.onCascadeStack(cb, cascade, sourceSize, .{ _base.cascadeOf(cascade), std.mem.span(sizes) });
}

fn sourceSize(c: *style.cascade.Cascade, sizes: []const u8) f32 {
    const size = (c.sourceSize(sizes) catch return -1) orelse return -1;
    return @floatCast(size);
}
