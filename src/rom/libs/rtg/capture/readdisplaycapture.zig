// SPDX-License-Identifier: MPL-2.0
//! ReadDisplayCapture: what a capture reads, and the rectangles of it
//! that changed since its last read.
//!
//! Only the rectangles that changed are composed. Each is cut into bands
//! of rows, one for each core where it is large (`ShareWork`); a band of
//! the display is composed as `ComposeLines` composes the glass, with
//! what the capture asks laid over it (`linesWith`), and a band of a
//! buffer is copied from it with the films and the pointer laid over.
//! Where the caller's format is another, each row is made in the
//! picture's own in a row of the capture's scratch - one for each band -
//! and turned into the caller's (`_pixels.zig`).

const sdk = @import("sdk");
const exec = sdk.exec;
const rtg = sdk.rtg;
const err = rtg.errors;
const RtgBase = @import("../rtg.zig").RtgBase;
const boards = @import("../board/_board.zig");
const composer = @import("../compose/_compose.zig");
const flips = @import("../compose/_flip.zig");
const damages = @import("../compose/_damage.zig");
const pixels = @import("../compose/_pixels.zig");
const video = @import("../video/_video.zig");
const captures = @import("_capture.zig");

const Box = damages.Box;

/// The fewest pixels a rectangle has before it is composed on several
/// cores - below it, handing it out costs more than it saves - and the
/// most bands it is cut into, each with a scratch row of its own.
const smallest = 16384;
const most_parts = 16;

/// Reads a capture: the rectangles of its picture that changed since its
/// last read, into the caller's surface.
///
/// SYNOPSIS:
/// ```zig
/// fn ReadDisplayCapture(rb: *RtgBase, capture: *rtg.RtgCapture, into: *const rtg.Surface, boxes: ?[*]rtg.RtgRect, flags: u32) i32
/// ```
///
/// SINCE: 1.55. LVO -252.
///
/// INPUTS:
/// - `capture` - the capture.
/// - `into` - the caller's picture of it, at least the capture's `width`
///   by `height`: its pixels, kept from read to read - only what changed
///   is written - in the format of what is read or in one of
///   `RTGPIX_BGRA32`, `RTGPIX_RGBA32`, `RTGPIX_BGR24`, `RTGPIX_RGB24`,
///   `RTGPIX_RGB565`, `RTGPIX_ARGB1555`, `RTGPIX_GRAY8`, where that is
///   one of them too.
/// - `boxes` - where the rectangles that changed go, in the capture's
///   coordinates - its picture's top left is (0, 0): room for
///   `RTG_CAPTURE_BOXES`; null for none.
/// - `flags` - `RTGCRF_WHOLE`: all of the picture, as one rectangle,
///   whatever changed.
///
/// RESULT:
/// How many rectangles changed - 0 for a picture that is as it was,
/// nothing written - or below 0: `RTGERR_BAD_ARG` for a surface without
/// pixels, too small, or with rows shorter than the capture's;
/// `RTGERR_BAD_FORMAT` for a format the picture cannot be written in, or
/// a display whose pixels are not whole bytes; `RTGERR_NO_MODE` for a
/// display in no mode; `RTGERR_BOUNDS` for a capture of the whole
/// display, or a part of it, that the display's mode no longer holds,
/// or of a buffer whose memory is smaller than the capture now
/// (`SwapBitMapMemory`) - the capture is opened again, at the buffer's
/// size; `RTGERR_NO_DISPLAY` for a board that is gone, or a buffer that
/// was freed; `RTGERR_NO_MEMORY` for no room to turn the pixels in. An error
/// writes nothing and keeps what changed for the next read.
///
/// BEHAVIOR:
/// The first read of a capture has all of its picture; each after it has
/// what was drawn, shown, moved or changed over it since the one before
/// - a few rectangles, merged where there would be more than
/// `RTG_CAPTURE_BOXES` - and composes only those, from what the board
/// has as the read is made. A still screen gives 0.
///
/// What a capture of the display reads is what `ComposeLines` composes
/// for the glass, with the film of each video layer laid where the
/// picture has its key (or over the picture, for a layer over it), the
/// overlay over that and, asked for, the pointer over all - whoever lays
/// them on the glass. A screen that moves, comes to the front or flips to
/// its other buffer changes the rows it covers; another mode, a blank or
/// a mirror changes all of it. What a capture of a buffer reads is the
/// buffer, with the films and the pointer laid where they are seen with
/// the buffer at the capture's place (`MoveDisplayCapture`); a buffer
/// given other memory changes all of it, and a read of memory smaller
/// than the capture reads none of it.
///
/// A read is made while other tasks draw: what they draw meanwhile is in
/// this read or the next. A film is laid from the frame its layer shows
/// as the read is made: `ShowVideoFrame` waits for it, so a frame is
/// never given back while a read lays it.
///
/// CONTEXT:
/// - Waits: for the board's compose lock, while another task hands on,
///   moves the pointer, shows or exchanges a buffer's memory; on a board
///   flipped between frames, while a picture of it is made.
/// - Interrupts: no.
/// - Locks: takes the board's compose lock, and its capture lock, a
///   spinlock, for a moment. No spinlock may be held.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The rows the capture turns pixels in are allocated by the first read
/// that needs them, and freed with the capture. `into` and `boxes` stay
/// the caller's.
///
/// NOTES:
/// A read of all of a display of 1920 by 1080 composes eight megabytes;
/// one of a still desktop composes nothing. A recorder reads at its frame
/// rate and encodes the rectangles it is told.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `OpenDisplayCapture`, `MoveDisplayCapture`, `ComposeLines`,
/// `RefreshRect`, `SwapBitMapMemory`
///
/// EXAMPLES:
/// ```zig
/// var boxes: [rtg.RTG_CAPTURE_BOXES]rtg.RtgRect = undefined;
/// const frame = rtg.Surface{ .pixels = memory, .width = capture.width, .height = capture.height, .pitch = capture.width * 4, .format = .bgra32 };
/// const changed = rb.ReadDisplayCapture(capture, &frame, &boxes, 0);
/// if (changed > 0) encode(&frame, boxes[0..@intCast(changed)]);
/// ```
pub fn ReadDisplayCapture(rb: *RtgBase, capture: *rtg.RtgCapture, into: *const rtg.Surface, boxes: ?[*]rtg.RtgRect, flags: u32) i32 {
    const sys = rb.sys_base;
    const kept = captures.of(capture);
    const board = capture.board;
    const private = boards.privateOf(board);
    const width = capture.width;
    const height = capture.height;
    if (into.pixels == null or into.width < width or into.height < height) return err.RTGERR_BAD_ARG;

    // The compose lock, and on a board flipped between frames the read
    // lock - no copy lands in a band's buffer while the bands are read -
    // then the kept lock, the last: nothing that is laid is taken away
    // while it is read, and whoever takes it away holds no other.
    composer.obtain(rb, board);
    defer composer.release(rb, board);
    if (kept.kind == .display) flips.holdWrite(rb, board);
    defer if (kept.kind == .display) flips.letWrite(rb, board);
    sys.ObtainSemaphore(&private.kept_lock);
    defer sys.ReleaseSemaphore(&private.kept_lock);
    if (kept.gone or boards.dark(board)) return err.RTGERR_NO_DISPLAY;

    // What is read, in what format.
    var from_format: rtg.PixelFormat = undefined;
    var from_bytes: u32 = undefined;
    var from_pixels: ?[*]const u8 = null;
    var from_pitch: u32 = 0;
    switch (kept.kind) {
        .display => {
            const state = composer.stateOf(board);
            if (private.mode == null) return err.RTGERR_NO_MODE;
            if (state.bytes == 0) return err.RTGERR_BAD_FORMAT;
            if (capture.flags & rtg.RTGCF_WHOLE != 0 and (state.width != width or state.height != height)) return err.RTGERR_BOUNDS;
            if (capture.left < 0 or capture.top < 0) return err.RTGERR_BOUNDS;
            if (@as(i64, capture.left) + width > state.width or @as(i64, capture.top) + height > state.height) return err.RTGERR_BOUNDS;
            from_format = state.format;
            from_bytes = state.bytes;
        },
        .buffer => {
            // Its memory and the shape of it, taken once for the whole
            // read: it changes only under the compose lock held here
            // (`SwapBitMapMemory`), and memory smaller than the capture
            // is not read past.
            const bitmap = capture.bitmap.?;
            if (!composer.takes(rb, bitmap.format)) return err.RTGERR_BAD_FORMAT;
            if (bitmap.width < width or bitmap.height < height) return err.RTGERR_BOUNDS;
            from_pixels = bitmap.pixels orelse return err.RTGERR_BOUNDS;
            from_pitch = bitmap.pitch;
            from_format = bitmap.format;
            from_bytes = rb.iface().RtgFormatBits(@intFromEnum(bitmap.format)) / 8;
        },
    }
    const same = into.format == from_format;
    if (!same and !(pixels.known(into.format) and pixels.known(from_format))) return err.RTGERR_BAD_FORMAT;
    const into_bytes = if (same) from_bytes else pixels.bytesOf(into.format);
    if (into.pitch < @as(u64, width) * into_bytes) return err.RTGERR_BAD_ARG;
    if (into.size_bytes != 0 and @as(u64, height - 1) * into.pitch + @as(u64, width) * into_bytes > into.size_bytes) return err.RTGERR_BAD_ARG;
    // A row of the picture's own for each band, where it is turned.
    const scratch_row = @as(usize, width) * 4;
    if (!same and kept.scratch == null) {
        const bytes = scratch_row * most_parts;
        const memory = sys.AllocVec(bytes, exec.MEMF_ANY) orelse return err.RTGERR_NO_MEMORY;
        kept.scratch = @ptrCast(memory);
        kept.scratch_bytes = bytes;
    }

    // What changed, taken: what changes from here on is the next read's.
    sys.AcquireLock(&private.capture_lock);
    var changed = kept.damage;
    kept.damage = .{};
    const left = capture.left;
    const top = capture.top;
    sys.ReleaseLock(&private.capture_lock);
    if (flags & rtg.RTGCRF_WHOLE != 0) {
        changed = .{};
        changed.add(captures.wholeOf(capture));
    }

    var job = Job{
        .rb = rb,
        .board = board,
        .kept = kept,
        .box = undefined,
        .into = into,
        .into_bytes = into_bytes,
        .from_format = from_format,
        .from_bytes = from_bytes,
        .from_pixels = from_pixels,
        .from_pitch = from_pitch,
        .same = same,
        .left = left,
        .top = top,
        .pointer = capture.flags & rtg.RTGCF_POINTER != 0,
        .scratch_row = scratch_row,
    };
    for (changed.list()) |box| {
        if (box.isEmpty()) continue;
        job.box = box;
        const parts: u32 = @intCast(@min(box.area() / smallest, most_parts));
        if (parts > 1) {
            _ = sys.ShareWork(&jobPart, &job, parts);
        } else {
            job.run(0, 1);
        }
    }

    const count = changed.list().len;
    if (boxes) |list| {
        for (changed.list(), 0..) |box, i| list[i] = captures.rectOf(box);
    }
    return @intCast(count);
}

/// A rectangle of a capture made, in parts on several cores.
const Job = struct {
    rb: *RtgBase,
    board: *rtg.RtgBoard,
    kept: *captures.Capture,
    /// The rectangle, in the capture's coordinates.
    box: Box,
    into: *const rtg.Surface,
    into_bytes: u32,
    from_format: rtg.PixelFormat,
    from_bytes: u32,
    /// The buffer read, for a capture of one: its first row, and the
    /// bytes from one row to the next.
    from_pixels: ?[*]const u8,
    from_pitch: u32,
    /// Whether the caller's format is the picture's.
    same: bool,
    /// Where the capture's picture lies on the display.
    left: i32,
    top: i32,
    pointer: bool,
    scratch_row: usize,

    /// Part `part` of `parts`: its share of the rectangle's rows.
    fn run(job: *const Job, part: u32, parts: u32) void {
        const rows = job.box.end - job.box.top;
        const from = job.box.top + @as(u32, @intCast(@as(u64, rows) * part / parts));
        const end = job.box.top + @as(u32, @intCast(@as(u64, rows) * (part + 1) / parts));
        if (from >= end) return;
        const scratch: ?[*]u8 = if (job.kept.scratch) |memory| memory + @as(usize, part) * job.scratch_row else null;
        switch (job.kept.kind) {
            .display => job.display(from, end, scratch),
            .buffer => {
                var y = from;
                while (y < end) : (y += 1) job.bufferRow(y, scratch);
            },
        }
    }

    /// The caller's row `y`, at the rectangle's left edge.
    fn intoAt(job: *const Job, y: u32) [*]u8 {
        return job.into.pixels.? + @as(usize, y) * job.into.pitch + @as(usize, job.box.left) * job.into_bytes;
    }

    /// Rows of a capture of the display: composed straight into the
    /// caller's picture, or a row at a time into the scratch row and
    /// turned.
    fn display(job: *const Job, from: u32, end: u32, scratch: ?[*]u8) void {
        const columns = job.box.right - job.box.left;
        const over = composer.Over{ .overlay = true, .pointer = job.pointer, .video = true };
        const x = job.left + @as(i32, @intCast(job.box.left));
        if (job.same) {
            const area = rtg.RtgRect{ .x = x, .y = job.top + @as(i32, @intCast(from)), .width = @intCast(columns), .height = @intCast(end - from) };
            _ = composer.linesWith(job.rb, job.board, &area, job.intoAt(from), job.into.pitch, over);
            return;
        }
        const row = scratch.?;
        var y = from;
        while (y < end) : (y += 1) {
            const area = rtg.RtgRect{ .x = x, .y = job.top + @as(i32, @intCast(y)), .width = @intCast(columns), .height = 1 };
            _ = composer.linesWith(job.rb, job.board, &area, row, @intCast(job.scratch_row), over);
            pixels.convertRow(job.from_format, row, job.into.format, job.intoAt(y), columns);
        }
    }

    /// A row of a capture of a buffer: copied from it, the films and the
    /// pointer laid over where they are seen, and turned where the
    /// caller's format is another.
    fn bufferRow(job: *const Job, y: u32, scratch: ?[*]u8) void {
        const sys = job.rb.sys_base;
        const columns = job.box.right - job.box.left;
        const out = if (job.same) job.intoAt(y) else scratch.?;
        const source = job.from_pixels.? + @as(usize, y) * job.from_pitch + @as(usize, job.box.left) * job.from_bytes;
        sys.CopyMem(source, out, @as(usize, columns) * job.from_bytes);

        const private = boards.privateOf(job.board);
        const map = video.Map{ .dx = job.left, .dy = job.top };
        var node = private.video_list.first();
        while (node) |n| : (node = n.next()) video.layRow(video.ofNode(n), job.from_format, map, y, job.box.left, columns, out);
        if (job.pointer and job.board.info.flags & rtg.boards.RTGBF_POINTER != 0) {
            const area = rtg.RtgRect{ .x = @intCast(job.box.left), .y = @intCast(y), .width = @intCast(columns), .height = 1 };
            const target = composer.Target{ .first = out, .stride = 0 };
            composer.lay(job.from_format, job.from_bytes, job.board.pointer, job.board.pointer_x -| job.left, job.board.pointer_y -| job.top, &area, target);
        }
        if (!job.same) pixels.convertRow(job.from_format, out, job.into.format, job.intoAt(y), columns);
    }
};

/// A part of a read, on whichever core exec gave it to. It takes no lock:
/// the reader holds the compose lock for it.
fn jobPart(data: ?*anyopaque, part: u32, parts: u32) callconv(.c) void {
    const job: *const Job = @ptrCast(@alignCast(data.?));
    job.run(part, parts);
}

// --- tests (host: ./zig build test) -----------------------------------------

const fixture = @import("../_testing.zig");
const std = fixture.std;
const testing = fixture.testing;
const utility = fixture.utility;
const TagItem = fixture.TagItem;

const rgb565 = @intFromEnum(rtg.PixelFormat.rgb565);

/// A surface of RGB565 pixels over `memory`, `width` by `height`.
fn surfaceOf(memory: []u16, width: u32, height: u32) rtg.Surface {
    return .{ .pixels = @ptrCast(memory.ptr), .width = width, .height = height, .pitch = width * 2, .size_bytes = memory.len * 2, .format = .rgb565 };
}

/// How many pixels of a read picture differ from the composed one.
fn differences(a: []const u16, b: []const u16) usize {
    var count: usize = 0;
    for (a, b) |one, other| count += @intFromBool(one != other);
    return count;
}

test "draws give their rectangles, a still screen none, and two captures keep their own" {
    const rb = try fixture.setUp();
    defer fixture.kexec.deinit();
    const lib = fixture.base(rb);
    const board = try fixture.makeComposed(rb, 16, 12, 0);
    const picture = lib.AllocBitMap(board, 16, 12, rgb565, rtg.bitmaps.RTGBMF_DISPLAYABLE).?;
    fixture.paint(picture, 1);
    try testing.expectEqual(err.RTGERR_OK, lib.ShowBitMap(board, picture));

    const first = lib.OpenDisplayCapture(board, null) orelse return error.NoCapture;
    var memory: [16 * 12]u16 = @splat(0);
    const frame = surfaceOf(&memory, 16, 12);
    var boxes: [rtg.RTG_CAPTURE_BOXES]rtg.RtgRect = undefined;
    // The first read: all of it, the picture as it is.
    try testing.expectEqual(@as(i32, 1), lib.ReadDisplayCapture(first, &frame, &boxes, 0));
    try testing.expectEqual(rtg.RtgRect{ .width = 16, .height = 12 }, boxes[0]);
    try testing.expectEqual(fixture.painted(1, 5, 7), memory[7 * 16 + 5]);
    // Nothing drawn: nothing changed, nothing written.
    memory[0] = 0xAAAA;
    try testing.expectEqual(@as(i32, 0), lib.ReadDisplayCapture(first, &frame, &boxes, 0));
    try testing.expectEqual(@as(u16, 0xAAAA), memory[0]);
    memory[0] = fixture.painted(1, 0, 0);

    // A second capture opened now has all of it at its first read; the
    // first goes on with what changed since its own.
    const second = lib.OpenDisplayCapture(board, null) orelse return error.NoCapture;
    fixture.poke(picture, 3, 4, fixture.white);
    _ = lib.RefreshRect(picture, &.{ .x = 3, .y = 4, .width = 1, .height = 1 });
    try testing.expectEqual(@as(i32, 1), lib.ReadDisplayCapture(first, &frame, &boxes, 0));
    try testing.expectEqual(rtg.RtgRect{ .x = 3, .y = 4, .width = 1, .height = 1 }, boxes[0]);
    try testing.expectEqual(fixture.white, memory[4 * 16 + 3]);
    var other: [16 * 12]u16 = @splat(0);
    const other_frame = surfaceOf(&other, 16, 12);
    try testing.expectEqual(@as(i32, 1), lib.ReadDisplayCapture(second, &other_frame, &boxes, 0));
    try testing.expectEqual(rtg.RtgRect{ .width = 16, .height = 12 }, boxes[0]);
    try testing.expectEqualSlices(u16, &memory, &other);
    try testing.expectEqual(@as(i32, 0), lib.ReadDisplayCapture(second, &other_frame, &boxes, 0));

    // Two draws far apart are two rectangles, to each capture.
    _ = lib.RefreshRect(picture, &.{ .x = 0, .y = 0, .width = 2, .height = 2 });
    _ = lib.RefreshRect(picture, &.{ .x = 12, .y = 9, .width = 3, .height = 2 });
    try testing.expectEqual(@as(i32, 2), lib.ReadDisplayCapture(first, &frame, &boxes, 0));
    try testing.expectEqual(rtg.RtgRect{ .x = 12, .y = 9, .width = 3, .height = 2 }, boxes[1]);
    try testing.expectEqual(@as(i32, 2), lib.ReadDisplayCapture(second, &other_frame, null, 0));
    // Asked for, all of it again.
    try testing.expectEqual(@as(i32, 1), lib.ReadDisplayCapture(second, &other_frame, &boxes, rtg.RTGCRF_WHOLE));
    try testing.expectEqual(rtg.RtgRect{ .width = 16, .height = 12 }, boxes[0]);

    // A part of the display, in its own coordinates; a buffer shown
    // whole changes all of it.
    const box = rtg.RtgRect{ .x = 8, .y = 6, .width = 4, .height = 3 };
    const part = lib.OpenDisplayCapture(board, &[_]TagItem{ .{ .tag = rtg.RTGCA_Box, .data = @intFromPtr(&box) }, .{} }) orelse return error.NoCapture;
    var small: [4 * 3]u16 = @splat(0);
    const small_frame = surfaceOf(&small, 4, 3);
    try testing.expectEqual(@as(i32, 1), lib.ReadDisplayCapture(part, &small_frame, &boxes, 0));
    try testing.expectEqual(fixture.painted(1, 8, 6), small[0]);
    try testing.expectEqual(fixture.painted(1, 11, 8), small[11]);
    _ = lib.RefreshRect(picture, &.{ .x = 10, .y = 7, .width = 6, .height = 5 });
    try testing.expectEqual(@as(i32, 1), lib.ReadDisplayCapture(part, &small_frame, &boxes, 0));
    try testing.expectEqual(rtg.RtgRect{ .x = 2, .y = 1, .width = 2, .height = 2 }, boxes[0]);
    // Moved: all of it, from its new place; past the display, refused.
    try testing.expectEqual(err.RTGERR_BOUNDS, lib.MoveDisplayCapture(part, 13, 0));
    try testing.expectEqual(err.RTGERR_OK, lib.MoveDisplayCapture(part, 0, 0));
    try testing.expectEqual(@as(i32, 1), lib.ReadDisplayCapture(part, &small_frame, &boxes, 0));
    try testing.expectEqual(fixture.painted(1, 1, 2), small[2 * 4 + 1]);

    // Another buffer shown: all of it changed.
    const next = lib.AllocBitMap(board, 16, 12, rgb565, rtg.bitmaps.RTGBMF_DISPLAYABLE).?;
    fixture.paint(next, 2);
    try testing.expectEqual(err.RTGERR_OK, lib.ShowBitMap(board, next));
    try testing.expectEqual(@as(i32, 1), lib.ReadDisplayCapture(first, &frame, &boxes, 0));
    try testing.expectEqual(rtg.RtgRect{ .width = 16, .height = 12 }, boxes[0]);
    try testing.expectEqual(fixture.painted(2, 3, 4), memory[4 * 16 + 3]);

    // A surface too small, or with no pixels, is refused, and what
    // changed is kept for the next read.
    _ = lib.RefreshRect(next, &.{ .x = 1, .y = 1, .width = 1, .height = 1 });
    const narrow = surfaceOf(&small, 4, 3);
    try testing.expectEqual(err.RTGERR_BAD_ARG, lib.ReadDisplayCapture(first, &narrow, &boxes, 0));
    try testing.expectEqual(err.RTGERR_BAD_ARG, lib.ReadDisplayCapture(first, &rtg.Surface{ .width = 16, .height = 12 }, &boxes, 0));
    const pens = rtg.Surface{ .pixels = @ptrCast(&memory), .width = 16, .height = 12, .pitch = 32, .format = .indexed8 };
    try testing.expectEqual(err.RTGERR_BAD_FORMAT, lib.ReadDisplayCapture(first, &pens, &boxes, 0));
    try testing.expectEqual(@as(i32, 1), lib.ReadDisplayCapture(first, &frame, &boxes, 0));

    lib.CloseDisplayCapture(part);
    lib.CloseDisplayCapture(second);
    lib.CloseDisplayCapture(first);
    try testing.expectEqual(err.RTGERR_OK, lib.ShowBitMap(board, null));
    lib.FreeBitMap(next);
    lib.FreeBitMap(picture);
    fixture.driverBase(rb).DeleteBoard(board);
    try fixture.tearDown(rb);
}

test "the picture read is the one ComposeLines makes, with the pointer where it is asked for" {
    const rb = try fixture.setUp();
    defer fixture.kexec.deinit();
    const lib = fixture.base(rb);
    // A board whose display lays its own pointer: the glass has it, the
    // picture the library composes does not.
    const board = try fixture.makeDisplay(rb, 16, 12);
    const picture = lib.AllocBitMap(board, 16, 12, rgb565, rtg.bitmaps.RTGBMF_DISPLAYABLE).?;
    fixture.paint(picture, 3);
    try testing.expectEqual(err.RTGERR_OK, lib.ShowBitMap(board, picture));
    var pointer_pixels = [_]u32{ fixture.rgba(0xFF0000FF), fixture.rgba(0x12345600), fixture.rgba(0x00FF00FF) };
    const image = rtg.Surface{ .pixels = @ptrCast(&pointer_pixels), .width = 3, .height = 1, .pitch = 12, .format = .rgba32 };
    try testing.expectEqual(err.RTGERR_OK, lib.SetBoardPointer(board, &image, 0, 0));
    lib.MoveBoardPointer(board, 5, 4);
    try testing.expectEqual(err.RTGERR_OK, lib.ShowBoardPointer(board, true));

    const plain = lib.OpenDisplayCapture(board, null) orelse return error.NoCapture;
    const with = lib.OpenDisplayCapture(board, &[_]TagItem{ .{ .tag = rtg.RTGCA_Pointer, .data = 1 }, .{} }) orelse return error.NoCapture;
    var composed: [16 * 12]u16 = undefined;
    try testing.expectEqual(err.RTGERR_OK, fixture.driverBase(rb).ComposeLines(board, &.{ .width = 16, .height = 12 }, @ptrCast(&composed), 32));
    var without_pointer: [16 * 12]u16 = undefined;
    var with_pointer: [16 * 12]u16 = undefined;
    _ = lib.ReadDisplayCapture(plain, &surfaceOf(&without_pointer, 16, 12), null, 0);
    _ = lib.ReadDisplayCapture(with, &surfaceOf(&with_pointer, 16, 12), null, 0);
    try testing.expectEqualSlices(u16, &composed, &without_pointer);
    // The pointer's two opaque pixels, nothing else.
    try testing.expectEqual(@as(usize, 2), differences(&composed, &with_pointer));
    try testing.expectEqual(fixture.red, with_pointer[4 * 16 + 5]);
    try testing.expectEqual(fixture.painted(3, 6, 4), with_pointer[4 * 16 + 6]);
    try testing.expectEqual(fixture.green, with_pointer[4 * 16 + 7]);

    // Moved: where it was and where it is, for the capture that lays it.
    var boxes: [rtg.RTG_CAPTURE_BOXES]rtg.RtgRect = undefined;
    lib.MoveBoardPointer(board, 9, 8);
    try testing.expectEqual(@as(i32, 0), lib.ReadDisplayCapture(plain, &surfaceOf(&without_pointer, 16, 12), &boxes, 0));
    try testing.expectEqual(@as(i32, 2), lib.ReadDisplayCapture(with, &surfaceOf(&with_pointer, 16, 12), &boxes, 0));
    try testing.expectEqual(fixture.painted(3, 5, 4), with_pointer[4 * 16 + 5]);
    try testing.expectEqual(fixture.red, with_pointer[8 * 16 + 9]);
    // Hidden: where it was.
    try testing.expectEqual(err.RTGERR_OK, lib.ShowBoardPointer(board, false));
    try testing.expectEqual(@as(i32, 1), lib.ReadDisplayCapture(with, &surfaceOf(&with_pointer, 16, 12), &boxes, 0));
    try testing.expectEqualSlices(u16, &composed, &with_pointer);

    // Into another format: each pixel turned, the same picture.
    var wide: [16 * 12]u32 = undefined;
    const bgra = rtg.Surface{ .pixels = @ptrCast(&wide), .width = 16, .height = 12, .pitch = 64, .format = .bgra32 };
    try testing.expectEqual(@as(i32, 1), lib.ReadDisplayCapture(plain, &bgra, &boxes, rtg.RTGCRF_WHOLE));
    var turned: [16 * 12]u32 = undefined;
    pixels.convertRow(.rgb565, @ptrCast(&composed), .bgra32, @ptrCast(&turned), 16 * 12);
    try testing.expectEqualSlices(u32, &turned, &wide);

    lib.CloseDisplayCapture(with);
    lib.CloseDisplayCapture(plain);
    try testing.expectEqual(err.RTGERR_OK, lib.ShowBitMap(board, null));
    lib.FreeBitMap(picture);
    fixture.driverBase(rb).DeleteBoard(board);
    try fixture.tearDown(rb);
}

test "a capture of a window's own buffer reads it covered or not, with the pointer where the window is" {
    const rb = try fixture.setUp();
    defer fixture.kexec.deinit();
    const lib = fixture.base(rb);
    const board = try fixture.makeComposed(rb, 16, 12, 0);
    const screen = lib.AllocBitMap(board, 16, 12, rgb565, rtg.bitmaps.RTGBMF_DISPLAYABLE).?;
    fixture.paint(screen, 1);
    try testing.expectEqual(err.RTGERR_OK, lib.ShowBitMap(board, screen));
    // A window's own buffer, which a hook copies on to the screen - here
    // nothing does: the window is covered.
    const window = lib.AllocBitMap(board, 6, 4, rgb565, 0).?;
    fixture.paint(window, 2);
    var told = fixture.Told{};
    var hook = utility.Hook{ .entry = &fixture.Told.hear, .data = &told };
    window.watch = &hook;

    const display = lib.OpenDisplayCapture(board, null) orelse return error.NoCapture;
    const own = lib.OpenDisplayCapture(board, &[_]TagItem{ .{ .tag = rtg.RTGCA_BitMap, .data = @intFromPtr(window) }, .{ .tag = rtg.RTGCA_Pointer, .data = 1 }, .{} }) orelse return error.NoCapture;
    var seen: [16 * 12]u16 = undefined;
    var read: [6 * 4]u16 = undefined;
    var boxes: [rtg.RTG_CAPTURE_BOXES]rtg.RtgRect = undefined;
    _ = lib.ReadDisplayCapture(display, &surfaceOf(&seen, 16, 12), null, 0);
    try testing.expectEqual(@as(i32, 1), lib.ReadDisplayCapture(own, &surfaceOf(&read, 6, 4), &boxes, 0));
    for (read, 0..) |pixel, i| try testing.expectEqual(fixture.painted(2, @intCast(i % 6), @intCast(i / 6)), pixel);

    // Drawn in: the hook hears of it, the capture of the buffer has the
    // rectangle, the display's has nothing.
    fixture.poke(window, 1, 2, fixture.blue);
    _ = lib.RefreshRect(window, &.{ .x = 1, .y = 2, .width = 1, .height = 1 });
    try testing.expectEqual(@as(u32, 1), told.calls);
    try testing.expectEqual(@as(i32, 0), lib.ReadDisplayCapture(display, &surfaceOf(&seen, 16, 12), &boxes, 0));
    try testing.expectEqual(@as(i32, 1), lib.ReadDisplayCapture(own, &surfaceOf(&read, 6, 4), &boxes, 0));
    try testing.expectEqual(rtg.RtgRect{ .x = 1, .y = 2, .width = 1, .height = 1 }, boxes[0]);
    try testing.expectEqual(fixture.blue, read[2 * 6 + 1]);

    // The window seen at (4, 3): the pointer at (6, 5) lands on its
    // (2, 2), for the capture that lays it.
    try testing.expectEqual(err.RTGERR_OK, lib.MoveDisplayCapture(own, 4, 3));
    var pointer_pixels = [_]u32{fixture.rgba(0xFF0000FF)};
    const image = rtg.Surface{ .pixels = @ptrCast(&pointer_pixels), .width = 1, .height = 1, .pitch = 4, .format = .rgba32 };
    try testing.expectEqual(err.RTGERR_OK, lib.SetBoardPointer(board, &image, 0, 0));
    lib.MoveBoardPointer(board, 6, 5);
    try testing.expectEqual(err.RTGERR_OK, lib.ShowBoardPointer(board, true));
    try testing.expect(lib.ReadDisplayCapture(own, &surfaceOf(&read, 6, 4), &boxes, 0) >= 1);
    try testing.expectEqual(fixture.red, read[2 * 6 + 2]);
    try testing.expectEqual(fixture.painted(2, 3, 2), read[2 * 6 + 3]);
    lib.MoveBoardPointer(board, 7, 5);
    try testing.expectEqual(@as(i32, 1), lib.ReadDisplayCapture(own, &surfaceOf(&read, 6, 4), &boxes, 0));
    try testing.expectEqual(rtg.RtgRect{ .x = 2, .y = 2, .width = 2, .height = 1 }, boxes[0]);
    try testing.expectEqual(fixture.painted(2, 2, 2), read[2 * 6 + 2]);
    try testing.expectEqual(fixture.red, read[2 * 6 + 3]);

    // Freed: the capture reads it no more.
    window.watch = null;
    lib.FreeBitMap(window);
    try testing.expect(own.bitmap == null);
    try testing.expectEqual(err.RTGERR_NO_DISPLAY, lib.ReadDisplayCapture(own, &surfaceOf(&read, 6, 4), &boxes, 0));

    lib.CloseDisplayCapture(own);
    lib.CloseDisplayCapture(display);
    try testing.expectEqual(err.RTGERR_OK, lib.ShowBitMap(board, null));
    lib.FreeBitMap(screen);
    fixture.driverBase(rb).DeleteBoard(board);
    try fixture.tearDown(rb);
}

test "a film on a video layer is laid where the picture has the key, and its frames and moves change it" {
    const rb = try fixture.setUp();
    defer fixture.kexec.deinit();
    const lib = fixture.base(rb);
    const board = try fixture.makeDisplay(rb, 16, 12);
    const picture = lib.AllocBitMap(board, 16, 12, rgb565, rtg.bitmaps.RTGBMF_DISPLAYABLE).?;
    // The key, 0x080008, in RGB565; a red bar across the top row.
    const key: u16 = 0x0801;
    fixture.flood(picture, key);
    var x: u32 = 0;
    while (x < 16) : (x += 1) fixture.poke(picture, x, 0, fixture.red);
    try testing.expectEqual(err.RTGERR_OK, lib.ShowBitMap(board, picture));
    const layer = lib.OpenVideoLayer(board, null) orelse return error.NoLayer;
    try testing.expectEqual(@as(u32, 0x0008_0008), layer.key);

    const capture = lib.OpenDisplayCapture(board, null) orelse return error.NoCapture;
    var seen: [16 * 12]u16 = undefined;
    var boxes: [rtg.RTG_CAPTURE_BOXES]rtg.RtgRect = undefined;
    _ = lib.ReadDisplayCapture(capture, &surfaceOf(&seen, 16, 12), null, 0);
    // No frame yet: the key as it is.
    try testing.expectEqual(key, seen[5 * 16 + 5]);

    // A white frame of four by four, NV12, in a place of eight by eight
    // at (0, 0): the place and the frame changed.
    var luma: [16]u8 = @splat(235);
    var chroma: [8]u8 = @splat(128);
    const white = rtg.RtgYuv{ .y = &luma, .cb = &chroma, .y_pitch = 4, .c_pitch = 4 };
    try testing.expectEqual(err.RTGERR_OK, lib.MoveVideoLayer(layer, &.{ .width = 8, .height = 8 }));
    try testing.expectEqual(@as(i32, 0), lib.ReadDisplayCapture(capture, &surfaceOf(&seen, 16, 12), &boxes, 0));
    try testing.expectEqual(err.RTGERR_OK, lib.ShowVideoFrame(layer, &white, &.{ .width = 4, .height = 4 }));
    try testing.expectEqual(@as(i32, 1), lib.ReadDisplayCapture(capture, &surfaceOf(&seen, 16, 12), &boxes, 0));
    try testing.expectEqual(rtg.RtgRect{ .width = 8, .height = 8 }, boxes[0]);
    // In the place where the picture has the key, the film; the red bar
    // over it is the picture's; past the place, the key.
    try testing.expectEqual(fixture.white, seen[5 * 16 + 5]);
    try testing.expectEqual(fixture.red, seen[0 * 16 + 3]);
    try testing.expectEqual(key, seen[5 * 16 + 9]);

    // Moved: where it was and where it is.
    try testing.expectEqual(err.RTGERR_OK, lib.MoveVideoLayer(layer, &.{ .x = 8, .y = 4, .width = 8, .height = 8 }));
    try testing.expectEqual(@as(i32, 1), lib.ReadDisplayCapture(capture, &surfaceOf(&seen, 16, 12), &boxes, 0));
    try testing.expectEqual(key, seen[5 * 16 + 5]);
    try testing.expectEqual(fixture.white, seen[5 * 16 + 9]);
    // Nothing shown, then closed: the key again.
    try testing.expectEqual(err.RTGERR_OK, lib.ShowVideoFrame(layer, null, null));
    try testing.expectEqual(@as(i32, 1), lib.ReadDisplayCapture(capture, &surfaceOf(&seen, 16, 12), &boxes, 0));
    try testing.expectEqual(key, seen[5 * 16 + 9]);
    try testing.expectEqual(err.RTGERR_OK, lib.ShowVideoFrame(layer, &white, &.{ .width = 4, .height = 4 }));
    lib.CloseVideoLayer(layer);
    try testing.expect(lib.ReadDisplayCapture(capture, &surfaceOf(&seen, 16, 12), &boxes, 0) >= 1);
    try testing.expectEqual(key, seen[5 * 16 + 9]);

    lib.CloseDisplayCapture(capture);
    try testing.expectEqual(err.RTGERR_OK, lib.ShowBitMap(board, null));
    lib.FreeBitMap(picture);
    fixture.driverBase(rb).DeleteBoard(board);
    try fixture.tearDown(rb);
}

test "a large read is shared over the cores and gives the same picture" {
    const rb = try fixture.setUp();
    defer fixture.kexec.deinit();
    const lib = fixture.base(rb);
    const board = try fixture.makeComposed(rb, 256, 128, 0);
    // The buffer's pixels the test's own: more than the tests' machine
    // has.
    const shown = try testing.allocator.alloc(u16, 256 * 128);
    defer testing.allocator.free(shown);
    const described = rtg.RtgBitMap{ .pixels = @ptrCast(shown.ptr), .width = 256, .height = 128, .pitch = 512, .format = .rgb565, .flags = rtg.bitmaps.RTGBMF_DISPLAYABLE };
    const picture = lib.AttachBitMap(board, &described).?;
    var y: u32 = 0;
    while (y < 128) : (y += 1) {
        var x: u32 = 0;
        while (x < 256) : (x += 1) fixture.poke(picture, x, y, @intCast((y * 256 + x) & 0xFFFF));
    }
    try testing.expectEqual(err.RTGERR_OK, lib.ShowBitMap(board, picture));
    const capture = lib.OpenDisplayCapture(board, null) orelse return error.NoCapture;
    const memory = try testing.allocator.alloc(u16, 256 * 128);
    defer testing.allocator.free(memory);
    try testing.expectEqual(@as(i32, 1), lib.ReadDisplayCapture(capture, &surfaceOf(memory, 256, 128), null, 0));
    for (memory, 0..) |pixel, i| try testing.expectEqual(@as(u16, @intCast(i & 0xFFFF)), pixel);
    // Turned on the way, a scratch row for each part.
    const wide = try testing.allocator.alloc(u8, 256 * 128 * 3);
    defer testing.allocator.free(wide);
    const rgb = rtg.Surface{ .pixels = wide.ptr, .width = 256, .height = 128, .pitch = 256 * 3, .format = .rgb24 };
    try testing.expectEqual(@as(i32, 1), lib.ReadDisplayCapture(capture, &rgb, null, rtg.RTGCRF_WHOLE));
    const last = pixels.colourAt(.rgb24, wide.ptr + (127 * 256 + 255) * 3);
    const want = pixels.colourAt(.rgb565, @ptrCast(&memory[127 * 256 + 255]));
    try testing.expectEqual(want, last);
    lib.CloseDisplayCapture(capture);
    try testing.expectEqual(err.RTGERR_OK, lib.ShowBitMap(board, null));
    lib.FreeBitMap(picture);
    fixture.driverBase(rb).DeleteBoard(board);
    try fixture.tearDown(rb);
}
