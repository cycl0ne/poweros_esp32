// SPDX-License-Identifier: MPL-2.0
//! A display put in another mode with its screens on it: each made again
//! at the new mode's size, as a screen moved to a display of another
//! size is (`_move.remake`), its windows laid out for it.
//!
//! **What puts it there** is its board's settings line (`follow`): a
//! line that names another mode than the last time it was looked at -
//! `C:Rtg SET MODE=`, the Displays tool, settings loaded again, another
//! monitor on the output with a line of its own - puts the display in
//! the board's default, which is the line's mode where the board has it,
//! and the board's own where the line names none. A line that names a
//! mode the board has not got leaves the display as it is. The line is
//! remembered per display from when the display is made, so a display a
//! screen put in a mode of its own (`SA_BoardMode`) keeps it until the
//! line changes. A display an alert is up on is passed over, and put in
//! the mode at the next change of the boards.
//!
//! **Nothing changes until everything is there.** The new home - a
//! picture of the mode's size, black - and a buffer of the new size for
//! each screen that has one of its own are made first. Without the room
//! or the memory for any of them, or with the board refusing the mode,
//! the display stays as it was. So a display with room for one picture
//! keeps its mode while a screen is on it - a panel, which has one mode
//! anyway.
//!
//! **Then the board is put in the mode**, showing the new home, and every
//! screen of the display is made again on it: the one that drew in the
//! old home draws in the new one, each other in its new buffer. The
//! display then shows its front screen, and the old pictures are given
//! back once no batch of drawing holds them. A screen whose layers could
//! not be moved - layers.library short of memory - keeps its old picture
//! and is shown scaled, as a screen on a display put in another mode
//! under it is. A mode of the size the display has - another refresh -
//! is only shown: every screen stays as it is.
//!
//! **Refused** with nothing changed: a mode in another pixel format than
//! the display's home - what the screens' layers keep, and the pens of
//! every RastPort on them, are in that format.

const sdk = @import("sdk");
const exec = sdk.exec;
const rtg = sdk.rtg;
const IntuitionBase = @import("../intuition.zig").IntuitionBase;
const _screen = @import("_screen.zig");
const Screen = _screen.Screen;
const Display = _screen.Display;
const _move = @import("_move.zig");

/// The mode a settings line names: its size and refresh, all 0 for a
/// line that names none.
pub const LineMode = extern struct {
    width: u32 = 0,
    height: u32 = 0,
    refresh_mhz: u32 = 0,

    fn same(line: LineMode, other: LineMode) bool {
        return line.width == other.width and line.height == other.height and line.refresh_mhz == other.refresh_mhz;
    }
};

/// The mode `board`'s settings line in force names: none where it has no
/// line, or one without `RTGSET_MODE`.
pub fn lineOf(ib: *IntuitionBase, board: *rtg.RtgBoard) LineMode {
    const rb = ib.rtg_base orelse return .{};
    var line: rtg.RtgSettings = .{};
    if (rb.GetBoardSettings(board, &line, @sizeOf(rtg.RtgSettings)) != @sizeOf(rtg.RtgSettings)) return .{};
    if (line.flags & rtg.RTGSET_MODE == 0) return .{};
    return .{ .width = line.mode_width, .height = line.mode_height, .refresh_mhz = line.mode_refresh_mhz };
}

/// Each display whose board's settings line names another mode than it
/// did, put in the mode it names now (`change`).
///
/// INPUTS:
/// - `ib` - the library.
///
/// CONTEXT:
/// On the input task, told by rtg.library that the boards changed. It
/// takes the screens' lock and the layers of the screens made again; a
/// show may wait for a frame.
pub fn follow(ib: *IntuitionBase) void {
    const rb = ib.rtg_base orelse return;
    const any = rtg.RTG_ANY;
    const hidden = rtg.boards.RTGBF_GONE | rtg.boards.RTGBF_NO_DISPLAY;
    _screen.lock(ib);
    defer _screen.unlock(ib);
    var node = ib.displays.head;
    while (node) |n| : (node = n.succ) {
        if (n.succ == null) break;
        const display: *Display = @ptrCast(@alignCast(n));
        const board = display.board;
        // Not remembered: a board gone, one with no monitor and one an
        // alert holds are put in the mode when they are there again.
        if (board.info.flags & hidden != 0) continue;
        if (ib.alert.active and (ib.alert.board == null or ib.alert.board == board)) continue;
        const line = lineOf(ib, board);
        if (line.same(display.line)) continue;
        display.line = line;
        var mode: rtg.RtgMode = .{};
        if (rb.BestBoardMode(board, any, any, any, any, &mode) == 0) continue;
        // A mode the board has not got leaves its default its own.
        if (line.width != 0 and (mode.width != line.width or mode.height != line.height)) continue;
        _ = change(ib, display, &mode);
    }
}

/// A screen of the display, the buffer it is made again in, and the one
/// it drew in before.
const Remade = struct {
    screen: *Screen,
    buffer: *rtg.RtgBitMap,
    old: *rtg.RtgBitMap,
};

/// A display put in `mode`, as the file says.
///
/// INPUTS:
/// - `ib` - the library, the screens' lock held.
/// - `display` - the display.
/// - `mode` - a mode of its board, as `GetBoardModes` lists it.
///
/// RESULT:
/// True, also for a display in that mode already. False, with nothing
/// changed, for a mode in another pixel format, no room or memory for
/// the pictures, or a mode the board refuses.
pub fn change(ib: *IntuitionBase, display: *Display, mode: *const rtg.RtgMode) bool {
    const rb = ib.rtg_base orelse return false;
    const sys = ib.sys_base;
    const board = display.board;
    const old_home = display.home;
    const same_size = old_home.width == mode.width and old_home.height == mode.height;
    if (board.info.mode_id == mode.id and same_size) return true;
    if (mode.format != old_home.format) return false;

    // Another refresh: what the display shows, shown in the mode.
    if (same_size) {
        const front = _screen.frontOn(ib, display);
        const whole = [_]rtg.RtgBand{.{ .bitmap = if (front) |s| s.shown else old_home }};
        if (rb.ShowBoard(board, mode.id, &whole, whole.len) != rtg.errors.RTGERR_OK) return false;
        display.banded = false;
        _screen.showFront(ib, display);
        return true;
    }

    var count: usize = 0;
    var node = ib.screen_list.head;
    while (node) |n| : (node = n.succ) {
        if (n.succ == null) break;
        const s: *Screen = @ptrCast(@alignCast(n));
        if (s.display == display) count += 1;
    }
    const memory = sys.AllocVec(@max(count, 1) * @sizeOf(Remade), exec.MEMF_ANY) orelse return false;
    defer sys.FreeVec(memory);
    const remade: [*]Remade = @ptrCast(@alignCast(memory));

    // Every picture first.
    const home = black(rb, board, mode) orelse return false;
    var made: usize = 0;
    node = ib.screen_list.head;
    while (node) |n| : (node = n.succ) {
        if (n.succ == null) break;
        const s: *Screen = @ptrCast(@alignCast(n));
        if (s.display != display) continue;
        const buffer = if (!s.own_bitmap) home else black(rb, board, mode) orelse {
            giveBack(rb, remade[0..made], home);
            return false;
        };
        remade[made] = .{ .screen = s, .buffer = buffer, .old = s.bitmap };
        made += 1;
    }

    // The board in the mode, showing the new home.
    const whole = [_]rtg.RtgBand{.{ .bitmap = home }};
    if (rb.ShowBoard(board, mode.id, &whole, whole.len) != rtg.errors.RTGERR_OK) {
        giveBack(rb, remade[0..made], home);
        return false;
    }
    display.home = home;
    display.banded = false;

    // Each screen made again on it; one that cannot be keeps what it had.
    for (remade[0..made]) |*one| {
        const own = one.buffer != home;
        if (_move.remake(ib, one.screen, display, one.buffer, own)) continue;
        if (own) rb.FreeBitMap(one.buffer);
    }
    _screen.showFront(ib, display);

    // The old pictures, once nothing draws in them.
    for (remade[0..made]) |one| {
        if (one.old != old_home and !_screen.inUse(ib, one.old)) _move.letGo(ib, one.old);
    }
    if (!_screen.inUse(ib, old_home)) _move.letGo(ib, old_home);
    @import("../input/pointer.zig").update(ib);
    return true;
}

/// A buffer of the mode's size the board can show, black. Null without
/// room for it.
fn black(rb: *sdk.interface.rtg.RtgBase, board: *rtg.RtgBoard, mode: *const rtg.RtgMode) ?*rtg.RtgBitMap {
    const picture = rb.AllocBitMap(board, mode.width, mode.height, @intFromEnum(mode.format), rtg.bitmaps.RTGBMF_DISPLAYABLE | rtg.bitmaps.PIXMAPF_SCREEN) orelse
        return null;
    if (picture.pixels) |pixels| {
        const bytes: [*]u8 = @ptrCast(pixels);
        @memset(bytes[0 .. @as(usize, picture.pitch) * picture.height], 0);
    }
    _ = rb.RefreshRect(picture, null);
    return picture;
}

/// What was made for a change that does not happen, given back: the new
/// home and each new buffer of a screen's own.
fn giveBack(rb: *sdk.interface.rtg.RtgBase, remade: []const Remade, home: *rtg.RtgBitMap) void {
    for (remade) |one| {
        if (one.buffer != home) rb.FreeBitMap(one.buffer);
    }
    rb.FreeBitMap(home);
}
