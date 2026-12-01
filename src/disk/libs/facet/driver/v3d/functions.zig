// SPDX-License-Identifier: MIT
//! A module's functions inlined into its entry point, on the words, before
//! the walk reads them (since facet 1.278).
//!
//! vk_spirv_to_nir has NIR lower the functions' own variables'
//! initializers, lower their returns and inline every call
//! (nir_lower_variable_initializers, nir_lower_returns,
//! nir_inline_functions; vk_nir.c:301-303), and then keeps the entry point
//! alone (nir_remove_non_cmat_call_entrypoints, :309). The walk reads one
//! function in one pass, so the same is done here ahead of it: `inlined`
//! answers a module of one function, no call, and no return but its last
//! block's, which the walk reads as it reads what those passes leave in
//! NIR. It knows the format alone, as `spirv.zig` does: the passes are
//! the Vulkan runtime's, every driver's, and so is this (*facet-wide*).
//!
//! - **The tree.** Each function called is read into the tree NIR's
//!   control flow is (`Node`): its blocks' code, its selections with their
//!   two arms, its loops whole, and its returns. A return is vtn's
//!   (vtn_structured_cfg.c:1250-1254): an OpReturnValue stores its value
//!   through the function's return parameter first (vtn_emit_ret_store,
//!   vtn_cfg.c:603-617), and an OpUnreachable is a return too
//!   (branch_type_for_terminator, vtn_structured_cfg.c:974-977). A block no
//!   way reaches is not read, as vtn emits none.
//! - **nir_lower_returns** on that tree (`Lowering`): a return in the
//!   function's last block goes; any other sets the return flag, and what
//!   comes after the selection it is in moves into the arm that did not
//!   return, or where a selection nested in an arm returned, is predicated
//!   on the flag (nir_lower_returns.c:31-271). A return in a loop is a
//!   break there (:216-222), which the walk refuses as it refuses every
//!   break: refused, `Error.Branches`.
//! - **nir_inline_functions** (`Emit`): a call is replaced by its
//!   function's tree, every id of it new for each call
//!   (nir_function_impl_clone, nir_functions.c:106), its parameters the
//!   call's arguments. vtn loads each parameter
//!   (vtn_ssa_value_load_function_param, vtn_cfg.c:135-180), inlining
//!   replaces the load with the argument (nir_functions.c:166-170), and
//!   nir_opt_deref takes away the cast a pointer's deref is made of: the
//!   argument itself, a value or a pointer. Its variables are the caller's (`exec_list_append` of the
//!   copy's locals, :108) and so the entry point's, declared at the top
//!   of its first block, in the order NIR's list has them; the
//!   initializer of each is a store at the top of the function's code
//!   (nir_lower_variable_initializers, before_impl). A function that
//!   returns a value returns it through a variable of the caller's that
//!   the call's result is a load of (vtn_handle_function_call's
//!   return_tmp, vtn_cfg.c:195-218); where its one return is in its last
//!   block, that variable holds the one value, and the result is that
//!   value, an OpCopyObject, as nir_lower_vars_to_ssa makes it.

const std = @import("std");
const sdk = @import("sdk");
const spirv = sdk.facet.spirv;

pub const Error = error{ Refused, Branches, Discards } || std.mem.Allocator.Error;

/// Calls nested deeper than this are refused; so are selections nested
/// deeper than `most_nesting`, in a function or in the entry point with
/// its calls inlined. The walk takes eight (compile.zig's most_nesting),
/// and each level is a frame of the 32 KiB a command's stack has.
pub const most_depth = 8;
pub const most_nesting = 16;

const none: u32 = std.math.maxInt(u32);
/// A selection's condition where it is the return flag, loaded.
const flag_condition: u32 = none;
/// SPIR-V's StorageClass Function.
const function_class: u32 = 7;

const Kind = enum { code, branch, loop, ret, store_result, store_flag, kill };

/// A node of a function's control flow, as NIR's `nir_cf_node` is one,
/// with the jumps and the stores nir_lower_returns moves as nodes of
/// their own.
const Node = struct {
    kind: Kind,
    /// `code`: the words of a block's instructions. `loop`: the words
    /// from its header's OpLabel up to its merge block's.
    from: u32 = 0,
    to: u32 = 0,
    /// `branch`: its condition, or `flag_condition`; its OpSelectionMerge's
    /// control; its arms.
    condition: u32 = 0,
    control: u32 = 0,
    yes: List = .empty,
    no: List = .empty,
    /// `loop`: its merge block's label. `store_result`: the value.
    /// `store_flag`: 1 for true, 0 for false.
    value: u32 = 0,
};
const List = std.ArrayList(*Node);

const Block = struct {
    /// The words of its OpLabel, of its first instruction past it (past the
    /// variables in a function's first block), of its OpSelectionMerge or
    /// OpLoopMerge (`none` where it has neither), and of its terminator.
    at: u32,
    body: u32,
    merge: u32 = none,
    end: u32 = none,
};

const Function = struct {
    id: u32,
    result_type: u32,
    returns_value: bool,
    /// The words of its OpFunction, of its first OpLabel, of the first
    /// instruction of its first block past the variables, and of its
    /// OpFunctionEnd.
    at: u32,
    label_at: u32 = none,
    body_at: u32 = none,
    end: u32 = none,
    /// Its parameters' ids.
    params: std.ArrayList(u32) = .empty,
    /// How many ids it defines (`Module.place`).
    local_count: u32 = 0,
    state: enum { unread, lowered, inlining } = .unread,
    tree: List = .empty,
    /// nir_lower_returns made its return flag, and a selection loads it.
    flag: bool = false,
    /// It returns a value through one return, in its last block.
    direct: bool = false,
    /// Its tree holds a selection or a loop, which a call to it in a loop's
    /// header would put before the header's OpLoopMerge.
    splits: bool = false,
};

const Module = struct {
    words: []const u32,
    allocator: std.mem.Allocator,
    bound: u32,
    /// The words of the first type, constant or variable, and of the first
    /// OpFunction.
    types_at: u32 = none,
    preamble_end: u32 = none,
    entry: u32 = none,
    functions: std.ArrayList(Function) = .empty,
    blocks: std.ArrayList(Block) = .empty,
    /// Per id: whether the module declares it outside every function; the
    /// function that defines it, its index + 1 (0 for none); and its place
    /// among that function's ids.
    global: []bool,
    owner: []u32,
    place: []u32,
    /// Per label: its block's index + 1.
    block_of: []u32,
    /// Per function id: its index + 1.
    function_of: []u32,
    /// The words of each OpDecorate and OpGroupDecorate whose target is an
    /// id a function defines, which each copy of it is decorated by too.
    decorations: std.ArrayList(u32) = .empty,
    void_type: u32 = 0,
    bool_type: u32 = 0,
    true_id: u32 = 0,
    false_id: u32 = 0,
    /// Per type: the OpTypePointer of StorageClass Function to it (0: none).
    pointer_to: []u32,

    fn blockOf(m: *const Module, label: u32) ?*Block {
        if (label >= m.bound or m.block_of[label] == 0) return null;
        return &m.blocks.items[m.block_of[label] - 1];
    }

    fn at(m: *const Module, word: u32) spirv.Instruction {
        const count = m.words[word] >> 16;
        return .{ .op = @enumFromInt(@as(u16, @truncate(m.words[word]))), .words = m.words[word .. word + count] };
    }
};

/// `words` with every call inlined into the entry point and the returns
/// lowered: the words themselves where the module has one function and
/// no return but its last block's, else words made in `allocator` with
/// at most `most_ids` ids. A module this cannot read as one is answered
/// as it is, for `spirv.look` to say what is wrong with it.
pub fn inlined(words: []const u32, allocator: std.mem.Allocator, most_ids: u32) Error![]const u32 {
    if (words.len < spirv.header_words or words[0] != spirv.MAGIC) return words;
    const bound = words[3];
    if (bound == 0 or bound > most_ids) return words;
    var m = Module{
        .words = words,
        .allocator = allocator,
        .bound = bound,
        .global = try allocator.alloc(bool, bound),
        .owner = try allocator.alloc(u32, bound),
        .place = try allocator.alloc(u32, bound),
        .block_of = try allocator.alloc(u32, bound),
        .function_of = try allocator.alloc(u32, bound),
        .pointer_to = try allocator.alloc(u32, bound),
    };
    @memset(m.global, false);
    @memset(m.owner, 0);
    @memset(m.place, 0);
    @memset(m.block_of, 0);
    @memset(m.function_of, 0);
    @memset(m.pointer_to, 0);
    if (!(scan(&m) catch |err| switch (err) {
        error.Malformed => return words,
        else => |other| return other,
    })) return words;
    if (m.functions.items.len == 1 and !returnsEarly(&m, &m.functions.items[0])) return words;
    return emitModule(&m, most_ids);
}

const ScanError = Error || error{Malformed};

/// The module's declarations, functions and blocks; false where it has no
/// entry point or none of its functions is it, which `look` refuses.
fn scan(m: *Module) ScanError!bool {
    const words = m.words;
    var reader = spirv.Reader.of(words);
    var entry_id: u32 = none;
    var current: ?u32 = null;
    var block: ?u32 = null;
    while (try reader.next()) |instruction| {
        const start: u32 = @intCast(reader.at - instruction.words.len);
        const operands = instruction.operands();
        if (current == null) {
            switch (instruction.op) {
                .entry_point => if (entry_id == none) {
                    if (operands.len < 2) return error.Malformed;
                    entry_id = operands[1];
                },
                .decorate, .group_decorate => {},
                .function => {},
                else => {
                    // The declarations: a result at its first operand or
                    // its second (SPIR-V's logical layout, section 2.4).
                    const result: ?usize = switch (@intFromEnum(instruction.op)) {
                        7, 11, 73 => 0, // OpString, OpExtInstImport, OpDecorationGroup
                        19...38 => 0, // the types
                        1, 41...46, 48...52, 59 => 1, // OpUndef, the constants, OpVariable
                        else => null,
                    };
                    if (result) |k| {
                        if (operands.len <= k or operands[k] >= m.bound) return error.Malformed;
                        m.global[operands[k]] = true;
                        const declares = k == 1 or (@intFromEnum(instruction.op) >= 19 and @intFromEnum(instruction.op) <= 38);
                        if (declares and m.types_at == none) m.types_at = start;
                    }
                    switch (instruction.op) {
                        .type_void => m.void_type = operands[0],
                        .type_bool => m.bool_type = operands[0],
                        .constant_true => m.true_id = operands[1],
                        .constant_false => m.false_id = operands[1],
                        .type_pointer => {
                            if (operands.len != 3 or operands[2] >= m.bound) return error.Malformed;
                            if (operands[1] == function_class and m.pointer_to[operands[2]] == 0) m.pointer_to[operands[2]] = operands[0];
                        },
                        else => {},
                    }
                },
            }
        }
        switch (instruction.op) {
            .function => {
                if (current != null or operands.len != 4 or operands[1] >= m.bound) return error.Malformed;
                if (m.preamble_end == none) m.preamble_end = start;
                const index: u32 = @intCast(m.functions.items.len);
                try m.functions.append(m.allocator, .{ .id = operands[1], .result_type = operands[0], .returns_value = operands[0] != m.void_type, .at = start });
                m.global[operands[1]] = true;
                m.function_of[operands[1]] = index + 1;
                current = index;
            },
            .function_parameter => {
                const f = &m.functions.items[current orelse return error.Malformed];
                if (operands.len != 2 or f.label_at != none) return error.Malformed;
                try f.params.append(m.allocator, operands[1]);
            },
            .label => {
                const f = &m.functions.items[current orelse return error.Malformed];
                if (block != null or operands.len != 1 or operands[0] >= m.bound or m.block_of[operands[0]] != 0) return error.Malformed;
                try m.blocks.append(m.allocator, .{ .at = start, .body = @intCast(reader.at) });
                m.block_of[operands[0]] = @intCast(m.blocks.items.len);
                block = @intCast(m.blocks.items.len - 1);
                if (f.label_at == none) {
                    f.label_at = start;
                    // The function's variables, at the top of its first
                    // block (SPIR-V 2.16.1).
                    var past = reader;
                    var body: u32 = @intCast(reader.at);
                    while (try past.next()) |each| {
                        if (each.op != .variable) break;
                        body = @intCast(past.at);
                    }
                    f.body_at = body;
                    m.blocks.items[block.?].body = body;
                }
            },
            .selection_merge, .loop_merge => {
                const b = &m.blocks.items[block orelse return error.Malformed];
                if (b.merge != none) return error.Malformed;
                b.merge = start;
            },
            .branch, .branch_conditional, .switch_on, .returns, .return_value, .kill, .@"unreachable" => {
                const b = &m.blocks.items[block orelse return error.Malformed];
                b.end = start;
                block = null;
            },
            .function_end => {
                const f = &m.functions.items[current orelse return error.Malformed];
                if (block != null or f.label_at == none) return error.Malformed;
                f.end = start;
                current = null;
            },
            else => {},
        }
    }
    if (current != null) return error.Malformed;
    if (entry_id == none or entry_id >= m.bound or m.function_of[entry_id] == 0) return false;
    m.entry = m.function_of[entry_id] - 1;
    if (m.types_at == none) m.types_at = m.preamble_end;
    // Each function's ids, which a copy of it makes new: every one an
    // instruction of it names that the module does not declare.
    for (m.functions.items, 0..) |*f, index| {
        var at = f.at;
        while (at < f.end) {
            const instruction = m.at(at);
            if (instruction.words.len == 0) return error.Malformed;
            at += @intCast(instruction.words.len);
            if (instruction.op == .function) continue;
            for (instruction.operands(), 0..) |word, k| {
                if (literalAt(instruction.op, k)) continue;
                if (word >= m.bound) return error.Malformed;
                if (m.global[word]) continue;
                if (m.owner[word] == 0) {
                    m.owner[word] = @intCast(index + 1);
                    m.place[word] = f.local_count;
                    f.local_count += 1;
                } else if (m.owner[word] != index + 1) return error.Malformed;
            }
        }
    }
    // The decorations of those ids.
    reader = spirv.Reader.of(words[0..m.preamble_end]);
    while (try reader.next()) |instruction| {
        const start: u32 = @intCast(reader.at - instruction.words.len);
        switch (instruction.op) {
            .decorate => if (instruction.words.len >= 3 and instruction.words[1] < m.bound and m.owner[instruction.words[1]] != 0) try m.decorations.append(m.allocator, start),
            .group_decorate => for (instruction.words[2..]) |target| {
                if (target < m.bound and m.owner[target] != 0) {
                    try m.decorations.append(m.allocator, start);
                    break;
                }
            },
            else => {},
        }
    }
    return true;
}

/// Whether operand `k` of an instruction of `op` is a literal rather than
/// an id, for each instruction of the V3D's profile a function holds.
fn literalAt(op: spirv.Op, k: usize) bool {
    return switch (op) {
        // StorageClass.
        .variable => k == 2,
        // MemoryAccess and its literal.
        .load => k >= 3,
        .store => k >= 2,
        // The indexes.
        .composite_extract => k >= 3,
        .composite_insert, .vector_shuffle => k >= 4,
        // The instruction's number in its set.
        .ext_inst => k == 3,
        // SelectionControl; LoopControl and its literals; the weights.
        .selection_merge => k >= 1,
        .loop_merge => k >= 2,
        .branch_conditional => k >= 3,
        // ImageOperands, ahead of the ids its bits ask for.
        .image_sample_implicit_lod, .image_sample_explicit_lod, .image_sample_proj_implicit_lod, .image_sample_proj_explicit_lod, .image_fetch, .image_read => k == 4,
        .image_sample_dref_implicit_lod, .image_sample_dref_explicit_lod, .image_sample_proj_dref_implicit_lod, .image_sample_proj_dref_explicit_lod, .image_gather, .image_dref_gather => k == 5,
        .image_write => k == 3,
        // FunctionControl.
        .function => k == 2,
        // A line and a column, which glslc -g writes.
        .line => k >= 1,
        else => false,
    };
}

/// A return anywhere but in the function's last block, or an
/// OpUnreachable.
fn returnsEarly(m: *const Module, f: *const Function) bool {
    var last: u32 = 0;
    for (m.blocks.items) |b| if (b.at > f.at and b.at < f.end) {
        last = @max(last, b.at);
    };
    for (m.blocks.items) |b| if (b.at > f.at and b.at < f.end) {
        switch (m.at(b.end).op) {
            .@"unreachable" => return true,
            .returns, .return_value => if (b.at != last) return true,
            else => {},
        }
    };
    return false;
}

// --- the tree ----------------------------------------------------------------

fn node(m: *Module, made: Node) Error!*Node {
    const at = try m.allocator.create(Node);
    at.* = made;
    return at;
}

/// The nodes from the block `label` on, up to the block `stop` (whose
/// OpLabel is at `stop_at`) or a return: vtn's structured walk of a
/// function's constructs. Every block read is past the last one, so the
/// reading ends. `through` says whether the way reaches `stop`: a return,
/// an OpKill or an OpUnreachable ends it, and so does a selection neither
/// of whose arms reaches its merge block, which no way reaches and vtn
/// emits nothing of (since 1.278).
fn listOf(m: *Module, f: *Function, label: u32, stop: u32, stop_at: u32, depth: u32, through: *bool) Error!List {
    through.* = false;
    if (depth > most_nesting) return Error.Branches;
    var list: List = .empty;
    var next = label;
    var past: u32 = 0;
    while (true) {
        const b = m.blockOf(next) orelse return Error.Branches;
        if (b.at < past or b.at >= stop_at or b.at < f.at or b.at > f.end) return Error.Branches;
        past = b.at + 1;
        if (b.merge != none and m.at(b.merge).op == .loop_merge) {
            // A loop, read whole: its header up to its merge block. A
            // return in it would be a break (lower_returns_in_loop).
            const merge = m.at(b.merge).operands()[0];
            const after = m.blockOf(merge) orelse return Error.Branches;
            if (after.at <= b.at or after.at >= stop_at) return Error.Branches;
            var at = b.at;
            while (at < after.at) {
                const each = m.at(at);
                switch (each.op) {
                    .returns, .return_value, .@"unreachable", .switch_on => return Error.Branches,
                    else => {},
                }
                at += @intCast(each.words.len);
            }
            try list.append(m.allocator, try node(m, .{ .kind = .loop, .from = b.at, .to = after.at, .value = merge }));
            f.splits = true;
            next = merge;
            continue;
        }
        const code_end = if (b.merge != none) b.merge else b.end;
        if (code_end > b.body) try list.append(m.allocator, try node(m, .{ .kind = .code, .from = b.body, .to = code_end }));
        const terminator = m.at(b.end);
        const operands = terminator.operands();
        switch (terminator.op) {
            .branch => {
                if (operands.len != 1) return Error.Branches;
                if (operands[0] == stop) {
                    through.* = true;
                    return list;
                }
                if (b.merge != none) return Error.Branches;
                next = operands[0];
            },
            .branch_conditional => {
                if (operands.len < 3 or b.merge == none) return Error.Branches;
                const merge_instruction = m.at(b.merge).operands();
                const merge = merge_instruction[0];
                const after = m.blockOf(merge) orelse return Error.Branches;
                if (after.at <= b.at or after.at >= stop_at) return Error.Branches;
                const yes = operands[1];
                const no = operands[2];
                if (yes == no and yes != merge) return Error.Branches;
                const made = try node(m, .{ .kind = .branch, .condition = operands[0], .control = merge_instruction[1] });
                var yes_through = true;
                var no_through = true;
                if (yes != merge) made.yes = try listOf(m, f, yes, merge, after.at, depth + 1, &yes_through);
                if (no != merge) made.no = try listOf(m, f, no, merge, after.at, depth + 1, &no_through);
                try list.append(m.allocator, made);
                f.splits = true;
                if (!yes_through and !no_through) return list;
                next = merge;
            },
            .returns, .return_value, .@"unreachable" => {
                if (terminator.op == .return_value) {
                    if (operands.len != 1) return Error.Branches;
                    try list.append(m.allocator, try node(m, .{ .kind = .store_result, .value = operands[0] }));
                }
                try list.append(m.allocator, try node(m, .{ .kind = .ret }));
                return list;
            },
            .kill => {
                try list.append(m.allocator, try node(m, .{ .kind = .kill }));
                return list;
            },
            else => return Error.Branches,
        }
    }
}

/// nir_lower_returns_impl's state (nir_lower_returns.c:31-48, :274-297),
/// of a function that has no return in a loop.
const Lowering = struct {
    m: *Module,
    /// The function's own list, whose last node is in its last block.
    top: *List,
    /// The list the node being lowered is in: state->cf_list.
    list: *List,
    /// state->return_flag is made.
    flag: bool = false,
    /// state->has_predicated_return.
    predicated: bool = false,
    /// predicate_following loaded the flag.
    loaded: bool = false,

    /// lower_returns_in_cf_list (:233-271): the list from its end back, so
    /// that what follows a node is lowered before the node may move it.
    fn lowerList(l: *Lowering, list: *List) Error!bool {
        const parent = l.list;
        l.list = list;
        defer l.list = parent;
        var progress = false;
        var at = list.items.len;
        while (at > 0) {
            at -= 1;
            switch (list.items[at].kind) {
                .ret => {
                    try l.lowerReturn(list, at);
                    progress = true;
                },
                .branch => if (try l.lowerIf(list.items[at], at)) {
                    progress = true;
                },
                else => {},
            }
        }
        return progress;
    }

    /// lower_returns_in_block (:164-230): the return goes; in the
    /// function's last block that is all, and elsewhere the flag is set
    /// where it was.
    fn lowerReturn(l: *Lowering, list: *List, at: usize) Error!void {
        if (list == l.top and at == list.items.len - 1) {
            _ = list.orderedRemove(at);
            return;
        }
        l.flag = true;
        list.items[at] = try node(l.m, .{ .kind = .store_flag, .value = 1 });
    }

    /// lower_returns_in_if (:105-161).
    fn lowerIf(l: *Lowering, made: *Node, at: usize) Error!bool {
        const saved = l.predicated;
        l.predicated = false;
        const then_progress = try l.lowerList(&made.yes);
        const else_progress = try l.lowerList(&made.no);
        const progress = then_progress or else_progress;
        if (progress) {
            if (l.predicated) {
                try l.predicateFollowing(at);
            } else {
                // Everything after the selection, into the arm that did
                // not return, or gone where both did.
                const following = l.list.items[at + 1 ..];
                if (then_progress and else_progress) {
                    // Deleted.
                } else if (then_progress) {
                    try l.appendTo(&made.no, following);
                } else {
                    try l.appendTo(&made.yes, following);
                }
                l.list.shrinkRetainingCapacity(at + 1);
            }
        }
        l.predicated = progress or saved;
        return progress;
    }

    /// The nodes after a selection, at the end of its arm. An arm that
    /// drops the pixel gets none: the other returned, so nothing reaches
    /// the merge block, and `listOf` read nothing past it.
    fn appendTo(l: *Lowering, arm: *List, following: []const *Node) Error!void {
        try arm.appendSlice(l.m.allocator, following);
    }

    /// predicate_following (:48-80), out of a loop: what follows the
    /// selection into the else arm of one on the flag.
    fn predicateFollowing(l: *Lowering, at: usize) Error!void {
        if (at + 1 == l.list.items.len) return;
        std.debug.assert(l.flag);
        const made = try node(l.m, .{ .kind = .branch, .condition = flag_condition });
        try made.no.appendSlice(l.m.allocator, l.list.items[at + 1 ..]);
        l.list.shrinkRetainingCapacity(at + 1);
        try l.list.append(l.m.allocator, made);
        l.loaded = true;
    }
};

/// A function read into its tree and its returns lowered, once.
fn lower(m: *Module, f: *Function) Error!void {
    const first = m.at(f.label_at).operands()[0];
    var through = false;
    f.tree = try listOf(m, f, first, none, f.end, 0, &through);
    var l = Lowering{ .m = m, .top = &f.tree, .list = &f.tree };
    _ = try l.lowerList(&f.tree);
    f.flag = l.loaded;
    // A value returned through the one return, in the last block: where
    // the function's own list ends in a store of the value, no other is
    // left, as an early return's selection takes what follows it into an
    // arm.
    if (f.returns_value) {
        f.direct = f.tree.items.len != 0 and f.tree.items[f.tree.items.len - 1].kind == .store_result;
    }
    f.state = .lowered;
}

// --- the words made -----------------------------------------------------------

/// One function as a call to it inlines it, or the entry point.
const Instance = struct {
    function: *Function,
    index: u32,
    /// Each of its ids' new one, by `Module.place`; null for the entry
    /// point, whose ids are its own.
    renamed: ?[]u32,
    /// Its return variable, the caller's (0: its value is the call's), and
    /// its return flag (0: none).
    tmp: u32 = 0,
    flag: u32 = 0,
    /// The value its one return stores, where `tmp` is 0.
    result: u32 = 0,
    /// The variables of its copy's locals, in NIR's order: its own, the
    /// return variables of its calls, its return flag; then those of the
    /// functions it calls, in the order it calls them.
    own: std.ArrayList(u32) = .empty,
    inlined: std.ArrayList(u32) = .empty,

    fn map(instance: *const Instance, m: *const Module, id: u32) u32 {
        const renamed = instance.renamed orelse return id;
        if (id >= m.bound or m.owner[id] != instance.index + 1) return id;
        return renamed[m.place[id]];
    }
};

const Emit = struct {
    m: *Module,
    most_ids: u32,
    next: u32,
    body: std.ArrayList(u32) = .empty,
    types: std.ArrayList(u32) = .empty,
    decorations: std.ArrayList(u32) = .empty,
    nesting: u32 = 0,
    depth: u32 = 0,

    fn fresh(e: *Emit) Error!u32 {
        if (e.next >= e.most_ids) return Error.Refused;
        defer e.next += 1;
        return e.next;
    }

    fn put(e: *Emit, to: *std.ArrayList(u32), op: spirv.Op, operands: []const u32) Error!void {
        try to.append(e.m.allocator, (@as(u32, @intCast(operands.len + 1)) << 16) | @intFromEnum(op));
        try to.appendSlice(e.m.allocator, operands);
    }

    /// The OpTypePointer of StorageClass Function to `pointee`, the
    /// module's own or one made.
    fn pointerTo(e: *Emit, pointee: u32) Error!u32 {
        if (e.m.pointer_to[pointee] != 0) return e.m.pointer_to[pointee];
        const made = try e.fresh();
        try e.put(&e.types, .type_pointer, &.{ made, function_class, pointee });
        e.m.pointer_to[pointee] = made;
        return made;
    }

    fn boolConstant(e: *Emit, value: bool) Error!u32 {
        if (e.m.bool_type == 0) return Error.Refused;
        const slot = if (value) &e.m.true_id else &e.m.false_id;
        if (slot.* != 0) return slot.*;
        slot.* = try e.fresh();
        try e.put(&e.types, if (value) .constant_true else .constant_false, &.{ e.m.bool_type, slot.* });
        return slot.*;
    }

    /// An instruction of the instance's, its ids made the copy's.
    fn copy(e: *Emit, instance: *const Instance, instruction: spirv.Instruction) Error!void {
        try e.body.append(e.m.allocator, instruction.words[0]);
        for (instruction.operands(), 0..) |word, k| {
            try e.body.append(e.m.allocator, if (literalAt(instruction.op, k)) word else instance.map(e.m, word));
        }
    }

    /// The instructions of the words [from, to): a block's code, or a
    /// loop's blocks whole, with each call in them inlined.
    fn emitCode(e: *Emit, instance: *Instance, from: u32, to: u32) Error!void {
        var reader = spirv.Reader{ .words = e.m.words, .at = from };
        var header = false;
        while (reader.next() catch return Error.Refused) |instruction| {
            const start = reader.at - instruction.words.len;
            if (start >= to) break;
            switch (instruction.op) {
                .label => {
                    const b = e.m.blockOf(instruction.words[1]) orelse return Error.Branches;
                    header = b.merge != none and e.m.at(b.merge).op == .loop_merge;
                    try e.copy(instance, instruction);
                },
                .function_call => try e.emitCall(instance, instruction, header),
                // A phi names the blocks it is reached from, which a call
                // it is reached past has split; and a variable stands at
                // the top of the first block alone.
                .phi, .variable => return Error.Branches,
                else => try e.copy(instance, instruction),
            }
        }
    }

    fn emitList(e: *Emit, instance: *Instance, list: []const *Node) Error!void {
        for (list) |each| switch (each.kind) {
            .code => try e.emitCode(instance, each.from, each.to),
            .branch => try e.emitBranch(instance, each),
            .loop => {
                try e.put(&e.body, .branch, &.{instance.map(e.m, e.m.words[each.from + 1])});
                try e.emitCode(instance, each.from, each.to);
                try e.put(&e.body, .label, &.{instance.map(e.m, each.value)});
            },
            .ret => return Error.Branches,
            .store_result => if (instance.tmp != 0) {
                try e.put(&e.body, .store, &.{ instance.tmp, instance.map(e.m, each.value) });
            } else {
                instance.result = instance.map(e.m, each.value);
            },
            .store_flag => if (instance.flag != 0) {
                try e.put(&e.body, .store, &.{ instance.flag, try e.boolConstant(each.value != 0) });
            },
            .kill => try e.put(&e.body, .kill, &.{}),
        };
    }

    fn emitBranch(e: *Emit, instance: *Instance, made: *const Node) Error!void {
        if (e.nesting == most_nesting) return Error.Branches;
        e.nesting += 1;
        defer e.nesting -= 1;
        const condition = if (made.condition == flag_condition) loaded: {
            if (e.m.bool_type == 0 or instance.flag == 0) return Error.Refused;
            const id = try e.fresh();
            try e.put(&e.body, .load, &.{ e.m.bool_type, id, instance.flag });
            break :loaded id;
        } else instance.map(e.m, made.condition);
        const merge = try e.fresh();
        const yes = if (!silent(instance, made.yes.items)) try e.fresh() else merge;
        const no = if (!silent(instance, made.no.items)) try e.fresh() else merge;
        try e.put(&e.body, .selection_merge, &.{ merge, made.control });
        try e.put(&e.body, .branch_conditional, &.{ condition, yes, no });
        for ([2]*const List{ &made.yes, &made.no }, [2]u32{ yes, no }) |arm, label| {
            if (label == merge) continue;
            try e.put(&e.body, .label, &.{label});
            try e.emitList(instance, arm.items);
            if (arm.items[arm.items.len - 1].kind != .kill) try e.put(&e.body, .branch, &.{merge});
        }
        try e.put(&e.body, .label, &.{merge});
    }

    /// An arm of nothing, or of stores into a return flag no one loads:
    /// NIR's if has an empty list there, which SPIR-V's selection has as
    /// no block, its way the merge block's.
    fn silent(instance: *const Instance, list: []const *Node) bool {
        for (list) |each| {
            if (each.kind != .store_flag or instance.flag != 0) return false;
        }
        return true;
    }

    /// The function's code: the flag cleared and its variables'
    /// initializers stored at its top, ahead of its tree.
    fn emitFunction(e: *Emit, instance: *Instance) Error!void {
        const f = instance.function;
        if (instance.flag != 0) try e.put(&e.body, .store, &.{ instance.flag, try e.boolConstant(false) });
        if (instance.renamed != null) {
            var reader = spirv.Reader{ .words = e.m.words, .at = f.label_at + 2 };
            while (reader.next() catch return Error.Refused) |each| {
                if (reader.at > f.body_at) break;
                if (each.op != .variable) continue;
                const operands = each.operands();
                if (operands.len < 3 or operands[2] != function_class) return Error.Refused;
                if (operands.len == 4) try e.put(&e.body, .store, &.{ instance.map(e.m, operands[1]), operands[3] });
            }
        }
        try e.emitList(instance, f.tree.items);
    }

    /// nir_inline_function_impl of one call (nir_functions.c:101-205,
    /// :209-251).
    fn emitCall(e: *Emit, caller: *Instance, instruction: spirv.Instruction, in_header: bool) Error!void {
        const operands = instruction.operands();
        if (operands.len < 3) return Error.Refused;
        const id = operands[2];
        if (id >= e.m.bound or e.m.function_of[id] == 0) return Error.Refused;
        const index = e.m.function_of[id] - 1;
        const f = &e.m.functions.items[index];
        // A Vulkan module calls no function from itself
        // (VUID-StandaloneSpirv-None-04634), nor does NIR inline one.
        if (f.state == .inlining or index == e.m.entry) return Error.Refused;
        if (e.depth == most_depth) return Error.Branches;
        if (f.state == .unread) try lower(e.m, f);
        if (f.splits and in_header) return Error.Branches;
        // A function that drops the pixel at its end: NIR's discard is an
        // intrinsic the caller's block goes on past, and SPIR-V's OpKill
        // ends the block, which the caller's code after the call cannot
        // follow.
        if (f.tree.items.len != 0 and f.tree.items[f.tree.items.len - 1].kind == .kill) return Error.Discards;
        const args = operands[3..];
        if (args.len != f.params.items.len) return Error.Refused;
        var instance = Instance{ .function = f, .index = index, .renamed = try e.m.allocator.alloc(u32, f.local_count) };
        const renamed = instance.renamed.?;
        @memset(renamed, 0);
        for (f.params.items, args) |param, arg| renamed[e.m.place[param]] = caller.map(e.m, arg);
        for (renamed) |*each| if (each.* == 0) {
            each.* = try e.fresh();
        };
        // Its ids' decorations, for the copy's.
        for (e.m.decorations.items) |at| {
            const each = e.m.at(at);
            switch (each.op) {
                .decorate => if (e.m.owner[each.words[1]] == index + 1 and !isParam(f, each.words[1])) {
                    try e.decorations.append(e.m.allocator, each.words[0]);
                    try e.decorations.append(e.m.allocator, renamed[e.m.place[each.words[1]]]);
                    try e.decorations.appendSlice(e.m.allocator, each.words[2..]);
                },
                else => for (each.words[2..]) |target| {
                    if (target < e.m.bound and e.m.owner[target] == index + 1 and !isParam(f, target)) try e.put(&e.decorations, .group_decorate, &.{ each.words[1], renamed[e.m.place[target]] });
                },
            }
        }
        // Its variables, then its return variable, the caller's.
        var reader = spirv.Reader{ .words = e.m.words, .at = f.label_at + 2 };
        while (reader.next() catch return Error.Refused) |each| {
            if (reader.at > f.body_at) break;
            if (each.op != .variable) continue;
            try e.put(&instance.own, .variable, &.{ each.words[1], instance.map(e.m, each.words[2]), function_class });
        }
        if (f.returns_value and !f.direct) {
            instance.tmp = try e.fresh();
            try e.put(&caller.own, .variable, &.{ try e.pointerTo(f.result_type), instance.tmp, function_class });
        }
        if (f.flag) instance.flag = try e.fresh();
        f.state = .inlining;
        e.depth += 1;
        try e.emitFunction(&instance);
        e.depth -= 1;
        f.state = .lowered;
        if (instance.flag != 0) try e.put(&instance.own, .variable, &.{ try e.pointerTo(e.m.bool_type), instance.flag, function_class });
        try caller.inlined.appendSlice(e.m.allocator, instance.own.items);
        try caller.inlined.appendSlice(e.m.allocator, instance.inlined.items);
        // The call's result: a load of the return variable, or the value.
        if (f.returns_value) {
            if (instance.tmp != 0) {
                try e.put(&e.body, .load, &.{ operands[0], caller.map(e.m, operands[1]), instance.tmp });
            } else {
                if (instance.result == 0) return Error.Refused;
                try e.put(&e.body, .copy_object, &.{ operands[0], caller.map(e.m, operands[1]), instance.result });
            }
        }
    }
};

fn isParam(f: *const Function, id: u32) bool {
    return std.mem.indexOfScalar(u32, f.params.items, id) != null;
}

fn emitModule(m: *Module, most_ids: u32) Error![]const u32 {
    var e = Emit{ .m = m, .most_ids = most_ids, .next = m.bound };
    const entry = &m.functions.items[m.entry];
    if (entry.params.items.len != 0) return Error.Refused;
    try lower(m, entry);
    var main = Instance{ .function = entry, .index = m.entry, .renamed = null };
    if (entry.flag) main.flag = try e.fresh();
    entry.state = .inlining;
    try e.emitFunction(&main);
    const tree = entry.tree.items;
    if (tree.len == 0 or tree[tree.len - 1].kind != .kill) try e.put(&e.body, .returns, &.{});
    if (main.flag != 0) try e.put(&main.own, .variable, &.{ try e.pointerTo(m.bool_type), main.flag, function_class });

    const words = m.words;
    var out: std.ArrayList(u32) = .empty;
    try out.appendSlice(m.allocator, words[0..spirv.header_words]);
    try out.appendSlice(m.allocator, words[spirv.header_words..m.types_at]);
    try out.appendSlice(m.allocator, e.decorations.items);
    try out.appendSlice(m.allocator, words[m.types_at..m.preamble_end]);
    try out.appendSlice(m.allocator, e.types.items);
    // The entry point: its OpFunction and first OpLabel, its own
    // variables, then those of its calls, then its code.
    try out.appendSlice(m.allocator, words[entry.at .. entry.label_at + 2]);
    try out.appendSlice(m.allocator, words[entry.label_at + 2 .. entry.body_at]);
    try out.appendSlice(m.allocator, main.own.items);
    try out.appendSlice(m.allocator, main.inlined.items);
    try out.appendSlice(m.allocator, e.body.items);
    try out.append(m.allocator, (@as(u32, 1) << 16) | @intFromEnum(spirv.Op.function_end));
    out.items[3] = e.next;
    return out.items;
}
