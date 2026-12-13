// SPDX-License-Identifier: MIT
//! Capture: the display read back, as it is seen. Built against the SDK
//! only.
//!
//!   Capture TO/K,TIMES/K/N,DELAY/K/N,POINTER/S,SUMS/K/N
//!
//! On the machine's display - the first board rtg.library lists - it
//! opens a capture (`OpenDisplayCapture`) and reads it TIMES times (1
//! without it), DELAY ticks of a fiftieth of a second apart (50 without
//! it), into a picture of its own in RGB24. Each read says how many
//! rectangles changed since the one before, how many pixels they hold,
//! where they are, and how long the read took: the first has all of the
//! display, one of a still desktop none. POINTER lays the pointer into
//! the picture where it is seen.
//!
//! With TO the picture as the last read left it is written there as a
//! PPM file (P6), to compare with what the monitor shows. With SUMS the
//! picture as the last read left it is summed instead, in bands of that
//! many rows: a line with each band's first row and the sum of its
//! bytes, and one with the whole picture's - FNV-1a of 64 bits over its
//! red, green and blue bytes, row after row, which a PPM's pixels sum to
//! the same - so a picture is compared with one taken outside the
//! machine without the file leaving it. Ctrl-C stops between two reads.

const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const rtg = sdk.rtg;
const utility = sdk.utility;
const err = rtg.errors;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const RtgBase = sdk.interface.rtg.RtgBase;
const Printf = dos.stdio.Printf;
const FPrintf = dos.stdio.FPrintf;

pub const COMMAND_NAME = "Capture";
const VERSION_STRING = "\x00$VER: Capture 1.0 (12.12.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

const template = "TO/K,TIMES/K/N,DELAY/K/N,POINTER/S,SUMS/K/N";
const ARG_TO = 0;
const ARG_TIMES = 1;
const ARG_DELAY = 2;
const ARG_POINTER = 3;
const ARG_SUMS = 4;

const MSG_NOLIBRARY = "No %s\n";
const MSG_OLDLIBRARY = "rtg.library %lu.%lu reads no display back: 1.%lu or later is needed\n";

/// The revision of rtg.library that reads the display back.
const capture_revision = 55;
const MSG_NOBOARD = "No display board\n";
const MSG_NOCAPTURE = "%s cannot be read back: it is in no mode\n";
const MSG_NOMEMORY = "No memory for a picture of %lux%lu\n";
const MSG_OPENED = "Reading %s, %lux%lu\n";
const MSG_READ = "Read %lu: %ld rectangles, %lu pixels, %lu us\n";
const MSG_BOX = "  %ld,%ld %ldx%ld\n";
const MSG_FAILED = "Read %lu: %s\n";
const MSG_WROTE = "Wrote %s, %lux%lu\n";
const MSG_NOWRITE = "Could not write %s\n";
const MSG_BAND = "Rows %lu: %016lx\n";
const MSG_SUM = "Picture: %016lx\n";

/// FNV-1a's start and its prime, 64 bits.
const fnv_start: u64 = 0xCBF2_9CE4_8422_2325;
const fnv_prime: u64 = 0x0000_0100_0000_01B3;

/// Bytes added to an FNV-1a sum.
fn sum(start: u64, bytes: []const u8) u64 {
    var total = start;
    for (bytes) |byte| total = (total ^ byte) *% fnv_prime;
    return total;
}

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(lib);
    const dl: *DosBase = @ptrCast(lib);
    var argv: [5]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_ERROR;
    };
    defer dl.FreeArgs(rda);
    const times: u32 = if (argv[ARG_TIMES] != 0) @intCast(@max(1, @as(*const i32, @ptrFromInt(argv[ARG_TIMES])).*)) else 1;
    const delay: u32 = if (argv[ARG_DELAY] != 0) @intCast(@max(0, @as(*const i32, @ptrFromInt(argv[ARG_DELAY])).*)) else 50;
    const to: ?[*:0]const u8 = if (argv[ARG_TO] != 0) @ptrFromInt(argv[ARG_TO]) else null;
    const band_rows: u32 = if (argv[ARG_SUMS] != 0) @intCast(@max(0, @as(*const i32, @ptrFromInt(argv[ARG_SUMS])).*)) else 0;

    const rtg_lib = sys.OpenLibrary(rtg.RTGNAME, 1) orelse {
        _ = Printf(dl, MSG_NOLIBRARY, .{rtg.RTGNAME});
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(rtg_lib);
    if (rtg_lib.version == 1 and rtg_lib.revision < capture_revision) {
        _ = Printf(dl, MSG_OLDLIBRARY, .{ @as(u64, rtg_lib.version), @as(u64, rtg_lib.revision), @as(u64, capture_revision) });
        return dos.RETURN_FAIL;
    }
    const rb: *RtgBase = @ptrCast(rtg_lib);
    const board = rb.NextBoard(null) orelse {
        _ = dl.PutStr(MSG_NOBOARD);
        return dos.RETURN_FAIL;
    };
    var info: rtg.RtgBoardInfo = .{};
    _ = rb.GetBoardInfo(board, &info, @sizeOf(rtg.RtgBoardInfo));
    const name: [*:0]const u8 = info.name orelse "the board";

    const tags = [_]utility.TagItem{
        .{ .tag = rtg.RTGCA_Pointer, .data = @intFromBool(argv[ARG_POINTER] != 0) },
        .{},
    };
    const capture = rb.OpenDisplayCapture(board, &tags) orelse {
        _ = Printf(dl, MSG_NOCAPTURE, .{name});
        return dos.RETURN_FAIL;
    };
    defer rb.CloseDisplayCapture(capture);
    const width = capture.width;
    const height = capture.height;
    const bytes = @as(usize, width) * height * 3;
    const memory = sys.AllocVec(bytes, exec.MEMF_ANY | exec.MEMF_CLEAR) orelse {
        _ = Printf(dl, MSG_NOMEMORY, .{ @as(u64, width), @as(u64, height) });
        return dos.RETURN_FAIL;
    };
    defer sys.FreeVec(memory);
    const picture = rtg.Surface{ .pixels = @ptrCast(memory), .width = width, .height = height, .pitch = width * 3, .size_bytes = bytes, .format = .rgb24 };
    _ = Printf(dl, MSG_OPENED, .{ name, @as(u64, width), @as(u64, height) });

    var boxes: [rtg.RTG_CAPTURE_BOXES]rtg.RtgRect = undefined;
    var read: u32 = 0;
    var result: i32 = dos.RETURN_OK;
    while (read < times) : (read += 1) {
        if (read != 0) {
            if (dl.CheckSignal(exec.SIGBREAKF_CTRL_C) != 0) break;
            if (delay != 0) dl.Delay(delay);
        }
        const began = sys.UptimeUs();
        const count = rb.ReadDisplayCapture(capture, &picture, &boxes, 0);
        const took = sys.UptimeUs() - began;
        if (count < 0) {
            _ = Printf(dl, MSG_FAILED, .{ @as(u64, read + 1), rb.RtgErrorText(count) });
            result = dos.RETURN_ERROR;
            continue;
        }
        var area: u64 = 0;
        for (boxes[0..@intCast(count)]) |box| area += @as(u64, @intCast(box.width)) * @as(u64, @intCast(box.height));
        _ = Printf(dl, MSG_READ, .{ @as(u64, read + 1), @as(i64, count), area, took });
        for (boxes[0..@intCast(count)]) |box| _ = Printf(dl, MSG_BOX, .{ @as(i64, box.x), @as(i64, box.y), @as(i64, box.width), @as(i64, box.height) });
    }

    if (band_rows != 0) {
        const pixels: [*]const u8 = @ptrCast(memory);
        const row_bytes = @as(usize, width) * 3;
        var whole = fnv_start;
        var first: u32 = 0;
        while (first < height) : (first += band_rows) {
            const end = @min(first + band_rows, height);
            const band = pixels[@as(usize, first) * row_bytes .. @as(usize, end) * row_bytes];
            whole = sum(whole, band);
            _ = Printf(dl, MSG_BAND, .{ @as(u64, first), sum(fnv_start, band) });
        }
        _ = Printf(dl, MSG_SUM, .{whole});
    }

    if (to) |path| {
        const file = dl.Open(path, dos.MODE_NEWFILE) orelse {
            _ = Printf(dl, MSG_NOWRITE, .{path});
            return dos.RETURN_ERROR;
        };
        defer _ = dl.Close(file);
        _ = FPrintf(dl, file, "P6\n%lu %lu\n255\n", .{ @as(u64, width), @as(u64, height) });
        _ = dl.Flush(file);
        if (dl.Write(file, @ptrCast(memory), @intCast(bytes)) != @as(isize, @intCast(bytes))) {
            _ = Printf(dl, MSG_NOWRITE, .{path});
            return dos.RETURN_ERROR;
        }
        _ = Printf(dl, MSG_WROTE, .{ path, @as(u64, width), @as(u64, height) });
    }
    return result;
}
