// SPDX-License-Identifier: MIT
//! PubScreen: a public screen on a monitor, for the Shell to open windows
//! on. Built against the SDK only.
//!
//!   PubScreen [NAME] [BOARD/K] [MODE/K] [CLOSE/S]
//!
//!   PubScreen                            the public screens: each one's
//!                                        board, its size, how many
//!                                        programs hold it locked, and
//!                                        which is the default
//!   PubScreen Second BOARD=fw.0          a public screen called Second
//!   PubScreen Second BOARD=amd.2 MODE=1920x1080@60
//!   PubScreen Second CLOSE               closed again
//!
//! The screen is an ordinary one, with a title bar that says its name, so
//! a window on it - `NewShell "CON:0/-1/640/400/Shell/SCREEN Second"`, or
//! a program told to open there - shows its menus in that bar. It stays
//! open when the command has ended: what intuition.library takes for it
//! is the system's (`BeginSystemMemory`), and nothing of the command's is
//! left in it. CLOSE closes it from any Shell, and is refused while a
//! window is on it or a program holds it.
//!
//! BOARD names the board as `C:Rtg` lists it; without it the screen opens
//! on the monitor the pointer is on. MODE is one of the board's modes, by
//! its name or its number as `Rtg <board> MODES` lists them, and needs
//! BOARD: a mode is one board's. A monitor that shows only its plain
//! screen is put in that mode; one with screens on it stays in its mode,
//! as its settings line puts it, and the command says so.

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const rtg = sdk.rtg;
const sc = sdk.intuition.screens;
const utility = sdk.utility;
const TagItem = utility.TagItem;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const IntuitionBase = sdk.interface.intuition.IntuitionBase;
const RtgBase = sdk.interface.rtg.RtgBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const Printf = dos.stdio.Printf;
const FPrintf = dos.stdio.FPrintf;

pub const COMMAND_NAME = "PubScreen";
const VERSION_STRING = "\x00$VER: PubScreen 1.0 (02.12.2026)\r\n";

const template = "NAME,BOARD/K,MODE/K,CLOSE/S";
const arg_name = 0;
const arg_board = 1;
const arg_mode = 2;
const arg_close = 3;

const MSG_NOLIBRARY = "%s: no %s\n";
const MSG_NONAME = "%s: BOARD, MODE and CLOSE need a NAME\n";
const MSG_MODEBOARD = "%s: MODE needs BOARD - a mode is one board's\n";
const MSG_CLOSEALONE = "%s: CLOSE takes a NAME alone\n";
const MSG_NOBOARD = "%s: no board %s - C:Rtg lists them\n";
const MSG_NOMODE = "%s: %s has no mode %s - Rtg %s MODES lists them\n";
const MSG_NOTPUBLIC = "%s: no public screen %s\n";
const MSG_HELD = "%s: %s has windows on it, or a program holds it\n";
const MSG_NOMONITOR = "%s: no monitor to open it on\n";
const MSG_NOROOM = "%s: no room on the board for another screen\n";
const MSG_TAKEN = "%s: a public screen %s is open already\n";
const MSG_LONG = "%s: a public name is at most %ld characters\n";
const MSG_NOMEM = "%s: no memory for the screen\n";
const MSG_OPENED = "%s on %s, %ldx%ld\n";
const MSG_KEPT = "%s stays in its mode, %ldx%ld: screens are on it\n";
const MSG_NONE = "No public screens\n";
const MSG_HEADING = "Name                     Board          Width Height     Locks\n";
const MSG_LINE = "%-24s %-12s  %6ld %6ld  %8ld  %s\n";
const MSG_MORE = "and %ld more\n";

/// The most public screens listed.
const listed_max = 32;
/// The most modes of a board looked through for MODE.
const modes_max = 64;

/// A public screen as the list said, copied out of it.
const Listed = struct {
    name: [sc.MAXPUBSCREENNAME + 1]u8 = @splat(0),
    board: [24]u8 = @splat(0),
    width: usize = 0,
    height: usize = 0,
    /// How many hold it locked (`LockPubScreen`): the windows on it are
    /// not counted.
    locks: u32 = 0,
    private: bool = false,
};

/// What every part of the command uses.
const Context = struct {
    sys: *ExecBase,
    dl: *DosBase,
    ib: *IntuitionBase,

    /// An error, to the error stream.
    fn fault(cx: Context, comptime format: [:0]const u8, args: anytype) void {
        _ = FPrintf(cx.dl, cx.dl.ErrorOutput() orelse cx.dl.Output(), format, args);
    }
};

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const dos_lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(dos_lib);
    const dl: *DosBase = @ptrCast(dos_lib);

    var argv: [4]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer dl.FreeArgs(rda);

    const intuition_lib = sys.OpenLibrary(sdk.intuition.INTUITIONNAME, 0) orelse {
        _ = FPrintf(dl, dl.ErrorOutput() orelse dl.Output(), MSG_NOLIBRARY, .{ COMMAND_NAME, sdk.intuition.INTUITIONNAME });
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(intuition_lib);
    const cx: Context = .{ .sys = sys, .dl = dl, .ib = @ptrCast(intuition_lib) };

    const name: ?[*:0]const u8 = @ptrFromInt(argv[arg_name]);
    const board_name: ?[*:0]const u8 = @ptrFromInt(argv[arg_board]);
    const mode_name: ?[*:0]const u8 = @ptrFromInt(argv[arg_mode]);
    const close = argv[arg_close] != 0;

    const wanted = name orelse {
        if (board_name != null or mode_name != null or close) {
            cx.fault(MSG_NONAME, .{COMMAND_NAME});
            return dos.RETURN_ERROR;
        }
        return list(cx);
    };
    if (close) {
        if (board_name != null or mode_name != null) {
            cx.fault(MSG_CLOSEALONE, .{COMMAND_NAME});
            return dos.RETURN_ERROR;
        }
        return closeScreen(cx, wanted);
    }
    if (mode_name != null and board_name == null) {
        cx.fault(MSG_MODEBOARD, .{COMMAND_NAME});
        return dos.RETURN_ERROR;
    }
    return open(cx, wanted, board_name, mode_name);
}

/// The public screen `name` opened on the board named, in the mode named.
fn open(cx: Context, name: [*:0]const u8, board_name: ?[*:0]const u8, mode_name: ?[*:0]const u8) i32 {
    var tags: [5]TagItem = @splat(.{});
    var count: usize = 0;
    var asked_mode: ?u32 = null;
    tags[count] = .{ .tag = sc.SA_PubName, .data = @intFromPtr(name) };
    count += 1;
    if (board_name) |board_text| {
        const rtg_lib = cx.sys.OpenLibrary(rtg.RTGNAME, 0) orelse {
            cx.fault(MSG_NOLIBRARY, .{ COMMAND_NAME, rtg.RTGNAME });
            return dos.RETURN_FAIL;
        };
        defer cx.sys.CloseLibrary(rtg_lib);
        const rb: *RtgBase = @ptrCast(rtg_lib);
        const board = rb.FindBoard(board_text) orelse {
            cx.fault(MSG_NOBOARD, .{ COMMAND_NAME, board_text });
            return dos.RETURN_ERROR;
        };
        tags[count] = .{ .tag = sc.SA_Board, .data = @intFromPtr(board) };
        count += 1;
        if (mode_name) |mode_text| {
            const id = modeNamed(cx, rb, board, mode_text) orelse {
                cx.fault(MSG_NOMODE, .{ COMMAND_NAME, board_text, mode_text, board_text });
                return dos.RETURN_ERROR;
            };
            tags[count] = .{ .tag = sc.SA_BoardMode, .data = id };
            count += 1;
            asked_mode = id;
        }
    }
    var why: u32 = 0;
    tags[count] = .{ .tag = sc.SA_ErrorCode, .data = @intFromPtr(&why) };

    // Everything intuition.library takes for the screen is the system's:
    // the screen outlives the command.
    cx.sys.BeginSystemMemory();
    const screen = cx.ib.OpenScreenTagList(&tags);
    cx.sys.EndSystemMemory();
    const opened = screen orelse {
        switch (why) {
            sc.OSERR_NOMONITOR => cx.fault(MSG_NOMONITOR, .{COMMAND_NAME}),
            sc.OSERR_NOTAVAILABLE => cx.fault(MSG_NOROOM, .{COMMAND_NAME}),
            sc.OSERR_PUBNOTUNIQUE => cx.fault(MSG_TAKEN, .{ COMMAND_NAME, name }),
            sc.OSERR_BADNAME => cx.fault(MSG_LONG, .{ COMMAND_NAME, @as(u64, sc.MAXPUBSCREENNAME) }),
            else => cx.fault(MSG_NOMEM, .{COMMAND_NAME}),
        }
        return dos.RETURN_ERROR;
    };
    // Found by anyone from now on.
    _ = cx.ib.PubScreenStatus(opened, 0);

    var width: usize = 0;
    var height: usize = 0;
    var on_board: usize = 0;
    var in_mode: usize = 0;
    cx.ib.GetScreenAttrs(opened, &[_]TagItem{
        .{ .tag = sc.SA_Width, .data = @intFromPtr(&width) },
        .{ .tag = sc.SA_Height, .data = @intFromPtr(&height) },
        .{ .tag = sc.SA_BoardName, .data = @intFromPtr(&on_board) },
        .{ .tag = sc.SA_BoardMode, .data = @intFromPtr(&in_mode) },
        .{},
    });
    const board_text: [*:0]const u8 = if (on_board != 0) @ptrFromInt(on_board) else "?";
    _ = Printf(cx.dl, MSG_OPENED, .{ name, board_text, @as(u64, width), @as(u64, height) });
    if (asked_mode) |id| if (in_mode != id) {
        _ = Printf(cx.dl, MSG_KEPT, .{ board_text, @as(u64, width), @as(u64, height) });
        return dos.RETURN_WARN;
    };
    return dos.RETURN_OK;
}

/// The number of `board`'s mode named `text`: its name as rtg.library
/// gives it ("1920x1080", "1920x1080@60" where the board has that size
/// at two refreshes), any case, or its number. Null for none.
fn modeNamed(cx: Context, rb: *RtgBase, board: *rtg.RtgBoard, text: [*:0]const u8) ?u32 {
    var modes: [modes_max]rtg.RtgMode = undefined;
    const there = @min(rb.GetBoardModes(board, &modes, modes.len), modes.len);
    const utility_lib = cx.sys.OpenLibrary(utility.UTILITYNAME, 0) orelse return null;
    defer cx.sys.CloseLibrary(utility_lib);
    const ub: *UtilityBase = @ptrCast(utility_lib);
    var number: i32 = 0;
    const digits = cx.dl.StrToLong(text, &number);
    for (modes[0..there]) |*mode| {
        if (ub.Stricmp(text, @ptrCast(&mode.name)) == 0) return mode.id;
        if (digits > 0 and text[@intCast(digits)] == 0 and number > 0 and mode.id == @as(u32, @intCast(number))) return mode.id;
    }
    return null;
}

/// The public screen `name` closed: refused while a window is on it or a
/// program holds it.
fn closeScreen(cx: Context, name: [*:0]const u8) i32 {
    const screen = cx.ib.LockPubScreen(name) orelse {
        cx.fault(MSG_NOTPUBLIC, .{ COMMAND_NAME, name });
        return dos.RETURN_ERROR;
    };
    cx.ib.UnlockPubScreen(null, screen);
    if (!cx.ib.CloseScreen(screen)) {
        cx.fault(MSG_HELD, .{ COMMAND_NAME, name });
        return dos.RETURN_WARN;
    }
    return dos.RETURN_OK;
}

/// Every public screen, a line each. Copied out of the list under its
/// lock and printed after: the console draws on a screen, which the lock
/// holds still.
fn list(cx: Context) i32 {
    const memory = cx.sys.AllocVec(listed_max * @sizeOf(Listed), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse {
        cx.fault(MSG_NOMEM, .{COMMAND_NAME});
        return dos.RETURN_FAIL;
    };
    defer cx.sys.FreeVec(memory);
    const screens: [*]Listed = @ptrCast(@alignCast(memory));
    var count: usize = 0;
    var more: u64 = 0;

    const public = cx.ib.LockPubScreenList();
    var node = public.head;
    while (node) |n| : (node = n.succ) {
        if (n.succ == null) break;
        if (count == listed_max) {
            more += 1;
            continue;
        }
        const entry: *sc.PubScreenNode = @ptrCast(@alignCast(n));
        const one = &screens[count];
        one.* = .{ .locks = entry.visitor_count, .private = entry.flags & sc.PSNF_PRIVATE != 0 };
        copyText(&one.name, entry.node.name);
        var board_text: usize = 0;
        cx.ib.GetScreenAttrs(entry.screen, &[_]TagItem{
            .{ .tag = sc.SA_Width, .data = @intFromPtr(&one.width) },
            .{ .tag = sc.SA_Height, .data = @intFromPtr(&one.height) },
            .{ .tag = sc.SA_BoardName, .data = @intFromPtr(&board_text) },
            .{},
        });
        copyText(&one.board, if (board_text != 0) @ptrFromInt(board_text) else null);
        count += 1;
    }
    cx.ib.UnlockPubScreenList();

    if (count == 0) {
        _ = cx.dl.PutStr(MSG_NONE);
        return dos.RETURN_OK;
    }
    var default_name: [sc.MAXPUBSCREENNAME + 1]u8 = @splat(0);
    _ = cx.ib.GetDefaultPubScreen(&default_name);
    _ = cx.dl.PutStr(MSG_HEADING);
    for (screens[0..count]) |*one| {
        const note: [*:0]const u8 = if (one.private) "private" else if (sameText(&one.name, &default_name)) "default" else "";
        _ = Printf(cx.dl, MSG_LINE, .{ @as([*:0]const u8, @ptrCast(&one.name)), @as([*:0]const u8, @ptrCast(&one.board)), @as(u64, one.width), @as(u64, one.height), @as(u64, one.locks), note });
    }
    if (more != 0) _ = Printf(cx.dl, MSG_MORE, .{more});
    return dos.RETURN_OK;
}

/// `text` copied into `into`, cut to fit and ended with a NUL.
fn copyText(into: []u8, text: ?[*:0]const u8) void {
    @memset(into, 0);
    const from = text orelse return;
    var at: usize = 0;
    while (at < into.len - 1 and from[at] != 0) : (at += 1) into[at] = from[at];
}

/// Whether two NUL-ended names in buffers are the same.
fn sameText(one: []const u8, other: []const u8) bool {
    var at: usize = 0;
    while (at < one.len and at < other.len) : (at += 1) {
        if (one[at] != other[at]) return false;
        if (one[at] == 0) return true;
    }
    return true;
}

export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;
