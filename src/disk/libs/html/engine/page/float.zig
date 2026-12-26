// SPDX-License-Identifier: MIT
//! Floats (CSS 2's 9.5, CSS Shapes 1): the boxes floated in a block
//! formatting context, and the room they leave the lines and the flow
//! roots beside them.
//!
//! **A formatting context's floats** are kept as their margin boxes, in
//! the context's own coordinates: 64ths from the top left of the border
//! box of the box that begins it. A float with a shape
//! (`shape-outside`) keeps the shape too, and the lines beside it wrap
//! around that in place of its box (`shape.zig`); what is placed
//! beside it - another float, a flow root - goes by its box still, as
//! Blink has it.
//!
//! **A float is placed** as CSS 2's rules of 9.5.1 put it: as high as
//! it may go - no higher than the top of one placed before it, nor than
//! where it was met -, then as far to its side as it may: beside the
//! floats there where it fits between them, else below them, at the
//! nearest edge where one of them ends. One wider than the room with
//! nothing beside it is placed where it is, over the edge.
//!
//! **The room** at a band of a line's height is what lies between the
//! floats that reach into it from each side; a line that does not fit
//! moves down to where one of them ends (`line.zig`). A flow root - a
//! box that begins a formatting context of its own, a table, a replaced
//! box - is put beside the floats where its border box fits, or below
//! them (`flow.zig`).

const std = @import("std");
const memory_mod = @import("../memory.zig");
const List = memory_mod.List;
const Memory = memory_mod.Memory;
const shape_mod = @import("shape.zig");

pub const Error = memory_mod.Error;

pub const Side = enum(u1) { left, right };

/// The side a box clears: none, the floats of one side, or both.
pub const Clear = enum(u2) { none, left, right, both };

pub const Float = struct {
    /// Its margin box.
    left: i32,
    top: i32,
    right: i32,
    bottom: i32,
    side: Side,
    /// What lines wrap around in place of its margin box.
    shape: ?*const shape_mod.Exclusion = null,
    /// An initial letter's room (`addLetter`, since 1.72): what lines
    /// wrap around as around a float, cleared only by what clears
    /// initial letters (`letterClearance`).
    letter: bool = false,

    /// It reaches into the band from `top` to `bottom`.
    fn meets(f: Float, top: i32, bottom: i32) bool {
        return f.top < bottom and f.bottom > top;
    }

    /// How far it reaches across the band from `top` to `bottom`: its
    /// edge away from its side - the right one of a left float -, or
    /// its shape's there for a line (`lines`); null where it reaches
    /// nothing there.
    fn reach(f: Float, top: i32, bottom: i32, lines: bool) ?i32 {
        if (!f.meets(top, bottom)) return null;
        if (lines) {
            if (f.shape) |s| return s.reach(top, bottom, f.side == .left);
        }
        return if (f.side == .left) f.right else f.left;
    }
};

/// The room left between floats across a band.
pub const Room = struct {
    left: i32,
    right: i32,
    /// A float reaches into it: the room is less than all of it.
    intruded: bool = false,
    /// One with a shape does: how far depends on the band's height.
    shaped: bool = false,

    pub fn width(r: Room) i32 {
        return r.right - r.left;
    }
};

/// What a formatting context's floats were at a point, to go back to
/// where a box is laid out again.
pub const Mark = struct { count: usize, lowest_top: i32 };

/// A block formatting context's floats.
pub const Context = struct {
    floats: List(Float) = .{},
    /// No float goes higher than the top of the one placed before it.
    lowest_top: i32 = std.math.minInt(i32),

    pub fn deinit(c: *Context, memory: Memory) void {
        c.floats.deinit(memory);
    }

    pub fn mark(c: *const Context) Mark {
        return .{ .count = c.floats.len, .lowest_top = c.lowest_top };
    }

    /// The context as it was at `m`, to be asked only: the floats placed
    /// since left out.
    pub fn asAt(c: *const Context, m: Mark) Context {
        var v = c.*;
        v.floats.len = @min(m.count, v.floats.len);
        return v;
    }

    /// Back to `m`: the floats placed since taken away.
    pub fn reset(c: *Context, m: Mark) void {
        c.floats.len = m.count;
        c.lowest_top = m.lowest_top;
    }

    /// The room across the band from `top` to `bottom`, within `from`
    /// to `to`: for a line where `lines`, around the floats' shapes.
    pub fn room(c: *const Context, top: i32, bottom: i32, from: i32, to: i32, lines: bool) Room {
        var r = Room{ .left = from, .right = to };
        const low = @max(bottom, top +| 1);
        for (c.floats.items()) |f| {
            const edge = f.reach(top, low, lines) orelse continue;
            if (lines and f.shape != null) r.shaped = true;
            switch (f.side) {
                .left => if (edge > r.left) {
                    r.left = edge;
                    r.intruded = true;
                },
                .right => if (edge < r.right) {
                    r.right = edge;
                    r.intruded = true;
                },
            }
        }
        return r;
    }

    /// Whether a float with a shape is beside a line whose top is at
    /// `y`: one not wholly above it (Blink's `IsBlockDeltaBelowShapes`,
    /// since 1.73), at or below its top.
    pub fn shapedAt(c: *const Context, y: i32) bool {
        for (c.floats.items()) |f| {
            if (f.shape != null and f.top <= y and f.bottom > y) return true;
        }
        return false;
    }

    /// Whether a float reaches into the band from `top` to `bottom` at
    /// all, its box beside `from` to `to` or not.
    pub fn anyIn(c: *const Context, top: i32, bottom: i32) bool {
        const low = @max(bottom, top + 1);
        for (c.floats.items()) |f| {
            if (f.meets(top, low)) return true;
        }
        return false;
    }

    /// Whether a float's margin box meets the box from `x0` to `x1` over
    /// the band from `top` to `bottom`.
    pub fn overlaps(c: *const Context, top: i32, bottom: i32, x0: i32, x1: i32) bool {
        const low = @max(bottom, top + 1);
        for (c.floats.items()) |f| {
            // One of no width meets nothing across, as Chrome 159 fits a
            // box beside it (zero-width-floats; since html.library 1.77).
            if (f.meets(top, low) and f.left < f.right and x0 < f.right and f.left < x1) return true;
        }
        return false;
    }

    /// Where the room next changes below `y`: the nearest bottom of a
    /// float that reaches below it; null where none does.
    pub fn nextEdge(c: *const Context, y: i32) ?i32 {
        var next: ?i32 = null;
        for (c.floats.items()) |f| {
            if (f.bottom > y and (next == null or f.bottom < next.?)) next = f.bottom;
        }
        return next;
    }

    /// The bottom of the lowest float a box clearing `which` goes
    /// below; null where there is none.
    pub fn clearance(c: *const Context, which: Clear) ?i32 {
        return c.clearanceFrom(which, 0);
    }

    /// The same of the floats placed from the `from`th on.
    pub fn clearanceFrom(c: *const Context, which: Clear, from: usize) ?i32 {
        var low: ?i32 = null;
        for (c.floats.items()[@min(from, c.floats.len)..]) |f| {
            if (f.letter) continue;
            const counts = switch (which) {
                .none => false,
                .left => f.side == .left,
                .right => f.side == .right,
                .both => true,
            };
            if (counts and (low == null or f.bottom > low.?)) low = f.bottom;
        }
        return low;
    }

    /// The bottom of the lowest float of all, and of the lowest
    /// initial letter: what a flow root's height reaches to, as Blink's
    /// `ClearanceOffsetIncludingInitialLetter` has it.
    pub fn lowest(c: *const Context) ?i32 {
        var low: ?i32 = null;
        for (c.floats.items()) |f| {
            if (low == null or f.bottom > low.?) low = f.bottom;
        }
        return low;
    }

    /// The bottom of the lowest initial letter on the side `which`
    /// clears, or on both (since 1.72): Blink's `InitialLetterClearance
    /// Offset`, which a float on that side, a flow root and a paragraph
    /// that begins with an initial letter of its own go below. Null
    /// where there is none.
    pub fn letterClearance(c: *const Context, which: Clear) ?i32 {
        var low: ?i32 = null;
        for (c.floats.items()) |f| {
            if (!f.letter) continue;
            const counts = switch (which) {
                .none => false,
                .left => f.side == .left,
                .right => f.side == .right,
                .both => true,
            };
            if (counts and (low == null or f.bottom > low.?)) low = f.bottom;
        }
        return low;
    }

    /// An initial letter's room (since 1.72): from `x0` to `x1` across,
    /// `y0` to `y1` down - none where it comes to nothing -, on its
    /// side. No float placed later is kept below its top, as Blink adds
    /// its exclusion.
    pub fn addLetter(c: *Context, memory: Memory, side: Side, x0: i32, y0: i32, x1: i32, y1: i32) Error!void {
        try c.floats.append(memory, .{ .left = x0, .top = y0, .right = @max(x0, x1), .bottom = @max(y0, y1), .side = side, .letter = true });
    }

    /// Where a float whose margin box is `width` by `height`, floated to
    /// `side` and met at `y`, goes within `from` to `to`: the top left
    /// of its margin box (CSS 2's 9.5.1).
    pub fn place(c: *const Context, side: Side, width: i32, height: i32, y: i32, from: i32, to: i32) [2]i32 {
        var at = @max(y, c.lowest_top);
        var tries: usize = 0;
        while (true) : (tries += 1) {
            const r = c.room(at, at +| @max(height, 1), from, to, false);
            if (width <= r.width() or !r.intruded or tries > c.floats.len) {
                const x = if (side == .left) r.left else r.right - width;
                return .{ x, at };
            }
            at = c.nextEdge(at) orelse {
                const x = if (side == .left) from else to - width;
                return .{ x, at };
            };
        }
    }

    /// A float placed: its margin box from (`x`, `y`), `width` by
    /// `height`.
    pub fn add(c: *Context, memory: Memory, side: Side, x: i32, y: i32, width: i32, height: i32, shape: ?*const shape_mod.Exclusion) Error!void {
        try c.floats.append(memory, .{ .left = x, .top = y, .right = x +| width, .bottom = y +| height, .side = side, .shape = shape });
        c.lowest_top = @max(c.lowest_top, y);
    }

    /// No float met later goes above `y`: a line holding what came
    /// before it is there (CSS 2's 9.5.1 rule 6).
    pub fn below(c: *Context, y: i32) void {
        c.lowest_top = @max(c.lowest_top, y);
    }
};
