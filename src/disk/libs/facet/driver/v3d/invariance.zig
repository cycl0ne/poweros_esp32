// SPDX-License-Identifier: MIT
//! nir_propagate_invariant (nir_propagate_invariant.c), which
//! vk_spirv_to_nir runs once a module is read, its calls inlined and its
//! blocks split (vk_nir.c:347, `invariant_prim` false), held on the words
//! once `functions` has inlined them and before the walk reads them
//! (since facet 1.289). The pass is the Vulkan runtime's, every driver's,
//! and this knows the format alone, as `functions` does (*facet-wide*).
//!
//! What a variable decorated Invariant is stored from is invariant, and
//! so is what an invariant value is made of, back to where it starts:
//! each ALU instruction among it is made nir_fp_exact (:154-162), and the
//! walk gives the steps it builds of one that, as it gives a NoContraction
//! one's. The pass runs on the NIR vtn has just built, before
//! nir_lower_vars_to_ssa, so it is held here in vtn's terms:
//!
//! - **Values.** vtn holds a value as a tree of defs (vtn_ssa_value): a
//!   scalar or a vector one, a matrix one a column, an array or a struct
//!   its elements' in order. Each def is a leaf here, a bit of `own`, as
//!   NIR's set holds each def (:33-50). A value vtn makes of another's
//!   defs with no instruction is that value: OpCopyObject's
//!   (spirv_to_nir.c:4774), and a transpose of a transpose, which
//!   vtn_ssa_transpose answers with what it remembers (:4486-4489).
//! - **Variables.** A load of an invariant value makes its variable
//!   invariant (nir_propagate_invariant.c:179-184), and a store into an
//!   invariant variable makes what it stores so (:186-189): the variable
//!   whole, every store into it anywhere, NIR's variables being variables
//!   still. An OpPhi is vtn's variable that each block it names stores
//!   to (vtn_cfg.c:539-596), so each value it names. An input's or an
//!   output's block is a variable a member (nir_split_per_member_structs,
//!   vk_nir.c:325), whose data is the member's
//!   (nir_split_per_member_structs.c:94): Invariant of the variable is
//!   each member's, and a member's Invariant its own (var_decoration_cb,
//!   vtn_variables.c:1749-1758, of the block's type, :2352-2354).
//! - **Pointers.** A load's deref is among its sources, and so the
//!   indexes of its chain (:213-218, :164-168); a store's is not
//!   (:186-189). But a store into a float of a vector, of anything but a
//!   buffer or shared memory, is vtn's load of the vector, its
//!   vector_insert and a store (vtn_local_store, vtn_variables.c:644-669,
//!   :733-748), so the chain's indexes and the float's are made
//!   invariant by it.
//! - **Images and buffers** are held by NIR's variable modes
//!   (`var_invariant`, :262-272): an invariant image read makes every
//!   image store's value invariant (:196-226), a texel buffer's those of
//!   texel buffers. A storage buffer, Restrict in every memory model but
//!   OpenCL's (vtn_variables.c:2454-2458), is held as a variable.
//! - **Matrices** are vtn's products, a column at a time
//!   (matrix_multiply, mat_times_scalar, vtn_alu.c:45-114): a product's
//!   column reads every column of the first and the one of the second. A
//!   transpose remembers what it transposes (vtn_ssa_transpose), and a
//!   product of a transpose by a scalar is the transpose of the original
//!   times it (vtn_alu.c:216-223), of two transposes the transpose of the
//!   originals' product the other way round (:69-77): that product,
//!   which no id names, is `inner` of the one that does.
//!
//! The rounds go over the instructions last to first until one changes
//! nothing (:274-292).
const std = @import("std");
const sdk = @import("sdk");
const spirv = sdk.facet.spirv;

pub const Error = std.mem.Allocator.Error;

/// What the pass found, by id.
pub const Invariance = struct {
    /// The leaves of each value found invariant, a bit each: a scalar's
    /// or a vector's the first, a matrix's a column each, an array's or
    /// a struct's its elements' in order.
    own: []const u32 = &.{},
    /// Of a matrix vtn holds as the transpose of a product no id names,
    /// that product's columns found invariant.
    inner: []const u8 = &.{},

    /// Whether any leaf of `id` is invariant.
    pub fn any(found: *const Invariance, id: u32) bool {
        return id < found.own.len and found.own[id] != 0;
    }

    /// The columns of matrix `id` found invariant, a bit each.
    pub fn columns(found: *const Invariance, id: u32) u8 {
        if (id >= found.own.len) return 0;
        return @truncate(found.own[id]);
    }

    /// The columns found invariant of the product `id` is the transpose
    /// of, where no id names that product.
    pub fn innerColumns(found: *const Invariance, id: u32) u8 {
        if (id >= found.inner.len) return 0;
        return found.inner[id];
    }
};

const none: u32 = std.math.maxInt(u32);
/// A value no id names: `inner` of the id.
const inner_bit: u32 = 1 << 31;
/// More leaves than a mask holds, or as many as a specialization says.
const wide: u8 = 33;
/// The access chain's indexes a pointer goes through, at most.
const most_chain = 16;

/// nir_propagate_invariant.c's var_flags (:27-31).
const all_invariant: u8 = 1 << 0;
const all_alias_invariant: u8 = 1 << 1;
const any_invariant: u8 = 1 << 2;

const Shape = enum(u8) { other, scalar, vector, matrix, array, @"struct", pointer, image, sampler, sampled_image };

const input_class: u32 = 1;
const uniform_class: u32 = 2;
const output_class: u32 = 3;

const Module = struct {
    words: []const u32,
    bound: u32,
    /// Of a type: its shape, and two of its operands. A vector: its
    /// floats. A matrix: its column's type, its columns. An array: its
    /// element's type, its length or `none`. A struct: where its
    /// instruction is, its members. A pointer: what it points at, its
    /// storage class. An image: its Dim, its Sampled. A sampled image:
    /// its image's type.
    shape: []Shape,
    first: []u32,
    second: []u32,
    leaves: []u8,
    /// An OpConstant's word.
    constant: []u32,
    /// The type of each id that has one.
    type_of: []u32,
    /// Where the instruction is that makes an id of a function, or a
    /// variable.
    at: []u32,
    block: []bool,
    buffer_block: []bool,
    member_invariant: []u32,
    decorated: []bool,
    /// The value an id is: itself, another id's, or one with `inner_bit`.
    alias: []u32,
    /// Of an id's own value, the value it is the transpose of.
    transposed: []u32,
    /// Of an id with an `inner` value, how many columns that value has.
    inner_count: []u8,
    own: []u32,
    inner: []u8,
    /// A variable's: whole, or of a block each member, found invariant
    /// or decorated so (`invariants`, :307; `var->data.invariant`).
    held: []u32,
    image_flags: u8 = 0,
    buffer_flags: u8 = 0,
    /// Where each instruction of the functions is, in order.
    body: std.ArrayList(u32) = .empty,
    changed: bool = false,
};

/// `words` once `functions` has inlined their calls: what each value is
/// found, or null where nothing in them is invariant.
pub fn propagated(words: []const u32, allocator: std.mem.Allocator, most_ids: u32) Error!?Invariance {
    if (words.len < spirv.header_words or words[0] != spirv.MAGIC) return null;
    const bound = words[3];
    if (bound == 0 or bound > most_ids) return null;
    var m = Module{
        .words = words,
        .bound = bound,
        .shape = try allocator.alloc(Shape, bound),
        .first = try allocator.alloc(u32, bound),
        .second = try allocator.alloc(u32, bound),
        .leaves = try allocator.alloc(u8, bound),
        .constant = try allocator.alloc(u32, bound),
        .type_of = try allocator.alloc(u32, bound),
        .at = try allocator.alloc(u32, bound),
        .block = try allocator.alloc(bool, bound),
        .buffer_block = try allocator.alloc(bool, bound),
        .member_invariant = try allocator.alloc(u32, bound),
        .decorated = try allocator.alloc(bool, bound),
        .alias = try allocator.alloc(u32, bound),
        .transposed = try allocator.alloc(u32, bound),
        .inner_count = try allocator.alloc(u8, bound),
        .own = try allocator.alloc(u32, bound),
        .inner = try allocator.alloc(u8, bound),
        .held = try allocator.alloc(u32, bound),
    };
    @memset(m.shape, .other);
    @memset(m.first, none);
    @memset(m.second, none);
    @memset(m.leaves, 1);
    @memset(m.constant, none);
    @memset(m.type_of, none);
    @memset(m.at, none);
    @memset(m.block, false);
    @memset(m.buffer_block, false);
    @memset(m.member_invariant, 0);
    @memset(m.decorated, false);
    for (m.alias, 0..) |*each, id| each.* = @intCast(id);
    @memset(m.transposed, none);
    @memset(m.inner_count, 0);
    @memset(m.own, 0);
    @memset(m.inner, 0);
    @memset(m.held, 0);
    read(&m, allocator) catch |err| switch (err) {
        error.Malformed => return null,
        else => |other| return other,
    };
    if (!seeded(&m)) return null;
    aliases(&m);
    while (true) {
        m.changed = false;
        var k = m.body.items.len;
        while (k > 0) {
            k -= 1;
            rule(&m, m.body.items[k]);
        }
        if (!m.changed) break;
    }
    return .{ .own = m.own, .inner = m.inner };
}

fn read(m: *Module, allocator: std.mem.Allocator) (Error || error{Malformed})!void {
    var reader = spirv.Reader.of(m.words);
    var in_function = false;
    while (try reader.next()) |instruction| {
        const ops = instruction.operands();
        const where: u32 = @intCast(instruction.words.ptr - m.words.ptr);
        switch (instruction.op) {
            .decorate => if (ops.len >= 2 and ops[0] < m.bound) switch (ops[1]) {
                @intFromEnum(spirv.Decoration.invariant) => m.decorated[ops[0]] = true,
                @intFromEnum(spirv.Decoration.block) => m.block[ops[0]] = true,
                @intFromEnum(spirv.Decoration.buffer_block) => m.buffer_block[ops[0]] = true,
                else => {},
            },
            .member_decorate => if (ops.len >= 3 and ops[0] < m.bound and ops[1] < 32 and ops[2] == @intFromEnum(spirv.Decoration.invariant)) {
                m.member_invariant[ops[0]] |= @as(u32, 1) << @intCast(ops[1]);
            },
            // A group's decorations are its targets' (vtn_handle_decoration,
            // spirv_to_nir.c), and come before the group is applied.
            .group_decorate => if (ops.len >= 1 and ops[0] < m.bound) {
                const group = ops[0];
                for (ops[1..]) |target| if (target < m.bound) {
                    if (m.decorated[group]) m.decorated[target] = true;
                    if (m.block[group]) m.block[target] = true;
                    if (m.buffer_block[group]) m.buffer_block[target] = true;
                };
            },
            .group_member_decorate => if (ops.len >= 1 and ops[0] < m.bound and m.decorated[ops[0]]) {
                var k: usize = 1;
                while (k + 1 < ops.len) : (k += 2) {
                    if (ops[k] < m.bound and ops[k + 1] < 32) m.member_invariant[ops[k]] |= @as(u32, 1) << @intCast(ops[k + 1]);
                }
            },
            .type_bool, .type_int, .type_float => if (ops.len >= 1 and ops[0] < m.bound) {
                m.shape[ops[0]] = .scalar;
            },
            .type_vector => if (ops.len >= 3 and ops[0] < m.bound) {
                m.shape[ops[0]] = .vector;
                m.first[ops[0]] = ops[2];
            },
            .type_matrix => if (ops.len >= 3 and ops[0] < m.bound) {
                m.shape[ops[0]] = .matrix;
                m.first[ops[0]] = ops[1];
                m.second[ops[0]] = ops[2];
                m.leaves[ops[0]] = if (ops[2] <= 32) @intCast(ops[2]) else wide;
            },
            .type_array, .type_runtime_array => if (ops.len >= 2 and ops[0] < m.bound and ops[1] < m.bound) {
                const length = if (instruction.op == .type_array and ops.len >= 3 and ops[2] < m.bound) m.constant[ops[2]] else none;
                m.shape[ops[0]] = .array;
                m.first[ops[0]] = ops[1];
                m.second[ops[0]] = length;
                m.leaves[ops[0]] = if (length == none or m.leaves[ops[1]] == wide or @as(u64, length) * m.leaves[ops[1]] > 32) wide else @intCast(length * m.leaves[ops[1]]);
            },
            .type_struct => if (ops.len >= 1 and ops[0] < m.bound) {
                m.shape[ops[0]] = .@"struct";
                m.first[ops[0]] = where;
                m.second[ops[0]] = @intCast(ops.len - 1);
                var sum: u32 = 0;
                for (ops[1..]) |member| {
                    if (member >= m.bound or m.leaves[member] == wide) {
                        sum = wide;
                        break;
                    }
                    sum += m.leaves[member];
                }
                m.leaves[ops[0]] = if (sum > 32) wide else @intCast(sum);
            },
            .type_pointer => if (ops.len >= 3 and ops[0] < m.bound) {
                m.shape[ops[0]] = .pointer;
                m.first[ops[0]] = ops[2];
                m.second[ops[0]] = ops[1];
            },
            .type_image => if (ops.len >= 7 and ops[0] < m.bound) {
                m.shape[ops[0]] = .image;
                m.first[ops[0]] = ops[2];
                m.second[ops[0]] = ops[6];
            },
            .type_sampler => if (ops.len >= 1 and ops[0] < m.bound) {
                m.shape[ops[0]] = .sampler;
            },
            .type_sampled_image => if (ops.len >= 2 and ops[0] < m.bound) {
                m.shape[ops[0]] = .sampled_image;
                m.first[ops[0]] = ops[1];
            },
            .constant => if (ops.len >= 3 and ops[1] < m.bound) {
                m.type_of[ops[1]] = ops[0];
                m.constant[ops[1]] = ops[2];
            },
            .variable => if (ops.len >= 3 and ops[1] < m.bound) {
                m.type_of[ops[1]] = ops[0];
                m.at[ops[1]] = where;
                if (in_function) try m.body.append(allocator, where);
            },
            .function => in_function = true,
            .function_end => in_function = false,
            else => {
                if (yields(instruction.op) and ops.len >= 2 and ops[1] < m.bound) {
                    m.type_of[ops[1]] = ops[0];
                    if (in_function) m.at[ops[1]] = where;
                }
                if (in_function) try m.body.append(allocator, where);
            },
        }
    }
}

/// Whether an instruction the walk takes answers a type and an id.
fn yields(op: spirv.Op) bool {
    return switch (op) {
        .store, .atomic_store, .image_write, .label, .branch, .branch_conditional, .selection_merge, .loop_merge => false,
        .kill, .returns, .return_value, .@"unreachable", .control_barrier, .memory_barrier, .switch_on, .copy_memory => false,
        .decorate, .member_decorate, .decoration_group, .group_decorate, .group_member_decorate, .name, .member_name => false,
        .capability, .extension, .ext_inst_import, .memory_model, .entry_point, .execution_mode, .source, .source_continued, .source_extension, .string => false,
        .type_void, .type_bool, .type_int, .type_float, .type_vector, .type_matrix, .type_image, .type_sampler, .type_sampled_image => false,
        .type_array, .type_runtime_array, .type_struct, .type_pointer, .type_function => false,
        else => true,
    };
}

/// A variable's class and what it points at.
fn classOf(m: *const Module, variable: u32) u32 {
    const pointer = m.type_of[variable];
    if (pointer >= m.bound or m.shape[pointer] != .pointer) return none;
    return m.second[pointer];
}

fn pointeeOf(m: *const Module, variable: u32) u32 {
    const pointer = m.type_of[variable];
    if (pointer >= m.bound or m.shape[pointer] != .pointer) return none;
    return m.first[pointer];
}

/// Whether `variable` is an input's or an output's block, which
/// nir_split_per_member_structs makes a variable a member.
fn split(m: *const Module, variable: u32) bool {
    const class = classOf(m, variable);
    if (class != input_class and class != output_class) return false;
    const pointee = pointeeOf(m, variable);
    return pointee < m.bound and m.shape[pointee] == .@"struct" and m.block[pointee] and m.second[pointee] <= 32;
}

/// Whether `variable` is one of a mode vtn reads and writes directly, not
/// through vtn_local_load and vtn_local_store (vtn_mode_is_cross_invocation,
/// vtn_variables.c:733-748): a storage buffer, which a module of SPIR-V
/// 1.0 declares Uniform and its block BufferBlock. Shared memory is
/// another, but no compute program has an invariant output, and so no
/// Invariant (*facet-wide*: SPIR-V 1.3's StorageBuffer class is left
/// out, which this device's profile refuses).
fn crossInvocation(m: *const Module, variable: u32) bool {
    const pointee = pointeeOf(m, variable);
    return classOf(m, variable) == uniform_class and pointee < m.bound and m.buffer_block[pointee];
}

/// Each variable's Invariant, as propagate_invariant_impl starts
/// (:266-272), and whether any variable is invariant at all. Vulkan has
/// Invariant of an input's or an output's variable alone
/// (VUID-StandaloneSpirv-Invariant-04677), so no image's or buffer's
/// mode starts invariant.
fn seeded(m: *Module) bool {
    var any = false;
    for (0..m.bound) |id| {
        if (m.type_of[id] == none or m.at[id] == none) continue;
        if (m.words[m.at[id]] & 0xFFFF != @intFromEnum(spirv.Op.variable)) continue;
        const pointee = pointeeOf(m, @intCast(id));
        if (split(m, @intCast(id))) {
            if (m.decorated[id]) m.held[id] |= mask(m.second[pointee]);
            m.held[id] |= m.member_invariant[pointee] & mask(m.second[pointee]);
        } else if (m.decorated[id]) m.held[id] |= 1;
        if (m.held[id] != 0) any = true;
    }
    return any;
}

/// vtn's values made of others' with no instruction, and the transposes
/// it remembers, first to last.
fn aliases(m: *Module) void {
    for (m.body.items) |where| {
        const ops = m.words[where + 1 .. where + (m.words[where] >> 16)];
        switch (opAt(m, where)) {
            .copy_object => if (ops.len >= 3 and ops[2] < m.bound) {
                m.alias[ops[1]] = m.alias[ops[2]];
            },
            .transpose => if (ops.len >= 3 and ops[2] < m.bound) {
                const of = m.alias[ops[2]];
                const remembered = transposeOf(m, of);
                if (remembered != none) m.alias[ops[1]] = remembered else m.transposed[ops[1]] = of;
            },
            .matrix_times_scalar => if (ops.len >= 4 and ops[2] < m.bound) {
                const of = transposeOf(m, m.alias[ops[2]]);
                if (of != none) {
                    m.transposed[ops[1]] = ops[1] | inner_bit;
                    m.inner_count[ops[1]] = countOf(m, of);
                }
            },
            .matrix_times_matrix => if (ops.len >= 4 and ops[2] < m.bound and ops[3] < m.bound) {
                const left = transposeOf(m, m.alias[ops[2]]);
                const right = transposeOf(m, m.alias[ops[3]]);
                if (left != none and right != none) {
                    m.transposed[ops[1]] = ops[1] | inner_bit;
                    m.inner_count[ops[1]] = countOf(m, left);
                }
            },
            else => {},
        }
    }
}

fn opAt(m: *const Module, where: u32) spirv.Op {
    return @enumFromInt(@as(u16, @truncate(m.words[where])));
}

/// What value `value` is the transpose of, or `none`: a value no id
/// names remembers none.
fn transposeOf(m: *const Module, value: u32) u32 {
    if (value & inner_bit != 0) return none;
    return m.transposed[value];
}

/// How many leaves a value has.
fn countOf(m: *const Module, value: u32) u8 {
    if (value & inner_bit != 0) return m.inner_count[value & ~inner_bit];
    return leavesOf(m, value);
}

fn leavesOf(m: *const Module, id: u32) u8 {
    const type_id = m.type_of[id];
    if (type_id >= m.bound) return 1;
    return m.leaves[type_id];
}

fn mask(count: u32) u32 {
    if (count >= 32) return std.math.maxInt(u32);
    return (@as(u32, 1) << @intCast(count)) - 1;
}

fn bit(k: u32) u32 {
    return if (k < 32) @as(u32, 1) << @intCast(k) else 0;
}

/// The leaves `bits` of the value `value` invariant: add_src of each def
/// (:34-37).
fn markValue(m: *Module, value: u32, bits: u32) void {
    if (bits == 0) return;
    const id = value & ~inner_bit;
    if (id >= m.bound) return;
    if (value & inner_bit != 0) {
        const kept = @as(u8, @truncate(bits & mask(m.inner_count[id])));
        if (m.inner[id] | kept != m.inner[id]) {
            m.inner[id] |= kept;
            m.changed = true;
        }
        return;
    }
    // A constant, an OpUndef or a variable's pointer: no instruction of
    // a function makes it, and nothing here is made invariant by it.
    if (m.at[id] == none) return;
    const kept = bits & mask(leavesOf(m, id));
    if (m.own[id] | kept != m.own[id]) {
        m.own[id] |= kept;
        m.changed = true;
    }
}

/// The leaves `bits` of the id `id`, whatever value it is.
fn mark(m: *Module, id: u32, bits: u32) void {
    if (id >= m.bound) return;
    markValue(m, m.alias[id], bits);
}

/// Every leaf of `id`.
fn markAll(m: *Module, id: u32) void {
    if (id >= m.bound) return;
    markValue(m, m.alias[id], mask(countOf(m, m.alias[id])));
}

/// The leaves of `id` found invariant where `id` is its own value, and
/// none where it is another's, which is where they are held.
fn ownOf(m: *const Module, id: u32) u32 {
    if (id >= m.bound or m.alias[id] != id) return 0;
    return m.own[id];
}

fn hold(m: *Module, variable: u32, bits: u32) void {
    if (m.held[variable] | bits != m.held[variable]) {
        m.held[variable] |= bits;
        m.changed = true;
    }
}

fn setFlags(flags: *u8, changed: *bool, bits: u8) void {
    if (flags.* | bits != flags.*) {
        flags.* |= bits;
        changed.* = true;
    }
}

/// A pointer back to its variable: the indexes of each access chain on
/// the way, first to last, and whether the last goes into a vector.
const Chain = struct {
    variable: u32,
    indexes: [most_chain]u32 = undefined,
    count: usize = 0,
    component: bool = false,
};

fn chainOf(m: *const Module, pointer: u32) ?Chain {
    var reversed: [most_chain]u32 = undefined;
    var count: usize = 0;
    var at = pointer;
    while (true) {
        if (at >= m.bound or m.at[at] == none) return null;
        const where = m.at[at];
        const ops = m.words[where + 1 .. where + (m.words[where] >> 16)];
        switch (opAt(m, where)) {
            .variable => break,
            .copy_object => at = if (ops.len >= 3) ops[2] else return null,
            .access_chain, .in_bounds_access_chain => {
                if (ops.len < 3) return null;
                var k = ops.len;
                while (k > 3) {
                    k -= 1;
                    if (count == most_chain) return null;
                    reversed[count] = ops[k];
                    count += 1;
                }
                at = ops[2];
            },
            else => return null,
        }
    }
    var chain = Chain{ .variable = at, .count = count };
    for (0..count) |k| chain.indexes[k] = reversed[count - 1 - k];
    // Whether the last index goes into a vector: its pointee's type
    // walked down the indexes.
    var type_id = pointeeOf(m, at);
    for (chain.indexes[0..count], 0..) |index, k| {
        if (type_id >= m.bound) return chain;
        switch (m.shape[type_id]) {
            .vector => {
                chain.component = k == count - 1;
                return chain;
            },
            .matrix, .array => type_id = m.first[type_id],
            .@"struct" => {
                const member = if (index < m.bound) m.constant[index] else none;
                if (member >= m.second[type_id]) return chain;
                type_id = m.words[m.first[type_id] + 2 + member];
            },
            else => return chain,
        }
    }
    return chain;
}

fn markIndexes(m: *Module, chain: *const Chain) void {
    for (chain.indexes[0..chain.count]) |index| markAll(m, index);
}

/// The member of a split block a chain goes into, or `none` for the
/// whole block.
fn memberOf(m: *const Module, chain: *const Chain) u32 {
    if (chain.count == 0) return none;
    const index = chain.indexes[0];
    if (index >= m.bound) return none;
    return m.constant[index];
}

/// Where member `member` of struct `type_id` starts among its leaves, and
/// how many it has, or null.
const Place = struct { start: u32, count: u32, into_vector: bool };

fn memberPlace(m: *const Module, type_id: u32, member: u32) ?Place {
    if (type_id >= m.bound or m.shape[type_id] != .@"struct" or member >= m.second[type_id]) return null;
    var start: u32 = 0;
    for (0..member) |j| {
        const each = m.words[m.first[type_id] + 2 + j];
        if (each >= m.bound or m.leaves[each] == wide) return null;
        start += m.leaves[each];
    }
    const own_type = m.words[m.first[type_id] + 2 + member];
    if (own_type >= m.bound or m.leaves[own_type] == wide or start + m.leaves[own_type] > 32) return null;
    return .{ .start = start, .count = m.leaves[own_type], .into_vector = false };
}

/// Where the part `indexes` of a value of `type_id` names is among its
/// leaves, as vtn_composite_extract and vtn_composite_insert walk its
/// `elems` (spirv_to_nir.c:4612-4686): a float of a vector is in that
/// vector's leaf.
fn placeOf(m: *const Module, type_id: u32, indexes: []const u32) ?Place {
    var at = type_id;
    var start: u32 = 0;
    for (indexes, 0..) |index, k| {
        if (at >= m.bound) return null;
        switch (m.shape[at]) {
            .vector => return if (k == indexes.len - 1) .{ .start = start, .count = 1, .into_vector = true } else null,
            .matrix => {
                if (index >= m.second[at]) return null;
                start += index;
                at = m.first[at];
            },
            .array => {
                const element = m.first[at];
                if (element >= m.bound or m.leaves[element] == wide) return null;
                start += index * m.leaves[element];
                at = element;
            },
            .@"struct" => {
                const place = memberPlace(m, at, index) orelse return null;
                start += place.start;
                at = m.words[m.first[at] + 2 + index];
            },
            else => return null,
        }
    }
    if (at >= m.bound or m.leaves[at] == wide or start + m.leaves[at] > 32) return null;
    return .{ .start = start, .count = m.leaves[at], .into_vector = false };
}

/// The Dim of the image `id` is of, or of the image `pointer` points at.
fn dimOf(m: *const Module, type_id: u32) u32 {
    if (type_id >= m.bound) return none;
    return switch (m.shape[type_id]) {
        .image => m.first[type_id],
        .sampled_image => dimOf(m, m.first[type_id]),
        .pointer => dimOf(m, m.first[type_id]),
        else => none,
    };
}

const dim_buffer: u32 = @intFromEnum(spirv.Dim.buffer);
const dim_subpass: u32 = @intFromEnum(spirv.Dim.subpass_data);

/// An image read whose value is invariant: every image store's value
/// invariant after it, a texel buffer's every texel buffer store's
/// (:217-227).
fn imageRead(m: *Module, dim: u32) void {
    if (dim == dim_buffer) setFlags(&m.buffer_flags, &m.changed, any_invariant | all_alias_invariant) else setFlags(&m.image_flags, &m.changed, any_invariant | all_invariant | all_alias_invariant);
}

/// Whether an image store's value is invariant (:196-211): any image's
/// read, a texel buffer's of all buffers or of all that may alias.
fn imageWritten(m: *const Module, dim: u32) bool {
    if (dim == dim_buffer) return m.buffer_flags & (all_invariant | all_alias_invariant) != 0;
    return m.image_flags & any_invariant != 0;
}

/// The ids among an instruction's image operands after the mask at
/// `ops[from]`, each made invariant.
fn markOperands(m: *Module, ops: []const u32, from: usize) void {
    if (from >= ops.len) return;
    for (ops[from + 1 ..]) |id| markAll(m, id);
}

/// The id the Lod image operand names, after the mask at `ops[from]`.
fn lodOf(ops: []const u32, from: usize) u32 {
    if (from >= ops.len) return none;
    const operands_mask = ops[from];
    if (operands_mask & @intFromEnum(spirv.ImageOperands.lod) == 0) return none;
    const at = from + 1 + @intFromBool(operands_mask & @intFromEnum(spirv.ImageOperands.bias) != 0);
    return if (at < ops.len) ops[at] else none;
}

/// Whether `pointer` is an OpImageTexelPointer's, an image atomic's.
fn texelPointer(m: *const Module, pointer: u32) ?[]const u32 {
    var at = pointer;
    while (at < m.bound and m.at[at] != none) {
        const where = m.at[at];
        const ops = m.words[where + 1 .. where + (m.words[where] >> 16)];
        switch (opAt(m, where)) {
            .image_texel_pointer => return if (ops.len >= 5) ops else null,
            .copy_object => at = if (ops.len >= 3) ops[2] else return null,
            else => return null,
        }
    }
    return null;
}

/// A load's value invariant: its variable (add_var, :74-96), unless it
/// is an image's or a sampler's, which vtn loads no def of; and its
/// chain's indexes (:213-218). What NonWritable keeps out (:82) no store
/// reaches.
fn load(m: *Module, id: u32, pointer: u32) void {
    const bits = ownOf(m, id);
    if (bits == 0) return;
    const chain = chainOf(m, pointer) orelse return;
    markIndexes(m, &chain);
    const value_type = m.type_of[id];
    if (value_type < m.bound and (m.shape[value_type] == .image or m.shape[value_type] == .sampler or m.shape[value_type] == .sampled_image)) return;
    if (!split(m, chain.variable)) return hold(m, chain.variable, 1);
    const member = memberOf(m, &chain);
    if (member != none) return hold(m, chain.variable, bit(member));
    // The whole block loaded, a member at a time: each member's
    // variable whose leaves are invariant.
    const pointee = pointeeOf(m, chain.variable);
    for (0..m.second[pointee]) |k| {
        const place = memberPlace(m, pointee, @intCast(k)) orelse return hold(m, chain.variable, mask(m.second[pointee]));
        if (bits & (mask(place.count) << @intCast(place.start)) != 0) hold(m, chain.variable, bit(@intCast(k)));
    }
}

/// A store into an invariant variable: its value invariant (:186-189),
/// and where it goes into a float of a vector that vtn loads, inserts
/// into and stores (vtn_local_store), the chain's indexes and the
/// float's. NIR's modes give a variable stored into nothing here: only an
/// image's or a buffer's are marked whole, by an image read, and vtn
/// stores into an image through no deref store.
fn store(m: *Module, pointer: u32, value: u32) void {
    const chain = chainOf(m, pointer) orelse return;
    const held = m.held[chain.variable];
    if (held == 0) return;
    if (split(m, chain.variable)) {
        const member = memberOf(m, &chain);
        if (member == none) {
            // The whole block stored, a member at a time.
            const pointee = pointeeOf(m, chain.variable);
            for (0..m.second[pointee]) |k| {
                if (held & bit(@intCast(k)) == 0) continue;
                const place = memberPlace(m, pointee, @intCast(k)) orelse return markAll(m, value);
                mark(m, value, mask(place.count) << @intCast(place.start));
            }
            return;
        }
        if (held & bit(member) == 0) return;
    }
    markAll(m, value);
    if (chain.component and !crossInvocation(m, chain.variable)) markIndexes(m, &chain);
}

/// One instruction, as propagate_invariant_instr reads its NIR
/// (:151-257).
fn rule(m: *Module, where: u32) void {
    const ops = m.words[where + 1 .. where + (m.words[where] >> 16)];
    const op = opAt(m, where);
    switch (op) {
        .store => if (ops.len >= 2) store(m, ops[0], ops[1]),
        .atomic_store => if (ops.len >= 4) {
            if (texelPointer(m, ops[0])) |texel| {
                if (imageWritten(m, dimOf(m, m.type_of[texel[2]]))) markAll(m, ops[3]);
            } else store(m, ops[0], ops[3]);
        },
        .load => if (ops.len >= 3) load(m, ops[1], ops[2]),
        .atomic_load => if (ops.len >= 3) {
            if (texelPointer(m, ops[2])) |texel| {
                if (ownOf(m, ops[1]) != 0) texelRead(m, texel);
            } else load(m, ops[1], ops[2]);
        },
        // vtn's variable of the phi, whose load it is and which each
        // block it names stores its value to.
        .phi => if (ops.len >= 2 and ownOf(m, ops[1]) != 0) {
            var k: usize = 2;
            while (k < ops.len) : (k += 2) markAll(m, ops[k]);
        },
        .composite_extract => if (ops.len >= 3) {
            const bits = ownOf(m, ops[1]);
            if (bits == 0) return;
            const place = placeOf(m, m.type_of[ops[2]], ops[3..]) orelse return markAll(m, ops[2]);
            if (place.into_vector) mark(m, ops[2], bit(place.start)) else mark(m, ops[2], (bits & mask(place.count)) << @intCast(place.start));
        },
        .composite_insert => if (ops.len >= 4) {
            const bits = ownOf(m, ops[1]);
            if (bits == 0) return;
            const place = placeOf(m, m.type_of[ops[1]], ops[4..]) orelse {
                markAll(m, ops[2]);
                return markAll(m, ops[3]);
            };
            if (place.into_vector) {
                // vtn_vector_insert's vec of the vector and the float.
                if (bits & bit(place.start) != 0) markAll(m, ops[2]);
                return mark(m, ops[3], bits);
            }
            const field = mask(place.count) << @intCast(place.start);
            mark(m, ops[2], (bits & field) >> @intCast(place.start));
            mark(m, ops[3], bits & ~field);
        },
        .composite_construct => if (ops.len >= 2) {
            const bits = ownOf(m, ops[1]);
            if (bits == 0) return;
            const type_id = m.type_of[ops[1]];
            const parts = ops[2..];
            if (type_id >= m.bound or m.shape[type_id] == .vector or m.shape[type_id] == .scalar) {
                for (parts) |part| markAll(m, part);
                return;
            }
            // An array's, a struct's or a matrix's leaves are its parts'
            // (spirv_to_nir.c:4744-4756).
            var start: u32 = 0;
            for (parts) |part| {
                const count = if (part < m.bound) countOf(m, m.alias[part]) else 1;
                if (count == wide or start + count > 32) {
                    for (parts) |each| markAll(m, each);
                    return;
                }
                mark(m, part, (bits >> @intCast(start)) & mask(count));
                start += count;
            }
        },
        // vtn_vector_shuffle's vec of the vectors a float is taken of
        // (spirv_to_nir.c:4513-4540).
        .vector_shuffle => if (ops.len >= 4 and ops[2] < m.bound and ops[3] < m.bound) {
            if (ownOf(m, ops[1]) == 0) return;
            const first_type = m.type_of[ops[2]];
            const first_count: u32 = if (first_type < m.bound and m.shape[first_type] == .vector) m.first[first_type] else 1;
            for (ops[4..]) |component| {
                if (component == none) continue;
                markAll(m, if (component < first_count) ops[2] else ops[3]);
            }
        },
        .copy_object, .access_chain, .in_bounds_access_chain, .image_texel_pointer, .variable => {},
        .transpose => if (ops.len >= 3 and ownOf(m, ops[1]) != 0) markAll(m, ops[2]),
        .matrix_times_scalar => if (ops.len >= 4) {
            const of = transposeOf(m, m.alias[ops[2]]);
            if (of != none) {
                if (ownOf(m, ops[1]) != 0) markValue(m, ops[1] | inner_bit, std.math.maxInt(u32));
                const inner_bits = m.inner[ops[1]];
                if (inner_bits == 0) return;
                markValue(m, of, inner_bits);
                return markAll(m, ops[3]);
            }
            const bits = ownOf(m, ops[1]);
            if (bits == 0) return;
            mark(m, ops[2], bits);
            markAll(m, ops[3]);
        },
        .matrix_times_matrix => if (ops.len >= 4) {
            const left = transposeOf(m, m.alias[ops[2]]);
            const right = transposeOf(m, m.alias[ops[3]]);
            if (left != none and right != none) {
                // The product of the originals the other way round, its
                // column i every column of the second's original and
                // column i of the first's.
                if (ownOf(m, ops[1]) != 0) markValue(m, ops[1] | inner_bit, std.math.maxInt(u32));
                const inner_bits = m.inner[ops[1]];
                if (inner_bits == 0) return;
                markValue(m, right, std.math.maxInt(u32));
                return markValue(m, left, inner_bits);
            }
            const bits = ownOf(m, ops[1]);
            if (bits == 0) return;
            markAll(m, ops[2]);
            mark(m, ops[3], bits);
        },
        .matrix_times_vector => if (ops.len >= 4 and ownOf(m, ops[1]) != 0) {
            markAll(m, ops[2]);
            markAll(m, ops[3]);
        },
        // matrix_multiply of the transpose of the matrix, which is what
        // it remembers where it is one (vtn_alu.c:225-233).
        .vector_times_matrix => if (ops.len >= 4 and ops[3] < m.bound and ownOf(m, ops[1]) != 0) {
            markAll(m, ops[2]);
            const of = transposeOf(m, m.alias[ops[3]]);
            if (of != none) markValue(m, of, std.math.maxInt(u32)) else markAll(m, ops[3]);
        },
        .ext_inst => if (ops.len >= 4 and ownOf(m, ops[1]) != 0) {
            for (ops[4..]) |argument| markAll(m, argument);
        },
        .image_read => if (ops.len >= 4 and ownOf(m, ops[1]) != 0) {
            markAll(m, ops[2]);
            markAll(m, ops[3]);
            markOperands(m, ops, 4);
            // An input attachment's read is not image_deref_load once
            // vk_nir_lower_input_attachment_loads has run (vk_nir.c:311-312,
            // :205-214), so not one is_image names (:127-148).
            const dim = dimOf(m, m.type_of[ops[2]]);
            if (dim != dim_subpass) imageRead(m, dim);
        },
        .image_write => if (ops.len >= 3) {
            if (!imageWritten(m, dimOf(m, m.type_of[ops[0]]))) return;
            markAll(m, ops[2]);
            const lod = lodOf(ops, 3);
            if (lod != none) markAll(m, lod);
        },
        .atomic_exchange, .atomic_compare_exchange, .atomic_compare_exchange_weak, .atomic_i_increment, .atomic_i_decrement, .atomic_i_add, .atomic_i_sub => atomic(m, op, ops),
        .atomic_s_min, .atomic_u_min, .atomic_s_max, .atomic_u_max, .atomic_and, .atomic_or, .atomic_xor => atomic(m, op, ops),
        .array_length => if (ops.len >= 3 and ownOf(m, ops[1]) != 0) {
            if (chainOf(m, ops[2])) |chain| markIndexes(m, &chain);
        },
        // A tex instruction's sources (:164-168): what is sampled, and
        // each operand an id, past the mask of the image operands.
        .image_sample_implicit_lod, .image_sample_explicit_lod, .image_sample_proj_implicit_lod, .image_sample_proj_explicit_lod, .image_fetch => sampled(m, ops, 2),
        .image_sample_dref_implicit_lod, .image_sample_dref_explicit_lod, .image_sample_proj_dref_implicit_lod, .image_sample_proj_dref_explicit_lod => sampled(m, ops, 3),
        .image_gather, .image_dref_gather => sampled(m, ops, 3),
        else => if (yields(op) and ops.len >= 2 and ownOf(m, ops[1]) != 0) {
            // An ALU instruction's sources (:154-162), and those of the
            // texture queries and of a sampled image, each an id.
            for (ops[2..]) |source| markAll(m, source);
        },
    }
}

fn sampled(m: *Module, ops: []const u32, fixed: usize) void {
    if (ops.len < 2 + fixed or ownOf(m, ops[1]) == 0) return;
    for (ops[2 .. 2 + fixed]) |source| markAll(m, source);
    markOperands(m, ops, 2 + fixed);
}

/// An image read through an atomic, or an image atomic: its sources
/// (:213-218) and the images' modes (:220-227).
fn texelRead(m: *Module, texel: []const u32) void {
    const image_pointer = texel[2];
    if (chainOf(m, image_pointer)) |chain| markIndexes(m, &chain);
    markAll(m, texel[3]);
    markAll(m, texel[4]);
    imageRead(m, dimOf(m, m.type_of[image_pointer]));
}

/// An atomic: of a buffer or shared memory, its deref's indexes and its
/// value where its result is invariant (:213-218); of an image both a
/// store and a read (is_image, :143-146), its value invariant where an
/// image read is, and its sources and the images' modes where its
/// result is (:196-227).
fn atomic(m: *Module, op: spirv.Op, ops: []const u32) void {
    if (ops.len < 5) return;
    const values: []const u32 = switch (op) {
        .atomic_i_increment, .atomic_i_decrement => &.{},
        .atomic_compare_exchange, .atomic_compare_exchange_weak => if (ops.len >= 8) ops[6..8] else return,
        else => if (ops.len >= 6) ops[5..6] else return,
    };
    if (texelPointer(m, ops[2])) |texel| {
        if (imageWritten(m, dimOf(m, m.type_of[texel[2]]))) for (values) |value| markAll(m, value);
        if (ownOf(m, ops[1]) == 0) return;
        for (values) |value| markAll(m, value);
        return texelRead(m, texel);
    }
    if (ownOf(m, ops[1]) == 0) return;
    if (chainOf(m, ops[2])) |chain| markIndexes(m, &chain);
    for (values) |value| markAll(m, value);
}

const testing = std.testing;
const reference = @import("glslc_reference.zig");

/// compile.zig's most_ids.
const test_most_ids = 4096;

/// `words` with the instruction `old` made `new`, `extra` more ids in
/// its bound.
fn rewritten(comptime words: []const u32, comptime old: []const u32, comptime new: []const u32, comptime extra: u32) [words.len - old.len + new.len]u32 {
    comptime {
        @setEvalBranchQuota(100_000);
        const at = std.mem.indexOf(u32, words, old) orelse @compileError("no such instruction");
        var copy: [words.len - old.len + new.len]u32 = undefined;
        @memcpy(copy[0..at], words[0..at]);
        @memcpy(copy[at..][0..new.len], new);
        @memcpy(copy[at + new.len ..], words[at + old.len ..]);
        copy[3] += extra;
        return copy;
    }
}

fn word(comptime op: spirv.Op, comptime count: u32) u32 {
    return count << 16 | @intFromEnum(op);
}

const invariant_word = @intFromEnum(spirv.Decoration.invariant);

fn expectOwn(found: Invariance, id: u32, bits: u32) !void {
    errdefer std.debug.print("%{d}: {b}, not {b}\n", .{ id, found.own[id], bits });
    try testing.expectEqual(bits, found.own[id]);
}

test "an invariant output is invariant, and so is what it is stored from back to where that starts: gl_PerVertex's Position, which nir_split_per_member_structs makes a variable, and an output of its own (since 1.289)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    // gl_Position = p * q + p * 2.0; o = p * q + q * 2.0, the product
    // shared.
    const sums = (try propagated(&reference.glslc_invariant_sums, arena.allocator(), test_most_ids)).?;
    for ([_]u32{ 18, 20, 21, 24, 25 }) |id| try expectOwn(sums, id, 1);
    // gl_PointSize's q.x * 3.0, its member not invariant.
    for ([_]u32{ 32, 34, 42, 43 }) |id| try expectOwn(sums, id, 0);
    // The variable decorated Invariant, every member is (var_decoration_cb,
    // vtn_variables.c:1753-1758).
    const whole = (try propagated(&comptime rewritten(&reference.glslc_invariant_sums, &.{ word(.member_decorate, 4), 11, 0, invariant_word }, &.{ word(.decorate, 3), 13, invariant_word, word(.nop, 1) }, 0), arena.allocator(), test_most_ids)).?;
    for ([_]u32{ 21, 25, 32, 34 }) |id| try expectOwn(whole, id, 1);
    for ([_]u32{ 42, 43 }) |id| try expectOwn(whole, id, 0);
    // Through a decoration group, the member's.
    const member_group = (try propagated(&comptime rewritten(&reference.glslc_invariant_sums, &.{ word(.member_decorate, 4), 11, 0, invariant_word }, &.{ word(.decorate, 3), 44, invariant_word, word(.decoration_group, 2), 44, word(.group_member_decorate, 4), 44, 11, 0 }, 1), arena.allocator(), test_most_ids)).?;
    for (sums.own, member_group.own[0..sums.own.len]) |own, grouped| try testing.expectEqual(own, grouped);
    // The same sums to an output decorated Invariant and one not.
    const output = (try propagated(&reference.glslc_invariant_output, arena.allocator(), test_most_ids)).?;
    for ([_]u32{ 18, 24, 25, 28, 29 }) |id| try expectOwn(output, id, 1);
    for ([_]u32{ 35, 36 }) |id| try expectOwn(output, id, 0);
    // Through a decoration group, the variable's.
    const group = (try propagated(&comptime rewritten(&reference.glslc_invariant_output, &.{ word(.decorate, 3), 21, invariant_word }, &.{ word(.decorate, 3), 37, invariant_word, word(.decoration_group, 2), 37, word(.group_decorate, 3), 37, 21 }, 1), arena.allocator(), test_most_ids)).?;
    for (output.own, group.own[0..output.own.len]) |own, grouped| try testing.expectEqual(own, grouped);
}

test "a variable of the function's own is invariant whole, every value stored to it; an OpPhi each value it names and not the condition of the branch, an OpSelect its condition too (since 1.289)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    // t = p + q, read to gl_Position; t = p * q, read to o, which a
    // second round finds.
    const local = (try propagated(&reference.glslc_invariant_local, arena.allocator(), test_most_ids)).?;
    for ([_]u32{ 15, 24, 29 }) |id| try expectOwn(local, id, 1);
    try expectOwn(local, 31, 0);
    const local_o = (try propagated(&reference.glslc_invariant_local_o, arena.allocator(), test_most_ids)).?;
    try expectOwn(local_o, 15, 1);
    try expectOwn(local_o, 29, 0);
    // if (p.x * q.x > 1.0) p.y * q.y else p.z + q.z.
    const branch = (try propagated(&reference.glslc_invariant_branch, arena.allocator(), test_most_ids)).?;
    for ([_]u32{ 31, 38, 49 }) |id| try expectOwn(branch, id, 1);
    for ([_]u32{ 18, 21 }) |id| try expectOwn(branch, id, 0);
    const select = (try propagated(&reference.glslc_invariant_select, arena.allocator(), test_most_ids)).?;
    for ([_]u32{ 20, 26, 32, 35, 36 }) |id| try expectOwn(select, id, 1);
}

test "a matrix a column at a time: a product's column every column of the first and its own of the second, the product of two transposes the transpose of one no id names, of a transpose and a scalar too (since 1.289)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    // r = m * n, s = mat2(b.zw, a.zw) * b.w and k = transpose(transpose(m))
    // * b.x, column 0 of each to gl_Position.
    const matrix = (try propagated(&reference.glslc_invariant_matrix, arena.allocator(), test_most_ids)).?;
    try expectOwn(matrix, 43, 0b01);
    try expectOwn(matrix, 26, 0b11);
    try expectOwn(matrix, 39, 0b01);
    try expectOwn(matrix, 37, 1);
    try expectOwn(matrix, 61, 0b01);
    try expectOwn(matrix, 55, 0b01);
    try expectOwn(matrix, 60, 1);
    // k's matrix is m, which the transposes are no step of.
    try expectOwn(matrix, 69, 0b01);
    try testing.expectEqual(@as(u8, 0), matrix.innerColumns(69));
    try expectOwn(matrix, 64, 0);
    try expectOwn(matrix, 65, 0);
    // r[0]'s floats taken out of r at once, column and float, which vtn
    // reads column 0's leaf of (spirv_to_nir.c:4612-4686).
    const at_once = comptime rewritten(&rewritten(&reference.glslc_invariant_matrix, &.{ word(.composite_extract, 5), 6, 81, 78, 0 }, &.{ word(.composite_extract, 6), 6, 81, 43, 0, 0 }, 0), &.{ word(.composite_extract, 5), 6, 82, 78, 1 }, &.{ word(.composite_extract, 6), 6, 82, 43, 0, 1 }, 0);
    const floats = (try propagated(&at_once, arena.allocator(), test_most_ids)).?;
    try expectOwn(floats, 43, 0b01);
    try expectOwn(floats, 78, 0);
    const transposed = (try propagated(&reference.glslc_invariant_transposed, arena.allocator(), test_most_ids)).?;
    // transpose(m) * transpose(n): column 0 read, the product n * m
    // whole, which reads n whole and m's columns.
    try expectOwn(transposed, 45, 0b01);
    try testing.expectEqual(@as(u8, 0b11), transposed.innerColumns(45));
    // transpose(m) * b.x: the transpose of m * b.x, whole.
    try expectOwn(transposed, 54, 0b01);
    try testing.expectEqual(@as(u8, 0b11), transposed.innerColumns(54));
    try expectOwn(transposed, 53, 1);
    // The transposes themselves, which vtn reads no def of there.
    try expectOwn(transposed, 42, 0);
    try expectOwn(transposed, 44, 0);
    try expectOwn(transposed, 26, 0b11);
    try expectOwn(transposed, 39, 0b11);
    // The outer product's column 0, and b.xy * m, a vector.
    try expectOwn(transposed, 60, 0b01);
    try expectOwn(transposed, 66, 1);
    try testing.expectEqual(@as(u8, 0), transposed.innerColumns(60));
    // transpose(mat2(b.zw, a.zw))[1], a.zw times a transpose, and
    // mat2(b.yx, a.wz) * a.xy.
    try expectOwn(transposed, 79, 0b10);
    try expectOwn(transposed, 78, 0b11);
    try expectOwn(transposed, 97, 0);
    try expectOwn(transposed, 96, 0b11);
    try expectOwn(transposed, 113, 1);
    try expectOwn(transposed, 110, 0b11);
    // transpose(m) * b.x of an m whose column 0 is a.xy * b.y, and
    // transpose(p) * transpose(n) of a mat2x3 and a mat3x2 whose column 2
    // is a.zw * b.w: n * p reads all three of n's columns.
    const shapes = (try propagated(&reference.glslc_invariant_shapes, arena.allocator(), test_most_ids)).?;
    for ([_]u32{ 22, 50, 74 }) |id| try expectOwn(shapes, id, 1);
    try expectOwn(shapes, 33, 0b11);
    try expectOwn(shapes, 61, 0b11);
    try expectOwn(shapes, 84, 0b111);
    try expectOwn(shapes, 40, 0b01);
    try expectOwn(shapes, 90, 0b01);
    try testing.expectEqual(@as(u8, 0b11), shapes.innerColumns(40));
    try testing.expectEqual(@as(u8, 0b11), shapes.innerColumns(90));
    for ([_]u32{ 36, 87, 89 }) |id| try expectOwn(shapes, id, 0);
    // inverse(m)'s column 0 and determinant(m).
    const inverse = (try propagated(&reference.glslc_invariant_inverse, arena.allocator(), test_most_ids)).?;
    try expectOwn(inverse, 29, 0b01);
    try expectOwn(inverse, 42, 1);
    try expectOwn(inverse, 26, 0b11);
}

test "a struct a member at a time, through OpCompositeConstruct, OpCompositeInsert and OpCopyObject, and a shuffle the vectors it takes floats of (since 1.289)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const found = (try propagated(&reference.glslc_invariant_struct, arena.allocator(), test_most_ids)).?;
    // The struct and the one its second replaced, their first member.
    try expectOwn(found, 51, 0b01);
    try expectOwn(found, 52, 0b01);
    // The copy is the value it copies, held there.
    try expectOwn(found, 56, 0);
    try expectOwn(found, 53, 1);
    try expectOwn(found, 16, 1);
    try expectOwn(found, 59, 1);
    for ([_]u32{ 19, 27, 54, 55, 57, 61 }) |id| try expectOwn(found, id, 0);
}

test "a texture's coordinates and an image's, every image store's value once an image read is invariant, a buffer whole, an index, an atomic's value, and the index of a float stored into a vector (since 1.289)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const sampled_found = (try propagated(&reference.glslc_invariant_sampled, arena.allocator(), test_most_ids)).?;
    for ([_]u32{ 22, 23, 32, 35, 36, 48 }) |id| try expectOwn(sampled_found, id, 1);
    // b.w = p * p.y, b.w[int(p.w * 2.0)] = 3.0, c.v = p * p.z and an
    // image stored p * p.w; b.v and u.a[int(p.x * 3.0)] read.
    const buffer_found = (try propagated(&reference.glslc_invariant_buffer, arena.allocator(), test_most_ids)).?;
    for ([_]u32{ 21, 56, 65, 66, 68, 69 }) |id| try expectOwn(buffer_found, id, 1);
    for ([_]u32{ 28, 29, 41, 52 }) |id| try expectOwn(buffer_found, id, 0);
    const atomic_found = (try propagated(&reference.glslc_invariant_atomic, arena.allocator(), test_most_ids)).?;
    for ([_]u32{ 25, 26, 28 }) |id| try expectOwn(atomic_found, id, 1);
    for ([_]u32{ 35, 36, 37 }) |id| try expectOwn(atomic_found, id, 0);
    // v[int(p.y * 1.5)].x = 1.0 and w[int(p.z * 1.5)] = vec4(2.0).
    const component_found = (try propagated(&reference.glslc_invariant_component, arena.allocator(), test_most_ids)).?;
    for ([_]u32{ 24, 26 }) |id| try expectOwn(component_found, id, 1);
    for ([_]u32{ 38, 39 }) |id| try expectOwn(component_found, id, 0);
}

test "ModfStruct a member at a time (since 1.289)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const fraction = (try propagated(&reference.glslc_invariant_modf, arena.allocator(), test_most_ids)).?;
    try expectOwn(fraction, 17, 0b01);
    try expectOwn(fraction, 14, 1);
    const whole = (try propagated(&reference.glslc_invariant_modf_whole, arena.allocator(), test_most_ids)).?;
    try expectOwn(whole, 17, 0b10);
    try expectOwn(whole, 14, 1);
}

test "words with no Invariant, or that are not a module, find nothing (since 1.289)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    try testing.expectEqual(@as(?Invariance, null), try propagated(&reference.glslc_flrp_tiny, arena.allocator(), test_most_ids));
    // gl_PerVertex's members decorated BuiltIn alone.
    try testing.expectEqual(@as(?Invariance, null), try propagated(&reference.glslc_variant_position, arena.allocator(), test_most_ids));
    // A bound past what the walk takes.
    try testing.expectEqual(@as(?Invariance, null), try propagated(&reference.glslc_invariant_sums, arena.allocator(), 16));
    // A word count past the end.
    var cut = reference.glslc_invariant_sums;
    cut[cut.len - 1] = 0x7FFF_0038;
    try testing.expectEqual(@as(?Invariance, null), try propagated(&cut, arena.allocator(), test_most_ids));
}
