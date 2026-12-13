// SPDX-License-Identifier: MPL-2.0
//! OpenDisplayCapture: a capture of a board's display, or of one of its
//! buffers, to read back.

const sdk = @import("sdk");
const exec = sdk.exec;
const rtg = sdk.rtg;
const TagItem = sdk.utility.TagItem;
const RtgBase = @import("../rtg.zig").RtgBase;
const boards = @import("../board/_board.zig");
const composer = @import("../compose/_compose.zig");
const engine = @import("../engine/_engine.zig");
const captures = @import("_capture.zig");

/// Opens a capture: the picture of a board's display as it is seen, or
/// of one of its buffers, to be read back - and what changed of it.
///
/// SYNOPSIS:
/// ```zig
/// fn OpenDisplayCapture(rb: *RtgBase, board: *rtg.RtgBoard, tag_list: ?[*]const TagItem) ?*rtg.RtgCapture
/// ```
///
/// SINCE: 1.55. LVO -248.
///
/// INPUTS:
/// - `board` - the board: a screen's (intuition's `SA_Board`), or one of
///   the caller's own.
/// - `tag_list` - `RTGCA_BitMap` (`*RtgBitMap`): a buffer of the board
///   to read instead of the display - a window's own; `RTGCA_Box`
///   (`*const RtgRect`, copied): the part of the display read, wholly
///   inside it, in the display's coordinates - the whole display unless
///   given, and not with a buffer; `RTGCA_Pointer` (bool): the pointer
///   laid over the picture where it is seen - FALSE unless given.
///
/// RESULT:
/// The capture, or null: for a board that is gone, a display in no mode,
/// a box that is empty or not wholly inside the display, a buffer that
/// is not the board's or has no pixels, a box with a buffer, or no memory
/// for it.
///
/// BEHAVIOR:
/// A capture of the display reads the picture as the monitor shows it:
/// the bands - a screen scaled, or flipped between its buffers - with
/// the film of each video layer where it is seen (`ShowVideoFrame`), the
/// overlay, and, asked for, the pointer, whoever lays them on the glass;
/// black on a board that is blank or asleep. Its fields say what it
/// reads: `width` by `height` from (`left`, `top`) of the display, and
/// `RTGCF_WHOLE` in `flags` for all of it.
///
/// A capture of a buffer reads the buffer as it was drawn - covered or
/// not, shown or not - with the film of each video layer seen where it
/// lies and, asked for, the pointer laid where the reader says the
/// buffer is seen (`MoveDisplayCapture`): (`left`, `top`) of the display,
/// (0, 0) at first. A program recording a window reads its own buffer so.
/// The capture is the buffer's size as it is opened; a buffer given
/// other memory (`SwapBitMapMemory`, a window sized) is read whole by its
/// next read, and one given smaller memory is opened again: its read
/// answers `RTGERR_BOUNDS`.
///
/// From the moment it is opened the capture keeps what changed of its
/// picture, and its first read has all of it. Several captures of a
/// board may be open at once, each with what changed since its own last
/// read. A board with none open is not slowed by them.
///
/// CONTEXT:
/// - Waits: for the board's compose lock, while another task hands on,
///   moves the pointer, shows or exchanges a buffer's memory.
/// - Interrupts: no.
/// - Locks: takes the board's compose lock, and its capture lock, a
///   spinlock, for a moment. No spinlock may be held.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The capture is the caller's until `CloseDisplayCapture`, which comes
/// before the board is deleted and before a buffer captured is freed
/// (which ends the capture's reading of it). The caller reads it from
/// one task at a time.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ReadDisplayCapture`, `MoveDisplayCapture`, `CloseDisplayCapture`,
/// `ComposeLines`
///
/// EXAMPLES:
/// ```zig
/// const capture = rb.OpenDisplayCapture(board, &[_]TagItem{
///     .{ .tag = rtg.RTGCA_Pointer, .data = 1 },
///     .{},
/// }) orelse return error.NoCapture;
/// defer rb.CloseDisplayCapture(capture);
/// ```
pub fn OpenDisplayCapture(rb: *RtgBase, board: *rtg.RtgBoard, tag_list: ?[*]const TagItem) ?*rtg.RtgCapture {
    const sys = rb.sys_base;
    const utility = rb.utility_base;
    if (boards.dark(board)) return null;
    const given_bitmap: ?*rtg.RtgBitMap = @ptrFromInt(utility.GetTagData(rtg.RTGCA_BitMap, 0, tag_list));
    const given_box: ?*const rtg.RtgRect = @ptrFromInt(utility.GetTagData(rtg.RTGCA_Box, 0, tag_list));
    const pointer = utility.GetTagData(rtg.RTGCA_Pointer, 0, tag_list) != 0;
    var public = rtg.RtgCapture{ .board = board, .flags = if (pointer) rtg.RTGCF_POINTER else 0 };
    var kind = captures.Kind.display;
    // The compose lock until the capture is on the board's list: a
    // buffer's shape is taken whole, not half before an exchange of its
    // memory and half after (`SwapBitMapMemory`), and a buffer given to
    // another board (`RehomeBitMap`) is either still this board's, its
    // capture on the list to be ended, or not.
    composer.obtain(rb, board);
    defer composer.release(rb, board);
    if (given_bitmap) |bitmap| {
        if (given_box != null) return null;
        if (engine.boardOf(bitmap) != board) return null;
        if (!engine.drawable(bitmap)) return null;
        kind = .buffer;
        public.bitmap = bitmap;
        public.width = bitmap.width;
        public.height = bitmap.height;
    } else {
        if (boards.privateOf(board).mode == null) return null;
        const state = composer.stateOf(board);
        if (given_box) |box| {
            if (box.width <= 0 or box.height <= 0 or box.x < 0 or box.y < 0) return null;
            if (@as(i64, box.x) + box.width > state.width or @as(i64, box.y) + box.height > state.height) return null;
            public.left = box.x;
            public.top = box.y;
            public.width = @intCast(box.width);
            public.height = @intCast(box.height);
        } else {
            public.width = state.width;
            public.height = state.height;
            public.flags |= rtg.RTGCF_WHOLE;
        }
    }

    const memory = sys.AllocVec(@sizeOf(captures.Capture), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return null;
    const kept: *captures.Capture = @ptrCast(@alignCast(memory));
    kept.* = .{ .capture = public, .kind = kind };
    // Its first read has all of it.
    kept.damage.add(captures.wholeOf(&kept.capture));
    const private = boards.privateOf(board);
    sys.AcquireLock(&private.capture_lock);
    sys.AddTail(&private.captures, &kept.node);
    _ = @atomicRmw(u32, &private.capture_count, .Add, 1, .release);
    sys.ReleaseLock(&private.capture_lock);
    return &kept.capture;
}

// --- tests (host: ./zig build test) -----------------------------------------

const fixture = @import("../_testing.zig");
const testing = fixture.testing;

test "a capture is opened of a display in a mode, of a box inside it, or of one of the board's buffers" {
    const rb = try fixture.setUp();
    defer fixture.kexec.deinit();
    const board = try fixture.makeComposed(rb, 16, 12, 0);
    const lib = fixture.base(rb);
    // A display in no mode has no picture to read.
    try testing.expect(lib.OpenDisplayCapture(board, null) == null);
    try testing.expectEqual(rtg.errors.RTGERR_OK, fixture.setMode(rb, board, 0));

    const whole = lib.OpenDisplayCapture(board, null) orelse return error.NoCapture;
    try testing.expectEqual(@as(u32, 16), whole.width);
    try testing.expectEqual(@as(u32, 12), whole.height);
    try testing.expect(whole.flags & rtg.RTGCF_WHOLE != 0);
    try testing.expect(whole.flags & rtg.RTGCF_POINTER == 0);

    const box = rtg.RtgRect{ .x = 4, .y = 2, .width = 8, .height = 6 };
    const part = lib.OpenDisplayCapture(board, &[_]TagItem{ .{ .tag = rtg.RTGCA_Box, .data = @intFromPtr(&box) }, .{ .tag = rtg.RTGCA_Pointer, .data = 1 }, .{} }) orelse return error.NoCapture;
    try testing.expectEqual(@as(i32, 4), part.left);
    try testing.expectEqual(@as(u32, 6), part.height);
    try testing.expect(part.flags & rtg.RTGCF_POINTER != 0);
    try testing.expect(part.flags & rtg.RTGCF_WHOLE == 0);

    // A box past the display, or empty, is none.
    const past = rtg.RtgRect{ .x = 10, .y = 0, .width = 8, .height = 4 };
    try testing.expect(lib.OpenDisplayCapture(board, &[_]TagItem{ .{ .tag = rtg.RTGCA_Box, .data = @intFromPtr(&past) }, .{} }) == null);
    const none = rtg.RtgRect{ .width = 0, .height = 4 };
    try testing.expect(lib.OpenDisplayCapture(board, &[_]TagItem{ .{ .tag = rtg.RTGCA_Box, .data = @intFromPtr(&none) }, .{} }) == null);

    // A buffer of the board, and not with a box.
    const format = @intFromEnum(rtg.PixelFormat.rgb565);
    const buffer = lib.AllocBitMap(board, 6, 5, format, 0).?;
    const own = lib.OpenDisplayCapture(board, &[_]TagItem{ .{ .tag = rtg.RTGCA_BitMap, .data = @intFromPtr(buffer) }, .{} }) orelse return error.NoCapture;
    try testing.expectEqual(buffer, own.bitmap.?);
    try testing.expectEqual(@as(u32, 6), own.width);
    try testing.expect(lib.OpenDisplayCapture(board, &[_]TagItem{ .{ .tag = rtg.RTGCA_BitMap, .data = @intFromPtr(buffer) }, .{ .tag = rtg.RTGCA_Box, .data = @intFromPtr(&box) }, .{} }) == null);
    try testing.expectEqual(@as(u32, 3), boards.privateOf(board).capture_count);

    // The board is not deleted under an open capture.
    fixture.driverBase(rb).DeleteBoard(board);
    try testing.expectEqual(@as(u32, 0), fixture.fakeOf(rb).log.destroyed);

    lib.CloseDisplayCapture(own);
    lib.CloseDisplayCapture(part);
    lib.CloseDisplayCapture(whole);
    lib.CloseDisplayCapture(null);
    try testing.expectEqual(@as(u32, 0), boards.privateOf(board).capture_count);
    lib.FreeBitMap(buffer);
    try fixture.tearDown(rb);
}
