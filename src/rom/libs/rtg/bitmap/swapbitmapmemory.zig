// SPDX-License-Identifier: MPL-2.0
//! SwapBitMapMemory: two buffers exchange their memory and its shape in
//! one step, under the locks a show and a capture's read are made under,
//! so nothing of the library sees one buffer with half of the other's.

const sdk = @import("sdk");
const rtg = sdk.rtg;
const RtgBase = @import("../rtg.zig").RtgBase;
const err = rtg.errors;
const bm_flags = rtg.bitmaps;
const boards = @import("../board/_board.zig");
const composer = @import("../compose/_compose.zig");
const captures = @import("../capture/_capture.zig");
const engine = @import("../engine/_engine.zig");

/// The flags that say what memory a buffer is over, which go with it.
const memory_flags = bm_flags.PIXMAPF_SCREEN | bm_flags.PIXMAPF_MEMORY |
    bm_flags.RTGBMF_DISPLAYABLE | bm_flags.RTGBMF_BOARD_MEMORY |
    bm_flags.RTGBMF_ATTACHED | bm_flags.RTGBMF_CACHED;

/// Exchanges two buffers' memory and its shape.
///
/// SYNOPSIS:
/// ```zig
/// fn SwapBitMapMemory(rb: *RtgBase, bitmap: *rtg.RtgBitMap, other: *rtg.RtgBitMap) i32
/// ```
///
/// SINCE: 1.56. LVO -264.
///
/// INPUTS:
/// - `bitmap` - a buffer: one `AllocBitMap` or `AttachBitMap` made.
/// - `other` - another of the same board and format.
///
/// RESULT:
/// `RTGERR_OK`, also for a buffer given as both; `RTGERR_BAD_ARG` for
/// a buffer without pixels, or two of different boards;
/// `RTGERR_BAD_FORMAT` for two of different formats; `RTGERR_IN_USE`
/// while the board shows either. On anything but `RTGERR_OK` both are
/// as they were.
///
/// BEHAVIOR:
/// Each buffer takes the other's memory and its shape: `pixels`,
/// `width`, `height`, `pitch`, `size_bytes`, where in the board's
/// display memory it lies (`offset`, `taken`) and the flags that say
/// what memory it is (`PIXMAPF_SCREEN`, `PIXMAPF_MEMORY`,
/// `RTGBMF_DISPLAYABLE`, `RTGBMF_BOARD_MEMORY`, `RTGBMF_ATTACHED`,
/// `RTGBMF_CACHED`). The handles keep everything else: their format,
/// `PIXMAPF_ALPHA`, their names, their place on the board's list, their watch
/// hooks, their batches and what those gathered, their callers' data.
/// So whoever holds a handle - a RastPort, a layer, a batch open on it
/// (`BeginDraw`) - holds the other memory from now on, and freeing a
/// handle gives back the memory it holds then.
///
/// Both change in one step: a capture's read (`ReadDisplayCapture`) is
/// made wholly before it or wholly after, and every capture of either
/// buffer has all of its picture changed - a capture larger than its
/// buffer is now answers `RTGERR_BOUNDS`, and is opened again.
///
/// The pixels stay where they are: a caller that wants the old picture
/// in the new memory copies it first. layers.library gives a window's
/// buffer new memory so when the window changes size: it makes a
/// buffer of the new size, copies the picture into it, exchanges the two
/// and frees the one now holding the old memory.
///
/// CONTEXT:
/// - Waits: while another task holds the board's lock - through a show,
///   which may last a frame - its compose lock, or reads a capture.
/// - Interrupts: no.
/// - Locks: takes the board's lock, then its compose lock, then its kept
///   lock, and its capture lock, a spinlock, for a moment. No spinlock
///   may be held.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Both buffers stay their owners' to free (`FreeBitMap`). Memory goes
/// with its flags: memory the library took is the library's to give
/// back with whichever handle holds it, memory a caller attached stays
/// that caller's.
///
/// NOTES:
/// The caller sees to it that nothing draws into either buffer
/// meanwhile, and that nothing keeps a row's address over the call. A
/// batch open on a buffer goes on in the new memory, and its end hands
/// on what it gathered, cut to the new shape: a caller that wants all of
/// it shown marks it (`dirty_left` to `dirty_end`).
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `AllocBitMap`, `AttachBitMap`, `FreeBitMap`, `RehomeBitMap`,
/// `ReadDisplayCapture`
///
/// EXAMPLES:
/// ```zig
/// // The window's buffer, made larger: the handle stays the window's.
/// const larger = rb.AllocBitMap(board, width, height, format, 0) orelse return false;
/// copyPicture(window_buffer, larger);
/// if (rb.SwapBitMapMemory(window_buffer, larger) != rtg.errors.RTGERR_OK) {
///     rb.FreeBitMap(larger);
///     return false;
/// }
/// rb.FreeBitMap(larger); // the old memory, now behind `larger`
/// ```
pub fn SwapBitMapMemory(rb: *RtgBase, bitmap: *rtg.RtgBitMap, other: *rtg.RtgBitMap) i32 {
    const sys = rb.sys_base;
    if (bitmap == other) return err.RTGERR_OK;
    if (!engine.drawable(bitmap) or !engine.drawable(other)) return err.RTGERR_BAD_ARG;
    const board = engine.boardOf(bitmap) orelse return err.RTGERR_BAD_ARG;
    if (engine.boardOf(other) != board) return err.RTGERR_BAD_ARG;
    if (bitmap.format != other.format) return err.RTGERR_BAD_FORMAT;

    // The board's lock, so a show marking either has marked it or will
    // not find it; the compose lock, so no capture reads either while
    // they change; the kept lock last, as whatever takes away what a read
    // reads takes it.
    boards.obtain(rb, board);
    defer boards.release(rb, board);
    if ((bitmap.flags | other.flags) & bm_flags.RTGBMF_SHOWING != 0) return err.RTGERR_IN_USE;
    composer.obtain(rb, board);
    defer composer.release(rb, board);
    const private = boards.privateOf(board);
    sys.ObtainSemaphore(&private.kept_lock);
    defer sys.ReleaseSemaphore(&private.kept_lock);

    const was = bitmap.*;
    takeMemory(bitmap, other);
    takeMemory(other, &was);
    captures.exchanged(rb, board, bitmap, other);
    return err.RTGERR_OK;
}

/// A buffer given another's memory and its shape; the rest of it stays.
fn takeMemory(into: *rtg.RtgBitMap, from: *const rtg.RtgBitMap) void {
    into.pixels = from.pixels;
    into.width = from.width;
    into.height = from.height;
    into.pitch = from.pitch;
    into.size_bytes = from.size_bytes;
    into.offset = from.offset;
    into.taken = from.taken;
    into.flags = (into.flags & ~memory_flags) | (from.flags & memory_flags);
}

// --- tests (host: ./zig build test) -----------------------------------------

const fixture = @import("../_testing.zig");
const testing = fixture.testing;
const utility = fixture.utility;
const TagItem = fixture.TagItem;

const rgb565 = @intFromEnum(rtg.PixelFormat.rgb565);

/// A surface of RGB565 pixels over `memory`, `width` by `height`.
fn surfaceOf(memory: []u16, width: u32, height: u32) rtg.Surface {
    return .{ .pixels = @ptrCast(memory.ptr), .width = width, .height = height, .pitch = width * 2, .size_bytes = memory.len * 2, .format = .rgb565 };
}

test "two buffers exchange their memory and its shape, each handle keeping the rest; each frees the memory it holds" {
    const rb = try fixture.setUp();
    defer fixture.kexec.deinit();
    const lib = fixture.base(rb);
    const board = try fixture.makeDisplay(rb, 16, 12);
    const free_before = fixture.infoOf(rb, board).memory_free;

    // One of the board's display memory, one over memory of the caller's.
    const window = lib.AllocBitMap(board, 6, 4, rgb565, 0).?;
    fixture.paint(window, 2);
    var attached: [10 * 8]u16 = undefined;
    const described = rtg.RtgBitMap{ .pixels = @ptrCast(&attached), .width = 10, .height = 8, .pitch = 20, .format = .rgb565 };
    const larger = lib.AttachBitMap(board, &described).?;
    fixture.paint(larger, 3);
    var told = fixture.Told{};
    var hook = utility.Hook{ .entry = &fixture.Told.hear, .data = &told };
    window.watch = &hook;
    window.user_data = @ptrCast(&told);
    const old_pixels = window.pixels.?;
    const old_offset = window.offset;
    const old_taken = window.taken;

    try testing.expectEqual(err.RTGERR_OK, lib.SwapBitMapMemory(window, larger));
    // The window's handle holds the caller's memory, its shape and its
    // flags; the other the board's.
    try testing.expectEqual(@as(?[*]u8, @ptrCast(&attached)), window.pixels);
    try testing.expectEqual(@as(u32, 10), window.width);
    try testing.expectEqual(@as(u32, 8), window.height);
    try testing.expectEqual(@as(u32, 20), window.pitch);
    try testing.expectEqual(@as(usize, 160), window.size_bytes);
    try testing.expect(window.flags & bm_flags.RTGBMF_ATTACHED != 0);
    try testing.expect(window.flags & bm_flags.RTGBMF_BOARD_MEMORY == 0);
    try testing.expectEqual(old_pixels, larger.pixels.?);
    try testing.expectEqual(@as(u32, 6), larger.width);
    try testing.expectEqual(@as(u32, 4), larger.height);
    try testing.expectEqual(old_offset, larger.offset);
    try testing.expectEqual(old_taken, larger.taken);
    try testing.expect(larger.flags & bm_flags.RTGBMF_BOARD_MEMORY != 0);
    try testing.expect(larger.flags & bm_flags.RTGBMF_ATTACHED == 0);
    // The rest stays each handle's own: its hook, its data, its board.
    try testing.expectEqual(&hook, window.watch.?);
    try testing.expectEqual(@as(?*anyopaque, @ptrCast(&told)), window.user_data);
    try testing.expect(larger.watch == null);
    try testing.expectEqual(@as(?*anyopaque, @ptrCast(board)), window.board);
    for (0..8) |y| for (0..10) |x| {
        const row: [*]const u16 = @ptrCast(@alignCast(window.pixels.? + y * window.pitch));
        try testing.expectEqual(fixture.painted(3, @intCast(x), @intCast(y)), row[x]);
    };

    // Given as both: nothing to do.
    try testing.expectEqual(err.RTGERR_OK, lib.SwapBitMapMemory(window, window));
    try testing.expectEqual(@as(u32, 10), window.width);

    // Refused: another format, another board, a buffer shown. Each is
    // left as it was.
    const deep = lib.AllocBitMap(board, 4, 4, @intFromEnum(rtg.PixelFormat.bgra32), 0).?;
    try testing.expectEqual(err.RTGERR_BAD_FORMAT, lib.SwapBitMapMemory(window, deep));
    const elsewhere_board = try fixture.makeDisplay(rb, 16, 12);
    const elsewhere = lib.AllocBitMap(elsewhere_board, 4, 4, rgb565, 0).?;
    try testing.expectEqual(err.RTGERR_BAD_ARG, lib.SwapBitMapMemory(window, elsewhere));
    const shown = lib.AllocBitMap(board, 16, 12, rgb565, bm_flags.RTGBMF_DISPLAYABLE).?;
    try testing.expectEqual(err.RTGERR_OK, lib.ShowBitMap(board, shown));
    try testing.expectEqual(err.RTGERR_IN_USE, lib.SwapBitMapMemory(window, shown));
    try testing.expectEqual(err.RTGERR_IN_USE, lib.SwapBitMapMemory(shown, window));
    try testing.expectEqual(@as(u32, 10), window.width);
    try testing.expectEqual(@as(u32, 16), shown.width);
    try testing.expectEqual(err.RTGERR_OK, lib.ShowBitMap(board, null));

    // Freed, the handle holding the board's memory gives it back, and the
    // one holding the caller's gives back the handle alone.
    window.watch = null;
    lib.FreeBitMap(larger);
    lib.FreeBitMap(window);
    lib.FreeBitMap(deep);
    lib.FreeBitMap(shown);
    try testing.expectEqual(free_before, fixture.infoOf(rb, board).memory_free);
    lib.FreeBitMap(elsewhere);
    fixture.driverBase(rb).DeleteBoard(elsewhere_board);
    fixture.driverBase(rb).DeleteBoard(board);
    try fixture.tearDown(rb);
}

test "a capture of a buffer that took smaller memory answers RTGERR_BOUNDS and reads nothing; one that took larger has all of it changed" {
    const rb = try fixture.setUp();
    defer fixture.kexec.deinit();
    const lib = fixture.base(rb);
    const board = try fixture.makeComposed(rb, 16, 12, 0);
    const window = lib.AllocBitMap(board, 6, 4, rgb565, 0).?;
    fixture.paint(window, 2);
    const capture = lib.OpenDisplayCapture(board, &[_]TagItem{ .{ .tag = rtg.RTGCA_BitMap, .data = @intFromPtr(window) }, .{} }) orelse return error.NoCapture;
    var read: [6 * 4]u16 = undefined;
    var boxes: [rtg.RTG_CAPTURE_BOXES]rtg.RtgRect = undefined;
    try testing.expectEqual(@as(i32, 1), lib.ReadDisplayCapture(capture, &surfaceOf(&read, 6, 4), &boxes, 0));
    try testing.expectEqual(@as(i32, 0), lib.ReadDisplayCapture(capture, &surfaceOf(&read, 6, 4), &boxes, 0));

    // Smaller memory: the capture is larger than its buffer now. The read
    // writes nothing - not a pixel of what lies past the smaller memory.
    const smaller = lib.AllocBitMap(board, 4, 3, rgb565, 0).?;
    fixture.paint(smaller, 5);
    try testing.expectEqual(err.RTGERR_OK, lib.SwapBitMapMemory(window, smaller));
    @memset(&read, 0xA5A5);
    try testing.expectEqual(err.RTGERR_BOUNDS, lib.ReadDisplayCapture(capture, &surfaceOf(&read, 6, 4), &boxes, 0));
    try testing.expectEqual(err.RTGERR_BOUNDS, lib.ReadDisplayCapture(capture, &surfaceOf(&read, 6, 4), &boxes, rtg.RTGCRF_WHOLE));
    for (read) |pixel| try testing.expectEqual(@as(u16, 0xA5A5), pixel);
    // Opened again, it is the buffer's size and reads all of it.
    lib.CloseDisplayCapture(capture);
    const again = lib.OpenDisplayCapture(board, &[_]TagItem{ .{ .tag = rtg.RTGCA_BitMap, .data = @intFromPtr(window) }, .{} }) orelse return error.NoCapture;
    try testing.expectEqual(@as(u32, 4), again.width);
    try testing.expectEqual(@as(u32, 3), again.height);
    var small_read: [4 * 3]u16 = undefined;
    try testing.expectEqual(@as(i32, 1), lib.ReadDisplayCapture(again, &surfaceOf(&small_read, 4, 3), &boxes, 0));
    for (small_read, 0..) |pixel, i| try testing.expectEqual(fixture.painted(5, @intCast(i % 4), @intCast(i / 4)), pixel);
    try testing.expectEqual(@as(i32, 0), lib.ReadDisplayCapture(again, &surfaceOf(&small_read, 4, 3), &boxes, 0));

    // A capture of the buffer that took the window's old memory.
    const other = lib.OpenDisplayCapture(board, &[_]TagItem{ .{ .tag = rtg.RTGCA_BitMap, .data = @intFromPtr(smaller) }, .{} }) orelse return error.NoCapture;
    try testing.expectEqual(@as(i32, 1), lib.ReadDisplayCapture(other, &surfaceOf(&read, 6, 4), &boxes, 0));
    for (read, 0..) |pixel, i| try testing.expectEqual(fixture.painted(2, @intCast(i % 6), @intCast(i / 6)), pixel);
    try testing.expectEqual(@as(i32, 0), lib.ReadDisplayCapture(other, &surfaceOf(&read, 6, 4), &boxes, 0));

    // Larger memory, the window's buffer given second: all of its
    // capture's picture changed, read from the new memory. A capture of
    // a buffer not in the exchange is told nothing.
    const larger = lib.AllocBitMap(board, 8, 6, rgb565, 0).?;
    fixture.paint(larger, 7);
    try testing.expectEqual(err.RTGERR_OK, lib.SwapBitMapMemory(larger, window));
    try testing.expectEqual(@as(i32, 1), lib.ReadDisplayCapture(again, &surfaceOf(&small_read, 4, 3), &boxes, 0));
    try testing.expectEqual(rtg.RtgRect{ .x = 0, .y = 0, .width = 4, .height = 3 }, boxes[0]);
    for (small_read, 0..) |pixel, i| try testing.expectEqual(fixture.painted(7, @intCast(i % 4), @intCast(i / 4)), pixel);
    try testing.expectEqual(@as(i32, 0), lib.ReadDisplayCapture(other, &surfaceOf(&read, 6, 4), &boxes, 0));

    // Out and back: the capture finds its buffer smaller, then has all of
    // it again, the old picture.
    try testing.expectEqual(err.RTGERR_OK, lib.SwapBitMapMemory(smaller, larger));
    try testing.expectEqual(err.RTGERR_BOUNDS, lib.ReadDisplayCapture(other, &surfaceOf(&read, 6, 4), &boxes, 0));
    try testing.expectEqual(err.RTGERR_OK, lib.SwapBitMapMemory(smaller, larger));
    @memset(&read, 0);
    try testing.expectEqual(@as(i32, 1), lib.ReadDisplayCapture(other, &surfaceOf(&read, 6, 4), &boxes, 0));
    try testing.expectEqual(rtg.RtgRect{ .x = 0, .y = 0, .width = 6, .height = 4 }, boxes[0]);
    for (read, 0..) |pixel, i| try testing.expectEqual(fixture.painted(2, @intCast(i % 6), @intCast(i / 6)), pixel);

    lib.CloseDisplayCapture(other);
    lib.CloseDisplayCapture(again);
    lib.FreeBitMap(larger);
    lib.FreeBitMap(smaller);
    lib.FreeBitMap(window);
    fixture.driverBase(rb).DeleteBoard(board);
    try fixture.tearDown(rb);
}
