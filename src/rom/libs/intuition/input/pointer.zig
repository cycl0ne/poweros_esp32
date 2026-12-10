// SPDX-License-Identifier: MPL-2.0
//! The mouse pointer: which picture it has, and whether it is seen.
//!
//! The pointer is the active window's: its own (`WA_Pointer`, a
//! pointerclass object), the busy pointer (`WA_BusyPointer`), the default
//! one - which is also what it is with no window active - or none at all
//! (`WA_HidePointer`), which leaves the board its picture and only stops
//! showing it. `update`
//! works out which, and hands the picture to the board of the display
//! the pointer is on with rtg.library's `SetBoardPointer` - which
//! converts it once - only when that changes; the board it leaves stops
//! showing it. The board lays it over the picture on its way to the
//! glass, so nothing that draws ever has to know about it.
//!
//! It moves on a task of its own, "intuition pointer", which the input
//! handler hands each position to as the event arrives: the handler
//! stores it and signals, and the task makes the move. `MoveBoardPointer`
//! may wait - for rtg's pointer semaphore, and on a bus board for the
//! send - which an input handler may not; and a task of its own keeps the
//! pointer moving while intuition's task is busy dragging a window.
//! Intuition's task sees the same event after and moves it to the same
//! place, which the board takes as no move. A move onto another display
//! is intuition's task's to make: the picture goes to that board first.
//!
//! It is seen only once a mouse has been: until the handler finds an event
//! from mouse.device (IECLASS_RAWMOUSE) in front of a pointer position, the
//! position has come from a finger on a touch panel, where a pointer would
//! only stand where the finger was last lifted. From the first mouse event
//! on it stays.
//!
//! Its own two pictures are an arrow and, for busy, a ring of two arrows
//! chasing each other, drawn in characters and made at compile time.
//!
//! Since 1.124 the system's pointers by name (`WA_PointerType`,
//! `POINTERTYPE_*`) are pictures of its own too - the I-beam, the hand,
//! the crosses, the arrows that size, the arrow with a question mark, a
//! plus, a menu -, made at compile time from their insides drawn in
//! characters or worked out, the grey outline drawn around. A window
//! asks for one by name, in place of its own pointer; and a gadget made
//! with `GA_HoverMoves` answers one to `GM_HOVER` as the pointer moves
//! over it (`hovered`), which is shown in place of the active window's
//! own while the pointer is over it - not of a busy or a hidden one.
//!
//! The busy ring turns: an eighth of a turn clockwise on each of
//! input.device's ticks, from eight pictures of it made at compile time
//! (`busy_frames`), each handed to the board as the tick comes. A turned
//! picture's pixel is the drawn one's sixteen points turned back, opaque
//! where half of them are and their colour on average, so the ring keeps
//! its outline at every angle. On a screen opened with `SA_Animate` off it
//! stands still.
//!
//! `HidePointer` keeps it from being shown at all, whatever window is
//! active - what a program that blanks the pointer while the keyboard is
//! being used sets - and is not a window's business: the picture the board
//! has is left as it is, and only the showing stops.
//!
//! `WA_PointerDelay` puts a change off for three of input.device's ticks,
//! a tenth of a second each (`tick`), and a change made before then calls
//! it off: a busy pointer put up for work that ends at once never shows.
//!
//! Everything here runs under the screen semaphore, except `moved` and
//! `mouseSeen`, which the handler calls.

const sdk = @import("sdk");
const exec = sdk.exec;
const rtg = sdk.rtg;
const intuition = sdk.intuition;
const Object = intuition.Object;
const wn = intuition.windows;
const IntuitionBase = @import("../intuition.zig").IntuitionBase;
const _window = @import("../window/_window.zig");
const Window = _window.Window;
const Screen = @import("../screen/_screen.zig").Screen;
const pointerclass = @import("../classes/pointerclass.zig");

/// Which picture the board has - or, `hidden`, that the active window
/// wants none shown; `system` one of the system's by name.
pub const Kind = enum(u32) { none, default, busy, custom, hidden, system };

/// intuition.library's pointer, in its base.
pub const State = extern struct {
    /// The board the picture was handed to, and what it was.
    board: ?*rtg.RtgBoard = null,
    kind: Kind = .none,
    object: ?*Object = null,
    /// Whether it is shown on `board`, and whether a mouse has been seen -
    /// which the handler writes.
    shown: u8 = 0,
    mouse: u8 = 0,
    /// Which of `busy_frames` the board has while it is busy.
    frame: u8 = 0,
    /// Whether it is kept from being shown at all, whatever window is
    /// active (`HidePointer`).
    blanked: u8 = 0,
    /// Which of the system's pointers the board has (`POINTERTYPE_*`),
    /// for `system`; and what the gadget under the pointer answered
    /// `GM_HOVER`, 0 for nothing.
    named: u8 = 0,
    hover: u8 = 0,
};

/// The pointer's task, in intuition's base beside `State` - which starts
/// afresh when the pointer goes to another board, while the task runs
/// on: the task, the signal the handler wakes it with (0 while there is
/// none), and the newest position for it and its board, under
/// `place_lock`.
pub const Mover = extern struct {
    task: exec.Task = .{},
    mask: u32 = 0,
    place_x: i32 = 0,
    place_y: i32 = 0,
    place_board: ?*rtg.RtgBoard = null,
    place_lock: exec.Lock = .{},
    /// Who started the task, told once it has its signal.
    starter: ?*exec.Task = null,
    start_signal: i32 = 0,
};

/// Above input.device's task and intuition's, so the pointer is where the
/// newest event says before either goes on.
const task_pri = 21;
/// Its stack, as every task's: 16 KiB on the 32-bit chips, 32 KiB on the
/// 64-bit ones.
const task_stack = 4096 * @sizeOf(usize);

/// How many ticks `WA_PointerDelay` waits.
pub const delay_ticks = 3;

// --- the two pictures of its own -------------------------------------------------

/// A picture drawn in characters, a row to a string: `.` clear, `X` the
/// grey outline, `o` white, `p` pink, `t` teal, `k` near black - as rgba32 pixels, made at
/// compile time.
fn Picture(comptime width: usize, comptime height: usize) type {
    return struct { pixels: [width * height]u32, width: u32 = width, height: u32 = height };
}

fn picture(comptime rows: []const []const u8) Picture(rows[0].len, rows.len) {
    @setEvalBranchQuota(10_000);
    var made: Picture(rows[0].len, rows.len) = .{ .pixels = undefined };
    for (rows, 0..) |row, y| {
        if (row.len != rows[0].len) @compileError("a picture's rows differ in length");
        for (row, 0..) |ch, x| {
            made.pixels[y * row.len + x] = switch (ch) {
                '.' => 0,
                'X' => 0x575757FF,
                'o' => 0xFFFFFFFF,
                'p' => 0xD4497FFF,
                't' => 0x46A7ACFF,
                'k' => 0x2B2B2BFF,
                else => @compileError("not a colour of a picture"),
            };
        }
    }
    return made;
}

/// The arrow, its point the top left.
const default_picture = picture(&.{
    "X...........",
    "XX..........",
    "XoX.........",
    "XooX........",
    "XoooX.......",
    "XooooX......",
    "XoooooX.....",
    "XooooooX....",
    "XoooooooX...",
    "XooooooooX..",
    "XoooooooooX.",
    "XooooooXXXXX",
    "XoooXooX....",
    "XooXXooX....",
    "XoX..XooX...",
    "XX...XooX...",
    "X.....XooX..",
    "......XooX..",
    ".......XX...",
});

/// Busy: a ring of two arrows chasing each other, its point the middle.
pub const busy_picture = picture(&.{
    ".....XXXXXXX.....",
    "...XXppppppoXX...",
    "..XXppppppoooXX..",
    ".XXpppXXXXXootXX.",
    ".XpppX.....XtttX.",
    "XpppX.......XtttX",
    "XppX.........XttX",
    "XppX.........XttX",
    "XppX.........XttX",
    "XppX.........XttX",
    "XppX.........XttX",
    "XpppX.......XtttX",
    ".XpppX.....XtttX.",
    ".XXpooXXXXXtttXX.",
    "..XXooottttttXX..",
    "...XXottttttXX...",
    ".....XXXXXXX.....",
});

/// How many pictures a turn of the busy ring is.
pub const busy_turn = 8;

/// The busy ring at each eighth of a turn, clockwise; the first is the
/// drawn one.
pub const busy_frames = frames: {
    var made: [busy_turn]@TypeOf(busy_picture) = undefined;
    for (&made, 0..) |*frame, i| frame.* = turned(&busy_picture, i);
    break :frames made;
};

/// `drawn` turned `eighths` eighths of a turn clockwise about its middle:
/// each pixel sampled at four by four points turned back into `drawn`.
fn turned(comptime drawn: anytype, comptime eighths: usize) @TypeOf(drawn.*) {
    @setEvalBranchQuota(200_000);
    var made = drawn.*;
    if (eighths == 0) return made;
    const angle: f64 = @as(f64, @floatFromInt(eighths)) * std_pi / 4.0;
    const cos = @cos(angle);
    const sin = @sin(angle);
    const middle_x: f64 = @as(f64, @floatFromInt(drawn.width)) / 2.0;
    const middle_y: f64 = @as(f64, @floatFromInt(drawn.height)) / 2.0;
    for (0..drawn.height) |y| {
        for (0..drawn.width) |x| {
            var opaque_points: u32 = 0;
            var sums = [3]u32{ 0, 0, 0 };
            for (0..4) |sy| {
                for (0..4) |sx| {
                    const dx = @as(f64, @floatFromInt(x)) + (@as(f64, @floatFromInt(sx)) + 0.5) / 4.0 - middle_x;
                    const dy = @as(f64, @floatFromInt(y)) + (@as(f64, @floatFromInt(sy)) + 0.5) / 4.0 - middle_y;
                    // Turned back: anticlockwise on the screen, whose y
                    // runs down.
                    const from_x = @floor(cos * dx + sin * dy + middle_x);
                    const from_y = @floor(-sin * dx + cos * dy + middle_y);
                    if (from_x < 0 or from_y < 0) continue;
                    const fx: usize = @intFromFloat(from_x);
                    const fy: usize = @intFromFloat(from_y);
                    if (fx >= drawn.width or fy >= drawn.height) continue;
                    const pixel = drawn.pixels[fy * drawn.width + fx];
                    if (pixel & 0xFF == 0) continue;
                    opaque_points += 1;
                    for (&sums, 0..) |*sum, c| sum.* += (pixel >> @intCast(24 - 8 * c)) & 0xFF;
                }
            }
            made.pixels[y * drawn.width + x] = if (opaque_points < 8) 0 else colour: {
                var pixel: u32 = 0xFF;
                for (sums, 0..) |sum, c| pixel |= (sum / opaque_points) << @intCast(24 - 8 * c);
                break :colour pixel;
            };
        }
    }
    return made;
}

/// pi, for the compiler's turning.
const std_pi: f64 = 3.14159265358979323846;

const default_hot = .{ 0, 0 };
const busy_hot = .{ busy_picture.width / 2, busy_picture.height / 2 };

/// A picture's pixels laid out as rgba32 is in memory - red, green, blue
/// and coverage, a byte each - from the values above, which are
/// 0xRRGGBBAA.
fn bytesOf(comptime made: anytype) [made.pixels.len * 4]u8 {
    var bytes: [made.pixels.len * 4]u8 = undefined;
    for (made.pixels, 0..) |pixel, i| {
        bytes[i * 4] = @truncate(pixel >> 24);
        bytes[i * 4 + 1] = @truncate(pixel >> 16);
        bytes[i * 4 + 2] = @truncate(pixel >> 8);
        bytes[i * 4 + 3] = @truncate(pixel);
    }
    return bytes;
}

const default_bytes = bytesOf(default_picture);
const busy_bytes = all: {
    @setEvalBranchQuota(100_000);
    var made: [busy_turn][busy_picture.pixels.len * 4]u8 = undefined;
    for (&made, 0..) |*frame, i| frame.* = bytesOf(busy_frames[i]);
    break :all made;
};

fn ownSurface(made: anytype, bytes: []const u8) rtg.Surface {
    return .{
        // Read only, by SetBoardPointer.
        .pixels = @constCast(bytes.ptr),
        .width = made.width,
        .height = made.height,
        .pitch = made.width * 4,
        .size_bytes = made.width * made.height * 4,
        .format = .rgba32,
    };
}

// --- the system's pointers by name (WA_PointerType, GM_HOVER) --------------------------

/// `drawn` with the grey outline drawn around it: every clear pixel next
/// to one that is not - across a corner too - grey. A shape is drawn by
/// its inside alone, with a clear pixel left at its edges for this.
fn outlined(comptime drawn: anytype) @TypeOf(drawn) {
    @setEvalBranchQuota(400_000);
    var made = drawn;
    const w = drawn.width;
    const h = drawn.height;
    for (0..h) |y| {
        for (0..w) |x| {
            if (drawn.pixels[y * w + x] != 0) continue;
            var near = false;
            for ([_]i32{ -1, 0, 1 }) |dy| {
                for ([_]i32{ -1, 0, 1 }) |dx| {
                    const nx = @as(i32, @intCast(x)) + dx;
                    const ny = @as(i32, @intCast(y)) + dy;
                    if (nx < 0 or ny < 0 or nx >= w or ny >= h) continue;
                    if (drawn.pixels[@as(usize, @intCast(ny)) * w + @as(usize, @intCast(nx))] != 0) near = true;
                }
            }
            if (near) made.pixels[y * w + x] = outline_colour;
        }
    }
    return made;
}

const outline_colour: u32 = 0x575757FF;

/// A shape drawn in characters, its outline worked out.
fn shape(comptime rows: []const []const u8) Picture(rows[0].len, rows.len) {
    return outlined(picture(rows));
}

/// A shape `width` by `height` whose inside is where `fill` says, white.
fn filled(comptime width: usize, comptime height: usize, comptime fill: fn (i32, i32) bool) Picture(width, height) {
    @setEvalBranchQuota(400_000);
    var made: Picture(width, height) = .{ .pixels = undefined };
    for (0..height) |y| {
        for (0..width) |x| made.pixels[y * width + x] = if (fill(@intCast(x), @intCast(y))) 0xFFFFFFFF else 0;
    }
    return made;
}

/// `drawn` turned over its diagonal: across for up and down.
fn transposed(comptime drawn: anytype) Picture(drawn.height, drawn.width) {
    @setEvalBranchQuota(400_000);
    var made: Picture(drawn.height, drawn.width) = .{ .pixels = undefined };
    for (0..drawn.height) |y| {
        for (0..drawn.width) |x| made.pixels[x * drawn.height + y] = drawn.pixels[y * drawn.width + x];
    }
    return made;
}

/// Two shapes of a size drawn as one: their insides together.
fn united(comptime a: anytype, comptime b: @TypeOf(a)) @TypeOf(a) {
    @setEvalBranchQuota(400_000);
    var made = a;
    for (&made.pixels, b.pixels) |*p, q| {
        if (p.* == 0) p.* = q;
    }
    return made;
}

/// The arrow with a small picture on it, at (`at_x`, `at_y`): what a
/// drop would do, help, a menu.
fn badged(comptime badge: anytype, comptime at_x: usize, comptime at_y: usize) Picture(@max(default_picture.width, at_x + badge.width), @max(default_picture.height, at_y + badge.height)) {
    @setEvalBranchQuota(400_000);
    const W: usize = @max(default_picture.width, at_x + badge.width);
    const H: usize = @max(default_picture.height, at_y + badge.height);
    var made: Picture(W, H) = .{ .pixels = [_]u32{0} ** (W * H) };
    for (0..default_picture.height) |y| {
        for (0..default_picture.width) |x| made.pixels[y * W + x] = default_picture.pixels[y * default_picture.width + x];
    }
    for (0..badge.height) |y| {
        for (0..badge.width) |x| {
            const p = badge.pixels[y * badge.width + x];
            if (p != 0) made.pixels[(at_y + y) * W + at_x + x] = p;
        }
    }
    return made;
}

/// Text: an I-beam, its point the middle of its stem.
const text_fill = picture(&.{
    ".........",
    ".ooo.ooo.",
    "....o....",
    "....o....",
    "....o....",
    "....o....",
    "....o....",
    "....o....",
    "....o....",
    "....o....",
    "....o....",
    "....o....",
    "....o....",
    "....o....",
    "....o....",
    "....o....",
    "....o....",
    "....o....",
    ".ooo.ooo.",
    ".........",
});

/// A link: a hand pointing up, its point the tip of the finger.
const link_picture = shape(&.{
    ".................",
    "......oo.........",
    "......oo.........",
    "......oo.........",
    "......oo.........",
    "......oo.oo......",
    "......oo.oo.oo...",
    "......oo.oo.oo.o.",
    "..oo..oo.oo.oo.o.",
    "..ooo.oooooooooo.",
    "...oooooooooooo..",
    "...oooooooooooo..",
    "....ooooooooooo..",
    "....oooooooooo...",
    ".....ooooooooo...",
    ".....ooooooooo...",
    ".................",
});

/// Grab and grabbing: an open hand, a closed one.
const grab_picture = shape(&.{
    "................",
    "......oo.oo.....",
    "...oo.oo.oo.oo..",
    "...oo.oo.oo.oo..",
    "...oo.oo.oo.oo..",
    "...oo.oo.oo.oo..",
    "...oooooooooooo.",
    ".oo.ooooooooooo.",
    ".ooooooooooooo..",
    "..oooooooooooo..",
    "..oooooooooooo..",
    "...ooooooooooo..",
    "...oooooooooo...",
    "....ooooooooo...",
    ".....ooooooo....",
    ".....ooooooo....",
    "................",
});

const grabbing_picture = shape(&.{
    "................",
    "....oo.oo.oo....",
    "...ooooooooooo..",
    ".oo.oooooooooo..",
    ".ooooooooooooo..",
    "..oooooooooooo..",
    "..oooooooooooo..",
    "...ooooooooooo..",
    "...oooooooooo...",
    "....ooooooooo...",
    ".....ooooooo....",
    "................",
});

/// A crosshair, thin, and a cell's thick cross.
const crosshair_picture = shape(&.{
    ".................",
    "........o........",
    "........o........",
    "........o........",
    "........o........",
    "........o........",
    "........o........",
    ".................",
    ".oooooo.o.oooooo.",
    ".................",
    "........o........",
    "........o........",
    "........o........",
    "........o........",
    "........o........",
    "........o........",
    ".................",
});

const cell_picture = shape(&.{
    "...............",
    ".....ooooo.....",
    ".....ooooo.....",
    ".....ooooo.....",
    ".....ooooo.....",
    ".ooooooooooooo.",
    ".ooooooooooooo.",
    ".ooooooooooooo.",
    ".ooooooooooooo.",
    ".ooooooooooooo.",
    ".....ooooo.....",
    ".....ooooo.....",
    ".....ooooo.....",
    ".....ooooo.....",
    "...............",
});

/// Arrows both ways up and down; across, four ways, from a pair of bars.
const ns_fill = picture(&.{
    ".................",
    "........o........",
    ".......ooo.......",
    "......ooooo......",
    ".....ooooooo.....",
    "........o........",
    "........o........",
    "........o........",
    "........o........",
    "........o........",
    "........o........",
    "........o........",
    ".....ooooooo.....",
    "......ooooo......",
    ".......ooo.......",
    "........o........",
    ".................",
});

const bars_fill = picture(&.{
    ".................",
    ".................",
    ".................",
    "......o...o......",
    "......o...o......",
    "......o...o......",
    "......o...o......",
    "......o...o......",
    "......o...o......",
    "......o...o......",
    "......o...o......",
    "......o...o......",
    "......o...o......",
    "......o...o......",
    ".................",
    ".................",
    ".................",
});

/// The slants: a corner's head and its stem to the middle, and the same
/// turned half round.
fn nwseFill(x: i32, y: i32) bool {
    const head = struct {
        fn at(hx: i32, hy: i32) bool {
            return hx >= 1 and hy >= 1 and hx + hy <= 7;
        }
    }.at;
    if (head(x, y) or head(14 - x, 14 - y)) return true;
    return x == y and x >= 2 and x <= 12;
}

fn neswFill(x: i32, y: i32) bool {
    return nwseFill(14 - x, y);
}

/// Four ways: a cross, a head at each of its ends.
fn moveFill(x: i32, y: i32) bool {
    const ax = @abs(x - 9);
    const ay = @abs(y - 9);
    if ((x == 9 or y == 9) and ax <= 8 and ay <= 8) return true;
    if (y >= 1 and y <= 4 and ax <= y - 1) return true;
    if (y >= 14 and y <= 17 and ax <= 17 - y) return true;
    if (x >= 1 and x <= 4 and ay <= x - 1) return true;
    return x >= 14 and x <= 17 and ay <= 17 - x;
}

/// Not allowed: a ring with a bar across, from its top left.
fn notAllowedFill(x: i32, y: i32) bool {
    const dx: f64 = @floatFromInt(x - 9);
    const dy: f64 = @floatFromInt(y - 9);
    const d = @sqrt(dx * dx + dy * dy);
    if (d >= 5.5 and d <= 7.5) return true;
    return d < 6.0 and @abs(x - y) <= 1;
}

/// A lens with its handle, a plus or a minus in it.
fn lensFill(x: i32, y: i32) bool {
    const dx: f64 = @floatFromInt(x - 7);
    const dy: f64 = @floatFromInt(y - 7);
    const d = @sqrt(dx * dx + dy * dy);
    if (d >= 4.8 and d <= 6.5) return true;
    return @abs(x - y) <= 1 and x >= 12 and x <= 16 and y >= 12 and y <= 16;
}

fn zoomInFill(x: i32, y: i32) bool {
    if (lensFill(x, y)) return true;
    return (y == 7 and x >= 5 and x <= 9) or (x == 7 and y >= 5 and y <= 9);
}

fn zoomOutFill(x: i32, y: i32) bool {
    return lensFill(x, y) or (y == 7 and x >= 5 and x <= 9);
}

/// The small pictures on the arrow: a question mark, a plus, a bent
/// arrow, a menu, a ring.
const help_badge = shape(&.{
    "...........",
    ".ooooooooo.",
    ".oookkkooo.",
    ".ookoookoo.",
    ".ooooookoo.",
    ".ooookkooo.",
    ".ooookoooo.",
    ".ooooooooo.",
    ".ooookoooo.",
    ".ooooooooo.",
    "...........",
});

const copy_badge = shape(&.{
    "...........",
    ".ooooooooo.",
    ".ooookoooo.",
    ".ooookoooo.",
    ".ooookoooo.",
    ".okkkkkkko.",
    ".ooookoooo.",
    ".ooookoooo.",
    ".ooookoooo.",
    ".ooooooooo.",
    "...........",
});

const alias_badge = shape(&.{
    "...........",
    ".ooooooooo.",
    ".oookkkkko.",
    ".ooooookko.",
    ".oooookoko.",
    ".ooookooko.",
    ".oookoooko.",
    ".ookoooooo.",
    ".okooooooo.",
    ".ooooooooo.",
    "...........",
});

const menu_badge = shape(&.{
    "...........",
    ".ooooooooo.",
    ".okkkkkkko.",
    ".ooooooooo.",
    ".okkkkkkko.",
    ".ooooooooo.",
    ".okkkkkkko.",
    ".ooooooooo.",
    ".okkkkkkko.",
    ".ooooooooo.",
    "...........",
});

const progress_badge = shape(&.{
    "...........",
    "....ppp....",
    "..pp...tt..",
    "..p.....t..",
    ".p.......t.",
    ".p.......t.",
    ".p.......t.",
    "..p.....t..",
    "..pp...tt..",
    "....ttt....",
    "...........",
});

/// A system pointer's picture as the board takes it, and its point.
pub const Made = struct {
    bytes: []const u8,
    width: u32,
    height: u32,
    hot_x: u32,
    hot_y: u32,
};

fn madeOf(comptime drawn: anytype, comptime hot_x: u32, comptime hot_y: u32) Made {
    const bytes = bytesOf(drawn);
    return .{ .bytes = &bytes, .width = drawn.width, .height = drawn.height, .hot_x = hot_x, .hot_y = hot_y };
}

const ns_picture = outlined(ns_fill);
const ew_fill = transposed(ns_fill);
const col_fill = united(ew_fill, bars_fill);

/// The pictures of the system's pointers but the arrow and the busy ring,
/// made at compile time.
const pictures_made = struct {
    const text = madeOf(outlined(text_fill), 4, 10);
    const vertical_text = madeOf(outlined(transposed(text_fill)), 10, 4);
    const link = madeOf(link_picture, 6, 1);
    const help = madeOf(badged(help_badge, 9, 9), 0, 0);
    const progress = madeOf(badged(progress_badge, 9, 9), 0, 0);
    const crosshair = madeOf(crosshair_picture, 8, 8);
    const cell = madeOf(cell_picture, 7, 7);
    const move = madeOf(outlined(filled(19, 19, moveFill)), 9, 9);
    const not_allowed = madeOf(outlined(filled(19, 19, notAllowedFill)), 9, 9);
    const grab = madeOf(grab_picture, 8, 8);
    const grabbing = madeOf(grabbing_picture, 8, 6);
    const copy = madeOf(badged(copy_badge, 9, 9), 0, 0);
    const alias = madeOf(badged(alias_badge, 9, 9), 0, 0);
    const menu = madeOf(badged(menu_badge, 9, 9), 0, 0);
    const zoom_in = madeOf(outlined(filled(19, 19, zoomInFill)), 7, 7);
    const zoom_out = madeOf(outlined(filled(19, 19, zoomOutFill)), 7, 7);
    const ew = madeOf(outlined(ew_fill), 8, 8);
    const ns = madeOf(ns_picture, 8, 8);
    const nesw = madeOf(outlined(filled(15, 15, neswFill)), 7, 7);
    const nwse = madeOf(outlined(filled(15, 15, nwseFill)), 7, 7);
    const col = madeOf(outlined(col_fill), 8, 8);
    const row = madeOf(outlined(transposed(col_fill)), 8, 8);
};

/// The picture of a system pointer by name; null for the arrow, the busy
/// ring and none, which are kinds of their own.
pub fn systemPicture(named: u32) ?*const Made {
    const p = pictures_made;
    return switch (named) {
        wn.POINTERTYPE_TEXT => &p.text,
        wn.POINTERTYPE_VERTICALTEXT => &p.vertical_text,
        wn.POINTERTYPE_LINK => &p.link,
        wn.POINTERTYPE_HELP => &p.help,
        wn.POINTERTYPE_PROGRESS => &p.progress,
        wn.POINTERTYPE_CROSSHAIR => &p.crosshair,
        wn.POINTERTYPE_CELL => &p.cell,
        wn.POINTERTYPE_MOVE, wn.POINTERTYPE_ALLSCROLL => &p.move,
        wn.POINTERTYPE_NOTALLOWED, wn.POINTERTYPE_NODROP => &p.not_allowed,
        wn.POINTERTYPE_GRAB => &p.grab,
        wn.POINTERTYPE_GRABBING => &p.grabbing,
        wn.POINTERTYPE_COPY => &p.copy,
        wn.POINTERTYPE_ALIAS => &p.alias,
        wn.POINTERTYPE_CONTEXTMENU => &p.menu,
        wn.POINTERTYPE_ZOOMIN => &p.zoom_in,
        wn.POINTERTYPE_ZOOMOUT => &p.zoom_out,
        wn.POINTERTYPE_EWRESIZE, wn.POINTERTYPE_ERESIZE, wn.POINTERTYPE_WRESIZE => &p.ew,
        wn.POINTERTYPE_NSRESIZE, wn.POINTERTYPE_NRESIZE, wn.POINTERTYPE_SRESIZE => &p.ns,
        wn.POINTERTYPE_NESWRESIZE, wn.POINTERTYPE_NERESIZE, wn.POINTERTYPE_SWRESIZE => &p.nesw,
        wn.POINTERTYPE_NWSERESIZE, wn.POINTERTYPE_NWRESIZE, wn.POINTERTYPE_SERESIZE => &p.nwse,
        wn.POINTERTYPE_COLRESIZE => &p.col,
        wn.POINTERTYPE_ROWRESIZE => &p.row,
        else => null,
    };
}

// --- which picture ------------------------------------------------------------------

/// The front screen of the display the pointer is on, whose board shows
/// it.
fn frontScreen(ib: *IntuitionBase) ?*Screen {
    return @import("../screen/_desk.zig").pointerFront(ib);
}

/// Hand the board the picture it ought to have, and show it or not.
pub fn update(ib: *IntuitionBase) void {
    const rb = ib.rtg_base orelse return;
    const st = &ib.pointer;
    const board = if (frontScreen(ib)) |s| s.display.board else null;
    if (board != st.board) {
        if (st.board) |old| {
            if (st.shown != 0) _ = rb.ShowBoardPointer(old, false);
        }
        st.* = .{ .board = board, .mouse = st.mouse, .blanked = st.blanked, .hover = st.hover };
    }
    const now = board orelse return;
    if (now.info.caps & rtg.boards.RTGBC_POINTER == 0) return;

    var kind: Kind = .default;
    var object: ?*Object = null;
    // The gadget under the pointer's, before the active window's own -
    // not before its busy pointer or none.
    var named: u32 = st.hover;
    if (ib.active_window) |w| {
        if (w.pointer_hidden != 0) {
            kind = .hidden;
            named = 0;
        } else if (w.pointer_busy != 0) {
            kind = .busy;
            named = 0;
        } else if (named == 0) {
            if (w.pointer_type != 0) {
                named = w.pointer_type;
            } else if (w.pointer) |o| {
                kind = .custom;
                object = o;
            }
        }
    }
    if (named != 0) {
        switch (named) {
            wn.POINTERTYPE_BUSY => kind = .busy,
            wn.POINTERTYPE_NONE => kind = .hidden,
            else => if (systemPicture(named) != null) {
                kind = .system;
            } else {
                named = 0;
            },
        }
        object = null;
    }
    // Hidden keeps whatever picture the board has: nothing is converted
    // for a pointer that is not seen.
    if (kind == .hidden) {
        st.kind = .hidden;
        st.object = null;
    } else if (kind != st.kind or object != st.object or (kind == .system and named != st.named)) {
        if (!give(ib, now, kind, object, named)) {
            // A picture the board will not take is the default one.
            kind = .default;
            object = null;
            _ = give(ib, now, kind, null, 0);
        }
        st.kind = kind;
        st.object = object;
        st.named = if (kind == .system) @intCast(named) else 0;
    }
    rb.MoveBoardPointer(now, ib.input.disp_x, ib.input.disp_y);
    const want: u8 = if (st.mouse != 0 and kind != .hidden and st.blanked == 0) 1 else 0;
    if (want != st.shown and rb.ShowBoardPointer(now, want != 0) == rtg.errors.RTGERR_OK) st.shown = want;
}

/// One of the pictures to the board: whether it took it.
fn give(ib: *IntuitionBase, board: *rtg.RtgBoard, kind: Kind, object: ?*Object, named: u32) bool {
    const rb = ib.rtg_base.?;
    switch (kind) {
        .default, .none, .hidden => {
            const surface = ownSurface(&default_picture, &default_bytes);
            return rb.SetBoardPointer(board, &surface, default_hot[0], default_hot[1]) == rtg.errors.RTGERR_OK;
        },
        .busy => {
            const surface = ownSurface(&busy_frames[0], &busy_bytes[ib.pointer.frame % busy_turn]);
            return rb.SetBoardPointer(board, &surface, busy_hot[0], busy_hot[1]) == rtg.errors.RTGERR_OK;
        },
        .system => {
            const m = systemPicture(named) orelse return false;
            const surface = ownSurface(m, m.bytes);
            return rb.SetBoardPointer(board, &surface, m.hot_x, m.hot_y) == rtg.errors.RTGERR_OK;
        },
        .custom => {
            const data = pointerclass.dataOf(ib, object.?);
            const surface = data.bitmap orelse return false;
            if (data.x_offset > 0 or data.y_offset > 0) return false;
            return rb.SetBoardPointer(board, surface, @intCast(-data.x_offset), @intCast(-data.y_offset)) == rtg.errors.RTGERR_OK;
        },
    }
}

// --- what changes it -----------------------------------------------------------------

/// A window's pointer set, now or after the delay: its own object, one of
/// the system's by name (`named`, 0 for none), busy, none. Under the
/// screen semaphore.
pub fn set(ib: *IntuitionBase, w: *Window, object: ?*Object, named: u8, busy: bool, hidden: bool, delayed: bool) void {
    if (delayed) {
        w.deferred_pointer = object;
        w.deferred_type = named;
        w.deferred_busy = @intFromBool(busy);
        w.deferred_hidden = @intFromBool(hidden);
        w.deferred_ticks = delay_ticks;
        return;
    }
    w.deferred_ticks = 0;
    w.deferred_pointer = null;
    w.pointer = object;
    w.pointer_type = named;
    w.pointer_busy = @intFromBool(busy);
    w.pointer_hidden = @intFromBool(hidden);
    if (ib.active_window == w) update(ib);
}

/// A tick of input.device: the delayed changes that are due. Under the
/// screen semaphore.
pub fn tick(ib: *IntuitionBase) void {
    _window.eachWindow(ib, ib, struct {
        fn visit(base: *IntuitionBase, w: *Window) void {
            if (w.deferred_ticks == 0) return;
            w.deferred_ticks -= 1;
            if (w.deferred_ticks != 0) return;
            set(base, w, w.deferred_pointer, w.deferred_type, w.deferred_busy != 0, w.deferred_hidden != 0, false);
        }
    }.visit);
    turn(ib);
}

/// The busy ring an eighth of a turn on, if the board has it and its
/// screen moves. Under the screen semaphore.
fn turn(ib: *IntuitionBase) void {
    const st = &ib.pointer;
    if (st.kind != .busy) return;
    const screen = frontScreen(ib) orelse return;
    if (screen.draw_info.flags & sdk.intuition.screens.DRIF_STILL != 0) return;
    const board = st.board orelse return;
    st.frame = (st.frame + 1) % busy_turn;
    _ = give(ib, board, .busy, null, 0);
}

/// What the gadget under the pointer answered `GM_HOVER` - one of the
/// system's pointers by name, 0 for the window's own -, shown while the
/// pointer is over it. Under the screen semaphore.
pub fn hovered(ib: *IntuitionBase, answer: usize) void {
    const named: u8 = if (answer < wn.POINTERTYPE_COUNT) @intCast(answer) else 0;
    if (ib.pointer.hover == named) return;
    ib.pointer.hover = named;
    update(ib);
}

/// A pointer event on intuition's task: shown, if a mouse has now been
/// seen and it is not yet, or if the pointer is now on another board.
/// Under the screen semaphore.
pub fn followed(ib: *IntuitionBase) void {
    const st = &ib.pointer;
    const board = if (frontScreen(ib)) |s| s.display.board else null;
    if (board != st.board or (st.mouse != 0 and st.shown == 0)) return update(ib);
    if (board) |now| {
        if (ib.rtg_base) |rb| rb.MoveBoardPointer(now, ib.input.disp_x, ib.input.disp_y);
    }
}

/// In the input handler: the pointer to where the event says on `board`,
/// handed to the pointer's task - the position stored under its spinlock
/// and the task signalled. Never waits.
pub fn moved(ib: *IntuitionBase, board: ?*rtg.RtgBoard, x: i32, y: i32) void {
    const st = &ib.pointer_mover;
    if (st.mask == 0) return;
    const sys = ib.sys_base;
    sys.AcquireLock(&st.place_lock);
    st.place_x = x;
    st.place_y = y;
    st.place_board = board;
    sys.ReleaseLock(&st.place_lock);
    sys.Signal(&st.task, st.mask);
}

/// The pointer's task: the newest position the handler stored, put on the
/// board each time it is woken. Moves that came while it was moving are
/// one move, to the last of them; a move on a board the picture is not
/// on yet waits for intuition's task to take it there.
fn pointerTask(sys: *exec.ExecBase) callconv(.c) void {
    const st: *Mover = @alignCast(@fieldParentPtr("task", sys.FindTask(null).?));
    const ib: *IntuitionBase = @alignCast(@fieldParentPtr("pointer_mover", st));
    const signal = sys.AllocSignal(-1);
    if (signal >= 0) st.mask = @as(u32, 1) << @intCast(signal);
    if (st.starter) |starter| {
        st.starter = null;
        sys.Signal(starter, @as(u32, 1) << @intCast(st.start_signal));
    }
    if (signal < 0) return;
    while (true) {
        _ = sys.Wait(st.mask);
        sys.AcquireLock(&st.place_lock);
        const x = st.place_x;
        const y = st.place_y;
        const on = st.place_board;
        sys.ReleaseLock(&st.place_lock);
        const board = @as(*volatile ?*rtg.RtgBoard, &ib.pointer.board).* orelse continue;
        if (on != board) continue;
        const rb = ib.rtg_base orelse continue;
        rb.MoveBoardPointer(board, x, y);
    }
}

/// The pointer's task started, before the input handler that feeds it is
/// added. Without it - no memory, no signal - the handler leaves the
/// pointer to intuition's task, which moves it on every event as well.
pub fn start(ib: *IntuitionBase) void {
    const st = &ib.pointer_mover;
    const sys = ib.sys_base;
    sys.InitLock(&st.place_lock, "intuition pointer", exec.LOCKORDER_DRIVER, 0);
    const stack = sys.AllocMem(task_stack, exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return;
    const signal = sys.AllocSignal(-1);
    if (signal < 0) {
        sys.FreeMem(stack, task_stack);
        return;
    }
    defer sys.FreeSignal(signal);
    st.task = .{
        .node = .{ .type = .task, .pri = task_pri, .name = "intuition pointer" },
        .sp_lower = @intFromPtr(stack),
        .sp_upper = @intFromPtr(stack) + task_stack,
    };
    st.starter = sys.FindTask(null);
    st.start_signal = signal;
    _ = sys.AddTask(&st.task, &pointerTask, null);
    _ = sys.Wait(@as(u32, 1) << @intCast(signal));
}

/// In the input handler: an event came from a mouse. The task shows the
/// pointer at the position event after it.
pub fn mouseSeen(ib: *IntuitionBase) void {
    @as(*volatile u8, &ib.pointer.mouse).* = 1;
}

/// A pointerclass object's attributes changed: shown again if it is the
/// one up.
pub fn changed(ib: *IntuitionBase, o: *Object) void {
    _window.lock(ib);
    defer _window.unlock(ib);
    if (ib.pointer.object != o) return;
    ib.pointer.kind = .none;
    update(ib);
}

/// A pointerclass object is being disposed of: no window has it any more.
pub fn forget(ib: *IntuitionBase, o: *Object) void {
    _window.lock(ib);
    defer _window.unlock(ib);
    _window.eachWindow(ib, o, struct {
        fn visit(gone: *Object, w: *Window) void {
            if (w.pointer == gone) w.pointer = null;
            if (w.deferred_pointer == gone) w.deferred_pointer = null;
        }
    }.visit);
    if (ib.pointer.object == o) update(ib);
}
