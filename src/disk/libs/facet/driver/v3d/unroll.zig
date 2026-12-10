//! nir_opt_loop_unroll's complex_unroll (nir_opt_loop_unroll.c:337-456),
//! on the words, before the walk reads them (since facet 1.296).
//!
//! A loop nir_loop_analyze finds two terminators of, one of a trip count
//! and one of none, is unrolled where the cost allows, each copy of its
//! body in the other arm of the second terminator's if in the copy before
//! (complex_unroll_loop_body, :236-293; process_loops, :1119-1148). The
//! loops `planLoop` in compile.zig gives here are a for or a while loop's:
//! nir_opt_loop has peeled the first test (opt_loop_peel_initial_break,
//! nir_opt_loop.c:412-502), so the test of the count is the terminator
//! second, its break taken out, and the copies are its trip count and one
//! more (:355-386), the header's code ahead of each and once more past
//! the last. The second terminator is an if at the top level of the
//! body, one arm of which ends in the break (nir_is_trivial_loop_if,
//! nir_loop_analyze.h:80-94): the break goes to the if's merge block, and
//! the rest of the copy, with the copies after it, is the if's other arm
//! (move_cf_list_into_loop_term, :211-219).
//!
//! What is made is the words of those ifs, which the walk reads as any:
//! nir_opt_peephole_select and the passes after it come out as for a
//! selection written so. The words are SSA: each copy past the first has
//! ids of its own, its header phis the values the copy before brought
//! back. What the loop leaves, its merge block's phis and the values of
//! its header code read past it, is a phi in the merge block of each
//! copy's if, as the phis loop_prepare_for_unroll makes registers of at
//! the loop's exit come back to once into SSA has run (:48-74).

const std = @import("std");
const sdk = @import("sdk");
const spirv = sdk.facet.spirv;
const functions = @import("functions.zig");

pub const Error = error{ Branches, OutOfMemory };

const none: u32 = 0xFFFF_FFFF;

/// What `unrolled` makes: the words, and the labels of the first block of
/// the way on of the first copy's if and of the second copy's (none where
/// there is one copy alone). What the walk reads between the two is the
/// rest of the first copy, the header's code and the second copy up to
/// its if with its break's arm: each block of the loop once, whose cost
/// it measures for a trip's.
pub const Unrolled = struct { words: []const u32, from: u32, to: u32 };

/// A block of the loop's: its label, where its OpLabel is and where the
/// words past its terminator start, its terminator's start, and its
/// OpSelectionMerge's and OpLoopMerge's, that of a loop in the loop
/// (none: none).
const Block = struct {
    label: u32,
    at: u32,
    end: u32 = 0,
    terminator_at: u32 = none,
    selection_at: u32 = none,
    loop_at: u32 = none,
};

/// A value the loop leaves: the type of its phis; the value the second
/// terminator's break brings, and the value the last copy does, each as
/// the loop's words name it; the id its phi in the loop's merge block
/// keeps; and whether the words past the loop are to read that phi for
/// the value, a value of the header's code read past it.
const Leaving = struct { type_id: u32, broken: u32, last: u32, result: u32, renamed: bool };

const Unroller = struct {
    allocator: std.mem.Allocator,
    bound: u32,
    next: u32,
    most_ids: u32,
    /// Each id's place among the loop's own, or none.
    own: []u32,
    /// For each copy past the first, each of the loop's ids' own there
    /// (0: none made yet).
    fresh: [][]u32,
    /// The header's phis, by place: the value on the way in and the one
    /// on the way back (none: no phi).
    phi_in: []u32,
    phi_back: []u32,
    body: std.ArrayList(u32) = .empty,

    /// A new id, within the compiler's most.
    fn made(u: *Unroller) Error!u32 {
        if (u.next >= u.most_ids) return Error.Branches;
        u.next += 1;
        return u.next - 1;
    }

    /// The id copy `k` has for the loop's `id`: the id itself in the
    /// first copy, a header phi the value on the way in there and the
    /// value the copy before brought back in the others; an id the loop
    /// does not make, itself.
    fn map(u: *Unroller, k: u32, id: u32) Error!u32 {
        if (id >= u.bound) return id;
        const place = u.own[id];
        if (place == none) return id;
        if (u.phi_in[place] != none) return if (k == 0) u.phi_in[place] else u.map(k - 1, u.phi_back[place]);
        if (k == 0) return id;
        const slot = &u.fresh[k][place];
        if (slot.* == 0) slot.* = try u.made();
        return slot.*;
    }

    fn put(u: *Unroller, op: spirv.Op, operands: []const u32) Error!void {
        try u.body.append(u.allocator, (@as(u32, @intCast(operands.len + 1)) << 16) | @intFromEnum(op));
        try u.body.appendSlice(u.allocator, operands);
    }

    /// `instruction` in copy `k`: each id the copy's.
    fn copy(u: *Unroller, k: u32, instruction: spirv.Instruction) Error!void {
        try u.body.append(u.allocator, instruction.words[0]);
        for (instruction.operands(), 0..) |word, operand| {
            try u.body.append(u.allocator, if (functions.literalAt(instruction.op, operand)) word else try u.map(k, word));
        }
    }
};

/// The words with the loop whose header is labelled `header` unrolled as
/// complex_unroll unrolls it, its body copied `runs` times; or
/// `Error.Branches` where the loop is of no shape that is (the shapes
/// `planLoop` gives here), or more ids than `most_ids` would be wanted.
pub fn unrolled(words: []const u32, allocator: std.mem.Allocator, header: u32, runs: u32, most_ids: u32) Error!Unrolled {
    if (words.len < spirv.header_words or runs == 0) return Error.Branches;
    const bound = words[3];
    if (bound > most_ids or header == 0 or header >= bound) return Error.Branches;

    // The declarations, and where the functions start.
    const global = try allocator.alloc(bool, bound);
    @memset(global, false);
    var reader = spirv.Reader.of(words);
    var functions_at: u32 = none;
    while (reader.next() catch return Error.Branches) |instruction| {
        if (instruction.op == .function) {
            functions_at = reader.at - @as(u32, @intCast(instruction.words.len));
            break;
        }
        if (functions.declarationResult(instruction.op)) |k| {
            const operands = instruction.operands();
            if (k >= operands.len or operands[k] >= bound) return Error.Branches;
            global[operands[k]] = true;
        }
    }
    if (functions_at == none) return Error.Branches;

    // The header's OpLabel, the start of its function, and the ids that
    // function names before it: the ones the loop does not make.
    const seen = try allocator.alloc(bool, bound);
    @memset(seen, false);
    var header_at: u32 = none;
    reader.at = functions_at;
    while (reader.next() catch return Error.Branches) |instruction| {
        const start = reader.at - @as(u32, @intCast(instruction.words.len));
        if (instruction.op == .function) {
            @memset(seen, false);
            continue;
        }
        if (instruction.op == .label and instruction.words.len == 2 and instruction.words[1] == header) {
            header_at = start;
            break;
        }
        try note(seen, global, instruction);
    }
    if (header_at == none) return Error.Branches;

    // The loop's words: its blocks, from the header to its merge block,
    // and the ids it makes.
    var u = Unroller{
        .allocator = allocator,
        .bound = bound,
        .next = bound,
        .most_ids = most_ids,
        .own = try allocator.alloc(u32, bound),
        .fresh = try allocator.alloc([]u32, runs + 1),
        .phi_in = &.{},
        .phi_back = &.{},
    };
    @memset(u.own, none);
    var own_count: u32 = 0;
    u.own[header] = own_count;
    own_count += 1;
    var blocks: std.ArrayList(Block) = .empty;
    var merge: u32 = none;
    var continue_target: u32 = none;
    var merge_at: u32 = none;
    reader.at = header_at;
    while (reader.next() catch return Error.Branches) |instruction| {
        const start = reader.at - @as(u32, @intCast(instruction.words.len));
        const operands = instruction.operands();
        if (instruction.op != .label and blocks.items.len == 0) return Error.Branches;
        switch (instruction.op) {
            .label => {
                if (operands.len != 1) return Error.Branches;
                if (blocks.items.len != 0) {
                    const last = &blocks.items[blocks.items.len - 1];
                    if (last.terminator_at == none) return Error.Branches;
                    last.end = start;
                }
                if (operands[0] == merge) {
                    merge_at = start;
                    break;
                }
                try blocks.append(allocator, .{ .label = operands[0], .at = start });
            },
            .loop_merge => {
                if (operands.len < 3) return Error.Branches;
                if (blocks.items.len == 1) {
                    if (merge != none) return Error.Branches;
                    merge = operands[0];
                    continue_target = operands[1];
                } else blocks.items[blocks.items.len - 1].loop_at = start;
            },
            .selection_merge => blocks.items[blocks.items.len - 1].selection_at = start,
            .branch, .branch_conditional => blocks.items[blocks.items.len - 1].terminator_at = start,
            // Each of these makes nir_loop_analyze find another way out,
            // or another loop: no shape complex_unroll takes.
            .switch_on, .kill, .returns, .return_value, .@"unreachable", .function, .function_end => return Error.Branches,
            else => {},
        }
        for (operands, 0..) |word, k| {
            if (functions.literalAt(instruction.op, k)) continue;
            if (word >= bound) return Error.Branches;
            if (global[word] or seen[word] or word == merge or u.own[word] != none) continue;
            u.own[word] = own_count;
            own_count += 1;
        }
    }
    if (merge_at == none or blocks.items.len < 2) return Error.Branches;
    for (0..runs + 1) |k| {
        u.fresh[k] = try allocator.alloc(u32, own_count);
        @memset(u.fresh[k], 0);
    }
    u.phi_in = try allocator.alloc(u32, own_count);
    u.phi_back = try allocator.alloc(u32, own_count);
    @memset(u.phi_in, none);
    @memset(u.phi_back, none);
    const labels = try allocator.alloc(bool, bound);
    @memset(labels, false);
    for (blocks.items) |b| labels[b.label] = true;

    // The header's code: its block, and the blocks it branches on to,
    // up to the test, a conditional branch of no selection.
    var test_at: usize = 0;
    var body: u32 = none;
    while (true) : (test_at += 1) {
        if (test_at == blocks.items.len) return Error.Branches;
        const b = blocks.items[test_at];
        if (b.selection_at != none or b.loop_at != none) return Error.Branches;
        const terminator = instructionAt(words, b.terminator_at);
        const operands = terminator.operands();
        if (terminator.op == .branch_conditional) {
            if (operands.len < 3) return Error.Branches;
            body = if (operands[2] == merge) operands[1] else if (operands[1] == merge) operands[2] else return Error.Branches;
            break;
        }
        if (test_at + 1 == blocks.items.len or operands[0] != blocks.items[test_at + 1].label) return Error.Branches;
    }
    if (test_at + 1 == blocks.items.len or blocks.items[test_at + 1].label != body) return Error.Branches;

    // The body, walked by its constructs: each if's header, its arms,
    // then its merge block, as NIR's control flow list has them (spirv-opt
    // may put an arm past the merge block). One way out, a break that ends
    // an arm of an if at its top level or is that if's branch; no other
    // jump; one way back. `order` is the blocks in that order, the
    // header's code first, as each copy is put.
    var order: std.ArrayList(usize) = .empty;
    for (0..test_at + 1) |index| try order.append(allocator, index);
    const visited = try allocator.alloc(bool, blocks.items.len);
    @memset(visited, false);
    // A run of blocks to walk: from a label up to `stop`, at a depth of
    // the body's ifs, in an arm (its first label) of the if at the top
    // level whose header is `top` (none: at the top level).
    const Run = struct { from: u32, stop: u32, depth: u32, top: usize, arm: u32 };
    var pending: std.ArrayList(Run) = .empty;
    var broken_from: usize = none;
    var back_from: usize = none;
    var selection: usize = none;
    var broken_arm: u32 = none;
    // Twice: the second time with the arm of the break's if that breaks
    // first, so that the way on is put last, the words past the if right
    // past its end, for `joined` to make one block of them as
    // move_cf_list_into_loop_term does (nir_opt_loop_unroll.c:211-219).
    for (0..2) |pass| {
        const found_selection = selection;
        const found_arm = broken_arm;
        order.shrinkRetainingCapacity(test_at + 1);
        @memset(visited, false);
        pending.clearRetainingCapacity();
        broken_from = none;
        back_from = none;
        selection = none;
        broken_arm = none;
        try pending.append(allocator, .{ .from = body, .stop = header, .depth = 0, .top = none, .arm = none });
        while (pending.pop()) |run| {
            var label = run.from;
            while (label != run.stop) {
                const index = indexOf(blocks.items, label);
                if (index == none or index <= test_at or visited[index]) return Error.Branches;
                visited[index] = true;
                try order.append(allocator, index);
                const b = blocks.items[index];
                if (b.loop_at != none) {
                    // A loop in the loop, put whole, as it is: its blocks
                    // those its header reaches short of its merge block,
                    // none of which leaves it but for that. The walk on
                    // from there.
                    const inner = instructionAt(words, b.loop_at).operands();
                    if (inner.len < 3 or !labels[inner[0]]) return Error.Branches;
                    visited[index] = false;
                    order.shrinkRetainingCapacity(order.items.len - 1);
                    const first = order.items.len;
                    try placeLoop(allocator, words, blocks.items, labels, index, inner[0], .{ header, merge, continue_target }, visited, &order);
                    std.mem.sort(usize, order.items[first..], {}, std.sort.asc(usize));
                    label = inner[0];
                    continue;
                }
                const terminator = instructionAt(words, b.terminator_at);
                const operands = terminator.operands();
                const targets: []const u32 = if (terminator.op == .branch) operands[0..1] else if (operands.len >= 3) operands[1..3] else return Error.Branches;
                var own_merge: u32 = none;
                if (b.selection_at != none) {
                    const merge_of = instructionAt(words, b.selection_at).operands();
                    if (merge_of.len < 2 or !labels[merge_of[0]] or terminator.op != .branch_conditional) return Error.Branches;
                    own_merge = merge_of[0];
                }
                for (targets) |target| {
                    if (target == merge) {
                        // The break: the if's own branch, or the end of a
                        // block of its arm.
                        const own_branch = own_merge != none and run.depth == 0;
                        const arm_end = own_merge == none and run.depth == 1;
                        if (broken_from != none or !(own_branch or arm_end)) return Error.Branches;
                        broken_from = index;
                        selection = if (own_branch) index else run.top;
                        broken_arm = if (own_branch) merge else run.arm;
                    } else if (target == header) {
                        if (run.depth != 0 or back_from != none or terminator.op != .branch) return Error.Branches;
                        back_from = index;
                    } else if (target == continue_target and run.depth != 0 and target != run.stop and target != own_merge) {
                        // A continue: another jump.
                        return Error.Branches;
                    } else if (!labels[target]) return Error.Branches;
                }
                if (own_merge != none) {
                    // The merge block on, once the arms are: the first arm
                    // put last, to be walked first.
                    try pending.append(allocator, .{ .from = own_merge, .stop = run.stop, .depth = run.depth, .top = run.top, .arm = run.arm });
                    const top = if (run.depth == 0) index else run.top;
                    const breaks_second = pass == 1 and index == found_selection and operands[2] == found_arm;
                    for (if (breaks_second) [2]usize{ 1, 2 } else [2]usize{ 2, 1 }) |k| {
                        const target = operands[k];
                        if (target == own_merge or target == merge or (k == 2 and target == operands[1])) continue;
                        try pending.append(allocator, .{ .from = target, .stop = own_merge, .depth = run.depth + 1, .top = top, .arm = if (run.depth == 0) target else run.arm });
                    }
                    break;
                }
                if (operands[0] == merge or operands[0] == header) break;
                label = operands[0];
            }
        }
        if (broken_from == none or back_from == none) return Error.Branches;
        for (visited[test_at + 1 ..]) |each| if (!each) return Error.Branches;
    }
    // The if's way on: its branch that is not to the break's arm.
    const way_on: u32 = way: {
        const operands = instructionAt(words, blocks.items[selection].terminator_at).operands();
        if (operands[1] == operands[2]) return Error.Branches;
        if (operands[1] == broken_arm) break :way operands[2];
        if (operands[2] == broken_arm) break :way operands[1];
        return Error.Branches;
    };

    // The header's phis: each of a value on the way in and one on the
    // way back.
    reader.at = blocks.items[0].at;
    while (reader.at < blocks.items[0].end) {
        const instruction = (reader.next() catch return Error.Branches) orelse return Error.Branches;
        if (instruction.op != .phi) continue;
        const operands = instruction.operands();
        if (operands.len != 6) return Error.Branches;
        const back_label = blocks.items[back_from].label;
        const in_side: usize = if (operands[5] == back_label) 2 else if (operands[3] == back_label) 4 else return Error.Branches;
        const place = u.own[operands[1]];
        if (place == none) return Error.Branches;
        u.phi_in[place] = operands[in_side];
        u.phi_back[place] = operands[6 - in_side];
    }

    // What the loop leaves: its merge block's phis, each of a value from
    // the test's block and one from the break's; and each id of the
    // header's code read past the loop. The loop's other ids are read
    // nowhere past it.
    const test_label = blocks.items[test_at].label;
    const broken_label = blocks.items[broken_from].label;
    var leaving: std.ArrayList(Leaving) = .empty;
    reader.at = merge_at;
    _ = reader.next() catch return Error.Branches;
    var past_phis: u32 = reader.at;
    while (reader.next() catch return Error.Branches) |instruction| {
        if (instruction.op != .phi) break;
        const operands = instruction.operands();
        if (operands.len != 6) return Error.Branches;
        const last_at: usize = if (operands[3] == test_label and operands[5] == broken_label) 2 else if (operands[5] == test_label and operands[3] == broken_label) 4 else return Error.Branches;
        try leaving.append(allocator, .{ .type_id = operands[0], .broken = operands[6 - last_at], .last = operands[last_at], .result = operands[1], .renamed = false });
        past_phis = reader.at;
    }
    const header_code_end = blocks.items[test_at].end;
    const read_past = try allocator.alloc(bool, own_count);
    @memset(read_past, false);
    var function_end: u32 = none;
    // Read before the loop, by a phi of a loop around it (the branch into
    // the loop names its header); and past it.
    reader.at = functions_at;
    while (reader.at < header_at) {
        const instruction = (reader.next() catch return Error.Branches) orelse return Error.Branches;
        for (instruction.operands(), 0..) |word, k| {
            if (functions.literalAt(instruction.op, k) or word >= bound or word == header or u.own[word] == none) continue;
            read_past[u.own[word]] = true;
        }
    }
    reader.at = past_phis;
    while (reader.next() catch return Error.Branches) |instruction| {
        for (instruction.operands(), 0..) |word, k| {
            if (functions.literalAt(instruction.op, k) or word >= bound or u.own[word] == none) continue;
            read_past[u.own[word]] = true;
        }
        if (instruction.op == .function_end) {
            function_end = reader.at;
            break;
        }
    }
    if (function_end == none) return Error.Branches;
    reader.at = blocks.items[0].at;
    while (reader.at < header_code_end) {
        const instruction = (reader.next() catch return Error.Branches) orelse return Error.Branches;
        const operands = instruction.operands();
        if (instruction.op == .label or noResult(instruction.op) or operands.len < 2 or operands[1] >= bound) continue;
        const place = u.own[operands[1]];
        if (place == none or !read_past[place]) continue;
        read_past[place] = false;
        try leaving.append(allocator, .{ .type_id = operands[0], .broken = operands[1], .last = operands[1], .result = try u.made(), .renamed = true });
    }
    for (read_past) |each| if (each) return Error.Branches;

    // The merge blocks of the copies' ifs: the loop's own for the first.
    const merges = try allocator.alloc(u32, runs);
    merges[0] = merge;
    for (merges[1..]) |*each| each.* = try u.made();

    // The copies: `runs` of the body, then the header's code once more.
    for (0..runs + 1) |copy_index| {
        const k: u32 = @intCast(copy_index);
        for (order.items) |index| {
            if (k == runs and index > test_at) break;
            const b = blocks.items[index];
            reader.at = b.at;
            while (reader.at < b.end) {
                const instruction = (reader.next() catch return Error.Branches) orelse return Error.Branches;
                const operands = instruction.operands();
                switch (instruction.op) {
                    .phi => if (index == 0) continue,
                    .loop_merge => if (index == 0) continue,
                    .selection_merge => if (index == selection) {
                        var made = try allocator.dupe(u32, operands);
                        made[0] = merges[k];
                        try u.put(.selection_merge, made);
                        continue;
                    },
                    .branch => {
                        if (operands[0] == merge) {
                            try u.put(.branch, &.{merges[k]});
                            continue;
                        }
                        if (operands[0] == header) {
                            try u.put(.branch, &.{try u.map(k + 1, header)});
                            continue;
                        }
                    },
                    .branch_conditional => {
                        if (index == test_at) {
                            try u.put(.branch, &.{if (k == runs) merges[runs - 1] else try u.map(k, body)});
                            continue;
                        }
                        var made = try allocator.dupe(u32, operands);
                        made[0] = try u.map(k, operands[0]);
                        for (made[1..3]) |*target| target.* = if (target.* == merge) merges[k] else try u.map(k, target.*);
                        try u.put(.branch_conditional, made);
                        continue;
                    },
                    else => {},
                }
                try u.copy(k, instruction);
            }
        }
    }

    // The merge blocks past the first, the last copy's innermost: each
    // value the loop leaves a phi of what the copy's break brings and
    // what the copies after it do.
    const results = try allocator.alloc(u32, leaving.items.len);
    for (results, leaving.items) |*each, value| each.* = value.result;
    var inner_results = try allocator.alloc(u32, leaving.items.len);
    var k: u32 = runs - 1;
    while (true) : (k -= 1) {
        const made = try allocator.alloc(u32, leaving.items.len);
        for (made, leaving.items, 0..) |*each, value, j| {
            each.* = if (k == 0) results[j] else try u.made();
            _ = value;
        }
        if (k != 0) try u.put(.label, &.{merges[k]});
        // The first merge block's label is the loop's, put with the
        // words past the loop.
        var phis: std.ArrayList(u32) = .empty;
        for (leaving.items, made, 0..) |value, result, j| {
            const went_on = if (k == runs - 1) try u.map(runs, value.last) else inner_results[j];
            const went_on_from = if (k == runs - 1) try u.map(runs, test_label) else merges[k + 1];
            try phis.appendSlice(allocator, &.{ (7 << 16) | @as(u32, @intFromEnum(spirv.Op.phi)), value.type_id, result, try u.map(k, value.broken), try u.map(k, broken_label), went_on, went_on_from });
        }
        if (k == 0) {
            try u.body.append(allocator, (2 << 16) | @as(u32, @intFromEnum(spirv.Op.label)));
            try u.body.append(allocator, merge);
            try u.body.appendSlice(allocator, phis.items);
            break;
        }
        try u.body.appendSlice(allocator, phis.items);
        try u.put(.branch, &.{merges[k - 1]});
        inner_results = made;
    }
    // The merge block past its phis, and the rest of the function, each
    // value of the header's code read there the phi's.
    try renamedInto(&u.body, allocator, words, past_phis, function_end, leaving.items);
    u.body = try joined(allocator, u.body.items, header, u.next, merge);

    // The module: the header's bound the ids made; each decoration of an
    // id of the loop's put for each copy of it too.
    var out: std.ArrayList(u32) = .empty;
    try out.appendSlice(allocator, words[0..spirv.header_words]);
    reader.at = spirv.header_words;
    while (reader.at < functions_at) {
        const start = reader.at;
        const instruction = (reader.next() catch return Error.Branches) orelse return Error.Branches;
        try out.appendSlice(allocator, words[start..reader.at]);
        switch (instruction.op) {
            .decorate => {
                const target = instruction.words[1];
                if (target >= bound or u.own[target] == none) continue;
                for (u.fresh[1..]) |copies| {
                    const each = copies[u.own[target]];
                    if (each == 0) continue;
                    const first = out.items.len;
                    try out.appendSlice(allocator, instruction.words);
                    out.items[first + 1] = each;
                }
            },
            .group_decorate => for (instruction.words[2..]) |target| {
                if (target < bound and u.own[target] != none) return Error.Branches;
            },
            else => {},
        }
    }
    try renamedInto(&out, allocator, words, functions_at, header_at, leaving.items);
    try out.appendSlice(allocator, u.body.items);
    try out.appendSlice(allocator, words[function_end..]);
    out.items[3] = u.next;
    return .{ .words = out.items, .from = if (runs > 1) try u.map(0, way_on) else none, .to = if (runs > 1) try u.map(1, way_on) else none };
}

/// The blocks of the loop in the loop whose header is `blocks[header]`
/// and whose merge block is labelled `inner_merge`, each visited and put
/// in `order`: those its header reaches short of that merge block. A
/// branch from them to the loop's own header, merge block or continue
/// target (`outer`) is refused, as is one out of the loop's blocks.
fn placeLoop(allocator: std.mem.Allocator, words: []const u32, blocks: []const Block, labels: []const bool, header: usize, inner_merge: u32, outer: [3]u32, visited: []bool, order: *std.ArrayList(usize)) Error!void {
    var pending: std.ArrayList(usize) = .empty;
    try pending.append(allocator, header);
    visited[header] = true;
    while (pending.pop()) |index| {
        try order.append(allocator, index);
        const terminator = instructionAt(words, blocks[index].terminator_at);
        const operands = terminator.operands();
        const targets: []const u32 = if (terminator.op == .branch) operands[0..1] else if (operands.len >= 3) operands[1..3] else return Error.Branches;
        for (targets) |target| {
            if (target == inner_merge or target == blocks[header].label) continue;
            for (outer) |each| if (target == each) return Error.Branches;
            if (!labels[target]) return Error.Branches;
            const at = indexOf(blocks, target);
            if (at == none or at < header) return Error.Branches;
            if (visited[at]) continue;
            visited[at] = true;
            try pending.append(allocator, at);
        }
    }
}

/// The instructions of `words` from `from` to `to` put into `into`, each
/// value of the header's code that the loop leaves read as its phi in the
/// loop's merge block.
fn renamedInto(into: *std.ArrayList(u32), allocator: std.mem.Allocator, words: []const u32, from: u32, to: u32, leaving: []const Leaving) Error!void {
    var reader = spirv.Reader{ .words = words, .at = from };
    while (reader.at < to) {
        const instruction = (reader.next() catch return Error.Branches) orelse return Error.Branches;
        try into.append(allocator, instruction.words[0]);
        for (instruction.operands(), 0..) |word, operand| {
            var made = word;
            if (!functions.literalAt(instruction.op, operand)) {
                for (leaving) |value| {
                    if (value.renamed and word == value.broken) made = value.result;
                }
            }
            try into.append(allocator, made);
        }
    }
}

/// The place of the block labelled `label` among `blocks`, or none.
fn indexOf(blocks: []const Block, label: u32) usize {
    for (blocks, 0..) |b, index| if (b.label == label) return index;
    return none;
}

/// The function's words from the loop on, with each block of the copies
/// that branches on to the next, which no other branch goes to and which
/// merges no construct, one block with it, as NIR's blocks are: the walk
/// takes no OpBranch in an arm but to its merge block. The header's
/// block, which the block before the loop branches to, is left, and so
/// is each block from the loop's merge block on. A phi's block that was
/// joined to the one before is that one's.
fn joined(allocator: std.mem.Allocator, body: []const u32, header: u32, bound: u32, merge: u32) Error!std.ArrayList(u32) {
    const Made = struct { label: u32, at: u32, terminator_at: u32 = 0, end: u32 = 0 };
    var made: std.ArrayList(Made) = .empty;
    var reader = spirv.Reader{ .words = body, .at = 0 };
    while (reader.next() catch return Error.Branches) |instruction| {
        const start = reader.at - @as(u32, @intCast(instruction.words.len));
        switch (instruction.op) {
            .label => {
                if (made.items.len != 0) made.items[made.items.len - 1].end = start;
                try made.append(allocator, .{ .label = instruction.words[1], .at = start });
            },
            .branch, .branch_conditional => made.items[made.items.len - 1].terminator_at = start,
            else => {},
        }
    }
    if (made.items.len == 0) return Error.Branches;
    made.items[made.items.len - 1].end = @intCast(body.len);
    const reached = try allocator.alloc(u32, bound);
    @memset(reached, 0);
    const merges = try allocator.alloc(bool, bound);
    @memset(merges, false);
    reader.at = 0;
    while (reader.next() catch return Error.Branches) |instruction| {
        const operands = instruction.operands();
        for (operands, 0..) |word, k| {
            if (!functions.literalAt(instruction.op, k) and word >= bound) return Error.Branches;
        }
        switch (instruction.op) {
            .branch => reached[operands[0]] += 1,
            .branch_conditional => for (operands[1..3]) |to| {
                reached[to] += 1;
            },
            .selection_merge => merges[operands[0]] = true,
            .loop_merge => {
                merges[operands[0]] = true;
                merges[operands[1]] = true;
            },
            else => {},
        }
    }
    var out: std.ArrayList(u32) = .empty;
    const into = try allocator.alloc(u32, bound);
    for (into, 0..) |*each, id| each.* = @intCast(id);
    var into_last = false;
    var past = false;
    var head: u32 = header;
    for (made.items, 0..) |b, index| {
        if (b.label == merge) past = true;
        if (past) {
            try out.appendSlice(allocator, body[b.at..b.end]);
            continue;
        }
        if (into_last) into[b.label] = head else head = b.label;
        try out.appendSlice(allocator, body[if (into_last) b.at + 2 else b.at..b.terminator_at]);
        const terminator = body[b.terminator_at..b.end];
        into_last = index + 1 < made.items.len and terminator[0] == (2 << 16) | @as(u32, @intFromEnum(spirv.Op.branch)) and
            terminator[1] == made.items[index + 1].label and reached[terminator[1]] == 1 and !merges[terminator[1]] and
            terminator[1] != header and terminator[1] != merge;
        if (!into_last) try out.appendSlice(allocator, terminator);
    }
    reader = spirv.Reader{ .words = out.items, .at = 0 };
    while (reader.next() catch return Error.Branches) |instruction| {
        if (instruction.op != .phi) continue;
        const start = reader.at - @as(u32, @intCast(instruction.words.len));
        var k: u32 = start + 4;
        while (k < reader.at) : (k += 2) out.items[k] = into[out.items[k]];
    }
    return out;
}

/// The instruction at `start`, which the walk to it found whole.
fn instructionAt(words: []const u32, start: u32) spirv.Instruction {
    const count = words[start] >> 16;
    return .{ .op = @enumFromInt(@as(u16, @truncate(words[start]))), .words = words[start .. start + count] };
}

/// Each id `instruction` names that is no declaration's, seen.
fn note(seen: []bool, global: []const bool, instruction: spirv.Instruction) Error!void {
    for (instruction.operands(), 0..) |word, k| {
        if (functions.literalAt(instruction.op, k)) continue;
        // A phi's values and parents may be ahead of it: the ones a loop
        // around the loop brings back.
        if (instruction.op == .phi and k != 1) continue;
        if (word >= seen.len) return Error.Branches;
        if (!global[word]) seen[word] = true;
    }
}

/// Whether an instruction of `op` in a function makes no id, so that its
/// second operand is no result.
fn noResult(op: spirv.Op) bool {
    return switch (op) {
        .store, .copy_memory, .image_write, .atomic_store, .control_barrier, .memory_barrier, .selection_merge, .loop_merge, .branch, .branch_conditional, .switch_on, .kill, .returns, .return_value, .@"unreachable", .function_end, .line, .no_line, .nop => true,
        else => false,
    };
}

const testing = std.testing;
const reference = @import("glslc_reference.zig");

/// compile.zig's most_ids.
const test_most_ids = 4096;

/// The label of the first loop's header in `words`: the block its
/// OpLoopMerge is in.
fn headerOf(words: []const u32) !u32 {
    var reader = spirv.Reader.of(words);
    var label: u32 = 0;
    while (try reader.next()) |instruction| switch (instruction.op) {
        .label => label = instruction.words[1],
        .loop_merge => return label,
        else => {},
    };
    return error.TestExpectedLoop;
}

test "a loop unrolled on the words: no loop left, each copy's ids its own, each made once within the bound, and each decoration of the loop's ids put for each copy (since 1.296)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const words: []const u32 = &reference.glslc_break_precise;
    const made = try unrolled(words, arena.allocator(), try headerOf(words), 3, test_most_ids);
    try testing.expect(made.words[3] > words[3]);
    try testing.expect(made.from != none and made.to != none and made.from != made.to);
    const defined = try arena.allocator().alloc(bool, made.words[3]);
    @memset(defined, false);
    var no_contraction: usize = 0;
    var in_functions = false;
    var reader = spirv.Reader.of(made.words);
    while (try reader.next()) |instruction| {
        const operands = instruction.operands();
        try testing.expect(instruction.op != .loop_merge);
        if (instruction.op == .function) in_functions = true;
        if (in_functions) for (operands, 0..) |word, k| {
            if (!functions.literalAt(instruction.op, k)) try testing.expect(word < made.words[3]);
        };
        if (instruction.op == .decorate and operands[1] == @intFromEnum(spirv.Decoration.no_contraction)) no_contraction += 1;
        const result: ?u32 = if (instruction.op == .label) operands[0] else if (functions.declarationResult(instruction.op)) |k| operands[k] else if (!noResult(instruction.op) and operands.len >= 2 and instruction.op != .decorate and instruction.op != .member_decorate and instruction.op != .name and instruction.op != .member_name and instruction.op != .entry_point and instruction.op != .execution_mode and instruction.op != .capability and instruction.op != .memory_model and instruction.op != .source and instruction.op != .source_extension and instruction.op != .extension) operands[1] else null;
        if (result) |id| {
            try testing.expect(!defined[id]);
            defined[id] = true;
        }
    }
    // The product and the sum NoContraction, in each of the three copies.
    try testing.expectEqual(@as(usize, 6), no_contraction);
}

test "a loop unrolled on the words keeps them in the order of their blocks: each branch but a way back goes to a block past its own, the blocks of a loop in it too (since 1.296)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const loops = [_]struct { words: []const u32, runs: u32 }{
        .{ .words = &reference.glslc_simple_in_break, .runs = 3 },
        .{ .words = &reference.glslc_break_in_break, .runs = 2 },
        .{ .words = &reference.glslc_break_else_o0, .runs = 3 },
        .{ .words = &reference.glslc_break_else, .runs = 3 },
        .{ .words = &reference.glslc_found, .runs = 5 },
        .{ .words = &reference.assembled_broken_own_branch, .runs = 4 },
    };
    for (loops) |each| {
        const made = try unrolled(each.words, arena.allocator(), try headerOf(each.words), each.runs, test_most_ids);
        const place = try arena.allocator().alloc(u32, made.words[3]);
        @memset(place, none);
        const headers = try arena.allocator().alloc(bool, made.words[3]);
        @memset(headers, false);
        var count: u32 = 0;
        var label: u32 = 0;
        var reader = spirv.Reader.of(made.words);
        while (try reader.next()) |instruction| switch (instruction.op) {
            .label => {
                label = instruction.words[1];
                place[label] = count;
                count += 1;
            },
            .loop_merge => headers[label] = true,
            else => {},
        };
        reader = spirv.Reader.of(made.words);
        while (try reader.next()) |instruction| {
            const operands = instruction.operands();
            const targets: []const u32 = switch (instruction.op) {
                .label => {
                    label = operands[0];
                    continue;
                },
                .branch => operands[0..1],
                .branch_conditional => operands[1..3],
                else => continue,
            };
            for (targets) |target| {
                try testing.expect(place[target] != none);
                if (place[target] <= place[label]) try testing.expect(headers[target]);
            }
        }
    }
}

test "a loop is unrolled on the words only of complex_unroll's shape: two breaks, one in an if in an arm, or a continue, are refused (since 1.296)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const nested: []const u32 = &reference.glslc_break_nested_if;
    try testing.expectError(Error.Branches, unrolled(nested, arena.allocator(), try headerOf(nested), 4, test_most_ids));
    const three: []const u32 = &reference.glslc_three_ways;
    try testing.expectError(Error.Branches, unrolled(three, arena.allocator(), try headerOf(three), 4, test_most_ids));
    const continued: []const u32 = &reference.glslc_kept_continue;
    try testing.expectError(Error.Branches, unrolled(continued, arena.allocator(), try headerOf(continued), 4, test_most_ids));
    // No copy, or more ids than may be.
    const broken: []const u32 = &reference.glslc_broken;
    try testing.expectError(Error.Branches, unrolled(broken, arena.allocator(), try headerOf(broken), 0, test_most_ids));
    try testing.expectError(Error.Branches, unrolled(broken, arena.allocator(), try headerOf(broken), 4, broken[3] + 8));
}
