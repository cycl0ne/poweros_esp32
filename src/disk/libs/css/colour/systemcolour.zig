// SPDX-License-Identifier: MIT
//! SystemColour: one of the system's colours, as an element has it.

const std = @import("std");
const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// A system colour as the element styled `element` has it: the
/// cascade's palette, light or dark as the element's colour scheme is
/// used.
///
/// SYNOPSIS:
/// ```zig
/// fn SystemColour(cb: *CSSBase, cascade: *const css.Cascade, element: ?*const css.Style, colour: u32) u32
/// ```
///
/// SINCE: 1.5. LVO -124.
///
/// INPUTS:
/// - `cascade` - the cascade whose palette (`CSSA_Palette`) and whose
///   user's scheme (`CSSA_Scheme`) are asked.
/// - `element` - an element's style, from `StyleElement` or
///   `StylePseudo` of this cascade; null for the scheme the user
///   prefers.
/// - `colour` - which: `CSSSC_CANVAS`, `CSSSC_CANVAS_TEXT`,
///   `CSSSC_LINK_TEXT` ... (`css.SystemColour`).
///
/// RESULT:
/// The colour, 0xAARRGGBB, alpha in the top byte; 0 for a `colour` the
/// library does not know.
///
/// BEHAVIOR:
/// The colour is the one `Canvas`, `LinkText` and the rest are in the
/// element's style: of the palette the cascade was made with, or the
/// library's own - white `Canvas` and black `CanvasText`, `#121212`
/// and white in the dark -, light or dark as CSS Color Adjust 1 uses
/// the element's scheme: dark where its `color-scheme` allows `dark`
/// alone, or `light` and `dark` and the user prefers dark; light for
/// `normal`, which an element has unless its page says otherwise.
///
/// A program that draws a page asks it for the canvas: where the root
/// and the body have no background, a browser draws the root's
/// scheme's `Canvas` - white on a page that names no scheme, even for a
/// user who prefers dark.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing changes hands.
///
/// NOTES:
/// It reads what the cascade and the style hold, on the caller's stack:
/// nothing is allocated.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CreateCascadeTagList`, `StyleElement`, `ParseColour`
///
/// EXAMPLES:
/// ```zig
/// const root_style = cb.StyleElement(cascade, &root).?;
/// const canvas = cb.SystemColour(cascade, root_style, css.CSSSC_CANVAS);
/// ```
pub fn SystemColour(cb: *CSSBase, cascade: *const css.Cascade, element: ?*const css.Style, colour: u32) u32 {
    _ = cb;
    const which = std.enums.fromInt(css.SystemColour, colour) orelse return 0;
    const settings = &_base.cascadeOf(cascade).settings;
    const dark = if (element) |e| style.computed.usedDarkOf(e.text.color_scheme, settings.dark) else settings.dark;
    const index = @intFromEnum(which);
    if (settings.palette) |palette| return if (dark) palette.dark[index] else palette.light[index];
    return if (dark) style.colour.dark_palette[index] else style.colour.light_palette[index];
}

comptime {
    // The SDK's colours in the library's order.
    const sdk_fields = @typeInfo(css.SystemColour).@"enum".fields;
    const own_fields = @typeInfo(style.colour.System).@"enum".fields;
    if (sdk_fields.len != own_fields.len) @compileError("css.SystemColour: not the library's colours");
    for (sdk_fields, own_fields) |a, b| {
        if (!std.mem.eql(u8, a.name, b.name) or a.value != b.value) @compileError("css.SystemColour: not the library's order");
    }
}
