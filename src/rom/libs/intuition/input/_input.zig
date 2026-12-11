// SPDX-License-Identifier: MPL-2.0
//! Input: what intuition.library does with input.device's events.
//!
//! intuition.library is a handler on input.device's chain (priority 50),
//! put there the first time a screen opens - a machine that never opens a
//! screen never starts input.device. A handler runs on input.device's task
//! and must never wait, and what intuition does with an event - activating
//! a window, moving it, reordering it - takes the screen semaphore and
//! layer locks, which a program may be holding. So the handler only copies
//! the events it cares about into a ring in the base and signals
//! intuition's own task, and passes the list on unchanged. The task does
//! the work, one event at a time, under the screen semaphore:
//!
//!   - the pointer (IECLASS_NEWPOINTERPOS): a press activates the window
//!     under it and then acts on what part of the window it is on - a border
//!     gadget is shown pressed, and acts when let go over it (close sends
//!     IDCMP_CLOSEWINDOW, depth sends the window to the back if it is in
//!     front and to the front if it is not); the drag bar moves the window
//!     and the size gadget sizes it for as long as the button is held - a
//!     step at a time, a frame apart at least, and a sizing's each when the
//!     program has answered the last (`pace`); the inside is
//!     IDCMP_MOUSEBUTTONS. A move with nothing held
//!     is IDCMP_MOUSEMOVE to the active window.
//!   - a key: IDCMP_RAWKEY to the active window, unless it is a shortcut
//!     of one of its menu items with the right command key. M and N with
//!     the left command key are the screens': M sends the front screen of
//!     the pointer's display to the back, with Shift to the next monitor,
//!     N brings the Workbench screen to the front (`screenKey`), and no
//!     window gets either.
//!   - the menu button: the active window's menus (input/menus.zig), which
//!     take every event until they are gone.
//!   - the tick: IDCMP_INTUITICKS to the active window, one at a time.
//!
//! The mouse pointer is `pointer.zig`'s: it follows in the handler itself,
//! and its picture follows the active window. It is on one display at a
//! time: the handler moves it across the desk of displays
//! (screen/_desk.zig) and names the board in each position it passes on,
//! which tells intuition's task the display.
//!
//! Every message a window gets carries where the pointer is in the window's
//! own coordinates, the qualifiers and the time of the event being handled.
//! `handle` is the work for one event, so the host tests drive it directly.

const sdk = @import("sdk");
const exec = sdk.exec;
const utility = sdk.utility;
const layers = sdk.layers;
const ie = sdk.devices.inputevent;
const input = sdk.devices.input;
const timer = sdk.devices.timer;
const rtg = sdk.rtg;
const wn = sdk.intuition.windows;
const TagItem = utility.TagItem;
const InputEvent = ie.InputEvent;
const ExecBase = sdk.interface.exec.ExecBase;
const IntuitionBase = @import("../intuition.zig").IntuitionBase;
const _kscreen = @import("../screen/_screen.zig");
const Screen = _kscreen.Screen;
const _window = @import("../window/_window.zig");
const Window = _window.Window;
const _gadget = @import("../gadget/_gadget.zig");
const menus = @import("menus.zig");
const verify = @import("verify.zig");
const pointer = @import("pointer.zig");
const _desk = @import("../screen/_desk.zig");
const rq = sdk.intuition.requesters;
const gadgetclass = @import("../classes/gadgetclass.zig");
const _style = @import("../style/_style.zig");
const gc = sdk.intuition.gadgetclass;
const Object = sdk.intuition.Object;
const _requester = @import("../requester/_requester.zig");
const _move = @import("../screen/_move.zig");

/// Where on the chain: above anything that wants what intuition leaves.
const handler_pri = 50;
/// Above every program, with input.device, so the pointer is followed while
/// a program computes.
const task_pri = 20;
/// The borders are drawn from here, sysiclass fills polygons, and every
/// gadget of a window being sized is drawn: the standard stack, 32 KiB on
/// a 64-bit machine and 16 KiB on a 32-bit one.
const stack_size = 4096 * @sizeOf(usize);
const ring_size = 64;
/// How many ticks - a tenth of a second each - a program has to answer a
/// step of its window's sizing before the sizing goes on without it.
const size_answer_ticks = 3;

/// What the pointer is doing with the button held: `gadget` is a border
/// gadget pressed, `active` a gadget of the window's own being fed input,
/// `verify` the window being asked IDCMP_SIZEVERIFY before `part` - its
/// size gadget pressed or its zoom gadget used - goes ahead,
/// `screen_depth` the depth gadget in a screen's title bar pressed,
/// `sys_gadget` a gadget standing for the window's close, depth or zoom
/// gadget (`GA_SysGadget`) held.
/// `bar` is a finger on a screen's bar that cannot be dragged, waiting to
/// be lifted: a tap there opens the menus.
const Mode = enum(u32) { none, inside, gadget, drag, size, active, verify, screen_depth, sys_gadget, screen_drag, bar };

/// How far a finger may wobble before what it pressed starts to move: a
/// finger lands on an area, not a point, and rolls as it is lifted.
pub const TOUCH_SLOP = 8;

/// Where on a window a point is.
pub const Part = enum(u32) { none, inside, border, drag, close, depth, zoom, hide, size };

/// intuition.library's input state, in its base.
pub const State = extern struct {
    /// 0 not tried, 1 running, 2 tried and there is no input.device.
    started: u8 = 0,
    pad: [3]u8 = .{ 0, 0, 0 },
    io: exec.IOStdReq = .{},
    handler: exec.Interrupt = .{},
    task: exec.Task = .{},
    stack: ?*anyopaque = null,
    /// The task's signal, which the handler raises.
    mask: u32 = 0,
    starter: ?*exec.Task = null,
    start_signal: i32 = -1,
    /// The handler writes `head`, the task `tail`.
    head: u32 = 0,
    tail: u32 = 0,
    /// Where a mouse that says only how far it went has put the pointer:
    /// the handler's, which adds each distance to it, and starts it again
    /// from every position a finger or another mouse gives - on the
    /// display of `mouse_board`, null until the first move.
    mouse_x: i32 = 0,
    mouse_y: i32 = 0,
    mouse_board: ?*rtg.RtgBoard = null,
    events: [ring_size]InputEvent = undefined,

    /// The pointer on the screen `on` - the one at its line of the
    /// display, or the one a held button began on - and the event being
    /// handled: every message sent while it is handled carries its
    /// qualifiers and time.
    x: i32 = 0,
    y: i32 = 0,
    /// The pointer on its display; the board of that display - the one
    /// the last pointer event named, null before the first; and the
    /// screen `x` and `y` are on.
    disp_x: i32 = 0,
    disp_y: i32 = 0,
    disp_board: ?*rtg.RtgBoard = null,
    on: ?*Screen = null,
    qualifier: u32 = 0,
    time: timer.TimeVal = .{},

    /// What a held button is doing, and to which window.
    mode: Mode = .none,
    part: Part = .none,
    window: ?*Window = null,
    /// The pointer when the button went down, and the window's box then.
    grab_x: i32 = 0,
    grab_y: i32 = 0,
    box_left: i32 = 0,
    box_top: i32 = 0,
    box_width: i32 = 0,
    box_height: i32 = 0,
    /// The pressed gadget is drawn pressed: the pointer is over it.
    over: u8 = 0,
    /// The press was a finger's (IESUBCLASS_FINGER); and it has not yet
    /// gone past its wobble from where it came down, `press_disp_x` and
    /// `press_disp_y` on the display.
    finger: u8 = 0,
    slop: u8 = 0,
    pad2: [1]u8 = .{0},
    press_disp_x: i32 = 0,
    press_disp_y: i32 = 0,
    /// The window's own gadget that has the input, in `mode` active.
    active: ?*Object = null,
    /// The screen whose depth gadget is pressed, in `mode` screen_depth,
    /// or that is dragged by its bar, in `mode` screen_drag.
    screen: ?*Screen = null,
    /// Gadget help: where the pointer was at the last timer event, where
    /// help was last worked out, and what it said - the address and code
    /// last sent, which are sent again only when they change.
    help_last_x: i32 = 0,
    help_last_y: i32 = 0,
    help_x: i32 = -1,
    help_y: i32 = -1,
    help_target: ?*anyopaque = null,
    help_code: usize = 0,
    /// The gadget the pointer is over with nothing held, and its window:
    /// the one marked `GFLG_HOVERED`; and where the pointer was last over
    /// it, in its box, for `GM_HOVER`'s leave.
    hovered: ?*Object = null,
    hover_window: ?*Window = null,
    hover_x: i32 = 0,
    hover_y: i32 = 0,
    /// The gadget that has the input: the one marked `GFLG_FOCUSED`.
    focused: ?*Object = null,
    /// The signal another task wakes the input task with when gadgets wait
    /// to be drawn again (`QueueGadgetRefresh`).
    refresh_mask: u32 = 0,
    /// The signal a window's fade wakes it with: a window to fade in or
    /// out, or a step of one (window/_fade.zig); its number, for motion.
    fade_mask: u32 = 0,
    fade_signal: u32 = 0,
    /// The signal rtg.library tells the input task with when something
    /// about the boards changed - one made or gone, another the first -
    /// and what it gave for asking (`AddRtgNotify`): the screens follow
    /// the first board (screen/_follow.zig).
    boards_mask: u32 = 0,
    boards_notify: ?*sdk.rtg.RtgNotify = null,
    /// The signal the input task is woken with to look for monitors with
    /// no screen (screen/_plain.zig): a screen closed or left a display.
    plain_mask: u32 = 0,
    /// A gadget of a window that never takes the activation, pressed
    /// beside whatever has the input, and its window; and whether the
    /// release of a press it was done with at once is still to come.
    side: ?*Object = null,
    side_window: ?*Window = null,
    side_release: u8 = 0,
    pad3: [3]u8 = .{ 0, 0, 0 },
    /// A drag or a sizing, paced (`pace`): a step is owed - the pointer
    /// has moved since the last - and, for a sizing, the ticks left for
    /// the window's program to answer the last step's IDCMP_NEWSIZE,
    /// `size_message` until it comes back to `size_port`; null with none
    /// out.
    step_owed: u8 = 0,
    size_ticks: u8 = 0,
    pad4: [2]u8 = .{ 0, 0 },
    size_message: ?*wn.IntuiMessage = null,
    /// The window a step of the sizing is drawn in while its drawing is
    /// gathered, until the step is answered (`gatherStep`); null with none.
    gathered: ?*Window = null,
    /// When the last step began: the next waits until a frame has passed
    /// since.
    step_began: timer.TimeVal = .{},
    /// Where a step's IDCMP_NEWSIZE comes back: it signals the input task
    /// once that runs.
    size_port: exec.MsgPort = .{ .flags = exec.PA_IGNORE },
    /// The on-screen keyboard (`keyboard.zig`).
    keyboard: @import("keyboard.zig").State = .{},
};

fn stateOf(ib: *IntuitionBase) *State {
    return &ib.input;
}

// --- the handler and the task -------------------------------------------------------

/// On input.device's task: the events intuition wants copied into the ring,
/// the task told, and the list passed on - as it came but for the
/// pointer's moves that were no place on a screen: a mouse's distance and
/// a tablet's place go on as the IECLASS_NEWPOINTERPOS they made, in the
/// display's pixels, so whoever is behind intuition in the chain
/// reads every pointer the same way. Every position it passes on names
/// the board it is on in `address`.
fn handler(events: ?*InputEvent, data: ?*anyopaque) callconv(.c) ?*InputEvent {
    const ib: *IntuitionBase = @ptrCast(@alignCast(data.?));
    const st = stateOf(ib);
    var any = false;
    var e = events;
    while (e) |ev| : (e = ev.next) {
        switch (ev.class) {
            // The pointer event after it came from a mouse, not a finger.
            // The wheel is the one raw mouse event intuition's task wants
            // as it is. A mouse that says only how far it went has no
            // pointer event after it: the distance is added to where it
            // put the pointer last, and that place is the pointer's, as
            // any position is - the event becomes it, for the handlers
            // behind this one.
            ie.IECLASS_RAWMOUSE => {
                pointer.mouseSeen(ib);
                if (ev.code != ie.IECODE_WHEEL) {
                    if (ev.qualifier & ie.IEQUALIFIER_RELATIVEMOUSE == 0) continue;
                    placed(ev, relativeMove(ib, st, ev));
                    pointer.moved(ib, st.mouse_board, ev.x, ev.y);
                    if (push(st, ev)) any = true;
                    continue;
                }
            },
            // The pointer follows at once, on its own task, while
            // intuition's may be busy. A tablet's place is put on the
            // pointer's display first, and passed on in its pixels.
            ie.IECLASS_NEWPOINTERPOS => {
                if (ev.subclass == ie.IESUBCLASS_TABLET) {
                    placed(ev, tabletMove(ib, st, ev));
                    pointer.moved(ib, st.mouse_board, ev.x, ev.y);
                    if (push(st, ev)) any = true;
                    continue;
                }
                placeAt(ib, st, ev);
                pointer.moved(ib, st.mouse_board, ev.x, ev.y);
            },
            else => if (!forTask(ev.class)) continue,
        }
        if (push(st, ev)) any = true;
    }
    if (any) ib.sys_base.Signal(&st.task, st.mask);
    return events;
}

/// Whether intuition's task acts on an event of `class` that says nothing
/// of the pointer: a key, a character typed by no key, a tick, and the
/// machine's news - a disk in or out, new preferences, a USB device
/// plugged in or pulled out - which the windows that listen are told.
fn forTask(class: u32) bool {
    return switch (class) {
        ie.IECLASS_RAWKEY,
        ie.IECLASS_CHARACTER,
        ie.IECLASS_TIMER,
        ie.IECLASS_DISKINSERTED,
        ie.IECLASS_DISKREMOVED,
        ie.IECLASS_NEWPREFS,
        ie.IECLASS_USB,
        => true,
        else => false,
    };
}

/// `ev` becomes the pointer position `at` it made, in its place in the
/// list.
fn placed(ev: *InputEvent, at: InputEvent) void {
    const next = ev.next;
    ev.* = at;
    ev.next = next;
}

/// The rightmost and lowest pixel of its display the pointer reaches
/// with `front` in front there: the screen as the display shows it -
/// scaled, where its buffer is not the display's width - down to its
/// bottom edge where it is pulled down. What the desk keeps for each
/// display (screen/_desk.zig).
pub fn reachOn(front: *const Screen) Reach {
    const shown = _kscreen.shownAt(front);
    return reachOf(front.top, shown.toGlass(front.width), shown.toGlass(front.height), @intCast(front.display.board.info.height));
}

pub const Reach = struct { right: i32, bottom: i32 };

/// The pointer's reach on a front screen `width` by `height` whose top
/// edge is at display line `top`, on a display `glass` lines high: down
/// to the screen's bottom edge, and never past the display's. A screen
/// pulled down goes on below the glass; a tablet spread over a reach that
/// grew as the screen came down would put the pointer further down with
/// every step, and the screen held by it with it.
fn reachOf(top: i32, width: i32, height: i32, glass: i32) Reach {
    const end = if (glass > 0) @min(top + height, glass) else top + height;
    return .{ .right = @max(width - 1, 0), .bottom = @max(end - 1, 0) };
}

/// A tablet's place as the pointer position it makes: as far across the
/// pointer's reach on its display as it is across the tablet, the button
/// it carries kept. On input.device's task.
pub fn tabletMove(ib: *IntuitionBase, st: *State, ev: *const InputEvent) InputEvent {
    var desk: _desk.Desk = undefined;
    _desk.copy(ib, &desk);
    const here: _desk.Place = if (desk.count != 0) desk.places[_desk.placeOf(&desk, st.mouse_board) orelse 0] else .{};
    st.mouse_board = here.board;
    st.mouse_x = tabletAcross(ev.x, here.right);
    st.mouse_y = tabletAcross(ev.y, here.bottom);
    return .{
        .class = ie.IECLASS_NEWPOINTERPOS,
        .code = ev.code,
        .qualifier = ev.qualifier,
        .x = st.mouse_x,
        .y = st.mouse_y,
        .time = ev.time,
        .address = st.mouse_board,
    };
}

/// A tablet coordinate, 0 to IETABLET_MAX, as a pixel from 0 to `last`.
pub fn tabletAcross(value: i32, last: i32) i32 {
    const clamped: i64 = @min(@max(value, 0), ie.IETABLET_MAX);
    return @intCast(@divTrunc(clamped * last + @divTrunc(ie.IETABLET_MAX, 2), ie.IETABLET_MAX));
}

/// A relative mouse's event as the pointer position it makes: the
/// distance added to where the pointer was, on across the desk where it
/// goes past an edge another display meets and kept on its display
/// elsewhere (`_desk.travel`), the button it carries kept. While a button
/// is held or a picture is dragged it stays on its display: what is held
/// is that display's. A screen dragged by its bar is the exception: it
/// goes where the pointer takes it, and intuition's task moves it to the
/// display the pointer crossed to (`moved`). On input.device's task.
pub fn relativeMove(ib: *IntuitionBase, st: *State, ev: *const InputEvent) InputEvent {
    var desk: _desk.Desk = undefined;
    _desk.copy(ib, &desk);
    if (desk.count == 0) {
        st.mouse_board = null;
        st.mouse_x = 0;
        st.mouse_y = 0;
    } else {
        const dragged = @as(*volatile ?*rtg.RtgBoard, &ib.drag.board).* != null;
        const screen_held = @as(*volatile Mode, &st.mode).* == .screen_drag;
        const cross = (ev.qualifier & held_buttons == 0 or screen_held) and !dragged;
        const from = _desk.placeOf(&desk, st.mouse_board) orelse 0;
        const spot = _desk.travel(&desk, from, st.mouse_x + ev.x, st.mouse_y + ev.y, cross);
        st.mouse_board = desk.places[spot.place].board;
        st.mouse_x = spot.x;
        st.mouse_y = spot.y;
    }
    return .{
        .class = ie.IECLASS_NEWPOINTERPOS,
        .code = ev.code,
        .qualifier = ev.qualifier & ~ie.IEQUALIFIER_RELATIVEMOUSE,
        .x = st.mouse_x,
        .y = st.mouse_y,
        .time = ev.time,
        .address = st.mouse_board,
    };
}

/// The mouse's buttons, as the qualifiers carry them.
const held_buttons = ie.IEQUALIFIER_LEFTBUTTON | ie.IEQUALIFIER_RBUTTON | ie.IEQUALIFIER_MIDBUTTON;

/// A place a finger or a mouse gave on the display: on the board the
/// event names where that is on the desk, else on the one the pointer is
/// on, as it came - and the event names that board for whoever reads it
/// after. On input.device's task.
pub fn placeAt(ib: *IntuitionBase, st: *State, ev: *InputEvent) void {
    var desk: _desk.Desk = undefined;
    _desk.copy(ib, &desk);
    const index = _desk.placeOf(&desk, ev.address) orelse _desk.placeOf(&desk, st.mouse_board) orelse 0;
    st.mouse_board = if (desk.count != 0) desk.places[index].board else null;
    st.mouse_x = ev.x;
    st.mouse_y = ev.y;
    ev.address = st.mouse_board;
}

/// One event into the ring: whether it went in.
///
/// **A full ring gives up the newest move, not the newest event.** The
/// next move says where the pointer is anyway, so one lost costs nothing;
/// a press, a release or a key lost costs a great deal - a release that
/// never arrives leaves whatever has the input holding it for good, and
/// every click after that goes to something nobody is pointing at. The
/// ring fills whenever the task is slower than the events arrive, which
/// is what dragging a window over a display this size is.
fn push(st: *State, ev: *const InputEvent) bool {
    const head: *volatile u32 = &st.head;
    const tail: *volatile u32 = &st.tail;
    if (head.* -% tail.* >= ring_size) {
        var back = head.*;
        while (back != tail.*) {
            back -%= 1;
            if (!isMove(&st.events[back % ring_size])) continue;
            st.events[back % ring_size] = ev.*;
            return true;
        }
        return false;
    }
    st.events[head.* % ring_size] = ev.*;
    head.* +%= 1;
    return true;
}

fn isMove(e: *const InputEvent) bool {
    return e.class == ie.IECLASS_NEWPOINTERPOS and e.code == ie.IECODE_NOBUTTON;
}

fn inputTask(sys: *ExecBase) callconv(.c) void {
    const st: *State = @alignCast(@fieldParentPtr("task", sys.FindTask(null).?));
    const ib: *IntuitionBase = @alignCast(@fieldParentPtr("input", st));
    const signal = sys.AllocSignal(-1);
    if (signal >= 0) st.mask = @as(u32, 1) << @intCast(signal);
    const refresh_signal = sys.AllocSignal(-1);
    if (refresh_signal >= 0) st.refresh_mask = @as(u32, 1) << @intCast(refresh_signal);
    const fade_signal = sys.AllocSignal(-1);
    if (fade_signal >= 0) {
        st.fade_signal = @intCast(fade_signal);
        st.fade_mask = @as(u32, 1) << @intCast(fade_signal);
    }
    if (st.starter) |starter| {
        st.starter = null;
        sys.Signal(starter, @as(u32, 1) << @intCast(st.start_signal));
    }
    if (signal < 0) return;
    // The menu session's replies signal this task too.
    var verify_mask: u32 = 0;
    const verify_signal = sys.AllocSignal(-1);
    if (verify_signal >= 0) {
        verify_mask = @as(u32, 1) << @intCast(verify_signal);
        ib.verify.port.sig_bit = @intCast(verify_signal);
        ib.verify.port.sig_task = &st.task;
        ib.verify.port.flags = exec.PA_SIGNAL;
    }
    // And so do the answers to a sizing's steps.
    var size_mask: u32 = 0;
    const size_signal = sys.AllocSignal(-1);
    if (size_signal >= 0) {
        size_mask = @as(u32, 1) << @intCast(size_signal);
        st.size_port.sig_bit = @intCast(size_signal);
        st.size_port.sig_task = &st.task;
        st.size_port.flags = exec.PA_SIGNAL;
    }
    const head: *volatile u32 = &st.head;
    const tail: *volatile u32 = &st.tail;
    // Told when the boards change: the screens follow the first board.
    if (ib.rtg_base) |rb| {
        const boards_signal = sys.AllocSignal(-1);
        if (boards_signal >= 0) {
            st.boards_mask = @as(u32, 1) << @intCast(boards_signal);
            st.boards_notify = rb.AddRtgNotify(sys.FindTask(null).?, st.boards_mask);
            if (st.boards_notify == null) st.boards_mask = 0;
        }
        // And to see that every monitor shows a screen: at once, as the
        // first screen is up, then whenever one may be left without.
        const plain_signal = sys.AllocSignal(-1);
        if (plain_signal >= 0) {
            st.plain_mask = @as(u32, 1) << @intCast(plain_signal);
            _ = sys.SetSignal(st.plain_mask, st.plain_mask);
        }
    }
    while (true) {
        const got = sys.Wait(st.mask | verify_mask | st.refresh_mask | size_mask | st.fade_mask | st.boards_mask | st.plain_mask);
        if (got & st.boards_mask != 0) {
            @import("../screen/_follow.zig").follow(ib);
            @import("../screen/_mode.zig").follow(ib);
        }
        if (got & (st.boards_mask | st.plain_mask) != 0) @import("../screen/_plain.zig").fill(ib);
        if (got & verify_mask != 0) {
            _window.lock(ib);
            verify.poll(ib);
            _window.unlock(ib);
        }
        if (got & st.refresh_mask != 0) refreshQueued(ib);
        if (got & st.fade_mask != 0) @import("../window/_fade.zig").step(ib);
        while (tail.* != head.*) {
            const e = st.events[tail.* % ring_size];
            tail.* +%= 1;
            // A move followed by another move is only the way there.
            if (isMove(&e) and tail.* != head.* and isMove(&st.events[tail.* % ring_size])) continue;
            handle(ib, &e);
            // The on-screen keyboard up or down, the event's work done
            // and nothing held.
            @import("keyboard.zig").follow(ib);
        }
        pace(ib);
    }
}

/// input.device opened, the task started and the handler on the chain - the
/// first time a screen opens. Without input.device (the host tests, a ROM
/// without it) there is no input, and nothing else changes.
pub fn start(ib: *IntuitionBase) void {
    const st = stateOf(ib);
    if (st.started != 0) return;
    st.started = 2;
    const sys = ib.sys_base;
    // What starts here once - input.device opened, the two tasks' stacks -
    // is the system's, not the first screen's opener's.
    sys.BeginSystemMemory();
    defer sys.EndSystemMemory();
    // The port is this call's; the request outlives it, and what is kept
    // of it afterwards is the device and the unit that `windowEvent`
    // copies. Nothing does I/O with `st.io` itself again.
    const port = sys.CreateMsgPort() orelse return;
    defer sys.DeleteMsgPort(port);
    st.size_port.msg_list.init(.message);
    st.io = .{};
    st.io.req.message.reply_port = port;
    st.io.req.message.length = @sizeOf(exec.IOStdReq);
    if (sys.OpenDevice(input.INPUTNAME, 0, &st.io.req, 0) != 0) return;

    const stack = sys.AllocMem(stack_size, exec.MEMF_ANY | exec.MEMF_CLEAR) orelse {
        sys.CloseDevice(&st.io.req);
        return;
    };
    const signal = sys.AllocSignal(-1);
    if (signal < 0) {
        sys.FreeMem(stack, stack_size);
        sys.CloseDevice(&st.io.req);
        return;
    }
    defer sys.FreeSignal(signal);
    st.stack = stack;
    st.task = .{
        .node = .{ .type = .task, .pri = task_pri, .name = "intuition input" },
        .sp_lower = @intFromPtr(stack),
        .sp_upper = @intFromPtr(stack) + stack_size,
    };
    st.starter = sys.FindTask(null);
    st.start_signal = signal;
    _ = sys.AddTask(&st.task, &inputTask, null);
    _ = sys.Wait(@as(u32, 1) << @intCast(signal));
    if (st.mask == 0) return;
    // The pointer's own task, which the handler hands each move to.
    pointer.start(ib);

    st.handler = .{
        .node = .{ .type = .interrupt, .pri = handler_pri, .name = "intuition.library" },
        .data = ib,
        .code = &handler,
    };
    st.io.req.command = input.IND_ADDHANDLER;
    st.io.data = &st.handler;
    _ = sys.DoIO(&st.io.req);
    st.started = 1;
}

/// A window event down input.device's chain, beside the IDCMP message the
/// window's program gets: what a console.device unit on that window hears,
/// without taking the program's own messages. Nothing happens before
/// input.device is open, and it is never called from inside a handler.
pub fn windowEvent(ib: *IntuitionBase, w: *Window, class: u32, code: u32) void {
    const st = stateOf(ib);
    writeEvent(ib, .{
        .class = class,
        .code = code,
        .qualifier = st.qualifier,
        .address = @ptrCast(w),
    });
}

/// The pointer put at column `x` and line `y` of `board`'s display: a
/// position written down input.device's chain, as a finger gives one on
/// that display, which the handler takes up as the pointer's from then
/// on. Never called from inside a handler.
pub fn pointerTo(ib: *IntuitionBase, board: *rtg.RtgBoard, x: i32, y: i32) void {
    const st = stateOf(ib);
    writeEvent(ib, .{
        .class = ie.IECLASS_NEWPOINTERPOS,
        .code = ie.IECODE_NOBUTTON,
        .qualifier = st.qualifier,
        .x = x,
        .y = y,
        .address = board,
    });
}

/// An event down input.device's chain, from intuition's task or a
/// program's, through its own request. Nothing happens before
/// input.device is open.
fn writeEvent(ib: *IntuitionBase, event: InputEvent) void {
    const st = stateOf(ib);
    if (st.started != 1) return;
    const sys = ib.sys_base;
    var e = event;
    // The port and the request are this call's own, on the stack. It is
    // called both from this library's task and from the task of whatever
    // program opened, sized or closed a window, and a reply signals the
    // task its port belongs to: one port made once would signal whichever
    // task happened to make it, and every other caller would wait for a
    // signal that went somewhere else. Two tasks would share the one
    // request as well.
    const signal = sys.AllocSignal(-1);
    if (signal < 0) return; // no signal to wait on: the event is not written
    defer sys.FreeSignal(signal);
    var port: exec.MsgPort = .{
        .flags = exec.PA_SIGNAL,
        .sig_bit = @intCast(signal),
        .sig_task = sys.FindTask(null),
    };
    port.msg_list.init(.message);
    var io = st.io; // the device and unit the handler's request holds
    io.req.message.reply_port = &port;
    io.req.message.length = @sizeOf(exec.IOStdReq);
    io.req.command = input.IND_WRITEEVENT;
    io.data = &e;
    io.length = @sizeOf(InputEvent);
    _ = sys.DoIO(&io.req);
}

/// A window is closing: nothing held refers to it any more. Under the
/// screen semaphore.
pub fn forget(ib: *IntuitionBase, w: *Window) void {
    const st = stateOf(ib);
    letGo(ib, w);
    if (st.side_window == w) {
        st.side = null;
        st.side_window = null;
    }
    menus.forget(ib, w);
    if (st.mode == .verify and st.window == w) verify.drop(ib);
    if (st.hover_window == w) unhover(ib);
    if (st.window == w) {
        if (st.mode == .active) abort(ib);
        st.window = null;
        st.mode = .none;
        // An answer that comes later is freed as one not waited for.
        sizeBegins(ib);
    }
}

/// A window stopped being the active one: a gadget of it that has the
/// input is told it has lost it. The keys go to the active window from
/// here on, and a gadget that kept them would have them typed into a
/// window that is not the one in front of the user. Under the screen
/// semaphore.
pub fn windowInactive(ib: *IntuitionBase, w: *Window) void {
    const st = stateOf(ib);
    w.input_left = null;
    if (st.mode != .active or st.window != w) return;
    // Kept for a window that only borrows the keyboard and gives it back
    // (`ReturnActivation`): the gadget itself, where a group has it.
    if (st.active) |o| w.input_left = _gadget.innermost(ib, o);
    abort(ib);
    st.window = null;
    st.mode = .none;
}

/// A gadget is being taken out of its window: if it has the input, it is
/// told it has lost it. Under the screen semaphore.
pub fn forgetGadget(ib: *IntuitionBase, o: *Object) void {
    const st = stateOf(ib);
    const g = gadgetclass.gadgetOf(ib, o);
    g.flags &= ~gadgetclass.GFLG_REFRESH;
    if (g.window) |w| {
        if (w.input_left == o) w.input_left = null;
    }
    if (st.side == o) {
        st.side = null;
        st.side_window = null;
    }
    if (st.hovered == o) unhover(ib);
    if (st.focused == o) focus(ib, null);
    if (st.mode == .active and st.active == o) {
        abort(ib);
        st.window = null;
        st.mode = .none;
    }
}

/// The same for a gadget and every gadget it is made of: a member of a
/// group can have the input by itself, reached by Tab.
pub fn forgetWithin(ib: *IntuitionBase, o: *Object) void {
    const Each = struct {
        fn each(base: *IntuitionBase, member: *Object) void {
            forgetGadget(base, member);
        }
    };
    _gadget.visit(ib, o, ib, Each.each);
}

/// The active gadget told it is done, not by its own choice.
fn abort(ib: *IntuitionBase) void {
    const st = stateOf(ib);
    const o = st.active orelse return;
    // Let go of it first and whatever happens next, so that a window
    // already gone cannot leave a gadget pointer behind that the next
    // press would find.
    st.active = null;
    focus(ib, null);
    const w = st.window orelse return;
    var gi = _gadget.infoFor(ib, w, o);
    var msg = gc.GpGoInactive{ .gadget_info = &gi, .abort = 1 };
    _ = ib.iface().SendMessage(o, @ptrCast(&msg));
}

// --- where the pointer is -------------------------------------------------------------

/// The part of a window at (x, y) in the window's own coordinates.
pub fn partAt(w: *const Window, x: i32, y: i32) Part {
    if (x < 0 or y < 0 or x >= w.width or y >= w.height) return .none;
    if (w.flags & _window.WF_BORDERLESS != 0) return .inside;
    if (y < w.border_top) {
        if (w.flags & _window.WF_CLOSE != 0 and x < _window.closeWidthOf(w)) return .close;
        if (w.flags & _window.WF_DEPTH != 0 and x >= _window.depthLeft(w)) return .depth;
        if (w.flags & _window.WF_HASZOOM != 0) {
            const left = _window.zoomLeft(w);
            if (x >= left and x < left + _window.depthWidthOf(w) - 1) return .zoom;
        }
        if (w.hide_image != null) {
            const left = _window.hideLeft(w);
            if (x >= left and x < left + _window.depthWidthOf(w) - 1) return .hide;
        }
        return if (w.flags & _window.WF_DRAG != 0) .drag else .border;
    }
    if (w.flags & _window.WF_SIZE != 0) {
        const box = _window.sizeBoxOf(w);
        if (x >= w.width - box.width and y >= w.height - box.height) return .size;
    }
    if (x >= w.border_left and x < w.width - w.border_right and y < w.height - w.border_bottom) return .inside;
    return .border;
}

/// The screen the pointer is on: the one at its line of the display -
/// a screen pulled down shows the one behind above it - or, while a
/// button is held, the one it was pressed on.
fn screenAt(ib: *IntuitionBase) ?*Screen {
    if (stateOf(ib).on) |s| return s;
    return _desk.pointerFront(ib);
}

/// The pointer's screen and its place on it, from where it is on the
/// display. A held button keeps the screen it was pressed on; the place
/// follows the pointer, beyond the screen's edges if need be.
fn locate(ib: *IntuitionBase) void {
    const st = stateOf(ib);
    const free = st.mode == .none and !menus.busy(ib);
    if (free or st.on == null) {
        st.on = null;
        if (_desk.pointerDisplay(ib)) |display| {
            if (_kscreen.frontOn(ib, display)) |front| st.on = _kscreen.screenAtLine(ib, display, st.disp_y) orelse front;
        }
    }
    // The display shows a screen as wide as itself: the place on the
    // glass is as far across and down the screen.
    if (st.on) |s| {
        const at = _kscreen.placeOn(s, st.disp_x, st.disp_y);
        st.x = at.x;
        st.y = at.y;
    } else {
        st.x = st.disp_x;
        st.y = st.disp_y;
    }
}

/// The screen the pointer stands on: the one at its line of the display
/// it is on, as `locate` finds it, without the screen a held button
/// began on having its say. Null while no screen is open.
pub fn screenUnder(ib: *IntuitionBase) ?*Screen {
    const st = stateOf(ib);
    const display = _desk.pointerDisplay(ib) orelse return null;
    const front = _kscreen.frontOn(ib, display) orelse return null;
    return _kscreen.screenAtLine(ib, display, st.disp_y) orelse front;
}

/// The pointer's place on `s`, wherever on its display `s` is and at the
/// ratio the display shows it - counted across the desk where `s` is on
/// another display than the pointer: as far off its edges as the pointer
/// stands from them. With the screens' lock held.
pub fn pointerOn(ib: *IntuitionBase, s: *const Screen) Place {
    return pointerOnDesk(ib, &ib.desk, s);
}

pub const Place = struct { x: i32, y: i32 };

/// As `pointerOn`, counted on `desk` - a copy (`_desk.copy`), for what
/// does not hold the screens' lock.
pub fn pointerOnDesk(ib: *IntuitionBase, desk: *const _desk.Desk, s: *const Screen) Place {
    const st = stateOf(ib);
    var x = st.disp_x;
    var y = st.disp_y;
    if (desk.count != 0) {
        const here = desk.places[_desk.placeOf(desk, st.disp_board) orelse 0].board;
        if (here) |board| {
            if (board != s.display.board) {
                if (_desk.between(desk, board, s.display.board)) |offset| {
                    x += offset.x;
                    y += offset.y;
                }
            }
        }
    }
    const at = _kscreen.placeOn(s, x, y);
    return .{ .x = at.x, .y = at.y };
}

/// Whether the pointer holds something of a screen's with a button: a
/// window of it dragged or sized or asked whether it may be, a border
/// gadget of one pressed, its bar or its depth gadget. Each is worked out
/// on the screen where it started. A gadget of a window's own being fed
/// input works in the window's room, and holds nothing. With the screens'
/// lock held.
pub fn holding(ib: *IntuitionBase, s: *const Screen) bool {
    const st = stateOf(ib);
    return switch (st.mode) {
        .none, .inside, .active => false,
        .screen_drag, .screen_depth, .bar => st.screen == s,
        .gadget, .drag, .size, .verify, .sys_gadget => if (st.window) |w| w.screen == s else false,
    };
}

/// A screen gone: nothing is left pointing at it.
pub fn forgetScreen(ib: *IntuitionBase, s: *Screen) void {
    const st = stateOf(ib);
    if (st.on == s) st.on = null;
    if (st.screen == s) {
        st.screen = null;
        if (st.mode == .screen_drag or st.mode == .screen_depth or st.mode == .bar) st.mode = .none;
    }
}

/// The window whose visible part is at (x, y) on its screen, or null for
/// the title bar, the ground or nothing.
/// The window a layer belongs to, if any: either of a GimmeZeroZero
/// window's two layers - a point inside its border is in the inner one -
/// and a requester's are the window's too.
const windowOfLayer = _window.windowOfLayer;

/// The wheel turned: to the gadget under the pointer in the window under
/// it, active or not (`GM_WHEEL`), and when none takes it to that window's
/// program (`IDCMP_MOUSEWHEEL`). Shift turns a wheel of one direction
/// across. A window behind a requester, and a panel something put over
/// the windows, take nothing.
fn wheel(ib: *IntuitionBase, e: *const InputEvent) void {
    const st = stateOf(ib);
    const s = screenAt(ib) orelse return;
    if (overPanel(ib, s, st.x, st.y)) return;
    const w = windowAt(ib, s, st.x, st.y) orelse return;
    if (w.first_request != null) return;
    const shifted = e.qualifier & (ie.IEQUALIFIER_LSHIFT | ie.IEQUALIFIER_RSHIFT) != 0 and e.x == 0;
    const across = if (shifted) e.y else e.x;
    const down = if (shifted) 0 else e.y;
    if (across == 0 and down == 0) return;
    if (_gadget.wheelAt(ib, w, st.x - w.left, st.y - w.top, across, down, e.qualifier)) return;
    if (w.idcmp & wn.IDCMP_MOUSEWHEEL != 0) _window.send(ib, w, wn.IDCMP_MOUSEWHEEL, wn.wheelCode(across, down));
}

/// The frontmost window at (x, y) on `s`, if a window is there.
pub fn windowAt(ib: *IntuitionBase, s: *Screen, x: i32, y: i32) ?*Window {
    const layer = ib.layers_base.WhichLayer(s.layer_info, x, y) orelse return null;
    const w = windowOfLayer(s, layer) orelse return null;
    // A window put away is away from the moment it is asked for, and
    // nothing of the input reaches it - not even while its picture is
    // still fading out on a composed screen.
    if (w.more_flags & _window.WMF_HIDDEN != 0) return null;
    return w;
}

/// Whether the point is over a layer no window owns: a panel something
/// put on the screen over the windows. Only what is driving the display
/// at that moment makes one - a menu session, which takes every event
/// while it lasts, or the gadget that has the input, which pops a list up
/// over its window - so a press there belongs to that, not to whatever
/// window lies under it.
fn overPanel(ib: *IntuitionBase, s: *Screen, x: i32, y: i32) bool {
    const layer = ib.layers_base.WhichLayer(s.layer_info, x, y) orelse return false;
    return windowOfLayer(s, layer) == null;
}

// --- the work for one event ------------------------------------------------------------

/// One event, on intuition's task (or a host test).
pub fn handle(ib: *IntuitionBase, e: *const InputEvent) void {
    const st = stateOf(ib);
    _window.lock(ib);
    defer _window.unlock(ib);
    // The keys and buttons held are what the keyboard and the pointer
    // say. An event a program or a device writes of something else - a
    // character typed by no key, a disk put in, a device plugged - says
    // nothing of them, and leaves the ones held as they are.
    switch (e.class) {
        ie.IECLASS_CHARACTER, ie.IECLASS_DISKINSERTED, ie.IECLASS_DISKREMOVED, ie.IECLASS_USB, ie.IECLASS_NEWPREFS, ie.IECLASS_EVENT, ie.IECLASS_NULL => {},
        else => st.qualifier = e.qualifier,
    }
    st.time = e.time;
    if (e.class == ie.IECLASS_NEWPOINTERPOS) {
        st.disp_x = e.x;
        st.disp_y = e.y;
        // The handler names the board of every position it passes on.
        if (e.address) |board| st.disp_board = @ptrCast(@alignCast(board));
        locate(ib);
        pointer.followed(ib);
    }
    if (e.class == ie.IECLASS_TIMER) {
        pointer.tick(ib);
        paceTick(ib);
        menus.barTick(ib);
    }
    // An alert up takes everything.
    if (ib.alert.active) return @import("../misc/_misc.zig").alertInput(ib, e);
    // A menu session takes everything while it lasts, and so does a
    // window being asked whether it may be sized.
    verify.poll(ib);
    if (menus.busy(ib)) {
        menus.handle(ib, e);
        return;
    }
    if (e.class == ie.IECLASS_RAWKEY and screenKey(ib, e)) return;
    if (side(ib, e)) return;
    if (st.mode == .verify) return sizeVerifying(ib, e);
    // The wheel goes to whatever is under the pointer, whether a gadget
    // has the input or not; while a window or a screen is being dragged
    // or sized it is passed over.
    if (e.class == ie.IECLASS_RAWMOUSE and e.code == ie.IECODE_WHEEL) {
        switch (st.mode) {
            .drag, .size, .screen_drag, .screen_depth, .bar => {},
            else => wheel(ib, e),
        }
        return;
    }
    // A gadget with the input gets everything until it is done; a tick
    // still reaches the window as well.
    if (st.mode == .active) {
        switch (e.class) {
            ie.IECLASS_NEWPOINTERPOS, ie.IECLASS_RAWKEY, ie.IECLASS_CHARACTER, ie.IECLASS_TIMER => {},
            else => return,
        }
        // A press somewhere else takes the gadget's hold away from it. A
        // gadget that ends only on a release - a line of text waits for
        // one over itself - would otherwise keep every event there is
        // after a press in another window, and nothing could take it back.
        if (e.class == ie.IECLASS_NEWPOINTERPOS and e.code == ie.IECODE_LBUTTON) {
            const on_screen = screenAt(ib);
            const panel = if (on_screen) |s| overPanel(ib, s, st.x, st.y) else false;
            const here = if (on_screen) |s| windowAt(ib, s, st.x, st.y) else null;
            if (!panel and here != st.window) {
                const from = st.window;
                const left = if (st.active) |o| _gadget.innermost(ib, o) else null;
                abort(ib);
                st.window = null;
                st.mode = .none;
                handleFree(ib, e);
                // The press made another window the active one: the
                // gadget is the one this window was left with, as if the
                // window had gone inactive under it.
                if (from) |w| {
                    if (ib.active_window != w) w.input_left = left;
                }
                return;
            }
        }
        followMouse(ib, e);
        const reuse = feed(ib, e);
        if (e.class == ie.IECLASS_TIMER) {
            if (ib.active_window) |w| _window.tick(ib, w);
        }
        if (!reuse) {
            // A gadget that has the input with no button held - a line
            // of text being typed into - holds nothing the pointer does:
            // what is under the pointer is hovered and shows its pointer,
            // as with no gadget active (since 1.129). Before, the pointer
            // a field answered as it was pressed stayed wherever the
            // pointer went.
            if (unheld(e) and (st.mode == .active or st.mode == .none)) hover(ib);
            return;
        }
    }
    handleFree(ib, e);
}

/// A move of the pointer with no button held, or a button let go.
fn unheld(e: *const InputEvent) bool {
    if (e.class != ie.IECLASS_NEWPOINTERPOS) return false;
    if (e.code == ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX) return true;
    return e.code == ie.IECODE_NOBUTTON and e.qualifier & held_buttons == 0;
}

/// What `tellAll` carries to each window.
const Telling = struct {
    ib: *IntuitionBase,
    class: u32,
    code: u32 = 0,

    fn one(t: *Telling, w: *_window.Window) void {
        _window.send(t.ib, w, t.class, t.code);
    }
};

/// One class of message to every open window that listens for it.
pub fn tellAll(ib: *IntuitionBase, class: u32) void {
    tellAllCode(ib, class, 0);
}

/// One class of message, with its code, to every open window that
/// listens for it.
fn tellAllCode(ib: *IntuitionBase, class: u32, code: u32) void {
    var telling = Telling{ .ib = ib, .class = class, .code = code };
    _window.eachWindow(ib, &telling, Telling.one);
}

/// An event with no gadget holding the input.
fn handleFree(ib: *IntuitionBase, e: *const InputEvent) void {
    switch (e.class) {
        ie.IECLASS_NEWPOINTERPOS => {
            if (e.code == ie.IECODE_LBUTTON) {
                press(ib, e);
            } else if (e.code == ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX) {
                release(ib);
                if (stateOf(ib).mode == .none) hover(ib);
            } else if (e.code == ie.IECODE_NOBUTTON) {
                moved(ib, false);
            } else {
                otherButton(ib, e);
            }
        },
        ie.IECLASS_RAWKEY => if (ib.active_window) |w| key(ib, w, e),
        ie.IECLASS_CHARACTER => if (ib.active_window) |w| typedCharacter(ib, w, e),
        // News about the machine rather than about a window: every
        // window that asked hears it, whichever screen it is on and
        // whether or not it is the active one.
        ie.IECLASS_DISKINSERTED => tellAll(ib, wn.IDCMP_DISKINSERTED),
        ie.IECLASS_DISKREMOVED => tellAll(ib, wn.IDCMP_DISKREMOVED),
        ie.IECLASS_NEWPREFS => tellAll(ib, wn.IDCMP_NEWPREFS),
        ie.IECLASS_USB => tellAllCode(ib, wn.IDCMP_USBCHANGE, e.subclass),
        ie.IECLASS_TIMER => if (ib.active_window) |w| {
            _window.tick(ib, w);
            helpTick(ib, w);
        },
        else => {},
    }
}

/// One event to the gadget that has the input; true when it is done with
/// it and the event is to be handled as though it had never been active.
fn feed(ib: *IntuitionBase, e: *const InputEvent) bool {
    const st = stateOf(ib);
    const o = st.active orelse return false;
    const w = st.window orelse return false;
    const b = _gadget.box(ib, w, o);
    var gi = _gadget.infoFor(ib, w, o);
    const at = _gadget.toDomainFor(ib, w, o, st.x - w.left, st.y - w.top);
    var termination: i32 = 0;
    var msg = gc.GpInput{
        .method_id = gc.GM_HANDLEINPUT,
        .gadget_info = &gi,
        .event = e,
        .termination = &termination,
        .mouse = .{ .x = at.x - b.left, .y = at.y - b.top },
    };
    const result = ib.iface().SendMessage(o, @ptrCast(&msg));
    if (result == gc.GMR_MEACTIVE) return false;
    // Where Tab goes on from: the gadget that had the keys, which is a
    // member when `o` is a group - asked before the group is told it is
    // done, which is when it forgets.
    const from = _gadget.innermost(ib, o);
    finish(ib, w, o, result, termination);

    // Tab out of it: the keyboard goes to the next gadget of the window
    // that takes it, without the pointer being anywhere near.
    const tab = result & (gc.GMR_NEXTACTIVE | gc.GMR_PREVACTIVE);
    if (tab != 0) {
        if (_gadget.tabFrom(ib, w, from, tab & gc.GMR_PREVACTIVE != 0)) |o2| {
            activateGadget(ib, w, o2);
        }
        return false;
    }
    return result & gc.GMR_REUSE != 0;
}

// --- a press beside the input ----------------------------------------------------

/// A side gadget told an input method, as `pressGadget` and `feed` tell an
/// active one.
fn sideInput(ib: *IntuitionBase, w: *Window, o: *Object, method: u32, e: *const InputEvent, termination: *i32) usize {
    const st = stateOf(ib);
    const b = _gadget.box(ib, w, o);
    var gi = _gadget.infoFor(ib, w, o);
    const at = _gadget.toDomainFor(ib, w, o, st.x - w.left, st.y - w.top);
    var msg = gc.GpInput{
        .method_id = method,
        .gadget_info = &gi,
        .event = e,
        .termination = termination,
        .mouse = .{ .x = at.x - b.left, .y = at.y - b.top },
    };
    return ib.iface().SendMessage(o, @ptrCast(&msg));
}

/// A side gadget done: told so, and its program told what it did.
fn sideDone(ib: *IntuitionBase, w: *Window, o: *Object, result: usize, termination: i32) void {
    const st = stateOf(ib);
    st.side = null;
    st.side_window = null;
    const up = _gadget.reporter(ib, o, gadgetclass.GACT_RELVERIFY);
    var gi = _gadget.infoFor(ib, w, o);
    var msg = gc.GpGoInactive{ .gadget_info = &gi, .abort = 0 };
    _ = ib.iface().SendMessage(o, @ptrCast(&msg));
    if (result & gc.GMR_VERIFY != 0) {
        if (up) |reported| _ = _window.sendWith(ib, w, wn.IDCMP_GADGETUP, @bitCast(termination), reported);
    }
}

/// A press on a window that never takes the activation (`WA_NoActivate`):
/// its gadget is pressed beside whatever has the input - the active window
/// stays active, a field being typed into keeps the keys - and has the
/// pointer's moves, its release and input.device's ticks until it is
/// done. True when the event was the side's alone.
fn side(ib: *IntuitionBase, e: *const InputEvent) bool {
    const st = stateOf(ib);
    if (st.side) |o| {
        if (e.class != ie.IECLASS_NEWPOINTERPOS and e.class != ie.IECLASS_TIMER) return false;
        var termination: i32 = 0;
        const result = sideInput(ib, st.side_window.?, o, gc.GM_HANDLEINPUT, e, &termination);
        if (result != gc.GMR_MEACTIVE) sideDone(ib, st.side_window.?, o, result, termination);
        // A tick goes on to the rest as well.
        return e.class == ie.IECLASS_NEWPOINTERPOS;
    }
    if (e.class != ie.IECLASS_NEWPOINTERPOS) return false;
    // The release of a press the side gadget was done with at once.
    if (e.code == ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX and st.side_release != 0) {
        st.side_release = 0;
        return true;
    }
    if (e.code != ie.IECODE_LBUTTON) return false;
    const s = screenAt(ib) orelse return false;
    if (overPanel(ib, s, st.x, st.y)) return false;
    const w = windowAt(ib, s, st.x, st.y) orelse return false;
    if (w.flags & _window.WF_NOACTIVATE == 0) return false;
    switch (_gadget.hit(ib, w, st.x - w.left, st.y - w.top)) {
        .gadget => |o| {
            var termination: i32 = 0;
            const result = sideInput(ib, w, o, gc.GM_GOACTIVE, e, &termination);
            if (result == gc.GMR_MEACTIVE) {
                st.side = o;
                st.side_window = w;
            } else {
                st.side_window = w;
                sideDone(ib, w, o, result, termination);
                st.side_release = 1;
            }
        },
        else => st.side_release = 1,
    }
    return true;
}

/// A gadget given the input with no press behind it - Tab arriving at it,
/// or a program asking. The event a press would have carried is null,
/// which is how a class tells the two apart.
fn activateGadget(ib: *IntuitionBase, w: *Window, o: *Object) void {
    const st = stateOf(ib);
    var gi = _gadget.infoFor(ib, w, o);
    var termination: i32 = 0;
    var msg = gc.GpInput{
        .method_id = gc.GM_GOACTIVE,
        .gadget_info = &gi,
        .event = null,
        .termination = &termination,
        .mouse = .{ .x = 0, .y = 0 },
    };
    // Marked before it is told, so that it draws itself focused.
    focus(ib, o);
    const result = ib.iface().SendMessage(o, @ptrCast(&msg));
    if (result == gc.GMR_MEACTIVE) {
        st.mode = .active;
        st.active = o;
        st.window = w;
        return;
    }
    finish(ib, w, o, result, termination);
}

/// ActivateGadget's work: the gadget given the input if nothing is in the
/// way - its window active, nothing held, no menu session, the gadget on
/// that window and enabled, in `requester` and that the one in front - and
/// true when it took it.
pub fn activateFor(ib: *IntuitionBase, w: *Window, o: *Object, requester: ?*sdk.intuition.Requester) bool {
    const st = stateOf(ib);
    if (ib.active_window != w or st.mode != .none or menus.busy(ib)) return false;
    const g = gadgetclass.gadgetOf(ib, o);
    if (g.window != w or g.flags & gadgetclass.GFLG_DISABLED != 0) return false;
    if (g.requester != requester or g.requester != w.first_request) return false;
    activateGadget(ib, w, o);
    return st.mode == .active and st.active == o;
}

/// A gadget done: told so, and the program told what it did.
fn finish(ib: *IntuitionBase, w: *Window, o: *Object, result: usize, termination: i32) void {
    const st = stateOf(ib);
    st.active = null;
    focus(ib, null);
    st.mode = .none;
    st.window = null;
    // Who it was, asked before it is told it is done: a group forgets
    // which of its members had the input then.
    const up = _gadget.reporter(ib, o, gadgetclass.GACT_RELVERIFY);
    const ends = _gadget.reporter(ib, o, gadgetclass.GACT_ENDGADGET) != null;
    var gi = _gadget.infoFor(ib, w, o);
    var msg = gc.GpGoInactive{ .gadget_info = &gi, .abort = 0 };
    _ = ib.iface().SendMessage(o, @ptrCast(&msg));
    if (result & gc.GMR_VERIFY != 0) {
        if (up) |reported| _ = _window.sendWith(ib, w, wn.IDCMP_GADGETUP, @bitCast(termination), reported);
    }
    // An end gadget used the way that counts takes its requester down, and
    // in a popup every gadget is one.
    if (result & gc.GMR_VERIFY != 0) {
        if (gadgetclass.gadgetOf(ib, o).requester) |req| {
            if (req.flags & rq.POPUPREQ != 0) {
                _requester.takeUsed(ib, w, req);
            } else if (ends) {
                ib.iface().EndRequest(req, @ptrCast(w));
            }
        }
    }
}

/// The active window's popup taken down, when it has one in front - a
/// press beside it, the menu button, Escape - and true when it had.
fn dismissPopup(ib: *IntuitionBase) bool {
    const w = ib.active_window orelse return false;
    const req = _requester.popupOf(w) orelse return false;
    _ = _requester.take(ib, w, req, true, gc.POPDOWN_DISMISSED);
    return true;
}

/// Whether the pointer is on the active window's popup.
fn onPopup(ib: *IntuitionBase) bool {
    const st = stateOf(ib);
    const w = ib.active_window orelse return false;
    const req = _requester.popupOf(w) orelse return false;
    const layer = req.layer orelse return false;
    if (screenAt(ib) != w.screen) return false;
    return ib.layers_base.WhichLayer(w.screen.layer_info, st.x, st.y) == layer;
}

/// The raw key Escape is.
const raw_escape = 0x45;

/// The character with the left command key that sends the front screen
/// to the back - with Shift, to the next monitor.
const front_to_back = 'M';
/// The character with the left command key that brings the Workbench
/// screen to the front.
const workbench_to_front = 'N';

/// M or N with the left command key, by the character the key makes
/// without the command keys: M sends the front screen of the display the
/// pointer is on to the back - with Shift to the next monitor
/// (`sendOn`) - N brings the Workbench screen to the front. Both keys
/// are taken, the release as well; a repeat, or a press while a screen
/// or a window is held by the pointer, does nothing. True when the event
/// was one of the two.
fn screenKey(ib: *IntuitionBase, e: *const InputEvent) bool {
    if (e.qualifier & ie.IEQUALIFIER_LCOMMAND == 0) return false;
    const kb = ib.keymap_base orelse return false;
    var plain = e.*;
    plain.code &= ~ie.IECODE_UP_PREFIX;
    plain.qualifier &= ~(ie.IEQUALIFIER_RCOMMAND | ie.IEQUALIFIER_LCOMMAND | ie.IEQUALIFIER_REPEAT);
    var text: [8]u8 = undefined;
    const typed = sdk.keymap.character(&text, kb.MapRawKey(&plain, &text, text.len, null)) orelse return false;
    const character = ib.utility_base.ToUpper(typed);
    if (character != front_to_back and character != workbench_to_front) return false;
    if (e.code & ie.IECODE_UP_PREFIX != 0 or e.qualifier & ie.IEQUALIFIER_REPEAT != 0) return true;
    switch (stateOf(ib).mode) {
        .none, .active => {},
        else => return true,
    }
    const screens = sdk.intuition.screens;
    if (character == front_to_back) {
        const on = screenAt(ib) orelse return true;
        const front = _kscreen.frontOn(ib, on.display) orelse return true;
        if (e.qualifier & (ie.IEQUALIFIER_LSHIFT | ie.IEQUALIFIER_RSHIFT) != 0) {
            sendOn(ib, front);
        } else {
            ib.iface().ScreenDepth(@ptrCast(front), screens.SDEPTH_TOBACK);
        }
    } else {
        const workbench = _kscreen.findPublic(ib, screens.WBENCHNAME) orelse return true;
        ib.iface().ScreenDepth(@ptrCast(workbench), screens.SDEPTH_TOFRONT);
    }
    return true;
}

/// The front screen of the pointer's display sent to the next display
/// that has a monitor, in the order rtg.library lists the boards and on
/// from the first after the last - made again in that display's size, in
/// front there (`_move.move`). A display it cannot go to - another pixel
/// format, no room - is passed over. The pointer goes with it, as far
/// across and down the screen as it was: the work goes on there, and the
/// key pressed again sends the same screen on.
fn sendOn(ib: *IntuitionBase, s: *Screen) void {
    const rb = ib.rtg_base orelse return;
    const from = s.display.board;
    const was = pointerOn(ib, s);
    const old_width = s.width;
    const old_height = s.height;
    const first = rb.NextBoard(from) orelse rb.NextBoard(null) orelse return;
    var board = first;
    while (board != from) {
        if (board.info.flags & rtg.boards.RTGBF_NO_DISPLAY == 0 and _move.move(ib, s, board)) {
            const x = @divTrunc(@as(i64, @min(@max(was.x, 0), old_width - 1)) * s.width, @max(old_width, 1));
            const y = @divTrunc(@as(i64, @min(@max(was.y, 0), old_height - 1)) * s.height, @max(old_height, 1));
            pointerTo(ib, board, @intCast(x), @intCast(y));
            return;
        }
        board = rb.NextBoard(board) orelse rb.NextBoard(null) orelse return;
        if (board == first) return;
    }
}

/// A press on a gadget of the window's own: it goes active if it will.
fn pressGadget(ib: *IntuitionBase, w: *Window, o: *Object, e: *const InputEvent) void {
    const st = stateOf(ib);
    const b = _gadget.box(ib, w, o);
    var gi = _gadget.infoFor(ib, w, o);
    const at = _gadget.toDomainFor(ib, w, o, st.x - w.left, st.y - w.top);
    var termination: i32 = 0;
    var msg = gc.GpInput{
        .method_id = gc.GM_GOACTIVE,
        .gadget_info = &gi,
        .event = e,
        .termination = &termination,
        .mouse = .{ .x = at.x - b.left, .y = at.y - b.top },
    };
    // The hit test that found it has already said which member of a
    // group is under the press.
    if (_gadget.reporter(ib, o, gadgetclass.GACT_IMMEDIATE)) |reported| {
        _ = _window.sendWith(ib, w, wn.IDCMP_GADGETDOWN, 0, reported);
    }
    focus(ib, _gadget.innermost(ib, o));
    const result = ib.iface().SendMessage(o, @ptrCast(&msg));
    if (result == gc.GMR_MEACTIVE) {
        st.mode = .active;
        st.active = o;
        st.window = w;
        return;
    }
    finish(ib, w, o, result, termination);
}

/// A key to the active window: IDCMP_VANILLAKEY when it listens for that
/// and the key makes one character through the default keymap, its code
/// point in `code`; IDCMP_RAWKEY otherwise.
fn key(ib: *IntuitionBase, w: *Window, e: *const InputEvent) void {
    // Escape takes a popup down. A requester up takes the keys from the
    // window - its shortcuts too - unless it is a noisy one, which passes
    // them on.
    if (e.code == raw_escape and dismissPopup(ib)) return;
    if (w.first_request) |req| {
        if (req.flags & rq.NOISYREQ == 0) return;
    } else if (menus.shortcut(ib, w, e)) return;
    if (w.idcmp & wn.IDCMP_VANILLAKEY != 0) {
        if (ib.keymap_base) |kb| {
            var text: [8]u8 = undefined;
            if (sdk.keymap.character(&text, kb.MapRawKey(e, &text, text.len, null))) |typed| {
                _window.send(ib, w, wn.IDCMP_VANILLAKEY, typed);
                return;
            }
        }
    }
    _window.send(ib, w, wn.IDCMP_RAWKEY, e.code);
}

/// A character typed by no key, to the active window: IDCMP_VANILLAKEY
/// with its code point when the window listens for that. A window that
/// hears raw keys only is not told: no key made it. A requester up takes
/// it from the window as it takes the keys, unless it is a noisy one.
fn typedCharacter(ib: *IntuitionBase, w: *Window, e: *const InputEvent) void {
    const typed = ie.character(e) orelse return;
    if (w.first_request) |req| {
        if (req.flags & rq.NOISYREQ == 0) return;
    }
    if (w.idcmp & wn.IDCMP_VANILLAKEY != 0) _window.send(ib, w, wn.IDCMP_VANILLAKEY, typed);
}

fn press(ib: *IntuitionBase, e: *const InputEvent) void {
    const st = stateOf(ib);
    st.finger = @intFromBool(e.subclass == ie.IESUBCLASS_FINGER);
    st.slop = st.finger;
    st.press_disp_x = st.disp_x;
    st.press_disp_y = st.disp_y;
    // A press anywhere but on the active window's popup takes the popup
    // down, and that is all it does.
    if (!onPopup(ib) and dismissPopup(ib)) return;
    const s = screenAt(ib) orelse return;
    // The screen's depth gadget, where no window covers it: pressed until
    // the button goes up.
    if (_kscreen.onDepthGadget(ib, s, st.x, st.y)) {
        st.mode = .screen_depth;
        st.screen = s;
        st.over = 1;
        _kscreen.drawDepth(ib, s, true);
        return;
    }
    // The active window's menu titles in its bar (`WA_MenuBar`): a press
    // on one opens its menus.
    if (_kscreen.onBar(ib, s, st.x, st.y) and menus.pressBar(ib, s)) return;
    // Its bar, where no window covers it: the screen dragged down its
    // display, or back up, while the button is held. A finger there may
    // be a tap instead, which opens the menus: a bar that cannot be
    // dragged still waits for the finger to lift.
    if (_kscreen.onBar(ib, s, st.x, st.y)) {
        const can_drag = s.draggable and !s.exclusive;
        if (can_drag or st.finger != 0) {
            st.mode = if (can_drag) .screen_drag else .bar;
            st.screen = s;
            st.grab_y = st.disp_y;
            st.box_top = s.top;
            return;
        }
    }
    const w = windowAt(ib, s, st.x, st.y) orelse return;
    if (ib.active_window != w) ib.iface().ActivateWindow(@ptrCast(w));
    const part = partAt(w, st.x - w.left, st.y - w.top);
    // A requester up in it: its gadgets, and the window's drag bar, depth,
    // zoom, hide and size gadgets, are all a press may reach - the
    // furniture that moves the window about, which the requester goes
    // with.
    if (w.first_request) |req| switch (part) {
        .drag, .depth, .zoom, .hide, .size => {},
        else => return pressRequester(ib, w, req, part, e),
    };
    // The window's own gadgets are asked first, the drag bar's row
    // included - a gadget put in the top border is meant to be pressed
    // there, and dragging the window is what is left when none is. The
    // close, depth and size gadgets keep their corners: they are not on
    // this list, so nothing here can be asked in their place.
    if (w.first_request == null and (part == .inside or part == .border or part == .drag)) {
        switch (_gadget.hit(ib, w, st.x - w.left, st.y - w.top)) {
            .gadget => |o| {
                if (sysPartOf(ib, o)) |stands_for| return pressSysGadget(ib, w, o, stands_for);
                pressGadget(ib, w, o, e);
                return;
            },
            // A disabled gadget is still the thing that was pressed: the
            // press stops here rather than dragging the window about.
            .disabled => return,
            .none => {},
        }
    }
    st.window = w;
    st.part = part;
    st.grab_x = st.x;
    st.grab_y = st.y;
    st.box_left = w.left;
    st.box_top = w.top;
    st.box_width = w.width;
    st.box_height = w.height;
    switch (part) {
        .close, .depth, .zoom, .hide => {
            st.mode = .gadget;
            st.over = 1;
            _window.drawGadget(ib, w, gadgetOf(part), true);
        },
        .size => {
            st.over = 1;
            _window.drawGadget(ib, w, .size, true);
            // A window that asked is asked first; its reply lets the
            // sizing begin.
            sizeBegins(ib);
            if (w.idcmp & wn.IDCMP_SIZEVERIFY != 0) {
                st.mode = .verify;
                return verify.start(ib, w, wn.IDCMP_SIZEVERIFY, 0, .size);
            }
            st.mode = .size;
        },
        .drag => st.mode = .drag,
        .inside => {
            st.mode = .inside;
            _window.send(ib, w, wn.IDCMP_MOUSEBUTTONS, wn.SELECTDOWN);
        },
        .border, .none => st.mode = .none,
    }
}

/// A press on a window with a requester up, not on a border gadget that
/// still works: to a gadget of the requester in front when it is on one,
/// and otherwise to the window only when that requester is a noisy one.
fn pressRequester(ib: *IntuitionBase, w: *Window, req: *sdk.intuition.Requester, part: Part, e: *const InputEvent) void {
    const st = stateOf(ib);
    const layer = ib.layers_base.WhichLayer(w.screen.layer_info, st.x, st.y);
    if (req.layer != null and layer == req.layer) {
        switch (_gadget.hitList(ib, w, req.gadgets, st.x - w.left, st.y - w.top)) {
            .gadget => |o| return pressGadget(ib, w, o, e),
            .disabled => return,
            .none => {},
        }
    }
    if (req.flags & rq.NOISYREQ == 0 or part == .none) return;
    st.window = w;
    st.part = part;
    st.mode = .inside;
    _window.send(ib, w, wn.IDCMP_MOUSEBUTTONS, wn.SELECTDOWN);
}

fn gadgetOf(part: Part) _window.Gadget {
    return switch (part) {
        .close => .close,
        .depth => .depth,
        .zoom => .zoom,
        .hide => .hide,
        else => .size,
    };
}

/// The pointer moved, or - `last` - a button let go where it is now.
fn moved(ib: *IntuitionBase, last: bool) void {
    const st = stateOf(ib);
    // A finger moves what it pressed only once it has gone past its
    // wobble; from then on it follows from where it came down.
    if (st.slop != 0) switch (st.mode) {
        .drag, .size, .screen_drag, .bar => {
            if (@abs(st.disp_x - st.press_disp_x) <= TOUCH_SLOP and @abs(st.disp_y - st.press_disp_y) <= TOUCH_SLOP) return;
            st.slop = 0;
        },
        else => {},
    };
    switch (st.mode) {
        // A step of the drag or the sizing is owed, and taken from the
        // input task's loop when its time has come (`pace`); the last one
        // at once.
        .drag => if (pacing(ib) and !last) {
            st.step_owed = 1;
        } else dragStep(ib),
        .size => if (pacing(ib) and !last) {
            st.step_owed = 1;
        } else sizeStep(ib),
        .screen_drag => if (st.screen) |s| {
            // Taken past an edge of its display onto another: the screen
            // goes there, in front, made again in that display's size,
            // and the drag goes on there. One that cannot go - another
            // pixel format, no room - stays, and the drag ends.
            if (st.disp_board) |board| {
                if (board != s.display.board and !_move.move(ib, s, board)) {
                    st.mode = .none;
                    st.screen = null;
                    return;
                }
            }
            _kscreen.moveTo(ib, s, st.box_top + st.disp_y - st.grab_y);
        },
        .screen_depth => if (st.screen) |s| {
            const over: u8 = @intFromBool(_kscreen.onDepthGadget(ib, s, st.x, st.y));
            if (over != st.over) {
                st.over = over;
                _kscreen.drawDepth(ib, s, over != 0);
            }
        },
        .gadget => if (st.window) |w| {
            // Pressed while the pointer is over it, as it would be let go.
            const over: u8 = @intFromBool(partAt(w, st.x - w.left, st.y - w.top) == st.part);
            if (over != st.over) {
                st.over = over;
                _window.drawGadget(ib, w, gadgetOf(st.part), over != 0);
            }
        },
        // A move with nothing held goes only to a window that asked to hear
        // the pointer over it. Without that a window listening for the class
        // at all would be told about every move anywhere on the screen.
        else => {
            if (st.mode == .none) hover(ib);
            if (ib.active_window) |w| {
                if (w.flags & _window.WF_REPORTMOUSE != 0) _window.send(ib, w, wn.IDCMP_MOUSEMOVE, 0);
            }
        },
    }
}

// --- a drag and a sizing, a step at a time --------------------------------------
//
// The user sizes a window faster than most programs draw it. Each step of
// the sizing tells the program IDCMP_NEWSIZE; a step taken before the
// program has drawn the last one leaves it drawing a size the window no
// longer has, and the two chase each other with the window flickering in
// between. So while the input task sizes a window, the pointer's moves
// only say that a step is owed, and the task's loop takes it when two
// things are true: the program has replied the last step's IDCMP_NEWSIZE
// - a windowclass window's when its program asks for the next message -
// or had `size_answer_ticks` to, and a frame has passed since the last
// step began. The pointer's place is read when the step is taken, so the
// moves in between cost nothing. A program that does not listen for the
// class is not waited for, and letting go of the size gadget takes the
// last step at once.
//
// A drag is paced the same way, with no answer to wait for. Each step has
// layers carry the window and fill what it uncovers, holding every layer
// of the screen, and the pointer moves far more often than the display
// shows a picture: a step for every move only shows the window at places
// nobody sees, and holds the screen's drawing up meanwhile. A frame apart,
// the window moves as often as the glass can show it.
//
// Only the input task's loop paces: a host test drives `handle` directly
// and every move drags or sizes the window at once.

/// Whether the steps of a drag or a sizing are paced: the input task runs,
/// with a port of its own for the answers.
fn pacing(ib: *IntuitionBase) bool {
    const st = stateOf(ib);
    return st.started == 1 and st.size_port.flags == exec.PA_SIGNAL;
}

/// A sizing begins, or the window being sized is gone: nothing owed, no
/// answer awaited, and so nothing gathered.
fn sizeBegins(ib: *IntuitionBase) void {
    const st = stateOf(ib);
    st.step_owed = 0;
    st.size_message = null;
    endGather(ib);
}

/// One step of a drag: the window to where the pointer has carried it.
fn dragStep(ib: *IntuitionBase) void {
    const st = stateOf(ib);
    const w = st.window orelse return;
    st.step_owed = 0;
    ib.iface().ChangeWindowBox(
        @ptrCast(w),
        st.box_left + st.x - st.grab_x,
        st.box_top + st.y - st.grab_y,
        w.width,
        w.height,
    );
}

/// One step of a sizing: the window to the size the pointer gives it.
/// Through SizeWindow, which keeps the window where it is: dragged past the
/// screen's edge, it stops growing there.
fn sizeStep(ib: *IntuitionBase) void {
    const st = stateOf(ib);
    const w = st.window orelse return;
    st.step_owed = 0;
    ib.iface().SizeWindow(
        @ptrCast(w),
        st.box_width + st.x - st.grab_x - w.width,
        st.box_height + st.y - st.grab_y - w.height,
    );
}

/// IDCMP_NEWSIZE to a window that has been sized. A step of the input
/// task's sizing sends it with the reply coming back to the task's own
/// port, and the next step waits for it; any other size sends it as every
/// message is sent.
pub fn sendNewSize(ib: *IntuitionBase, w: *Window) void {
    const st = stateOf(ib);
    if (!isStep(ib, w)) return _window.send(ib, w, wn.IDCMP_NEWSIZE, 0);
    const message = _window.post(ib, w, wn.IDCMP_NEWSIZE, 0, null, st.qualifier, &st.size_port) orelse return;
    st.size_message = message;
    st.size_ticks = size_answer_ticks;
}

/// Whether `w` is sized by a step of the input task's sizing, and this is
/// the task: the step's IDCMP_NEWSIZE is waited for.
fn isStep(ib: *IntuitionBase, w: *Window) bool {
    const st = stateOf(ib);
    return pacing(ib) and st.mode == .size and st.window == w and ib.sys_base.FindTask(null) == &st.task;
}

/// A change of `w`'s box about to be made, under the screen semaphore. A
/// step of the user's sizing that sizes it is gathered from here
/// (`gatherStep`), and goes on gathering into the last step's when that
/// is still awaited; any other change hands on what a step gathered in
/// the window first.
pub fn beginChange(ib: *IntuitionBase, w: *Window, sized: bool) void {
    if (sized and isStep(ib, w)) return gatherStep(ib, w);
    letGo(ib, w);
}

/// A step of the user's sizing is about to size the window's layers: the
/// size and what is drawn in the window from here on - intuition's border
/// and gadgets, then the program's drawing for IDCMP_NEWSIZE - are
/// gathered (`BeginDraw` on its buffers, which a size keeps) and reach the
/// display in one go once the program has replied, or has had
/// `size_answer_ticks` to (`settleGather`). So the display never shows a
/// step half drawn, nor its new size before anything is drawn at it. Only
/// where the window is composed: there it draws into a buffer of its own
/// and the rest of the display goes on meanwhile. Under the screen
/// semaphore.
fn gatherStep(ib: *IntuitionBase, w: *Window) void {
    const st = stateOf(ib);
    if (st.gathered != null or !isStep(ib, w)) return;
    if (!@import("../window/_fade.zig").composed(ib, w.layer)) return;
    const gb = ib.graphics_base;
    gb.BeginDraw(w.rp);
    if (w.inner_rp) |inner| gb.BeginDraw(inner);
    st.gathered = w;
}

/// What a step gathered handed on to the display, if one has: with the
/// display's layers held, so that its end shows all of the step - where
/// the window was, and its shadow, as well as the window. Under the
/// screen semaphore.
fn endGather(ib: *IntuitionBase) void {
    const st = stateOf(ib);
    const w = st.gathered orelse return;
    st.gathered = null;
    const gb = ib.graphics_base;
    const info = w.screen.layer_info;
    ib.layers_base.LockLayers(info);
    defer ib.layers_base.UnlockLayers(info);
    if (w.inner_rp) |inner| gb.EndDraw(inner);
    gb.EndDraw(w.rp);
}

/// The step gathered handed on once no answer to it is awaited: at once
/// for a window that does not listen for IDCMP_NEWSIZE. Under the screen
/// semaphore.
pub fn settleGather(ib: *IntuitionBase) void {
    if (stateOf(ib).size_message == null) endGather(ib);
}

/// What a step gathered in `w` handed on, before anything else is done to
/// the window: a change of its box that is not a step, or a close, which
/// takes its buffer away. Under the screen semaphore.
pub fn letGo(ib: *IntuitionBase, w: *Window) void {
    if (stateOf(ib).gathered == w) endGather(ib);
}

/// A tick while an answer is awaited: silence past `size_answer_ticks` is
/// as good as an answer.
fn paceTick(ib: *IntuitionBase) void {
    const st = stateOf(ib);
    if (st.size_message == null) return;
    if (st.size_ticks == 0) {
        st.size_message = null;
        endGather(ib);
        return;
    }
    st.size_ticks -= 1;
}

/// From the input task's loop: the answers that have come back taken in,
/// and the step owed taken once a frame has passed since the last one
/// began - a sizing's once its program has answered the last, too. Only
/// the step is taken under the screen semaphore: the state it is decided
/// on is this task's own, and a window closed meanwhile is found when the
/// semaphore is held.
fn pace(ib: *IntuitionBase) void {
    const st = stateOf(ib);
    const sys = ib.sys_base;
    while (sys.GetMsg(&st.size_port)) |m| {
        if (st.size_message) |awaited| {
            if (&awaited.msg == m) st.size_message = null;
        }
        _window.freeMessage(ib, m);
    }
    // The step answered: shown as drawn - after the gadgets its program
    // queued to be drawn before it replied, which the loop drew first.
    if (st.gathered != null and st.size_message == null) {
        _window.lock(ib);
        settleGather(ib);
        _window.unlock(ib);
    }
    const stepping = st.mode == .drag or (st.mode == .size and st.size_message == null);
    if (!stepping or st.step_owed == 0) return;

    const _misc = @import("../misc/_misc.zig");
    if (_misc.now(ib)) |now| {
        const since = now -% st.step_began.toMicros();
        if (since < _misc.frame_us) _misc.wait(ib, _misc.frame_us - since);
    }
    _window.lock(ib);
    defer _window.unlock(ib);
    // The window may have closed meanwhile.
    if ((st.mode != .size and st.mode != .drag) or st.step_owed == 0) return;
    if (_misc.now(ib)) |now| st.step_began = timer.TimeVal.fromMicros(now);
    if (st.mode == .size) sizeStep(ib) else dragStep(ib);
}

// --- windows fading ------------------------------------------------------------------

/// The signal number the input task is woken with for a window's fade,
/// or null when there is no input task to fade one.
pub fn fadeSignal(ib: *IntuitionBase) ?u32 {
    const st = stateOf(ib);
    if (st.started != 1 or st.fade_mask == 0) return null;
    return st.fade_signal;
}

/// The input task woken to see to the windows fading.
pub fn wakeFades(ib: *IntuitionBase) void {
    const st = stateOf(ib);
    if (st.started == 1 and st.fade_mask != 0) ib.sys_base.Signal(&st.task, st.fade_mask);
}

// --- gadgets drawn at another task's asking ----------------------------------------

/// `o` marked to be drawn again, and the input task woken. Never waits.
pub fn queueRefresh(ib: *IntuitionBase, o: *Object) void {
    const st = stateOf(ib);
    const sys = ib.sys_base;
    sys.AcquireLock(&ib.mark_lock);
    gadgetclass.gadgetOf(ib, o).flags |= gadgetclass.GFLG_REFRESH;
    sys.ReleaseLock(&ib.mark_lock);
    if (st.started == 1 and st.refresh_mask != 0) sys.Signal(&st.task, st.refresh_mask);
}

/// What `refreshQueued` carries to each window.
const Refreshing = struct {
    ib: *IntuitionBase,

    fn window(r: *Refreshing, w: *Window) void {
        var next = w.gadgets;
        while (next) |o| : (next = gadgetclass.gadgetOf(r.ib, o).next) _gadget.visit(r.ib, o, &Owed{ .ib = r.ib, .w = w }, Owed.each);
        var req = w.first_request;
        while (req) |each| : (req = each.older) {
            var gadget = each.gadgets;
            while (gadget) |o| : (gadget = gadgetclass.gadgetOf(r.ib, o).next) _gadget.visit(r.ib, o, &Owed{ .ib = r.ib, .w = w }, Owed.each);
        }
    }
};

/// One gadget, drawn if it was marked.
const Owed = struct {
    ib: *IntuitionBase,
    w: *Window,

    fn each(owed: *const Owed, o: *Object) void {
        const g = gadgetclass.gadgetOf(owed.ib, o);
        const sys = owed.ib.sys_base;
        sys.AcquireLock(&owed.ib.mark_lock);
        const waiting = g.flags & gadgetclass.GFLG_REFRESH != 0;
        g.flags &= ~gadgetclass.GFLG_REFRESH;
        sys.ReleaseLock(&owed.ib.mark_lock);
        if (waiting) _gadget.render(owed.ib, owed.w, o, gc.GREDRAW_UPDATE);
    }
};

/// Every gadget of every window that was marked drawn again, its mark
/// taken off first so that one marked while it is drawn is drawn again.
/// On the input task; the host tests call it themselves.
pub fn refreshQueued(ib: *IntuitionBase) void {
    _window.lock(ib);
    defer _window.unlock(ib);
    var refreshing = Refreshing{ .ib = ib };
    _window.eachWindow(ib, &refreshing, Refreshing.window);
}

// --- hover and focus ----------------------------------------------------------------

/// The gadget under the pointer marked hovered, the one it left unmarked.
/// Only a mouse's pointer hovers: a finger is pressed or not there, and a
/// gadget lit where a finger last lifted would stay lit with nobody
/// pointing at it.
///
/// A move that stays inside the box of the gadget already hovered asks
/// nothing; only leaving it asks the window's gadgets which is under the
/// pointer now, which keeps the price of a move to a box test. A gadget
/// made with `GA_HoverMoves` is told of each move over it (`GM_HOVER`),
/// and the pointer it answers is shown while the pointer is over it.
fn hover(ib: *IntuitionBase) void {
    const st = stateOf(ib);
    if (@as(*volatile u8, &ib.pointer.mouse).* == 0) return;
    const s = screenAt(ib) orelse return unhover(ib);
    if (overPanel(ib, s, st.x, st.y)) return unhover(ib);
    const w = windowAt(ib, s, st.x, st.y) orelse return unhover(ib);
    const x = st.x - w.left;
    const y = st.y - w.top;
    if (st.hovered) |o| {
        if (st.hover_window == w and inBox(ib, w, o, x, y)) return hoverMove(ib, w, o, x, y);
    }
    const found = gadgetUnder(ib, w, x, y) orelse return unhover(ib);
    if (found == st.hovered) return hoverMove(ib, w, found, x, y);
    unhover(ib);
    st.hovered = found;
    st.hover_window = w;
    marked(ib, w, found, gadgetclass.GFLG_HOVERED, true);
    hoverMove(ib, w, found, x, y);
}

/// The pointer at (`x`, `y`) in the window over the gadget hovered:
/// `GM_HOVER` to it where it was made with `GA_HoverMoves`, and the
/// pointer it answers shown.
fn hoverMove(ib: *IntuitionBase, w: *Window, o: *Object, x: i32, y: i32) void {
    const st = stateOf(ib);
    const g = gadgetclass.gadgetOf(ib, o);
    if (g.flags & gc.GFLG_HOVERMOVES == 0) return pointer.hovered(ib, 0);
    var gi = _gadget.infoFor(ib, w, o);
    const b = _gadget.boxIn(g, gi.domain_width, gi.domain_height);
    st.hover_x = x - gi.domain_left - b.left;
    st.hover_y = y - gi.domain_top - b.top;
    var msg = gc.GpHover{ .gadget_info = &gi, .mouse = .{ .x = st.hover_x, .y = st.hover_y } };
    pointer.hovered(ib, ib.iface().SendMessage(o, @ptrCast(&msg)));
}

/// Nothing hovered any more: a gadget made with `GA_HoverMoves` told
/// the pointer left it, and the window's own pointer shown again.
fn unhover(ib: *IntuitionBase) void {
    const st = stateOf(ib);
    const o = st.hovered orelse return;
    const w = st.hover_window;
    st.hovered = null;
    st.hover_window = null;
    if (w) |window| {
        marked(ib, window, o, gadgetclass.GFLG_HOVERED, false);
        if (gadgetclass.gadgetOf(ib, o).flags & gc.GFLG_HOVERMOVES != 0) {
            var gi = _gadget.infoFor(ib, window, o);
            var msg = gc.GpHover{ .gadget_info = &gi, .mouse = .{ .x = st.hover_x, .y = st.hover_y }, .flags = gc.GMHF_LEAVE };
            _ = ib.iface().SendMessage(o, @ptrCast(&msg));
        }
    } else {
        gadgetclass.gadgetOf(ib, o).flags &= ~gadgetclass.GFLG_HOVERED;
    }
    pointer.hovered(ib, 0);
}

/// A flag of a gadget's set or cleared, and the gadget drawn again when a
/// style it is drawn from has anything to say about hovering, or the
/// gadget says its look follows the pointer anyway (`GFLG_HOVERLOOK`):
/// otherwise, under the system's default alone, it would draw the same
/// pixels again. Drawn as `GREDRAW_STATE`, so a class whose look does not
/// follow the mark - a list, whose every line would be drawn again -
/// draws nothing.
fn marked(ib: *IntuitionBase, w: *Window, o: *Object, flag: u32, on: bool) void {
    const g = gadgetclass.gadgetOf(ib, o);
    if (on) g.flags |= flag else g.flags &= ~flag;
    const gi = _gadget.infoFor(ib, w, o);
    if (g.flags & gadgetclass.GFLG_HOVERLOOK != 0 or _style.mentions(ib, g.style, gi.draw_info, sdk.intuition.style.STATE_HOVERED)) {
        _gadget.render(ib, w, o, gc.GREDRAW_STATE);
    }
}

/// Whether (x, y), in the window's coordinates, is inside a gadget's box.
fn inBox(ib: *IntuitionBase, w: *Window, o: *Object, x: i32, y: i32) bool {
    const g = gadgetclass.gadgetOf(ib, o);
    const gi = _gadget.infoFor(ib, w, o);
    const b = _gadget.boxIn(g, gi.domain_width, gi.domain_height);
    const at_x = x - gi.domain_left;
    const at_y = y - gi.domain_top;
    return at_x >= b.left and at_y >= b.top and at_x < b.left + b.width and at_y < b.top + b.height;
}

/// The enabled gadget a press at (x, y) would reach - the member of a
/// group, not the group - or null. A requester up offers only its own
/// gadgets, and only over itself; a gadget standing for one of the
/// window's own border gadgets is not hovered, as they are not.
///
/// The member is the one the group's hit test found under the point, not
/// the one with the input: while a member of the same group is being
/// typed into, its group keeps the keys with it whatever the hit test
/// finds (groupgclass, since 1.131). Before, the hit test handed them to
/// whatever the pointer passed over - a page beside an address line -
/// which gave them up at the next event without the line being told.
fn gadgetUnder(ib: *IntuitionBase, w: *Window, x: i32, y: i32) ?*Object {
    const st = stateOf(ib);
    var list = w.gadgets;
    if (w.first_request) |req| {
        const layer = ib.layers_base.WhichLayer(w.screen.layer_info, st.x, st.y);
        if (req.layer == null or layer != req.layer) return null;
        list = req.gadgets;
    } else switch (partAt(w, x, y)) {
        .inside, .border, .drag => {},
        else => return null,
    }
    return switch (_gadget.hitList(ib, w, list, x, y)) {
        .gadget => |o| if (sysPartOf(ib, o) != null) null else _gadget.innermostUnder(ib, o),
        else => null,
    };
}

/// The gadget that has the input marked focused, the one before unmarked.
/// Nothing is drawn here: a gadget draws itself as it goes active and as
/// it goes inactive, and the flag is set before the first and cleared
/// before the second.
fn focus(ib: *IntuitionBase, o: ?*Object) void {
    const st = stateOf(ib);
    if (st.focused) |old| gadgetclass.gadgetOf(ib, old).flags &= ~gadgetclass.GFLG_FOCUSED;
    st.focused = o;
    if (o) |new| gadgetclass.gadgetOf(ib, new).flags |= gadgetclass.GFLG_FOCUSED;
}

/// The menu and middle buttons: told to the active window, wherever the
/// pointer is on its display. On another display they are that one's,
/// where no window is active, and nothing is told - the pointer stays
/// there while one is held, so its letting go is not told either. The
/// menu button pressed is the window's with WA_RMBTrap, and otherwise the
/// menus' - unless the select button is already doing something - and
/// let go is always told.
fn otherButton(ib: *IntuitionBase, e: *const InputEvent) void {
    const code = e.code;
    const w = ib.active_window orelse return;
    // The menu button takes a popup down, and does nothing else.
    if (code == ie.IECODE_RBUTTON and dismissPopup(ib)) return;
    if (stateOf(ib).disp_board) |board| {
        if (board != w.screen.display.board) return;
    }
    // A requester up takes the menu button from the window, and from its
    // menus, unless it is a noisy one.
    if (w.first_request) |req| {
        if (req.flags & rq.NOISYREQ == 0 and (code & ~ie.IECODE_UP_PREFIX) == ie.IECODE_RBUTTON) return;
        if (code == ie.IECODE_RBUTTON) {
            _ = _window.sendWith(ib, w, wn.IDCMP_MOUSEBUTTONS, code, null);
            return;
        }
    }
    // Over a gadget that takes it, the menu button presses the gadget.
    if (code == ie.IECODE_RBUTTON and pressMenuButton(ib, w, e)) return;
    if (code == ie.IECODE_RBUTTON and w.flags & _window.WF_RMBTRAP == 0) {
        if (stateOf(ib).mode == .none) menus.menuButton(ib);
        return;
    }
    const told = switch (code) {
        ie.IECODE_RBUTTON => true,
        ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX,
        ie.IECODE_MBUTTON,
        ie.IECODE_MBUTTON | ie.IECODE_UP_PREFIX,
        => true,
        else => false,
    };
    if (told) _ = _window.sendWith(ib, w, wn.IDCMP_MOUSEBUTTONS, code, null);
}

/// The menu button pressed over a gadget of the active window that takes
/// it (`GA_MenuButton`): pressed as the select button presses one, with
/// the menu button's event, so the class can tell the two apart and ends
/// on its release. Only the window under the pointer, inside it or on a
/// border gadget, and only with nothing else under way. It is the
/// gadget that will have the input that must take the button - the member
/// of a group the hit test found, not the group. True when one took it.
fn pressMenuButton(ib: *IntuitionBase, w: *Window, e: *const InputEvent) bool {
    const st = stateOf(ib);
    if (st.mode != .none or w.first_request != null) return false;
    const s = screenAt(ib) orelse return false;
    if (windowAt(ib, s, st.x, st.y) != w) return false;
    switch (partAt(w, st.x - w.left, st.y - w.top)) {
        .inside, .border, .drag => {},
        else => return false,
    }
    switch (_gadget.hit(ib, w, st.x - w.left, st.y - w.top)) {
        .gadget => |o| {
            if (sysPartOf(ib, o) != null) return false;
            const taker = gadgetclass.gadgetOf(ib, _gadget.innermost(ib, o));
            if (taker.activation & gadgetclass.GACT_MENUBUTTON == 0) return false;
            pressGadget(ib, w, o, e);
            return true;
        },
        else => return false,
    }
}

/// An event while a window is asked IDCMP_SIZEVERIFY: a tick counts down
/// the time it has, letting go of the size gadget gives the sizing up, and
/// nothing else happens until the answer.
fn sizeVerifying(ib: *IntuitionBase, e: *const InputEvent) void {
    switch (e.class) {
        ie.IECLASS_TIMER => {
            if (ib.active_window) |w| _window.tick(ib, w);
            verify.tick(ib);
        },
        ie.IECLASS_NEWPOINTERPOS => {
            if (e.code == ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX and stateOf(ib).part == .size) verify.abort(ib, .abort);
        },
        else => {},
    }
}

/// IDCMP_SIZEVERIFY answered, or given up on. Yes: the sizing begins, with
/// the button still held, or the zoom is done. Given up: the size gadget
/// comes back up, and the window hears IDCMP_NEWSIZE, which says the
/// sizing it was warned of is over.
pub fn sizeVerified(ib: *IntuitionBase, purpose: verify.Purpose, answer: verify.Answer) void {
    const st = stateOf(ib);
    const w = st.window orelse {
        st.mode = .none;
        return;
    };
    if (answer != .abort) {
        if (purpose == .size) {
            sizeBegins(ib);
            st.mode = .size;
            return;
        }
        st.mode = .none;
        st.window = null;
        const width = w.width;
        const height = w.height;
        ib.iface().ZipWindow(@ptrCast(w));
        if (w.width == width and w.height == height) _window.send(ib, w, wn.IDCMP_NEWSIZE, 0);
        return;
    }
    st.mode = .none;
    st.window = null;
    if (purpose == .size) _window.drawGadget(ib, w, .size, false);
    _window.send(ib, w, wn.IDCMP_NEWSIZE, 0);
}

fn release(ib: *IntuitionBase) void {
    const st = stateOf(ib);
    // The size before the last step, which says whether it sent
    // IDCMP_NEWSIZE.
    const width_before = if (st.window) |w| w.width else 0;
    const height_before = if (st.window) |w| w.height else 0;
    // A drag or a sizing ends where the pointer was let go: the moves just
    // before the release may have been given up for it, when events came
    // faster than they were handled.
    if (st.mode == .drag or st.mode == .size or st.mode == .screen_drag) moved(ib, true);
    const mode = st.mode;
    // A finger lifted inside its wobble was a tap.
    const tapped = st.finger != 0 and st.slop != 0;
    st.mode = .none;
    st.slop = 0;
    if (mode == .screen_depth) return releaseScreenDepth(ib);
    if (mode == .screen_drag or mode == .bar) {
        st.screen = null;
        // A tap on the bar: the menus, which stay until a tap ends them.
        if (tapped) menus.tapBar(ib);
        return;
    }
    const w = st.window orelse return;
    st.window = null;
    if (mode == .sys_gadget) return releaseSysGadget(ib, w);
    switch (mode) {
        .gadget => {
            if (st.over != 0) _window.drawGadget(ib, w, gadgetOf(st.part), false);
            if (partAt(w, st.x - w.left, st.y - w.top) != st.part) return;
            switch (st.part) {
                .close => _window.send(ib, w, wn.IDCMP_CLOSEWINDOW, 0),
                .depth => depthToggle(ib, w),
                .zoom => {
                    if (w.idcmp & wn.IDCMP_SIZEVERIFY == 0) return ib.iface().ZipWindow(@ptrCast(w));
                    st.mode = .verify;
                    st.window = w;
                    verify.start(ib, w, wn.IDCMP_SIZEVERIFY, 0, .zoom);
                },
                .hide => ib.iface().HideWindow(@ptrCast(w)),
                else => {},
            }
        },
        .size => {
            _window.drawGadget(ib, w, .size, false);
            // The sizing ends with an IDCMP_NEWSIZE whose qualifier no
            // longer holds the button, so that a program that drew lightly
            // while the steps came draws in full now. The last step sent it
            // when it sized the window; when it changed nothing - the
            // pointer stood still before it was let go - it is sent here. A
            // window that was asked hears it even when its size came out
            // as it was.
            const stepped = w.width != width_before or w.height != height_before;
            const sized = w.width != st.box_width or w.height != st.box_height;
            if (!stepped and (sized or w.idcmp & wn.IDCMP_SIZEVERIFY != 0)) {
                _window.send(ib, w, wn.IDCMP_NEWSIZE, 0);
            }
        },
        .inside => _window.send(ib, w, wn.IDCMP_MOUSEBUTTONS, wn.SELECTUP),
        else => {},
    }
}

/// What a window's depth gadget does: a window another one of its rank
/// overlaps from in front comes to the front, and one nothing of its rank
/// covers goes to the back, so that pressing it again and again goes
/// through every window piled on one spot. A window that stays in front
/// covering an ordinary one does not count: no change of depth would
/// uncover it. With Shift held it goes to the back whatever covers it.
fn depthToggle(ib: *IntuitionBase, w: *Window) void {
    const shifted = stateOf(ib).qualifier & (ie.IEQUALIFIER_LSHIFT | ie.IEQUALIFIER_RSHIFT) != 0;
    if (!shifted and obscured(ib, w)) ib.iface().WindowToFront(@ptrCast(w)) else ib.iface().WindowToBack(@ptrCast(w));
}

/// Whether another window of `w`'s rank in front of it overlaps it. The
/// layers in front of its own are walked to the front: its interior and
/// its requesters are its own, and a layer that is no window's - the
/// screen's title bar, a panel - covers nothing.
fn obscured(ib: *IntuitionBase, w: *Window) bool {
    var layer = layerInFront(ib, w.layer);
    while (layer) |at| : (layer = layerInFront(ib, at)) {
        const other = windowOfLayer(w.screen, at) orelse continue;
        if (other == w or _window.rankOf(other) != _window.rankOf(w)) continue;
        if (other.left < w.left + w.width and w.left < other.left + other.width and
            other.top < w.top + w.height and w.top < other.top + other.height) return true;
    }
    return false;
}

const layerInFront = _window.layerInFront;

/// Which of the window's own gadgets a gadget stands for (`GA_SysGadget`,
/// `GA_SysGType`), if it stands for one.
fn sysPartOf(ib: *IntuitionBase, o: *Object) ?Part {
    const g = gadgetclass.gadgetOf(ib, o);
    if (g.flags & gadgetclass.GFLG_SYSGADGET == 0) return null;
    return switch (g.sys_type) {
        gc.GTYP_WDRAGGING => .drag,
        gc.GTYP_SIZING => .size,
        gc.GTYP_CLOSE => .close,
        gc.GTYP_WDEPTH => .depth,
        gc.GTYP_WZOOM => .zoom,
        gc.GTYP_WHIDE => .hide,
        else => null,
    };
}

/// A press on a gadget standing for one of the window's own: a drag or a
/// sizing as from the window's own, or the gadget held, selected, until it
/// is let go.
fn pressSysGadget(ib: *IntuitionBase, w: *Window, o: *Object, part: Part) void {
    const st = stateOf(ib);
    st.window = w;
    st.part = part;
    st.grab_x = st.x;
    st.grab_y = st.y;
    st.box_left = w.left;
    st.box_top = w.top;
    st.box_width = w.width;
    st.box_height = w.height;
    switch (part) {
        .drag => st.mode = .drag,
        .size => {
            sizeBegins(ib);
            st.mode = .size;
        },
        else => {
            st.mode = .sys_gadget;
            st.active = o;
            selectGadget(ib, w, o, true);
        },
    }
}

fn selectGadget(ib: *IntuitionBase, w: *Window, o: *Object, on: bool) void {
    const g = gadgetclass.gadgetOf(ib, o);
    if (on) g.flags |= gadgetclass.GFLG_SELECTED else g.flags &= ~gadgetclass.GFLG_SELECTED;
    _gadget.render(ib, w, o, gc.GREDRAW_UPDATE);
}

/// Such a gadget let go: over it still, it does what it stands for.
fn releaseSysGadget(ib: *IntuitionBase, w: *Window) void {
    const st = stateOf(ib);
    const o = st.active orelse return;
    st.active = null;
    selectGadget(ib, w, o, false);
    switch (_gadget.hit(ib, w, st.x - w.left, st.y - w.top)) {
        .gadget => |hit| if (hit != o) return,
        else => return,
    }
    switch (st.part) {
        .close => _window.send(ib, w, wn.IDCMP_CLOSEWINDOW, 0),
        .depth => depthToggle(ib, w),
        .zoom => ib.iface().ZipWindow(@ptrCast(w)),
        .hide => ib.iface().HideWindow(@ptrCast(w)),
        else => {},
    }
}

/// A move while a gadget of `GA_FollowMouse` has the input: its window is
/// told, when it listens for the pointer's moves.
fn followMouse(ib: *IntuitionBase, e: *const InputEvent) void {
    if (e.class != ie.IECLASS_NEWPOINTERPOS or e.code != ie.IECODE_NOBUTTON) return;
    const st = stateOf(ib);
    const o = st.active orelse return;
    const w = st.window orelse return;
    if (gadgetclass.gadgetOf(ib, o).activation & gadgetclass.GACT_FOLLOWMOUSE == 0) return;
    _window.send(ib, w, wn.IDCMP_MOUSEMOVE, 0);
}

/// Gadget help at a timer event: when the active window has it on and the
/// pointer has come to rest somewhere new, what is under the pointer is
/// told to the window it belongs to - or, over no window of the active
/// one's help group, a null to the active window. Only a change is sent.
fn helpTick(ib: *IntuitionBase, active: *Window) void {
    const st = stateOf(ib);
    const x = st.x;
    const y = st.y;
    defer {
        st.help_last_x = x;
        st.help_last_y = y;
    }
    if (active.more_flags & _window.WMF_GADGETHELP == 0) return;
    const resting = @abs(x - st.help_last_x) <= 6 and @abs(y - st.help_last_y) <= 3;
    if (!resting or (x == st.help_x and y == st.help_y)) return;
    st.help_x = x;
    st.help_y = y;

    var told = active;
    var target: ?*anyopaque = null;
    var code: usize = gc.GMR_HELPHIT;
    if (screenAt(ib)) |s| {
        if (windowAt(ib, s, x, y)) |w| {
            if (w.help_group == active.help_group) {
                told = w;
                target = w;
                if (helpHit(ib, w, x, y)) |hit| {
                    target = hit.gadget;
                    code = hit.code;
                }
            }
        }
    }
    if (target == st.help_target and code == st.help_code) return;
    st.help_target = target;
    st.help_code = code;
    // All ones, or the gadget's own code in the low sixteen bits.
    const message_code: u32 = if (code == gc.GMR_HELPHIT) 0xFFFF_FFFF else @truncate(code & 0xFFFF);
    _ = _window.sendWith(ib, told, wn.IDCMP_GADGETHELP, message_code, target);
}

/// The help-aware gadget under (x, y) in a window - its requester's when
/// the point is on one - and what it answered GM_HELPTEST; null when none
/// has anything to say there.
fn helpHit(ib: *IntuitionBase, w: *Window, x: i32, y: i32) ?struct { gadget: *Object, code: usize } {
    var first = w.gadgets;
    const layer = ib.layers_base.WhichLayer(w.screen.layer_info, x, y);
    var req = w.first_request;
    while (req) |r| : (req = r.older) {
        if (r.layer != null and r.layer == layer) {
            first = r.gadgets;
            break;
        }
    }
    var next = first;
    while (next) |o| : (next = gadgetclass.gadgetOf(ib, o).next) {
        const g = gadgetclass.gadgetOf(ib, o);
        if (g.flags & gadgetclass.GFLG_GADGETHELP == 0) continue;
        var gi = _gadget.infoFor(ib, w, o);
        // Its own bounding box when it has one: the label beside it too.
        const b = if (g.flags & gadgetclass.GFLG_BOUNDS != 0)
            _gadget.Box{ .left = g.bounds.left, .top = g.bounds.top, .width = g.bounds.width, .height = g.bounds.height }
        else
            _gadget.boxIn(g, gi.domain_width, gi.domain_height);
        const at_x = x - w.left - gi.domain_left;
        const at_y = y - w.top - gi.domain_top;
        if (at_x < b.left or at_y < b.top or at_x >= b.left + b.width or at_y >= b.top + b.height) continue;
        var msg = gc.GpHitTest{ .method_id = gc.GM_HELPTEST, .gadget_info = &gi, .mouse = .{ .x = at_x - b.left, .y = at_y - b.top } };
        const answer = ib.iface().SendMessage(o, @ptrCast(&msg));
        if (answer != gc.GMR_NOHELPHIT) return .{ .gadget = o, .code = answer };
    }
    return null;
}

/// The screen's depth gadget let go: over it, the screen goes to the back
/// when it is in front of its display or Shift is held, and to the front
/// otherwise.
fn releaseScreenDepth(ib: *IntuitionBase) void {
    const st = stateOf(ib);
    const s = st.screen orelse return;
    st.screen = null;
    if (st.over != 0) _kscreen.drawDepth(ib, s, false);
    if (!_kscreen.onDepthGadget(ib, s, st.x, st.y)) return;
    const shifted = st.qualifier & (ie.IEQUALIFIER_LSHIFT | ie.IEQUALIFIER_RSHIFT) != 0;
    const in_front = _kscreen.frontOn(ib, s.display) == s;
    const flags = if (in_front or shifted) sdk.intuition.screens.SDEPTH_TOBACK else sdk.intuition.screens.SDEPTH_TOFRONT;
    ib.iface().ScreenDepth(@ptrCast(s), flags);
}

const testing = @import("std").testing;

test "the pointer's reach: the front screen's as the display shows it, and no further down than the display" {
    try testing.expectEqual(Reach{ .right = 1919, .bottom = 1079 }, reachOf(0, 1920, 1080, 1080));
    // 1920 by 1080 shown on a display 1280 by 720: every pixel of the
    // display, none past it.
    const smaller: _kscreen.Shown = .{ .glass = 1280, .buffer = 1920 };
    try testing.expectEqual(Reach{ .right = 1279, .bottom = 719 }, reachOf(0, smaller.toGlass(1920), smaller.toGlass(1080), 720));
    // 640 by 480 shown three times its size: as far as it goes.
    const larger: _kscreen.Shown = .{ .glass = 1920, .buffer = 640 };
    try testing.expectEqual(Reach{ .right = 1919, .bottom = 1079 }, reachOf(0, larger.toGlass(640), larger.toGlass(480), 1080));
    try testing.expectEqual(Reach{ .right = 1919, .bottom = 1079 }, reachOf(500, 1920, 1080, 1080));
    try testing.expectEqual(Reach{ .right = 639, .bottom = 679 }, reachOf(200, 640, 480, 1080));
    try testing.expectEqual(Reach{ .right = 639, .bottom = 479 }, reachOf(0, 640, 480, 0));
    // Pulled down, the bar held at a tablet place stays where it is put.
    const at = tabletAcross(0x8000, reachOf(500, 1920, 1080, 1080).bottom);
    try testing.expectEqual(at, tabletAcross(0x8000, reachOf(0, 1920, 1080, 1080).bottom));
}

test "the machine's news goes to intuition's task, as keys and ticks do" {
    for ([_]u32{ ie.IECLASS_RAWKEY, ie.IECLASS_CHARACTER, ie.IECLASS_TIMER, ie.IECLASS_DISKINSERTED, ie.IECLASS_DISKREMOVED, ie.IECLASS_NEWPREFS, ie.IECLASS_USB }) |class| {
        try testing.expect(forTask(class));
    }
    // What is of no window's: a handler's own classes pass intuition by.
    for ([_]u32{ ie.IECLASS_NULL, ie.IECLASS_TOUCH, ie.IECLASS_EVENT }) |class| {
        try testing.expect(!forTask(class));
    }
}

test "an event that becomes the position it made keeps its place in the list" {
    var last = InputEvent{ .class = ie.IECLASS_TIMER };
    var move = InputEvent{ .next = &last, .class = ie.IECLASS_RAWMOUSE, .qualifier = ie.IEQUALIFIER_RELATIVEMOUSE | ie.IEQUALIFIER_LSHIFT, .x = 3, .y = -2 };
    placed(&move, .{ .class = ie.IECLASS_NEWPOINTERPOS, .code = ie.IECODE_LBUTTON, .qualifier = ie.IEQUALIFIER_LSHIFT, .x = 103, .y = 48 });
    try testing.expectEqual(ie.IECLASS_NEWPOINTERPOS, move.class);
    try testing.expectEqual(ie.IECODE_LBUTTON, move.code);
    try testing.expectEqual(ie.IEQUALIFIER_LSHIFT, move.qualifier);
    try testing.expectEqual(@as(i32, 103), move.x);
    try testing.expectEqual(@as(i32, 48), move.y);
    try testing.expectEqual(@as(?*InputEvent, &last), move.next);
}

test "a tablet's place: as far across the screen as across the tablet" {
    try testing.expectEqual(@as(i32, 0), tabletAcross(0, 1023));
    try testing.expectEqual(@as(i32, 1023), tabletAcross(ie.IETABLET_MAX, 1023));
    try testing.expectEqual(@as(i32, 512), tabletAcross(0x8000, 1023));
    try testing.expectEqual(@as(i32, 0), tabletAcross(-3, 599));
    try testing.expectEqual(@as(i32, 599), tabletAcross(0x20000, 599));
}

test "a full input ring gives up a move, never a button" {
    var st = State{};
    const move: InputEvent = .{ .class = ie.IECLASS_NEWPOINTERPOS, .code = ie.IECODE_NOBUTTON, .x = 1, .y = 1 };
    var i: u32 = 0;
    while (i < ring_size) : (i += 1) {
        const one: InputEvent = .{ .class = ie.IECLASS_NEWPOINTERPOS, .code = ie.IECODE_NOBUTTON, .x = @intCast(i), .y = 0 };
        try testing.expect(push(&st, &one));
    }
    try testing.expectEqual(@as(u32, ring_size), st.head -% st.tail);

    // Full: another move is taken in place of the newest, so the pointer's
    // position stays current and the ring does not grow.
    try testing.expect(push(&st, &move));
    try testing.expectEqual(@as(u32, ring_size), st.head -% st.tail);
    try testing.expectEqual(@as(i32, 1), st.events[(st.head -% 1) % ring_size].x);

    // A release takes a move's place rather than being dropped: losing one
    // leaves whatever has the input holding it for good.
    const up: InputEvent = .{ .class = ie.IECLASS_NEWPOINTERPOS, .code = ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, .x = 9, .y = 9 };
    try testing.expect(push(&st, &up));
    var found = false;
    i = 0;
    while (i < ring_size) : (i += 1) {
        const e = st.events[(st.tail +% i) % ring_size];
        if (e.code == ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX) found = true;
    }
    try testing.expect(found);

    // A ring of nothing but buttons has nothing to give up, so the newest
    // is refused rather than a press being lost.
    var full = State{};
    i = 0;
    while (i < ring_size) : (i += 1) {
        const typed: InputEvent = .{ .class = ie.IECLASS_RAWKEY, .code = @intCast(i) };
        try testing.expect(push(&full, &typed));
    }
    try testing.expect(!push(&full, &up));
}
