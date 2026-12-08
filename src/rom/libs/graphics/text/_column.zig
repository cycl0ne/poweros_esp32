// SPDX-License-Identifier: MPL-2.0
//! A text set in a column of vertical text (`RPTAG_TextOrientation`,
//! since 0.65): which of its clusters stand upright and which are
//! turned a quarter with the line, and where each stands across the
//! column.
//!
//! **One rule for the machine and the host.** graphics' text calls cut
//! a text so (`_shaped.zig`), and htmlcompare - which draws
//! web-platform-tests' reftests on the host as html.library draws them
//! - imports this file and cuts its texts the same way, so that what
//! passes there stands as the machine draws it. It needs nothing but
//! the SDK.
//!
//! **The cut** (`cut`). A text is taken a cluster at a time
//! (`unicode.clusterEnd`): a letter with its marks stands as its letter
//! does. Neighbouring clusters that stand the same way are one stretch,
//! and the stretches follow one another in the order the text is read.
//! - `mixed` (CSS's `text-orientation: mixed`): by the cluster's first
//!   character's Vertical_Orientation (UAX #50,
//!   `unicode.verticalOrientation`) - U and Tu upright, R turned, and Tr
//!   upright where the font that draws it has a form of it for a column
//!   (`vert`, or the forms Unicode has for one), else turned. Which font
//!   has one is the caller's to answer (`columnForm`).
//! - `upright`: every cluster upright.
//! - `sideways`, `sideways_left`: every cluster turned.
//!
//! **Across the column.** An upright glyph stands where its font sets it
//! from the column's middle line (`TEXTDIR_TOP_TO_BOTTOM`). A turned
//! stretch in a `mixed` or `upright` column has the middle of its line's
//! ascent and descent on the middle line, as the browsers set it
//! (`rise`); in a `sideways` column the point is on the turned baseline
//! itself. A glyph of a font that does not shape its text stands upright
//! in a cell as tall as the font, the middle of its advance on the
//! middle line (`cell`).

const sdk = @import("sdk");
const graphics = sdk.graphics;
const unicode = sdk.utility.unicode;
const utf8 = sdk.utility.utf8;

/// How a text stands: `RPTAG_TextOrientation`'s values.
pub const Orientation = enum(u32) {
    horizontal = graphics.TEXTORIENT_HORIZONTAL,
    mixed = graphics.TEXTORIENT_MIXED,
    upright = graphics.TEXTORIENT_UPRIGHT,
    sideways = graphics.TEXTORIENT_SIDEWAYS,
    sideways_left = graphics.TEXTORIENT_SIDEWAYS_LEFT,

    /// The orientation `value` names, or null for none.
    pub fn of(value: usize) ?Orientation {
        return if (value <= graphics.TEXTORIENT_SIDEWAYS_LEFT) @enumFromInt(value) else null;
    }

    /// Whether the text is set in a column.
    pub fn column(orientation: Orientation) bool {
        return orientation != .horizontal;
    }

    /// Whether the column is the line turned a quarter counter-clockwise,
    /// read up from the point; the others are it turned clockwise, read
    /// down.
    pub fn upward(orientation: Orientation) bool {
        return orientation == .sideways_left;
    }

    /// Whether a turned stretch is set with the middle of its line on
    /// the column's middle line (`rise`), rather than with its baseline
    /// on the point.
    pub fn centred(orientation: Orientation) bool {
        return orientation == .mixed or orientation == .upright;
    }
};

/// A piece of a text whose clusters stand the same way: the bytes from
/// `start` to `end`.
pub const Stretch = struct {
    start: usize,
    end: usize,
    upright: bool,
};

/// Whether `cluster`, which is not empty, stands upright in a text of
/// `orientation`. `context.columnForm(cluster)` is asked for a Tr
/// cluster in a `mixed` text alone: whether the font that draws it has a
/// form of it for a column.
pub fn upright(orientation: Orientation, cluster: []const u8, context: anytype) bool {
    return switch (orientation) {
        .horizontal, .sideways, .sideways_left => false,
        .upright => true,
        .mixed => {
            const first = utf8.read(cluster).char;
            return switch (unicode.verticalOrientation(@intCast(@min(first, utf8.last)))) {
                .upright, .transformed_upright => true,
                .rotated => false,
                .transformed_rotated => context.columnForm(cluster),
            };
        },
    };
}

/// The stretches of `bytes` in a text of `orientation`, one after
/// another (`Cut.next`). `context` answers `columnForm` as `upright`
/// asks it.
pub fn cut(bytes: []const u8, orientation: Orientation, context: anytype) Cut(@TypeOf(context)) {
    return .{ .bytes = bytes, .orientation = orientation, .context = context };
}

/// What `cut` answers.
pub fn Cut(comptime Context: type) type {
    return struct {
        bytes: []const u8,
        orientation: Orientation,
        context: Context,
        at: usize = 0,
        /// How the cluster at `at` stands, where the last stretch looked
        /// at it already.
        next_upright: ?bool = null,

        const Self = @This();

        /// The next stretch, or null past the text's end.
        pub fn next(self: *Self) ?Stretch {
            if (self.at >= self.bytes.len) return null;
            const start = self.at;
            var end = clusterAfter(self.bytes, start);
            const standing = self.next_upright orelse self.stands(start, end);
            self.next_upright = null;
            while (end < self.bytes.len) {
                const after = clusterAfter(self.bytes, end);
                const following = self.stands(end, after);
                if (following != standing) {
                    self.next_upright = following;
                    break;
                }
                end = after;
            }
            self.at = end;
            return .{ .start = start, .end = end, .upright = standing };
        }

        fn stands(self: *Self, from: usize, to: usize) bool {
            return upright(self.orientation, self.bytes[from..to], self.context);
        }
    };
}

/// Where the cluster that starts at `at` ends: at least a byte on.
fn clusterAfter(bytes: []const u8, at: usize) usize {
    return @max(unicode.clusterEnd(bytes, at), at + 1);
}

/// How far a turned stretch's baseline lies from the column's middle
/// line, towards its descent - to the left in a column read down: half
/// its line's ascent less its descent, the half rounded down, so that
/// the line's box stands half a pixel to the right of the middle where
/// it cannot stand on it, as an upright glyph of an odd width does.
/// `ascent` and `descent` are in one unit, and so is the answer.
///
/// INPUTS:
/// - `ascent` - how far the line reaches above its baseline.
/// - `descent` - and below it.
pub fn rise(ascent: i32, descent: i32) i32 {
    return @divFloor(ascent - descent, 2);
}

/// Where a glyph of a font that does not shape stands upright in a
/// column, and how far it moves the point down it: a cell as tall as
/// the line, its glyph's advance centred on the middle line - half of
/// it, rounded down, to the left -, its baseline as far below the
/// cell's top as the line's.
pub const Cell = struct {
    /// Down the column.
    advance: i32,
    /// From the point - on the middle line at the cell's top - to the
    /// glyph's origin: right, and up.
    x: i32,
    y: i32,
};

/// The cell of a glyph `width` across in a line `height` tall whose
/// baseline is `baseline` below its top.
pub fn cell(width: i32, height: i32, baseline: i32) Cell {
    return .{ .advance = height, .x = -@divFloor(width, 2), .y = -baseline };
}

const testing = @import("std").testing;

/// A font that has a form for a column of the corner bracket alone.
const Forms = struct {
    asked: *u32,

    pub fn columnForm(forms: Forms, cluster: []const u8) bool {
        forms.asked.* += 1;
        return utf8.read(cluster).char == 0x300C;
    }
};

test "a mixed text: ideographs and kana upright, Latin turned, a Tr character by the font's forms" {
    var asked: u32 = 0;
    const forms = Forms{ .asked = &asked };
    // 漢字 (U), "ab" (R), ー (Tr, no form), 「 (Tr, a form), 。 (Tu).
    const text = "\u{6F22}\u{5B57}ab\u{30FC}\u{300C}\u{3002}";
    var stretches = cut(text, .mixed, forms);
    try testing.expectEqual(Stretch{ .start = 0, .end = 6, .upright = true }, stretches.next().?);
    try testing.expectEqual(Stretch{ .start = 6, .end = 11, .upright = false }, stretches.next().?);
    try testing.expectEqual(Stretch{ .start = 11, .end = 17, .upright = true }, stretches.next().?);
    try testing.expect(stretches.next() == null);
    // Each Tr character asked once.
    try testing.expectEqual(@as(u32, 2), asked);

    // A mark stands with its letter: é turned whole, a Latin letter
    // with a mark that is itself U is still turned.
    stretches = cut("e\u{301}\u{6F22}", .mixed, forms);
    try testing.expectEqual(Stretch{ .start = 0, .end = 3, .upright = false }, stretches.next().?);
    try testing.expectEqual(Stretch{ .start = 3, .end = 6, .upright = true }, stretches.next().?);

    // Upright and sideways: one stretch, and nothing asked.
    asked = 0;
    stretches = cut(text, .upright, forms);
    try testing.expectEqual(Stretch{ .start = 0, .end = text.len, .upright = true }, stretches.next().?);
    try testing.expect(stretches.next() == null);
    stretches = cut(text, .sideways_left, forms);
    try testing.expectEqual(Stretch{ .start = 0, .end = text.len, .upright = false }, stretches.next().?);
    try testing.expectEqual(@as(u32, 0), asked);
    // Nothing for no text, and a byte that is no UTF-8 stands as U+FFFD
    // does: upright.
    stretches = cut("", .mixed, forms);
    try testing.expect(stretches.next() == null);
    stretches = cut("a\xFF", .mixed, forms);
    try testing.expectEqual(Stretch{ .start = 0, .end = 1, .upright = false }, stretches.next().?);
    try testing.expectEqual(Stretch{ .start = 1, .end = 2, .upright = true }, stretches.next().?);
}

test "a turned line's middle on the column's, an upright cell's" {
    // 13 above, 3 below: the baseline 5 left of the middle line, the
    // line's 16 rows from 8 left of it to 8 right.
    try testing.expectEqual(@as(i32, 5), rise(13, 3));
    // 15 and 4: 19 rows, from 9 left to 10 right, as an upright glyph
    // 19 wide stands.
    try testing.expectEqual(@as(i32, 5), rise(15, 4));
    try testing.expectEqual(@as(i32, 9), rise(15, 4) + 4);
    try testing.expectEqual(@as(i32, -1), rise(3, 4));
    try testing.expectEqual(Cell{ .advance = 16, .x = -4, .y = -13 }, cell(8, 16, 13));
    try testing.expectEqual(Cell{ .advance = 16, .x = -4, .y = -13 }, cell(9, 16, 13));
    try testing.expectEqual(Orientation.sideways_left, Orientation.of(graphics.TEXTORIENT_SIDEWAYS_LEFT).?);
    try testing.expect(Orientation.of(5) == null);
}
