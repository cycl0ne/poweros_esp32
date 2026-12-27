// SPDX-License-Identifier: MIT
//! TransformPath: every point of a path moved through a matrix, in place.

const sdk = @import("sdk");
const vector = sdk.vector;
const _base = @import("../vector_base.zig");
const VectorBase = _base.VectorBase;

/// Every point of the path moved through the matrix, in place.
///
/// SYNOPSIS:
/// ```zig
/// fn TransformPath(vb: *VectorBase, path: *vector.Path, matrix: *const vector.Matrix) void
/// ```
///
/// SINCE: 1.11. LVO -148.
///
/// INPUTS:
/// - `path` - the path.
/// - `matrix` - the path's units to the ones it is to be in.
///
/// RESULT:
/// None: the path is changed.
///
/// BEHAVIOR:
/// Each segment's points, its control points with its end, go through
/// the matrix, and so do the start of the contour being built and the
/// current point: a segment added after it, or a close, goes on from
/// where the matrix put them. An affine map keeps a line a line and a
/// curve the same curve, so the path is the one it was, in other units;
/// an arc is cubics already when it is added, and is mapped exactly too,
/// under a skew or a scale that differs across and down.
///
/// What that is for: a stroke laid in the units of the screen rather
/// than of the path - SVG's `vector-effect: non-scaling-stroke` -, the
/// path moved into the screen's units first and stroked with no matrix,
/// its width and dashes the screen's; and one path built of pieces each
/// in units of its own - a clip path of several transformed shapes -,
/// each moved as it is added.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The path is the caller's and changed; the matrix is only read.
///
/// NOTES:
/// A matrix that squashes the path flat - a scale of 0 - leaves it with
/// no area; it is still there, and may be moved again.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `StrokePath`, `FillPath`, `PathBounds`
///
/// EXAMPLES:
/// ```zig
/// // A stroke 2 pixels wide on the screen, however the shape is turned
/// // and squeezed: the paint's units moved with the path.
/// vb.TransformPath(path, &matrix);
/// paint.matrix = matrix.then(paint.matrix);
/// _ = vb.StrokePath(canvas, path, null, &paint, &.{ .width = 2 });
/// ```
pub fn TransformPath(vb: *VectorBase, path: *vector.Path, matrix: *const vector.Matrix) void {
    _ = vb;
    _base.pathOf(path).transform(matrix.*);
}
