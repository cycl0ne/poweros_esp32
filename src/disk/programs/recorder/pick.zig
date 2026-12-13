// SPDX-License-Identifier: MIT
//! What to record, picked on the screen in front: a window, by a click on
//! it, or a part of the display, a box dragged over it.
//!
//! The screen is read once (`OpenDisplayCapture`) and the picture shown in
//! a borderless window over all of it, in front of every other, with a
//! crosshair for a pointer and a line at the top that says what to do -
//! so nothing on the screen changes while it is picked from, and the
//! clicks go to the picker alone. Picking a window, the one under the
//! pointer is framed as the pointer moves: the frontmost of the screen's
//! windows there that is shown and not a backdrop, the picker aside. A
//! click on it picks it; a click where there is none does nothing. A
//! part is dragged out with the left button held, and picked as it is
//! let go - a box of at least 16 pixels each way. The right button or
//! Esc gives up.

const sdk = @import("sdk");
const exec = sdk.exec;
const rtg = sdk.rtg;
const graphics = sdk.graphics;
const intuition = sdk.intuition;
const utility = sdk.utility;
const TagItem = utility.TagItem;
const ExecBase = sdk.interface.exec.ExecBase;
const RtgBase = sdk.interface.rtg.RtgBase;
const IntuitionBase = sdk.interface.intuition.IntuitionBase;
const GraphicsBase = sdk.interface.graphics.GraphicsBase;
const wn = intuition.windows;
const sc = intuition.screens;
const pc = intuition.pointerclass;

/// What was picked.
pub const Picked = union(enum) {
    /// A window, by its number (`WA_Number`).
    window: u32,
    /// A box of the display, in its coordinates.
    part: rtg.RtgRect,
    /// Nothing: given up, or the screen could not be read.
    none,
};

/// The screen in front: where it is on its display, its size and its
/// board.
pub const Front = struct {
    screen: *intuition.Screen,
    board: *rtg.RtgBoard,
    left: i32,
    top: i32,
    width: u32,
    height: u32,
};

/// The screen in front, or null while there is none.
pub fn frontScreen(ib: *IntuitionBase) ?Front {
    const lock = ib.LockIBase(0);
    defer ib.UnlockIBase(lock);
    const screen = ib.FrontScreen() orelse return null;
    var left: usize = 0;
    var top: usize = 0;
    var width: usize = 0;
    var height: usize = 0;
    var board: usize = 0;
    ib.GetScreenAttrs(screen, &[_]TagItem{
        .{ .tag = sc.SA_Left, .data = @intFromPtr(&left) },
        .{ .tag = sc.SA_Top, .data = @intFromPtr(&top) },
        .{ .tag = sc.SA_Width, .data = @intFromPtr(&width) },
        .{ .tag = sc.SA_Height, .data = @intFromPtr(&height) },
        .{ .tag = sc.SA_Board, .data = @intFromPtr(&board) },
        .{},
    });
    if (board == 0 or width == 0 or height == 0) return null;
    return .{
        .screen = screen,
        .board = @ptrFromInt(board),
        .left = @truncate(@as(isize, @bitCast(left))),
        .top = @truncate(@as(isize, @bitCast(top))),
        .width = @intCast(width),
        .height = @intCast(height),
    };
}

/// A crosshair 15 pixels each way, black lines edged in white, its point
/// in the middle - rgba32, the alpha 0 where the picture shows through.
const side = 15;
const crosshair: [side * side * 4]u8 = blk: {
    var pixels: [side * side * 4]u8 = @splat(0);
    const middle = side / 2;
    const white = [4]u8{ 0xFF, 0xFF, 0xFF, 0xFF };
    const black = [4]u8{ 0x00, 0x00, 0x00, 0xFF };
    for (0..side) |along| {
        for ([_]usize{ middle - 1, middle + 1 }) |edge| {
            pixels[(edge * side + along) * 4 ..][0..4].* = white;
            pixels[(along * side + edge) * 4 ..][0..4].* = white;
        }
    }
    for (0..side) |along| {
        pixels[(middle * side + along) * 4 ..][0..4].* = black;
        pixels[(along * side + middle) * 4 ..][0..4].* = black;
    }
    break :blk pixels;
};

/// The frame's colour and its width, and the smallest part picked.
const frame_pen: u32 = 0xFFE0_3030;
const frame_width = 3;
const smallest_part = 16;
/// Esc, as a raw key.
const raw_escape: u32 = 0x45;

const Picker = struct {
    ib: *IntuitionBase,
    gb: *GraphicsBase,
    window: *intuition.Window,
    rp: *graphics.RastPort,
    /// The screen as it was, BGRA, `width` by `height`.
    picture: [*]u8,
    width: i32,
    height: i32,
    /// What is framed now, in the screen's coordinates.
    framed: ?graphics.Rect = null,
    hint: [*:0]const u8,
    hint_box: graphics.Rect = .{},

    /// The screen's picture put back over `area`.
    fn restore(picker: *Picker, area: graphics.Rect) void {
        const clipped = graphics.Rect{
            .min_x = @max(area.min_x, 0),
            .min_y = @max(area.min_y, 0),
            .max_x = @min(area.max_x, picker.width),
            .max_y = @min(area.max_y, picker.height),
        };
        if (clipped.min_x >= clipped.max_x or clipped.min_y >= clipped.max_y) return;
        picker.gb.WritePixelArray(picker.rp, picker.picture, @intCast(picker.width * 4), @intFromEnum(rtg.PixelFormat.bgra32), clipped.min_x, clipped.min_y, &clipped);
    }

    /// The frame round `area` taken away: its four edges put back.
    fn unframe(picker: *Picker) void {
        const area = picker.framed orelse return;
        picker.framed = null;
        const edge = frame_width;
        picker.restore(.{ .min_x = area.min_x - edge, .min_y = area.min_y - edge, .max_x = area.max_x + edge, .max_y = area.min_y });
        picker.restore(.{ .min_x = area.min_x - edge, .min_y = area.max_y, .max_x = area.max_x + edge, .max_y = area.max_y + edge });
        picker.restore(.{ .min_x = area.min_x - edge, .min_y = area.min_y, .max_x = area.min_x, .max_y = area.max_y });
        picker.restore(.{ .min_x = area.max_x, .min_y = area.min_y, .max_x = area.max_x + edge, .max_y = area.max_y });
        picker.drawHint();
    }

    /// A frame drawn round `area`, outside it, so that what is framed
    /// shows whole.
    fn frame(picker: *Picker, area: graphics.Rect) void {
        if (picker.framed) |was| {
            if (was.min_x == area.min_x and was.min_y == area.min_y and was.max_x == area.max_x and was.max_y == area.max_y) return;
        }
        picker.unframe();
        picker.gb.SetRPAttrs(picker.rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = frame_pen }, .{} });
        const edge = frame_width;
        picker.gb.RectFill(picker.rp, &.{ .min_x = area.min_x - edge, .min_y = area.min_y - edge, .max_x = area.max_x + edge, .max_y = area.min_y });
        picker.gb.RectFill(picker.rp, &.{ .min_x = area.min_x - edge, .min_y = area.max_y, .max_x = area.max_x + edge, .max_y = area.max_y + edge });
        picker.gb.RectFill(picker.rp, &.{ .min_x = area.min_x - edge, .min_y = area.min_y, .max_x = area.min_x, .max_y = area.max_y });
        picker.gb.RectFill(picker.rp, &.{ .min_x = area.max_x, .min_y = area.min_y, .max_x = area.max_x + edge, .max_y = area.max_y });
        picker.framed = area;
        picker.drawHint();
    }

    /// What to do, on a dark band at the top of the screen.
    fn drawHint(picker: *Picker) void {
        var length: u32 = 0;
        while (picker.hint[length] != 0) length += 1;
        const box = picker.hint_box;
        picker.gb.SetRPAttrs(picker.rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = 0xE020_2020 }, .{} });
        picker.gb.RectFill(picker.rp, &box);
        picker.gb.SetRPAttrs(picker.rp, &[_]TagItem{
            .{ .tag = graphics.RPTAG_APen, .data = 0xFFFF_FFFF },
            .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 },
            .{},
        });
        var baseline: u32 = 0;
        picker.gb.GetRPAttrs(picker.rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_FontBaseline, .data = @intFromPtr(&baseline) }, .{} });
        picker.gb.Move(picker.rp, box.min_x + 12, box.min_y + 6 + @as(i32, @intCast(baseline)));
        picker.gb.Text(picker.rp, picker.hint, length);
    }

    /// The window of the screen framed under (x, y): the frontmost shown
    /// there that is not a backdrop, the picker aside; its number and its
    /// box, or null where there is none.
    fn windowAt(picker: *Picker, screen: *intuition.Screen, x: i32, y: i32) ?struct { number: u32, box: graphics.Rect } {
        const ib = picker.ib;
        const lock = ib.LockIBase(0);
        defer ib.UnlockIBase(lock);
        var at = ib.NextWindow(null);
        while (at) |window| : (at = ib.NextWindow(window)) {
            if (window == picker.window) continue;
            var left: usize = 0;
            var top: usize = 0;
            var width: usize = 0;
            var height: usize = 0;
            var flags: usize = 0;
            var hidden: usize = 0;
            var number: usize = 0;
            var on: usize = 0;
            ib.GetWindowAttrs(window, &[_]TagItem{
                .{ .tag = wn.WA_Left, .data = @intFromPtr(&left) },
                .{ .tag = wn.WA_Top, .data = @intFromPtr(&top) },
                .{ .tag = wn.WA_Width, .data = @intFromPtr(&width) },
                .{ .tag = wn.WA_Height, .data = @intFromPtr(&height) },
                .{ .tag = wn.WA_Flags, .data = @intFromPtr(&flags) },
                .{ .tag = wn.WA_Hidden, .data = @intFromPtr(&hidden) },
                .{ .tag = wn.WA_Number, .data = @intFromPtr(&number) },
                .{ .tag = wn.WA_Screen, .data = @intFromPtr(&on) },
                .{},
            });
            if (on != @intFromPtr(screen)) continue;
            if (hidden != 0 or flags & wn.WFLG_BACKDROP != 0) continue;
            const box = graphics.Rect{
                .min_x = @truncate(@as(isize, @bitCast(left))),
                .min_y = @truncate(@as(isize, @bitCast(top))),
                .max_x = @as(i32, @truncate(@as(isize, @bitCast(left)))) + @as(i32, @intCast(width)),
                .max_y = @as(i32, @truncate(@as(isize, @bitCast(top)))) + @as(i32, @intCast(height)),
            };
            if (x >= box.min_x and x < box.max_x and y >= box.min_y and y < box.max_y) return .{ .number = @intCast(number), .box = box };
        }
        return null;
    }
};

/// The picker shown over the screen in front until something is picked,
/// with `hint` at its top: a window when `window` says so, else a part.
pub fn pick(sys: *ExecBase, ib: *IntuitionBase, gb: *GraphicsBase, rb: *RtgBase, window: bool, hint: [*:0]const u8) Picked {
    const front = frontScreen(ib) orelse return .none;
    // The screen as it is seen, held while it is picked from.
    var info: rtg.RtgBoardInfo = .{};
    _ = rb.GetBoardInfo(front.board, &info, @sizeOf(rtg.RtgBoardInfo));
    const box = rtg.RtgRect{
        .x = @max(front.left, 0),
        .y = @max(front.top, 0),
        .width = @intCast(@min(front.width, info.width -| @as(u32, @intCast(@max(front.left, 0))))),
        .height = @intCast(@min(front.height, info.height -| @as(u32, @intCast(@max(front.top, 0))))),
    };
    if (box.width <= 0 or box.height <= 0) return .none;
    const width: u32 = @intCast(box.width);
    const height: u32 = @intCast(box.height);
    const bytes = @as(usize, width) * height * 4;
    const memory = sys.AllocVec(bytes, exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return .none;
    defer sys.FreeVec(memory);
    const picture: [*]u8 = @ptrCast(memory);
    {
        const capture = rb.OpenDisplayCapture(front.board, &[_]TagItem{ .{ .tag = rtg.RTGCA_Box, .data = @intFromPtr(&box) }, .{} }) orelse return .none;
        defer rb.CloseDisplayCapture(capture);
        const surface = rtg.Surface{ .pixels = picture, .width = width, .height = height, .pitch = width * 4, .size_bytes = bytes, .format = .bgra32 };
        if (rb.ReadDisplayCapture(capture, &surface, null, rtg.RTGCRF_WHOLE) < 0) return .none;
    }

    const cross_picture = rtg.Surface{
        .pixels = @ptrCast(@constCast(&crosshair)),
        .width = side,
        .height = side,
        .pitch = side * 4,
        .size_bytes = side * side * 4,
        .format = .rgba32,
    };
    const cross = ib.NewObjectTagList(null, pc.POINTERCLASS, &[_]TagItem{
        .{ .tag = pc.POINTERA_BitMap, .data = @intFromPtr(&cross_picture) },
        .{ .tag = pc.POINTERA_XOffset, .data = @bitCast(@as(isize, -(side / 2))) },
        .{ .tag = pc.POINTERA_YOffset, .data = @bitCast(@as(isize, -(side / 2))) },
        .{},
    });
    defer if (cross) |object| ib.DisposeObject(object);
    const shown = ib.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_CustomScreen, .data = @intFromPtr(front.screen) },
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = width },
        .{ .tag = wn.WA_Height, .data = height },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_StayInFront, .data = 1 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_RMBTrap, .data = 1 },
        .{ .tag = wn.WA_ReportMouse, .data = 1 },
        .{ .tag = wn.WA_NoCareRefresh, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_MOUSEBUTTONS | wn.IDCMP_MOUSEMOVE | wn.IDCMP_RAWKEY },
        if (cross) |object| .{ .tag = wn.WA_Pointer, .data = @intFromPtr(object) } else .{ .tag = utility.TAG_IGNORE, .data = 0 },
        .{},
    }) orelse return .none;
    defer ib.CloseWindow(shown);
    var rp_at: usize = 0;
    ib.GetWindowAttrs(shown, &[_]TagItem{ .{ .tag = wn.WA_RastPort, .data = @intFromPtr(&rp_at) }, .{} });
    if (rp_at == 0) return .none;

    var picker = Picker{
        .ib = ib,
        .gb = gb,
        .window = shown,
        .rp = @ptrFromInt(rp_at),
        .picture = picture,
        .width = @intCast(width),
        .height = @intCast(height),
        .hint = hint,
    };
    var line: u32 = 0;
    gb.GetRPAttrs(picker.rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_FontHeight, .data = @intFromPtr(&line) }, .{} });
    if (line == 0) line = 16;
    picker.hint_box = .{ .min_x = 0, .min_y = 0, .max_x = @intCast(width), .max_y = @as(i32, @intCast(line)) + 12 };
    picker.restore(.{ .min_x = 0, .min_y = 0, .max_x = @intCast(width), .max_y = @intCast(height) });
    picker.drawHint();

    var dragging = false;
    var drag_x: i32 = 0;
    var drag_y: i32 = 0;
    while (true) {
        _ = ib.WaitIMsg(shown, 0);
        while (ib.GetIMsg(shown)) |message| {
            const class = message.class;
            const code = message.code;
            const at_x = message.mouse_x;
            const at_y = message.mouse_y;
            ib.ReplyIMsg(message);
            switch (class) {
                wn.IDCMP_RAWKEY => if (code == raw_escape) return .none,
                wn.IDCMP_MOUSEMOVE => if (window) {
                    if (picker.windowAt(front.screen, at_x, at_y)) |found| {
                        picker.frame(found.box);
                    } else {
                        picker.unframe();
                    }
                } else if (dragging) {
                    picker.frame(ordered(drag_x, drag_y, at_x, at_y));
                },
                wn.IDCMP_MOUSEBUTTONS => switch (code) {
                    wn.MENUDOWN => return .none,
                    wn.SELECTDOWN => if (window) {
                        if (picker.windowAt(front.screen, at_x, at_y)) |found| return .{ .window = found.number };
                    } else {
                        dragging = true;
                        drag_x = at_x;
                        drag_y = at_y;
                    },
                    wn.SELECTUP => if (!window and dragging) {
                        dragging = false;
                        const area = ordered(drag_x, drag_y, at_x, at_y);
                        if (area.max_x - area.min_x >= smallest_part and area.max_y - area.min_y >= smallest_part) {
                            return .{ .part = .{
                                .x = box.x + @max(area.min_x, 0),
                                .y = box.y + @max(area.min_y, 0),
                                .width = @min(area.max_x, picker.width) - @max(area.min_x, 0),
                                .height = @min(area.max_y, picker.height) - @max(area.min_y, 0),
                            } };
                        }
                        picker.unframe();
                    },
                    else => {},
                },
                else => {},
            }
        }
    }
}

/// The box between two corners, either way round, both inside it.
fn ordered(first_x: i32, first_y: i32, second_x: i32, second_y: i32) graphics.Rect {
    return .{ .min_x = @min(first_x, second_x), .min_y = @min(first_y, second_y), .max_x = @max(first_x, second_x) + 1, .max_y = @max(first_y, second_y) + 1 };
}
