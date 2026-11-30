// SPDX-License-Identifier: MIT
//! The texts the window shows, and the rows its lists are made of.
//!
//! **A line** is text a gadget points at, put together piece by piece -
//! plain text, a number, a format RawDoFmt writes, a string of the
//! catalog's, a value as acpi.resource writes it - written over where it
//! is and never moved, so that a gadget may keep it; what does not fit is
//! cut before a whole character.
//!
//! **Rows** are a list's rows as its gadget shows them, and the rows made
//! next: made anew each time the window reads again, and handed to the
//! gadget only where they differ from what it shows, so that a list that
//! did not change is not drawn again. Each list keeps its own two in the
//! window's state, made there once and never moved: an exec list points
//! at itself.

const sdk = @import("sdk");
const exec = sdk.exec;
const locale = sdk.locale;
const lb = sdk.gadgets.listbrowser;
const acpi = sdk.resources.acpi;
const strings = @import("strings");
const ExecBase = sdk.interface.exec.ExecBase;
const AcpiBase = sdk.interface.acpi.AcpiBase;

pub const Text = locale.Strings(strings);
pub const Id = strings.Id;

/// The most bytes a line holds: the longest message with the longest
/// path in each catalog's language - a character of Cyrillic two bytes,
/// of Devanagari three.
pub const line_most = 320;

pub const Line = struct {
    bytes: [line_most + 1]u8 = @splat(0),
    length: usize = 0,

    pub fn clear(line: *Line) void {
        line.length = 0;
        line.bytes[0] = 0;
    }

    pub fn ptr(line: *const Line) [*:0]const u8 {
        return @ptrCast(&line.bytes);
    }

    pub fn slice(line: *const Line) []const u8 {
        return line.bytes[0..line.length];
    }

    /// `text` after what the line holds, cut before a whole character
    /// where it does not fit: a UTF-8 continuation byte is never a
    /// character's first.
    pub fn put(line: *Line, text: []const u8) void {
        var length = @min(text.len, line_most - line.length);
        if (length < text.len) {
            while (length > 0 and text[length] & 0xC0 == 0x80) length -= 1;
        }
        @memcpy(line.bytes[line.length..][0..length], text[0..length]);
        line.length += length;
        line.bytes[line.length] = 0;
    }

    pub fn putZ(line: *Line, text: [*:0]const u8) void {
        line.put(spanOf(text));
    }

    /// `format` with `args` after what the line holds, written by
    /// RawDoFmt: numbers, and the firmware's own names.
    pub fn add(line: *Line, sys: *ExecBase, comptime format: [:0]const u8, args: anytype) void {
        comptime exec.checkFormat(format, @TypeOf(args));
        const stream = exec.fmtStream(args);
        _ = sys.RawDoFmt(format, &stream, &putChar, line);
    }

    /// The catalog's string `id` with `args` after what the line holds.
    pub fn say(line: *Line, words: *const Text, comptime id: Id, args: anytype) void {
        const written = words.format(line.bytes[line.length..], id, args);
        line.length += written.len;
    }

    /// The catalog's string `id`, known only as the window runs, after
    /// what the line holds.
    pub fn word(line: *Line, words: *const Text, id: Id) void {
        line.putZ(words.get(id));
    }

    /// `given` after what the line holds, as acpi.resource writes a value
    /// (FormatAcpiValue) with `flags`: plain ASCII, so cut wherever the
    /// line is full.
    pub fn value(line: *Line, ab: *AcpiBase, given: *const acpi.AcpiValue, flags: u32) void {
        const room: u32 = @intCast(line_most - line.length + 1);
        line.length += ab.FormatAcpiValue(given, flags, line.bytes[line.length..].ptr, room);
    }

    /// ", " where the line holds something already: between the words of
    /// a list.
    pub fn comma(line: *Line) void {
        if (line.length != 0) line.put(", ");
    }

    fn putChar(char: u8, data: ?*anyopaque) callconv(.c) void {
        const line: *Line = @ptrCast(@alignCast(data.?));
        if (char == 0 or line.length >= line_most) return;
        line.bytes[line.length] = char;
        line.length += 1;
        line.bytes[line.length] = 0;
    }
};

pub fn spanOf(text: [*:0]const u8) []const u8 {
    var length: usize = 0;
    while (text[length] != 0) length += 1;
    return text[0..length];
}

pub fn same(one: []const u8, other: []const u8) bool {
    if (one.len != other.len) return false;
    for (one, other) |a, b| {
        if (a != b) return false;
    }
    return true;
}

/// As many rows as a list keeps: rows past them are not made. A row's
/// `user_data` is below it.
pub const rows_most = 512;

/// A list's rows: those its gadget shows, and those made next.
///
/// The rows made next are compared with those shown by their `user_data`,
/// each list's own number for what a row shows, and not by their places:
/// a press on a heading sorts the rows shown, and given back the gadget
/// sorts the rows made next as well. A branch opened or closed by hand
/// stays so in the rows that take its place.
pub const Rows = struct {
    shown: exec.List = .{},
    fresh: exec.List = .{},
    columns: usize = 1,
    /// How many rows are made next.
    count: usize = 0,
    /// The rows shown by their `user_data`, as `changed` found them.
    by_data: [rows_most]?*lb.Row = @splat(null),

    /// Both lists made empty, in place.
    pub fn init(rows: *Rows, columns: usize) void {
        rows.shown.init(.unknown);
        rows.fresh.init(.unknown);
        rows.columns = columns;
        rows.count = 0;
    }

    /// The rows made next started anew.
    pub fn begin(rows: *Rows, sys: *ExecBase) void {
        lb.freeRows(sys, &rows.fresh);
        rows.count = 0;
    }

    /// A row of `cells`, one for each column, `depth` deep in the tree,
    /// added to the rows made next, its branch open; false where the list
    /// is full or there is no memory.
    pub fn add(rows: *Rows, sys: *ExecBase, cells: []Line, depth: u16, user_data: usize, flags: u16) bool {
        if (rows.count == rows_most or user_data >= rows_most) return false;
        var texts: [8][*:0]const u8 = undefined;
        const count = @min(cells.len, texts.len, rows.columns);
        for (cells[0..count], 0..) |*cell, index| texts[index] = cell.ptr();
        const row = lb.allocRow(sys, texts[0..count], depth) orelse return false;
        row.user_data = user_data;
        row.flags = flags | lb.ROW_OPEN;
        sys.AddTail(&rows.fresh, &row.node);
        rows.count += 1;
        return true;
    }

    /// Whether the rows made next show something else than those shown:
    /// another number of rows, or a row whose texts, depth or mark differ
    /// from those of the row shown with its `user_data`.
    pub fn changed(rows: *Rows) bool {
        @memset(&rows.by_data, null);
        var shown_count: usize = 0;
        var theirs = rows.shown.iterator();
        while (theirs.next()) |node| {
            const row: *lb.Row = @fieldParentPtr("node", node);
            if (row.user_data >= rows_most) return true;
            rows.by_data[row.user_data] = row;
            shown_count += 1;
        }
        if (shown_count != rows.count) return true;
        var mine = rows.fresh.iterator();
        while (mine.next()) |node| {
            const row: *lb.Row = @fieldParentPtr("node", node);
            const other = rows.by_data[row.user_data] orelse return true;
            if (row.depth != other.depth or row.flags & lb.ROW_MARKED != other.flags & lb.ROW_MARKED) return true;
            for (0..rows.columns) |column| {
                const one = row.cells[column] orelse "";
                const theirs_text = other.cells[column] orelse "";
                if (!same(spanOf(one), spanOf(theirs_text))) return true;
            }
        }
        return false;
    }

    /// The rows shown given back and the rows made next put in their
    /// place, each with the branch of the row it replaces opened or closed
    /// as that was - after `changed`, with the gadget's list taken from it
    /// first and given back after, by the caller.
    pub fn takeFresh(rows: *Rows, sys: *ExecBase) void {
        var mine = rows.fresh.iterator();
        while (mine.next()) |node| {
            const row: *lb.Row = @fieldParentPtr("node", node);
            const other = rows.by_data[row.user_data] orelse continue;
            row.flags = (row.flags & ~lb.ROW_OPEN) | (other.flags & lb.ROW_OPEN);
        }
        @memset(&rows.by_data, null);
        lb.freeRows(sys, &rows.shown);
        while (sys.RemHead(&rows.fresh)) |node| sys.AddTail(&rows.shown, node);
        rows.count = 0;
    }

    /// The place among the rows shown, as they were made, of the first
    /// whose `user_data` is `wanted`; LISTBROWSER_NONE where none is.
    pub fn placeOf(rows: *Rows, wanted: ?usize) u32 {
        const data = wanted orelse return lb.LISTBROWSER_NONE;
        var place: u32 = 0;
        var walk = rows.shown.iterator();
        while (walk.next()) |node| {
            const row: *lb.Row = @fieldParentPtr("node", node);
            if (row.user_data == data) return place;
            place += 1;
        }
        return lb.LISTBROWSER_NONE;
    }

    /// Every row given back.
    pub fn free(rows: *Rows, sys: *ExecBase) void {
        lb.freeRows(sys, &rows.shown);
        lb.freeRows(sys, &rows.fresh);
        rows.count = 0;
    }
};
