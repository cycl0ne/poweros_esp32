// SPDX-License-Identifier: MPL-2.0
//! TextLength64: how far some text moves the point, in 64ths of a pixel.

const sdk = @import("sdk");
const graphics = sdk.graphics;
const GraphicsBase = @import("../graphics.zig").GraphicsBase;
const rastport = @import("../rastport/_rastport.zig");
const _text = @import("_text.zig");
const RastPort = rastport.RastPort;

/// How far some text moves the point, in 64ths of a pixel, without
/// drawing it: what its advances come to before the end is rounded.
///
/// SYNOPSIS:
/// ```zig
/// fn TextLength64(_: *GraphicsBase, rp: *RastPort, string: [*]const u8, count: u32) i32
/// ```
///
/// SINCE: 0.67. LVO -380.
///
/// INPUTS:
/// - `rp` - the RastPort. Its font, text style, letter and word spacing,
///   text direction, text orientation and `RPTAG_FractionalText` decide
///   the answer.
/// - `string` - the text, UTF-8, as `Text` takes it.
/// - `count` - its length in bytes.
///
/// RESULT:
/// The 64ths of a pixel the text's advances and spacing come to, laid
/// out as `TextLength` lays it out. With `RPTAG_FractionalText` that is
/// the advances as the font has them, added up unrounded - `TextLength`
/// is this rounded to whole pixels, the half up, from where the point's
/// fraction (`RPTAG_TextFraction`) puts it -; without it, it is
/// `TextLength` times 64. With no font set the answer is 0 and the error
/// is `GERR_NO_FONT`; for a text in a column that could not be laid
/// out, 0 and `GERR_NO_MEMORY`.
///
/// BEHAVIOR:
/// As `TextLength`: the text is laid out as `Text` draws it, shaped by
/// its fonts' hooks, in a column along the column, read from right to
/// left as far as the point moves to the left. Only a font that shapes
/// its text and whose hook answers in 64ths (`SHAPEREQ_IN_64THS`) has
/// advances finer than a pixel; a glyph of any other font counts its
/// whole pixels. Bold and extended add whole pixels.
///
/// A program that lays text out itself measures its pieces with this
/// and adds them up as 64ths: a line of several pieces then comes out
/// as wide as one text of them would, where whole pixels rounded piece
/// by piece would not.
///
/// CONTEXT:
/// - Waits: as `TextLength`.
/// - Interrupts: no.
/// - Locks: none needed; no spinlock may be held with a font that makes
///   glyphs or shapes its text.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing the caller has to free.
///
/// SEE ALSO:
/// `TextLength`, `SetRPAttrs` (`RPTAG_FractionalText`), `Text`
///
/// EXAMPLES:
/// ```zig
/// gb.SetRPAttrs(rp, &tags(.{ .{ graphics.RPTAG_FractionalText, 1 } }));
/// const sixty_fourths = gb.TextLength64(rp, word.ptr, word.len);
/// ```
pub fn TextLength64(gb: *GraphicsBase, rp: *RastPort, string: [*]const u8, count: u32) i32 {
    rp.last_error = graphics.GERR_OK;
    const font = rp.font orelse {
        rp.last_error = graphics.GERR_NO_FONT;
        return 0;
    };
    const room = _text.measure(gb, font, rp.text_style, string, count, _text.spacingOf(rp), _text.wayOf(rp)) orelse {
        rp.last_error = graphics.GERR_NO_MEMORY;
        return 0;
    };
    return if (rp.fractional_text) room.exact else room.width * 64;
}
