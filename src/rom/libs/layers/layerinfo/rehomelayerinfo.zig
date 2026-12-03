// SPDX-License-Identifier: MPL-2.0
//! RehomeLayerInfo: every layer of a display put on another display.
//!
//! What a layer shows is carried the way this library already carries
//! it. Sharing the display, everything is first kept as a covered piece
//! is - the old display made as small as nothing for one retile - then
//! the new display is put in, and the retile after it puts back what can
//! be seen there. Composed, the buffers are what is shown, and they go to
//! the new display's board as they are.

const sdk = @import("sdk");
const graphics = sdk.graphics;
const layers = sdk.layers;
const rtg = sdk.rtg;
const TagItem = sdk.utility.TagItem;
const Rect = graphics.Rect;
const LayersBase = @import("../layers.zig").LayersBase;
const info_mod = @import("_layerinfo.zig");
const LayerInfo = info_mod.LayerInfo;
const Layer = info_mod.Layer;
const tile = @import("../tile/_tile.zig");
const compose = @import("../compose/_compose.zig");
const super = @import("../super/_super.zig");
const _locks = @import("../locks/_locks.zig");

/// Puts every layer of a display on another display.
///
/// SYNOPSIS:
/// ```zig
/// fn RehomeLayerInfo(lb: *LayersBase, info: *LayerInfo, rp: *graphics.RastPort) bool
/// ```
///
/// SINCE: 0.19. LVO -152.
///
/// INPUTS:
/// - `info` - the LayerInfo.
/// - `rp` - a RastPort on the new display, as `NewLayerInfo` takes one:
///   it says how big the display is and where its pixels are.
///
/// RESULT:
/// True. False, with the LayerInfo as it was, for a display of no size,
/// one in another pixel format than the old one, and - composed - one
/// with no board's buffer behind it, or without memory for what a layer
/// with no buffer paints through (`LATAG_NoBuffer`), or a board that
/// takes no layer's buffer (rtg.library's `RehomeBitMap`).
///
/// BEHAVIOR:
/// The layers stay where they are, in the display's coordinates, in
/// their order and at their sizes; what of a layer is off the new
/// display is off it, as with any layer that hangs over an edge. What
/// each shows and keeps comes along, and each layer's RastPort draws on
/// the new display from then on (graphics.library's `SetRPAttrs`,
/// `RPTAG_BitMap`), its clip cut to it:
///
/// - Sharing the display, every layer's pixels are kept as a covered
///   part of it is - a smart layer's in its keeping, a super layer's in
///   its bitmap - and put back where it can be seen on the new display.
///   A simple layer keeps nothing: what it can see there is painted by
///   its backfill and owed to it (`LAYERREFRESH`), as when a layer is
///   uncovered.
/// - Composed, each layer's buffer goes to the new display's board as
///   it is, a layer with no buffer paints through the new display's
///   memory, and the new display is composed again, all of it. Nothing
///   is owed.
///
/// What no layer covers on the new display is left as it is: the one
/// who made the display covers it with a layer (a screen's ground).
/// A batch of drawing open on the old display (graphics.library's
/// `BeginDraw`) is handed on there, and goes on on the new one.
///
/// CONTEXT:
/// - Waits: for every layer (`LockLayers`), which it holds throughout.
/// - Interrupts: no.
/// - Locks: no spinlock may be held.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The old display stays its owner's, and once this answers true this
/// library draws on it no more: it may go. `rp` stays the caller's; its
/// buffer must last as long as the LayerInfo is on it.
///
/// NOTES:
/// - A layer that has no memory to keep its pixels in is owed them
///   instead (`LAYERREFRESH`), and the layers move all the same.
/// - The pixel formats must be the same: what is kept, and a composed
///   layer's buffer, is in the old display's format.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `NewLayerInfo`, `NewLayerInfoTagList`, `LockLayers`,
/// graphics.library's `SetRPAttrs`, rtg.library's `RehomeBitMap`
///
/// EXAMPLES:
/// ```zig
/// // A screen's display made again in another buffer: the screen's
/// // RastPort put on it first, then its layers.
/// const on_new = [_]TagItem{ .{ .tag = graphics.RPTAG_BitMap, .data = @intFromPtr(fresh) }, .{} };
/// gb.SetRPAttrs(screen_rp, &on_new);
/// if (!lb.RehomeLayerInfo(info, screen_rp)) return error.NotMoved;
/// rb.FreeBitMap(old);
/// ```
pub fn RehomeLayerInfo(lb: *LayersBase, info: *LayerInfo, rp: *graphics.RastPort) bool {
    const gb = lb.graphics_base;
    var bounds: Rect = .{};
    var surface_address: usize = 0;
    var bitmap_address: usize = 0;
    const ask = [_]TagItem{
        .{ .tag = graphics.RPTAG_Bounds, .data = @intFromPtr(&bounds) },
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface_address) },
        .{ .tag = graphics.RPTAG_BitMap, .data = @intFromPtr(&bitmap_address) },
        .{},
    };
    gb.GetRPAttrs(rp, &ask);
    if (bounds.isEmpty() or surface_address == 0) return false;
    const surface: *rtg.Surface = @ptrFromInt(surface_address);
    const bitmap: ?*rtg.RtgBitMap = if (bitmap_address == 0) null else @ptrFromInt(bitmap_address);
    if (surface.format != info.surface.format) return false;

    _locks.holdAll(lb, info);
    defer _locks.releaseAll(lb, info);
    const composed = compose.on(info);
    if (composed) {
        const board: *rtg.RtgBoard = @ptrCast(@alignCast((bitmap orelse return false).board orelse return false));
        if (!compose.rehome(lb, info, board, bitmap.?)) return false;
    } else {
        // Everything kept, as when every layer is covered: for one retile
        // the old display is as small as nothing.
        info.bounds = .{};
        _ = tile.retile(lb, info);
    }

    // The new display in, for this library's own RastPort and for every
    // layer's, each cut to what its layer draws in.
    info.bounds = bounds;
    info.surface = surface;
    info.bitmap = bitmap;
    const buffer_tag: TagItem = if (bitmap) |bm|
        .{ .tag = graphics.RPTAG_BitMap, .data = @intFromPtr(bm) }
    else
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(surface) };
    if (info.display_rp) |own| gb.SetRPAttrs(own, &[_]TagItem{ buffer_tag, .{} });
    var it = info.layers.iterator();
    while (it.next()) |node| {
        const layer: *Layer = @fieldParentPtr("node", node);
        const extent = super.extent(layer);
        gb.SetRPAttrs(layer.rp, &[_]TagItem{ buffer_tag, .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&extent) }, .{} });
    }

    // What each layer can see there, and - sharing the display - its
    // pixels put back, or painted and owed. A keeping that found no
    // memory is owed as well, by the retile.
    _ = tile.retile(lb, info);
    if (composed) compose.show(lb, info, bounds);
    return true;
}
