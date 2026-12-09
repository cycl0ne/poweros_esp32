// SPDX-License-Identifier: MIT
//! The matcher: a compiled program run over a text by backtracking.
//!
//! The slots are the groups' places, a start and an end each, then the
//! registers the loops count in. A place is a byte offset into the text,
//! `REGEXP_UNSET` for a group that took no part. The stack holds two
//! kinds of entries: a slot's value before it was changed (the slot and
//! the value, two words), and a point to go back to (where in the
//! program, where in the text, the point below it and its kind, four
//! words); `bp` is the stack's height just above the newest point. When
//! an instruction does not match, the slots are put back as they were and
//! the newest point is taken up again; a lookahead's point ends the
//! lookahead's failure, a split's tries its other way. A lookahead that
//! matches drops the points made inside it and keeps what they would put
//! back, so that the slots it set are undone if the match backtracks past
//! it.
//!
//! The slots and the stack start in the caller's frame, 32 words each;
//! more slots, and a stack that grows past it, are blocks of exec's, the
//! stack's growing by half again. Every 10000 steps back or round a loop
//! the matcher looks at the calling task's signals and stops at a Ctrl-C,
//! leaving it set.
//!
//! The text is UTF-8, read a character at a time both ways: a byte that
//! starts no whole sequence is a character of its own, U+DC00 plus its
//! value. With Latin-1 each byte is the character of its value.

const sdk = @import("sdk");
const exec = sdk.exec;
const regexp = sdk.regexp;
const ExecBase = sdk.interface.exec.ExecBase;
const UnicodeBase = sdk.interface.unicode.UnicodeBase;
const _program = @import("../program/_program.zig");
const _buffer = @import("../compile/_buffer.zig");
const _escape = @import("../compile/_escape.zig");
const _escapes = @import("../classes/_escapes.zig");
const _case = @import("../classes/_case.zig");
const Op = _program.Op;

const getU16 = _buffer.getU16;
const getU32 = _buffer.getU32;

/// A group that took no part.
pub const unset: usize = regexp.REGEXP_UNSET;

/// The slots and the stack's words the caller's frame holds.
pub const frame_words = 32;

/// Steps between two looks at the signals.
const poll_steps = 10_000;

/// What a point on the stack goes back to.
const Kind = enum(usize) { split, lookahead, negative_lookahead };

pub const Failure = error{ NoMemory, Break };

pub const Machine = struct {
    sys: *ExecBase,
    ub: *UnicodeBase,
    /// The program, after the header.
    program: [*]const u8,
    text: [*]const u8,
    end: usize,
    latin1: bool,
    /// Case by the simple folding (`u`, `v`) or by the upper case.
    unicode: bool,
    groups: usize,
    slots: [*]usize,
    stack: [*]usize,
    stack_size: usize,
    /// The stack is a block of exec's, not the caller's.
    stack_owned: bool = false,
    countdown: u32 = poll_steps,

    /// The stack's block given back, if it has one.
    pub fn free(machine: *Machine) void {
        if (machine.stack_owned) machine.sys.FreeVec(machine.stack);
        machine.stack_owned = false;
    }

    /// Room for `more` words above `height`.
    fn room(machine: *Machine, height: usize, more: usize) Failure!void {
        if (machine.stack_size - height >= more) return;
        const size = @max(machine.stack_size + machine.stack_size / 2, height + more);
        const block: [*]usize = @ptrCast(@alignCast(machine.sys.AllocVec(size * @sizeOf(usize), exec.MEMF_ANY) orelse return error.NoMemory));
        @memcpy(block[0..height], machine.stack[0..height]);
        machine.free();
        machine.stack = block;
        machine.stack_size = size;
        machine.stack_owned = true;
    }

    /// One step counted; a Ctrl-C at every `poll_steps`th.
    fn poll(machine: *Machine) Failure!void {
        machine.countdown -= 1;
        if (machine.countdown != 0) return;
        machine.countdown = poll_steps;
        if (machine.sys.SetSignal(0, 0) & exec.SIGBREAKF_CTRL_C != 0) return error.Break;
    }

    /// Slot `index` set to `value`, its old value kept on the stack.
    fn save(machine: *Machine, height: *usize, index: usize, value: usize) Failure!void {
        try machine.room(height.*, 2);
        machine.stack[height.*] = index;
        machine.stack[height.* + 1] = machine.slots[index];
        height.* += 2;
        machine.slots[index] = value;
    }

    /// As `save`, keeping the old value only once since the newest point.
    fn saveOnce(machine: *Machine, height: *usize, point: usize, index: usize, value: usize) Failure!void {
        var at = height.*;
        while (at > point) : (at -= 2) {
            if (machine.stack[at - 2] == index) {
                machine.slots[index] = value;
                return;
            }
        }
        try machine.save(height, index, value);
    }

    /// A point to go back to, made the newest.
    fn push(machine: *Machine, height: *usize, point: *usize, pc: usize, place: usize, kind: Kind) Failure!void {
        try machine.room(height.*, 4);
        machine.stack[height.*..][0..4].* = .{ pc, place, point.*, @intFromEnum(kind) };
        height.* += 4;
        point.* = height.*;
    }

    // --- the text --------------------------------------------------------

    /// The character at `at`, of a text that ends at `end`; `at` past it.
    fn next(machine: *const Machine, at: *usize, end: usize) u32 {
        if (machine.latin1) {
            const char = machine.text[at.*];
            at.* += 1;
            return char;
        }
        return _escape.readUtf8(machine.text, at, end);
    }

    fn peek(machine: *const Machine, at: usize) u32 {
        var place = at;
        return machine.next(&place, machine.end);
    }

    /// The character before `at`, not before `start`; `at` back to it.
    fn previous(machine: *const Machine, at: *usize, start: usize) u32 {
        const text = machine.text;
        const place = at.*;
        const last = text[place - 1];
        if (machine.latin1 or last < 0x80) {
            at.* = place - 1;
            return last;
        }
        // A continuation byte: the start of the sequence it ends, if the
        // bytes from there are one.
        if (last & 0xC0 == 0x80) {
            var back: usize = 2;
            while (back <= 4 and place - start >= back) : (back += 1) {
                const lead = text[place - back];
                if (lead & 0xC0 == 0x80) continue;
                var after = place - back;
                const char = _escape.readUtf8(text, &after, place);
                if (after == place) {
                    at.* = place - back;
                    return char;
                }
                break;
            }
        }
        at.* = place - 1;
        return 0xDC00 + @as(u32, last);
    }

    fn peekPrevious(machine: *const Machine, at: usize) u32 {
        var place = at;
        return machine.previous(&place, 0);
    }

    fn canonical(machine: *const Machine, char: u32) u32 {
        return _case.canonical(machine.ub, char, machine.unicode);
    }

    // --- the run ----------------------------------------------------------

    /// The program run from `start`: whether it matched, the groups in
    /// the slots.
    pub fn run(machine: *Machine, start: usize) Failure!bool {
        const program = machine.program;
        const slots = machine.slots;
        const end = machine.end;
        var pc: usize = 0;
        var place = start;
        var height: usize = 0;
        var point: usize = 0;
        while (true) {
            const op: Op = @enumFromInt(program[pc]);
            pc += 1;
            const matched: bool = switch (op) {
                .match => return true,
                .lookahead_match => blk: {
                    // Up to the lookahead's point; what the points above
                    // it would put back is kept below the next one.
                    const top = height;
                    while (true) {
                        const above = height;
                        height = point;
                        const stack = machine.stack;
                        pc = stack[height - 4];
                        place = stack[height - 3];
                        point = stack[height - 2];
                        const kind: Kind = @enumFromInt(stack[height - 1]);
                        stack[height - 1] = above;
                        height -= 4;
                        if (kind == .lookahead) break;
                    }
                    if (height != 0) {
                        const stack = machine.stack;
                        var from = height;
                        while (from < top) {
                            const kept_end = stack[from + 3];
                            from += 4;
                            while (from < kept_end) : (from += 1) {
                                stack[height] = stack[from];
                                height += 1;
                            }
                        }
                    }
                    break :blk true;
                },
                .negative_lookahead_match => blk: {
                    // The lookahead matched: back to its point, undone,
                    // and from there on as a failure.
                    while (true) {
                        const stack = machine.stack;
                        while (height > point) : (height -= 2) slots[stack[height - 2]] = stack[height - 1];
                        pc = stack[height - 4];
                        place = stack[height - 3];
                        point = stack[height - 2];
                        const kind: Kind = @enumFromInt(stack[height - 1]);
                        height -= 4;
                        if (kind == .negative_lookahead) break;
                    }
                    break :blk false;
                },
                .char, .char_i, .char32, .char32_i => blk: {
                    const wide = op == .char32 or op == .char32_i;
                    const value: u32 = if (wide) getU32(program + pc) else getU16(program + pc);
                    pc += if (wide) 4 else 2;
                    if (place >= end) break :blk false;
                    var char = machine.next(&place, end);
                    if (op == .char_i or op == .char32_i) char = machine.canonical(char);
                    break :blk char == value;
                },
                .split_goto_first, .split_next_first => blk: {
                    const offset = getU32(program + pc);
                    pc += 4;
                    var other = jump(pc, offset);
                    if (op == .split_goto_first) {
                        const first = other;
                        other = pc;
                        pc = first;
                    }
                    try machine.push(&height, &point, other, place, .split);
                    break :blk true;
                },
                .lookahead, .negative_lookahead => blk: {
                    const offset = getU32(program + pc);
                    pc += 4;
                    const kind: Kind = if (op == .lookahead) .lookahead else .negative_lookahead;
                    try machine.push(&height, &point, jump(pc, offset), place, kind);
                    break :blk true;
                },
                .goto => blk: {
                    pc = jump(pc + 4, getU32(program + pc));
                    try machine.poll();
                    break :blk true;
                },
                .line_start, .line_start_m => blk: {
                    if (place == 0) break :blk true;
                    if (op == .line_start) break :blk false;
                    break :blk isLineTerminator(machine.peekPrevious(place));
                },
                .line_end, .line_end_m => blk: {
                    if (place == end) break :blk true;
                    if (op == .line_end) break :blk false;
                    break :blk isLineTerminator(machine.peek(place));
                },
                .dot => blk: {
                    if (place == end) break :blk false;
                    break :blk !isLineTerminator(machine.next(&place, end));
                },
                .any => blk: {
                    if (place == end) break :blk false;
                    _ = machine.next(&place, end);
                    break :blk true;
                },
                .space, .not_space => blk: {
                    if (place == end) break :blk false;
                    break :blk _escapes.isSpace(machine.next(&place, end)) == (op == .space);
                },
                .save_start, .save_end => blk: {
                    const group: usize = program[pc];
                    pc += 1;
                    try machine.save(&height, 2 * group + @intFromBool(op == .save_end), place);
                    break :blk true;
                },
                .save_reset => blk: {
                    var group: usize = program[pc];
                    const last: usize = program[pc + 1];
                    pc += 2;
                    while (group <= last) : (group += 1) {
                        try machine.save(&height, 2 * group, unset);
                        try machine.save(&height, 2 * group + 1, unset);
                    }
                    break :blk true;
                },
                .set_i32 => blk: {
                    const index = 2 * machine.groups + program[pc];
                    const value = getU32(program + pc + 1);
                    pc += 5;
                    try machine.saveOnce(&height, point, index, value);
                    break :blk true;
                },
                .loop => blk: {
                    const index = 2 * machine.groups + program[pc];
                    const offset = getU32(program + pc + 1);
                    pc += 5;
                    const count = @as(u32, @truncate(slots[index])) -% 1;
                    try machine.saveOnce(&height, point, index, count);
                    if (count != 0) {
                        pc = jump(pc, offset);
                        try machine.poll();
                    }
                    break :blk true;
                },
                .loop_split_goto_first, .loop_split_next_first, .loop_check_adv_split_goto_first, .loop_check_adv_split_next_first => blk: {
                    const index = 2 * machine.groups + program[pc];
                    const limit = getU32(program + pc + 1);
                    const offset = getU32(program + pc + 5);
                    pc += 9;
                    const count = @as(u32, @truncate(slots[index])) -% 1;
                    try machine.saveOnce(&height, point, index, count);
                    if (count > limit) {
                        // Below the least: round again.
                        pc = jump(pc, offset);
                        try machine.poll();
                        break :blk true;
                    }
                    const checks = op == .loop_check_adv_split_goto_first or op == .loop_check_adv_split_next_first;
                    if (checks and slots[index + 1] == place and count != limit) break :blk false;
                    if (count != 0) {
                        var other = jump(pc, offset);
                        if (op == .loop_split_goto_first or op == .loop_check_adv_split_goto_first) {
                            const first = other;
                            other = pc;
                            pc = first;
                        }
                        try machine.push(&height, &point, other, place, .split);
                    }
                    break :blk true;
                },
                .set_char_pos => blk: {
                    const index = 2 * machine.groups + program[pc];
                    pc += 1;
                    try machine.saveOnce(&height, point, index, place);
                    break :blk true;
                },
                .check_advance => blk: {
                    const index = 2 * machine.groups + program[pc];
                    pc += 1;
                    break :blk slots[index] != place;
                },
                .word_boundary, .word_boundary_i, .not_word_boundary, .not_word_boundary_i => blk: {
                    const ignore_case = op == .word_boundary_i or op == .not_word_boundary_i;
                    const boundary = op == .word_boundary or op == .word_boundary_i;
                    const before = place != 0 and isWord(machine.peekPrevious(place), ignore_case);
                    const after = place < end and isWord(machine.peek(place), ignore_case);
                    break :blk (before != after) == boundary;
                },
                .back_reference, .back_reference_i, .backward_back_reference, .backward_back_reference_i => blk: {
                    const count: usize = program[pc];
                    const list = program + pc + 1;
                    pc += 1 + count;
                    const ignore_case = op == .back_reference_i or op == .backward_back_reference_i;
                    const forward = op == .back_reference or op == .back_reference_i;
                    for (list[0..count]) |group| {
                        if (group >= machine.groups) break :blk false;
                        const first = slots[2 * @as(usize, group)];
                        const past = slots[2 * @as(usize, group) + 1];
                        // The first of them that took part.
                        if (first == unset or past == unset) continue;
                        if (forward) {
                            var from = first;
                            while (from < past) {
                                if (place >= end) break :blk false;
                                var wanted = machine.next(&from, past);
                                var char = machine.next(&place, end);
                                if (ignore_case) {
                                    wanted = machine.canonical(wanted);
                                    char = machine.canonical(char);
                                }
                                if (wanted != char) break :blk false;
                            }
                        } else {
                            var from = past;
                            while (from > first) {
                                if (place == 0) break :blk false;
                                var wanted = machine.previous(&from, first);
                                var char = machine.previous(&place, 0);
                                if (ignore_case) {
                                    wanted = machine.canonical(wanted);
                                    char = machine.canonical(char);
                                }
                                if (wanted != char) break :blk false;
                            }
                        }
                        break;
                    }
                    break :blk true;
                },
                .range, .range_i => blk: {
                    const count: usize = getU16(program + pc);
                    const ranges = program + pc + 2;
                    pc += 2 + 4 * count;
                    if (place >= end) break :blk false;
                    var char = machine.next(&place, end);
                    if (op == .range_i) char = machine.canonical(char);
                    // 0xFFFF as the last range's last: everything above.
                    if (char >= 0xFFFF and getU16(ranges + 4 * (count - 1) + 2) == 0xFFFF) break :blk true;
                    break :blk inRanges(ranges, count, 2, char);
                },
                .range32, .range32_i => blk: {
                    const count: usize = getU16(program + pc);
                    const ranges = program + pc + 2;
                    pc += 2 + 8 * count;
                    if (place >= end) break :blk false;
                    var char = machine.next(&place, end);
                    if (op == .range32_i) char = machine.canonical(char);
                    break :blk inRanges(ranges, count, 4, char);
                },
                .prev => blk: {
                    if (place == 0) break :blk false;
                    _ = machine.previous(&place, 0);
                    break :blk true;
                },
                .invalid => false,
            };
            if (matched) continue;

            // No match: back to the newest point that is no lookahead's,
            // each slot put back on the way.
            while (true) {
                if (point == 0) return false;
                const stack = machine.stack;
                while (height > point) : (height -= 2) slots[stack[height - 2]] = stack[height - 1];
                pc = stack[height - 4];
                place = stack[height - 3];
                point = stack[height - 2];
                const kind: Kind = @enumFromInt(stack[height - 1]);
                height -= 4;
                if (kind != .lookahead) break;
            }
            try machine.poll();
        }
    }
};

/// `at` moved by a jump's offset, a signed 32-bit number.
fn jump(at: usize, offset: u32) usize {
    const signed: isize = @as(i32, @bitCast(offset));
    return at +% @as(usize, @bitCast(signed));
}

fn isLineTerminator(char: u32) bool {
    return char == '\n' or char == '\r' or char == 0x2028 or char == 0x2029;
}

/// A character of `\w`; without care for case also the two that fold
/// into it.
fn isWord(char: u32, ignore_case: bool) bool {
    return switch (char) {
        '0'...'9', 'A'...'Z', 'a'...'z', '_' => true,
        0x017F, 0x212A => ignore_case,
        else => false,
    };
}

/// Whether `char` is in the sorted ranges, a first and a last of `width`
/// bytes each.
fn inRanges(ranges: [*]const u8, count: usize, comptime width: usize, char: u32) bool {
    const read = if (width == 2) getU16 else getU32;
    if (char < read(ranges)) return false;
    if (char > read(ranges + (count - 1) * 2 * width + width)) return false;
    var low: usize = 0;
    var high: usize = count;
    while (low < high) {
        const middle = (low + high) / 2;
        const range = ranges + middle * 2 * width;
        if (char < read(range)) {
            high = middle;
        } else if (char > read(range + width)) {
            low = middle + 1;
        } else return true;
    }
    return false;
}

/// Where a match from `start` begins: `start`, or past the character it
/// is inside of.
pub fn characterStart(text: [*]const u8, end: usize, start: usize) usize {
    if (start == 0 or start >= end or text[start] & 0xC0 != 0x80) return start;
    var back: usize = 1;
    while (back <= 3 and start >= back) : (back += 1) {
        const lead = text[start - back];
        if (lead & 0xC0 == 0x80) continue;
        var after = start - back;
        _ = _escape.readUtf8(text, &after, end);
        return if (after > start) after else start;
    }
    return start;
}
