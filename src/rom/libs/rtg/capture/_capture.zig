// SPDX-License-Identifier: MPL-2.0
//! The captures of a board: what each is, and what changed of its picture
//! since it was last read.
//!
//! A capture (`OpenDisplayCapture`) reads the display as it is seen, or a
//! buffer of the board. What it reads is composed when it is read
//! (`ReadDisplayCapture`); between two reads it keeps only **what
//! changed**, as a few rectangles of its own picture (`_damage.zig`,
//! sixteen at most, merged past that). Everything that changes a picture
//! reaches the library somewhere, and each of those places tells the
//! board's captures here:
//!
//! - what was drawn and handed on (`RefreshRect`, `written`): for a
//!   capture of the buffer drawn in, the rectangle; for one of the
//!   display, the rectangles of the display that show it, through the
//!   bands - nothing where no band shows the buffer, a window's own on a
//!   composed screen among them;
//! - a show (`shown`): the rows that come from another buffer, or another
//!   row of one - a screen moved, brought forward or flipped to its other
//!   buffer - and the whole picture with another mode (`everything`);
//! - the picture blanked, woken or mirrored (`everything`);
//! - the pointer and the overlay set, shown or moved (`overlaid`), where
//!   each was and is - the pointer only to a capture that lays it;
//! - a video layer's frame, its place, its closing (`videoChanged`);
//! - a buffer's memory exchanged for another's (`exchanged`): all of
//!   each capture of either;
//! - a capture moved (`MoveDisplayCapture`): all of it.
//!
//! A buffer that is the board's no more - freed, or given to another
//! board - ends each capture of it (`ended`): every notice of the buffer
//! goes to its own board's captures, so one left on the old board would
//! hear nothing of it, and read it after it is freed.
//!
//! A change the library cannot see - a buffer written and never handed on
//! - is not in any picture on the glass either, and the next hand-on
//! brings it.
//!
//! None of this costs a board with no capture open more than one load:
//! every place asks `capture_count` first, without a lock.
//!
//! Locks: the captures of a board, their list and what changed of each,
//! are under its **capture lock**, a spinlock taken after the damage
//! lock (`_flip.zig`), which on every board holds the bands still while
//! what was drawn is turned into the display's rectangles. A read holds
//! the board's compose lock, and inside it the board's **kept lock**, a
//! semaphore, for as long as it reads: whatever takes away what a read
//! reads that is not the board's own - a video layer's frame, a buffer
//! captured, freed, given other memory or another board - takes the kept
//! lock first, and so waits for the read. It is the last lock taken:
//! nothing that holds it waits for another.

const sdk = @import("sdk");
const exec = sdk.exec;
const rtg = sdk.rtg;
const RtgBase = @import("../rtg.zig").RtgBase;
const boards = @import("../board/_board.zig");
const composer = @import("../compose/_compose.zig");
const damages = @import("../compose/_damage.zig");

const Box = damages.Box;
const Damage = damages.Damage;
const Wide = composer.Wide;

comptime {
    // A read lists what changed in the caller's array of this many.
    if (damages.max_boxes != rtg.RTG_CAPTURE_BOXES) @compileError("a capture keeps more rectangles than a read lists");
}

/// What a capture reads.
pub const Kind = enum { display, buffer };

/// A capture as the library keeps it.
pub const Capture = struct {
    /// What OpenDisplayCapture hands out; first, so the handle is the
    /// block.
    capture: rtg.RtgCapture,
    /// On its board's `captures`.
    node: exec.Node = .{},
    kind: Kind,
    /// What changed since the last read, in its picture's coordinates;
    /// under the board's capture lock.
    damage: Damage = .{},
    /// The buffer it reads was freed: a read answers RTGERR_NO_DISPLAY.
    gone: bool = false,
    /// Rows a read turns into the caller's format in, one for each part
    /// it is cut into; taken by the first read that needs them.
    scratch: ?[*]u8 = null,
    scratch_bytes: usize = 0,
};

/// The library's record of a capture.
///
/// INPUTS:
/// - `capture` - what OpenDisplayCapture handed out.
pub fn of(capture: *rtg.RtgCapture) *Capture {
    return @fieldParentPtr("capture", capture);
}

fn ofNode(node: *exec.Node) *Capture {
    return @fieldParentPtr("node", node);
}

/// A board's captures and video layers made ready, as the board is made.
///
/// INPUTS:
/// - `rb` - the library.
/// - `board` - the board.
pub fn setUp(rb: *RtgBase, board: *rtg.RtgBoard) void {
    const sys = rb.sys_base;
    const private = boards.privateOf(board);
    sys.NewList(&private.captures);
    sys.NewList(&private.video_list);
    sys.InitLock(&private.capture_lock, "rtg capture", exec.LOCKORDER_DRIVER + 1, 0);
    sys.InitSemaphore(&private.kept_lock);
}

/// Whether the board has a capture open: the one look every place that
/// tells them takes first.
///
/// INPUTS:
/// - `board` - the board.
pub fn any(board: *rtg.RtgBoard) bool {
    return @atomicLoad(u32, &boards.privateOf(board).capture_count, .acquire) != 0;
}

/// All of a capture's picture.
///
/// INPUTS:
/// - `capture` - the capture.
pub fn wholeOf(capture: *const rtg.RtgCapture) Box {
    return .{ .left = 0, .top = 0, .right = capture.width, .end = capture.height };
}

/// A rectangle of the capture's own coordinates added to what changed,
/// cut to its picture. The caller holds the board's capture lock.
fn addOwn(kept: *Capture, left: i64, top: i64, right: i64, bottom: i64) void {
    const l = @max(left, 0);
    const t = @max(top, 0);
    const r = @min(right, @as(i64, kept.capture.width));
    const b = @min(bottom, @as(i64, kept.capture.height));
    if (l >= r or t >= b) return;
    kept.damage.add(.{ .left = @intCast(l), .top = @intCast(t), .right = @intCast(r), .end = @intCast(b) });
}

/// A rectangle of the display added to what changed of a capture, where
/// its picture shows it: the display's coordinates less where the
/// picture's top left lies. The caller holds the board's capture lock.
fn addDisplay(kept: *Capture, rect: rtg.RtgRect) void {
    const left = @as(i64, rect.x) - kept.capture.left;
    const top = @as(i64, rect.y) - kept.capture.top;
    addOwn(kept, left, top, left + rect.width, top + rect.height);
}

/// A rectangle drawn in a buffer of the board, handed on: told to each
/// capture of that buffer, and to each capture of the display where a
/// band shows it.
///
/// INPUTS:
/// - `rb` - the library.
/// - `board` - the buffer's board.
/// - `bitmap` - the buffer.
/// - `cut` - the rectangle, cut down to the buffer.
pub fn written(rb: *RtgBase, board: *rtg.RtgBoard, bitmap: *rtg.RtgBitMap, cut: *const rtg.RtgRect) void {
    if (!any(board)) return;
    const sys = rb.sys_base;
    const private = boards.privateOf(board);
    const compose = &private.compose;
    // The rectangles of the display that show it, through the bands as
    // they are; on a dark board none, and the whole picture is told when
    // it is lit again.
    var seen: [rtg.RTG_MAX_BANDS]rtg.RtgRect = undefined;
    var count: usize = 0;
    sys.AcquireLock(&compose.flip.damage_lock);
    if (!compose.dark) {
        const bands = private.bands[0..private.band_count];
        for (bands, 0..) |*band, i| {
            if (band.bitmap != bitmap) continue;
            const band_end = if (i + 1 < bands.len) bands[i + 1].line else compose.height;
            const shown_of = composer.shownOf(compose, band, band_end, cut) orelse continue;
            seen[count] = composer.onGlass(compose, shown_of);
            count += 1;
        }
    }
    sys.ReleaseLock(&compose.flip.damage_lock);

    sys.AcquireLock(&private.capture_lock);
    defer sys.ReleaseLock(&private.capture_lock);
    var node = private.captures.first();
    while (node) |n| : (node = n.next()) {
        const kept = ofNode(n);
        switch (kept.kind) {
            .buffer => if (kept.capture.bitmap == bitmap) {
                addOwn(kept, cut.x, cut.y, @as(i64, cut.x) + cut.width, @as(i64, cut.y) + cut.height);
            },
            .display => for (seen[0..count]) |rect| addDisplay(kept, rect),
        }
    }
}

/// The board shows other bands, or the same another way, in the mode it
/// is in: the rows of the display that show something else told to each
/// capture of the display.
///
/// INPUTS:
/// - `rb` - the library.
/// - `board` - the board; its lock and its compose lock are held, and
///   the bands shown are in place.
/// - `old` - the bands shown before.
pub fn shown(rb: *RtgBase, board: *rtg.RtgBoard, old: []const rtg.RtgBand) void {
    if (!any(board)) return;
    const sys = rb.sys_base;
    const private = boards.privateOf(board);
    const compose = &private.compose;
    if (compose.dark) return;
    var rows: Damage = .{};
    rows.rebanded(old, private.bands[0..private.band_count], compose.width, compose.height);
    if (rows.isEmpty()) return;
    sys.AcquireLock(&private.capture_lock);
    defer sys.ReleaseLock(&private.capture_lock);
    var node = private.captures.first();
    while (node) |n| : (node = n.next()) {
        const kept = ofNode(n);
        if (kept.kind != .display) continue;
        for (rows.list()) |box| addDisplay(kept, composer.onGlass(compose, rectOf(box)));
    }
}

/// All of the display changed - another mode, nothing shown, the picture
/// blanked, woken or mirrored: told to each capture of the display.
///
/// INPUTS:
/// - `rb` - the library.
/// - `board` - the board.
pub fn everything(rb: *RtgBase, board: *rtg.RtgBoard) void {
    if (!any(board)) return;
    const sys = rb.sys_base;
    const private = boards.privateOf(board);
    sys.AcquireLock(&private.capture_lock);
    defer sys.ReleaseLock(&private.capture_lock);
    var node = private.captures.first();
    while (node) |n| : (node = n.next()) {
        const kept = ofNode(n);
        if (kept.kind == .display) kept.damage.add(wholeOf(&kept.capture));
    }
}

/// Where an image laid over the picture was and is, in the picture's own
/// coordinates: told to each capture of the display - the pointer's only
/// to one that lays it - where the display shows it, and the pointer's to
/// each capture of a buffer that lays it, by where the buffer is seen.
///
/// INPUTS:
/// - `rb` - the library.
/// - `board` - the board; its compose lock is held.
/// - `rects` - where it was and is; null where it was not seen.
/// - `pointer` - whether it is the pointer, else the overlay.
pub fn overlaid(rb: *RtgBase, board: *rtg.RtgBoard, rects: []const ?Wide, pointer: bool) void {
    if (!any(board)) return;
    const sys = rb.sys_base;
    const private = boards.privateOf(board);
    const compose = &private.compose;
    const picture = rtg.RtgRect{ .width = @intCast(compose.width), .height = @intCast(compose.height) };
    sys.AcquireLock(&private.capture_lock);
    defer sys.ReleaseLock(&private.capture_lock);
    var node = private.captures.first();
    while (node) |n| : (node = n.next()) {
        const kept = ofNode(n);
        if (pointer and kept.capture.flags & rtg.RTGCF_POINTER == 0) continue;
        for (rects) |given| {
            const rect = given orelse continue;
            switch (kept.kind) {
                .display => {
                    if (compose.dark) continue;
                    const on_picture = composer.cutTo(rect, &picture) orelse continue;
                    addDisplay(kept, composer.onGlass(compose, on_picture));
                },
                .buffer => if (pointer) {
                    const left = kept.capture.left;
                    const top = kept.capture.top;
                    addOwn(kept, rect.left - left, rect.top - top, rect.right - left, rect.bottom - top);
                },
            }
        }
    }
}

/// A video layer's place showed something else: where it was and where
/// it is, each null where nothing of it was seen, told to every capture
/// of the board - a buffer's by where it is seen.
///
/// INPUTS:
/// - `rb` - the library.
/// - `board` - the layer's board.
/// - `was`, `is` - the places, in the display's coordinates.
pub fn videoChanged(rb: *RtgBase, board: *rtg.RtgBoard, was: ?rtg.RtgRect, is: ?rtg.RtgRect) void {
    if (!any(board)) return;
    const sys = rb.sys_base;
    const private = boards.privateOf(board);
    sys.AcquireLock(&private.capture_lock);
    defer sys.ReleaseLock(&private.capture_lock);
    var node = private.captures.first();
    while (node) |n| : (node = n.next()) {
        const kept = ofNode(n);
        if (was) |place| addDisplay(kept, place);
        if (is) |place| addDisplay(kept, place);
    }
}

/// A buffer of the board is being freed: each capture of it reads it no
/// more - once a read of it has ended.
///
/// INPUTS:
/// - `rb` - the library.
/// - `board` - the buffer's board; its lock is held.
/// - `bitmap` - the buffer.
pub fn freed(rb: *RtgBase, board: *rtg.RtgBoard, bitmap: *rtg.RtgBitMap) void {
    if (!any(board)) return;
    const sys = rb.sys_base;
    const private = boards.privateOf(board);
    sys.ObtainSemaphore(&private.kept_lock);
    defer sys.ReleaseSemaphore(&private.kept_lock);
    ended(rb, board, bitmap);
}

/// A buffer is the board's no more - freed, or given to another board:
/// each capture of it reads it no more, and a read answers
/// RTGERR_NO_DISPLAY. The caller holds the board's kept lock, so no read
/// of it is running.
///
/// INPUTS:
/// - `rb` - the library.
/// - `board` - the board the buffer was of.
/// - `bitmap` - the buffer.
pub fn ended(rb: *RtgBase, board: *rtg.RtgBoard, bitmap: *rtg.RtgBitMap) void {
    if (!any(board)) return;
    const sys = rb.sys_base;
    const private = boards.privateOf(board);
    sys.AcquireLock(&private.capture_lock);
    defer sys.ReleaseLock(&private.capture_lock);
    var node = private.captures.first();
    while (node) |n| : (node = n.next()) {
        const kept = ofNode(n);
        if (kept.kind != .buffer or kept.capture.bitmap != bitmap) continue;
        kept.capture.bitmap = null;
        kept.gone = true;
    }
}

/// Two buffers of the board exchanged their memory and its shape
/// (`SwapBitMapMemory`): all of the picture of each capture of either
/// changed. A capture now larger than its buffer finds that out as it is
/// read.
///
/// INPUTS:
/// - `rb` - the library.
/// - `board` - the buffers' board; its lock, its compose lock and its
///   kept lock are held.
/// - `bitmap`, `other` - the buffers.
pub fn exchanged(rb: *RtgBase, board: *rtg.RtgBoard, bitmap: *rtg.RtgBitMap, other: *rtg.RtgBitMap) void {
    if (!any(board)) return;
    const sys = rb.sys_base;
    const private = boards.privateOf(board);
    sys.AcquireLock(&private.capture_lock);
    defer sys.ReleaseLock(&private.capture_lock);
    var node = private.captures.first();
    while (node) |n| : (node = n.next()) {
        const kept = ofNode(n);
        if (kept.kind != .buffer) continue;
        if (kept.capture.bitmap != bitmap and kept.capture.bitmap != other) continue;
        kept.damage.add(wholeOf(&kept.capture));
    }
}

/// A rectangle of the library's kind as a caller's.
///
/// INPUTS:
/// - `box` - the rectangle.
pub fn rectOf(box: Box) rtg.RtgRect {
    return .{ .x = @intCast(box.left), .y = @intCast(box.top), .width = @intCast(box.right - box.left), .height = @intCast(box.end - box.top) };
}
