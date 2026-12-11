//! nir_opt_loop_unroll's wrapper_unroll (nir_opt_loop_unroll.c:540-608),
//! on the words, before the walk reads them (since facet 1.305).
//!
//! process_loops unrolls "the classic wrapper loop", `do { ... } while
//! (false)`: a loop whose last block ends in a break, of no limiting
//! terminator and none complex (:1061-1076), whatever its cost or the
//! loops in it, but not one marked DontUnroll (:1024). It keeps one of
//! more than three terminators (:565-566). Of each terminator in turn the
//! break is taken out and the body past its if moved into the if's arm
//! that goes on (:571-590); then the body is put past the loop and the
//! loop taken out (:598-605).
//!
//! Here each terminator's if becomes a selection whose merge block is a
//! new one past the loop's blocks, the first one's the loop's merge block:
//! the break a branch to it, the code past the if in the arm that goes on,
//! and the end of the body a branch to the innermost. Each value the loop
//! leaves is a phi in each of those blocks, of what the break brings and
//! what the selections inside it do. One copy, so no id is made again.
//!
//! A wrapper loop is one of these, as glslc and spirv-opt make it:
//! - its continue target a block of its own that the body's end alone
//!   reaches, branching back on a constant false (`do ... while (false)`,
//!   whose test vtn puts in the loop's continue construct and
//!   nir_opt_constant_folding and nir_opt_dead_cf have taken away by the
//!   time nir_opt_loop_unroll runs, nir_to_vir.c:2233-2351);
//! - its continue target a block nothing reaches, the body's end a break
//!   (`for (;;) { ...; break; }`), which vtn does not emit;
//! - its header its own continue target, branching back on a constant
//!   false (spirv-opt's of a body of one block).
//!
//! Its terminators are those find_loop_terminators finds
//! (nir_loop_analyze.c:335-392): each if at the top level of the body one
//! of whose arms ends in a break, its own branch or its arm's last block,
//! with no other jump in it (nir_is_trivial_loop_if, nir_loop_analyze.h:
//! 72-92; the jumps of a loop in it are its own). A break deeper or a
//! continue makes the loop a complex one, which process_loops keeps
//! (:1070-1071). So does a condition of a phi (nir_loop_analyze.c:
//! 369-372); but the phi of an && or ||, the one glslc makes, is a bcsel by
//! then where nir_opt_peephole_select flattens it (nir_to_vir.c:2268-2279),
//! as the walk takes it: such a loop is unrolled here. Where Mesa would
//! not flatten it, past 24 operations, it keeps the loop and here it is
//! unrolled, of the same values (*facet-wide*). Left as they are, to the
//! walk: one complex, one of more than three terminators, one marked
//! DontUnroll, and one holding a switch, a return or a discard, which vtn
//! makes a demote and a break of the loop (vtn_structured_cfg.c:
//! 1262-1273): one terminator more, its break's arm holding code
//! (*facet-wide*).
const std = @import("std");
const sdk = @import("sdk");
const spirv = sdk.facet.spirv;

pub const Error = error{OutOfMemory};

const none: u32 = 0xFFFF_FFFF;

/// The most terminators wrapper_unroll takes (:565-566).
const most_terminators = 3;

/// The most terminators a wrapper holds while the body is walked: one
/// past the most taken, so that one more is found and the loop left.
const most_held = most_terminators + 1;

/// The most wrapper loops unwrapped in a module: each one that is goes,
/// so a module holds no more than its loops.
const most_wrappers = 64;

/// A block: its label, where its OpLabel starts and where it ends, its
/// OpSelectionMerge's or OpLoopMerge's start (none: none), its
/// terminator's start, and which function it is in.
const Block = struct {
    label: u32,
    at: u32,
    end: u32 = 0,
    merge_at: u32 = none,
    terminator_at: u32 = none,
    function: u32,
    phis: bool = false,
};

/// A module's blocks, each label's block, where each id is made, and how
/// many branches name each label.
const Scan = struct {
    blocks: std.ArrayList(Block) = .empty,
    block_of: []u32,
    made_at: []u32,
    reached: []u32,
};

fn scanned(allocator: std.mem.Allocator, words: []const u32) Error!?Scan {
    const bound = words[3];
    var scan = Scan{
        .block_of = try allocator.alloc(u32, bound),
        .made_at = try allocator.alloc(u32, bound),
        .reached = try allocator.alloc(u32, bound),
    };
    @memset(scan.block_of, none);
    @memset(scan.made_at, none);
    @memset(scan.reached, 0);
    var reader = spirv.Reader.of(words);
    var function: u32 = 0;
    while (reader.next() catch return null) |instruction| {
        const start = reader.at - @as(u32, @intCast(instruction.words.len));
        const operands = instruction.operands();
        const last: ?*Block = if (scan.blocks.items.len == 0) null else &scan.blocks.items[scan.blocks.items.len - 1];
        switch (instruction.op) {
            .function => function += 1,
            .label => {
                if (operands.len != 1 or operands[0] >= bound) return null;
                scan.block_of[operands[0]] = @intCast(scan.blocks.items.len);
                try scan.blocks.append(allocator, .{ .label = operands[0], .at = start, .function = function });
            },
            .phi => if (last) |b| {
                b.phis = true;
            },
            .selection_merge, .loop_merge => if (last) |b| {
                b.merge_at = start;
            },
            .branch, .branch_conditional, .switch_on, .returns, .return_value, .kill, .@"unreachable" => if (last) |b| {
                b.terminator_at = start;
                b.end = reader.at;
                const targets: []const u32 = switch (instruction.op) {
                    .branch => operands[0..@min(1, operands.len)],
                    .branch_conditional => if (operands.len >= 3) operands[1..3] else &.{},
                    else => &.{},
                };
                for (targets) |target| if (target < bound) {
                    scan.reached[target] += 1;
                };
            },
            else => {},
        }
        if (resultOf(instruction)) |id| if (id < bound) {
            scan.made_at[id] = start;
        };
    }
    for (scan.blocks.items) |b| if (b.terminator_at == none) return null;
    return scan;
}

/// The id an instruction makes where it is a bool constant, which this
/// looks for, or null.
fn resultOf(instruction: spirv.Instruction) ?u32 {
    const operands = instruction.operands();
    return switch (instruction.op) {
        .constant_true, .constant_false => if (operands.len >= 2) operands[1] else null,
        else => null,
    };
}

fn at(words: []const u32, start: u32) spirv.Instruction {
    const count = words[start] >> 16;
    return .{ .op = @enumFromInt(@as(u16, @truncate(words[start]))), .words = words[start .. start + count] };
}

fn blockOf(scan: *const Scan, label: u32) ?usize {
    if (label >= scan.block_of.len or scan.block_of[label] == none) return null;
    return scan.block_of[label];
}

/// The value of a bool constant (null: no constant, or a specialization
/// constant's, which the walk takes in once it knows it).
fn constantOf(words: []const u32, scan: *const Scan, id: u32) ?bool {
    if (id >= scan.made_at.len or scan.made_at[id] == none) return null;
    return switch (at(words, scan.made_at[id]).op) {
        .constant_true => true,
        .constant_false => false,
        else => null,
    };
}

/// A wrapper loop: its header's block, its merge block's label, its
/// continue target's block (none: no block), dropped where it is not the
/// header, its code, if reached, put at the end of the body's last block
/// as NIR has it; that last block, whose terminator becomes the branch to
/// the innermost merge block; the label the merge block's phis name for
/// the end, the continue target's where it is reached; and its
/// terminators in the body's order, each its if's block, its break's
/// block, and whether the if is a branch of no selection, which is given
/// one.
const Wrapper = struct {
    header: usize,
    merge: u32,
    back: usize,
    last: usize,
    end_label: u32 = none,
    count: u32 = 0,
    tops: [most_held]usize = @splat(none),
    breaks: [most_held]usize = @splat(none),
    needs_merge: [most_held]bool = @splat(false),
};

/// A run of blocks to walk: from a label up to `stop` (none: to the end
/// of the body), at a depth of the body's ifs, in an arm of the if at the
/// top level whose block is `top` (none: at the top level).
const Run = struct { from: u32, stop: u32, depth: u32, top: usize };

fn wrapperOf(allocator: std.mem.Allocator, words: []const u32, scan: *const Scan, h: usize) Error!?Wrapper {
    const blocks = scan.blocks.items;
    const hb = blocks[h];
    const loop_merge = at(words, hb.merge_at).operands();
    if (loop_merge.len < 3) return null;
    const merge = loop_merge[0];
    const continue_target = loop_merge[1];
    // DontUnroll (:1024).
    if (loop_merge[2] & 0x2 != 0) return null;
    const m = blockOf(scan, merge) orelse return null;
    if (blocks[m].function != hb.function or m == h) return null;
    const header = hb.label;
    var w = Wrapper{ .header = h, .merge = merge, .back = none, .last = none };
    // The way back: one taken never.
    var reached = false;
    if (blockOf(scan, continue_target)) |c| {
        const cb = blocks[c];
        if (cb.function != hb.function) return null;
        w.back = c;
        const terminator = at(words, cb.terminator_at);
        const operands = terminator.operands();
        switch (terminator.op) {
            // Reached by nothing: a branch to it from the body is the
            // walk's to refuse.
            .branch => if (c == h or operands.len < 1 or operands[0] != header) return null,
            .branch_conditional => {
                if (operands.len < 3) return null;
                const taken = constantOf(words, scan, operands[0]) orelse return null;
                if ((if (taken) operands[1] else operands[2]) != merge or (if (taken) operands[2] else operands[1]) != header) return null;
                reached = true;
            },
            else => return null,
        }
        // A body of one block, its header the way back.
        if (c == h) {
            w.last = h;
            w.end_label = hb.label;
            return w;
        }
    }

    const visited = try allocator.alloc(bool, blocks.len);
    @memset(visited, false);
    visited[h] = true;
    var pending: std.ArrayList(Run) = .empty;
    // The header's branch: on to the body, or a terminator of its own,
    // the loop's header test.
    {
        const terminator = at(words, hb.terminator_at);
        const operands = terminator.operands();
        switch (terminator.op) {
            .branch => {
                if (operands.len < 1) return null;
                try pending.append(allocator, .{ .from = operands[0], .stop = none, .depth = 0, .top = none });
            },
            .branch_conditional => {
                if (operands.len < 3 or (operands[1] == merge) == (operands[2] == merge)) return null;
                if (!add(&w, h, h, true)) return null;
                try pending.append(allocator, .{ .from = if (operands[1] == merge) operands[2] else operands[1], .stop = none, .depth = 0, .top = none });
            },
            else => return null,
        }
    }
    var end_block: usize = none;
    while (pending.pop()) |run| {
        var label = run.from;
        while (run.stop == none or label != run.stop) {
            if (label == merge or label == continue_target or label == header) return null;
            const index = blockOf(scan, label) orelse return null;
            if (visited[index] or blocks[index].function != hb.function) return null;
            visited[index] = true;
            const b = blocks[index];
            if (b.merge_at != none and at(words, b.merge_at).op == .loop_merge) {
                // A loop in it, whose jumps are its own: on from its merge
                // block, none of its blocks leaving it otherwise.
                const inner = at(words, b.merge_at).operands();
                if (inner.len < 2) return null;
                if (!try innerLoop(allocator, words, scan, index, inner[0], .{ header, merge, continue_target }, visited)) return null;
                label = inner[0];
                continue;
            }
            const terminator = at(words, b.terminator_at);
            const operands = terminator.operands();
            switch (terminator.op) {
                .branch => {
                    if (operands.len < 1) return null;
                    const to = operands[0];
                    if (to == merge) {
                        if (run.depth == 0) {
                            // The body's end, a break: the loop's last
                            // block ends in one.
                            if (reached or end_block != none) return null;
                            end_block = index;
                            break;
                        }
                        // A break that ends an arm of an if at the top
                        // level; one deeper makes the loop complex.
                        if (run.depth != 1) return null;
                        if (!add(&w, run.top, index, false)) return null;
                        break;
                    }
                    if (to == continue_target) {
                        // The body's end, on to the way back.
                        if (!reached or run.depth != 0 or end_block != none) return null;
                        end_block = index;
                        break;
                    }
                    if (to == header) return null;
                    label = to;
                },
                .branch_conditional => {
                    if (operands.len < 3) return null;
                    const x = operands[1];
                    const y = operands[2];
                    for ([_]u32{ x, y }) |target| {
                        if (target == header or target == continue_target) return null;
                    }
                    const breaks_here = x == merge or y == merge;
                    if (x == merge and y == merge) return null;
                    if (breaks_here and run.depth != 0) return null;
                    if (b.merge_at == none) {
                        // A break of no selection, at the top level: the if
                        // given one.
                        if (!breaks_here or !add(&w, index, index, true)) return null;
                        label = if (x == merge) y else x;
                        continue;
                    }
                    const own_merge = at(words, b.merge_at).operands();
                    if (own_merge.len < 1 or own_merge[0] == merge or own_merge[0] == continue_target or own_merge[0] == header) return null;
                    if (breaks_here and !add(&w, index, index, false)) return null;
                    const top = if (run.depth == 0) index else run.top;
                    // The merge block on, once the arms are.
                    try pending.append(allocator, .{ .from = own_merge[0], .stop = run.stop, .depth = run.depth, .top = run.top });
                    for ([_]u32{ y, x }, 0..) |target, k| {
                        if (target == own_merge[0] or target == merge or (k == 1 and x == y)) continue;
                        try pending.append(allocator, .{ .from = target, .stop = own_merge[0], .depth = run.depth + 1, .top = top });
                    }
                    break;
                },
                else => return null,
            }
        }
    }
    if (end_block == none) return null;
    // More than three: kept (:565-566).
    if (w.count > most_terminators) return null;
    w.last = end_block;
    w.end_label = if (reached) continue_target else blocks[end_block].label;
    // Nothing else branches to the merge block: no block the walk did
    // not reach.
    if (scan.reached[merge] != w.count + 1) return null;
    // The loop's blocks all ahead of its merge block, where the merge
    // blocks of its ifs are put.
    for (visited, 0..) |each, index| {
        if (each and blocks[index].at > blocks[m].at) return null;
    }
    if (w.back != none and blocks[w.back].at > blocks[m].at) return null;
    return w;
}

/// One more terminator, its if's block and its break's; false past the
/// most held. A second break of one if, which nir_is_trivial_loop_if
/// takes for another jump, leaves that if's merge block reached by
/// nothing, which glslc ends in OpUnreachable, and the walk refuses.
fn add(w: *Wrapper, top: usize, broken: usize, needs_merge: bool) bool {
    if (w.count == most_held) return false;
    w.tops[w.count] = top;
    w.breaks[w.count] = broken;
    w.needs_merge[w.count] = needs_merge;
    w.count += 1;
    return true;
}

/// Each block of the loop in the body whose header is `blocks[header]`
/// and whose merge block is labelled `inner_merge`, visited: those its
/// header reaches short of that merge block, none of which branches to
/// `outer` (the wrapper's header, merge block and continue target), or
/// ends other than in a branch.
fn innerLoop(allocator: std.mem.Allocator, words: []const u32, scan: *const Scan, header: usize, inner_merge: u32, outer: [3]u32, visited: []bool) Error!bool {
    const blocks = scan.blocks.items;
    var stack: std.ArrayList(usize) = .empty;
    try stack.append(allocator, header);
    while (stack.pop()) |index| {
        const terminator = at(words, blocks[index].terminator_at);
        const operands = terminator.operands();
        const targets: []const u32 = switch (terminator.op) {
            .branch => operands[0..@min(1, operands.len)],
            .branch_conditional => if (operands.len >= 3) operands[1..3] else return false,
            else => return false,
        };
        for (targets) |target| {
            if (target == inner_merge) continue;
            for (outer) |each| if (target == each) return false;
            const next = blockOf(scan, target) orelse return false;
            if (blocks[next].function != blocks[header].function) return false;
            if (next == header or visited[next]) continue;
            visited[next] = true;
            try stack.append(allocator, next);
        }
    }
    return true;
}

/// The module with `w` unwrapped, or null where it would need more ids
/// than `most_ids` or its merge block's phis are not of its breaks and
/// its end.
fn rewritten(allocator: std.mem.Allocator, words: []const u32, scan: *const Scan, w: Wrapper, most_ids: u32) Error!?[]const u32 {
    const blocks = scan.blocks.items;
    const n = w.count;
    const hb = blocks[w.header];
    const mb = blocks[blockOf(scan, w.merge).?];
    // The label the phis name for the end, and the one they name now.
    const last_label = blocks[w.last].label;
    const back_label: u32 = if (w.back == none) none else blocks[w.back].label;
    const drop_back = w.back != none and w.back != w.header;
    // The merge block's phis: where each starts.
    var phis: std.ArrayList(u32) = .empty;
    {
        var reader = spirv.Reader{ .words = words, .at = mb.at };
        _ = reader.next() catch return null;
        while (true) {
            const start = reader.at;
            const instruction = (reader.next() catch return null) orelse return null;
            if (instruction.op != .phi) break;
            try phis.append(allocator, start);
        }
    }
    // The merge blocks: the loop's, then one more of each terminator past
    // the first, and of each a result of each phi.
    var next = words[3];
    const fresh = @as(u32, if (n > 1) n - 1 else 0) * (1 + @as(u32, @intCast(phis.items.len)));
    if (next + fresh > most_ids) return null;
    var merges: [most_held]u32 = @splat(none);
    if (n > 0) merges[0] = w.merge;
    for (1..@max(n, 1)) |k| {
        merges[k] = next;
        next += 1;
    }
    // Of each phi, its value from each break and from the end, and its
    // result in each merge block.
    const Value = struct { type_id: u32, from_break: [most_held]u32, from_end: u32, results: [most_held]u32 };
    const values = try allocator.alloc(Value, phis.items.len);
    for (phis.items, values) |start, *value| {
        const operands = at(words, start).operands();
        if (operands.len < 4 or (operands.len - 2) % 2 != 0) return null;
        value.* = .{ .type_id = operands[0], .from_break = @splat(none), .from_end = none, .results = @splat(none) };
        value.results[0] = operands[1];
        var pair: usize = 2;
        while (pair < operands.len) : (pair += 2) {
            const parent = operands[pair + 1];
            if (parent == w.end_label and value.from_end == none) {
                value.from_end = operands[pair];
                continue;
            }
            for (0..n) |k| {
                if (parent == blocks[w.breaks[k]].label and value.from_break[k] == none) {
                    value.from_break[k] = operands[pair];
                    break;
                }
            } else return null;
        }
        if (value.from_end == none) return null;
        for (value.from_break[0..n]) |each| if (each == none) return null;
        for (1..@max(n, 1)) |k| {
            value.results[k] = next;
            next += 1;
        }
    }

    var out: std.ArrayList(u32) = .empty;
    try out.appendSlice(allocator, words[0..spirv.header_words]);
    var reader = spirv.Reader{ .words = words, .at = spirv.header_words };
    var block: usize = none;
    while (true) {
        const from = reader.at;
        const instruction = (reader.next() catch return null) orelse break;
        const start = reader.at - @as(u32, @intCast(instruction.words.len));
        const operands = instruction.operands();
        if (instruction.op == .label) block = blockOf(scan, operands[0]) orelse none;
        // The continue target: gone, its code at the end of the body.
        if (drop_back and block != none and block == w.back) continue;
        if (start == mb.at) {
            // The merge blocks of the terminators past the first, the
            // innermost first, each branching on to the one around it;
            // then the loop's, each phi of what the first break brings and
            // what the selection inside does.
            var k = n;
            while (k > 1) {
                k -= 1;
                try put(&out, allocator, .label, &.{merges[k]});
                for (values) |value| try putPhi(&out, allocator, value.type_id, value.results[k], value.from_break[k], blocks[w.breaks[k]].label, if (k + 1 == n) value.from_end else value.results[k + 1], if (k + 1 == n) last_label else merges[k + 1]);
                try put(&out, allocator, .branch, &.{merges[k - 1]});
            }
            try out.appendSlice(allocator, words[from..reader.at]);
            for (values) |value| {
                if (n == 0) {
                    try putPhi1(&out, allocator, value.type_id, value.results[0], value.from_end, last_label);
                } else try putPhi(&out, allocator, value.type_id, value.results[0], value.from_break[0], blocks[w.breaks[0]].label, if (n == 1) value.from_end else value.results[1], if (n == 1) last_label else merges[1]);
            }
            for (phis.items) |_| _ = reader.next() catch return null;
            continue;
        }
        if (block == w.header) {
            switch (instruction.op) {
                .loop_merge => continue,
                .phi => {
                    // The way back gone: its pair gone.
                    const first = out.items.len;
                    try out.append(allocator, 0);
                    try out.appendSlice(allocator, operands[0..2]);
                    var pair: usize = 2;
                    while (pair + 1 < operands.len) : (pair += 2) {
                        if (operands[pair + 1] == back_label or operands[pair + 1] == hb.label) continue;
                        try out.appendSlice(allocator, operands[pair .. pair + 2]);
                    }
                    out.items[first] = (@as(u32, @intCast(out.items.len - first)) << 16) | @intFromEnum(spirv.Op.phi);
                    continue;
                },
                else => {},
            }
        }
        // The end of the body: the continue target's code where the body
        // went on to it, and on to the innermost merge block.
        if (block == w.last and start == blocks[w.last].terminator_at) {
            if (drop_back and w.end_label == back_label) {
                var code = spirv.Reader{ .words = words, .at = blocks[w.back].at };
                _ = code.next() catch return null;
                while (code.at < blocks[w.back].terminator_at) {
                    const from_code = code.at;
                    _ = (code.next() catch return null) orelse return null;
                    try out.appendSlice(allocator, words[from_code..code.at]);
                }
            }
            try put(&out, allocator, .branch, &.{if (n == 0) w.merge else merges[n - 1]});
            continue;
        }
        if (block != none and instruction.op == .selection_merge) if (indexIn(w.tops[0..n], block)) |k| {
            // The if's merge block its own new one.
            try put(&out, allocator, .selection_merge, &.{ merges[k], operands[1] });
            continue;
        };
        if (block != none and start == blocks[block].terminator_at) {
            // A break of no selection given one.
            if (indexIn(w.tops[0..n], block)) |k| if (w.needs_merge[k]) {
                try put(&out, allocator, .selection_merge, &.{ merges[k], 0 });
            };
            if (indexIn(w.breaks[0..n], block)) |k| {
                // The break: to its if's merge block.
                const made = try allocator.dupe(u32, operands);
                const targets = if (instruction.op == .branch) made[0..1] else made[1..3];
                for (targets) |*target| {
                    if (target.* == w.merge) target.* = merges[k];
                }
                try put(&out, allocator, instruction.op, made);
                continue;
            }
        }
        try out.appendSlice(allocator, words[from..reader.at]);
    }
    out.items[3] = next;
    return out.items;
}

/// `words` with the block labelled `label` put at the end of the one
/// block that reaches it, by a branch: each phi's parent of it that block
/// now. Null where another block reaches it too, a merge instruction names
/// it, or it holds a phi.
fn stitched(allocator: std.mem.Allocator, words: []const u32, label: u32) Error!?[]const u32 {
    const scan = try scanned(allocator, words) orelse return null;
    const blocks = scan.blocks.items;
    const index = blockOf(&scan, label) orelse return null;
    const b = blocks[index];
    if (scan.reached[label] != 1 or b.phis) return null;
    var from: usize = none;
    for (blocks, 0..) |each, k| {
        if (each.merge_at != none) {
            const merge_of = at(words, each.merge_at);
            const operands = merge_of.operands();
            const named = if (merge_of.op == .loop_merge) operands[0..@min(2, operands.len)] else operands[0..@min(1, operands.len)];
            for (named) |target| if (target == label) return null;
        }
        const terminator = at(words, each.terminator_at);
        if (terminator.op == .branch and terminator.operands().len >= 1 and terminator.operands()[0] == label) from = k;
    }
    if (from == none or from == index or blocks[from].function != b.function) return null;
    const into = blocks[from].label;
    var out: std.ArrayList(u32) = .empty;
    try out.appendSlice(allocator, words[0..spirv.header_words]);
    var reader = spirv.Reader{ .words = words, .at = spirv.header_words };
    while (true) {
        const start = reader.at;
        const instruction = (reader.next() catch return null) orelse break;
        const at_instruction = reader.at - @as(u32, @intCast(instruction.words.len));
        // The block: gone from where it was.
        if (at_instruction >= b.at and at_instruction < b.end) continue;
        if (at_instruction == blocks[from].terminator_at) {
            // Its code, past its label, in place of the branch to it.
            var code = spirv.Reader{ .words = words, .at = b.at };
            _ = code.next() catch return null;
            while (code.at < b.end) {
                const code_from = code.at;
                _ = (code.next() catch return null) orelse return null;
                try out.appendSlice(allocator, words[code_from..code.at]);
            }
            continue;
        }
        try out.appendSlice(allocator, words[start..reader.at]);
        if (instruction.op == .phi) {
            const placed = out.items.len - instruction.words.len;
            var pair: usize = 3;
            while (pair + 1 < instruction.words.len) : (pair += 2) {
                if (out.items[placed + pair + 1] == label) out.items[placed + pair + 1] = into;
            }
        }
    }
    return out.items;
}

fn indexIn(list: []const usize, block: usize) ?usize {
    for (list, 0..) |each, k| if (each == block) return k;
    return null;
}

fn put(out: *std.ArrayList(u32), allocator: std.mem.Allocator, op: spirv.Op, operands: []const u32) Error!void {
    try out.append(allocator, (@as(u32, @intCast(operands.len + 1)) << 16) | @intFromEnum(op));
    try out.appendSlice(allocator, operands);
}

fn putPhi(out: *std.ArrayList(u32), allocator: std.mem.Allocator, type_id: u32, result: u32, a: u32, a_from: u32, b: u32, b_from: u32) Error!void {
    try put(out, allocator, .phi, &.{ type_id, result, a, a_from, b, b_from });
}

fn putPhi1(out: *std.ArrayList(u32), allocator: std.mem.Allocator, type_id: u32, result: u32, a: u32, a_from: u32) Error!void {
    try put(out, allocator, .phi, &.{ type_id, result, a, a_from });
}

/// `module` with each wrapper loop in it unrolled as wrapper_unroll
/// unrolls it; one it cannot read is handed back as it is, to the walk.
pub fn unwrapped(module: []const u32, allocator: std.mem.Allocator, most_ids: u32) Error![]const u32 {
    if (module.len < spirv.header_words or module[3] > most_ids) return module;
    var words = module;
    var made: u32 = 0;
    search: while (made < most_wrappers) {
        const scan = try scanned(allocator, words) orelse return words;
        for (scan.blocks.items, 0..) |b, index| {
            if (b.merge_at == none or at(words, b.merge_at).op != .loop_merge) continue;
            const w = try wrapperOf(allocator, words, &scan, index) orelse continue;
            // Each if's merge block before, which the arm that goes on
            // reaches at its end: one block with that arm's last now, as
            // nir_cf_reinsert stitches them (nir_control_flow.c:815;
            // stitch_blocks, :567-600).
            var own_merges: [most_held]u32 = @splat(none);
            for (w.tops[0..w.count], 0..) |top, k| {
                if (w.needs_merge[k]) continue;
                own_merges[k] = at(words, scan.blocks.items[top].merge_at).operands()[0];
            }
            words = try rewritten(allocator, words, &scan, w, most_ids) orelse continue;
            for (own_merges) |label| {
                if (label == none) continue;
                words = try stitched(allocator, words, label) orelse words;
            }
            made += 1;
            continue :search;
        }
        break;
    }
    return words;
}

const testing = std.testing;
const reference = @import("glslc_reference.zig");

const test_most_ids = 4096;

/// How many of `op` a module holds.
fn countOf(words: []const u32, op: spirv.Op) usize {
    var reader = spirv.Reader.of(words);
    var count: usize = 0;
    while (reader.next() catch return count) |instruction| {
        if (instruction.op == op) count += 1;
    }
    return count;
}

test "a wrapper loop is taken out: each loop of three terminators at most, its continue target its own block, one nothing reaches, or its header; the loops in it and around it left" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const Case = struct { words: []const u32, loops: usize };
    for ([_]Case{
        .{ .words = &reference.glslc_wrapper_plain, .loops = 1 },
        .{ .words = &reference.glslc_wrapper_plain_o0, .loops = 1 },
        .{ .words = &reference.glslc_wrapper_break, .loops = 1 },
        .{ .words = &reference.glslc_wrapper_true, .loops = 1 },
        .{ .words = &reference.glslc_wrapper_true_o0, .loops = 1 },
        .{ .words = &reference.glslc_wrapper_header_test, .loops = 1 },
        .{ .words = &reference.glslc_wrapper_three_o0, .loops = 1 },
        .{ .words = &reference.glslc_wrapper_or_o0, .loops = 1 },
        .{ .words = &reference.glslc_wrapper_in_loop, .loops = 1 },
        .{ .words = &reference.glslc_wrapper_loop_in, .loops = 1 },
        .{ .words = &reference.glslc_wrapper_loops, .loops = 3 },
    }) |case| {
        const made = try unwrapped(case.words, arena.allocator(), test_most_ids);
        try testing.expectEqual(countOf(case.words, .loop_merge) - case.loops, countOf(made, .loop_merge));
    }
}

test "a wrapper loop's terminators: each if's merge block a new one past the one before's, the first the loop's; its old merge block and the continue target's code joined to the blocks before them" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const three = &reference.glslc_wrapper_three;
    const made = try unwrapped(three, arena.allocator(), test_most_ids);
    const merge = (try loopOf(three)).merge;
    // Three selections, merging at the loop's merge block and two new
    // ones; at -O one phi each, of the value the loop leaves.
    var merged_at_loop: usize = 0;
    var merged_new: usize = 0;
    var reader = spirv.Reader.of(made);
    while (try reader.next()) |instruction| {
        if (instruction.op != .selection_merge) continue;
        if (instruction.operands()[0] == merge) merged_at_loop += 1;
        if (instruction.operands()[0] >= three[3]) merged_new += 1;
    }
    try testing.expectEqual(@as(usize, 1), merged_at_loop);
    try testing.expectEqual(@as(usize, 2), merged_new);
    try testing.expectEqual(three[3] + 2 * 2, made[3]);
    try testing.expectEqual(countOf(three, .phi) + 2, countOf(made, .phi));
    // The else arm's code and the code past the if one block, the
    // continue target's code at the end of the body: two blocks fewer.
    const in_else = &reference.glslc_wrapper_else_o0;
    try testing.expectEqual(countOf(in_else, .label) - 2, countOf(try unwrapped(in_else, arena.allocator(), test_most_ids), .label));
}

test "a loop that is no wrapper, or one wrapper_unroll does not take, left as it is: a break deeper, DontUnroll, four terminators, a discard, a loop that comes back" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    for ([_][]const u32{
        &reference.glslc_wrapper_deep,
        &reference.glslc_wrapper_dont,
        &reference.glslc_wrapper_four,
        &reference.glslc_wrapper_discard,
        &reference.glslc_do_while_break,
        &reference.glslc_nested_break,
    }) |words| {
        const made = try unwrapped(words, arena.allocator(), test_most_ids);
        try testing.expectEqualSlices(u32, words, made);
    }
    // Past the ids it may make, left too.
    const three = &reference.glslc_wrapper_three;
    try testing.expectEqualSlices(u32, three, try unwrapped(three, arena.allocator(), three[3] + 3));
}

/// The first loop's merge block's label.
fn loopOf(words: []const u32) !struct { merge: u32 } {
    var reader = spirv.Reader.of(words);
    while (try reader.next()) |instruction| {
        if (instruction.op == .loop_merge) return .{ .merge = instruction.operands()[0] };
    }
    return error.NoLoop;
}

/// `words` with `extra` put ahead of the instruction that starts at the
/// `nth` OpLabel of `label`'s, or past that label where `past`, and its
/// bound `made` more.
fn inserted(allocator: std.mem.Allocator, words: []const u32, label: u32, past: bool, extra: []const u32, made: u32) ![]u32 {
    var reader = spirv.Reader.of(words);
    while (try reader.next()) |instruction| {
        if (instruction.op != .label or instruction.operands()[0] != label) continue;
        const at_label = reader.at - 2;
        const place = if (past) reader.at else at_label;
        var out: std.ArrayList(u32) = .empty;
        try out.appendSlice(allocator, words[0..place]);
        try out.appendSlice(allocator, extra);
        try out.appendSlice(allocator, words[place..]);
        out.items[3] += made;
        return out.items;
    }
    return error.NoLabel;
}

test "what the words of another compiler may hold: a block nothing reaches that branches to the merge block, and a break of an if's own branch in an if, left; a phi in the header of a value back, its pair gone" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const allocator = arena.allocator();
    const label_word: u32 = (2 << 16) | @as(u32, @intFromEnum(spirv.Op.label));
    const branch_word: u32 = (2 << 16) | @as(u32, @intFromEnum(spirv.Op.branch));
    // glslc_wrapper_break_o0's merge block %14, its continue target %15,
    // its header %12; a block %bound ahead of %14 branching to it.
    const break_o0 = &reference.glslc_wrapper_break_o0;
    const loose = try inserted(allocator, break_o0, 14, false, &.{ label_word, break_o0[3], branch_word, 14 }, 1);
    try testing.expectEqualSlices(u32, loose, try unwrapped(loose, allocator, test_most_ids));
    // glslc_wrapper_deep2's inner if, %29, a break of its own branch to
    // %14 in the arm of the one at the top level, its break block %35
    // branching on to the if's merge block %36, the merge block's phi of
    // %29: complex, left.
    const deep = try allocator.dupe(u32, &reference.glslc_wrapper_deep2);
    var reader = spirv.Reader.of(deep);
    var conditionals: usize = 0;
    var patched_count: usize = 0;
    while (try reader.next()) |instruction| {
        const start = reader.at - @as(u32, @intCast(instruction.words.len));
        if (instruction.op == .branch_conditional) {
            conditionals += 1;
            if (conditionals == 2 and deep[start + 2] == 35) {
                deep[start + 2] = 14;
                patched_count += 1;
            }
        }
        if (instruction.op == .branch and deep[start + 1] == 14 and patched_count == 1) {
            deep[start + 1] = 36;
            patched_count += 1;
        }
        // The merge block's phi: its pair from %35 now from %29.
        if (instruction.op == .phi) {
            var pair: usize = 4;
            while (pair + 1 < instruction.words.len) : (pair += 2) {
                if (deep[start + pair] == 35) {
                    deep[start + pair] = 29;
                    patched_count += 1;
                }
            }
        }
    }
    try testing.expectEqual(@as(usize, 3), patched_count);
    try testing.expectEqualSlices(u32, deep, try unwrapped(deep, allocator, test_most_ids));
    // glslc_wrapper_break's header %12 given a phi of 0.5 (%26, a float,
    // %6) on the way in from %5 and back from %15: the pair back gone.
    const plain = &reference.glslc_wrapper_break;
    const phi_word: u32 = (7 << 16) | @as(u32, @intFromEnum(spirv.Op.phi));
    const with_phi = try inserted(allocator, plain, 12, true, &.{ phi_word, 6, plain[3], 26, 5, 26, 15 }, 1);
    const made = try unwrapped(with_phi, allocator, test_most_ids);
    var made_reader = spirv.Reader.of(made);
    var phi_len: usize = 0;
    while (try made_reader.next()) |instruction| {
        if (instruction.op == .phi and instruction.operands()[1] == plain[3]) phi_len = instruction.words.len;
    }
    try testing.expectEqual(@as(usize, 5), phi_len);
    try testing.expectEqual(@as(usize, 0), countOf(made, .loop_merge));
}
