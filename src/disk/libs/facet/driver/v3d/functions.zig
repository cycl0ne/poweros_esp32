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
//!
//! Since 1.279 the words are made anew as well where the entry point alone
//! holds what vtn reads otherwise than the walk does:
//!
//! - **OpSwitch.** vtn emits no switch: each case construct is an if of
//!   its own, one after the other in the order of its structured walk
//!   (structured_post_order_traversal, vtn_structured_cfg.c:322-357), on
//!   whether the selector is one of the case's values, or for the default
//!   none of the others' (vtn_switch_case_condition, :1427-1455). A case
//!   the one before falls into has a bool variable of the function's own,
//!   which the switch clears and the fall sets, ORed into its condition
//!   (:1698-1735, :1202-1218). A break anywhere but at the end of a case
//!   is a loop of vtn's around the case (needs_nloop, :869-876), which
//!   nir_opt_loop and nir_opt_loop_unroll take away again where no other
//!   jump is left in it, and so is it done here (`mergeCase`, since
//!   1.295); where one is left, it is refused: `Error.Branches`. So is a
//!   fall from inside a case's arm. A switch in a loop is read with the
//!   loop's words (`loopSwitches`, since 1.294).
//! - **Phis.** Where the words are made anew, a block an OpPhi names can
//!   be split or named anew: vtn reads each phi as a load of a variable of
//!   the function's own that every block it names stores its value to at
//!   its end (vtn_handle_phis_first_pass, vtn_handle_phi_second_pass,
//!   vtn_cfg.c:529-598; the block's end_nop, vtn_structured_cfg.c:
//!   1340-1355), which nir_lower_vars_to_ssa makes values of again. So the
//!   same is done here.
//! - **Private variables.** nir_lower_variable_initializers stores their
//!   initializers at the top of the entry point once the calls are
//!   inlined (vk_nir.c:319), and v3dv's nir_lower_global_vars_to_local
//!   makes each a variable of the one function that uses it
//!   (v3dv_pipeline.c:408): each is declared at the top of the entry
//!   point, of StorageClass Function, and so is each pointer to one.
//! - **OpCopyMemory.** vtn_variable_copy's load and store of each scalar,
//!   vector and matrix the pointers point at, through access chains into
//!   the arrays and structs (_vtn_variable_copy, vtn_variables.c:803-862).
//! - **OpInBoundsAccessChain.** An OpAccessChain, as vtn reads it
//!   (vtn_variables.c:2873-2883): NIR's in_bounds flag goes into nothing
//!   v3d's back end reads (nir_opt_deref's, nir_deref.c:1275).
//! - **Continues** (since 1.297). spirv_to_nir runs
//!   nir_lower_continue_constructs on each function it has made
//!   (spirv_to_nir.c:7522), ahead of every pass above: each continue in a
//!   loop's body is taken out (`treeLoop`, `Continues`), and the loop is
//!   made anew from its body's tree, its continue construct as it was
//!   (`Emit.emitTree`). A loop with no continue, or one this does not
//!   read, keeps its words, and the walk refuses a continue left in them.

const std = @import("std");
const sdk = @import("sdk");
const spirv = sdk.facet.spirv;

pub const Error = error{ Refused, Branches, Discards } || std.mem.Allocator.Error;

/// Calls nested deeper than this are refused; so are selections nested
/// deeper than `most_nesting`, in a function or in the entry point with
/// its calls inlined. The walk takes eight of a program's own (compile.zig's
/// most_nesting, which since 1.296 holds complex_unroll's copies too), and
/// each level is a frame of the 32 KiB a command's stack has.
pub const most_depth = 8;
pub const most_nesting = 16;

const none: u32 = std.math.maxInt(u32);
/// A selection's condition where it is the return flag, loaded; and
/// where it is the continue flag of the loop its `owner` is (since 1.297).
const flag_condition: u32 = none;
const continue_condition: u32 = none - 1;
/// SPIR-V's StorageClass Function, and Private.
const function_class: u32 = 7;
const private_class: u32 = 6;
/// The scalars, vectors and matrices one OpCopyMemory copies, at most,
/// and the arrays and structs it goes into, nested.
const most_copied = 256;
/// The blocks of a continue construct `continueEnd` takes (since 1.297).
const most_continue_blocks = 16;
const most_copy_depth = 8;

const Kind = enum { code, branch, loop, ret, store_result, store_flag, kill, fall_clear, store_fall, jump, cases, store_continue };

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
    /// `loop`: the words of its blocks past its merge block, where glslc
    /// -O put that before them (`loopTail`; none: from == to).
    tail_from: u32 = 0,
    tail_to: u32 = 0,
    /// `loop`: its merge block's label. `store_result`: the value.
    /// `store_flag`: 1 for true, 0 for false. `code`: its block's label.
    /// `store_fall`: the label of the case it falls into. `jump`: the
    /// label of the loop's merge block or continue target it goes to.
    /// `cases`: the switch's merge block's label.
    value: u32 = 0,
    /// `loop`: the switches in its words, each a `cases` node, whose
    /// `from` is the word of its OpSelectionMerge, `to` that of its merge
    /// block's OpLabel and `yes` its case constructs' ifs (since 1.294).
    switches: List = .empty,
    /// A case construct's `branch`, whose condition is the case's; and
    /// `fall_clear` and `store_fall`: the switch, and the case's place in
    /// `Switch.cases`.
    sw: ?*Switch = null,
    case: usize = 0,
    /// `loop`: the loops in its words, its own first, and whether a
    /// return is in one of them (since 1.295).
    spans: []Span = &.{},
    returns: bool = false,
    /// `loop`: read into a tree of its own, its continues taken out
    /// (`treeLoop`, since 1.297): its body from the block its header
    /// branches to, whether that reaches the continue target, the words
    /// of that block's OpLabel and of the continue target's, the end of
    /// the continue construct's words, the continue target, whether a
    /// selection loads the loop's continue flag, and the flag's
    /// variable, made with each copy.
    tree: bool = false,
    body: List = .empty,
    body_through: bool = false,
    body_at: u32 = 0,
    continue_at: u32 = 0,
    continue_end: u32 = 0,
    continue_label: u32 = 0,
    loaded: bool = false,
    flag_variable: u32 = 0,
    /// `store_continue`, and a `branch` on the continue flag: the loop.
    owner: ?*Node = null,
    /// `branch`: of an OpBranchConditional with no merge instruction, one
    /// of whose ways is a jump of a loop (since 1.297).
    mergeless: bool = false,
};
const List = std.ArrayList(*Node);

/// A loop in the words of a `loop` node: its header's OpLabel, its merge
/// block and continue target, the words of its tail (`loopTail`), the
/// innermost other loop it is in (`none`: the node's own), and whether a
/// return is in it, which nir_lower_returns makes a break of the
/// innermost loop it is in and predicates what follows each loop it
/// breaks on the flag (lower_returns_in_loop, nir_lower_returns.c:83-102;
/// since 1.295).
const Span = struct {
    header_at: u32,
    merge: u32,
    merge_at: u32,
    continue_label: u32,
    tail_from: u32,
    tail_to: u32,
    parent: u32 = none,
    returns: bool = false,

    fn holds(span: Span, at: u32) bool {
        return (at >= span.header_at and at < span.merge_at) or (at >= span.tail_from and at < span.tail_to);
    }
};

/// What `Emit.emitCode` makes a loop's words with: the switches in them,
/// the loops in them, and for each loop a return breaks that is in
/// another, the label of the block made for its breaks to go to, which
/// breaks the loop around on the flag ahead of its merge block (`none`
/// for the others; since 1.295).
const InLoop = struct {
    switches: []const *Node = &.{},
    spans: []const Span = &.{},
    exits: []const u32 = &.{},

    /// The label a break of the loop `k` goes to, made.
    fn exitOf(in_loop: InLoop, m: *const Module, instance: *const Instance, k: u32) u32 {
        return if (in_loop.exits[k] != none) in_loop.exits[k] else instance.map(m, in_loop.spans[k].merge);
    }

    /// The loop of a block made for its breaks the word `at` is in, as
    /// its innermost.
    fn exitAt(in_loop: InLoop, at: u32) ?u32 {
        const k = innermostSpan(in_loop.spans, at);
        return if (k != none and in_loop.exits[k] != none) k else null;
    }
};

/// The innermost of `spans` the word `at` is in, `none` where it is in
/// none: of those that hold it, the last begun.
fn innermostSpan(spans: []const Span, at: u32) u32 {
    var found: u32 = none;
    for (spans, 0..) |span, k| {
        if (!span.holds(at)) continue;
        if (found == none or span.header_at > spans[found].header_at) found = @intCast(k);
    }
    return found;
}

/// One target of an OpSwitch: vtn's vtn_case (vtn_cfg.c:454-510).
const Case = struct {
    label: u32,
    default: bool = false,
    /// The literals that branch to it.
    values: std.ArrayList(u32) = .empty,
    /// The label of the case its construct falls into (`none`: none).
    falls_into: u32 = none,
    /// A case falls into it (needs_fallthrough), and the variable that
    /// fall sets, of the instance being made.
    fall: bool = false,
    variable: u32 = 0,
};

/// An OpSwitch's header's successors, in the order of their blocks
/// (cmp_succ_block_pos, vtn_structured_cfg.c:610-626): its case constructs
/// in the order they are emitted in, then the case whose block is the
/// merge block, where one is.
const Switch = struct {
    selector: u32,
    serial: u32,
    cases: []Case,
};

/// A phi's value, stored at the end of a block it is reached from.
const PhiStore = struct {
    pred: u32,
    phi: u32,
    value: u32,
};

/// An OpTypePointer: Private made Function, as each is made.
const Pointer = struct {
    id: u32,
    class: u32,
    pointee: u32,
};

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
    /// Its phis' ids, in order.
    phis: std.ArrayList(u32) = .empty,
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
    /// An OpTypeInt 32 of the module's, and whether it has one of another
    /// width, whose literals an OpSwitch's would be read wrong by.
    int_type: u32 = 0,
    wide_int: bool = false,
    /// Every OpTypePointer, the made ones too.
    pointers: std.ArrayList(Pointer) = .empty,
    /// Per id declared outside every function: the words of its
    /// declaration (`none`: none).
    decl: []u32,
    /// Per id of a variable, an access chain, a parameter, an
    /// OpCopyObject or a phi: its type (0: none).
    type_of: []u32,
    /// Per phi: its place among its function's phis + 1 (0: none). Per
    /// label: whether a phi names it. Each phi's values, by the blocks
    /// it is reached from.
    phi_of: []u32,
    feeds: []bool,
    phi_stores: std.ArrayList(PhiStore) = .empty,
    /// Per label: the switch whose case construct it starts (0: none).
    case_of: []u32,
    serial: u32 = 0,
    /// Where the cases of a switch in a loop are read: the innermost
    /// loop's continue target and merge block, which a case's block may
    /// branch to (`none`: no loop's; since 1.294).
    loop_continue: u32 = none,
    loop_break: u32 = none,
    /// Where a switch's cases are read: its merge block, which a block in
    /// a case's arm may branch to, a break of vtn's out of the case before
    /// its end (`none`: no switch's; since 1.295).
    switch_break: u32 = none,
    /// The words of each Private variable, and of the OpEntryPoint.
    privates: std.ArrayList(u32) = .empty,
    entry_at: u32 = none,
    /// The words hold what is made anew though the entry point is the one
    /// function and returns at its end alone (since 1.279).
    rewrites: bool = false,

    fn blockOf(m: *const Module, label: u32) ?*Block {
        if (label >= m.bound or m.block_of[label] == 0) return null;
        return &m.blocks.items[m.block_of[label] - 1];
    }

    fn at(m: *const Module, word: u32) spirv.Instruction {
        const count = m.words[word] >> 16;
        return .{ .op = @enumFromInt(@as(u16, @truncate(m.words[word]))), .words = m.words[word .. word + count] };
    }

    /// The declaration of a type or a constant.
    fn declared(m: *const Module, id: u32) ?spirv.Instruction {
        if (id >= m.bound or m.decl[id] == none) return null;
        return m.at(m.decl[id]);
    }

    /// The value of an OpConstant of a 32-bit integer.
    fn intValue(m: *const Module, id: u32) ?u32 {
        const constant = m.declared(id) orelse return null;
        const operands = constant.operands();
        if (constant.op != .constant or operands.len != 3) return null;
        const int = m.declared(operands[0]) orelse return null;
        if (int.op != .type_int or int.operands()[1] != 32) return null;
        return operands[2];
    }

    fn pointerOf(m: *const Module, id: u32) ?Pointer {
        for (m.pointers.items) |each| if (each.id == id) return each;
        return null;
    }

    fn isPrivate(m: *const Module, id: u32) bool {
        for (m.privates.items) |word| if (m.words[word + 2] == id) return true;
        return false;
    }
};

/// `words` with every call inlined into the entry point and the returns
/// lowered, and its switches, Private variables, copies and in-bounds
/// chains made what vtn makes of them: the words themselves where the
/// module has one function, no return but its last block's and none of
/// those, else words made in `allocator` with at most `most_ids` ids. A
/// module this cannot read as one is answered as it is, for `spirv.look`
/// to say what is wrong with it.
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
        .decl = try allocator.alloc(u32, bound),
        .type_of = try allocator.alloc(u32, bound),
        .phi_of = try allocator.alloc(u32, bound),
        .feeds = try allocator.alloc(bool, bound),
        .case_of = try allocator.alloc(u32, bound),
    };
    @memset(m.global, false);
    @memset(m.owner, 0);
    @memset(m.place, 0);
    @memset(m.block_of, 0);
    @memset(m.function_of, 0);
    @memset(m.decl, none);
    @memset(m.type_of, 0);
    @memset(m.phi_of, 0);
    @memset(m.feeds, false);
    @memset(m.case_of, 0);
    if (!(scan(&m) catch |err| switch (err) {
        error.Malformed => return words,
        else => |other| return other,
    })) return words;
    if (m.functions.items.len == 1 and !returnsEarly(&m, &m.functions.items[0]) and !m.rewrites) {
        // nir_lower_continue_constructs: a loop whose continues are taken
        // out is made anew (`treeLoop`, since 1.297); a function whose
        // tree is not read is answered as it is, as before.
        const entry = &m.functions.items[m.entry];
        lower(&m, entry) catch |err| switch (err) {
            error.OutOfMemory => return err,
            else => return words,
        };
        if (!treeIn(entry.tree.items)) return words;
    }
    // An integer of another width than 32 bits, which no device here
    // takes: `look` refuses its capability.
    if (m.wide_int) return words;
    // A Private variable an entry point names among its interface, as
    // SPIR-V 1.4 on has it, would be named there declared in a function.
    if (m.privates.items.len != 0) {
        var reader = spirv.Reader.of(words[0..m.types_at]);
        while (reader.next() catch return words) |each| {
            if (each.op != .entry_point) continue;
            const operands = each.operands();
            // ExecutionModel, the function, its name to the word that
            // ends it, then the interface.
            var k: usize = 2;
            while (k < operands.len) {
                const word = operands[k];
                k += 1;
                if (word & 0xFF == 0 or word >> 8 & 0xFF == 0 or word >> 16 & 0xFF == 0 or word >> 24 == 0) break;
            }
            for (operands[@min(k, operands.len)..]) |id| if (m.isPrivate(id)) return Error.Refused;
        }
    }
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
                    m.entry_at = start;
                },
                .decorate, .group_decorate => {},
                .function => {},
                else => {
                    // The declarations: a result at its first operand or
                    // its second (SPIR-V's logical layout, section 2.4).
                    const result = declarationResult(instruction.op);
                    if (result) |k| {
                        if (operands.len <= k or operands[k] >= m.bound) return error.Malformed;
                        m.global[operands[k]] = true;
                        m.decl[operands[k]] = start;
                        const declares = k == 1 or (@intFromEnum(instruction.op) >= 19 and @intFromEnum(instruction.op) <= 38);
                        if (declares and m.types_at == none) m.types_at = start;
                    }
                    switch (instruction.op) {
                        .type_void => m.void_type = operands[0],
                        .type_bool => m.bool_type = operands[0],
                        .constant_true => m.true_id = operands[1],
                        .constant_false => m.false_id = operands[1],
                        .type_int => {
                            if (operands.len != 3) return error.Malformed;
                            if (operands[1] != 32) {
                                m.wide_int = true;
                            } else if (m.int_type == 0) m.int_type = operands[0];
                        },
                        .type_pointer => {
                            if (operands.len != 3 or operands[2] >= m.bound) return error.Malformed;
                            const class = if (operands[1] == private_class) function_class else operands[1];
                            try m.pointers.append(m.allocator, .{ .id = operands[0], .class = class, .pointee = operands[2] });
                        },
                        .variable => {
                            m.type_of[operands[1]] = operands[0];
                            if (operands.len < 3) return error.Malformed;
                            if (operands[2] == private_class) {
                                try m.privates.append(m.allocator, start);
                                m.rewrites = true;
                            }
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
                if (operands.len != 2 or f.label_at != none or operands[1] >= m.bound) return error.Malformed;
                try f.params.append(m.allocator, operands[1]);
                m.type_of[operands[1]] = operands[0];
            },
            .variable, .access_chain, .in_bounds_access_chain, .copy_object => if (current != null) {
                if (operands.len < 2 or operands[1] >= m.bound) return error.Malformed;
                m.type_of[operands[1]] = operands[0];
                if (instruction.op == .in_bounds_access_chain) m.rewrites = true;
            },
            .copy_memory => m.rewrites = true,
            .phi => {
                // Result type, result, then each value and the block it
                // comes from.
                const f = &m.functions.items[current orelse return error.Malformed];
                if (operands.len < 2 or operands.len % 2 != 0 or operands[1] >= m.bound) return error.Malformed;
                try f.phis.append(m.allocator, operands[1]);
                m.phi_of[operands[1]] = @intCast(f.phis.items.len);
                m.type_of[operands[1]] = operands[0];
                var k: usize = 2;
                while (k < operands.len) : (k += 2) {
                    if (operands[k + 1] >= m.bound) return error.Malformed;
                    m.feeds[operands[k + 1]] = true;
                    try m.phi_stores.append(m.allocator, .{ .pred = operands[k + 1], .phi = operands[1], .value = operands[k] });
                }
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
                if (instruction.op == .switch_on) m.rewrites = true;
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

/// Which operand of a declaration outside the functions is the id it
/// declares (SPIR-V's logical layout, section 2.4): its first or its
/// second; null for an instruction that declares none.
pub fn declarationResult(op: spirv.Op) ?usize {
    return switch (@intFromEnum(op)) {
        7, 11, 73 => 0, // OpString, OpExtInstImport, OpDecorationGroup
        19...38 => 0, // the types
        1, 41...46, 48...52, 59 => 1, // OpUndef, the constants, OpVariable
        else => null,
    };
}

/// Whether operand `k` of an instruction of `op` is a literal rather than
/// an id, for each instruction of the V3D's profile a function holds.
pub fn literalAt(op: spirv.Op, k: usize) bool {
    return switch (op) {
        // StorageClass.
        .variable => k == 2,
        // MemoryAccess and its literal.
        .load => k >= 3,
        .store, .copy_memory => k >= 2,
        // The member.
        .array_length => k == 3,
        // Each literal ahead of its label.
        .switch_on => k >= 2 and k % 2 == 0,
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
/// OpUnreachable. The last block is vtn's, of its structured walk, which
/// visits a header's merge block before the rest of the construct and
/// reverses that order, so reads the merge block past the loop
/// (structured_post_order_traversal, vtn_structured_cfg.c:275-283): one
/// glslc -O puts before the loop's last block, where a break alone goes
/// to it, is the last where that loop's continue target ends the words
/// (since 1.291).
fn returnsEarly(m: *const Module, f: *const Function) bool {
    var last: u32 = 0;
    for (m.blocks.items) |b| if (b.at > f.at and b.at < f.end) {
        last = @max(last, b.at);
    };
    for (m.blocks.items) |b| if (b.at > f.at and b.at < f.end) {
        switch (m.at(b.end).op) {
            .@"unreachable" => return true,
            .returns, .return_value => if (b.at != last and !endsLoopLast(m, f, b, last)) return true,
            else => {},
        }
    };
    return false;
}

/// Whether the block `b` is the merge block of a loop of `f` whose
/// header is before it and whose continue target is the block at `last`,
/// the last of the words: so every block after `b` is of that loop, and
/// `b` follows them in vtn's walk (since 1.291).
fn endsLoopLast(m: *const Module, f: *const Function, b: Block, last: u32) bool {
    const label = m.words[b.at + 1];
    const continued = m.words[last + 1];
    for (m.blocks.items) |header| {
        if (header.at <= f.at or header.at >= b.at or header.merge == none) continue;
        const merge = m.at(header.merge);
        if (merge.op != .loop_merge or merge.words.len < 3) continue;
        if (merge.words[1] == label and merge.words[2] == continued) return true;
    }
    return false;
}

// --- the tree ----------------------------------------------------------------

/// The words of a loop's blocks past its merge block: glslc -O puts the
/// merge block, where a break alone goes to it, before the blocks after
/// that break and the continue target. vtn reads them as the loop's,
/// whatever their place (structured_post_order_traversal,
/// vtn_structured_cfg.c:275-283), and so they go with the loop: the
/// blocks from the merge block's end through the continue target's,
/// where no block outside the loop branches to one of them, as no block
/// of another construct can (since 1.291). None where the continue
/// target is before the merge block.
fn loopTail(m: *const Module, header: Block, after: Block, continue_label: u32) Error!struct { from: u32, to: u32 } {
    const continued = m.blockOf(continue_label) orelse return Error.Branches;
    if (continued.at < after.at) return .{ .from = 0, .to = 0 };
    const from = after.end + @as(u32, @intCast(m.at(after.end).words.len));
    const to = continued.end + @as(u32, @intCast(m.at(continued.end).words.len));
    if (from >= m.words.len or m.at(from).op != .label) return Error.Branches;
    for (m.blocks.items) |each| {
        if ((each.at >= header.at and each.at < after.at) or (each.at >= from and each.at < to)) continue;
        const terminator = m.at(each.end);
        const operands = terminator.operands();
        // An OpSwitch's default and the label of each (literal, label)
        // pair: one word of literal, a selector of 32 bits.
        var targets: [2]u32 = .{ none, none };
        var rest: []const u32 = &.{};
        switch (terminator.op) {
            .branch => if (operands.len >= 1) {
                targets[0] = operands[0];
            },
            .branch_conditional => if (operands.len >= 3) {
                targets = .{ operands[1], operands[2] };
            },
            .switch_on => if (operands.len >= 2) {
                targets[0] = operands[1];
                rest = operands[2..];
            },
            else => {},
        }
        for (targets) |target| if (target != none and inTail(m, target, from, to)) return Error.Branches;
        var k: usize = 1;
        while (k < rest.len) : (k += 2) if (inTail(m, rest[k], from, to)) return Error.Branches;
    }
    return .{ .from = from, .to = to };
}

/// Whether the block `label` is in the words [from, to).
fn inTail(m: *const Module, label: u32, from: u32, to: u32) bool {
    const reached = m.blockOf(label) orelse return false;
    return reached.at >= from and reached.at < to;
}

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
/// emits nothing of (since 1.278). Where `cases_of` is a switch's, the
/// list is one of its case constructs', which may fall into another of
/// them, a `store_fall` it ends in (since 1.279).
fn listOf(m: *Module, f: *Function, label: u32, stop: u32, stop_at: u32, depth: u32, cases_of: u32, through: *bool) Error!List {
    through.* = false;
    if (depth > most_nesting) return Error.Branches;
    var list: List = .empty;
    var next = label;
    var past: u32 = 0;
    while (true) {
        // A case construct is reached from its switch alone, or from the
        // case before it falling into it.
        if (next != label and next < m.bound and m.case_of[next] != 0) return Error.Branches;
        const b = m.blockOf(next) orelse return Error.Branches;
        if (b.at < past or b.at >= stop_at or b.at < f.at or b.at > f.end) return Error.Branches;
        past = b.at + 1;
        const here = next;
        if (b.merge != none and m.at(b.merge).op == .loop_merge) {
            // A loop, read whole: its header up to its merge block, and
            // its tail past that. A return in it would be a break
            // (lower_returns_in_loop).
            const loop_merge = m.at(b.merge).operands();
            if (loop_merge.len < 2) return Error.Branches;
            const merge = loop_merge[0];
            const after = m.blockOf(merge) orelse return Error.Branches;
            if (after.at <= b.at or after.at >= stop_at) return Error.Branches;
            const tail = try loopTail(m, b.*, after.*, loop_merge[1]);
            if (tail.to > stop_at) return Error.Branches;
            const made = try node(m, .{ .kind = .loop, .from = b.at, .to = after.at, .tail_from = tail.from, .tail_to = tail.to, .value = merge });
            made.spans = try spansOf(m, made);
            try loopSwitches(m, f, made, depth);
            try treeLoop(m, f, made, b.*, depth);
            try list.append(m.allocator, made);
            f.splits = true;
            next = merge;
            continue;
        }
        const code_end = if (b.merge != none) b.merge else b.end;
        // A block whose code is none is a node still where a phi names it:
        // its end stores the phi's value.
        const code_index = list.items.len;
        if (code_end > b.body or m.feeds[here]) try list.append(m.allocator, try node(m, .{ .kind = .code, .from = b.body, .to = code_end, .value = here }));
        const terminator = m.at(b.end);
        const operands = terminator.operands();
        switch (terminator.op) {
            .branch => {
                if (operands.len != 1) return Error.Branches;
                if (operands[0] == stop) {
                    through.* = true;
                    return list;
                }
                if (isJump(m, operands[0])) {
                    try list.append(m.allocator, try node(m, .{ .kind = .jump, .value = operands[0] }));
                    return list;
                }
                if (operands[0] < m.bound and m.case_of[operands[0]] != 0) {
                    // A case falling into another (vtn_branch_type_switch_
                    // fallthrough, vtn_structured_cfg.c:1202-1218), from
                    // its own list: from an arm in it, vtn's case would
                    // go on past the arm's merge block.
                    if (m.case_of[operands[0]] != cases_of or b.merge != none) return Error.Branches;
                    try list.append(m.allocator, try node(m, .{ .kind = .store_fall, .value = operands[0] }));
                    return list;
                }
                if (b.merge != none) return Error.Branches;
                next = operands[0];
            },
            .branch_conditional => {
                if (operands.len < 3) return Error.Branches;
                if (b.merge == none) {
                    // vtn's if of a conditional branch with no merge
                    // instruction: a way to the loop's merge block or
                    // continue target is that arm's jump, and the other
                    // way the block after the if (vtn_emit_block,
                    // vtn_structured_cfg.c:1364-1400; since 1.297).
                    const yes = operands[1];
                    const no = operands[2];
                    if (!loopJump(m, yes) and !loopJump(m, no)) return Error.Branches;
                    const made = try node(m, .{ .kind = .branch, .condition = operands[0], .mergeless = true });
                    if (loopJump(m, yes)) try made.yes.append(m.allocator, try node(m, .{ .kind = .jump, .value = yes }));
                    if (loopJump(m, no)) try made.no.append(m.allocator, try node(m, .{ .kind = .jump, .value = no }));
                    try list.append(m.allocator, made);
                    f.splits = true;
                    if (made.yes.items.len != 0 and made.no.items.len != 0) return list;
                    next = if (made.yes.items.len != 0) no else yes;
                    continue;
                }
                const merge_instruction = m.at(b.merge).operands();
                const merge = merge_instruction[0];
                const after = m.blockOf(merge) orelse return Error.Branches;
                if (after.at <= b.at or after.at >= stop_at) return Error.Branches;
                const yes = operands[1];
                const no = operands[2];
                if (yes == no and yes != merge) return Error.Branches;
                if ((yes < m.bound and m.case_of[yes] != 0) or (no < m.bound and m.case_of[no] != 0)) return Error.Branches;
                const made = try node(m, .{ .kind = .branch, .condition = operands[0], .control = merge_instruction[1] });
                var yes_through = true;
                var no_through = true;
                // An arm's blocks may come after its merge block in the
                // words, as spirv-opt puts an else arm that continues
                // (since 1.297): each is read up to the list's own end.
                if (yes != merge) made.yes = try armOf(m, f, yes, merge, stop_at, depth + 1, &yes_through);
                if (no != merge) made.no = try armOf(m, f, no, merge, stop_at, depth + 1, &no_through);
                try list.append(m.allocator, made);
                f.splits = true;
                if (!yes_through and !no_through) return list;
                next = merge;
            },
            .switch_on => {
                // vtn's case constructs, each an if (vtn_emit_cf_func_
                // structured, vtn_structured_cfg.c:1698-1735): the
                // switch's variables of the cases fallen into cleared
                // ahead of its header's code, then each case's if.
                if (b.merge == none or m.at(b.merge).op != .selection_merge) return Error.Branches;
                const merge = m.at(b.merge).operands()[0];
                const after = m.blockOf(merge) orelse return Error.Branches;
                if (after.at <= b.at or after.at >= stop_at) return Error.Branches;
                var made_cases: List = .empty;
                const reaches = try casesOf(m, f, b.*, terminator, merge, after.at, depth, &made_cases);
                if (made_cases.items.len != 0 and made_cases.items[0].kind == .fall_clear) {
                    try list.insert(m.allocator, code_index, made_cases.orderedRemove(0));
                }
                try list.appendSlice(m.allocator, made_cases.items);
                f.splits = true;
                if (!reaches) return list;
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

/// Whether `label` is the merge block or the continue target of the
/// loop a switch's cases are read in: a break or a continue of that loop
/// from a case (vtn_branch_type_loop_break, _loop_continue; vtn_structured_
/// cfg.c:840-853), a jump of NIR's in the case's if (since 1.294). Or
/// since 1.295 the merge block of the switch whose cases are read, which
/// a block in a case's arm branches to: a break out of the case before
/// its end (vtn_branch_type_switch_break, :869-876), which `mergeCase`
/// takes away.
fn isJump(m: *const Module, label: u32) bool {
    return label != none and (label == m.loop_continue or label == m.loop_break or label == m.switch_break);
}

/// Whether `label` is the merge block or the continue target of the loop
/// whose blocks are read (since 1.297).
fn loopJump(m: *const Module, label: u32) bool {
    return label != none and (label == m.loop_continue or label == m.loop_break);
}

/// An arm of a selection: its list, or the jump alone where it branches
/// to the loop's merge block or continue target (since 1.294).
fn armOf(m: *Module, f: *Function, label: u32, stop: u32, stop_at: u32, depth: u32, through: *bool) Error!List {
    if (!isJump(m, label)) return listOf(m, f, label, stop, stop_at, depth, 0, through);
    through.* = false;
    var list: List = .empty;
    try list.append(m.allocator, try node(m, .{ .kind = .jump, .value = label }));
    return list;
}

/// A switch's case constructs, each an if, into `into`: first the
/// clearing of the variables of the cases fallen into where there are
/// any, then the cases' ifs. Whether its merge block is reached (since
/// 1.279; a function of its own since 1.294).
fn casesOf(m: *Module, f: *Function, b: Block, terminator: spirv.Instruction, merge: u32, merge_at: u32, depth: u32, into: *List) Error!bool {
    const sw = try switchOf(m, terminator, merge, b.at, merge_at);
    // The merge block is reached where a target is it, the
    // default's too, or a case breaks.
    var reaches = sw.cases[sw.cases.len - 1].label == merge;
    var made_cases: List = .empty;
    const saved = m.switch_break;
    m.switch_break = merge;
    defer m.switch_break = saved;
    for (sw.cases, 0..) |c, index| {
        if (c.label == merge) continue;
        var case_through = false;
        const made = try node(m, .{ .kind = .branch, .sw = sw, .case = index });
        made.yes = try listOf(m, f, c.label, merge, merge_at, depth + 1, sw.serial, &case_through);
        if (case_through) reaches = true;
        try made_cases.append(m.allocator, made);
    }
    // needs_fallthrough (:880-889): the case each falls into,
    // which comes after it.
    var falls = false;
    for (made_cases.items) |made| {
        const arm = made.yes.items;
        if (arm.len == 0 or arm[arm.len - 1].kind != .store_fall) continue;
        const fall = arm[arm.len - 1];
        const target = for (sw.cases, 0..) |c, index| {
            if (c.label == fall.value) break index;
        } else return Error.Branches;
        if (target <= made.case) return Error.Branches;
        fall.sw = sw;
        fall.case = target;
        sw.cases[target].fall = true;
        falls = true;
    }
    if (falls) try into.append(m.allocator, try node(m, .{ .kind = .fall_clear, .sw = sw }));
    for (made_cases.items) |made| {
        if (try mergeCase(m, &made.yes, merge)) reaches = true;
    }
    try into.appendSlice(m.allocator, made_cases.items);
    return reaches;
}

/// What a case's tree holds, in its arms too but not in a loop of it,
/// which is a NIR loop of its own: a break of the switch whose merge block
/// is `target`, and a jump of the loop the switch is in or a return.
const Holds = struct { breaks: bool = false, other: bool = false };

fn holds(m: *const Module, list: []const *Node, target: u32, into: *Holds) void {
    for (list) |each| switch (each.kind) {
        .jump => if (isBreakOf(m, each, target)) {
            into.breaks = true;
        } else {
            into.other = true;
        },
        .ret => into.other = true,
        .branch => {
            holds(m, each.yes.items, target, into);
            holds(m, each.no.items, target, into);
        },
        else => {},
    };
}

/// Whether `made` is a break of the switch whose merge block is `target`:
/// a jump there that is no jump of the innermost loop's, which vtn tells
/// apart first (branch_type_for_successor, vtn_structured_cfg.c:838-877).
fn isBreakOf(m: *const Module, made: *const Node, target: u32) bool {
    return made.kind == .jump and made.value == target and target != m.loop_continue and target != m.loop_break;
}

fn endsInBreak(m: *const Module, list: *const List, target: u32) bool {
    const items = list.items;
    return items.len != 0 and isBreakOf(m, items[items.len - 1], target);
}

/// A NIR block of no instruction: a node of a block of none, there for
/// the phi a block past it names, which NIR has in that block.
fn emptyCode(made: *const Node) bool {
    return made.kind == .code and made.from == made.to;
}

/// A case that breaks before its end (since 1.295). vtn wraps it in a
/// loop of its own, the case's break variable cleared ahead of it
/// (needs_nloop, vtn_structured_cfg.c:869-876, :1729-1733), whose break
/// each of the case's breaks is, its last block's too (vtn_emit_branch's
/// switch_break, :1187-1199), and a break past the case's if ends the
/// loop (:1592-1604), where the case falls through or ends in none.
/// opt_loop_last_block takes that one away as trivial (nir_opt_loop.c:
/// 219-227), and on its next run walks the block as one that ends in no
/// jump (:229-232), which `lastBlock` does at once of a list that ends
/// in none: so it is not made here. v3d's optimization loop runs nir_opt_loop
/// (nir_to_vir.c:2287), whose opt_loop_last_block takes everything
/// after an if with an arm that breaks into its other arm and the breaks
/// that are left at the ends of the arms away (`lastBlock`), and
/// nir_opt_loop_unroll (:2347), whose wrapper_unroll takes the loop away
/// where no other jump is left in it (nir_opt_loop_unroll.c:547-608,
/// :1070-1077); lavapipe's runs the two as well (lvp_pipeline.c:320,
/// :345). The variable, which no break of these sets, goes with
/// nir_opt_dead_write_vars. So is it done here, on the case's tree:
/// where a break is left, nir_loop_analyze makes the loop a complex one
/// (find_loop_terminators, nir_loop_analyze.c:361-364) that v3d keeps,
/// which the walk does not read: refused, `Error.Branches`; and so is a
/// case that breaks before its end and holds a loop's jump or a return,
/// which vtn carries past its loop with its variables (vtn_emit_
/// control_flow_propagation, :1481-1519) and nir_lower_returns with its
/// flag (lower_returns_in_loop, nir_lower_returns.c:83-102). Whether the
/// case breaks before its end.
fn mergeCase(m: *Module, list: *List, target: u32) Error!bool {
    var found: Holds = .{};
    holds(m, list.items, target, &found);
    if (!found.breaks) return false;
    if (found.other) return Error.Branches;
    try optLoopList(m, list, target);
    // The loop's last block, the break past the case's if: the if's arm
    // that ends in a break takes nothing past it, and is_block_singular
    // makes the breaks at the ends of its arms trivial.
    try lastBlock(m, list, target, true);
    found = .{};
    holds(m, list.items, target, &found);
    if (found.breaks) return Error.Branches;
    return true;
}

/// nir_opt_loop's walk of a list (opt_loop_cf_list, nir_opt_loop.c:
/// 715-753): each if's arms, then opt_loop_merge_break_continue of the
/// if, and each block, of which the last alone may end in a jump.
fn optLoopList(m: *Module, list: *List, target: u32) Error!void {
    var k: usize = 0;
    while (k < list.items.len) : (k += 1) {
        const each = list.items[k];
        if (each.kind != .branch) continue;
        try optLoopList(m, &each.yes, target);
        try optLoopList(m, &each.no, target);
        // opt_loop_merge_break_continue (:69-98): both arms end in a
        // break and nothing is past the if, which no way reaches: one
        // break past it in their place.
        if (k + 1 == list.items.len and endsInBreak(m, &each.yes, target) and endsInBreak(m, &each.no, target)) {
            _ = each.no.pop();
            try list.append(m.allocator, each.yes.pop().?);
        }
    }
    try lastBlock(m, list, target, false);
}

/// opt_loop_last_block (nir_opt_loop.c:208-299) of a list's last block,
/// of the switch's breaks: a trivial one, where the list ends past it as
/// well, is taken away (:221-227); else each if before the block that has
/// an arm ending in a break takes everything past it into its other arm
/// (:246-283), and where an if is then the last of the list, the last
/// blocks of its arms are made the same way with their breaks trivial
/// (is_block_singular, :18-24, :288-296). `trivial`: the list's end is
/// a break too.
fn lastBlock(m: *Module, list: *List, target: u32, trivial: bool) Error!void {
    const ends = endsInBreak(m, list, target);
    if (ends and trivial) {
        _ = list.pop();
        return;
    }
    if (!ends) {
        if (!trivial) return;
        // A block that ends in another jump, which cannot go (:229-240).
        if (list.items.len != 0 and list.items[list.items.len - 1].kind == .jump) return;
    }
    const tail: usize = @intFromBool(ends);
    var k = list.items.len - tail;
    while (k > 0) {
        k -= 1;
        const each = list.items[k];
        if (each.kind != .branch) continue;
        const into_yes = endsInBreak(m, &each.no, target);
        if (!into_yes and !endsInBreak(m, &each.yes, target)) continue;
        const stop = list.items.len - tail;
        try (if (into_yes) &each.yes else &each.no).appendSlice(m.allocator, list.items[k + 1 .. stop]);
        try list.replaceRange(m.allocator, k + 1, stop - (k + 1), &.{});
    }
    var last = list.items.len - tail;
    while (last > 0 and emptyCode(list.items[last - 1])) last -= 1;
    if (last == 0 or list.items[last - 1].kind != .branch) return;
    const prev = list.items[last - 1];
    try lastBlock(m, &prev.yes, target, true);
    try lastBlock(m, &prev.no, target, true);
}

/// The switches in a loop's words, each a `cases` node of the loop's,
/// which `Emit.emitCode` puts where the switch's header block ends: vtn
/// reads a switch in a loop as anywhere else, its cases' ifs in the
/// loop's body, and a case's branch to the innermost loop's merge block
/// or continue target is a break or a continue in its if (since 1.294).
/// A switch in a case of one is in that case's list. One in the loop's
/// tail, past its merge block, is the loop's as well: glslc -O puts the
/// blocks after a break there, a switch among them. A return in the
/// loop, vtn's an OpUnreachable too, is a break of the innermost loop it
/// is in (lower_returns_in_block, nir_lower_returns.c:216-223), each loop
/// it breaks noted (since 1.295; refused before), and so is one in a
/// case of a switch.
fn loopSwitches(m: *Module, f: *Function, loop: *Node, depth: u32) Error!void {
    for ([_][2]u32{ .{ loop.from, loop.to }, .{ loop.tail_from, loop.tail_to } }) |range| {
        var at = range[0];
        while (at < range[1]) {
            const each = m.at(at);
            switch (each.op) {
                .returns, .return_value, .@"unreachable" => try returnsAt(loop, at),
                .switch_on => {
                    const made = try loopSwitch(m, f, at, depth);
                    try loop.switches.append(m.allocator, made);
                    if (returnsIn(made.yes.items)) try returnsAt(loop, at);
                    at = made.to;
                    continue;
                },
                else => {},
            }
            at += @intCast(each.words.len);
        }
    }
}

/// The loops in the words of the loop `made`, each with the innermost
/// other it is in.
fn spansOf(m: *const Module, made: *const Node) Error![]Span {
    var spans: std.ArrayList(Span) = .empty;
    for (m.blocks.items) |b| {
        if (b.merge == none or m.at(b.merge).op != .loop_merge) continue;
        const in_body = b.at >= made.from and b.at < made.to;
        const in_tail = b.at >= made.tail_from and b.at < made.tail_to;
        if (!in_body and !in_tail) continue;
        const operands = m.at(b.merge).operands();
        if (operands.len < 2) return Error.Branches;
        const after = m.blockOf(operands[0]) orelse return Error.Branches;
        const tail = try loopTail(m, b, after.*, operands[1]);
        try spans.append(m.allocator, .{ .header_at = b.at, .merge = operands[0], .merge_at = after.at, .continue_label = operands[1], .tail_from = tail.from, .tail_to = tail.to });
    }
    if (spans.items.len == 0 or spans.items[0].header_at != made.from) return Error.Branches;
    for (spans.items, 0..) |*span, k| {
        for (spans.items, 0..) |other, j| {
            if (j == k or !other.holds(span.header_at)) continue;
            if (span.parent == none or other.header_at > spans.items[span.parent].header_at) span.parent = @intCast(j);
        }
    }
    return spans.items;
}

/// A return at the word `at` of the loop `made`'s words: it and each
/// loop of its words around the innermost one holding it break.
fn returnsAt(made: *Node, at: u32) Error!void {
    var k = innermostSpan(made.spans, at);
    if (k == none) return Error.Branches;
    made.returns = true;
    while (k != none) : (k = made.spans[k].parent) made.spans[k].returns = true;
}

/// Whether a list or the arms in it hold a return.
fn returnsIn(list: []const *Node) bool {
    for (list) |each| switch (each.kind) {
        .ret => return true,
        .branch => if (returnsIn(each.yes.items) or returnsIn(each.no.items)) return true,
        .loop => if (each.returns) return true,
        else => {},
    };
    return false;
}

/// The `cases` node of the OpSwitch at `switch_at`, in the words of a
/// loop: its cases read with the innermost loop's merge block and
/// continue target theirs to jump to.
fn loopSwitch(m: *Module, f: *Function, switch_at: u32, depth: u32) Error!*Node {
    const b = for (m.blocks.items) |*each| {
        if (each.end == switch_at) break each;
    } else return Error.Branches;
    if (b.merge == none or m.at(b.merge).op != .selection_merge) return Error.Branches;
    const merge = m.at(b.merge).operands()[0];
    const after = m.blockOf(merge) orelse return Error.Branches;
    if (after.at <= b.at) return Error.Branches;
    // The innermost loop: of the loops whose body before their merge
    // block, or whose tail, holds the switch, the last begun; a loop in
    // another begins after it.
    var innermost: ?[2]u32 = null;
    var innermost_at: u32 = 0;
    for (m.blocks.items) |each| {
        if (each.at <= f.at or each.at >= b.at or each.merge == none) continue;
        const loop_merge = m.at(each.merge);
        if (loop_merge.op != .loop_merge) continue;
        const operands = loop_merge.operands();
        if (operands.len < 2) return Error.Branches;
        const ends = m.blockOf(operands[0]) orelse return Error.Branches;
        const tail = try loopTail(m, each, ends.*, operands[1]);
        const in_body = after.at < ends.at;
        const in_tail = b.at >= tail.from and after.at < tail.to;
        if (!in_body and !in_tail) continue;
        if (innermost == null or each.at > innermost_at) {
            innermost = .{ operands[1], operands[0] };
            innermost_at = each.at;
        }
    }
    const targets = innermost orelse return Error.Branches;
    const saved = [2]u32{ m.loop_continue, m.loop_break };
    m.loop_continue = targets[0];
    m.loop_break = targets[1];
    defer {
        m.loop_continue = saved[0];
        m.loop_break = saved[1];
    }
    const made = try node(m, .{ .kind = .cases, .from = b.merge, .to = after.at, .value = merge });
    // A merge block no case reaches: refused.
    if (!try casesOf(m, f, b.*, m.at(b.end), merge, after.at, depth, &made.yes)) return Error.Branches;
    return made;
}

/// An OpSwitch's cases in the order vtn emits their constructs in.
fn switchOf(m: *Module, terminator: spirv.Instruction, merge: u32, header_at: u32, merge_at: u32) Error!*Switch {
    const operands = terminator.operands();
    if (operands.len < 2 or operands.len % 2 != 0) return Error.Branches;
    // vtn_parse_switch (vtn_cfg.c:454-510): the default's case first,
    // then one of each block the others name, in the order they name
    // them, each with its literals.
    var cases: std.ArrayList(Case) = .empty;
    var k: usize = 1;
    while (k < operands.len) {
        const is_default = k == 1;
        const label = if (is_default) operands[1] else operands[k + 1];
        if (label >= m.bound) return Error.Branches;
        const at = for (cases.items, 0..) |c, index| {
            if (c.label == label) break index;
        } else made: {
            try cases.append(m.allocator, .{ .label = label });
            break :made cases.items.len - 1;
        };
        if (is_default) {
            cases.items[at].default = true;
        } else try cases.items[at].values.append(m.allocator, operands[k]);
        k += if (is_default) 1 else 2;
    }
    // A target in the switch or its merge block (vtn_structured_cfg.c:
    // 592-614), each a construct's start once.
    m.serial += 1;
    const serial = m.serial;
    for (cases.items) |c| {
        if (c.label == merge) continue;
        const b = m.blockOf(c.label) orelse return Error.Branches;
        if (b.at <= header_at or b.at >= merge_at or m.case_of[c.label] != 0) return Error.Branches;
        m.case_of[c.label] = serial;
    }
    for (cases.items) |*c| {
        if (c.label != merge) c.falls_into = try fallTarget(m, serial, c.label, c.label, merge, header_at, merge_at, 0);
    }
    // The default moved where it falls into a case: list_move_to puts it
    // after that case in the list (list.h:205-209, :71-77), which the
    // walk below goes through from its end, so that its construct comes
    // right before that case's (vtn_structured_cfg.c:338-350).
    if (cases.items[0].label != merge and cases.items[0].falls_into != none) {
        const into = cases.items[0].falls_into;
        const default = cases.orderedRemove(0);
        const target = for (cases.items, 0..) |c, index| {
            if (c.label == into) break index;
        } else return Error.Branches;
        try cases.insert(m.allocator, target + 1, default);
    }
    // structured_post_order_traversal of the header's successors, the
    // last case first (:352-361), reversed: a case falling into another
    // ahead of it.
    const count = cases.items.len;
    const visited = try m.allocator.alloc(bool, count);
    @memset(visited, false);
    var post: std.ArrayList(usize) = .empty;
    var chain: std.ArrayList(usize) = .empty;
    var each = count;
    while (each > 0) {
        each -= 1;
        if (cases.items[each].label == merge) continue;
        chain.clearRetainingCapacity();
        var at: ?usize = each;
        while (at) |index| {
            if (visited[index]) break;
            visited[index] = true;
            try chain.append(m.allocator, index);
            const into = cases.items[index].falls_into;
            at = if (into == none) null else for (cases.items, 0..) |c, target| {
                if (c.label == into) break target;
            } else null;
        }
        var j = chain.items.len;
        while (j > 0) {
            j -= 1;
            try post.append(m.allocator, chain.items[j]);
        }
    }
    const ordered = try m.allocator.alloc(Case, count);
    var made: usize = 0;
    var j = post.items.len;
    while (j > 0) {
        j -= 1;
        ordered[made] = cases.items[post.items[j]];
        made += 1;
    }
    for (cases.items) |c| if (c.label == merge) {
        ordered[made] = c;
        made += 1;
    };
    std.debug.assert(made == count);
    const sw = try m.allocator.create(Switch);
    sw.* = .{ .selector = operands[0], .serial = serial, .cases = ordered };
    return sw;
}

/// vtn_find_fallthrough_target (vtn_structured_cfg.c:228-262): the case
/// of the switch `serial` the block `label` falls into, past each
/// construct in its way by the construct's merge block, or `none`. A
/// block outside the switch is one vtn's walk has visited: its merge
/// blocks, which it visits first (:271-279).
fn fallTarget(m: *const Module, serial: u32, source: u32, label: u32, merge: u32, header_at: u32, merge_at: u32, depth: u32) Error!u32 {
    var at = label;
    var steps: usize = 0;
    while (true) {
        steps += 1;
        if (steps > m.blocks.items.len) return Error.Branches;
        if (at == merge) return none;
        if (at != source and at < m.bound and m.case_of[at] == serial) return at;
        const b = m.blockOf(at) orelse return Error.Branches;
        if (b.at <= header_at or b.at >= merge_at) return none;
        if (b.merge != none) {
            at = m.at(b.merge).operands()[0];
            continue;
        }
        const terminator = m.at(b.end);
        const operands = terminator.operands();
        switch (terminator.op) {
            .branch => at = operands[0],
            .branch_conditional => {
                if (depth == most_nesting) return Error.Branches;
                const first = try fallTarget(m, serial, source, operands[1], merge, header_at, merge_at, depth + 1);
                if (first != none) return first;
                at = operands[2];
            },
            else => return none,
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
    /// predicate_following loaded the flag, or a loop's returns set it
    /// (since 1.295).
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
                // lower_returns_in_loop (:83-102): the loop's returns set
                // the flag and break (`Emit.loopReturn`), and what follows
                // the loop is predicated on the flag (since 1.295).
                .loop => if (list.items[at].returns) {
                    l.flag = true;
                    l.loaded = true;
                    try l.predicateFollowing(at);
                    l.predicated = true;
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
    f.tree = try listOf(m, f, first, none, f.end, 0, 0, &through);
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

/// nir_lower_continue_constructs (nir_lower_continue_constructs.c:
/// 317-372), which spirv_to_nir runs on each function vtn has made
/// (spirv_to_nir.c:7522), ahead of every pass of vk_spirv_to_nir's: a
/// loop's body read into a tree of its own (`listOf`, from the block its
/// header branches to up to its continue target), and each continue in
/// it taken out (`Continues`). Where one was, or a loop in it is so read,
/// the loop is made anew from that tree (`Emit.emitTree`); else its words
/// are read whole, as before 1.297. So is a loop with a return in its
/// body, one of one block (the one loop spirv-val lets be its own
/// continue target: a longer one's header reaches its merge block past
/// the back edge), one whose continue construct `continueEnd` does not
/// find, and one whose body is no tree `listOf` reads, its blocks past
/// its merge block among them (*facet-wide*, since 1.297).
fn treeLoop(m: *Module, f: *Function, made: *Node, header: Block, depth: u32) Error!void {
    const loop_merge = m.at(header.merge).operands();
    const merge = loop_merge[0];
    const continue_label = loop_merge[1];
    const continued = m.blockOf(continue_label) orelse return;
    const continue_end = continueEnd(m, continued.*, m.words[header.at + 1], merge) orelse return;
    // The block the header branches to past its test.
    const terminator = m.at(header.end);
    const operands = terminator.operands();
    const first = switch (terminator.op) {
        .branch => if (operands.len == 1) operands[0] else return,
        .branch_conditional => if (operands.len < 3) return else if (operands[1] == merge) operands[2] else if (operands[2] == merge) operands[1] else return,
        else => return,
    };
    if (first == continue_label or first == merge) return;
    const body = m.blockOf(first) orelse return;
    // The switches in its words, those in its loops' too, read again:
    // their cases are none yet.
    for (m.blocks.items) |each| {
        if (each.at >= made.from and each.at < made.to) m.case_of[m.words[each.at + 1]] = 0;
    }
    const saved = [3]u32{ m.loop_continue, m.loop_break, m.switch_break };
    m.loop_continue = continue_label;
    m.loop_break = merge;
    m.switch_break = none;
    defer {
        m.loop_continue = saved[0];
        m.loop_break = saved[1];
        m.switch_break = saved[2];
    }
    var through = false;
    // Up to the loop's merge block: spirv-opt may put a block of the
    // body past the continue construct, as it puts an arm that breaks.
    var list = listOf(m, f, first, continue_label, made.to, depth, 0, &through) catch |err| switch (err) {
        error.OutOfMemory => return err,
        else => return,
    };
    // A return in it, which nir_lower_returns lowers once the continues
    // are out: not yet. An OpUnreachable `loopSwitches` takes for one in
    // a block no way reaches, as of an if both of whose arms jump, vtn
    // does not read, nor does `listOf`.
    if (returnsIn(list.items)) return;
    var c = Continues{ .m = m, .loop = made, .continue_label = continue_label, .list = &list, .body = &list, .merge = merge, .header_tests = terminator.op == .branch_conditional };
    _ = try c.lowerList(&list);
    // The loop's test that ends the body keeps its way to the continue
    // target (`Continues.endsBody`), and the loop its continues: one
    // besides it, which glslc makes none of, is not taken out (since
    // 1.298).
    if (jumpsTo(list.items, continue_label) or (!c.lowered and !treeIn(list.items))) return;
    made.tree = true;
    made.returns = false;
    made.body = list;
    // A continue taken out where every way jumped leaves a way through.
    made.body_through = reachesEnd(list.items);
    made.body_at = body.at;
    made.continue_at = continued.at;
    made.continue_end = continue_end;
    made.continue_label = continue_label;
}

/// The end of a loop's continue construct in the words: the blocks from
/// its continue target on that the target reaches ahead of the way back
/// to the header, one after another, as glslc and spirv-opt put them; a
/// do-while loop's test there leaves to the merge block. Null where
/// another block lies among them, one ends in a switch, or none goes back
/// (since 1.297).
fn continueEnd(m: *const Module, continued: Block, header: u32, merge: u32) ?u32 {
    var reached: [most_continue_blocks]u32 = undefined;
    reached[0] = m.words[continued.at + 1];
    var count: usize = 1;
    var visited: usize = 0;
    var back = false;
    var end = continued.at;
    for (m.blocks.items[m.block_of[reached[0]] - 1 ..]) |each| {
        if (std.mem.indexOfScalar(u32, reached[0..count], m.words[each.at + 1]) == null) break;
        visited += 1;
        // The blocks it branches to; a merge block in the construct is
        // one an arm branches to.
        var targets: [2]u32 = .{ none, none };
        const terminator = m.at(each.end);
        const operands = terminator.operands();
        switch (terminator.op) {
            .branch => targets[0] = operands[0],
            .branch_conditional => {
                if (operands.len < 3) return null;
                targets[0] = operands[1];
                targets[1] = operands[2];
            },
            .returns, .return_value, .kill, .@"unreachable" => {},
            else => return null,
        }
        for (targets) |target| {
            if (target == none or target == merge) continue;
            if (target == header) {
                back = true;
                continue;
            }
            if (std.mem.indexOfScalar(u32, reached[0..count], target) != null) continue;
            if (count == reached.len) return null;
            reached[count] = target;
            count += 1;
        }
        end = each.end + @as(u32, @intCast(terminator.words.len));
    }
    if (!back or visited != count) return null;
    return end;
}

/// nir_simplify_loop of a loop's continues (nir_lower_continue_constructs.
/// c:249-287): each taken out and the loop's flag set in its place, what
/// follows the selection it ends an arm of moved into the other arm, or
/// predicated on the flag where it ended an arm of one nested deeper
/// (lower_jump, lower_jumps_in_if, lower_jumps_in_cf_list; :74-238). The
/// flag is cleared at the top of each trip; where no selection loads it,
/// nothing is made of it, as nir_lower_reg_intrinsics_to_ssa and NIR's
/// dead code passes leave nothing of it (since 1.297).
const Continues = struct {
    m: *Module,
    loop: *Node,
    continue_label: u32,
    /// state->cf_list.
    list: *List,
    /// The body's own list, the loop's merge block, and whether its
    /// header has a test of its own.
    body: *const List,
    merge: u32,
    header_tests: bool,
    /// A continue was taken out.
    lowered: bool = false,

    /// The loop's test where spirv-opt has made the continue target the
    /// block past it: a conditional branch of no merge instruction that
    /// ends the body, one way the continue target and the other the
    /// loop's merge block, of a loop whose header has no test of its own.
    /// lower_jump deletes that continue (:74-87) and vtn's if of the
    /// branch is what is left, so taking it out changes nothing: it is
    /// kept as it is, the loop's test where `planLoop` finds one at -O0
    /// too, and the words as they are (since 1.298). Past a header's test
    /// it is a second terminator, as the walk reads vtn's if (since
    /// 1.297).
    fn endsBody(c: *const Continues, made: *const Node, at: usize) bool {
        if (c.header_tests or !made.mergeless or c.list != c.body or at + 1 != c.list.items.len) return false;
        if (made.yes.items.len != 1 or made.no.items.len != 1) return false;
        const yes = made.yes.items[0];
        const no = made.no.items[0];
        if (yes.kind != .jump or no.kind != .jump) return false;
        return (yes.value == c.continue_label and no.value == c.merge) or (yes.value == c.merge and no.value == c.continue_label);
    }

    /// lower_jumps_in_cf_list (:201-238): from the list's end back, so
    /// that what follows a selection is lowered before it may move.
    fn lowerList(c: *Continues, list: *List) Error!bool {
        const parent = c.list;
        c.list = list;
        defer c.list = parent;
        var progress = false;
        var at = list.items.len;
        while (at > 0) {
            at -= 1;
            if (list.items[at].kind == .branch and try c.lowerIf(list.items[at], at)) progress = true;
        }
        return progress;
    }

    /// lower_jump (:74-87): a continue that ends the arm goes, and the
    /// flag is set where it was.
    fn lowerJump(c: *Continues, arm: *List) Error!bool {
        const items = arm.items;
        if (items.len == 0 or items[items.len - 1].kind != .jump or items[items.len - 1].value != c.continue_label) return false;
        items[items.len - 1] = try node(c.m, .{ .kind = .store_continue, .owner = c.loop });
        c.lowered = true;
        return true;
    }

    /// lower_jumps_in_if (:107-199).
    fn lowerIf(c: *Continues, made: *Node, at: usize) Error!bool {
        if (c.endsBody(made, at)) return false;
        const then_jumps = endsInJump(made.yes.items);
        const else_jumps = endsInJump(made.no.items);
        var progress = false;
        if (try c.lowerJump(&made.yes)) progress = true;
        if (try c.lowerJump(&made.no)) progress = true;
        var empty = at + 1 == c.list.items.len;
        if (then_jumps and try c.lowerList(&made.yes)) progress = true;
        if (else_jumps and try c.lowerList(&made.no)) progress = true;
        if (!empty and progress) {
            // What follows, into the arm that does not jump. Where both
            // do, Mesa deletes it: `listOf` reads nothing past such an
            // if, so none follows.
            const following = c.list.items[at + 1 ..];
            if (then_jumps) {
                try made.no.appendSlice(c.m.allocator, following);
            } else {
                try made.yes.appendSlice(c.m.allocator, following);
            }
            c.list.shrinkRetainingCapacity(at + 1);
            empty = true;
        }
        if (!then_jumps and try c.lowerList(&made.yes)) progress = true;
        if (!else_jumps and try c.lowerList(&made.no)) progress = true;
        if (!empty and progress) {
            // What follows, into the else arm of an if on the flag.
            const predicated = try node(c.m, .{ .kind = .branch, .condition = continue_condition, .owner = c.loop });
            try predicated.no.appendSlice(c.m.allocator, c.list.items[at + 1 ..]);
            c.list.shrinkRetainingCapacity(at + 1);
            try c.list.append(c.m.allocator, predicated);
            c.loop.loaded = true;
        }
        return progress;
    }
};

/// What follows a selection, at the end of an arm; none after an OpKill,
/// whose block SPIR-V ends there.
/// Whether a way through `list` reaches its end: none where it ends in a
/// jump, a return or a kill, or in an if neither of whose arms reaches its
/// end. A case's if has no false arm: a loop's switch reaches its merge
/// block, or `loopSwitch` refused it (since 1.297).
fn reachesEnd(list: []const *Node) bool {
    if (list.len == 0) return true;
    const last = list[list.len - 1];
    return switch (last.kind) {
        .jump, .ret, .kill => false,
        .branch => reachesEnd(last.yes.items) or reachesEnd(last.no.items),
        else => true,
    };
}

/// cf_list_ends_in_jump (:89-105): a jump, or a selection both of whose
/// arms end in one. A return is NIR's jump too; an OpKill is vtn's
/// nir_discard, an intrinsic (vtn_structured_cfg.c:1262-1276).
fn endsInJump(list: []const *Node) bool {
    for (list) |each| switch (each.kind) {
        .jump, .ret => return true,
        .branch => if (endsInJump(each.yes.items) and endsInJump(each.no.items)) return true,
        else => {},
    };
    return false;
}

/// An arm of a conditional branch with no merge instruction as it was
/// read: nothing, or a jump alone.
fn plainJump(list: []const *Node) bool {
    return list.len == 0 or (list.len == 1 and list[0].kind == .jump);
}

/// Whether a jump to `label` is in the list or its arms.
fn jumpsTo(list: []const *Node, label: u32) bool {
    for (list) |each| switch (each.kind) {
        .jump => if (each.value == label) return true,
        .branch => if (jumpsTo(each.yes.items, label) or jumpsTo(each.no.items, label)) return true,
        else => {},
    };
    return false;
}

/// Whether a loop read into a tree is in the list, its arms, or the
/// trees and switches of the loops in it.
fn treeIn(list: []const *Node) bool {
    for (list) |each| switch (each.kind) {
        .branch => if (treeIn(each.yes.items) or treeIn(each.no.items)) return true,
        .loop => {
            if (each.tree) return true;
            for (each.switches.items) |cases| if (treeIn(cases.yes.items)) return true;
        },
        else => {},
    };
    return false;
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
    /// Its phis' variables, by their place among the function's phis.
    phis: []u32 = &.{},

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
    /// The merge block of the innermost loop the words being made are in,
    /// in the words, and the label a break of it goes to, made: which a
    /// return in a case of a switch there breaks to (`none`: none; since
    /// 1.295).
    loop_exit: [2]u32 = .{ none, none },
    depth: u32 = 0,
    /// The OpConstants of `Module.int_type` made, each value's.
    constants: std.ArrayList([2]u32) = .empty,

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
        return e.pointerOf(function_class, pointee);
    }

    /// The OpTypePointer of `class` to `pointee`: Private's is Function's.
    fn pointerOf(e: *Emit, class: u32, pointee: u32) Error!u32 {
        const wanted = if (class == private_class) function_class else class;
        for (e.m.pointers.items) |each| {
            if (each.class == wanted and each.pointee == pointee) return each.id;
        }
        const made = try e.fresh();
        try e.put(&e.types, .type_pointer, &.{ made, wanted, pointee });
        try e.m.pointers.append(e.m.allocator, .{ .id = made, .class = wanted, .pointee = pointee });
        return made;
    }

    /// The module's OpTypeBool, or one made.
    fn boolType(e: *Emit) Error!u32 {
        if (e.m.bool_type == 0) {
            e.m.bool_type = try e.fresh();
            try e.put(&e.types, .type_bool, &.{e.m.bool_type});
        }
        return e.m.bool_type;
    }

    fn boolConstant(e: *Emit, value: bool) Error!u32 {
        const bool_type = try e.boolType();
        const slot = if (value) &e.m.true_id else &e.m.false_id;
        if (slot.* != 0) return slot.*;
        slot.* = try e.fresh();
        try e.put(&e.types, if (value) .constant_true else .constant_false, &.{ bool_type, slot.* });
        return slot.*;
    }

    /// An OpConstant of the module's 32-bit integer, or of one made.
    fn intConstant(e: *Emit, value: u32) Error!u32 {
        for (e.constants.items) |each| if (each[0] == value) return each[1];
        if (e.m.int_type == 0) {
            e.m.int_type = try e.fresh();
            try e.put(&e.types, .type_int, &.{ e.m.int_type, 32, 0 });
        }
        const made = try e.fresh();
        try e.put(&e.types, .constant, &.{ e.m.int_type, made, value });
        try e.constants.append(e.m.allocator, .{ value, made });
        return made;
    }

    /// An instruction of the instance's, its ids made the copy's. An
    /// OpInBoundsAccessChain is an OpAccessChain, as vtn reads it
    /// (vtn_variables.c:2873-2883).
    fn copy(e: *Emit, instance: *const Instance, instruction: spirv.Instruction) Error!void {
        const first = if (instruction.op == .in_bounds_access_chain) (instruction.words[0] & 0xFFFF_0000) | @intFromEnum(spirv.Op.access_chain) else instruction.words[0];
        try e.body.append(e.m.allocator, first);
        for (instruction.operands(), 0..) |word, k| {
            try e.body.append(e.m.allocator, if (literalAt(instruction.op, k)) word else instance.map(e.m, word));
        }
    }

    /// The instructions of the words [from, to): a block's code, or a
    /// loop's blocks whole, with each call in them inlined; each phi a
    /// load of its variable, and each block's stores to the variables of
    /// the phis that name it at its end, ahead of its merge instruction
    /// and its terminator (`label`: the block the words start in, or
    /// `none` where they start at a label).
    fn emitCode(e: *Emit, instance: *Instance, from: u32, to: u32, label: u32, in_loop: InLoop) Error!void {
        const switches = in_loop.switches;
        const spans = in_loop.spans;
        var reader = spirv.Reader{ .words = e.m.words, .at = from };
        var header = false;
        var current = label;
        var stored = false;
        while (reader.next() catch return Error.Refused) |instruction| {
            const start = reader.at - instruction.words.len;
            if (start >= to) break;
            switch (instruction.op) {
                .label => {
                    const b = e.m.blockOf(instruction.words[1]) orelse return Error.Branches;
                    header = b.merge != none and e.m.at(b.merge).op == .loop_merge;
                    current = instruction.words[1];
                    stored = false;
                    // Past a loop in the words a return breaks:
                    // predicate_following in the loop around it, a break
                    // of that one on the flag (nir_lower_returns.c:48-67;
                    // since 1.295), in a block of its own the loop's
                    // breaks go to, ahead of its merge block.
                    for (spans, in_loop.exits) |span, exit| {
                        if (exit == none or span.merge != current) continue;
                        try e.breakOnFlag(instance, exit, in_loop.exitOf(e.m, instance, span.parent), instance.map(e.m, current));
                    }
                    try e.copy(instance, instruction);
                },
                .selection_merge, .loop_merge, .branch, .branch_conditional, .returns, .return_value, .kill, .@"unreachable" => {
                    if (!stored) try e.emitStores(instance, current);
                    stored = true;
                    // A switch in a loop: its case constructs' ifs where
                    // its header block ends, then its merge block's code
                    // in the block the last if ends in, as NIR's next
                    // block is (since 1.294). A merge block that heads a
                    // loop is branched to, its words read whole. The
                    // variables of the cases fallen into are cleared past
                    // the header's code, not ahead of it as vtn does
                    // (vtn_structured_cfg.c:1698-1714): stores of false
                    // to variables of their own, which nothing reads
                    // before the ifs.
                    if (instruction.op == .selection_merge) if (switchAt(switches, @intCast(start))) |made| {
                        const saved = e.loop_exit;
                        const k = innermostSpan(spans, @intCast(start));
                        e.loop_exit = if (k != none) .{ spans[k].merge, in_loop.exitOf(e.m, instance, k) } else .{ none, none };
                        defer e.loop_exit = saved;
                        try e.emitList(instance, made.yes.items);
                        const after = e.m.blockOf(made.value) orelse return Error.Branches;
                        if (after.merge != none and e.m.at(after.merge).op == .loop_merge) {
                            try e.put(&e.body, .branch, &.{instance.map(e.m, made.value)});
                            reader.at = made.to;
                        } else {
                            reader.at = after.at + @as(u32, @intCast(e.m.at(after.at).words.len));
                            current = made.value;
                            header = false;
                            stored = false;
                        }
                        continue;
                    };
                    switch (instruction.op) {
                        .returns, .return_value, .@"unreachable" => if (spans.len != 0) {
                            const k = innermostSpan(spans, @intCast(start));
                            if (k == none) return Error.Branches;
                            try e.loopReturn(instance, if (instruction.op == .return_value) instruction.operands()[0] else none, in_loop.exitOf(e.m, instance, k));
                            continue;
                        },
                        // A break of a loop given a block of its own to
                        // go to, there, and the loop's merge block named
                        // as that.
                        .branch, .branch_conditional, .loop_merge => if (in_loop.exitAt(@intCast(start))) |k| {
                            try e.body.append(e.m.allocator, instruction.words[0]);
                            for (instruction.operands(), 0..) |word, at| {
                                const literal = literalAt(instruction.op, at);
                                try e.body.append(e.m.allocator, if (literal) word else if (word == spans[k].merge) in_loop.exits[k] else instance.map(e.m, word));
                            }
                            continue;
                        },
                        else => {},
                    }
                    try e.copy(instance, instruction);
                },
                .function_call => try e.emitCall(instance, instruction, header),
                .phi => try e.emitPhi(instance, instruction),
                .copy_memory => try e.emitCopy(instance, instruction),
                // A variable stands at the top of the first block alone,
                // and a switch in a loop is refused ahead of this.
                .variable, .switch_on => return Error.Branches,
                else => try e.copy(instance, instruction),
            }
        }
        if (!stored) try e.emitStores(instance, current);
    }

    /// lower_returns_in_block in a loop (nir_lower_returns.c:216-223):
    /// the value stored through the return variable (vtn_emit_ret_store),
    /// the flag set, and a break of the innermost loop, to the label
    /// `exit` (since 1.295).
    fn loopReturn(e: *Emit, instance: *Instance, value: u32, exit: u32) Error!void {
        if (value != none) {
            if (instance.tmp == 0) return Error.Refused;
            try e.put(&e.body, .store, &.{ instance.tmp, instance.map(e.m, value) });
        }
        if (instance.flag != 0) try e.put(&e.body, .store, &.{ instance.flag, try e.boolConstant(true) });
        try e.put(&e.body, .branch, &.{exit});
    }

    /// predicate_following in a loop (nir_lower_returns.c:48-67): the
    /// block `exit`, which a loop's breaks go to (`none`: the block being
    /// made), an if on the flag whose arm is a break of the loop around,
    /// to `around`, and the block `merge` past it (since 1.295).
    fn breakOnFlag(e: *Emit, instance: *const Instance, exit: u32, around: u32, merge: u32) Error!void {
        if (instance.flag == 0) return Error.Refused;
        const flag = try e.fresh();
        if (exit != none) try e.put(&e.body, .label, &.{exit});
        try e.put(&e.body, .load, &.{ try e.boolType(), flag, instance.flag });
        try e.put(&e.body, .selection_merge, &.{ merge, 0 });
        try e.put(&e.body, .branch_conditional, &.{ flag, around, merge });
    }

    /// vtn_handle_phi_second_pass (vtn_cfg.c:567-598): the value of each
    /// phi that names the block, stored to the phi's variable at the
    /// block's end, each after its end_nop and so ahead of those stored
    /// before it.
    fn emitStores(e: *Emit, instance: *const Instance, label: u32) Error!void {
        if (label >= e.m.bound or !e.m.feeds[label]) return;
        var k = e.m.phi_stores.items.len;
        while (k > 0) {
            k -= 1;
            const each = e.m.phi_stores.items[k];
            if (each.pred != label) continue;
            const place = e.m.phi_of[each.phi];
            if (place == 0 or place > instance.phis.len) return Error.Refused;
            try e.put(&e.body, .store, &.{ instance.phis[place - 1], instance.map(e.m, each.value) });
        }
    }

    /// vtn_handle_phis_first_pass (vtn_cfg.c:529-565): a load of the
    /// phi's variable.
    fn emitPhi(e: *Emit, instance: *const Instance, instruction: spirv.Instruction) Error!void {
        const operands = instruction.operands();
        const place = e.m.phi_of[operands[1]];
        if (place == 0 or place > instance.phis.len) return Error.Refused;
        try e.put(&e.body, .load, &.{ operands[0], instance.map(e.m, operands[1]), instance.phis[place - 1] });
    }

    /// vtn's OpCopyMemory (vtn_variables.c:2962-2995): vtn_variable_copy
    /// of the two pointers, whose types are the same. A memory operand of
    /// Volatile or Nontemporal goes onto each load and store; one with a
    /// literal or a scope, which SPIR-V 1.0 has none of but Aligned,
    /// meant for no pointer of Vulkan 1.0's, is refused.
    fn emitCopy(e: *Emit, instance: *const Instance, instruction: spirv.Instruction) Error!void {
        const operands = instruction.operands();
        var access: ?u32 = null;
        if (operands.len == 3) {
            if (operands[2] & ~@as(u32, 0x1 | 0x4) != 0) return Error.Refused;
            access = operands[2];
        } else if (operands.len != 2) return Error.Refused;
        if (operands[0] >= e.m.bound or operands[1] >= e.m.bound) return Error.Refused;
        const target = e.m.pointerOf(e.m.type_of[operands[0]]) orelse return Error.Refused;
        const source = e.m.pointerOf(e.m.type_of[operands[1]]) orelse return Error.Refused;
        if (target.pointee != source.pointee) return Error.Refused;
        var copied: u32 = 0;
        try e.copyOf(instance.map(e.m, operands[0]), instance.map(e.m, operands[1]), target.class, source.class, target.pointee, access, 0, &copied);
    }

    /// _vtn_variable_copy (vtn_variables.c:803-862): a scalar's, a
    /// vector's or a matrix's load and store; each element of an array
    /// and each member of a struct copied through a chain into each.
    fn copyOf(e: *Emit, target: u32, source: u32, target_class: u32, source_class: u32, type_id: u32, access: ?u32, depth: u32, copied: *u32) Error!void {
        if (depth == most_copy_depth) return Error.Refused;
        const declared = e.m.declared(type_id) orelse return Error.Refused;
        const operands = declared.operands();
        switch (declared.op) {
            .type_struct, .type_array => {
                const count: u32 = if (declared.op == .type_struct) @intCast(operands.len - 1) else e.m.intValue(operands[2]) orelse return Error.Refused;
                for (0..count) |k| {
                    const member = if (declared.op == .type_struct) operands[1 + k] else operands[1];
                    const index = try e.intConstant(@intCast(k));
                    const from = try e.fresh();
                    const to = try e.fresh();
                    try e.put(&e.body, .access_chain, &.{ try e.pointerOf(source_class, member), from, source, index });
                    try e.put(&e.body, .access_chain, &.{ try e.pointerOf(target_class, member), to, target, index });
                    try e.copyOf(to, from, target_class, source_class, member, access, depth + 1, copied);
                }
            },
            .type_bool, .type_int, .type_float, .type_vector, .type_matrix => {
                copied.* += 1;
                if (copied.* > most_copied) return Error.Refused;
                const value = try e.fresh();
                if (access) |mask| {
                    try e.put(&e.body, .load, &.{ type_id, value, source, mask });
                    try e.put(&e.body, .store, &.{ target, value, mask });
                } else {
                    try e.put(&e.body, .load, &.{ type_id, value, source });
                    try e.put(&e.body, .store, &.{ target, value });
                }
            },
            // An image, a sampler or a runtime array, which vtn fails on
            // ("Invalid access chain type").
            else => return Error.Refused,
        }
    }

    fn emitList(e: *Emit, instance: *Instance, list: []const *Node) Error!void {
        for (list) |each| switch (each.kind) {
            .code => try e.emitCode(instance, each.from, each.to, each.value, .{}),
            .branch => try e.emitBranch(instance, each),
            .loop => if (each.tree) try e.emitTree(instance, each) else {
                try e.put(&e.body, .branch, &.{instance.map(e.m, e.m.words[each.from + 1])});
                const exits = try e.m.allocator.alloc(u32, each.spans.len);
                for (each.spans, exits) |span, *exit| exit.* = if (span.returns and span.parent != none) try e.fresh() else none;
                const in_loop: InLoop = .{ .switches = each.switches.items, .spans = each.spans, .exits = exits };
                try e.emitCode(instance, each.from, each.to, none, in_loop);
                if (each.tail_to > each.tail_from) try e.emitCode(instance, each.tail_from, each.tail_to, none, in_loop);
                try e.put(&e.body, .label, &.{instance.map(e.m, each.value)});
                // One a return breaks in a case of a switch in a loop:
                // predicate_following there, a break of that loop on the
                // flag (nir_lower_returns.c:60-67; since 1.295).
                if (each.returns and e.loop_exit[0] != none) {
                    const next = try e.fresh();
                    try e.breakOnFlag(instance, none, e.loop_exit[1], next);
                    try e.put(&e.body, .label, &.{next});
                }
            },
            // A return left here is one in a case of a switch in a loop,
            // which no lowering of the function's tree reaches:
            // nir_lower_returns makes it a break there (lower_returns_in_
            // block, nir_lower_returns.c:216-223; since 1.295). A
            // switch's cases are emitted where `emitCode` meets the
            // switch.
            .ret => {
                if (e.loop_exit[0] == none) return Error.Branches;
                try e.loopReturn(instance, none, e.loop_exit[1]);
            },
            .cases => return Error.Branches,
            .jump => try e.put(&e.body, .branch, &.{e.jumpTarget(instance, each.value)}),
            // The continue flag set, where a selection loads it (since
            // 1.297).
            .store_continue => if (each.owner.?.loaded) {
                try e.put(&e.body, .store, &.{ each.owner.?.flag_variable, try e.boolConstant(true) });
            },
            .store_result => if (instance.tmp != 0) {
                try e.put(&e.body, .store, &.{ instance.tmp, instance.map(e.m, each.value) });
            } else {
                instance.result = instance.map(e.m, each.value);
            },
            .store_flag => if (instance.flag != 0) {
                try e.put(&e.body, .store, &.{ instance.flag, try e.boolConstant(each.value != 0) });
            },
            .kill => try e.put(&e.body, .kill, &.{}),
            // The variables of the cases a case falls into, each a local
            // bool of vtn's, cleared (vtn_structured_cfg.c:1698-1714).
            .fall_clear => for (each.sw.?.cases) |*c| {
                if (!c.fall) continue;
                c.variable = try e.fresh();
                try e.put(&instance.own, .variable, &.{ try e.pointerTo(try e.boolType()), c.variable, function_class });
                try e.put(&e.body, .store, &.{ c.variable, try e.boolConstant(false) });
            },
            // The fall into the next case, its variable set (:1202-1218).
            .store_fall => {
                const variable = each.sw.?.cases[each.case].variable;
                if (variable == 0) return Error.Refused;
                try e.put(&e.body, .store, &.{ variable, try e.boolConstant(true) });
            },
        };
    }

    fn emitBranch(e: *Emit, instance: *Instance, made: *const Node) Error!void {
        if (made.sw) |sw| return e.emitCase(instance, made, sw);
        if (made.mergeless and plainJump(made.yes.items) and plainJump(made.no.items)) return e.emitMergeless(instance, made);
        const condition = if (made.condition == continue_condition) loaded: {
            const variable = made.owner.?.flag_variable;
            if (variable == 0) return Error.Refused;
            const id = try e.fresh();
            try e.put(&e.body, .load, &.{ try e.boolType(), id, variable });
            break :loaded id;
        } else if (made.condition == flag_condition) loaded: {
            if (e.m.bool_type == 0 or instance.flag == 0) return Error.Refused;
            const id = try e.fresh();
            try e.put(&e.body, .load, &.{ e.m.bool_type, id, instance.flag });
            break :loaded id;
        } else instance.map(e.m, made.condition);
        return e.emitIf(instance, made, condition);
    }

    /// The label a jump of a loop goes to.
    fn jumpTarget(e: *const Emit, instance: *const Instance, label: u32) u32 {
        return if (label == e.loop_exit[0]) e.loop_exit[1] else instance.map(e.m, label);
    }

    /// An OpBranchConditional with no merge instruction, as it was: each
    /// way a jump of a loop or the block made after it (since 1.297).
    fn emitMergeless(e: *Emit, instance: *const Instance, made: *const Node) Error!void {
        const next = try e.fresh();
        const yes = if (made.yes.items.len != 0) e.jumpTarget(instance, made.yes.items[0].value) else next;
        const no = if (made.no.items.len != 0) e.jumpTarget(instance, made.no.items[0].value) else next;
        try e.put(&e.body, .branch_conditional, &.{ instance.map(e.m, made.condition), yes, no });
        if (made.yes.items.len == 0 or made.no.items.len == 0) try e.put(&e.body, .label, &.{next});
    }

    /// A loop read into its tree (since 1.297): its header's block as it
    /// is, then its body's nodes, the continue flag cleared at their top
    /// where a selection loads it (nir_simplify_loop, nir_lower_continue_
    /// constructs.c:250-270), then its continue construct as it is.
    fn emitTree(e: *Emit, instance: *Instance, made: *Node) Error!void {
        try e.put(&e.body, .branch, &.{instance.map(e.m, e.m.words[made.from + 1])});
        try e.emitCode(instance, made.from, made.body_at, none, .{});
        try e.put(&e.body, .label, &.{instance.map(e.m, e.m.words[made.body_at + 1])});
        if (made.loaded) {
            made.flag_variable = try e.fresh();
            try e.put(&instance.own, .variable, &.{ try e.pointerTo(try e.boolType()), made.flag_variable, function_class });
            try e.put(&e.body, .store, &.{ made.flag_variable, try e.boolConstant(false) });
        }
        try e.emitList(instance, made.body.items);
        if (made.body_through) try e.put(&e.body, .branch, &.{instance.map(e.m, made.continue_label)});
        try e.emitCode(instance, made.continue_at, made.continue_end, none, .{});
        try e.put(&e.body, .label, &.{instance.map(e.m, made.value)});
    }

    /// A case construct's if (vtn_structured_cfg.c:1716-1735). One both of
    /// whose arms are empty nir_opt_dead_cf takes away (dead_cf_block,
    /// node_is_dead; nir_opt_dead_cf.c:274-300, :172-272), and the
    /// default's alone, whose condition is true, it takes the arm of in
    /// place of the if (opt_constant_if, :72-112).
    fn emitCase(e: *Emit, instance: *Instance, made: *const Node, sw: *Switch) Error!void {
        if (silent(instance, made.yes.items) and silent(instance, made.no.items)) return;
        const condition = try e.caseCondition(instance, sw, made.case) orelse return e.emitList(instance, made.yes.items);
        return e.emitIf(instance, made, condition);
    }

    /// vtn_switch_case_condition (vtn_structured_cfg.c:1427-1455): the
    /// OR of the selector's comparisons with the case's values, or for the
    /// default the NOT of the OR of every other case's, the OR of a false
    /// and one taken away as (('ior', a, 0), a) does (nir_opt_algebraic.py:
    /// 1729); ORed with its variable, where a case falls into it
    /// (:1723-1727). Null where it is always true: the default, of no
    /// other case and none falling into it.
    fn caseCondition(e: *Emit, instance: *const Instance, sw: *Switch, index: usize) Error!?u32 {
        const bool_type = try e.boolType();
        const selector = instance.map(e.m, sw.selector);
        const c = &sw.cases[index];
        var condition: ?u32 = null;
        if (c.default) {
            for (sw.cases) |other| {
                if (other.default) continue;
                const each = try e.valuesCondition(bool_type, selector, other.values.items);
                condition = if (condition) |a| try e.logical(.logical_or, bool_type, a, each) else each;
            }
            if (condition) |a| {
                const not = try e.fresh();
                try e.put(&e.body, .logical_not, &.{ bool_type, not, a });
                condition = not;
            }
        } else condition = try e.valuesCondition(bool_type, selector, c.values.items);
        if (c.fall) {
            if (c.variable == 0) return Error.Refused;
            const loaded = try e.fresh();
            try e.put(&e.body, .load, &.{ bool_type, loaded, c.variable });
            condition = if (condition) |a| try e.logical(.logical_or, bool_type, a, loaded) else loaded;
        }
        return condition;
    }

    /// nir_ieq_imm of the selector and each value, ORed.
    fn valuesCondition(e: *Emit, bool_type: u32, selector: u32, values: []const u32) Error!u32 {
        var condition: ?u32 = null;
        for (values) |value| {
            const equal = try e.fresh();
            try e.put(&e.body, .i_equal, &.{ bool_type, equal, selector, try e.intConstant(value) });
            condition = if (condition) |a| try e.logical(.logical_or, bool_type, a, equal) else equal;
        }
        return condition orelse Error.Refused;
    }

    fn logical(e: *Emit, op: spirv.Op, bool_type: u32, a: u32, b: u32) Error!u32 {
        const made = try e.fresh();
        try e.put(&e.body, op, &.{ bool_type, made, a, b });
        return made;
    }

    fn emitIf(e: *Emit, instance: *Instance, made: *const Node, condition: u32) Error!void {
        if (e.nesting == most_nesting) return Error.Branches;
        e.nesting += 1;
        defer e.nesting -= 1;
        const merge = try e.fresh();
        const yes = if (!silent(instance, made.yes.items)) try e.fresh() else merge;
        const no = if (!silent(instance, made.no.items)) try e.fresh() else merge;
        try e.put(&e.body, .selection_merge, &.{ merge, made.control });
        try e.put(&e.body, .branch_conditional, &.{ condition, yes, no });
        for ([2]*const List{ &made.yes, &made.no }, [2]u32{ yes, no }) |arm, label| {
            if (label == merge) continue;
            try e.put(&e.body, .label, &.{label});
            try e.emitList(instance, arm.items);
            const last = arm.items[arm.items.len - 1].kind;
            if (last != .kill and last != .jump and last != .ret) try e.put(&e.body, .branch, &.{merge});
        }
        try e.put(&e.body, .label, &.{merge});
    }

    /// An arm of nothing, or of stores into a return flag no one loads:
    /// NIR's if has an empty list there, which SPIR-V's selection has as
    /// no block, its way the merge block's. One of an unloaded continue
    /// flag's store alone is a block of nothing, which NIR's passes make
    /// the same if.
    fn silent(instance: *const Instance, list: []const *Node) bool {
        for (list) |each| {
            if (each.kind != .store_flag or instance.flag != 0) return false;
        }
        return true;
    }

    /// The function's code: the flag cleared and its variables'
    /// initializers stored at its top, ahead of its tree. Its phis'
    /// variables are its own.
    fn emitFunction(e: *Emit, instance: *Instance) Error!void {
        const f = instance.function;
        instance.phis = try e.m.allocator.alloc(u32, f.phis.items.len);
        for (f.phis.items, instance.phis) |phi, *variable| {
            variable.* = try e.fresh();
            try e.put(&instance.own, .variable, &.{ try e.pointerTo(e.m.type_of[phi]), variable.*, function_class });
        }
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

/// The `cases` node of a loop's switch whose OpSelectionMerge is at the
/// word `at`.
fn switchAt(switches: []const *Node, at: u32) ?*const Node {
    for (switches) |each| if (each.from == at) return each;
    return null;
}

fn isParam(f: *const Function, id: u32) bool {
    return std.mem.indexOfScalar(u32, f.params.items, id) != null;
}

fn emitModule(m: *Module, most_ids: u32) Error![]const u32 {
    var e = Emit{ .m = m, .most_ids = most_ids, .next = m.bound };
    const entry = &m.functions.items[m.entry];
    if (entry.params.items.len != 0) return Error.Refused;
    if (entry.state == .unread) try lower(m, entry);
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
    // The declarations, but each Private variable, which goes into the
    // entry point, and each pointer of that class made one of Function
    // (nir_lower_global_vars_to_local, v3dv_pipeline.c:408; since 1.279).
    var at = m.types_at;
    while (at < m.preamble_end) {
        const each = m.at(at);
        at += @intCast(each.words.len);
        switch (each.op) {
            .variable => if (each.words.len >= 4 and each.words[3] == private_class) continue,
            .type_pointer => if (each.words.len == 4 and each.words[2] == private_class) {
                try out.appendSlice(m.allocator, &.{ each.words[0], each.words[1], function_class, each.words[3] });
                continue;
            },
            else => {},
        }
        try out.appendSlice(m.allocator, each.words);
    }
    try out.appendSlice(m.allocator, e.types.items);
    // The entry point: its OpFunction and first OpLabel, the Private
    // variables, whose initializers nir_lower_variable_initializers
    // stores ahead of its own (vk_nir.c:319, before_impl), its own
    // variables, then those of its calls, then its code.
    try out.appendSlice(m.allocator, words[entry.at .. entry.label_at + 2]);
    for (m.privates.items) |private| {
        const each = m.at(private);
        try out.appendSlice(m.allocator, &.{ each.words[0], each.words[1], each.words[2], function_class });
        try out.appendSlice(m.allocator, each.words[4..]);
    }
    try out.appendSlice(m.allocator, words[entry.label_at + 2 .. entry.body_at]);
    try out.appendSlice(m.allocator, main.own.items);
    try out.appendSlice(m.allocator, main.inlined.items);
    try out.appendSlice(m.allocator, e.body.items);
    try out.append(m.allocator, (@as(u32, 1) << 16) | @intFromEnum(spirv.Op.function_end));
    out.items[3] = e.next;
    return out.items;
}
