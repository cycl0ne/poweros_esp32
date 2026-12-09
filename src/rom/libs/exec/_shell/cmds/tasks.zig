// SPDX-License-Identifier: MPL-2.0
//! tasks [from] [name]: what each core runs, then the ready and waiting
//! tasks - with the number `kill` takes, the core each runs on and the
//! core it is pinned to - and how often exec has dispatched and idled.
//!
//! At most `max_shown` rows are printed. A number is the first row to
//! print, counted from 0, so `tasks 40` shows the ones after the first
//! forty; a word shows only the tasks whose name holds it, in any case,
//! so `tasks ladybird` or `tasks thread`. Both may be given. Past the
//! rows printed the rest are counted, and the line says how to see them.
//!
//! The lists are copied out under Disable - it keeps them still on every
//! core - and printed after, so the output never holds them. The rows and
//! their lines are the ROM debugger's too (`debug/_lists.zig`).

const _shell = @import("../shell.zig");
const _lists = @import("../../debug/_lists.zig");
const _task = @import("../../task/_task.zig");
const Shell = _shell.Shell;
const Args = _shell.Args;

pub const name = "tasks";
pub const usage = "tasks [from] [name]";
pub const help =
    \\  tasks                list tasks, the first forty
    \\  tasks <from>         list tasks from row <from> on (tasks 40: the next forty)
    \\  tasks <name>         list the tasks whose name holds <name>, in any case
    \\
;

/// How many tasks are copied out; the rest are counted, not shown.
const max_shown = 40;

/// The longest name filter: a task's name is copied as 16 characters.
const filter_max = 16;

const Rows = _lists.Copied(_lists.tasks, max_shown);

/// What the walk hands each row to: the rows before `from` and those the
/// filter leaves out are dropped, the rest kept in `rows`.
const Picked = struct {
    rows: *Rows,
    from: u32,
    seen: u32 = 0,
    filter: []const u8,

    pub fn add(picked: *Picked, row: *const _lists.tasks.Row) void {
        if (!holds(row.name[0..], picked.filter)) return;
        defer picked.seen += 1;
        if (picked.seen < picked.from) return;
        picked.rows.add(row);
    }

    pub fn brokenOff(picked: *Picked, address: usize) void {
        picked.rows.brokenOff(address);
    }
};

fn lower(c: u8) u8 {
    return if (c >= 'A' and c <= 'Z') c + ('a' - 'A') else c;
}

/// Whether the NUL-ended `task_name` holds `part`, in any case.
fn holds(task_name: []const u8, part: []const u8) bool {
    if (part.len == 0) return true;
    var len: usize = 0;
    while (len < task_name.len and task_name[len] != 0) len += 1;
    if (part.len > len) return false;
    var at: usize = 0;
    while (at + part.len <= len) : (at += 1) {
        var same = true;
        for (part, 0..) |c, i| {
            if (lower(task_name[at + i]) != lower(c)) {
                same = false;
                break;
            }
        }
        if (same) return true;
    }
    return false;
}

pub fn run(shell: *Shell, args: *Args) anyerror!void {
    var from: u32 = 0;
    var filter_text: [filter_max + 1]u8 = undefined;
    var filter: []const u8 = "";
    while (args.next()) |word| {
        if (_shell.parseNumber(word)) |number| {
            from = number;
        } else {
            if (word.len > filter_max) {
                shell.print("tasks: a name is %u characters at most\n", .{@as(u32, filter_max)});
                return;
            }
            @memcpy(filter_text[0..word.len], word);
            filter = filter_text[0..word.len];
        }
    }
    var rows: Rows = .{};
    var picked: Picked = .{ .rows = &rows, .from = from, .filter = filter };
    // Walked without a lock: each core has its own lists under its own
    // lock and a core holds one at a time, so a listing of the machine
    // is a sweep, not one moment. A task that moves between cores while
    // it is made may be seen twice or not at all, and a list changed
    // under the walk is cut off where it stops making sense.
    _lists.tasks.each(.trusted, shell.base, &picked);
    const totals = _lists.tasks.totals(shell.base);
    rows.print(shell);
    if (rows.more != 0) {
        const next = from + @as(u32, @intCast(rows.count));
        if (filter.len != 0) {
            filter_text[filter.len] = 0;
            shell.print("(tasks %u %s for those)\n", .{ next, @as([*:0]const u8, @ptrCast(&filter_text)) });
        } else {
            shell.print("(tasks %u for those)\n", .{next});
        }
    }
    _lists.tasks.printTotals(shell, totals);
}

const std = @import("std");
const testing = std.testing;

test "a task's name holds a part in any case" {
    try testing.expect(holds("C command 60-3 [\x00", "command"));
    try testing.expect(holds("Ladybird\x00", "LADY"));
    try testing.expect(holds("anything\x00", ""));
    try testing.expect(!holds("C thread\x00", "threads"));
    try testing.expect(!holds("ab\x00cd", "cd"));
}
