// SPDX-License-Identifier: MIT
//! PushBackdropLayer: a layer that starts as a copy of what lies under it.

const sdk = @import("sdk");
const vector = sdk.vector;
const _base = @import("../vector_base.zig");
const VectorBase = _base.VectorBase;

/// What is drawn until PopLayer goes onto a layer that starts as a copy of what lies under it, put down at the opacity in a blend mode.
///
/// SYNOPSIS:
/// ```zig
/// fn PushBackdropLayer(vb: *VectorBase, canvas: *vector.Canvas, opacity: f32, mode: u32) i32
/// ```
///
/// SINCE: 1.6. LVO -144.
///
/// INPUTS:
/// - `canvas` - the canvas.
/// - `opacity` - how much of the layer shows when it is put down, 0 to 1.
/// - `mode` - how its colours go onto those under it, `BLEND_*`, as for
///   `PushBlendLayer`.
///
/// RESULT:
/// As `PushLayer`'s: `VECTOR_OK`; `VECTORERR_NOMEM` without the memory
/// for the layer; `VECTORERR_DEPTH` past `MAX_LAYERS`. A `PopLayer` goes
/// with it whatever it answers.
///
/// BEHAVIOR:
/// `PushBlendLayer`, the layer not clear but a copy of what is under it:
/// of the layer it is pushed on, as far as that was drawn on, or of all
/// of the canvas's pens. What is drawn then goes over the copy, and
/// `FilterLayer` or `BlurLayer` work on the copy with it - CSS's
/// `backdrop-filter`: what lies behind a box filtered, inside the box
/// alone, and put down again where it was, before the box's own
/// background is drawn over it.
///
/// A filter whose region is the box clears the layer outside it, so the
/// pop changes nothing there; a clip pushed before it, the box's rounded
/// corners, cuts what the pop puts down.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The layer is the canvas's, given back by the pop or by
/// `DisposeCanvas`.
///
/// NOTES:
/// What lies under a layer is what was drawn before it on the layer it
/// is pushed on, not what the canvas's pens will hold at the end: a
/// group on a layer of its own is the backdrop's edge, as CSS has it.
///
/// BUGS:
/// Without the memory for the layer, what is drawn on it goes straight
/// onto what is under it, as `PushLayer` draws then, and there is no
/// copy to filter.
///
/// SEE ALSO:
/// `PushBlendLayer`, `FilterLayer`, `BlurLayer`, `PopLayer`
///
/// EXAMPLES:
/// ```zig
/// // What lies behind a box blurred: backdrop-filter: blur(8px).
/// _ = vb.PushClip(canvas, box_shape, &matrix, vector.RULE_NONZERO);
/// _ = vb.PushBackdropLayer(canvas, 1, vector.BLEND_NORMAL);
/// _ = vb.BlurLayer(canvas, 8, 8);
/// vb.PopLayer(canvas);
/// vb.PopClip(canvas);
/// ```
pub fn PushBackdropLayer(vb: *VectorBase, canvas: *vector.Canvas, opacity: f32, mode: u32) i32 {
    _ = vb;
    return _base.canvasOf(canvas).pushBackdropLayer(opacity, mode);
}
