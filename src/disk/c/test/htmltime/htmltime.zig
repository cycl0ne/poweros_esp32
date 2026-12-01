// SPDX-License-Identifier: MIT
//! HTMLTime: how long html.library takes to read a page into a document.
//! Built against the SDK only.
//!
//!   HTMLTime FILE/M/A,ROUNDS/K/N,XML/S
//!
//! Each file is read into memory once, then read into a document ROUNDS
//! times (5 if not given) by `ParseHTMLTagList` - as XML with XML -, and
//! the fastest and the mean are printed with the page's size, how many
//! nodes its tree has, the encoding it was read in, its quirks mode, and
//! what the document keeps: the memory free before the last one was
//! made, less the memory free after. The file's own reading is timed
//! apart, so a page on a share or a slow disk times html.library alone.
//! The host's measure of the same pages is the plan's (docs/html-css-plan
//! row 3), made with the `html` module built as the disk builds it.

const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const html = sdk.html;
const timer = sdk.devices.timer;
const TagItem = sdk.utility.TagItem;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const HTMLBase = sdk.interface.html.HTMLBase;
const TimerBase = timer.TimerBase;
const Printf = dos.stdio.Printf;

pub const COMMAND_NAME = "HTMLTime";
const VERSION_STRING = "\x00$VER: HTMLTime 1.0 (01.12.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

const template = "FILE/M/A,ROUNDS/K/N,XML/S";
const arg_file = 0;
const arg_rounds = 1;
const arg_xml = 2;

const MSG_NOLIBRARY = "%s: no %s\n";
const MSG_NOFILE = "%s: not read - ";
const MSG_NOMEMORY = "%s: no memory for its %lu bytes\n";
const MSG_NOTMADE = "%s: no memory for its document\n";
const MSG_READ = "%s: %lu bytes from the file in %lu us\n";
const MSG_MADE = "  %lu nodes, %s, %s: read in %lu us (mean %lu of %lu), keeps %lu KB\n";
const MSG_XML = "  XML error %lu at line %lu, column %lu\n";

/// Microseconds of timer.device's E-clock.
fn now(tb: *TimerBase) u64 {
    var ev: timer.EClockVal = .{};
    const rate = tb.ReadEClock(&ev);
    return ev.toTicks() * 1_000_000 / rate;
}

/// The nodes of a document's tree, its own node among them: what a
/// template holds and a shadow root are counted too.
fn countNodes(top: *const html.Node) u64 {
    var count: u64 = 0;
    var at: ?*const html.Node = top;
    while (at) |n| {
        count += 1;
        if (n.content) |c| count += countNodes(c);
        if (n.shadow) |s| count += countNodes(s);
        if (n.first) |f| {
            at = f;
            continue;
        }
        var up: ?*const html.Node = n;
        at = null;
        while (up) |u| : (up = u.parent) {
            if (u == top) break;
            if (u.next) |next| {
                at = next;
                break;
            }
        }
    }
    return count;
}

const quirks_names = [_][*:0]const u8{ "no quirks", "limited quirks", "quirks" };

/// The file's bytes in memory of their own, given back with FreeVec;
/// null, said why, where it cannot be read.
fn readFile(sys: *ExecBase, dl: *DosBase, name: [*:0]const u8, length: *usize) ?[*]u8 {
    const file = dl.Open(name, dos.MODE_OLDFILE) orelse {
        _ = Printf(dl, MSG_NOFILE, .{name});
        _ = dl.PrintFault(dl.IoErr(), null);
        return null;
    };
    defer _ = dl.Close(file);
    // dos's Seek answers the old place: to the end, then back.
    _ = dl.Seek(file, 0, dos.OFFSET_END);
    const size = dl.Seek(file, 0, dos.OFFSET_BEGINNING);
    if (size < 0) {
        _ = Printf(dl, MSG_NOFILE, .{name});
        _ = dl.PrintFault(dl.IoErr(), null);
        return null;
    }
    const bytes: [*]u8 = @ptrCast(sys.AllocVec(@intCast(@max(size, 1)), exec.MEMF_ANY) orelse {
        _ = Printf(dl, MSG_NOMEMORY, .{ name, @as(u64, @intCast(size)) });
        return null;
    });
    const got = dl.Read(file, bytes, @intCast(size));
    if (got != size) {
        sys.FreeVec(bytes);
        _ = Printf(dl, MSG_NOFILE, .{name});
        _ = dl.PrintFault(dl.IoErr(), null);
        return null;
    }
    length.* = @intCast(size);
    return bytes;
}

fn time(sys: *ExecBase, dl: *DosBase, hb: *HTMLBase, tb: *TimerBase, name: [*:0]const u8, rounds: u32, tags: [*]const TagItem) void {
    var length: usize = 0;
    const started = now(tb);
    const bytes = readFile(sys, dl, name, &length) orelse return;
    defer sys.FreeVec(bytes);
    _ = Printf(dl, MSG_READ, .{ name, @as(u64, length), now(tb) - started });

    var best: u64 = ~@as(u64, 0);
    var total: u64 = 0;
    var kept: usize = 0;
    var document: ?*html.Document = null;
    var round: u32 = 0;
    while (round < rounds) : (round += 1) {
        if (document) |previous| hb.DisposeHTMLDocument(previous);
        const before = sys.AvailMem(exec.MEMF_ANY);
        const start = now(tb);
        document = hb.ParseHTMLTagList(bytes, length, tags) orelse {
            _ = Printf(dl, MSG_NOTMADE, .{name});
            return;
        };
        const took = now(tb) - start;
        kept = before -| sys.AvailMem(exec.MEMF_ANY);
        best = @min(best, took);
        total += took;
    }
    const made = document.?;
    defer hb.DisposeHTMLDocument(made);
    _ = Printf(dl, MSG_MADE, .{
        countNodes(made.node),
        made.charset,
        quirks_names[@min(made.quirks, quirks_names.len - 1)],
        best,
        total / rounds,
        @as(u64, rounds),
        @as(u64, kept / 1024),
    });
    if (made.xml_error != html.HTMLXE_OK) {
        _ = Printf(dl, MSG_XML, .{ @as(u64, made.xml_error), @as(u64, made.error_line), @as(u64, made.error_column) });
    }
}

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(lib);
    const dl: *DosBase = @ptrCast(lib);
    var argv: [3]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_ERROR;
    };
    defer dl.FreeArgs(rda);
    const rounds: u32 = if (argv[arg_rounds] != 0) @intCast(@max(1, @as(*const i32, @ptrFromInt(argv[arg_rounds])).*)) else 5;

    const html_lib = sys.OpenLibrary(html.HTMLNAME, html.HTML_VERSION) orelse {
        _ = Printf(dl, MSG_NOLIBRARY, .{ COMMAND_NAME, html.HTMLNAME });
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(html_lib);
    const hb: *HTMLBase = @ptrCast(html_lib);

    var timer_req: timer.TimeRequest = .{};
    if (sys.OpenDevice(sdk.interface.timer.NAME, timer.UNIT_MICROHZ, &timer_req.node, 0) != 0) return dos.RETURN_FAIL;
    defer sys.CloseDevice(&timer_req.node);
    const tb: *TimerBase = @ptrCast(timer_req.node.device.?);

    const tags = [_]TagItem{
        .{ .tag = html.HTMLA_XML, .data = @intFromBool(argv[arg_xml] != 0) },
        .{},
    };
    const names: [*]const usize = @ptrFromInt(argv[arg_file]);
    var i: usize = 0;
    while (names[i] != 0) : (i += 1) {
        if (sys.SetSignal(0, exec.SIGBREAKF_CTRL_C) & exec.SIGBREAKF_CTRL_C != 0) break;
        time(sys, dl, hb, tb, @ptrFromInt(names[i]), rounds, &tags);
    }
    return dos.RETURN_OK;
}
