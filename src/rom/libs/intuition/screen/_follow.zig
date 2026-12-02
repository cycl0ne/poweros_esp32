// SPDX-License-Identifier: MPL-2.0
//! The screens follow the machine's display.
//!
//! The first board rtg.library lists is the machine's display, and it
//! need not stay the same board: a driver loaded from the disk makes a
//! board that is listed before the one the firmware's picture was shown
//! by, and that one may be gone with it; the settings may make another
//! board the first. The input task is told whenever something about the
//! boards changed (`follow`). The screens of a board that is gone, and
//! those of the board that was the first when another is the first now -
//! the desktop goes with the machine's display - are moved to the first
//! board:
//!
//! - where the first board has screens already, its mode stays - one
//!   mode a board - and a screen of another size is made again in it,
//!   its windows laid out for its new size (`_move.onto`);
//! - else what the old board shows is taken down, so that none of its
//!   buffers is in use, and the screen's buffers are given to the first
//!   board (`RehomeBitMap`): the handles stay, so every RastPort, layer
//!   and window of the screen draws where it drew, and nothing is drawn
//!   again;
//! - the first board is put in the mode nearest the front screen's size,
//!   where no screen was on it before, and shows its screens. A screen
//!   of another size than the mode - one the board has no mode for, or
//!   one the remake had no memory for - is shown scaled, on a board that
//!   scales, until its owner opens it again;
//! - the pointer, where the display it was on went with them, goes to
//!   the display that is left.
//!
//! A screen whose buffers the first board has no room for stays where it
//! is, and its display shows it again; on a board that is gone it is not
//! seen until it is closed.
//!
//! A plain screen (`_plain.zig`) never follows: one on a board that is
//! gone is closed first, one on the board that was the first stays
//! there, and one on the first board stays behind the screens that come
//! - which are made again in its size, as on any board with screens. The
//! input task opens plain screens where boards are left without one
//! once this is done.
//!
//! Every other display keeps its screens, whatever changed of its board:
//! a mode set, a monitor that came or went. One whose settings line names
//! another mode is put in it afterwards (`_mode.follow`). A board whose monitor is away
//! keeps them where they are - off the desk, unseen - and shows them
//! again when a monitor is there. Which board was the first is kept in
//! the base (`first_board`): set by the first display added on the first
//! board, then by each `follow`.
//!
//! A display put in a mode of another width under its screens - a
//! monitor that came without their mode, or one that went - has its
//! bands moved by rtg.library, each from the line it started at as the
//! new width is to the old one, rounded down. Each screen's top on it is
//! moved the same way (`followWidth`) and held where its bar stays on the
//! glass, so the pointer finds every screen where it shows and a drag
//! starts where it is; where a top moved, the display is laid out again.
//! A screen moved to another display follows that display's width the
//! same way.

const sdk = @import("sdk");
const rtg = sdk.rtg;
const IntuitionBase = @import("../intuition.zig").IntuitionBase;
const _screen = @import("_screen.zig");
const Screen = _screen.Screen;
const Display = _screen.Display;

/// The screens of a board that is gone, and of the board that was the
/// first, moved to the first board.
///
/// INPUTS:
/// - `ib` - the library.
///
/// CONTEXT:
/// On the input task, told by rtg.library that the boards changed. It
/// takes the screens' lock and each moved screen's layers; a show may
/// wait for a frame.
pub fn follow(ib: *IntuitionBase) void {
    const rb = ib.rtg_base orelse return;
    const first = rb.NextBoard(null) orelse return;
    _screen.lock(ib);
    defer _screen.unlock(ib);
    const old_first = ib.first_board;
    ib.first_board = first;
    // A gone board's plain screen goes with its board.
    @import("_plain.zig").dropGone(ib);
    // The first board's display where it has screens. Else one is made
    // with the first screen moved there, its home the picture the board
    // shows, else what that screen brings along.
    var to = _screen.displayOf(ib, first);
    const had_screens = to != null;
    const showing = if (to == null) rb.BoardDisplayBitMap(first) else null;
    var front_moved: ?*Screen = null;
    var node = ib.screen_list.head;
    while (node) |n| : (node = n.succ) {
        if (n.succ == null) break;
        const s: *Screen = @ptrCast(@alignCast(n));
        const from = s.display;
        if (from.board == first or s.plain) continue;
        // Every other display keeps its screens: only a board that is gone
        // and the one that was the first give theirs up.
        if (from.board.info.flags & rtg.boards.RTGBF_GONE == 0 and from.board != old_first) continue;
        // Made before anything of the screen moves, so none moves without
        // a display to go on.
        const display = to orelse (_screen.addDisplay(ib, first, showing orelse s.bitmap) orelse break);
        // A display that had screens keeps its mode: a screen of another
        // size is made again in it. One that cannot be goes as it is.
        const home = display.home;
        if (had_screens and (s.bitmap.width != home.width or s.bitmap.height != home.height) and
            @import("_move.zig").onto(ib, s, display, false))
        {
            if (front_moved == null) front_moved = s;
            continue;
        }
        // Nothing of the old board's is shown while its buffers go.
        _ = rb.ShowBitMap(from.board, null);
        ib.layers_base.LockLayerInfo(s.layer_info);
        defer ib.layers_base.UnlockLayerInfo(s.layer_info);
        if (rb.RehomeBitMap(s.bitmap, first) != rtg.errors.RTGERR_OK) {
            // A display made for it, and no screen there: gone again.
            if (to == null) _screen.dropDisplay(ib, display);
            continue;
        }
        if (s.shown != s.bitmap and rb.RehomeBitMap(s.shown, first) != rtg.errors.RTGERR_OK) s.shown = s.bitmap;
        // The row shown above it is as wide as its display: made again
        // when it is needed.
        _screen.dropBlank(ib, s);
        // The display's home goes with its first screen, where the board
        // showed nothing.
        if (to == null and showing == null and from.home != s.bitmap and rb.RehomeBitMap(from.home, first) == rtg.errors.RTGERR_OK) {
            display.home = from.home;
        }
        to = display;
        // A screen that drew in its old display's home has a buffer of
        // its own from now on, where the home is another.
        if (!s.own_bitmap and s.bitmap != display.home) s.own_bitmap = true;
        if (s.own_bitmap and s.bitmap == display.home) s.own_bitmap = false;
        s.display = display;
        // The old display goes with the last screen that leaves it.
        _screen.dropDisplay(ib, from);
        if (front_moved == null) front_moved = s;
    }
    if (front_moved) |moved| {
        const display = to.?;
        // A display no screen was on is put in the mode nearest the screen
        // that now is: its own size where the board has it.
        if (!had_screens) {
            const any = rtg.RTG_ANY;
            var mode: rtg.RtgMode = .{};
            var info: rtg.RtgBoardInfo = .{};
            _ = rb.GetBoardInfo(first, &info, @sizeOf(rtg.RtgBoardInfo));
            const id = rb.BestBoardMode(first, @intCast(moved.width), @intCast(moved.height), any, any, &mode);
            // Put in it before its screens are shown: what a display shows
            // is laid out by the mode's height, which a board in no mode
            // has not got.
            if (id != 0 and id != info.mode_id) _ = rb.ShowBoard(first, id, null, 0);
        }
        // Its tops counted on its width, and shown whatever was up before:
        // the display's bands are other now.
        _ = followWidth(ib, display);
        display.banded = true;
        _screen.showFront(ib, display);
        @import("../input/pointer.zig").update(ib);
    }
    // A display put in a mode of another width: its screens' tops where
    // rtg.library moved their bands, and the display laid out again where
    // one moved. One that kept a screen the first board had no room for
    // shows it again: its picture was taken down for the move. A board
    // that is gone is in no mode and shows nothing.
    var each = ib.displays.head;
    while (each) |n| : (each = n.succ) {
        if (n.succ == null) break;
        const display: *Display = @ptrCast(@alignCast(n));
        if (display.board.info.flags & rtg.boards.RTGBF_GONE != 0) continue;
        const moved = followWidth(ib, display);
        if (moved) display.banded = true;
        if (moved or display.board != first) _screen.showFront(ib, display);
    }
    // A monitor that came or went puts its display on the desk or takes
    // it off, whatever moved.
    @import("_desk.zig").changed(ib);
}

/// The tops of a display's screens counted on the width its board is in:
/// a screen whose top was set on another width - its display put in
/// another mode under it, or the screen moved from another display - has
/// the top moved as rtg.library moves a band's first line, by the ratio
/// of the widths rounded down, and held where its bar stays on the glass.
/// Answers whether a top moved. A board in no mode moves none: its
/// screens' tops wait for its next mode.
///
/// INPUTS:
/// - `ib` - the library, its screens' lock held.
/// - `display` - the display.
fn followWidth(ib: *IntuitionBase, display: *const Display) bool {
    const width = display.board.info.width;
    if (width == 0) return false;
    var moved = false;
    var node = ib.screen_list.head;
    while (node) |n| : (node = n.succ) {
        if (n.succ == null) break;
        const s: *Screen = @ptrCast(@alignCast(n));
        if (s.display != display or s.laid_width == width) continue;
        const from = s.laid_width;
        s.laid_width = width;
        if (from == 0) continue;
        const scaled: i32 = @intCast(@as(u64, @intCast(s.top)) * width / from);
        const held = @min(scaled, _screen.lowestTop(s));
        if (held == s.top) continue;
        s.top = held;
        moved = true;
    }
    return moved;
}
