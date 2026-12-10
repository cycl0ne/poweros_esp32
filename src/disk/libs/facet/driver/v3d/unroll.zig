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
//!
//! A loop of one terminator is unrolled the same way (since 1.299), as
//! complex_unroll_single_terminator unrolls one of no exact count
//! (nir_opt_loop_unroll.c:465-538): each copy keeps the terminator's if,
//! the rest of the copy and the copies after it in its other arm, the
//! copies the trip count and one more (:488). The terminator is the
//! header's test, or a break at the top level of a loop of no test. The
//! same words serve simple_unroll's loops of an exact count (:104-209):
//! the walk knows each copy's bool there, and takes the if out as
//! nir_opt_dead_cf does.

const std = @import("std");
const sdk = @import("sdk");
const spirv = sdk.facet.spirv;
const functions = @import("functions.zig");

pub const Error = error{ Branches, OutOfMemory };

/// Which loop `unrolled` unrolls: complex_unroll's, its count's test
/// taken out of each copy and the second terminator's if kept; one whose
/// header's test is its one terminator, kept in each copy; or one of no
/// test, whose one terminator is a break at the top level of its body,
/// the code ahead of that break's if its header's
/// (complex_unroll_single_terminator's lp_header, nir_opt_loop_unroll.c:
/// 475-478; since 1.299); or complex_unroll's of a do-while loop, its
/// test the branch of its continue target back to the header or out,
/// left out of each copy, and its break at the top level of its body,
/// the code ahead of that break's if its header's (lp_header, :357-359;
/// since 1.303).
pub const Kind = enum { complex, kept_test, no_test, do_while };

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
/// complex_unroll unrolls it, or as `kind` says, its body copied `runs`
/// times; or `Error.Branches` where the loop is of no shape that is (the
/// shapes `planLoop` gives here), or more ids than `most_ids` would be
/// wanted.
pub fn unrolled(module: []const u32, allocator: std.mem.Allocator, header: u32, runs: u32, most_ids: u32, kind: Kind) Error!Unrolled {
    if (module.len < spirv.header_words or runs == 0) return Error.Branches;
    const words = try mergeLast(allocator, module, header);
    const bound = words[3];
    if (bound > most_ids or header == 0 or header >= bound) return Error.Branches;

    // The declarations, and where the functions start.
    const global = try allocator.alloc(bool, bound);
    @memset(global, false);
    var reader = spirv.Reader.of(words);
    var functions_at: u32 = none;
    // The bool type, for the inot of a kept test.
    var bool_type: u32 = none;
    while (reader.next() catch return Error.Branches) |instruction| {
        if (instruction.op == .function) {
            functions_at = reader.at - @as(u32, @intCast(instruction.words.len));
            break;
        }
        if (functions.declarationResult(instruction.op)) |k| {
            const operands = instruction.operands();
            if (k >= operands.len or operands[k] >= bound) return Error.Branches;
            global[operands[k]] = true;
            if (instruction.op == .type_bool) bool_type = operands[k];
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
    // up to the test, a conditional branch of no selection; in a loop of
    // no test, up to the first block of a selection or a loop.
    var test_at: usize = 0;
    var body: u32 = none;
    while (true) : (test_at += 1) {
        if (test_at == blocks.items.len) return Error.Branches;
        const b = blocks.items[test_at];
        if (b.loop_at != none) return Error.Branches;
        const terminator = instructionAt(words, b.terminator_at);
        const operands = terminator.operands();
        if (b.selection_at != none) {
            // A short circuit ahead of the header's test, which
            // nir_opt_peephole_select flattens: its arm and its merge
            // block among the blocks past it, up to the test (since
            // 1.299).
            if (kind != .kept_test or terminator.op != .branch_conditional or operands.len < 3) return Error.Branches;
            for (operands[1..3]) |target| {
                if (!laterIn(blocks.items, test_at, target, continue_target)) return Error.Branches;
            }
            continue;
        }
        if (terminator.op == .branch_conditional) {
            if (kind == .no_test or operands.len < 3) return Error.Branches;
            body = if (operands[2] == merge) operands[1] else if (operands[1] == merge) operands[2] else return Error.Branches;
            break;
        }
        if (test_at + 1 == blocks.items.len) return Error.Branches;
        if (operands[0] != blocks.items[test_at + 1].label and !(kind == .kept_test and laterIn(blocks.items, test_at, operands[0], continue_target))) return Error.Branches;
        const next = blocks.items[test_at + 1];
        if ((kind == .no_test or kind == .do_while) and next.selection_at != none) {
            body = next.label;
            break;
        }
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
                if (kind == .do_while and b.selection_at == none and run.depth == 0 and terminator.op == .branch_conditional and
                    ((targets[0] == header and targets[1] == merge) or (targets[0] == merge and targets[1] == header)))
                {
                    // A do-while loop's test, the way back: no break.
                    back_from = index;
                    break;
                }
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
        // The header's test the one terminator: no break in the body.
        if ((broken_from == none) != (kind == .kept_test) or back_from == none) return Error.Branches;
        for (visited[test_at + 1 ..]) |each| if (!each) return Error.Branches;
    }
    if (kind == .kept_test) {
        broken_from = test_at;
        selection = test_at;
        broken_arm = merge;
    }
    // The if's way on: its branch that is not to the break's arm; the
    // body, the header's test's.
    const way_on: u32 = if (kind == .kept_test) body else way: {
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
    // the test's block and one from the break's, or, of one terminator,
    // of the one value it brings; and each id of the header's code read
    // past the loop. The loop's other ids are read nowhere past it.
    const test_label = blocks.items[if (kind == .do_while) back_from else test_at].label;
    const broken_label = blocks.items[broken_from].label;
    var leaving: std.ArrayList(Leaving) = .empty;
    reader.at = merge_at;
    _ = reader.next() catch return Error.Branches;
    var past_phis: u32 = reader.at;
    while (reader.next() catch return Error.Branches) |instruction| {
        if (instruction.op != .phi) break;
        const operands = instruction.operands();
        if (kind != .complex and kind != .do_while) {
            if (operands.len != 4 or operands[3] != broken_label) return Error.Branches;
            try leaving.append(allocator, .{ .type_id = operands[0], .broken = operands[2], .last = operands[2], .result = operands[1], .renamed = false });
            past_phis = reader.at;
            continue;
        }
        if (operands.len != 6) return Error.Branches;
        const last_at: usize = if (operands[3] == test_label and operands[5] == broken_label) 2 else if (operands[5] == test_label and operands[3] == broken_label) 4 else return Error.Branches;
        try leaving.append(allocator, .{ .type_id = operands[0], .broken = operands[6 - last_at], .last = operands[last_at], .result = operands[1], .renamed = false });
        past_phis = reader.at;
    }
    // The header's code, which each copy starts with and which is put
    // once more past the last: of a loop of no test, up to the break's
    // if, the code ahead of it.
    const header_len: usize = if (kind != .no_test and kind != .do_while) test_at + 1 else for (order.items, 0..) |index, position| {
        if (index == selection) break position + 1;
    } else return Error.Branches;
    const end_label = blocks.items[order.items[header_len - 1]].label;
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
    const in_header = try allocator.alloc(bool, own_count);
    @memset(in_header, false);
    for (order.items[0..header_len]) |index| {
        reader.at = blocks.items[index].at;
        while (reader.at < blocks.items[index].end) {
            const instruction = (reader.next() catch return Error.Branches) orelse return Error.Branches;
            const operands = instruction.operands();
            if (instruction.op == .label or noResult(instruction.op) or operands.len < 2 or operands[1] >= bound) continue;
            const place = u.own[operands[1]];
            if (place == none) continue;
            in_header[place] = true;
            if (!read_past[place]) continue;
            read_past[place] = false;
            try leaving.append(allocator, .{ .type_id = operands[0], .broken = operands[1], .last = operands[1], .result = try u.made(), .renamed = true });
        }
    }
    for (read_past) |each| if (each) return Error.Branches;
    // Past the last copy, what a loop of no test leaves is the header's
    // code's once more: a value of the break's arm is refused.
    if (kind == .no_test) for (leaving.items) |value| {
        if (value.last >= bound or u.own[value.last] == none) continue;
        if (!in_header[u.own[value.last]]) return Error.Branches;
    };

    // The merge blocks of the copies' ifs: the loop's own for the first.
    const merges = try allocator.alloc(u32, runs);
    merges[0] = merge;
    for (merges[1..]) |*each| each.* = try u.made();

    // The copies: `runs` of the body, then the header's code once more,
    // its last block's way on the last copy's merge block. Of a do-while
    // loop, `runs` of the body alone, the last copy's test a branch to
    // its merge block: limiting_term_second's, the code past the break's
    // if all in each copy (nir_opt_loop_unroll.c:355-386).
    const copy_count = if (kind == .do_while) runs else runs + 1;
    for (0..copy_count) |copy_index| {
        const k: u32 = @intCast(copy_index);
        for (order.items, 0..) |index, position| {
            if (k == runs and position == header_len) break;
            const ends = k == runs and position + 1 == header_len;
            const b = blocks.items[index];
            reader.at = b.at;
            while (reader.at < b.end) {
                const instruction = (reader.next() catch return Error.Branches) orelse return Error.Branches;
                const operands = instruction.operands();
                switch (instruction.op) {
                    .phi => if (index == 0) continue,
                    .loop_merge => if (index == 0) continue,
                    .selection_merge => if (index == selection) {
                        if (ends) continue;
                        var made = try allocator.dupe(u32, operands);
                        made[0] = merges[k];
                        try u.put(.selection_merge, made);
                        continue;
                    },
                    .branch => {
                        if (ends) {
                            try u.put(.branch, &.{merges[runs - 1]});
                            continue;
                        }
                        if (operands[0] == merge) {
                            if (k == runs) return Error.Branches;
                            try u.put(.branch, &.{merges[k]});
                            continue;
                        }
                        if (operands[0] == header) {
                            try u.put(.branch, &.{try u.map(k + 1, header)});
                            continue;
                        }
                    },
                    .branch_conditional => {
                        if (ends) {
                            try u.put(.branch, &.{merges[runs - 1]});
                            continue;
                        }
                        // A do-while loop's test, its break taken out
                        // (move_cf_list_into_loop_term, :211-219): on to
                        // the next copy, or out of the last.
                        if (kind == .do_while and index == back_from) {
                            try u.put(.branch, &.{if (k + 1 == runs) merges[k] else try u.map(k + 1, header)});
                            continue;
                        }
                        if (index == test_at and kind == .complex) {
                            try u.put(.branch, &.{try u.map(k, body)});
                            continue;
                        }
                        // The header's test kept: a selection now, of the
                        // copy's merge block, its break the true way, as
                        // opt_if_simplification has made the terminator
                        // by then (nir_opt_if.c:741-782), and the rest of
                        // the copy and the copies after it the false way
                        // (complex_unroll_loop_body's continue_from_then
                        // false, nir_opt_loop_unroll.c:222-234, :261-289):
                        // an inot of the test where the body was its true
                        // way.
                        if (index == test_at and kind == .kept_test) {
                            if (operands.len < 3 or bool_type == none) return Error.Branches;
                            var condition = try u.map(k, operands[0]);
                            if (operands[1] != merge) {
                                const inverted = try u.made();
                                try u.put(.logical_not, &.{ bool_type, inverted, condition });
                                condition = inverted;
                            }
                            try u.put(.selection_merge, &.{ merges[k], 0 });
                            try u.put(.branch_conditional, &.{ condition, merges[k], try u.map(k, body) });
                            continue;
                        }
                        var made = try allocator.dupe(u32, operands);
                        made[0] = try u.map(k, operands[0]);
                        for (made[1..3]) |*target| {
                            if (target.* == merge and k == runs) return Error.Branches;
                            target.* = if (target.* == merge) merges[k] else try u.map(k, target.*);
                        }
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
            // A do-while loop's: what its last copy's test would have
            // left with.
            const last_copy = if (kind == .do_while) runs - 1 else runs;
            const last_label = if (kind == .do_while) blocks.items[back_from].label else end_label;
            const went_on = if (k == runs - 1) try u.map(last_copy, value.last) else inner_results[j];
            const went_on_from = if (k == runs - 1) try u.map(last_copy, last_label) else merges[k + 1];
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

/// Whether `label` is a block of the loop's past `blocks[at]`, not its
/// continue target.
fn laterIn(blocks: []const Block, at: usize, label: u32, continue_target: u32) bool {
    const index = indexOf(blocks, label);
    return index != none and index > at and label != continue_target;
}

/// The module with the merge block of the loop whose header is labelled
/// `header`, and the blocks past the loop it is ahead of, put past the
/// loop's last block, where glslc -O has put it ahead of some of the
/// loop's (since 1.299): of a break at the top level of a loop of no
/// test, it is where the break's arm was. The loop's blocks are those
/// its header reaches short of its merge block; the module as it is
/// where they all come ahead of it.
fn mergeLast(allocator: std.mem.Allocator, words: []const u32, header: u32) Error![]const u32 {
    const Span = struct { label: u32, at: u32, end: u32, first_target: u32, targets: u32 };
    var spans: std.ArrayList(Span) = .empty;
    var targets: std.ArrayList(u32) = .empty;
    var reader = spirv.Reader.of(words);
    var in_function = false;
    var found = false;
    var merge: u32 = none;
    while (reader.next() catch return Error.Branches) |instruction| {
        const start = reader.at - @as(u32, @intCast(instruction.words.len));
        const operands = instruction.operands();
        switch (instruction.op) {
            .function => {
                if (found) break;
                in_function = true;
                spans.clearRetainingCapacity();
                targets.clearRetainingCapacity();
            },
            .label => if (in_function and operands.len == 1) {
                if (spans.items.len != 0) spans.items[spans.items.len - 1].end = start;
                if (operands[0] == header) found = true;
                try spans.append(allocator, .{ .label = operands[0], .at = start, .end = start, .first_target = @intCast(targets.items.len), .targets = 0 });
            },
            .loop_merge => if (spans.items.len != 0 and spans.items[spans.items.len - 1].label == header and operands.len >= 1) {
                merge = operands[0];
            },
            .branch, .branch_conditional, .switch_on => if (spans.items.len != 0) {
                const last = &spans.items[spans.items.len - 1];
                const labels: []const u32 = switch (instruction.op) {
                    .branch => operands[0..@min(1, operands.len)],
                    .branch_conditional => if (operands.len >= 3) operands[1..3] else return Error.Branches,
                    else => operands[@min(1, operands.len)..],
                };
                for (labels, 0..) |label, k| {
                    // A switch's literals are every other word past its
                    // default.
                    if (instruction.op == .switch_on and k % 2 == 1) continue;
                    try targets.append(allocator, label);
                    last.targets += 1;
                }
            },
            .function_end => if (in_function) {
                if (spans.items.len != 0) spans.items[spans.items.len - 1].end = start;
                in_function = false;
                if (found) break;
            },
            else => {},
        }
    }
    if (!found or merge == none) return words;
    const loop = try allocator.alloc(bool, spans.items.len);
    @memset(loop, false);
    var stack: std.ArrayList(usize) = .empty;
    for (spans.items, 0..) |span, k| if (span.label == header) {
        loop[k] = true;
        try stack.append(allocator, k);
    };
    while (stack.pop()) |k| {
        const span = spans.items[k];
        for (targets.items[span.first_target..][0..span.targets]) |label| {
            if (label == merge) continue;
            for (spans.items, 0..) |other, j| if (other.label == label and !loop[j]) {
                loop[j] = true;
                try stack.append(allocator, j);
            };
        }
    }
    var merge_index: usize = none;
    var last_loop: usize = 0;
    for (spans.items, 0..) |span, k| {
        if (span.label == merge) merge_index = k;
        if (loop[k]) last_loop = k;
    }
    if (merge_index == none or merge_index > last_loop) return words;
    // The loop's blocks past the merge block first, then the merge block
    // and the others among them, each in its order.
    var out: std.ArrayList(u32) = .empty;
    try out.appendSlice(allocator, words[0..spans.items[merge_index].at]);
    for (spans.items[merge_index .. last_loop + 1], merge_index..) |span, k| if (loop[k]) try out.appendSlice(allocator, words[span.at..span.end]);
    for (spans.items[merge_index .. last_loop + 1], merge_index..) |span, k| if (!loop[k]) try out.appendSlice(allocator, words[span.at..span.end]);
    try out.appendSlice(allocator, words[spans.items[last_loop].end..]);
    return out.items;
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
    const made = try unrolled(words, arena.allocator(), try headerOf(words), 3, test_most_ids, .complex);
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
        const made = try unrolled(each.words, arena.allocator(), try headerOf(each.words), each.runs, test_most_ids, .complex);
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
    try testing.expectError(Error.Branches, unrolled(nested, arena.allocator(), try headerOf(nested), 4, test_most_ids, .complex));
    const three: []const u32 = &reference.glslc_three_ways;
    try testing.expectError(Error.Branches, unrolled(three, arena.allocator(), try headerOf(three), 4, test_most_ids, .complex));
    const continued: []const u32 = &reference.glslc_kept_continue;
    try testing.expectError(Error.Branches, unrolled(continued, arena.allocator(), try headerOf(continued), 4, test_most_ids, .complex));
    // No copy, or more ids than may be.
    const broken: []const u32 = &reference.glslc_broken;
    try testing.expectError(Error.Branches, unrolled(broken, arena.allocator(), try headerOf(broken), 0, test_most_ids, .complex));
    try testing.expectError(Error.Branches, unrolled(broken, arena.allocator(), try headerOf(broken), 4, broken[3] + 8, .complex));
}

/// Whether each id the module `words` makes is made once, within its
/// bound, and each branch but a way back to a loop's header goes to a
/// block past its own.
fn wellMade(allocator: std.mem.Allocator, words: []const u32) !bool {
    const bound = words[3];
    const defined = try allocator.alloc(bool, bound);
    @memset(defined, false);
    const place = try allocator.alloc(u32, bound);
    @memset(place, none);
    const headers = try allocator.alloc(bool, bound);
    @memset(headers, false);
    var count: u32 = 0;
    var label: u32 = 0;
    var in_functions = false;
    var reader = spirv.Reader.of(words);
    while (try reader.next()) |instruction| {
        const operands = instruction.operands();
        if (instruction.op == .function) in_functions = true;
        if (in_functions) for (operands, 0..) |word, k| {
            if (!functions.literalAt(instruction.op, k) and word >= bound) return false;
        };
        switch (instruction.op) {
            .label => {
                label = operands[0];
                place[label] = count;
                count += 1;
            },
            .loop_merge => headers[label] = true,
            else => {},
        }
        const result: ?u32 = if (instruction.op == .label) operands[0] else if (functions.declarationResult(instruction.op)) |k| operands[k] else if (!noResult(instruction.op) and operands.len >= 2 and instruction.op != .decorate and instruction.op != .member_decorate and instruction.op != .name and instruction.op != .member_name and instruction.op != .entry_point and instruction.op != .execution_mode and instruction.op != .capability and instruction.op != .memory_model and instruction.op != .source and instruction.op != .source_extension and instruction.op != .extension) operands[1] else null;
        if (result) |id| {
            if (id >= bound or defined[id]) return false;
            defined[id] = true;
        }
    }
    reader = spirv.Reader.of(words);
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
            if (place[target] == none) return false;
            if (place[target] <= place[label] and !headers[target]) return false;
        }
    }
    return true;
}

/// How many selections of the module `words` go to their merge block the
/// true way.
fn trueToMerge(words: []const u32) !usize {
    var count: usize = 0;
    var merge: u32 = none;
    var reader = spirv.Reader.of(words);
    while (try reader.next()) |instruction| switch (instruction.op) {
        .selection_merge => merge = instruction.words[1],
        .branch_conditional => {
            if (instruction.words[2] == merge) count += 1;
            merge = none;
        },
        else => merge = none,
    };
    return count;
}

/// The places among the module's blocks of the merge block and of the
/// continue target of the loop whose header is labelled `header`.
fn loopPlaces(words: []const u32, header: u32) ![2]u32 {
    var targets = [2]u32{ none, none };
    var label: u32 = 0;
    var reader = spirv.Reader.of(words);
    while (try reader.next()) |instruction| switch (instruction.op) {
        .label => label = instruction.words[1],
        .loop_merge => if (label == header) {
            targets = .{ instruction.words[1], instruction.words[2] };
        },
        else => {},
    };
    var places = [2]u32{ none, none };
    var count: u32 = 0;
    reader = spirv.Reader.of(words);
    while (try reader.next()) |instruction| if (instruction.op == .label) {
        for (targets, 0..) |target, k| if (instruction.words[1] == target) {
            places[k] = count;
        };
        count += 1;
    };
    return places;
}

test "a loop of one terminator is unrolled on the words: a test kept is a selection in each copy but the last, which leaves the copies its true way; no loop left, each id made once, the blocks in order (since 1.299)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const loops = [_]struct { words: []const u32, kind: Kind }{
        .{ .words = &reference.glslc_logical_swapped8_o0, .kind = .kept_test },
        .{ .words = &reference.assembled_logical_arm_load, .kind = .kept_test },
        .{ .words = &reference.glslc_unrolled_loops, .kind = .kept_test },
        .{ .words = &reference.glslc_lone_break4, .kind = .no_test },
        .{ .words = &reference.glslc_logical_or_break, .kind = .no_test },
        .{ .words = &reference.glslc_lone4_o0, .kind = .no_test },
    };
    for (loops) |loop| {
        try testing.expectEqual(@as(usize, 0), try trueToMerge(loop.words));
        const made = try unrolled(loop.words, arena.allocator(), try headerOf(loop.words), 3, test_most_ids, loop.kind);
        try testing.expect(try wellMade(arena.allocator(), made.words));
        var reader = spirv.Reader.of(made.words);
        var loop_merges: usize = 0;
        while (try reader.next()) |instruction| {
            if (instruction.op == .loop_merge) loop_merges += 1;
        }
        var original = spirv.Reader.of(loop.words);
        var originals: usize = 0;
        while (try original.next()) |instruction| {
            if (instruction.op == .loop_merge) originals += 1;
        }
        try testing.expectEqual(originals - 1, loop_merges);
        if (loop.kind == .kept_test) try testing.expectEqual(@as(usize, 3), try trueToMerge(made.words));
    }
    // A lone break's arm a block of its own, whose value the loop's merge
    // block reads through a phi: the last copy, the header's code alone,
    // has none. A branch to the continue target ahead of a kept test.
    const split: []const u32 = &reference.assembled_lone_arm_split;
    try testing.expectError(Error.Branches, unrolled(split, arena.allocator(), try headerOf(split), 3, test_most_ids, .no_test));
    const continued: []const u32 = &reference.assembled_test_continue;
    try testing.expectError(Error.Branches, unrolled(continued, arena.allocator(), try headerOf(continued), 3, test_most_ids, .kept_test));
}

test "a loop's merge block that glslc -O puts ahead of the loop's last blocks is put past them, the words the same; where it comes past them, the module is left as it is (since 1.299)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    for ([_][]const u32{ &reference.glslc_lone_break4, &reference.glslc_logical_or_break }) |words| {
        const header = try headerOf(words);
        const before = try loopPlaces(words, header);
        try testing.expect(before[0] < before[1]);
        const moved = try mergeLast(arena.allocator(), words, header);
        const after = try loopPlaces(moved, header);
        try testing.expect(after[0] > after[1]);
        try testing.expect(try wellMade(arena.allocator(), moved));
        try testing.expectEqual(words.len, moved.len);
        const sorted = [2][]u32{ try arena.allocator().dupe(u32, words), try arena.allocator().dupe(u32, moved) };
        for (sorted) |each| std.mem.sort(u32, each, {}, std.sort.asc(u32));
        try testing.expectEqualSlices(u32, sorted[0], sorted[1]);
    }
    const kept: []const u32 = &reference.glslc_lone4_o0;
    try testing.expectEqual(kept.ptr, (try mergeLast(arena.allocator(), kept, try headerOf(kept))).ptr);
}
