// SPDX-License-Identifier: MIT
//! Captures: a board's display read back as it is seen, or one of its
//! buffers, with what changed since the last read.
//!
//! A capture of the **display** (`OpenDisplayCapture`) reads the picture
//! the monitor shows: the screens' bands, each from the buffer it shows,
//! scaled where it is scaled; a film on a video layer, laid in where the
//! picture has the layer's key colour; the overlay, and the pointer where
//! the capture asked for it (`RTGCA_Pointer`). The whole display, or a box
//! of it (`RTGCA_Box`).
//!
//! A capture of a **buffer** (`RTGCA_BitMap`) reads that buffer alone - a
//! window's own on a composed screen, whole where other windows cover it
//! and with nothing of what lies over it - with the pointer and a film's
//! frame laid in by where the buffer is seen on the display
//! (`MoveDisplayCapture`).
//!
//! Each capture keeps what changed since it was last read, as a few
//! rectangles: what was drawn and handed on (`RefreshRect`), a screen
//! moved, brought forward or flipped to its other buffer, the pointer and
//! the overlay set or moved, a video layer's frames and its place, the
//! picture mirrored, blanked or put in another mode. A read writes only
//! those into the caller's picture and says which they were, so a still
//! display costs a read nothing; a board with no capture open pays
//! nothing for any of it.

const tagitem = @import("../utility/tagitem.zig");
const bitmaps = @import("bitmaps.zig");
const RtgBoard = @import("boards.zig").RtgBoard;

const TAG_USER = tagitem.TAG_USER;

/// OpenDisplayCapture's tags.
pub const RTGCA_Dummy = TAG_USER + 0x60E40;
/// *RtgBitMap: a buffer of the board captured in place of its display -
/// a window's own (graphics' `GetRPAttrs(rp, RPTAG_BitMap)`). Its whole
/// size; no box.
pub const RTGCA_BitMap = RTGCA_Dummy + 1;
/// bool: the pointer laid into the picture where it is seen. FALSE
/// unless given.
pub const RTGCA_Pointer = RTGCA_Dummy + 2;
/// *const RtgRect: the box of the display captured, inside the display.
/// The whole display unless given. Copied; not read again.
pub const RTGCA_Box = RTGCA_Dummy + 3;

/// A capture, as OpenDisplayCapture hands it out. Its fields are for the
/// caller to read; it writes none of them.
pub const RtgCapture = extern struct {
    /// The board whose display, or whose buffer, it reads.
    board: *RtgBoard,
    /// The buffer it reads, or null for the display. Null as well once
    /// that buffer was freed: a read then answers RTGERR_NO_DISPLAY.
    bitmap: ?*bitmaps.RtgBitMap = null,
    /// `RTGCF_*`.
    flags: u32 = 0,
    /// Where its picture's top left lies on the display: the box's
    /// corner for a capture of the display, where the buffer is seen for
    /// one of a buffer (`MoveDisplayCapture`; 0, 0 until it is told).
    left: i32 = 0,
    top: i32 = 0,
    /// The picture's size: the box's, or the buffer's. A read writes this
    /// much of the caller's surface, and never more.
    width: u32 = 0,
    height: u32 = 0,
};

/// RtgCapture.flags: the pointer is laid in (`RTGCA_Pointer`).
pub const RTGCF_POINTER: u32 = 1 << 0;
/// RtgCapture.flags: it reads the whole display, as large as the display
/// was when it was opened; a read answers RTGERR_BOUNDS once the display
/// is another size.
pub const RTGCF_WHOLE: u32 = 1 << 1;

/// ReadDisplayCapture's flags: the whole picture written and said to
/// have changed, as one rectangle - for a surface that does not hold
/// what the reads before wrote.
pub const RTGCRF_WHOLE: u32 = 1 << 0;

/// The most rectangles a read says changed: ReadDisplayCapture's `boxes`
/// has room for this many. Anything that changed in more places than
/// this is said in fewer, larger ones.
pub const RTG_CAPTURE_BOXES: u32 = 16;
