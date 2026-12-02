// SPDX-License-Identifier: MPL-2.0
//! A screen moved to another display: `ScreenToBoard`, and `follow` for
//! a screen whose new display is of another size than the screen.
//!
//! **What it draws in there** is what a screen opening there draws in:
//! the display's home where no screen draws in it, else a buffer of its
//! own of the home's size and format. So the screen is its new display's
//! size - one mode a board. Its RastPort, which programs hold
//! (`SA_RastPort`), is put on the new buffer (graphics.library's
//! `SetRPAttrs`, `RPTAG_BitMap`), and its layers go to the new display
//! with what they show (layers.library's `RehomeLayerInfo`) - each
//! window's RastPort with them, and the one its gadgets draw through
//! (`ObtainGIRPort`) put where the window's now draws. The bar and the
//! ground are sized to the new size, and the bar drawn again.
//!
//! **Its windows are laid out** as for a screen whose size changed: an
//! edge of a window on the screen's edge stays on it - the top edge
//! counting as on it down to the bar's bottom - so a backdrop spans the
//! new screen and a window along the bottom stays at the bottom; a
//! window on neither edge of a side keeps its middle where it was, as
//! the new size is to the old. Each is then kept on the screen and
//! within its limits by `ChangeWindowBox`, which tells its program as
//! any size or move does.
//!
//! A window's limits are numbers, set when it opened: its size there the
//! least, its screen's size the most, unless its program said otherwise.
//! So that a window as big as its screen may be as big as the new one, a
//! largest size that was the screen's is the new screen's; so that one
//! spanning a side spans it, its smallest size on that side is no more
//! than the new span.
//!
//! **It is shown** at the top of its new display - in front there, for
//! `ScreenToBoard`; where it stood in the order, for `follow`. The
//! display it left shows the screen behind it, and is off the desk once
//! none is left. Its home, where the screen drew in it, is painted black,
//! as a closed screen leaves it. A buffer of the screen's own that it
//! left is given back once no batch of drawing holds it.
//!
//! **Refused**, with nothing changed: a display in another pixel format
//! than the screen's - what the layers keep, and the pens of every
//! RastPort on it, are in the screen's - a board with no room or no
//! memory for it, and a plain screen (`_plain.zig`), which stays on its
//! monitor.
//!
//! A display left with no screen is shown a plain one: the input task is
//! woken to open it (`_plain.owe`). One the screen comes to whose only
//! screen is its plain one keeps it behind the screen, and the screen in
//! a buffer of its own: it is shown in one change, drawn whole.
//!
//! A screen keeps the way its windows are drawn - each in a buffer of
//! its own, or on the display - that the board it opened on chose
//! (`RTGBF_COMPOSE`): layers.library draws either way on any board.

const sdk = @import("sdk");
const exec = sdk.exec;
const graphics = sdk.graphics;
const rtg = sdk.rtg;
const TagItem = sdk.utility.TagItem;
const IntuitionBase = @import("../intuition.zig").IntuitionBase;
const _screen = @import("_screen.zig");
const Screen = _screen.Screen;
const Display = _screen.Display;
const _window = @import("../window/_window.zig");
const Window = _window.Window;

/// How long a buffer the screen left is waited for while a batch of
/// drawing still holds it: this many steps of `held_step_us`.
const held_steps = 100;
const held_step_us = 10_000;

/// A screen moved to a board's display - one made for it, as for a screen
/// that opens there, where the board has none.
///
/// INPUTS:
/// - `ib` - the library, the screens' lock held.
/// - `s` - the screen.
/// - `board` - a board rtg.library lists.
///
/// RESULT:
/// True, also for a screen that is on the board already. False, with
/// nothing changed: a board that is gone, a board that shows nothing and
/// has no monitor to light, a plain screen, or what `onto` refuses.
pub fn move(ib: *IntuitionBase, s: *Screen, board: *rtg.RtgBoard) bool {
    if (s.display.board == board) return true;
    if (s.plain or board.info.flags & rtg.boards.RTGBF_GONE != 0) return false;
    if (_screen.displayOf(ib, board)) |display| return onto(ib, s, display, true);
    const picture = @import("openscreentaglist.zig").firstPicture(ib, board, null) catch return false;
    const display = _screen.addDisplay(ib, board, picture) orelse return false;
    if (onto(ib, s, display, true)) return true;
    _screen.dropDisplay(ib, display);
    return false;
}

/// A screen put on another display, made again at the size of the
/// display's home, as the file says.
///
/// INPUTS:
/// - `ib` - the library, the screens' lock held.
/// - `s` - the screen.
/// - `to` - the display, not the screen's own.
/// - `front` - in front on it; else where it stands in the order of
///   screens, for a caller walking that order.
///
/// RESULT:
/// True. False, with nothing changed, for a display in another pixel
/// format, or with no room or memory for a buffer of the screen's.
pub fn onto(ib: *IntuitionBase, s: *Screen, to: *Display, front: bool) bool {
    const rb = ib.rtg_base orelse return false;
    const from = s.display;
    const home = to.home;
    const old = s.bitmap;
    if (from == to) return true;
    if (home.format != old.format) return false;
    const own = _screen.inUse(ib, home);
    const fresh = if (!own) home else rb.AllocBitMap(to.board, home.width, home.height, @intFromEnum(home.format), rtg.bitmaps.RTGBMF_DISPLAYABLE | rtg.bitmaps.PIXMAPF_SCREEN) orelse
        return false;
    const was_own = s.own_bitmap;
    if (!remake(ib, s, to, fresh, own)) {
        if (own) rb.FreeBitMap(fresh);
        return false;
    }
    if (front) _screen.restack(ib, s, true) else _screen.showFront(ib, to);
    leave(ib, from, old, was_own);
    @import("../input/pointer.zig").update(ib);
    return true;
}

/// Screen `s` made again on display `to`, drawing in `fresh` - the
/// display's home, or a buffer of the screen's own (`own`) of the home's
/// size: its RastPort and its layers put on `fresh` with what they show,
/// its bar and ground sized to it, its windows laid out for it, and what
/// a layer could not keep repaired. `to` may be the display it is on,
/// put in another mode (`_mode.zig`). The buffer it drew in before is
/// the caller's to give back; the display is the caller's to show.
///
/// RESULT:
/// True. False, with nothing changed, where its layers cannot be moved
/// (layers.library's `RehomeLayerInfo`, for want of memory).
pub fn remake(ib: *IntuitionBase, s: *Screen, to: *Display, fresh: *rtg.RtgBitMap, own: bool) bool {
    const gb = ib.graphics_base;
    const lb = ib.layers_base;
    const old = s.bitmap;
    lb.LockLayerInfo(s.layer_info);
    gb.SetRPAttrs(s.rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_BitMap, .data = @intFromPtr(fresh) }, .{} });
    if (!lb.RehomeLayerInfo(s.layer_info, s.rp)) {
        gb.SetRPAttrs(s.rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_BitMap, .data = @intFromPtr(old) }, .{} });
        lb.UnlockLayerInfo(s.layer_info);
        return false;
    }
    lb.UnlockLayerInfo(s.layer_info);
    gadgetsAlong(ib, s);

    const old_width = s.width;
    const old_height = s.height;
    s.bitmap = fresh;
    // A buffer of the program's own it showed (`ChangeScreenBuffer`) is
    // of the old size: the screen's own is shown.
    s.shown = fresh;
    s.surface = @intFromPtr(fresh);
    s.own_bitmap = own;
    s.display = to;
    s.width = @intCast(fresh.width);
    s.height = @intCast(fresh.height);
    s.top = 0;
    s.laid_width = to.board.info.width;
    // The row shown above it is as wide as the display it was on.
    _screen.dropBlank(ib, s);
    if (s.bar) |bar| _ = lb.SizeLayer(bar, s.width - old_width, 0);
    if (s.ground) |ground| _ = lb.SizeLayer(ground, s.width - old_width, s.height - old_height);
    _screen.drawBar(ib, s);
    layOut(ib, s, old_width, old_height);
    // What a layer could not keep - a simple-refresh window's - is owed:
    // its border and gadgets drawn, its program told.
    _window.repairScreen(ib, s);
    return true;
}

/// The RastPort each window's gadgets draw through put where the window's
/// own draws since its layers moved: the screen's new picture, or the
/// window's buffer on a display whose windows are composed. Left behind,
/// gadgets would draw in a picture given back.
fn gadgetsAlong(ib: *IntuitionBase, s: *Screen) void {
    const gb = ib.graphics_base;
    var node = s.windows.head;
    while (node) |n| : (node = n.succ) {
        if (n.succ == null) break;
        const w: *Window = @ptrCast(@alignCast(n));
        const gi_rp = w.gi_rp orelse continue;
        var bitmap: usize = 0;
        var surface: usize = 0;
        gb.GetRPAttrs(_window.innerRastPort(w), &[_]TagItem{
            .{ .tag = graphics.RPTAG_BitMap, .data = @intFromPtr(&bitmap) },
            .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
            .{},
        });
        const buffer: TagItem = if (bitmap != 0)
            .{ .tag = graphics.RPTAG_BitMap, .data = bitmap }
        else
            .{ .tag = graphics.RPTAG_Surface, .data = surface };
        gb.SetRPAttrs(gi_rp, &[_]TagItem{ buffer, .{} });
    }
}

/// The screen's windows laid out on it at its new size, `old_width` by
/// `old_height` before, each by `along` on both sides and then kept on
/// the screen and within its limits by `ChangeWindowBox`.
fn layOut(ib: *IntuitionBase, s: *Screen, old_width: i32, old_height: i32) void {
    var node = s.windows.head;
    while (node) |n| : (node = n.succ) {
        if (n.succ == null) break;
        const w: *Window = @ptrCast(@alignCast(n));
        const across = along(w.left, w.width, 0, old_width, s.width);
        const down = along(w.top, w.height, s.bar_height, old_height, s.height);
        if (w.max_width == old_width) w.max_width = s.width;
        if (w.max_height == old_height) w.max_height = s.height;
        if (across.spans) w.min_width = @min(w.min_width, across.size);
        if (down.spans) w.min_height = @min(w.min_height, down.size);
        ib.iface().ChangeWindowBox(@ptrCast(w), across.start, down.start, across.size, down.size);
    }
}

/// One side of a window on a screen whose span on that side went from
/// `old_span` to `new_span`: an edge on the screen's edge stays on it -
/// the near edge counting as on it up to `near` - so a window on both
/// spans the new screen (`spans`), and one on neither keeps its middle
/// where it was, as the new span is to the old.
///
/// INPUTS:
/// - `start`, `size` - the window's edge and its size on that side.
/// - `near` - how far in the near edge still counts as the screen's.
/// - `old_span`, `new_span` - the screen's size on that side, before and
///   now.
fn along(start: i32, size: i32, near: i32, old_span: i32, new_span: i32) struct { start: i32, size: i32, spans: bool = false } {
    const on_near = start <= near;
    const on_far = start + size >= old_span;
    if (on_near and on_far) return .{ .start = start, .size = size + new_span - old_span, .spans = true };
    if (on_far) return .{ .start = start + new_span - old_span, .size = size };
    if (on_near or old_span <= 0) return .{ .start = start, .size = size };
    const middle: i64 = start + @divTrunc(size, 2);
    const moved: i32 = @intCast(@divTrunc(middle * new_span, old_span));
    return .{ .start = moved - @divTrunc(size, 2), .size = size };
}

/// The display a screen left, `old` the buffer it drew in there: the
/// screen behind it shown, and the display off the desk with the last
/// one - a plain screen comes there then. The display's home, where the
/// screen drew in it, is painted black - no screen draws there now, and
/// it is what the display shows with none. A board that is gone shows
/// nothing. A buffer of the screen's own goes once nothing holds it.
fn leave(ib: *IntuitionBase, from: *Display, old: *rtg.RtgBitMap, was_own: bool) void {
    const rb = ib.rtg_base orelse return;
    if (from.board.info.flags & rtg.boards.RTGBF_GONE != 0) {
        _ = rb.ShowBitMap(from.board, null);
    } else {
        if (!was_own) blacken(ib, old);
        _screen.showFront(ib, from);
    }
    if (was_own) letGo(ib, old);
    _screen.dropDisplay(ib, from);
    @import("_plain.zig").owe(ib);
}

/// A buffer painted black, all of it: a display's home no screen is on.
fn blacken(ib: *IntuitionBase, bitmap: *rtg.RtgBitMap) void {
    const gb = ib.graphics_base;
    const rp = gb.CreateRastPortTagList(&[_]TagItem{ .{ .tag = graphics.RPTAG_BitMap, .data = @intFromPtr(bitmap) }, .{} }) orelse return;
    defer gb.FreeRastPort(rp);
    _screen.setPen(ib, rp, graphics.penRGB(0, 0, 0));
    gb.RectFill(rp, &.{ .max_x = @intCast(bitmap.width), .max_y = @intCast(bitmap.height) });
}

/// A buffer of the screen's own it left, given back once no batch of
/// drawing holds it (graphics.library's `BeginDraw` counts in it). One
/// still held after a second is left, and said in the log: a buffer lost
/// rather than one freed under a batch.
pub fn letGo(ib: *IntuitionBase, bitmap: *rtg.RtgBitMap) void {
    const rb = ib.rtg_base orelse return;
    var waited: u32 = 0;
    while (@atomicLoad(u32, &bitmap.held, .acquire) != 0) : (waited += 1) {
        if (waited == held_steps) {
            exec.kprintf(ib.sys_base, "intuition.library: a screen's old buffer is still drawn in, and is left\n", .{});
            return;
        }
        @import("../misc/_misc.zig").wait(ib, held_step_us);
    }
    rb.FreeBitMap(bitmap);
}

// --- tests (host: ./zig build test) -----------------------------------------
//
// A moved screen is tested with the other screens in intuition.zig, where
// boards can be made; `along` is arithmetic and tested here.

const testing = @import("std").testing;

test "along: an edge on the screen's stays on it, both edges span the screen, neither keeps its middle" {
    // Spanning a 1024 wide screen: spans 1280.
    const both = along(0, 1024, 0, 1024, 1280);
    try testing.expectEqual(@as(i32, 1280), both.size);
    try testing.expect(both.spans);
    // On the far edge only: moved with it, its size kept.
    const right = along(824, 200, 0, 1024, 1280);
    try testing.expectEqual(@as(i32, 1080), right.start);
    try testing.expectEqual(@as(i32, 200), right.size);
    try testing.expect(!right.spans);
    // On the near edge only, the bar's bottom counting as the top edge.
    const top = along(20, 100, 24, 768, 800);
    try testing.expectEqual(@as(i32, 20), top.start);
    try testing.expectEqual(@as(i32, 100), top.size);
    // On neither: its middle where it was, as 1280 is to 1024 - a window
    // in the middle stays in the middle.
    const middle = along(312, 400, 0, 1024, 1280);
    try testing.expectEqual(@as(i32, 440), middle.start);
    try testing.expectEqual(@as(i32, 400), middle.size);
    // Smaller: a backdrop under the bar spans the smaller screen too.
    const down = along(24, 744, 24, 768, 600);
    try testing.expectEqual(@as(i32, 24), down.start);
    try testing.expectEqual(@as(i32, 576), down.size);
}
