// SPDX-License-Identifier: MPL-2.0
//! Gadgets in windows: what the gadget calls share, and what the input side
//! and the window calls ask of a window's gadgets.
//!
//! A window's gadgets are a list linked through each gadget's `next`, its
//! head in the window. The list is changed and walked only with the screen
//! list's semaphore held, which the input task holds for every event, so a
//! gadget is never taken out from under a press.
//!
//! A gadget's box can be relative to the window's right and bottom edges
//! and its size (`GA_RelRight`, `GA_RelWidth`, ...), so where it is on the
//! window is worked out from the window's size every time it is needed.
//!
//! Drawing goes through `GM_RENDER` with the window's RastPort obtained by
//! `ObtainGIRPort`, which holds the window's layer until `ReleaseGIRPort`:
//! that is what lets a gadget draw from the input task while a program draws
//! in the same window.

const sdk = @import("sdk");
const exec = sdk.exec;
const graphics = sdk.graphics;
const layers = sdk.layers;
const intuition = sdk.intuition;
const classusr = intuition.classusr;
const gc = intuition.gadgetclass;
const Object = intuition.Object;
const TagItem = sdk.utility.TagItem;
const IntuitionBase = @import("../intuition.zig").IntuitionBase;
const _window = @import("../window/_window.zig");
const Window = _window.Window;
const gadgetclass = @import("../classes/gadgetclass.zig");
const gadgetOf = gadgetclass.gadgetOf;
const groupgclass = @import("../classes/groupgclass.zig");

/// Where a gadget is, in its window's coordinates.
pub const Box = struct { left: i32, top: i32, width: i32, height: i32 };

/// A gadget's box on a window `width` by `height`.
pub fn boxIn(g: *const gadgetclass.Data, width: i32, height: i32) Box {
    return .{
        .left = if (g.flags & gadgetclass.GFLG_RELRIGHT != 0) width - 1 + g.left else g.left,
        .top = if (g.flags & gadgetclass.GFLG_RELBOTTOM != 0) height - 1 + g.top else g.top,
        .width = if (g.flags & gadgetclass.GFLG_RELWIDTH != 0) width + g.width else g.width,
        .height = if (g.flags & gadgetclass.GFLG_RELHEIGHT != 0) height + g.height else g.height,
    };
}

pub fn box(ib: *IntuitionBase, w: *Window, o: *Object) Box {
    const gi = infoFor(ib, w, o);
    return boxIn(gadgetOf(ib, o), gi.domain_width, gi.domain_height);
}

/// The RastPorts `ObtainGIRPort` has given out and the layer each one had
/// locked for it, so that `ReleaseGIRPort` - which is told only the
/// RastPort - can let the right one go.
///
/// A window's gadget RastPort is only ever handed out with that window's
/// layer held, so at most one entry per window is live, and the calls nest
/// no deeper than a class redrawing inside its own render. Eight is room
/// for every window that could be drawing at once and then some; past that
/// the obtain refuses, which reads as "nowhere to draw" and is the answer
/// the call has always been allowed to give.
pub const held_max = 8;

pub const Held = extern struct {
    rp: ?*graphics.RastPort = null,
    layer: ?*layers.Layer = null,
};

pub fn hold(ib: *IntuitionBase, rp: *graphics.RastPort, layer: *layers.Layer) bool {
    _window.lock(ib);
    defer _window.unlock(ib);
    for (&ib.held) |*slot| {
        if (slot.rp != null) continue;
        slot.* = .{ .rp = rp, .layer = layer };
        return true;
    }
    return false;
}

pub fn drop(ib: *IntuitionBase, rp: *graphics.RastPort) ?*layers.Layer {
    _window.lock(ib);
    defer _window.unlock(ib);
    // The newest first: a nested obtain of the same RastPort is released
    // before the one it was made inside.
    var i = ib.held.len;
    while (i > 0) {
        i -= 1;
        if (ib.held[i].rp != rp) continue;
        const layer = ib.held[i].layer;
        ib.held[i] = .{};
        return layer;
    }
    return null;
}

/// What a gadget of this window is told about where it is.
pub fn info(w: *Window) classusr.GadgetInfo {
    // A GimmeZeroZero window's gadgets belong to its interior, which is a
    // layer of its own: their boxes are measured from that corner and
    // against its size, and a point in the window reaches them by having
    // that corner taken off it. For every other window the two are the same
    // place, so there is nothing to take off.
    const origin = _window.innerOrigin(w);
    const size = _window.innerSize(w);
    return .{
        .screen = @ptrCast(w.screen),
        .window = @ptrCast(w),
        .draw_info = drawInfoOf(w),
        .detail_pen = w.detail_pen,
        .block_pen = w.block_pen,
        .rast_port = w.gi_rp,
        .layer = _window.innerLayer(w),
        .domain_left = origin.x,
        .domain_top = origin.y,
        .domain_width = size.width,
        .domain_height = size.height,
    };
}

/// The DrawInfo a window's gadgets are handed: its screen's, or while the
/// window is not the active one the screen's for such a window
/// (`DRIF_INACTIVE`), so that what shows a choice or a value goes grey with
/// the window, as its border does. A window that never takes the
/// activation, or has no border to show it by - a dock, a desktop, a
/// keyboard on the screen - says nothing by its gadgets either: it keeps
/// the screen's.
pub fn drawInfoOf(w: *Window) *intuition.screens.DrawInfo {
    if (w.flags & (_window.WF_ACTIVE | _window.WF_NOACTIVATE | _window.WF_BORDERLESS) != 0) return &w.screen.draw_info;
    return &w.screen.inactive_draw_info;
}

/// The gadgets of a window's room and of its requesters drawn again, back
/// to front, after the window became the active one or stopped being it:
/// they are drawn by whether it is (`drawInfoOf`). Those in the border are
/// drawn with the border; a hidden window is drawn when it is shown.
pub fn renderForActivation(ib: *IntuitionBase, w: *Window) void {
    if (w.flags & (_window.WF_NOACTIVATE | _window.WF_BORDERLESS) != 0) return;
    if (w.more_flags & _window.WMF_HIDDEN != 0) return;
    if (w.gadgets) |first| {
        var count: u32 = 0;
        var o: ?*Object = first;
        while (o) |g| : (o = gadgetOf(ib, g).next) count += 1;
        while (count > 0) {
            count -= 1;
            const g = nth(ib, first, count) orelse continue;
            if (!inBorder(ib, w, g)) render(ib, w, g, gc.GREDRAW_REDRAW);
        }
    }
    var req = w.first_request;
    while (req) |r| : (req = r.older) {
        if (r.gadgets) |first| renderRange(ib, w, first, -1);
    }
}

/// A point in the window, in the coordinates its gadgets are measured in.
pub fn toDomain(w: *Window, x: i32, y: i32) struct { x: i32, y: i32 } {
    const origin = _window.innerOrigin(w);
    return .{ .x = x - origin.x, .y = y - origin.y };
}

/// What this particular gadget is told about where it is.
///
/// A gadget of a GimmeZeroZero window belongs to its interior, which is a
/// layer of its own - unless it is part of the border (`inBorder`), with
/// the window's own furniture. The border is the outer layer
/// and the whole window is its room, so such a gadget is measured from the
/// window's corner and there is nothing to take off a point to reach it.
pub fn infoFor(ib: *IntuitionBase, w: *Window, o: *Object) classusr.GadgetInfo {
    var gi = placeFor(ib, w, o);
    gi.clip = gadgetOf(ib, o).clip;
    return gi;
}

/// Where a gadget is drawn and measured: its window's room, a requester's,
/// or the border's.
fn placeFor(ib: *IntuitionBase, w: *Window, o: *Object) classusr.GadgetInfo {
    var gi = info(w);
    // A requester's gadget lives in the requester: measured from its corner
    // and against its size, drawn through its layer.
    if (gadgetOf(ib, o).requester) |req| {
        const origin = _window.innerOrigin(w);
        gi.requester = req;
        gi.layer = req.layer;
        gi.domain_left = origin.x + req.left;
        gi.domain_top = origin.y + req.top;
        gi.domain_width = req.width;
        gi.domain_height = req.height;
        return gi;
    }
    if (w.inner_layer == null) return gi;
    if (!inBorder(ib, w, o)) return gi;
    gi.layer = w.layer;
    gi.domain_left = 0;
    gi.domain_top = 0;
    gi.domain_width = w.width;
    gi.domain_height = w.height;
    return gi;
}

/// Whether a gadget is part of its window's border: one that says it lives
/// in a border, and in a GimmeZeroZero window one that says `GA_GZZGadget`.
/// Such a gadget is measured from the window's own corner and drawn with
/// the border every time the border is drawn.
pub fn inBorder(ib: *IntuitionBase, w: *Window, o: *Object) bool {
    const g = gadgetOf(ib, o);
    if (g.requester != null) return false;
    if (g.activation & gadgetclass.GACT_BORDER != 0) return true;
    return w.inner_layer != null and g.flags & gadgetclass.GFLG_GZZGADGET != 0;
}

/// A point in the window, in the coordinates this gadget is measured in.
pub fn toDomainFor(ib: *IntuitionBase, w: *Window, o: *Object, x: i32, y: i32) struct { x: i32, y: i32 } {
    const gi = infoFor(ib, w, o);
    return .{ .x = x - gi.domain_left, .y = y - gi.domain_top };
}

/// One gadget drawn. Drawn whole or for what changed, it is drawn aside
/// (`renderAside`), or over the border for a gadget in the border
/// (`renderOverBorder`); drawn for a mark or toggled, in place, since what
/// it draws then may be nothing, or depend on what is there.
pub fn render(ib: *IntuitionBase, w: *Window, o: *Object, redraw: u32) void {
    var gi = infoFor(ib, w, o);
    const it = ib.iface();
    const rp = it.ObtainGIRPort(&gi) orelse return;
    defer it.ReleaseGIRPort(rp);
    var msg = gc.GpRender{ .gadget_info = &gi, .rast_port = rp, .redraw = redraw };
    const whole_or_update = redraw == gc.GREDRAW_REDRAW or redraw == gc.GREDRAW_UPDATE;
    if (whole_or_update) {
        const drawn = if (inBorder(ib, w, o)) renderOverBorder(ib, w, o, &gi, rp, &msg) else renderAside(ib, o, &gi, rp, &msg);
        if (drawn) return;
    }
    _ = it.SendMessage(o, @ptrCast(&msg));
}

/// A gadget in the border drawn over the border without ever showing half
/// of it, as the border itself is drawn (`_window.drawBorder`): through a
/// RastPort that draws in the window's own coordinates and sends what
/// falls in the gadget's box to a picture of the box's size, the border
/// painted there first and the gadget over it, and the picture put on the
/// window in one copy. A border gadget paints only its own shapes, so
/// whatever it drew before and draws no longer - a pressed look let go -
/// goes with the border painted under it. The picture is the gadget's
/// size, whatever the window's.
/// False, and nothing drawn, when the picture cannot be had: the caller
/// draws in place.
fn renderOverBorder(ib: *IntuitionBase, w: *Window, o: *Object, gi: *classusr.GadgetInfo, rp: *graphics.RastPort, msg: *gc.GpRender) bool {
    const gb = ib.graphics_base;
    const place = boxIn(gadgetOf(ib, o), gi.domain_width, gi.domain_height);
    if (place.width <= 0 or place.height <= 0) return false;
    const area = graphics.Rect{ .min_x = place.left, .min_y = place.top, .max_x = place.left + place.width, .max_y = place.top + place.height };
    const surface = gb.AllocBitMapTagList(&[_]TagItem{
        .{ .tag = graphics.BMTAG_Width, .data = @intCast(place.width) },
        .{ .tag = graphics.BMTAG_Height, .data = @intCast(place.height) },
        .{ .tag = graphics.BMTAG_Friend, .data = @intFromPtr(rp) },
        .{},
    }) orelse return false;
    defer gb.FreeBitMap(surface);

    // The window's font and pens, as the gadget would find them in place.
    var font: usize = 0;
    var front: usize = 0;
    var back: usize = 0;
    var mode: usize = 0;
    gb.GetRPAttrs(rp, &[_]TagItem{
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&font) },
        .{ .tag = graphics.RPTAG_APen, .data = @intFromPtr(&front) },
        .{ .tag = graphics.RPTAG_BPen, .data = @intFromPtr(&back) },
        .{ .tag = graphics.RPTAG_DrMd, .data = @intFromPtr(&mode) },
        .{},
    });
    // Its own surface is the display's, as a window's RastPort's is: what
    // bounds its clip and says its format. Every write goes to the target.
    var target = graphics.ClipTarget{ .rect = area, .surface = surface, .dx = -place.left, .dy = -place.top };
    const whole = graphics.Rect{ .max_x = w.width, .max_y = w.height };
    const over = gb.CreateRastPortTagList(&[_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = w.screen.surface },
        .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&whole) },
        .{ .tag = graphics.RPTAG_ClipTargets, .data = @intFromPtr(&target) },
        .{ .tag = graphics.RPTAG_Font, .data = font },
        .{ .tag = graphics.RPTAG_APen, .data = front },
        .{ .tag = graphics.RPTAG_BPen, .data = back },
        .{ .tag = graphics.RPTAG_DrMd, .data = mode },
        .{},
    }) orelse return false;
    defer gb.FreeRastPort(over);

    _window.paintBorder(ib, w, over);
    msg.rast_port = over;
    _ = ib.iface().SendMessage(o, @ptrCast(msg));
    gb.BltBitMapRastPort(surface, 0, 0, rp, place.left, place.top, place.width, place.height);
    return true;
}

/// A gadget drawn over itself without ever showing half of it: drawn
/// into a picture of its box kept aside, and that put on the window in one
/// copy. The gadget draws through a RastPort in the window's coordinates
/// that sends what falls in the box to the picture, as a size draws an
/// area (`paintAside`), so the picture is the box's size wherever the box
/// is, and a box as large as the window's room is drawn aside as well as
/// a small one; a clip holds the drawing to the box. Only the part of the
/// box that is in the room and inside the gadget's clip is drawn and
/// copied: a gadget a scrolled group shows half of has a picture of that
/// half. The box starts as what the gadget is drawn over in place: the
/// window's ground - or its requester's fill - painted as its layer
/// paints it. A layer that paints no ground leaves the gadget to draw on
/// what is there, and nothing but the place itself has that: such a
/// gadget is drawn in place. A gadget in the border is drawn by
/// `renderOverBorder` instead.
/// False, and nothing drawn, when none of the box shows, the picture
/// cannot be had or the layer paints no ground: the caller draws in place.
fn renderAside(ib: *IntuitionBase, o: *Object, gi: *classusr.GadgetInfo, rp: *graphics.RastPort, msg: *gc.GpRender) bool {
    const gb = ib.graphics_base;
    const w: *Window = @ptrCast(@alignCast(gi.window));
    const place = boxIn(gadgetOf(ib, o), gi.domain_width, gi.domain_height);
    const room = graphics.Rect{ .max_x = gi.domain_width, .max_y = gi.domain_height };
    const whole = graphics.Rect{ .min_x = place.left, .min_y = place.top, .max_x = place.left + place.width, .max_y = place.top + place.height };
    const area = graphics.Rect.intersect(graphics.Rect.intersect(whole, room), gi.clip);
    if (area.isEmpty()) return false;

    // The window's ground, font and pens.
    var ground: usize = 0;
    var font: usize = 0;
    var front: usize = 0;
    var back: usize = 0;
    var mode: usize = 0;
    gb.GetRPAttrs(rp, &[_]TagItem{
        .{ .tag = graphics.RPTAG_BackFill, .data = @intFromPtr(&ground) },
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&font) },
        .{ .tag = graphics.RPTAG_APen, .data = @intFromPtr(&front) },
        .{ .tag = graphics.RPTAG_BPen, .data = @intFromPtr(&back) },
        .{ .tag = graphics.RPTAG_DrMd, .data = @intFromPtr(&mode) },
        .{},
    });
    if (ground == graphics.BACKFILL_NONE) return false;

    const surface = gb.AllocBitMapTagList(&[_]TagItem{
        .{ .tag = graphics.BMTAG_Width, .data = @intCast(area.width()) },
        .{ .tag = graphics.BMTAG_Height, .data = @intCast(area.height()) },
        .{ .tag = graphics.BMTAG_Friend, .data = @intFromPtr(rp) },
        .{},
    }) orelse return false;
    defer gb.FreeBitMap(surface);
    // Its own surface is the display's, as a window's RastPort's is: what
    // bounds its clip and says its format. Every write goes to the target.
    var target = graphics.ClipTarget{ .rect = area, .surface = surface, .dx = -area.min_x, .dy = -area.min_y };
    const aside = gb.CreateRastPortTagList(&[_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = w.screen.surface },
        .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&area) },
        .{ .tag = graphics.RPTAG_ClipTargets, .data = @intFromPtr(&target) },
        .{ .tag = graphics.RPTAG_BackFill, .data = ground },
        .{},
    }) orelse return false;
    defer gb.FreeRastPort(aside);
    gb.EraseRect(aside, &area);
    gb.SetRPAttrs(aside, &[_]TagItem{
        .{ .tag = graphics.RPTAG_Font, .data = font },
        .{ .tag = graphics.RPTAG_APen, .data = front },
        .{ .tag = graphics.RPTAG_BPen, .data = back },
        .{ .tag = graphics.RPTAG_DrMd, .data = mode },
        // The ground is down already: what EraseRect puts down is left as
        // it is.
        .{ .tag = graphics.RPTAG_BackFill, .data = graphics.BACKFILL_NONE },
        .{},
    });

    msg.rast_port = aside;
    _ = ib.iface().SendMessage(o, @ptrCast(msg));
    gb.BltBitMapRastPort(surface, 0, 0, rp, area.min_x, area.min_y, area.width(), area.height());
    return true;
}

/// The largest picture `paintArea` takes for a band, in bytes at four a
/// pixel: an area as large as a large window is drawn a band of rows at a
/// time rather than through one picture of the whole of it.
const aside_most: u64 = 1 << 20;

/// The `n`th gadget along from `first`, or null past the end.
fn nth(ib: *IntuitionBase, first: *Object, n: u32) ?*Object {
    var o: ?*Object = first;
    var i: u32 = 0;
    while (i < n) : (i += 1) o = gadgetOf(ib, o orelse return null).next;
    return o;
}

/// A run of gadgets drawn **back to front**: the last of the list first, the
/// head of it last. The list is in front-to-back order - `hit` takes the
/// first one it finds - so painting it the other way round leaves the gadget
/// that would win a press on top of the ones it overlaps.
///
/// The list is linked one way only, so each step walks to the gadget it
/// wants. There are a handful of gadgets to a window; this is not the place
/// that needs a second link.
pub fn renderRange(ib: *IntuitionBase, w: *Window, first: *Object, count: i32) void {
    var n: u32 = 0;
    var o: ?*Object = first;
    while (o) |g| : (o = gadgetOf(ib, g).next) {
        n += 1;
        if (count >= 0 and n >= @as(u32, @intCast(count))) break;
    }
    while (n > 0) {
        n -= 1;
        render(ib, w, nth(ib, first, n) orelse continue, gc.GREDRAW_REDRAW);
    }
}

/// Every gadget of the window drawn: after its border, and after a simple
/// window is uncovered.
pub fn renderAll(ib: *IntuitionBase, w: *Window) void {
    renderRange(ib, w, w.gadgets orelse return, -1);
}

// --- after a size -------------------------------------------------------------
//
// A window being sized is drawn again at every step of the pointer, so
// nothing of it may be cleared on the window first and drawn over after:
// what is between the two shows, step after step. The border is
// `drawBorder`'s, a strip at a time. Everything else intuition draws - the
// gadgets of the window's room and the ground where the size left
// something behind - is drawn here, an area at a time, each into a picture
// of the area kept aside and put on the window in one copy, so every pixel
// of it changes once, to what it ends up as. Where the ground goes on
// something the program drew, that is the program's to draw again: it is
// added to the window's damage, and the refresh after the size tells it.

/// Where a size leaves something of the window's room behind: the old
/// place of each gadget that moves or grows with an edge, and - in a window
/// whose room is the whole window - where its right and bottom border were.
/// In the room's coordinates, the ones its gadgets are measured in.
pub const Behind = struct {
    places: [behind_max]graphics.Rect = undefined,
    count: usize = 0,

    /// One more place. With no room left it joins the last one, which then
    /// reaches over whatever lay between the two as well.
    pub fn add(behind: *Behind, place: graphics.Rect) void {
        if (place.isEmpty()) return;
        if (behind.count == behind.places.len) {
            const last = &behind.places[behind.count - 1];
            last.* = graphics.Rect.unionWith(last.*, place);
            return;
        }
        behind.places[behind.count] = place;
        behind.count += 1;
    }
};

/// How many places `Behind` keeps apart. A window has a few gadgets on its
/// edges, not dozens.
const behind_max = 16;

/// Before a window changes size: the place of every gadget of its room
/// placed against its right or bottom edge, or sized by them, which the
/// size will leave. A gadget in the border is not counted: the border is
/// drawn whole after a size, and where it was is the caller's to count.
pub fn leftBehind(ib: *IntuitionBase, w: *Window, behind: *Behind) void {
    var next = w.gadgets;
    while (next) |o| : (next = gadgetOf(ib, o).next) {
        if (gadgetOf(ib, o).flags & gadgetclass.GFLG_RELATIVE == 0) continue;
        if (inBorder(ib, w, o)) continue;
        const b = box(ib, w, o);
        behind.add(.{ .min_x = b.left, .min_y = b.top, .max_x = b.left + b.width, .max_y = b.top + b.height });
    }
}

/// After a size: the places it left behind, cut to the room's inside, and
/// every gadget of the room drawn again (`paintArea`). The places left
/// behind are the room's damage as well: what the program drew there is
/// under the ground now. The border and its gadgets are `drawBorder`'s.
pub fn redrawRoom(ib: *IntuitionBase, w: *Window, behind: *const Behind) void {
    const whole = roomWhole(w);
    // Inside the border: in a window whose room is the whole window, what
    // is left behind in the border is the border's to draw.
    const inside = if (w.inner_layer != null) whole else graphics.Rect{
        .min_x = w.border_left,
        .min_y = w.border_top,
        .max_x = w.width - w.border_right,
        .max_y = w.height - w.border_bottom,
    };
    for (behind.places[0..behind.count]) |place| {
        const there = graphics.Rect.intersect(place, inside);
        paintArea(ib, w, there);
        if (!there.isEmpty()) _ = ib.layers_base.DamageLayer(_window.innerLayer(w), &there);
    }
    var next = w.gadgets;
    while (next) |o| : (next = gadgetOf(ib, o).next) {
        if (inBorder(ib, w, o)) continue;
        const b = box(ib, w, o);
        paintArea(ib, w, graphics.Rect.intersect(.{ .min_x = b.left, .min_y = b.top, .max_x = b.left + b.width, .max_y = b.top + b.height }, whole));
    }
}

/// The window's room, in its own coordinates.
fn roomWhole(w: *Window) graphics.Rect {
    const room = info(w);
    return .{ .max_x = room.domain_width, .max_y = room.domain_height };
}

/// `area` of the window's room - in the coordinates its gadgets are
/// measured in - drawn again without ever showing half of it: the window's
/// ground, as its layer paints it, and over it every gadget of the room
/// that reaches into the area, back to front, each as `ObtainGIRPort`
/// would hand it its RastPort. All of it is drawn into a picture of the
/// area kept aside, which is put on the window in one copy. An area
/// larger than `aside_most` is drawn a band of rows at a time - the
/// GadgetInfo's clip narrowed to the band, so that a group draws only the
/// members that reach into it - and without the memory for a picture a
/// band is drawn in place.
pub fn paintArea(ib: *IntuitionBase, w: *Window, area: graphics.Rect) void {
    if (area.isEmpty()) return;
    const width: u64 = @intCast(area.width());
    const height: u64 = @intCast(area.height());
    const most: u64 = aside_most / (width * 4);
    const rows: i32 = @intCast(@max(@as(u64, 1), @min(most, height)));
    var top = area.min_y;
    while (top < area.max_y) : (top += rows) {
        const band = graphics.Rect{ .min_x = area.min_x, .min_y = top, .max_x = area.max_x, .max_y = @min(top + rows, area.max_y) };
        if (!paintAside(ib, w, band)) paintInPlace(ib, w, band);
    }
}

/// One band of `paintArea`, through a picture; false, and nothing drawn,
/// without the memory for one.
fn paintAside(ib: *IntuitionBase, w: *Window, area: graphics.Rect) bool {
    const gb = ib.graphics_base;
    const it = ib.iface();
    const gi_rp = w.gi_rp orelse return false;
    const surface = gb.AllocBitMapTagList(&[_]TagItem{
        .{ .tag = graphics.BMTAG_Width, .data = @intCast(area.width()) },
        .{ .tag = graphics.BMTAG_Height, .data = @intCast(area.height()) },
        .{ .tag = graphics.BMTAG_Friend, .data = @intFromPtr(w.rp) },
        .{},
    }) orelse return false;
    defer gb.FreeBitMap(surface);

    // A RastPort that draws in the room's coordinates and sends what falls
    // in the area to the picture. Its own surface is the display's, as a
    // window's RastPort's is: what bounds its clip and says its format.
    // The ground is painted as the room's layer paints it, and the gadgets
    // are drawn in the font they are handed on the window.
    var ground: usize = 0;
    var font: usize = 0;
    gb.GetRPAttrs(_window.innerRastPort(w), &[_]TagItem{ .{ .tag = graphics.RPTAG_BackFill, .data = @intFromPtr(&ground) }, .{} });
    gb.GetRPAttrs(gi_rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&font) }, .{} });
    var target = graphics.ClipTarget{ .rect = area, .surface = surface, .dx = -area.min_x, .dy = -area.min_y };
    const whole = roomWhole(w);
    const rp = gb.CreateRastPortTagList(&[_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = w.screen.surface },
        .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&whole) },
        .{ .tag = graphics.RPTAG_ClipTargets, .data = @intFromPtr(&target) },
        .{ .tag = graphics.RPTAG_BackFill, .data = ground },
        .{},
    }) orelse return false;
    defer gb.FreeRastPort(rp);
    gb.EraseRect(rp, &area);

    const Draw = struct {
        ib: *IntuitionBase,
        w: *Window,
        rp: *graphics.RastPort,
        font: usize,
        whole: graphics.Rect,
        area: graphics.Rect,
        fn each(draw: *const @This(), o: *Object) void {
            var gi = infoFor(draw.ib, draw.w, o);
            // The band alone: a group draws only the members that reach
            // into it.
            gi.clip = graphics.Rect.intersect(gi.clip, draw.area);
            const clip = graphics.Rect.intersect(draw.whole, gi.clip);
            draw.ib.graphics_base.SetRPAttrs(draw.rp, &[_]TagItem{
                .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) },
                .{ .tag = graphics.RPTAG_APen, .data = draw.w.detail_pen },
                .{ .tag = graphics.RPTAG_BPen, .data = draw.w.block_pen },
                .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 },
                .{ .tag = graphics.RPTAG_Font, .data = draw.font },
                .{},
            });
            var msg = gc.GpRender{ .gadget_info = &gi, .rast_port = draw.rp, .redraw = gc.GREDRAW_REDRAW };
            _ = draw.ib.iface().SendMessage(o, @ptrCast(&msg));
        }
    };
    const draw = Draw{ .ib = ib, .w = w, .rp = rp, .font = font, .whole = whole, .area = area };
    eachInRoom(ib, w, area, &draw, Draw.each);

    var gi = info(w);
    const shown = it.ObtainGIRPort(&gi) orelse return true;
    defer it.ReleaseGIRPort(shown);
    gb.BltBitMapRastPort(surface, 0, 0, shown, area.min_x, area.min_y, area.width(), area.height());
    return true;
}

/// One band of `paintArea` drawn in place: the ground, then the gadgets.
fn paintInPlace(ib: *IntuitionBase, w: *Window, area: graphics.Rect) void {
    const it = ib.iface();
    var gi = info(w);
    if (it.ObtainGIRPort(&gi)) |rp| {
        ib.graphics_base.EraseRect(rp, &area);
        it.ReleaseGIRPort(rp);
    }
    const Draw = struct {
        ib: *IntuitionBase,
        w: *Window,
        fn each(draw: *const @This(), o: *Object) void {
            render(draw.ib, draw.w, o, gc.GREDRAW_REDRAW);
        }
    };
    eachInRoom(ib, w, area, &Draw{ .ib = ib, .w = w }, Draw.each);
}

/// Every gadget of the window's room - not one in its border - whose box
/// reaches into `area`, back to front, handed to `each`.
fn eachInRoom(ib: *IntuitionBase, w: *Window, area: graphics.Rect, context: anytype, comptime each: fn (@TypeOf(context), *Object) void) void {
    const first = w.gadgets orelse return;
    var count: u32 = 0;
    var next: ?*Object = first;
    while (next) |o| : (next = gadgetOf(ib, o).next) count += 1;
    while (count > 0) {
        count -= 1;
        const o = nth(ib, first, count) orelse continue;
        if (inBorder(ib, w, o)) continue;
        const b = box(ib, w, o);
        if (b.left >= area.max_x or b.left + b.width <= area.min_x) continue;
        if (b.top >= area.max_y or b.top + b.height <= area.min_y) continue;
        each(context, o);
    }
}

/// `o`, and then every member of a group inside it, depth first: a
/// gadget and all the gadgets it is made of, which is what joins a window
/// or a requester with it and leaves with it.
pub fn visit(ib: *IntuitionBase, o: *Object, context: anytype, comptime each: fn (@TypeOf(context), *Object) void) void {
    each(context, o);
    const list = groupgclass.memberList(ib, o) orelse return;
    var state: ?*exec.MinNode = list.head;
    while (ib.iface().NextObject(&state)) |member| visit(ib, member, context, each);
}

/// A gadget and what it is made of given to a window - and to one of its
/// requesters, or none - or, with null, given back.
pub fn claim(ib: *IntuitionBase, o: *Object, w: ?*Window, req: ?*intuition.Requester) void {
    const Owner = struct {
        ib: *IntuitionBase,
        w: ?*Window,
        req: ?*intuition.Requester,
        fn each(owner: *const @This(), member: *Object) void {
            const g = gadgetOf(owner.ib, member);
            g.window = owner.w;
            g.requester = owner.req;
        }
    };
    const owner = Owner{ .ib = ib, .w = w, .req = req };
    visit(ib, o, &owner, Owner.each);
}

/// The next gadget of this window that takes the keyboard, starting after
/// `from` and coming round to it; null when no other does. `back` walks the
/// list the other way, which is what a shifted Tab asks for.
///
/// Every gadget of the list is looked at, and every member of a group in
/// it where the group stands in the list: a line of text in a layout is
/// reached as one of the window's own is.
///
/// The list is linked one way only, so backwards means walking it forwards
/// and keeping the last one that qualified.
pub fn tabFrom(ib: *IntuitionBase, w: *Window, from: *Object, back: bool) ?*Object {
    const Search = struct {
        ib: *IntuitionBase,
        from: *Object,
        first: ?*Object = null,
        before: ?*Object = null,
        after: ?*Object = null,
        last: ?*Object = null,
        seen: bool = false,

        fn each(search: *@This(), o: *Object) void {
            if (o == search.from) {
                search.seen = true;
                return;
            }
            const g = gadgetOf(search.ib, o);
            if (g.flags & gadgetclass.GFLG_TABCYCLE == 0) return;
            if (g.flags & gadgetclass.GFLG_DISABLED != 0) return;
            if (search.first == null) search.first = o;
            search.last = o;
            if (search.seen) {
                if (search.after == null) search.after = o;
            } else {
                search.before = o;
            }
        }
    };
    var search = Search{ .ib = ib, .from = from };
    var next = listOf(ib, w, from);
    while (next) |o| : (next = gadgetOf(ib, o).next) visit(ib, o, &search, Search.each);
    // Round the list either way, so Tab in the last one reaches the first.
    return if (back) (search.before orelse search.last) else (search.after orelse search.first);
}

/// The gadget that has the input when `o` has it: `o`, or the member of a
/// group in it that its hit test handed the press to.
pub fn innermost(ib: *IntuitionBase, o: *Object) *Object {
    var at = o;
    while (groupgclass.activeMember(ib, at)) |member| at = member;
    return at;
}

/// The gadget the pointer is over when its hit test has just found `o`:
/// `o`, or the member of a group in it under the point. While a member
/// has the input it is not always the one `innermost` names: a group
/// keeps the member with the input whatever its hit test finds.
pub fn innermostUnder(ib: *IntuitionBase, o: *Object) *Object {
    var at = o;
    while (groupgclass.memberUnder(ib, at)) |member| at = member;
    return at;
}

/// A gadget told the room it is measured against has changed: when the
/// window opened with it, when it was added, and when the window is
/// resized under it.
///
/// The gadget's own box is worked out from the window's size every time it
/// is used, so nothing here needs this - it is what lets a class that
/// arranges something of its own hear about the change.
pub fn layout(ib: *IntuitionBase, w: *Window, first: ?*Object, initial: bool) void {
    var next = first;
    while (next) |o| : (next = gadgetOf(ib, o).next) {
        var gi = infoFor(ib, w, o);
        var msg = gc.GpLayout{ .gadget_info = &gi, .initial = @intFromBool(initial) };
        _ = ib.iface().SendMessage(o, @ptrCast(&msg));
    }
}

/// The last of `count` gadgets linked from `first` (-1: all of them).
pub fn lastOf(ib: *IntuitionBase, first: *Object, count: i32) *Object {
    var last = first;
    var n: i32 = 1;
    while (count < 0 or n < count) : (n += 1) {
        last = gadgetOf(ib, last).next orelse break;
    }
    return last;
}

/// `first` through `last` told to lay themselves out, and no further.
pub fn layoutRange(ib: *IntuitionBase, w: *Window, first: *Object, last: *Object, initial: bool) void {
    var gi = info(w);
    var next: ?*Object = first;
    while (next) |o| : (next = gadgetOf(ib, o).next) {
        var msg = gc.GpLayout{ .gadget_info = &gi, .initial = @intFromBool(initial) };
        _ = ib.iface().SendMessage(o, @ptrCast(&msg));
        if (o == last) break;
    }
}

/// What a point in a window landed on.
pub const Hit = union(enum) {
    /// No gadget of this window is there.
    none,
    /// This one, and it will take the press.
    gadget: *Object,
    /// A gadget is there but is disabled. The press belongs to it all the
    /// same: it is swallowed, not offered to whatever lies behind.
    disabled,
};

/// The gadget of the window at (x, y), in the window's coordinates: the
/// first in the list whose box holds the point and that says it is hit.
///
/// A gadget is asked whether it is hit **before** its disabled flag is
/// looked at, because a gadget answers for its own shape whether or not it
/// can be used. The walk then stops either way, so a disabled gadget covers
/// what is under it rather than letting a press through to it.
/// `x` and `y` are in the window's own coordinates. Each gadget is asked in
/// the room it is measured in, which for a GimmeZeroZero window is not the
/// same for all of them.
pub fn hit(ib: *IntuitionBase, w: *Window, x: i32, y: i32) Hit {
    return hitList(ib, w, w.gadgets, x, y);
}

/// The same for any list of the window's: a requester's.
pub fn hitList(ib: *IntuitionBase, w: *Window, first: ?*Object, x: i32, y: i32) Hit {
    var next = first;
    while (next) |o| : (next = gadgetOf(ib, o).next) {
        const g = gadgetOf(ib, o);
        var gi = infoFor(ib, w, o);
        const b = boxIn(g, gi.domain_width, gi.domain_height);
        const at_x = x - gi.domain_left;
        const at_y = y - gi.domain_top;
        if (at_x < b.left or at_y < b.top or at_x >= b.left + b.width or at_y >= b.top + b.height) continue;
        var msg = gc.GpHitTest{ .gadget_info = &gi, .mouse = .{ .x = at_x - b.left, .y = at_y - b.top } };
        if (ib.iface().SendMessage(o, @ptrCast(&msg)) != gc.GMR_GADGETHIT) continue;
        if (g.flags & gadgetclass.GFLG_DISABLED != 0) return .disabled;
        return .{ .gadget = o };
    }
    return .none;
}

/// The wheel turned at `x`, `y` in the window: `GM_WHEEL` to the gadget
/// of the window's own whose box holds the point, the first on the list.
/// Only the box decides, with no `GM_HITTEST`: a group's hit test marks the
/// member it finds as the one a press goes to - and the one hovered -,
/// which a turn of the wheel has no business changing. A gadget whose
/// value the turn changed is reported as a press let go is
/// (`IDCMP_GADGETUP`), when it asked to be. Whether a gadget took it.
pub fn wheelAt(ib: *IntuitionBase, w: *Window, x: i32, y: i32, across: i32, down: i32, qualifier: u32) bool {
    var next = w.gadgets;
    while (next) |o| : (next = gadgetOf(ib, o).next) {
        const g = gadgetOf(ib, o);
        var gi = infoFor(ib, w, o);
        const b = boxIn(g, gi.domain_width, gi.domain_height);
        const at_x = x - gi.domain_left;
        const at_y = y - gi.domain_top;
        if (at_x < b.left or at_y < b.top or at_x >= b.left + b.width or at_y >= b.top + b.height) continue;
        if (g.flags & gadgetclass.GFLG_DISABLED != 0) return false;
        var code: i32 = 0;
        var msg = gc.GpWheel{
            .gadget_info = &gi,
            .mouse = .{ .x = at_x - b.left, .y = at_y - b.top },
            .across = across,
            .down = down,
            .qualifier = qualifier,
            .termination = &code,
        };
        const answer = ib.iface().SendMessage(o, @ptrCast(&msg));
        if (answer & gc.GMWR_VERIFY == gc.GMWR_VERIFY) {
            const reported = msg.gadget orelse o;
            if (gadgetOf(ib, reported).activation & gadgetclass.GACT_RELVERIFY != 0) {
                _ = _window.sendWith(ib, w, @import("sdk").intuition.windows.IDCMP_GADGETUP, @bitCast(code), reported);
            }
        }
        return answer != gc.GMWR_NOTHING;
    }
    return false;
}

/// The gadget a press in `o` is reported as, for what `flag` asks
/// (`GACT_RELVERIFY`, `GACT_IMMEDIATE`, `GACT_ENDGADGET`): the innermost
/// of `o` and the members of groups inside it that have the input which
/// asked for it, or null when none did. A button in a layout reports
/// itself, with its own ID; a group whose members ask for nothing reports
/// as the group.
pub fn reporter(ib: *IntuitionBase, o: *Object, flag: u32) ?*Object {
    var found: ?*Object = null;
    var at: ?*Object = o;
    while (at) |g| : (at = groupgclass.activeMember(ib, g)) {
        if (gadgetOf(ib, g).activation & flag != 0) found = g;
    }
    return found;
}

/// The list a gadget is on: its requester's, or the window's own.
pub fn listOf(ib: *IntuitionBase, w: *Window, o: *Object) ?*Object {
    if (gadgetOf(ib, o).requester) |req| return req.gadgets;
    return w.gadgets;
}

/// A window closing: its gadgets are the program's again.
pub fn detach(ib: *IntuitionBase, w: *Window) void {
    var next = w.gadgets;
    while (next) |o| : (next = gadgetOf(ib, o).next) claim(ib, o, null, null);
    w.gadgets = null;
}

/// OnGadget's and OffGadget's work: `GA_Disabled` set, and the gadget drawn
/// again when its class left that to the caller.
pub fn setDisabled(ib: *IntuitionBase, gadget: *Object, window: *Window, disabled: bool) void {
    const it = ib.iface();
    const tags = [_]TagItem{ .{ .tag = gc.GA_Disabled, .data = @intFromBool(disabled) }, .{} };
    if (it.SetGadgetAttrsTagList(gadget, @ptrCast(window), &tags) != 0) {
        it.RefreshGList(gadget, @ptrCast(window), 1);
    }
}
