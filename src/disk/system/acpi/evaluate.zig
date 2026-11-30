// SPDX-License-Identifier: MIT
//! The Evaluate page: a name read, or its method run with the arguments
//! typed - a number (decimal, or hexadecimal after "0x" or "$") as an
//! integer, anything else as a string, one in double quotes with its
//! spaces - and what it answered shown as a tree: an integer in
//! hexadecimal and in decimal - an identity's (`_HID`, `_CID`) as its
//! seven characters instead -, a string in quotes, a buffer's bytes
//! sixteen a row below it, a package's values below it, a name by its
//! path, and what is no data by its kind and path - in as many rows as
//! a list keeps, the last saying how many more there would be. A method
//! is the firmware's own code, and one run here may change the machine.

const sdk = @import("sdk");
const acpi = sdk.resources.acpi;
const lb = sdk.gadgets.listbrowser;
const ExecBase = sdk.interface.exec.ExecBase;
const AcpiBase = sdk.interface.acpi.AcpiBase;
const line_file = @import("line.zig");
const Line = line_file.Line;
const Rows = line_file.Rows;
const Text = line_file.Text;
const Id = line_file.Id;
const spanOf = line_file.spanOf;
const devices = @import("devices.zig");

/// The most arguments a method takes.
pub const args_most = 7;
/// The longest path and arguments typed.
pub const path_most = 160;
pub const args_text_most = 256;
/// The most rows an answer is shown in, one of the list's kept for the
/// row that counts those left out.
const rows_most = line_file.rows_most - 1;
const bytes_a_row = 16;

pub const column_count = 1;
pub const column_titles = [column_count]Id{.MSG_COLUMN_ANSWER};
pub const column_weights = [column_count]u16{100};
pub const column_flags = [column_count]u16{lb.COLUMN_NOSORT};

/// The arguments, made from the text typed: their values, and the
/// strings' bytes they point at.
pub const Args = struct {
    values: [args_most]acpi.AcpiValue = @splat(.{}),
    count: u32 = 0,
    texts: [args_text_most + args_most]u8 = @splat(0),
};

/// The words of `typed` taken as arguments; false where there are more
/// than a method takes.
pub fn parse(typed: [*:0]const u8, args: *Args) bool {
    args.count = 0;
    var at: usize = 0;
    var used: usize = 0;
    while (true) {
        while (typed[at] == ' ' or typed[at] == '\t') at += 1;
        if (typed[at] == 0) return true;
        if (args.count == args_most) return false;
        const quoted = typed[at] == '"';
        if (quoted) at += 1;
        const start = used;
        while (typed[at] != 0) : (at += 1) {
            if (quoted and typed[at] == '"') break;
            if (!quoted and (typed[at] == ' ' or typed[at] == '\t')) break;
            if (used + 1 >= args.texts.len) break;
            args.texts[used] = typed[at];
            used += 1;
        }
        if (quoted and typed[at] == '"') at += 1;
        args.texts[used] = 0;
        const word = args.texts[start..used];
        used += 1;
        const value = &args.values[args.count];
        if (!quoted) {
            if (numberOf(word)) |number| {
                value.* = .{ .kind = acpi.ACPI_VALUE_INTEGER, .integer = number };
                args.count += 1;
                continue;
            }
        }
        value.* = .{ .kind = acpi.ACPI_VALUE_STRING, .count = @intCast(word.len), .to = .{ .text = @ptrCast(&args.texts[start]) } };
        args.count += 1;
    }
}

/// A number: decimal, or hexadecimal after "0x" or "$"; null where the
/// word is no number.
fn numberOf(word: []const u8) ?u64 {
    var digits = word;
    var base: u64 = 10;
    if (digits.len > 2 and digits[0] == '0' and (digits[1] == 'x' or digits[1] == 'X')) {
        digits = digits[2..];
        base = 16;
    } else if (digits.len > 1 and digits[0] == '$') {
        digits = digits[1..];
        base = 16;
    }
    if (digits.len == 0) return null;
    var value: u64 = 0;
    for (digits) |char| {
        const digit: u64 = switch (char) {
            '0'...'9' => char - '0',
            'a'...'f' => char - 'a' + 10,
            'A'...'F' => char - 'A' + 10,
            else => return null,
        };
        if (digit >= base) return null;
        value = value *% base +% digit;
    }
    return value;
}

/// What the name answered, as rows; a row that says why where it
/// answered nothing.
pub fn run(sys: *ExecBase, ab: *AcpiBase, words: *const Text, path: [*:0]const u8, args: *const Args, rows: *Rows, cells: []Line) void {
    rows.begin(sys);
    var err: u32 = 0;
    const given: ?[*]const acpi.AcpiValue = if (args.count != 0) &args.values else null;
    const answered = ab.EvaluateAcpi(null, path, given, args.count, &err) orelse {
        cells[0].clear();
        cells[0].word(words, switch (err) {
            acpi.ACPIERR_NOT_FOUND => .MSG_EVAL_NOT_FOUND,
            acpi.ACPIERR_FAILED => .MSG_EVAL_FAILED,
            acpi.ACPIERR_BAD_ARGS => .MSG_EVAL_BAD_ARGS,
            acpi.ACPIERR_NO_MEMORY => .MSG_EVAL_NO_MEMORY,
            acpi.ACPIERR_NOT_STARTED => .MSG_EVAL_NOT_STARTED,
            else => .MSG_EVAL_FAILED,
        });
        _ = rows.add(sys, cells, 0, 0, 0);
        return;
    };
    defer ab.FreeAcpiValue(answered);
    var shown: Shown = .{ .sys = sys, .ab = ab, .words = words, .rows = rows, .cells = cells, .identity = isIdentity(path) };
    shown.showValue(answered, 0);
    if (shown.left_out == 0) return;
    cells[0].clear();
    cells[0].say(words, .MSG_EVAL_MORE_ROWS, .{shown.left_out});
    _ = rows.add(sys, cells, 0, shown.count, 0);
}

/// Whether the path's last name is `_HID` or `_CID`, whose integers are
/// shown as the identities they stand for.
fn isIdentity(path: [*:0]const u8) bool {
    const text = spanOf(path);
    if (text.len < 4) return false;
    const last = text[text.len - 4 ..];
    return line_file.same(last, "_HID") or line_file.same(last, "_CID");
}

const Shown = struct {
    sys: *ExecBase,
    ab: *AcpiBase,
    words: *const Text,
    rows: *Rows,
    cells: []Line,
    identity: bool,
    count: u32 = 0,
    /// The rows there was no room for.
    left_out: u32 = 0,

    fn row(shown: *Shown, depth: u32) void {
        if (shown.count == rows_most) {
            shown.left_out += 1;
            return;
        }
        _ = shown.rows.add(shown.sys, shown.cells[0..1], @intCast(@min(depth, 0xFFFF)), shown.count, 0);
        shown.count += 1;
    }

    fn showValue(shown: *Shown, answer: *const acpi.AcpiValue, depth: u32) void {
        const sys = shown.sys;
        const words = shown.words;
        const cell = &shown.cells[0];
        cell.clear();
        switch (answer.kind) {
            acpi.ACPI_VALUE_INTEGER => {
                var eisa: [7]u8 = undefined;
                if (shown.identity and devices.eisaText(answer.integer, &eisa)) {
                    cell.put(&eisa);
                } else {
                    cell.add(sys, "0x%lx (%lu)", .{ answer.integer, answer.integer });
                }
                shown.row(depth);
            },
            acpi.ACPI_VALUE_STRING => {
                cell.put("\"");
                cell.put(answer.to.text[0..answer.count]);
                cell.put("\"");
                shown.row(depth);
            },
            acpi.ACPI_VALUE_BUFFER => {
                cell.say(words, .MSG_EVAL_BUFFER, .{answer.count});
                shown.row(depth);
                shown.showBytes(answer.to.bytes[0..answer.count], depth + 1);
            },
            acpi.ACPI_VALUE_PACKAGE => {
                cell.say(words, .MSG_EVAL_PACKAGE, .{answer.count});
                shown.row(depth);
                for (answer.to.elements[0..answer.count]) |*element| shown.showValue(element, depth + 1);
            },
            acpi.ACPI_VALUE_REFERENCE => {
                var path: [devices.path_room]u8 = @splat(0);
                _ = shown.ab.GetAcpiPath(answer.to.node, &path, devices.path_room);
                cell.say(words, .MSG_EVAL_NAME, .{@as([*:0]const u8, @ptrCast(&path))});
                shown.row(depth);
            },
            acpi.ACPI_VALUE_OTHER => {
                var path: [devices.path_room]u8 = @splat(0);
                _ = shown.ab.GetAcpiPath(answer.to.node, &path, devices.path_room);
                cell.say(words, .MSG_EVAL_OTHER, .{ words.get(kindWord(answer.integer)), @as([*:0]const u8, @ptrCast(&path)) });
                shown.row(depth);
            },
            else => {
                cell.word(words, .MSG_EVAL_NOTHING);
                shown.row(depth);
            },
        }
    }

    /// A buffer's bytes, sixteen a row, each row with the place of its
    /// first; the rows past those the answer may take counted.
    fn showBytes(shown: *Shown, all: []const u8, depth: u32) void {
        const cell = &shown.cells[0];
        var at: usize = 0;
        while (at < all.len) : (at += bytes_a_row) {
            if (shown.count == rows_most) {
                shown.left_out += @intCast((all.len - at + bytes_a_row - 1) / bytes_a_row);
                return;
            }
            cell.clear();
            cell.add(shown.sys, "%04x:", .{@as(u32, @intCast(at))});
            for (all[at..@min(at + bytes_a_row, all.len)]) |byte| cell.add(shown.sys, " %02x", .{@as(u32, byte)});
            shown.row(depth);
        }
    }
};

fn kindWord(kind: u64) Id {
    return switch (kind) {
        acpi.ACPI_TYPE_FIELD_UNIT => .MSG_TYPE_FIELD,
        acpi.ACPI_TYPE_DEVICE => .MSG_TYPE_DEVICE,
        acpi.ACPI_TYPE_EVENT => .MSG_TYPE_EVENT,
        acpi.ACPI_TYPE_METHOD => .MSG_TYPE_METHOD,
        acpi.ACPI_TYPE_MUTEX => .MSG_TYPE_MUTEX,
        acpi.ACPI_TYPE_REGION => .MSG_TYPE_REGION,
        acpi.ACPI_TYPE_POWER => .MSG_TYPE_POWER,
        acpi.ACPI_TYPE_PROCESSOR => .MSG_TYPE_PROCESSOR,
        acpi.ACPI_TYPE_THERMAL => .MSG_TYPE_THERMAL,
        acpi.ACPI_TYPE_BUFFER_FIELD => .MSG_TYPE_BUFFER_FIELD,
        acpi.ACPI_TYPE_DDB_HANDLE => .MSG_TYPE_TABLE,
        acpi.ACPI_TYPE_DEBUG => .MSG_TYPE_DEBUG,
        else => .MSG_TYPE_OTHER,
    };
}
