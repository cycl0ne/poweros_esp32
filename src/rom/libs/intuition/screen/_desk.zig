// SPDX-License-Identifier: MPL-2.0
//! The desk: where the displays stand for the pointer.
//!
//! Every display with a screen on it and a monitor on its board is a
//! place on one desk. Its top left stands where its board's settings
//! line puts it (`PLACE=x,y`, `RTGSET_PLACE`), in pixels. Where the line
//! names no place, the first display in the order rtg.library lists the
//! boards - the main one - stands at the desk's 0,0, and each other one
//! right of the display that ends furthest right so far, in that order,
//! its top in line with that one's, so their edges meet. Displays that
//! overlap, or stand apart, meet nowhere there. Where no display has a monitor, every display with a
//! screen is on the desk all the same, so the pointer is somewhere.
//!
//! The pointer is on one display, at a place on it. A move past an edge
//! where another display's edge meets it goes on there, as far as it went;
//! elsewhere it stops at the edge (`travel`). While a button is held, or a
//! picture is dragged, it stays on its display: what is held - a window,
//! a gadget, a picture laid over the board - is that display's. A screen
//! dragged by its bar goes on with the pointer, and over to the display
//! it crosses to.
//!
//! The pointer's moves are worked out on input.device's task, in
//! intuition's handler, which may not wait for the screens' lock. So the
//! desk is a copy in the base: laid again under the screens' lock whenever
//! a display comes or goes, shows another front screen or its board
//! changes - rtg.library raises a change where a settings line moves a
//! display - (`changed`), and read whole by the handler (`copy`). Each holds
//! the desk's spinlock for the copy alone, as the pointer's own place is
//! handed to its task: a few hundred bytes, while this core switches no
//! task.
//!
//! The display the pointer is on, as intuition's task knows it, is the
//! board the last pointer event named (`input.disp_board`): the handler
//! puts its board into every position it passes on. `pointerDisplay`
//! answers its display - the first on the desk before any event, or while
//! that board has no screen.

const sdk = @import("sdk");
const rtg = sdk.rtg;
const IntuitionBase = @import("../intuition.zig").IntuitionBase;
const _screen = @import("_screen.zig");
const Screen = _screen.Screen;
const Display = _screen.Display;
const _input = @import("../input/_input.zig");

/// How many displays the desk holds.
pub const max_places = 6;

/// A display on the desk: its board; its top left on the desk and its
/// size, in pixels; and the last column and line of it the pointer
/// reaches - its front screen as the display shows it.
pub const Place = extern struct {
    board: ?*rtg.RtgBoard = null,
    left: i32 = 0,
    top: i32 = 0,
    width: i32 = 0,
    height: i32 = 0,
    right: i32 = 0,
    bottom: i32 = 0,
};

/// The displays on the desk, in the boards' order.
pub const Desk = extern struct {
    count: u32 = 0,
    places: [max_places]Place = @splat(.{}),
};

/// The desk laid again from the displays and handed to the handler where
/// it changed. With the screens' lock held.
pub fn changed(ib: *IntuitionBase) void {
    const rb = ib.rtg_base orelse return;
    var desk: Desk = .{};
    lay(ib, rb, &desk, true);
    if (desk.count == 0) lay(ib, rb, &desk, false);
    // Only a holder of the screens' lock writes it, so it is read here
    // without the spinlock.
    if (same(&desk, &ib.desk)) return;
    const sys = ib.sys_base;
    sys.AcquireLock(&ib.desk_lock);
    ib.desk = desk;
    sys.ReleaseLock(&ib.desk_lock);
}

/// The displays with a screen - those with a monitor alone, or all of
/// them - each where its settings line puts it; where it names no place,
/// the first at 0,0 and each other one, in the boards' order, right of
/// the display that ends furthest right so far - the first of them where
/// several do - its top in line with that one's.
fn lay(ib: *IntuitionBase, rb: *sdk.interface.rtg.RtgBase, desk: *Desk, with_monitor: bool) void {
    // The places of the displays that name none, a bit each.
    var unplaced: u32 = 0;
    var board = rb.NextBoard(null);
    while (board) |one| : (board = rb.NextBoard(one)) {
        if (desk.count == max_places) break;
        if (with_monitor and one.info.flags & rtg.boards.RTGBF_NO_DISPLAY != 0) continue;
        const display = _screen.displayOf(ib, one) orelse continue;
        const front = _screen.frontOn(ib, display) orelse continue;
        const width: i32 = @intCast(one.info.width);
        const reach = _input.reachOn(front);
        var line: rtg.RtgSettings = .{};
        _ = rb.GetBoardSettings(one, &line, @sizeOf(rtg.RtgSettings));
        const placed = line.flags & rtg.RTGSET_PLACE != 0;
        desk.places[desk.count] = .{
            .board = one,
            .left = if (placed) line.place_x else 0,
            .top = if (placed) line.place_y else 0,
            .width = width,
            .height = @intCast(one.info.height),
            .right = reach.right,
            .bottom = reach.bottom,
        };
        if (!placed) unplaced |= placeBit(desk.count);
        desk.count += 1;
    }
    for (desk.places[0..desk.count], 0..) |*place, index| {
        if (unplaced & placeBit(index) == 0) continue;
        // The first stays at 0,0.
        if (index > 0) {
            var edge: ?i32 = null;
            var top: i32 = 0;
            for (desk.places[0..desk.count], 0..) |other, other_index| {
                if (unplaced & placeBit(other_index) != 0) continue;
                if (edge != null and other.left + other.width <= edge.?) continue;
                edge = other.left + other.width;
                top = other.top;
            }
            place.left = edge orelse 0;
            place.top = top;
        }
        unplaced &= ~placeBit(index);
    }
}

/// The bit of the place at `index` in a set of them.
fn placeBit(index: usize) u32 {
    return @as(u32, 1) << @intCast(index);
}

fn same(a: *const Desk, b: *const Desk) bool {
    if (a.count != b.count) return false;
    for (a.places[0..a.count], b.places[0..b.count]) |one, other| {
        if (one.board != other.board or one.left != other.left or one.top != other.top) return false;
        if (one.width != other.width or one.height != other.height) return false;
        if (one.right != other.right or one.bottom != other.bottom) return false;
    }
    return true;
}

/// The desk as it was last laid, copied whole into `into`. Never waits:
/// what the handler calls.
pub fn copy(ib: *IntuitionBase, into: *Desk) void {
    const sys = ib.sys_base;
    sys.AcquireLock(&ib.desk_lock);
    into.* = ib.desk;
    sys.ReleaseLock(&ib.desk_lock);
}

/// Where on the desk `board` is, or null when it is not on it. Compares
/// the address alone, so anything may be asked.
pub fn placeOf(desk: *const Desk, board: ?*const anyopaque) ?u32 {
    const wanted = board orelse return null;
    for (desk.places[0..desk.count], 0..) |place, index| {
        if (@as(?*const anyopaque, place.board) == wanted) return @intCast(index);
    }
    return null;
}

/// The pointer after a move: its place on the desk, and its column and
/// line on that display.
pub const Spot = struct { place: u32, x: i32, y: i32 };

/// Where a move of the pointer on the display at `from` to its column `x`
/// and line `y` ends: there, where the display's reach has it; past an
/// edge another display's edge meets - with `cross` - on that display, as
/// far on as it went; elsewhere held to the edge. Across first, then
/// down, so a move along an edge slides along it.
pub fn travel(desk: *const Desk, from: u32, x: i32, y: i32, cross: bool) Spot {
    var spot: Spot = .{ .place = from, .x = x, .y = y };
    var here = desk.places[from];
    if (cross and (spot.x < 0 or spot.x > here.right)) {
        const line = here.top + held(spot.y, here.bottom);
        if (beside(desk, from, spot.x < 0, line)) |next| {
            const there = desk.places[next];
            spot = .{ .place = next, .x = here.left + spot.x - there.left, .y = here.top + spot.y - there.top };
            here = there;
        }
    }
    spot.x = held(spot.x, here.right);
    if (cross and (spot.y < 0 or spot.y > here.bottom)) {
        const column = here.left + spot.x;
        if (above(desk, spot.place, spot.y < 0, column)) |next| {
            const there = desk.places[next];
            spot = .{ .place = next, .x = here.left + spot.x - there.left, .y = here.top + spot.y - there.top };
            here = there;
            spot.x = held(spot.x, here.right);
        }
    }
    spot.y = held(spot.y, here.bottom);
    return spot;
}

/// `value` held from 0 to `last`.
fn held(value: i32, last: i32) i32 {
    return @min(@max(value, 0), @max(last, 0));
}

/// The display whose right edge meets the left edge of the one at `from`
/// (`leftwards`), or whose left edge meets its right edge, on desk line
/// `line`.
fn beside(desk: *const Desk, from: u32, leftwards: bool, line: i32) ?u32 {
    const here = desk.places[from];
    for (desk.places[0..desk.count], 0..) |place, index| {
        if (index == from) continue;
        const meets = if (leftwards) place.left + place.width == here.left else place.left == here.left + here.width;
        if (meets and line >= place.top and line < place.top + place.height) return @intCast(index);
    }
    return null;
}

/// The display whose bottom edge meets the top edge of the one at `from`
/// (`upwards`), or whose top edge meets its bottom edge, at desk column
/// `column`.
fn above(desk: *const Desk, from: u32, upwards: bool, column: i32) ?u32 {
    const here = desk.places[from];
    for (desk.places[0..desk.count], 0..) |place, index| {
        if (index == from) continue;
        const meets = if (upwards) place.top + place.height == here.top else place.top == here.top + here.height;
        if (meets and column >= place.left and column < place.left + place.width) return @intCast(index);
    }
    return null;
}

/// What is added to a place on the display of board `from` to have it
/// counted on the display of board `to`: how far the one stands from the
/// other on the desk. Null when either is not on it.
pub fn between(desk: *const Desk, from: *const rtg.RtgBoard, to: *const rtg.RtgBoard) ?struct { x: i32, y: i32 } {
    const one = desk.places[placeOf(desk, from) orelse return null];
    const other = desk.places[placeOf(desk, to) orelse return null];
    return .{ .x = one.left - other.left, .y = one.top - other.top };
}

/// The display the pointer is on, as intuition's task knows it: the one
/// of the board the last pointer event named, else the first on the
/// desk, else the front screen's. Null while no screen is open. With the
/// screens' lock held.
pub fn pointerDisplay(ib: *IntuitionBase) ?*Display {
    if (ib.input.disp_board) |board| {
        if (_screen.displayOf(ib, board)) |display| return display;
    }
    if (ib.desk.count != 0) {
        if (ib.desk.places[0].board) |board| {
            if (_screen.displayOf(ib, board)) |display| return display;
        }
    }
    const front = _screen.frontmost(ib) orelse return null;
    return front.display;
}

/// The front screen of the display the pointer is on. With the screens'
/// lock held.
pub fn pointerFront(ib: *IntuitionBase) ?*Screen {
    return _screen.frontOn(ib, pointerDisplay(ib) orelse return null);
}

/// The board of the display the pointer is on, from the desk alone - for
/// what may not wait for the screens' lock: the place of the board the
/// last pointer event named, else the first. Null with no display on the
/// desk.
pub fn pointerBoard(ib: *IntuitionBase) ?*rtg.RtgBoard {
    var desk: Desk = undefined;
    copy(ib, &desk);
    if (desk.count == 0) return null;
    const named = @as(*volatile ?*rtg.RtgBoard, &ib.input.disp_board).*;
    return desk.places[placeOf(&desk, named) orelse 0].board;
}

const testing = @import("std").testing;

/// A desk of the displays given, as `lay` places them: `left` and `top`
/// as given, the reach the whole display.
fn deskOf(places: []const Place) Desk {
    var desk: Desk = .{ .count = @intCast(places.len) };
    for (places, 0..) |place, index| {
        desk.places[index] = place;
        desk.places[index].right = place.width - 1;
        desk.places[index].bottom = place.height - 1;
    }
    return desk;
}

test "the pointer across the desk: on past an edge another display meets, held at the others" {
    // 1024 by 768 at the left, 1280 by 800 beside it, tops in line.
    const desk = deskOf(&.{
        .{ .left = 0, .top = 0, .width = 1024, .height = 768 },
        .{ .left = 1024, .top = 0, .width = 1280, .height = 800 },
    });
    // Within a display: where it went.
    try testing.expectEqual(Spot{ .place = 0, .x = 500, .y = 300 }, travel(&desk, 0, 500, 300, true));
    // Past the right edge: on the next display, as far as it went.
    try testing.expectEqual(Spot{ .place = 1, .x = 10, .y = 300 }, travel(&desk, 0, 1034, 300, true));
    // And back past its left edge.
    try testing.expectEqual(Spot{ .place = 0, .x = 1019, .y = 300 }, travel(&desk, 1, -5, 300, true));
    // Below the shorter display's bottom no edge meets: held at the edge.
    try testing.expectEqual(Spot{ .place = 1, .x = 0, .y = 790 }, travel(&desk, 1, -5, 790, true));
    // The desk's own edges hold it.
    try testing.expectEqual(Spot{ .place = 0, .x = 0, .y = 0 }, travel(&desk, 0, -40, -9, true));
    try testing.expectEqual(Spot{ .place = 1, .x = 1279, .y = 799 }, travel(&desk, 1, 1400, 900, true));
    // A move across and down at once crosses, then slides down the new
    // display - held at its bottom.
    try testing.expectEqual(Spot{ .place = 1, .x = 6, .y = 799 }, travel(&desk, 0, 1030, 820, true));
    // Without crossing - a button held - it stays on its display.
    try testing.expectEqual(Spot{ .place = 0, .x = 1023, .y = 300 }, travel(&desk, 0, 1034, 300, false));
}

test "the pointer across the desk: displays one above the other, and one apart" {
    // 800 by 600 above a 1024 by 768 that stands 100 further left.
    const stacked = deskOf(&.{
        .{ .left = 100, .top = 0, .width = 800, .height = 600 },
        .{ .left = 0, .top = 600, .width = 1024, .height = 768 },
    });
    try testing.expectEqual(Spot{ .place = 1, .x = 150, .y = 4 }, travel(&stacked, 0, 50, 604, true));
    try testing.expectEqual(Spot{ .place = 0, .x = 0, .y = 597 }, travel(&stacked, 1, 100, -3, true));
    // Below where the upper display does not reach: held at the edge.
    try testing.expectEqual(Spot{ .place = 1, .x = 950, .y = 0 }, travel(&stacked, 1, 950, -3, true));

    // A gap between two displays: no edge meets, so it stays.
    const apart = deskOf(&.{
        .{ .left = 0, .top = 0, .width = 640, .height = 480 },
        .{ .left = 700, .top = 0, .width = 640, .height = 480 },
    });
    try testing.expectEqual(Spot{ .place = 0, .x = 639, .y = 10 }, travel(&apart, 0, 690, 10, true));
}

test "the desk: a place on one display counted on another, and boards looked up by address" {
    var boards: [2]rtg.RtgBoard = undefined;
    var desk = deskOf(&.{
        .{ .left = 0, .top = 0, .width = 1024, .height = 768 },
        .{ .left = 1024, .top = 0, .width = 1280, .height = 800 },
    });
    desk.places[0].board = &boards[0];
    desk.places[1].board = &boards[1];
    try testing.expectEqual(@as(?u32, 1), placeOf(&desk, &boards[1]));
    try testing.expectEqual(@as(?u32, null), placeOf(&desk, null));
    var stranger: u32 = 0;
    try testing.expectEqual(@as(?u32, null), placeOf(&desk, &stranger));
    // A place on the right display, counted on the left one: 1024 further.
    const offset = between(&desk, &boards[1], &boards[0]).?;
    try testing.expectEqual(@as(i32, 1024), offset.x);
    try testing.expectEqual(@as(i32, 0), offset.y);
    try testing.expectEqual(@as(i32, -1024), between(&desk, &boards[0], &boards[1]).?.x);
}
