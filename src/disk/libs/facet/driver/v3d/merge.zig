//! nir_opt_loop's opt_loop_merge_terminators (nir_opt_loop.c:648-713), on
//! the words, before the walk reads them (since facet 1.300).
//!
//! Two terminators of a loop one straight after the other, each an if of
//! a break alone (is_basic_terminator_if, :604-631), are made one: the
//! code between them is moved into the first one's arm that goes on, the
//! first one's break taken out, and the second's condition made the ior of
//! the two, or their iand where both break on false (merge_terminators,
//! :553-598). Not where the block past the loop has a phi (:654-658), where
//! the block between the two has one, or what nir_opt_loop takes for no
//! alu, load_const, deref or load_deref (:688-700), or where the block past
//! the second if has a phi (:702-709).
//!
//! The first if is left holding that code in its arm that goes on (:556-
//! 559, "avoid any potential out of bounds access"). Where
//! nir_opt_peephole_select flattens it (nir_opt_peephole_select.c:102-312,
//! at v3d's limit of 24, indirect loads and costly operations allowed,
//! nir_to_vir.c:2273-2278) the code runs where the if was, as here, where
//! the if becomes a branch to its merge block. So the two are merged only
//! where the code between is operations and loads of inputs, of push
//! constants, of samplers and images, and of the function's own variables
//! nir_lower_vars_to_ssa takes out (`loadKind`). FragCoord, PointCoord,
//! Layer and a fragment shader's PrimitiveId are inputs, as v3dv makes
//! them (v3dv_pipeline.c:367-373). Any other built-in, which
//! nir_lower_system_values has made a system value's intrinsic (:402), a
//! derivative, an intrinsic (vtn_alu.c:625-650), a texture, an image's, an
//! atomic's or a barrier's instruction keeps the two apart, as in Mesa
//! (nir_opt_loop.c:688-700). So does a load of a buffer or of the
//! workgroup's memory here, where Mesa merges the two and keeps the if
//! around it (*facet-wide*). Past 24 operations (`peepholeCount`, which
//! counts no fewer than Mesa) Mesa keeps the if too, and merges no if
//! across it later; here the code runs where the if was, of the same
//! values, and no later merge is made across it.
//!
//! The order is Mesa's. v3dv runs nir_opt_loop in each round of
//! v3d_optimize_nir (nir_to_vir.c:2287), and nir_opt_if after it (:2300).
//! vtn makes a loop's header test an if whose arm that goes on holds the
//! body (vtn_structured_cfg.c:1376-1418), and opt_loop_cf_list merges in an
//! if's arms before the if itself (nir_opt_loop.c:728-735). Its walk of a
//! list holds the node past each one (foreach_list_typed_safe, list.h:
//! 394-400, nir_opt_loop.c:720), past an if the block after it: a merge
//! takes that block out of the list (nir_cf_extract, nir_control_flow.c:
//! 698-757; stitch_blocks, :567-600; exec_node_remove, list.h:87-93),
//! unless it holds no instruction, and the walk of the list ends there.
//! So in the first round the body's terminators are merged left to right,
//! each into the next that breaks the same way, until a merge whose block
//! between holds one (`vanishes`); then the test into the first of them,
//! where that one is still a terminator and breaks the test's way.
//! opt_loop_terminator has moved the body past the test (:131-171), and
//! opt_if_simplification turns each if whose break is in its else arm into
//! one on the inot of its condition (nir_opt_if.c:741-782). In each later
//! round, the ifs merged from flattened, the leftmost that can be is merged
//! into the next, an ior: two breaks past a test come to ior(ior(b, a),
//! the test's inverse), a third to the ior of its own and that.
//! nir_opt_algebraic makes the inot of an integer comparison, of feq or
//! fneu, or of ieq or ine used once their inverse (nir_opt_algebraic.py:
//! 747-754), of an flt or an fge used once whose operands are no NaN the
//! other (:745-746, `numberInverseOf`), and of an inot its operand
//! (:1736): here the opcode is swapped and the id kept. vtn's unordered
//! comparison is the inot of an ordered one (vtn_alu.c:953-985), whose
//! inverse is that one. Of any other an OpLogicalNot is made.
//!
//! A loop is left whole where nir_lower_vars_to_ssa makes a phi past it: a
//! variable read past it, or in it where a loop around it comes back to
//! it, or an output, a temporary copied out at the end by then
//! (nir_lower_io_vars_to_temporaries, v3dv_pipeline.c:399-400), stored
//! where a break may follow before the loop's header; or a return in it,
//! which nir_lower_returns makes a break and a flag. So is a loop of no
//! test whose store comes ahead of every break, which needs no phi
//! (*facet-wide*).
//!
//! Merged here are the loop's terminators at the top level of its body
//! from its header on: its header's test, or a break's if in the block the
//! header branches to, then each if of a break straight after the one
//! before, 16 at most. A pair not at the top level is left (*facet-wide*).
//! An instruction between two this does not know refuses the module.
const std = @import("std");
const sdk = @import("sdk");
const spirv = sdk.facet.spirv;
const functions = @import("functions.zig");

pub const Error = error{ Branches, OutOfMemory };

/// A module the reader cannot walk: left to the walk, which says so.
const Unread = error{Unread};

const none: u32 = 0xFFFF_FFFF;

/// A block: its label, where its OpLabel and its terminator are, its
/// OpSelectionMerge's or OpLoopMerge's start (none: none), and whether
/// it holds an OpPhi.
const Block = struct {
    label: u32,
    at: u32,
    body: u32,
    end: u32 = 0,
    merge_at: u32 = none,
    terminator_at: u32 = none,
    phis: bool = false,
};

/// A terminator: where its condition's branch is, the selection's merge
/// instruction (none: a test of no selection), its condition, the block
/// the loop goes on to, the blocks its break and its empty arm are where
/// they are blocks of their own (none: none), and whether it breaks on
/// true.
const Terminator = struct {
    block: usize,
    branch_at: u32,
    merge_at: u32,
    condition: u32,
    on: u32,
    break_block: usize = none,
    empty_block: usize = none,
    on_true: bool,
};

/// What a module's words hold for the merge: its blocks, each label's
/// block, how many times each id is named, and where each is made.
const Scan = struct {
    blocks: std.ArrayList(Block) = .empty,
    block_of: []u32,
    uses: []u32,
    made_at: []u32,
    bool_type: u32 = none,
    /// Each OpVariable's storage class (none: no variable), and whether
    /// nir_lower_vars_to_ssa may take it out: no chain into it of an index
    /// that is no constant, which it takes for aliased
    /// (path_may_be_aliased_node, nir_lower_vars_to_ssa.c:323-410) but into
    /// a vector, not told apart here; and no copy or call naming it.
    class: []u32,
    direct: []bool,
    /// Of each access chain, the variable it is into (none: no chain).
    root: []u32,
    /// Of each id decorated BuiltIn, which (none: none).
    builtin: []u32,
    /// Whether an entry point is a fragment shader's.
    fragment: bool = false,
    /// Of each id that is a type, how many components a value of it has
    /// (0: no vector or scalar type).
    width: []u8,
    /// How many functions the module has.
    functions: u32 = 0,
};

fn scanned(allocator: std.mem.Allocator, words: []const u32) (Error || Unread)!Scan {
    const bound = words[3];
    var scan = Scan{
        .block_of = try allocator.alloc(u32, bound),
        .uses = try allocator.alloc(u32, bound),
        .made_at = try allocator.alloc(u32, bound),
        .class = try allocator.alloc(u32, bound),
        .direct = try allocator.alloc(bool, bound),
        .root = try allocator.alloc(u32, bound),
        .builtin = try allocator.alloc(u32, bound),
        .width = try allocator.alloc(u8, bound),
    };
    @memset(scan.width, 0);
    @memset(scan.class, none);
    @memset(scan.direct, true);
    @memset(scan.root, none);
    @memset(scan.builtin, none);
    @memset(scan.block_of, none);
    @memset(scan.uses, 0);
    @memset(scan.made_at, none);
    var reader = spirv.Reader.of(words);
    var in_function = false;
    while (reader.next() catch return error.Unread) |instruction| {
        const start = reader.at - @as(u32, @intCast(instruction.words.len));
        const operands = instruction.operands();
        // Uses in the functions alone: a decoration is no use NIR has.
        if (in_function or instruction.op == .function) for (operands, 0..) |word, k| {
            if (!functions.literalAt(instruction.op, k) and word < bound) scan.uses[word] += 1;
        };
        if (instruction.op == .type_bool and operands.len == 1) scan.bool_type = operands[0];
        if (resultOf(instruction)) |id| if (id < bound) {
            scan.made_at[id] = start;
        };
        const last: ?*Block = if (scan.blocks.items.len == 0) null else &scan.blocks.items[scan.blocks.items.len - 1];
        switch (instruction.op) {
            .function => {
                in_function = true;
                scan.functions += 1;
            },
            .type_bool, .type_int, .type_float => if (operands.len >= 1 and operands[0] < bound) {
                scan.width[operands[0]] = 1;
            },
            .type_vector => if (operands.len >= 3 and operands[0] < bound) {
                scan.width[operands[0]] = @intCast(@min(operands[2], 16));
            },
            .function_end => in_function = false,
            .decorate => if (operands.len >= 3 and operands[0] < bound and operands[1] == @intFromEnum(spirv.Decoration.built_in)) {
                scan.builtin[operands[0]] = operands[2];
            },
            .entry_point => if (operands.len >= 1 and operands[0] == @intFromEnum(spirv.ExecutionModel.fragment)) {
                scan.fragment = true;
            },
            .label => if (in_function and operands.len == 1 and operands[0] < bound) {
                scan.block_of[operands[0]] = @intCast(scan.blocks.items.len);
                try scan.blocks.append(allocator, .{ .label = operands[0], .at = start, .body = reader.at });
            },
            .phi => if (last) |b| {
                b.phis = true;
            },
            .variable => if (operands.len >= 3 and operands[1] < bound) {
                scan.class[operands[1]] = operands[2];
            },
            .access_chain, .in_bounds_access_chain => if (operands.len >= 3 and operands[1] < bound and operands[2] < bound) {
                const base = variableOf(&scan, operands[2]);
                scan.root[operands[1]] = base;
                if (base != none) for (operands[3..]) |index| {
                    const made = if (index < bound) scan.made_at[index] else none;
                    if (made == none or at(words, made).op != .constant) scan.direct[base] = false;
                };
            },
            .copy_memory => for (operands[0..@min(2, operands.len)]) |pointer| {
                const variable = variableOf(&scan, pointer);
                if (variable != none) scan.direct[variable] = false;
            },
            .function_call => for (operands[@min(3, operands.len)..]) |argument| {
                const variable = variableOf(&scan, argument);
                if (variable != none) scan.direct[variable] = false;
            },
            .selection_merge, .loop_merge => if (last) |b| {
                b.merge_at = start;
            },
            .branch, .branch_conditional, .switch_on, .returns, .return_value, .kill, .@"unreachable" => if (last) |b| {
                b.terminator_at = start;
                b.end = reader.at;
            },
            else => {},
        }
    }
    return scan;
}

/// The id an instruction in a function's body makes, or null.
fn resultOf(instruction: spirv.Instruction) ?u32 {
    const operands = instruction.operands();
    return switch (instruction.op) {
        .label => if (operands.len >= 1) operands[0] else null,
        .store, .copy_memory, .selection_merge, .loop_merge, .branch, .branch_conditional, .switch_on, .returns, .return_value, .kill, .@"unreachable", .image_write, .control_barrier, .memory_barrier, .atomic_store, .function_end, .decorate, .member_decorate, .name, .member_name, .entry_point, .execution_mode, .capability, .memory_model, .source, .source_extension, .extension, .source_continued, .string, .line, .no_line, .nop => null,
        .type_void, .type_bool, .type_int, .type_float, .type_vector, .type_matrix, .type_image, .type_sampler, .type_sampled_image, .type_array, .type_runtime_array, .type_struct, .type_pointer, .type_function, .ext_inst_import => if (operands.len >= 1) operands[0] else null,
        else => if (operands.len >= 2) operands[1] else null,
    };
}

/// The variable a pointer is, or is a chain into; none where neither.
fn variableOf(scan: *const Scan, pointer: u32) u32 {
    if (pointer >= scan.class.len) return none;
    return if (scan.class[pointer] != none) pointer else scan.root[pointer];
}

/// What an instruction between two terminators is, once vtn has made it
/// NIR, to nir_opt_loop (:688-700) and to nir_opt_peephole_select, which
/// flattens the if it is left in: alu, load_const, deref or a load_deref
/// it flattens (`.alu`); a store of the function's own, which
/// nir_lower_vars_to_ssa may take out (`.store`); any other, which keeps
/// the two apart (`.other`); or one not known here (`.unknown`).
const Kind = enum { alu, store, other, unknown };

fn kindOf(scan: *const Scan, instruction: spirv.Instruction) Kind {
    const operands = instruction.operands();
    return switch (instruction.op) {
        .load => if (operands.len >= 3) loadKind(scan, operands[2]) else .unknown,
        // The derefs (vtn_handle_variables); an image or a sampler is a
        // deref alone, and OpSampledImage and OpImage make no instruction
        // (vtn_handle_texture).
        .access_chain, .in_bounds_access_chain, .sampled_image, .image => .alu,
        // alu (vtn_handle_alu, vtn_handle_composite,
        // vtn_handle_bitcast).
        .vector_extract_dynamic, .vector_insert_dynamic, .vector_shuffle, .composite_construct, .composite_extract, .composite_insert, .copy_object, .transpose => .alu,
        .convert_f_to_u, .convert_f_to_s, .convert_s_to_f, .convert_u_to_f, .quantize_to_f16, .bitcast => .alu,
        .s_negate, .f_negate, .i_add, .f_add, .i_sub, .f_sub, .i_mul, .f_mul, .u_div, .s_div, .f_div, .u_mod, .s_rem, .s_mod, .f_rem, .f_mod => .alu,
        .vector_times_scalar, .matrix_times_scalar, .vector_times_matrix, .matrix_times_vector, .matrix_times_matrix, .outer_product, .dot => .alu,
        .i_add_carry, .i_sub_borrow, .u_mul_extended, .s_mul_extended, .any, .all, .is_nan, .is_inf => .alu,
        .logical_equal, .logical_not_equal, .logical_or, .logical_and, .logical_not, .select => .alu,
        .i_equal, .i_not_equal, .u_greater_than, .s_greater_than, .u_greater_than_equal, .s_greater_than_equal, .u_less_than, .s_less_than, .u_less_than_equal, .s_less_than_equal => .alu,
        .f_ord_equal, .f_unord_equal, .f_ord_not_equal, .f_unord_not_equal, .f_ord_less_than, .f_unord_less_than, .f_ord_greater_than, .f_unord_greater_than, .f_ord_less_than_equal, .f_unord_less_than_equal, .f_ord_greater_than_equal, .f_unord_greater_than_equal => .alu,
        .shift_right_logical, .shift_right_arithmetic, .shift_left_logical, .bitwise_or, .bitwise_xor, .bitwise_and, .not, .bit_field_insert, .bit_field_s_extract, .bit_field_u_extract, .bit_reverse, .bit_count => .alu,
        .nop, .line, .no_line => .alu,
        // Derivatives: intrinsics (vtn_alu.c:625-650).
        .dpdx, .dpdy, .fwidth, .dpdx_fine, .dpdy_fine, .fwidth_fine, .dpdx_coarse, .dpdy_coarse, .fwidth_coarse => .other,
        // GLSL.std.450: alu but the interpolations, intrinsics
        // (vtn_handle_glsl450, glsl450_interp), and Modf and Frexp, which
        // store through a pointer.
        .ext_inst => if (operands.len < 4) .unknown else switch (operands[3]) {
            35, 51, 76, 77, 78 => .other,
            else => .alu,
        },
        .store => .store,
        // Calls, texture instructions, intrinsics, an undef and a phi.
        .copy_memory, .array_length, .function_call, .undef, .phi, .image_texel_pointer => .other,
        .image_sample_implicit_lod, .image_sample_explicit_lod, .image_sample_dref_implicit_lod, .image_sample_dref_explicit_lod, .image_sample_proj_implicit_lod, .image_sample_proj_explicit_lod, .image_sample_proj_dref_implicit_lod, .image_sample_proj_dref_explicit_lod, .image_fetch, .image_gather, .image_dref_gather, .image_read, .image_write => .other,
        .image_query_size_lod, .image_query_size, .image_query_lod, .image_query_levels, .image_query_samples => .other,
        .control_barrier, .memory_barrier, .atomic_load, .atomic_store, .atomic_exchange, .atomic_compare_exchange, .atomic_compare_exchange_weak, .atomic_i_increment, .atomic_i_decrement, .atomic_i_add, .atomic_i_sub, .atomic_s_min, .atomic_u_min, .atomic_s_max, .atomic_u_max, .atomic_and, .atomic_or, .atomic_xor => .other,
        else => .unknown,
    };
}

/// A load through `pointer`, in v3dv's first v3d_optimize_nir
/// (v3dv_pipeline.c:413), where nir_opt_loop merges: of an input, a
/// sampler or an image, a load_deref nir_opt_peephole_select flattens
/// (nir_opt_peephole_select.c:110-128); of a push constant, one it
/// flattens once lower_load_push_constant has made it a load_uniform
/// (v3dv_pipeline.c:571-580; nir_opt_peephole_select.c:159-211), before
/// nir_opt_loop_unroll runs (nir_to_vir.c:2343-2349); of a variable of the
/// function's own, an output among them (nir_lower_io_vars_to_temporaries,
/// v3dv_pipeline.c:399-400), none, where nir_lower_vars_to_ssa takes the
/// variable out (`.alu`). Of a built-in vtn makes a system value
/// (vtn_variables.c:926-1006), an input's where v3dv makes it one
/// (`varyingBuiltin`), else a system value's intrinsic by then
/// (nir_lower_system_values, :402), between two terminators nir_opt_loop
/// merges none of (`.other`). Of a uniform or a storage
/// buffer, or a variable of the workgroup, one nir_opt_loop merges and
/// nir_opt_peephole_select never flattens, load_ubo and load_ssbo being no
/// intrinsics v3dv lets it speculate (nir.c:3002-3012): `.other` here,
/// where Mesa keeps the first if around it (*facet-wide*).
fn loadKind(scan: *const Scan, pointer: u32) Kind {
    const variable = variableOf(scan, pointer);
    if (variable == none) return .other;
    if (scan.builtin[variable] != none) return if (varyingBuiltin(scan, scan.builtin[variable])) .alu else .other;
    const class = scan.class[variable];
    if (class == @intFromEnum(spirv.StorageClass.input) or class == @intFromEnum(spirv.StorageClass.uniform_constant) or class == @intFromEnum(spirv.StorageClass.push_constant)) return .alu;
    if (class == @intFromEnum(spirv.StorageClass.function) or class == @intFromEnum(spirv.StorageClass.private) or class == @intFromEnum(spirv.StorageClass.output)) return if (scan.direct[variable]) .alu else .other;
    return .other;
}

/// Whether v3dv makes a built-in an input, whose load nir_opt_loop and
/// nir_opt_peephole_select take as they take an input's
/// (nir_lower_sysvals_to_varyings, v3dv_pipeline.c:367-373,
/// nir_lower_sysvals_to_varyings.c:110-125): FragCoord, PointCoord, Layer,
/// and in a fragment shader PrimitiveId.
fn varyingBuiltin(scan: *const Scan, built_in: u32) bool {
    return switch (built_in) {
        @intFromEnum(spirv.BuiltIn.frag_coord), @intFromEnum(spirv.BuiltIn.point_coord), @intFromEnum(spirv.BuiltIn.layer) => true,
        @intFromEnum(spirv.BuiltIn.primitive_id) => scan.fragment,
        else => false,
    };
}

/// The inverse of a comparison nir_opt_algebraic makes of its inot where
/// it is used once (nir_opt_algebraic.py:747-754; vtn makes ugt and sgt
/// ult and ilt of the operands swapped, ule and sle uge and ige of them
/// swapped, and OpLogicalEqual and OpLogicalNotEqual ieq and ine), or
/// null.
fn inverseOf(op: spirv.Op) ?spirv.Op {
    return switch (op) {
        .i_equal => .i_not_equal,
        .i_not_equal => .i_equal,
        .s_less_than => .s_greater_than_equal,
        .s_greater_than_equal => .s_less_than,
        .s_greater_than => .s_less_than_equal,
        .s_less_than_equal => .s_greater_than,
        .u_less_than => .u_greater_than_equal,
        .u_greater_than_equal => .u_less_than,
        .u_greater_than => .u_less_than_equal,
        .u_less_than_equal => .u_greater_than,
        .f_ord_equal => .f_unord_not_equal,
        .f_unord_not_equal => .f_ord_equal,
        .logical_equal => .logical_not_equal,
        .logical_not_equal => .logical_equal,
        else => null,
    };
}

/// The ordered comparison an unordered one is vtn's inot of, which is its
/// inverse whatever its uses (inot of an inot, nir_opt_algebraic.py:1736;
/// vtn_alu.c:953-985), or null.
fn orderedOf(op: spirv.Op) ?spirv.Op {
    return switch (op) {
        .f_unord_less_than => .f_ord_greater_than_equal,
        .f_unord_greater_than => .f_ord_less_than_equal,
        .f_unord_less_than_equal => .f_ord_greater_than,
        .f_unord_greater_than_equal => .f_ord_less_than,
        else => null,
    };
}

/// The inverse nir_opt_algebraic makes of the inot of an flt or an fge used
/// once whose operands are no NaN (is_a_number, nir_opt_algebraic.py:
/// 745-746, nir_search_helpers.h:906-945: vtn's comparisons keep NaN,
/// vtn_alu.c:366, so the operands' classes are asked): the other, of the
/// same operands, or null.
fn numberInverseOf(words: []const u32, scan: *const Scan, c: spirv.Instruction) ?spirv.Op {
    const operands = c.operands();
    if (operands.len < 4) return null;
    const inverse: spirv.Op = switch (c.op) {
        .f_ord_less_than => .f_ord_greater_than_equal,
        .f_ord_greater_than_equal => .f_ord_less_than,
        .f_ord_greater_than => .f_ord_less_than_equal,
        .f_ord_less_than_equal => .f_ord_greater_than,
        else => return null,
    };
    if (fpClassOf(words, scan, operands[2]) == .unknown or fpClassOf(words, scan, operands[3]) == .unknown) return null;
    return inverse;
}

/// What nir_analyze_fp_class knows of a 32-bit float, in part
/// (process_fp_query, nir_range_analysis.c:794-1412): of no NaN and no
/// infinity, of no NaN, or not known. A constant (analyze_fp_constant,
/// :117-174); an integer
/// converted (:910-930); a negation and an absolute value, of the class of
/// their operand (:976-985); a sum or a difference of no infinity in one
/// operand and no NaN in either, and a product of no infinity in either,
/// of no NaN (fadd_fp_class, :436-600; fmul_fp_class, :237-430). A phi,
/// a load and the rest, not known here, where Mesa may know more
/// (*facet-wide*).
const FpClass = enum { finite, number, unknown };

fn fpClassOf(words: []const u32, scan: *const Scan, id: u32) FpClass {
    if (id >= scan.made_at.len or scan.made_at[id] == none) return .unknown;
    const made = at(words, scan.made_at[id]);
    const operands = made.operands();
    if (operands.len < 3 or !isFloat32(words, scan, operands[0])) return .unknown;
    switch (made.op) {
        .constant => {
            const bits = operands[2];
            if ((bits & 0x7F80_0000) != 0x7F80_0000) return .finite;
            return if ((bits & 0x007F_FFFF) == 0) .number else .unknown;
        },
        .convert_s_to_f, .convert_u_to_f => return .finite,
        .f_negate => return fpClassOf(words, scan, operands[2]),
        .ext_inst => return if (operands.len >= 5 and operands[3] == 4) fpClassOf(words, scan, operands[4]) else .unknown,
        .f_add, .f_sub, .f_mul => {
            if (operands.len < 4) return .unknown;
            const left = fpClassOf(words, scan, operands[2]);
            const right = fpClassOf(words, scan, operands[3]);
            if (left == .unknown or right == .unknown) return .unknown;
            if (made.op == .f_mul) return if (left == .finite and right == .finite) .number else .unknown;
            return if (left == .finite or right == .finite) .number else .unknown;
        },
        else => return .unknown,
    }
}

/// Whether a type is a 32-bit float.
fn isFloat32(words: []const u32, scan: *const Scan, type_id: u32) bool {
    if (type_id >= scan.made_at.len or scan.made_at[type_id] == none) return false;
    const t = at(words, scan.made_at[type_id]);
    return t.op == .type_float and t.operands().len >= 2 and t.operands()[1] == 32;
}

/// Whether a block is a break alone (an OpBranch to `merge`) or empty (an
/// OpBranch to `to`), no phi in it, but for line information, which Mesa
/// does not keep.
fn alone(words: []const u32, b: Block, to: u32) bool {
    if (b.phis or b.merge_at != none or b.terminator_at == none) return false;
    var cursor = b.body;
    while (cursor < b.terminator_at) {
        const each = at(words, cursor);
        if (each.op != .line and each.op != .no_line and each.op != .nop) return false;
        cursor += @intCast(each.words.len);
    }
    const instruction = at(words, b.terminator_at);
    return instruction.op == .branch and instruction.operands().len == 1 and instruction.operands()[0] == to;
}

fn at(words: []const u32, start: u32) spirv.Instruction {
    const count = words[start] >> 16;
    return .{ .op = @enumFromInt(@as(u16, @truncate(words[start]))), .words = words[start .. start + count] };
}

/// The basic terminator `block` ends in, an if of a break alone, its other
/// arm empty, the loop's merge block `merge`; or null.
fn basicIf(words: []const u32, scan: *const Scan, index: usize, merge: u32) ?Terminator {
    const b = scan.blocks.items[index];
    if (b.merge_at == none or b.terminator_at == none) return null;
    const merge_instruction = at(words, b.merge_at);
    if (merge_instruction.op != .selection_merge) return null;
    const branch = at(words, b.terminator_at);
    if (branch.op != .branch_conditional or branch.operands().len < 3) return null;
    const own_merge = merge_instruction.operands()[0];
    const ways = branch.operands()[1..3];
    if (ways[0] == ways[1]) return null;
    var made = Terminator{ .block = index, .branch_at = b.terminator_at, .merge_at = b.merge_at, .condition = branch.operands()[0], .on = own_merge, .on_true = false };
    var breaks: u32 = 0;
    var empties: u32 = 0;
    for (ways, 0..) |way, k| {
        if (way == merge) {
            breaks += 1;
            made.on_true = k == 0;
        } else if (way == own_merge) {
            empties += 1;
        } else {
            if (way >= scan.block_of.len or scan.block_of[way] == none) return null;
            const other = scan.blocks.items[scan.block_of[way]];
            if (alone(words, other, merge)) {
                breaks += 1;
                made.on_true = k == 0;
                made.break_block = scan.block_of[way];
            } else if (alone(words, other, own_merge)) {
                empties += 1;
                made.empty_block = scan.block_of[way];
            } else return null;
        }
    }
    if (breaks != 1 or empties != 1) return null;
    return made;
}

/// The loop's first terminator: its header's test, a branch of no
/// selection one way of which leaves the loop, in the header or in the
/// block it branches to; or an if of a break alone in that block.
fn firstOf(words: []const u32, scan: *const Scan, header: usize, merge: u32, continue_target: u32) ?Terminator {
    const h = scan.blocks.items[header];
    if (h.terminator_at == none) return null;
    const branch = at(words, h.terminator_at);
    var index = header;
    if (branch.op == .branch) {
        const to = branch.operands()[0];
        if (to == merge or to == continue_target or to >= scan.block_of.len or scan.block_of[to] == none) return null;
        index = scan.block_of[to];
        const b = scan.blocks.items[index];
        if (b.terminator_at == none) return null;
        if (b.merge_at != none) return basicIf(words, scan, index, merge);
    }
    const b = scan.blocks.items[index];
    const test_branch = at(words, b.terminator_at);
    if (test_branch.op != .branch_conditional or test_branch.operands().len < 3) return null;
    if (index != header and b.merge_at != none) return null;
    const ways = test_branch.operands()[1..3];
    const k: usize = if (ways[0] == merge and ways[1] != merge) 0 else if (ways[1] == merge and ways[0] != merge) 1 else return null;
    const on = ways[1 - k];
    if (on == continue_target or on == scan.blocks.items[header].label) return null;
    return .{ .block = index, .branch_at = b.terminator_at, .merge_at = none, .condition = test_branch.operands()[0], .on = on, .on_true = k == 0 };
}

/// Of each block, whether it is the loop's whose header is block
/// `header`: reached from the header but through the merge block `merge`.
fn loopBlocks(allocator: std.mem.Allocator, words: []const u32, scan: *const Scan, header: usize, merge: u32) Error![]bool {
    return reachedFrom(allocator, words, scan, header, merge, none);
}

/// Of each block, whether block `from` reaches it, through neither the
/// block labelled `stop` nor the one labelled `skip`.
fn reachedFrom(allocator: std.mem.Allocator, words: []const u32, scan: *const Scan, from: usize, stop: u32, skip: u32) Error![]bool {
    const reached = try allocator.alloc(bool, scan.blocks.items.len);
    @memset(reached, false);
    var stack: std.ArrayList(usize) = .empty;
    reached[from] = true;
    try stack.append(allocator, from);
    while (stack.pop()) |k| {
        const successors = successorsOf(words, scan.blocks.items[k]);
        for (successors.labels[0..successors.count]) |label| {
            if (label == stop or label == skip or label >= scan.block_of.len or scan.block_of[label] == none) continue;
            const index = scan.block_of[label];
            if (reached[index]) continue;
            reached[index] = true;
            try stack.append(allocator, index);
        }
    }
    return reached;
}

/// The blocks a block's terminator goes to: its labels, a switch's every
/// other word past the selector.
fn successorsOf(words: []const u32, b: Block) Successors {
    var made: Successors = .{};
    if (b.terminator_at == none) return made;
    const branch = at(words, b.terminator_at);
    const operands = branch.operands();
    switch (branch.op) {
        .branch => if (operands.len >= 1) made.add(operands[0]),
        .branch_conditional => for (operands[@min(1, operands.len)..@min(3, operands.len)]) |label| made.add(label),
        .switch_on => {
            if (operands.len >= 2) made.add(operands[1]);
            var k: usize = 3;
            while (k < operands.len) : (k += 2) made.add(operands[k]);
        },
        else => {},
    }
    return made;
}

const Successors = struct {
    labels: [64]u32 = undefined,
    count: usize = 0,
    fn add(self: *Successors, label: u32) void {
        if (self.count < self.labels.len) {
            self.labels[self.count] = label;
            self.count += 1;
        }
    }
};

/// Whether nir_lower_vars_to_ssa makes a phi in the block past the loop
/// whose header is block `header` (nir_opt_loop.c:654-658): a variable a
/// block reached from the loop's merge block reads, the loop's own blocks
/// among them where a loop around it comes back to it (nir_phi_builder.c:
/// 219-245), or an output, stored in a block of the loop from which a
/// break is reached before the header; or a return in the loop, which
/// nir_lower_returns makes a break and a flag. A variable read is taken
/// for one whose value is: one stored again before it is read, which
/// needs no phi, keeps the loop whole (*facet-wide*).
fn phiPast(allocator: std.mem.Allocator, words: []const u32, scan: *const Scan, header: usize, merge: u32) Error!bool {
    const in_loop = try loopBlocks(allocator, words, scan, header, merge);
    const after = try reachedFrom(allocator, words, scan, scan.block_of[merge], none, none);
    const read = try allocator.alloc(bool, scan.class.len);
    @memset(read, false);
    // A private variable another function may read, before or after.
    const calls = scan.functions > 1;
    for (scan.blocks.items, 0..) |b, k| {
        if (!after[k]) continue;
        var cursor = b.body;
        while (cursor < b.end) {
            const each = at(words, cursor);
            const operands = each.operands();
            if (each.op == .load and operands.len >= 3) {
                const variable = variableOf(scan, operands[2]);
                if (variable != none) read[variable] = true;
            } else if (each.op == .copy_memory and operands.len >= 2) {
                const variable = variableOf(scan, operands[1]);
                if (variable != none) read[variable] = true;
            }
            cursor += @intCast(each.words.len);
        }
    }
    const header_label = scan.blocks.items[header].label;
    for (scan.blocks.items, 0..) |b, k| {
        if (!in_loop[k]) continue;
        if (b.terminator_at != none) switch (at(words, b.terminator_at).op) {
            .returns, .return_value => return true,
            else => {},
        };
        if (k == header) continue;
        var cursor = b.body;
        while (cursor < b.end) {
            const each = at(words, cursor);
            const operands = each.operands();
            cursor += @intCast(each.words.len);
            if ((each.op != .store and each.op != .copy_memory) or operands.len < 2) continue;
            // A pointer of no variable, a parameter's, is taken for one
            // read past the loop.
            const variable = variableOf(scan, operands[0]);
            if (variable != none) {
                const class = scan.class[variable];
                const read_past = read[variable] or (calls and class == @intFromEnum(spirv.StorageClass.private));
                const local = class == @intFromEnum(spirv.StorageClass.function) or class == @intFromEnum(spirv.StorageClass.private);
                if (class != @intFromEnum(spirv.StorageClass.output) and !(local and read_past)) continue;
            }
            const ahead = try reachedFrom(allocator, words, scan, k, header_label, none);
            for (scan.blocks.items, 0..) |other, j| {
                if (!ahead[j] or !in_loop[j]) continue;
                const successors = successorsOf(words, other);
                for (successors.labels[0..successors.count]) |label| if (label == merge) return true;
            }
        }
    }
    return false;
}

/// The most terminators of a loop merged.
const most_terminators = 16;

/// A loop's terminators at the top level from its header on, in order:
/// the block each one's branch is in, whether it breaks on true, and of
/// each but the last whether the next comes straight after it with
/// nothing between that keeps the two apart; and whether the first is the
/// header's test.
const Chain = struct {
    labels: [most_terminators]u32 = undefined,
    on_true: [most_terminators]bool = undefined,
    joins: [most_terminators]bool = undefined,
    /// Of each but the last, whether the code between it and the next is
    /// within nir_opt_peephole_select's limit.
    flat: [most_terminators]bool = undefined,
    /// Of each but the last, whether the block between it and the next
    /// holds no instruction once vtn has made it NIR and the first round's
    /// passes have run ahead of nir_opt_loop (`vanishes`).
    empty: [most_terminators]bool = undefined,
    count: usize = 0,
    tested: bool = false,
    /// A test on a constant that never breaks, taken away where a merge is
    /// made (none: none): where its branch is, and the block it goes on
    /// to.
    dead_at: u32 = none,
    dead_on: u32 = none,

    fn add(chain: *Chain, scan: *const Scan, made: Terminator) void {
        chain.labels[chain.count] = scan.blocks.items[made.block].label;
        chain.on_true[chain.count] = made.on_true;
        chain.joins[chain.count] = false;
        chain.flat[chain.count] = false;
        chain.empty[chain.count] = false;
        chain.count += 1;
    }
};

fn chainOf(words: []const u32, scan: *const Scan, header: usize, merge: u32, continue_target: u32) Error!?Chain {
    var chain: Chain = .{};
    var current = firstOf(words, scan, header, merge, continue_target) orelse return null;
    // A test on a constant, glslc's of a while (true) at -O0: an if
    // nir_opt_dead_cf takes away before nir_opt_loop runs (nir_to_vir.c:
    // 2264), the loop's first terminator the if past it; none where it
    // always breaks. Where a merge is made, the test is made a branch
    // too.
    if (current.merge_at == none and current.condition < scan.made_at.len and scan.made_at[current.condition] != none) {
        const op = at(words, scan.made_at[current.condition]).op;
        if (op == .constant_true or op == .constant_false) {
            if ((op == .constant_true) == current.on_true) return null;
            if (current.on >= scan.block_of.len or scan.block_of[current.on] == none) return null;
            chain.dead_at = current.branch_at;
            chain.dead_on = current.on;
            current = basicIf(words, scan, scan.block_of[current.on], merge) orelse return null;
        }
    }
    chain.tested = current.merge_at == none;
    chain.add(scan, current);
    while (chain.count < most_terminators) {
        if (current.on == merge or current.on == continue_target or current.on >= scan.block_of.len or scan.block_of[current.on] == none) break;
        const next = basicIf(words, scan, scan.block_of[current.on], merge) orelse break;
        chain.joins[chain.count - 1] = try joins(words, scan, current, next, &chain.flat[chain.count - 1], &chain.empty[chain.count - 1]);
        chain.add(scan, next);
        current = next;
    }
    return chain;
}

/// Whether `first` and `second`, the one straight after the other, may be
/// merged: only what `kindOf` takes for alu between them (an OpPhi there,
/// :690-691, is `.other`), or a store into a variable of the function's
/// own nir_lower_vars_to_ssa takes out, which `phiPast` has found no phi
/// past the loop of; no phi past the second (:702-709), which would name
/// its empty arm's block, taken out; and the first's break and empty arm,
/// the blocks taken out, named by its branch alone. `Error.Branches` where
/// an instruction between is of no kind known here. `flat`: whether the
/// code between is within nir_opt_peephole_select's limit; `empty`: whether
/// none of it is left in NIR.
fn joins(words: []const u32, scan: *const Scan, first: Terminator, second: Terminator, flat: *bool, empty: *bool) Error!bool {
    for ([2]usize{ first.break_block, first.empty_block }) |index| {
        if (index != none and scan.uses[scan.blocks.items[index].label] != 2) return false;
    }
    const between = scan.blocks.items[second.block];
    if (second.on >= scan.block_of.len or scan.block_of[second.on] == none) return false;
    if (scan.blocks.items[scan.block_of[second.on]].phis) return false;
    var cursor = between.body;
    var joined = true;
    var count: u32 = 0;
    empty.* = true;
    while (cursor < between.merge_at) {
        const instruction = at(words, cursor);
        if (!vanishes(scan, instruction)) empty.* = false;
        switch (kindOf(scan, instruction)) {
            .alu => count += peepholeCount(words, scan, instruction),
            .store => if (!localStore(scan, instruction)) {
                joined = false;
            },
            .other => joined = false,
            .unknown => return Error.Branches,
        }
        cursor += @intCast(instruction.words.len);
    }
    flat.* = count <= peephole_limit;
    return joined;
}

/// Whether an instruction between two terminators that `joins` takes
/// leaves none in NIR by the time nir_opt_loop runs in the first round:
/// line information; a copy (vtn_handle_composite); and a load, a store or
/// a chain of a variable of the function's own nir_lower_vars_to_ssa takes
/// out (nir_to_vir.c:2240), the derefs left dead (nir_opt_dce, :2263). An
/// instruction of any other kind is taken to leave one, an operation
/// nir_opt_cse or nir_opt_copy_prop would take out (:2261, :2265) among
/// them, where the merge then ends the walk of the list sooner than
/// Mesa's; and a store of a constant to leave none, where vtn makes its
/// load_const in that block (vtn_const_ssa_value, spirv_to_nir.c:538-541)
/// and no like one ahead of it lets nir_opt_cse take it out, where the
/// walk goes on further than Mesa's (*facet-wide*).
fn vanishes(scan: *const Scan, instruction: spirv.Instruction) bool {
    const operands = instruction.operands();
    return switch (instruction.op) {
        .line, .no_line, .nop, .copy_object => true,
        .store => localStore(scan, instruction),
        .load => operands.len >= 3 and ownVariable(scan, operands[2]),
        .access_chain, .in_bounds_access_chain => operands.len >= 3 and ownVariable(scan, operands[2]),
        else => false,
    };
}

/// Whether `pointer` is, or is a chain into, a variable of the function's
/// own, a private one or an output (`loadKind` and `localStore` have asked
/// whether nir_lower_vars_to_ssa takes it out).
fn ownVariable(scan: *const Scan, pointer: u32) bool {
    const variable = variableOf(scan, pointer);
    if (variable == none) return false;
    const class = scan.class[variable];
    return class == @intFromEnum(spirv.StorageClass.function) or class == @intFromEnum(spirv.StorageClass.private) or class == @intFromEnum(spirv.StorageClass.output);
}

/// v3d's limit of nir_opt_peephole_select's count (nir_to_vir.c:2273-
/// 2278).
const peephole_limit = 24;

/// What nir_opt_peephole_select counts of an instruction `kindOf` takes
/// for alu (nir_opt_peephole_select.c:246-307), no less: an operation for
/// each scalar nir_lower_alu_to_scalar makes (nir_to_vir.c:2259), as
/// nir_opt_algebraic has lowered it for v3dv by the round that flattens
/// the if (v3dv_pipeline.c:164-224: lower_fdiv, lower_fmod, lower_fpow,
/// lower_fsqrt, lower_ffract, lower_flrp32, lower_isign; nir_opt_algebraic.
/// py:546, :1884, :1918, :1921, :2518-2519, :2836), and vtn expands it
/// (vtn_alu.c:930-990, vtn_glsl450.c:150-330, nir_builtin_builder.c:39-160);
/// a move, a vector made or taken apart, a negation and an absolute value
/// (movelike, :250-262), a load or a deref, none. An fmul only an fadd uses
/// and an fsat, which it does not count, are counted here, and what this
/// does not bound, a division by a constant (nir_opt_idiv_const,
/// nir_to_vir.c:2284), a bit field's, a matrix product, or an extended
/// instruction not below, is counted past the limit: no fewer than Mesa's
/// (*facet-wide*).
fn peepholeCount(words: []const u32, scan: *const Scan, instruction: spirv.Instruction) u32 {
    const operands = instruction.operands();
    const over: u32 = peephole_limit + 1;
    const width: u32 = if (operands.len >= 1 and operands[0] < scan.width.len and scan.width[operands[0]] != 0) scan.width[operands[0]] else 4;
    return switch (instruction.op) {
        .load, .access_chain, .in_bounds_access_chain, .sampled_image, .image, .copy_object, .composite_construct, .composite_extract, .composite_insert, .vector_shuffle, .transpose, .bitcast, .s_negate, .f_negate, .nop, .line, .no_line => 0,
        // ieq and bcsel for each component (nir_vector_extract,
        // nir_vector_insert).
        .vector_extract_dynamic => 2 * widthOf(words, scan, operandAt(operands, 2)),
        .vector_insert_dynamic => 2 * width,
        // frcp and fmul; fsub, fmul, ffloor or ftrunc and fdiv's two.
        .f_div => 2 * width,
        .f_mod, .f_rem => 5 * width,
        .u_div, .s_div, .u_mod, .s_rem, .s_mod => if (constantOf(words, scan, operandAt(operands, 3))) over else width,
        // The inot of the other (vtn_alu.c:953-985); two comparisons of
        // each operand with itself and two iors or iands.
        .f_unord_less_than, .f_unord_greater_than, .f_unord_less_than_equal, .f_unord_greater_than_equal => 2 * width,
        .f_ord_not_equal, .f_unord_equal => 5 * width,
        // An fmul for each component and an fadd for each but one.
        .dot, .any, .all => 2 * widthOf(words, scan, operandAt(operands, 2)) - 1,
        .matrix_times_vector => width * (2 * widthOf(words, scan, operandAt(operands, 3)) - 1),
        .vector_times_matrix => width * (2 * widthOf(words, scan, operandAt(operands, 2)) - 1),
        .matrix_times_scalar, .outer_product => 16,
        .matrix_times_matrix, .bit_field_insert, .bit_field_s_extract, .bit_field_u_extract, .bit_reverse, .bit_count, .quantize_to_f16, .i_add_carry, .i_sub_borrow, .u_mul_extended, .s_mul_extended => over,
        .ext_inst => if (operands.len < 4) over else extCount(words, scan, operands, width),
        else => width,
    };
}

/// What `peepholeCount` counts of a GLSL.std.450 instruction, no less than
/// nir_opt_peephole_select does.
fn extCount(words: []const u32, scan: *const Scan, operands: []const u32, width: u32) u32 {
    const n = widthOf(words, scan, operandAt(operands, 4));
    return switch (operands[3]) {
        // FAbs, SAbs: movelike.
        4, 5 => 0,
        // Round, RoundEven, Trunc, Floor, Ceil, Radians, Degrees, Sin, Cos,
        // Exp2, Log2, InverseSqrt, the mins and maxes.
        1, 2, 3, 8, 9, 11, 12, 13, 14, 29, 30, 32, 37, 38, 39, 40, 41, 42 => width,
        // SSign (imin, imax), Fract (fsub, ffloor), Exp and Log (fexp2 or
        // flog2 and an fmul), Sqrt (frcp, frsq), the clamps, Fma.
        7, 10, 27, 28, 31, 43, 44, 45, 50 => 2 * width,
        // FSign, Pow (fexp2, fmul, flog2), Step (slt, fsub).
        6, 26, 48 => 3 * width,
        // Tan (fsin, fcos, an fdiv's two), FMix (flrp lowered).
        15, 46 => 4 * width,
        // SmoothStep: two fsubs, an fdiv's two, fsat, and three more.
        49 => 9 * width,
        // Length: a dot and fsqrt's two; Distance: an fsub more for each
        // component; Normalize: an fdiv's two for each; Cross: ffma and
        // fmul, an ffma lowered two; FaceForward: a dot, flt, bcsel;
        // Reflect: a dot, fmul, and an fmul and fsub for each.
        66 => 2 * n + 1,
        67 => 3 * n + 1,
        69 => 4 * n + 1,
        68 => 9,
        70 => 3 * n,
        71 => 4 * n,
        else => peephole_limit + 1,
    };
}

/// An instruction's operand `k`, or none.
fn operandAt(operands: []const u32, k: usize) u32 {
    return if (k < operands.len) operands[k] else none;
}

/// How many components the value `id` has, 4 where it is not known here.
fn widthOf(words: []const u32, scan: *const Scan, id: u32) u32 {
    if (id >= scan.made_at.len or scan.made_at[id] == none) return 4;
    const made = at(words, scan.made_at[id]).operands();
    if (made.len < 1 or made[0] >= scan.width.len or scan.width[made[0]] == 0) return 4;
    return scan.width[made[0]];
}

/// Whether `id` is a constant.
fn constantOf(words: []const u32, scan: *const Scan, id: u32) bool {
    if (id >= scan.made_at.len or scan.made_at[id] == none) return false;
    return switch (at(words, scan.made_at[id]).op) {
        .constant, .constant_composite, .spec_constant, .spec_constant_composite => true,
        else => false,
    };
}

/// Whether a store is into a variable of the function's own, or a private
/// one, which nir_lower_global_vars_to_local makes one (v3dv_pipeline.c:
/// 408), or through a chain into one, that nir_lower_vars_to_ssa takes
/// out (`Scan.direct`). Of any other a store_deref is left.
fn localStore(scan: *const Scan, instruction: spirv.Instruction) bool {
    const operands = instruction.operands();
    if (operands.len < 2) return false;
    const variable = variableOf(scan, operands[0]);
    if (variable == none or !scan.direct[variable]) return false;
    const class = scan.class[variable];
    return class == @intFromEnum(spirv.StorageClass.function) or class == @intFromEnum(spirv.StorageClass.private);
}

/// A merge: the terminator `from` merged into `into`, of the chain, in
/// v3d_optimize_nir's first round or a later one.
const Step = struct { from: usize, into: usize, first_round: bool };

/// The merges of a chain, in Mesa's order.
fn stepsOf(chain: *const Chain, steps: *[most_terminators]Step) usize {
    var count: usize = 0;
    var left = [_]bool{true} ** most_terminators;
    // The first round: the walk of the body, left to right, each into the
    // next of the same way, until a merge takes the block between out of
    // the list; then the test into the first of them, still a terminator.
    var k: usize = if (chain.tested) 1 else 0;
    while (k + 1 < chain.count) : (k += 1) {
        if (chain.joins[k] and chain.on_true[k] == chain.on_true[k + 1]) {
            steps[count] = .{ .from = k, .into = k + 1, .first_round = true };
            count += 1;
            left[k] = false;
            if (!chain.empty[k]) break;
        }
    }
    if (chain.tested and chain.count > 1 and left[1] and chain.joins[0] and chain.on_true[0] == chain.on_true[1]) {
        steps[count] = .{ .from = 0, .into = 1, .first_round = true };
        count += 1;
        left[0] = false;
    }
    // The later ones: each into the next, left to right, the ifs merged
    // from flattened between them; one merge a round where the block
    // between is taken out, in the same order.
    var previous: ?usize = null;
    for (0..chain.count) |j| {
        if (!left[j]) continue;
        if (previous) |p| {
            // The code between each two, and each if the first round left
            // between them holding code, flattened.
            const joined = for (p..j) |m| {
                if (!chain.joins[m] or (m > p and !chain.flat[m])) break false;
            } else true;
            if (joined) {
                steps[count] = .{ .from = p, .into = j, .first_round = false };
                count += 1;
                left[p] = false;
            }
        }
        previous = j;
    }
    return count;
}

/// An edit of the words: [from, to) made `with`.
const Edit = struct { from: u32, to: u32, with: []const u32 };

/// The id of condition `condition`'s inverse, as nir_opt_algebraic leaves
/// the inot opt_if_simplification makes of it: its own, its opcode
/// swapped (an edit), an unordered comparison's ordered one, an inot's
/// operand, or an OpLogicalNot of it, added to `added`.
fn inverseInto(allocator: std.mem.Allocator, words: []const u32, scan: *const Scan, condition: u32, edits: *std.ArrayList(Edit), added: *std.ArrayList(u32), bound: *u32, most_ids: u32) Error!u32 {
    const made = scan.made_at[condition];
    if (made != none) {
        const c = at(words, made);
        const operands = c.operands();
        const once = scan.uses[condition] == 2;
        if (c.op == .logical_not and operands.len >= 3) return operands[2];
        const swapped: ?spirv.Op = orderedOf(c.op) orelse if (once) (inverseOf(c.op) orelse numberInverseOf(words, scan, c)) else null;
        if (swapped) |inverse| {
            if (once) {
                const with = try allocator.alloc(u32, 1);
                with[0] = (words[made] & 0xFFFF_0000) | @as(u32, @intFromEnum(inverse));
                try edits.append(allocator, .{ .from = made, .to = made + 1, .with = with });
                return condition;
            }
            if (operands.len < 4) return Error.Branches;
            if (bound.* >= most_ids) return Error.Branches;
            const id = bound.*;
            bound.* += 1;
            try added.appendSlice(allocator, &.{ (@as(u32, 5) << 16) | @as(u32, @intFromEnum(inverse)), scan.bool_type, id, operands[2], operands[3] });
            return id;
        }
    }
    if (bound.* >= most_ids) return Error.Branches;
    const id = bound.*;
    bound.* += 1;
    try added.appendSlice(allocator, &.{ (@as(u32, 4) << 16) | @as(u32, @intFromEnum(spirv.Op.logical_not)), scan.bool_type, id, condition });
    return id;
}

/// The words with `first` merged into `second` (merge_terminators,
/// nir_opt_loop.c:553-598): in the first round of the same way, their ior
/// or iand; in a later one the ior of each as it breaks on true.
fn mergedPair(allocator: std.mem.Allocator, words: []const u32, scan: *const Scan, first: Terminator, second: Terminator, merge: u32, first_round: bool, most_ids: u32) Error![]const u32 {
    var bound = words[3];
    if (scan.bool_type == none) return Error.Branches;
    if (first_round and first.on_true != second.on_true) return Error.Branches;
    var edits: std.ArrayList(Edit) = .empty;
    var added: std.ArrayList(u32) = .empty;
    // Each condition as the merged if reads it: as it is in the first
    // round; in a later one of the way each breaks, or of its inverse
    // where it breaks on false, opt_if_simplification having made it an
    // if on the inot.
    var conditions = [2]u32{ second.condition, first.condition };
    const ors = !first_round or first.on_true;
    const swap = !first_round and !second.on_true;
    if (!first_round) for ([2]Terminator{ second, first }, 0..) |each, k| {
        if (!each.on_true) conditions[k] = try inverseInto(allocator, words, scan, each.condition, &edits, &added, &bound, most_ids);
    };
    if (bound >= most_ids) return Error.Branches;
    const merged_id = bound;
    bound += 1;
    try added.appendSlice(allocator, &.{ (@as(u32, 5) << 16) | @as(u32, @intFromEnum(if (ors) spirv.Op.logical_or else spirv.Op.logical_and)), scan.bool_type, merged_id, conditions[0], conditions[1] });
    // Ahead of the second's OpSelectionMerge.
    try edits.append(allocator, .{ .from = second.merge_at, .to = second.merge_at, .with = added.items });
    // The second's branch on the merged condition, its break the true way
    // where the merge is an ior. Its break and its empty arm, where each
    // is a block of its own, are no block in NIR (vtn makes an if's arms
    // its blocks, which holds nothing of a block of a branch alone): the
    // ways go straight to the loop's merge block and the if's, the blocks
    // taken out, as the first's are.
    const branch = at(words, second.branch_at);
    const ways = branch.operands()[1..3];
    const new_branch = try allocator.alloc(u32, 4);
    new_branch[0] = (@as(u32, 4) << 16) | @as(u32, @intFromEnum(spirv.Op.branch_conditional));
    new_branch[1] = merged_id;
    new_branch[2] = if (swap) ways[1] else ways[0];
    new_branch[3] = if (swap) ways[0] else ways[1];
    for ([2]usize{ second.break_block, second.empty_block }, [2]u32{ merge, second.on }) |index, to| if (index != none) {
        const b = scan.blocks.items[index];
        if (scan.uses[b.label] != 2) continue;
        for (new_branch[2..4]) |*way| if (way.* == b.label) {
            way.* = to;
        };
        try edits.append(allocator, .{ .from = b.at, .to = b.end, .with = &.{} });
    };
    try edits.append(allocator, .{ .from = second.branch_at, .to = second.branch_at + @as(u32, @intCast(branch.words.len)), .with = new_branch });
    // The first if, its break taken out, its code nir_opt_peephole_select
    // flattens: a branch to its merge block, its arms taken out.
    const jump = try allocator.alloc(u32, 2);
    jump[0] = (@as(u32, 2) << 16) | @as(u32, @intFromEnum(spirv.Op.branch));
    jump[1] = first.on;
    const first_branch = at(words, first.branch_at);
    const first_from = if (first.merge_at != none) first.merge_at else first.branch_at;
    try edits.append(allocator, .{ .from = first_from, .to = first.branch_at + @as(u32, @intCast(first_branch.words.len)), .with = jump });
    for ([2]usize{ first.break_block, first.empty_block }) |index| if (index != none) {
        const b = scan.blocks.items[index];
        try edits.append(allocator, .{ .from = b.at, .to = b.end, .with = &.{} });
    };
    std.mem.sort(Edit, edits.items, {}, struct {
        fn less(_: void, a: Edit, b: Edit) bool {
            return a.from < b.from or (a.from == b.from and a.to < b.to);
        }
    }.less);
    var out: std.ArrayList(u32) = .empty;
    var from: u32 = 0;
    for (edits.items) |edit| {
        if (edit.from < from) return Error.Branches;
        try out.appendSlice(allocator, words[from..edit.from]);
        try out.appendSlice(allocator, edit.with);
        from = edit.to;
    }
    try out.appendSlice(allocator, words[from..]);
    out.items[3] = bound;
    return out.items;
}

/// The terminator of the chain whose branch is in the block labelled
/// `label`, in the words as they are now: the test, or an if of a break.
fn terminatorAt(words: []const u32, scan: *const Scan, label: u32, header: usize, merge: u32, continue_target: u32, header_test: bool) Error!Terminator {
    if (label >= scan.block_of.len or scan.block_of[label] == none) return Error.Branches;
    if (header_test) {
        const first = firstOf(words, scan, header, merge, continue_target) orelse return Error.Branches;
        if (scan.blocks.items[first.block].label != label) return Error.Branches;
        return first;
    }
    return basicIf(words, scan, scan.block_of[label], merge) orelse Error.Branches;
}

/// The module's words with each loop's terminators merged as
/// opt_loop_merge_terminators merges them, in Mesa's order; the words
/// themselves where none is.
pub fn merged(module: []const u32, allocator: std.mem.Allocator, most_ids: u32) Error![]const u32 {
    if (module.len < 5 or module[3] > most_ids) return module;
    var words = module;
    const start = scanned(allocator, words) catch |err| switch (err) {
        error.Unread => return words,
        else => |other| return other,
    };
    var headers: std.ArrayList(u32) = .empty;
    for (start.blocks.items) |b| {
        if (b.merge_at != none and at(words, b.merge_at).op == .loop_merge) try headers.append(allocator, b.label);
    }
    for (headers.items) |header_label| {
        var scan = scanned(allocator, words) catch |err| switch (err) {
            error.Unread => return words,
            else => |other| return other,
        };
        const header = scan.block_of[header_label];
        const loop_merge = at(words, scan.blocks.items[header].merge_at);
        if (loop_merge.operands().len < 2) continue;
        const merge = loop_merge.operands()[0];
        const continue_target = loop_merge.operands()[1];
        if (merge >= scan.block_of.len or scan.block_of[merge] == none) continue;
        // A phi past the loop (:654-658).
        if (scan.blocks.items[scan.block_of[merge]].phis) continue;
        if (try phiPast(allocator, words, &scan, header, merge)) continue;
        const chain = try chainOf(words, &scan, header, merge, continue_target) orelse continue;
        var steps: [most_terminators]Step = undefined;
        const count = stepsOf(&chain, &steps);
        if (count > 0 and chain.dead_at != none) {
            const dead = at(words, chain.dead_at);
            var out: std.ArrayList(u32) = .empty;
            try out.appendSlice(allocator, words[0..chain.dead_at]);
            try out.appendSlice(allocator, &.{ (@as(u32, 2) << 16) | @as(u32, @intFromEnum(spirv.Op.branch)), chain.dead_on });
            try out.appendSlice(allocator, words[chain.dead_at + @as(u32, @intCast(dead.words.len)) ..]);
            words = out.items;
        }
        for (steps[0..count]) |step| {
            scan = scanned(allocator, words) catch |err| switch (err) {
                error.Unread => return words,
                else => |other| return other,
            };
            const now_header = scan.block_of[header_label];
            const from = try terminatorAt(words, &scan, chain.labels[step.from], now_header, merge, continue_target, chain.tested and step.from == 0);
            const into = try terminatorAt(words, &scan, chain.labels[step.into], now_header, merge, continue_target, false);
            words = try mergedPair(allocator, words, &scan, from, into, merge, step.first_round, most_ids);
        }
    }
    return words;
}

/// The module's words with the terminator whose branch is in the block
/// labelled `label` taken out of the loop whose merge block is labelled
/// `merge`, as process_loops deletes each of a known trip count but the
/// limiting one, where its arm that goes on is empty
/// (nir_opt_loop_unroll.c:1026-1058; since 1.302): the if goes, its
/// condition left unused (nir_cf_node_remove, :1051). Of the test, a
/// branch of no selection, the branch becomes one to the way that goes
/// on; of an if, its OpSelectionMerge goes too, and its break where that
/// is a block of its own. The pair of each phi in the merge block of the
/// way that went is taken out (nir_control_flow.c:453, :477-479). An if
/// whose break arm holds code, or whose way on is no empty arm:
/// `Error.Branches`. A do-while loop's test, whose other way is back to
/// the header, becomes the branch back (since 1.303; refused before,
/// which took the loop's header as well).
pub fn deleted(module: []const u32, allocator: std.mem.Allocator, merge: u32, label: u32) Error![]const u32 {
    const words = module;
    var scan = scanned(allocator, words) catch |err| switch (err) {
        error.Unread => return Error.Branches,
        else => |other| return other,
    };
    if (label >= scan.block_of.len or scan.block_of[label] == none) return Error.Branches;
    if (merge >= scan.block_of.len or scan.block_of[merge] == none) return Error.Branches;
    const b = scan.blocks.items[scan.block_of[label]];
    if (b.terminator_at == none) return Error.Branches;
    const branch = at(words, b.terminator_at);
    if (branch.op != .branch_conditional or branch.operands().len < 3) return Error.Branches;
    const ways = branch.operands()[1..3];
    if (ways[0] == ways[1]) return Error.Branches;
    // The way that leaves, the block it leaves from, and the way on.
    var from_block = label;
    var break_block: usize = none;
    var on: u32 = none;
    var edits: std.ArrayList(Edit) = .empty;
    const selection = b.merge_at != none and at(words, b.merge_at).op == .selection_merge;
    if (selection) {
        const terminator = basicIf(words, &scan, scan.block_of[label], merge) orelse return Error.Branches;
        on = if (terminator.on_true) ways[1] else ways[0];
        if (terminator.break_block != none) {
            break_block = terminator.break_block;
            from_block = scan.blocks.items[break_block].label;
        }
    } else {
        // The test: one way the merge block, the other no way back.
        const k: usize = if (ways[0] == merge) 0 else if (ways[1] == merge) 1 else return Error.Branches;
        on = ways[1 - k];
    }
    const jump = try allocator.alloc(u32, 2);
    jump[0] = (@as(u32, 2) << 16) | @as(u32, @intFromEnum(spirv.Op.branch));
    jump[1] = on;
    const branch_from = if (selection) b.merge_at else b.terminator_at;
    try edits.append(allocator, .{ .from = branch_from, .to = b.terminator_at + @as(u32, @intCast(branch.words.len)), .with = jump });
    if (break_block != none) {
        const gone = scan.blocks.items[break_block];
        try edits.append(allocator, .{ .from = gone.at, .to = gone.end, .with = &.{} });
    }
    // Each phi of the merge block, the pair of the way that went out.
    const merge_block = scan.blocks.items[scan.block_of[merge]];
    var named: u32 = 0;
    var cursor = merge_block.body;
    while (cursor < merge_block.terminator_at) {
        const each = at(words, cursor);
        const size: u32 = @intCast(each.words.len);
        if (each.op == .phi) {
            const operands = each.operands();
            if (operands.len < 4 or operands.len % 2 != 0) return Error.Branches;
            var kept: std.ArrayList(u32) = .empty;
            try kept.appendSlice(allocator, operands[0..2]);
            var pair: usize = 2;
            while (pair + 1 < operands.len) : (pair += 2) {
                if (operands[pair + 1] == from_block) {
                    named += 1;
                    continue;
                }
                try kept.appendSlice(allocator, operands[pair .. pair + 2]);
            }
            if (kept.items.len == operands.len) {
                cursor += size;
                continue;
            }
            if (kept.items.len < 4) return Error.Branches;
            const made = try allocator.alloc(u32, kept.items.len + 1);
            made[0] = (@as(u32, @intCast(made.len)) << 16) | @as(u32, @intFromEnum(spirv.Op.phi));
            @memcpy(made[1..], kept.items);
            try edits.append(allocator, .{ .from = cursor, .to = cursor + size, .with = made });
        } else if (each.op != .line and each.op != .no_line and each.op != .nop) break;
        cursor += size;
    }
    // A break block no other branch goes to: its label named by its
    // OpLabel, the branch, and the phis.
    if (break_block != none and scan.uses[from_block] != 2 + named) return Error.Branches;
    std.mem.sort(Edit, edits.items, {}, struct {
        fn less(_: void, x: Edit, y: Edit) bool {
            return x.from < y.from or (x.from == y.from and x.to < y.to);
        }
    }.less);
    var out: std.ArrayList(u32) = .empty;
    var from: u32 = 0;
    for (edits.items) |edit| {
        if (edit.from < from) return Error.Branches;
        try out.appendSlice(allocator, words[from..edit.from]);
        try out.appendSlice(allocator, edit.with);
        from = edit.to;
    }
    try out.appendSlice(allocator, words[from..]);
    return out.items;
}

const testing = std.testing;
const reference = @import("glslc_reference.zig");

const test_most_ids = 4096;

test "process_loops' deletion of a terminator on the words: the header's test, its pair taken out of the phi past the loop; an if of a break alone, its block too; a do-while's test, whose other way is back to the header, made the branch back (since 1.302; the do-while's refused until 1.303)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const allocator = arena.allocator();
    // glslc_break_limits: the header %16 and its test, the merge block
    // %18 and its phi of the test's way and the break's, the break's if
    // in %17, its break the block %38.
    const words = &reference.glslc_break_limits;
    const no_test = try deleted(words, allocator, 18, 16);
    try testing.expectEqual(@as(usize, 1), try countOf(no_test, .branch_conditional));
    try testing.expectEqual(@as(usize, 1), try countOf(no_test, .loop_merge));
    // The branch two words shorter, the phi's pair two.
    try testing.expectEqual(words.len - 4, no_test.len);
    const no_break = try deleted(words, allocator, 18, 17);
    try testing.expectEqual(@as(usize, 1), try countOf(no_break, .branch_conditional));
    try testing.expectEqual(@as(usize, 0), try countOf(no_break, .selection_merge));
    // The OpSelectionMerge and the branch five words shorter, the break's
    // block four, the phi's pair two.
    try testing.expectEqual(words.len - 11, no_break.len);
    // glslc_three_do_while: its test in its continue target %19, its
    // other way the header %16, the merge block's one phi of three
    // pairs: the branch back two words shorter, the phi's pair two.
    const three = &reference.glslc_three_do_while;
    const no_while = try deleted(three, allocator, 18, 19);
    try testing.expectEqual(try countOf(three, .branch_conditional) - 1, try countOf(no_while, .branch_conditional));
    try testing.expectEqual(@as(usize, 1), try countOf(no_while, .loop_merge));
    try testing.expectEqual(three.len - 4, no_while.len);
    try testing.expect(try madeOnce(allocator, no_while));
}

/// How many instructions of `op` the module `words` holds.
fn countOf(words: []const u32, op: spirv.Op) !usize {
    var count: usize = 0;
    var reader = spirv.Reader.of(words);
    while (try reader.next()) |instruction| {
        if (instruction.op == op) count += 1;
    }
    return count;
}

/// Whether each id a function of the module `words` names is within its
/// bound, each it makes made once, and each branch's way a block of it.
fn madeOnce(allocator: std.mem.Allocator, words: []const u32) !bool {
    const bound = words[3];
    const made = try allocator.alloc(bool, bound);
    @memset(made, false);
    const labels = try allocator.alloc(bool, bound);
    @memset(labels, false);
    var in_function = false;
    var reader = spirv.Reader.of(words);
    while (try reader.next()) |instruction| {
        const operands = instruction.operands();
        if (instruction.op == .function) in_function = true;
        if (!in_function) continue;
        for (operands, 0..) |word, k| {
            if (!functions.literalAt(instruction.op, k) and word >= bound) return false;
        }
        if (resultOf(instruction)) |id| {
            if (made[id]) return false;
            made[id] = true;
        }
        if (instruction.op == .label) labels[operands[0]] = true;
    }
    reader = spirv.Reader.of(words);
    while (try reader.next()) |instruction| {
        const operands = instruction.operands();
        const ways: []const u32 = switch (instruction.op) {
            .branch => operands[0..1],
            .branch_conditional => operands[1..3],
            .selection_merge => operands[0..1],
            .loop_merge => operands[0..2],
            else => continue,
        };
        for (ways) |way| if (!labels[way]) return false;
    }
    return true;
}

test "a loop's test and the if of a break straight after it are merged on the words: the ior of the break's condition and the test's inverse, its comparison's opcode swapped in place, one id more, the blocks of the break taken out (since 1.300)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const allocator = arena.allocator();
    // `if (i == 2) break;` after `i < 4`, at -O; and a value stored
    // between the two at -O0, which no block past the loop reads.
    for ([_][]const u32{ &reference.glslc_break_on_counter, &reference.glslc_merge_local_o0 }) |words| {
        const made = try merged(words, allocator, test_most_ids);
        try testing.expect(try madeOnce(allocator, made));
        try testing.expectEqual(words[3] + 1, made[3]);
        try testing.expectEqual(try countOf(words, .logical_or) + 1, try countOf(made, .logical_or));
        try testing.expectEqual(try countOf(words, .logical_not), try countOf(made, .logical_not));
        try testing.expectEqual(try countOf(words, .s_less_than) - 1, try countOf(made, .s_less_than));
        try testing.expectEqual(try countOf(words, .s_greater_than_equal) + 1, try countOf(made, .s_greater_than_equal));
        try testing.expectEqual(try countOf(words, .branch_conditional) - 1, try countOf(made, .branch_conditional));
        try testing.expectEqual(try countOf(words, .label) - 1, try countOf(made, .label));
    }
    // A loop in a loop, each merged; three in a module, one of two that
    // break on false, an iand.
    const twice = try merged(&reference.glslc_break_in_break, allocator, test_most_ids);
    try testing.expect(try madeOnce(allocator, twice));
    try testing.expectEqual(reference.glslc_break_in_break[3] + 2, twice[3]);
    try testing.expectEqual(@as(usize, 2), try countOf(twice, .logical_or));
    const thrice = try merged(&reference.glslc_complex_loops, allocator, test_most_ids);
    try testing.expect(try madeOnce(allocator, thrice));
    try testing.expectEqual(reference.glslc_complex_loops[3] + 3, thrice[3]);
    try testing.expectEqual(try countOf(&reference.glslc_complex_loops, .logical_or) + 2, try countOf(thrice, .logical_or));
    try testing.expectEqual(try countOf(&reference.glslc_complex_loops, .logical_and) + 1, try countOf(thrice, .logical_and));
}

test "two terminators that break on false are merged into their iand, the empty arm's block and the break's taken out; a float test that breaks on false is an OpLogicalNot (since 1.300)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const allocator = arena.allocator();
    // At -O the break's block past the if's merge block; at -O0 an empty
    // true arm of a block of its own and the break's.
    for ([_][]const u32{ &reference.glslc_merge_and, &reference.glslc_merge_and_o0 }, [_]usize{ 1, 2 }) |words, blocks| {
        const made = try merged(words, allocator, test_most_ids);
        try testing.expect(try madeOnce(allocator, made));
        try testing.expectEqual(words[3] + 1, made[3]);
        try testing.expectEqual(try countOf(words, .logical_and) + 1, try countOf(made, .logical_and));
        try testing.expectEqual(try countOf(words, .logical_or), try countOf(made, .logical_or));
        try testing.expectEqual(try countOf(words, .s_less_than), try countOf(made, .s_less_than));
        try testing.expectEqual(try countOf(words, .label) - blocks, try countOf(made, .label));
    }
    // A first on true and a second on false: the second's inverse, an
    // OpLogicalNot of its float comparison.
    for ([_][]const u32{ &reference.glslc_merge_float, &reference.glslc_merge_float_o0, &reference.glslc_merge_swap, &reference.glslc_merge_swap_o0 }) |words| {
        const made = try merged(words, allocator, test_most_ids);
        try testing.expect(try madeOnce(allocator, made));
        try testing.expectEqual(words[3] + 2, made[3]);
        try testing.expectEqual(try countOf(words, .logical_not) + 1, try countOf(made, .logical_not));
        try testing.expectEqual(try countOf(words, .logical_or) + 1, try countOf(made, .logical_or));
        try testing.expectEqual(try countOf(words, .f_ord_less_than), try countOf(made, .f_ord_less_than));
    }
}

test "no merge where the loop's merge block has a phi, or a texture is read between the two, or a variable stored between them is read past the loop, or an output; no id past most_ids (since 1.300)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const allocator = arena.allocator();
    for ([_][]const u32{ &reference.glslc_merge_exit_value, &reference.glslc_merge_exit_value_o0, &reference.glslc_merge_texture, &reference.glslc_merge_output_o0 }) |words| {
        const made = try merged(words, allocator, test_most_ids);
        try testing.expectEqual(words.ptr, made.ptr);
    }
    // One id more than the bound allows.
    const words: []const u32 = &reference.glslc_break_on_counter;
    try testing.expectError(Error.Branches, merged(words, allocator, words[3]));
    const made = try merged(words, allocator, words[3] + 1);
    try testing.expectEqual(words[3] + 1, made[3]);
}

/// The instruction that makes `id` in the module `words`, or null.
fn madeBy(words: []const u32, id: u32) !?spirv.Instruction {
    var reader = spirv.Reader.of(words);
    var in_function = false;
    while (try reader.next()) |instruction| {
        if (instruction.op == .function) in_function = true;
        if (!in_function) continue;
        if (resultOf(instruction)) |made| if (made == id) return instruction;
    }
    return null;
}

/// The condition of the module's last if on an OpLogicalOr, an
/// OpLogicalAnd or an OpLogicalNot, written out: each of those of its
/// operands, each other instruction its opcode's name; Mesa's grouping of
/// the terminators merged.
fn shapeOf(allocator: std.mem.Allocator, words: []const u32) ![]const u8 {
    var condition: ?u32 = null;
    var reader = spirv.Reader.of(words);
    while (try reader.next()) |instruction| {
        if (instruction.op != .branch_conditional) continue;
        const made = try madeBy(words, instruction.operands()[0]) orelse continue;
        if (made.op == .logical_or or made.op == .logical_and or made.op == .logical_not) condition = instruction.operands()[0];
    }
    var out: std.ArrayList(u8) = .empty;
    if (condition) |id| try writeShape(allocator, &out, words, id);
    return out.items;
}

fn writeShape(allocator: std.mem.Allocator, out: *std.ArrayList(u8), words: []const u32, id: u32) !void {
    const made = try madeBy(words, id) orelse return out.appendSlice(allocator, "?");
    const operands = made.operands();
    switch (made.op) {
        .logical_or, .logical_and => {
            try out.appendSlice(allocator, if (made.op == .logical_or) "or(" else "and(");
            try writeShape(allocator, out, words, operands[2]);
            try out.append(allocator, ',');
            try writeShape(allocator, out, words, operands[3]);
            try out.append(allocator, ')');
        },
        .logical_not => {
            try out.appendSlice(allocator, "not(");
            try writeShape(allocator, out, words, operands[2]);
            try out.append(allocator, ')');
        },
        else => try out.appendSlice(allocator, @tagName(made.op)),
    }
}

test "two breaks past the loop's test are merged with each other first and then with the test, the ior of their ior and the test's inverse, in Mesa's rounds; an else arm's break on an equality is made one on its inverse in place, a test on true taken away; a storage buffer's load, a derivative or a built-in between keeps the two apart (since 1.300)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const allocator = arena.allocator();
    // With glslc -g, an OpLine in each break's block, which Mesa keeps no
    // instruction of.
    for ([_][]const u32{ &reference.glslc_merge_two_breaks, &reference.glslc_merge_two_breaks_o0, &reference.glslc_merge_two_breaks_g }) |words| {
        const made = try merged(words, allocator, test_most_ids);
        try testing.expect(try madeOnce(allocator, made));
        try testing.expectEqual(words[3] + 2, made[3]);
        try testing.expectEqual(try countOf(words, .logical_or) + 2, try countOf(made, .logical_or));
        try testing.expectEqual(try countOf(words, .branch_conditional) - 2, try countOf(made, .branch_conditional));
        try testing.expectEqualStrings("or(or(f_ord_greater_than,f_ord_greater_than),s_greater_than_equal)", try shapeOf(allocator, made));
    }
    // fneu for an feq used once, ine for an ieq of bools; at -O0 the test
    // on true taken away too.
    const equalities = [_]struct { words: []const u32, from: spirv.Op, to: spirv.Op, tests: usize }{
        .{ .words = &reference.glslc_merge_equal, .from = .f_ord_equal, .to = .f_unord_not_equal, .tests = 1 },
        .{ .words = &reference.glslc_merge_equal_o0, .from = .f_ord_equal, .to = .f_unord_not_equal, .tests = 2 },
        .{ .words = &reference.glslc_merge_logical_equal, .from = .logical_equal, .to = .logical_not_equal, .tests = 1 },
        .{ .words = &reference.glslc_merge_logical_equal_o0, .from = .logical_equal, .to = .logical_not_equal, .tests = 2 },
    };
    for (equalities) |each| {
        const made = try merged(each.words, allocator, test_most_ids);
        try testing.expect(try madeOnce(allocator, made));
        try testing.expectEqual(each.words[3] + 1, made[3]);
        try testing.expectEqual(try countOf(each.words, each.from) - 1, try countOf(made, each.from));
        try testing.expectEqual(try countOf(each.words, each.to) + 1, try countOf(made, each.to));
        try testing.expectEqual(try countOf(each.words, .logical_or) + 1, try countOf(made, .logical_or));
        try testing.expectEqual(try countOf(each.words, .logical_not), try countOf(made, .logical_not));
        try testing.expectEqual(try countOf(each.words, .branch_conditional) - each.tests, try countOf(made, .branch_conditional));
    }
    // A test on FUnordLessThanEqual, vtn's inot of an flt, merged on the
    // flt; at -O0 one on an OpLogicalNot, on its operand.
    const not_test = try merged(&reference.glslc_merge_not_test, allocator, test_most_ids);
    try testing.expect(try madeOnce(allocator, not_test));
    try testing.expectEqual(reference.glslc_merge_not_test[3] + 1, not_test[3]);
    try testing.expectEqual(try countOf(&reference.glslc_merge_not_test, .f_unord_less_than_equal) - 1, try countOf(not_test, .f_unord_less_than_equal));
    try testing.expectEqual(try countOf(&reference.glslc_merge_not_test, .f_ord_greater_than) + 1, try countOf(not_test, .f_ord_greater_than));
    try testing.expectEqual(try countOf(&reference.glslc_merge_not_test, .logical_not), try countOf(not_test, .logical_not));
    const not_test_o0 = try merged(&reference.glslc_merge_not_test_o0, allocator, test_most_ids);
    try testing.expect(try madeOnce(allocator, not_test_o0));
    try testing.expectEqual(reference.glslc_merge_not_test_o0[3] + 1, not_test_o0[3]);
    try testing.expectEqual(try countOf(&reference.glslc_merge_not_test_o0, .logical_not), try countOf(not_test_o0, .logical_not));
    try testing.expectEqual(try countOf(&reference.glslc_merge_not_test_o0, .logical_or) + 1, try countOf(not_test_o0, .logical_or));
    // More than 24 operations between the two breaks: merged with each
    // other, and the test, an if away from them in Mesa, not.
    for ([_][]const u32{ &reference.glslc_merge_costly, &reference.glslc_merge_costly_o0 }) |words| {
        const made = try merged(words, allocator, test_most_ids);
        try testing.expect(try madeOnce(allocator, made));
        try testing.expectEqual(words[3] + 1, made[3]);
        try testing.expectEqual(try countOf(words, .logical_or) + 1, try countOf(made, .logical_or));
        try testing.expectEqual(try countOf(words, .s_less_than), try countOf(made, .s_less_than));
        try testing.expectEqual(try countOf(words, .branch_conditional) - 1, try countOf(made, .branch_conditional));
    }
    // An array stored at the counter between the two breaks: the test
    // merged with the first, the two breaks not.
    const indirect = try merged(&reference.glslc_merge_indirect_o0, allocator, test_most_ids);
    try testing.expect(try madeOnce(allocator, indirect));
    try testing.expectEqual(reference.glslc_merge_indirect_o0[3] + 1, indirect[3]);
    try testing.expectEqual(try countOf(&reference.glslc_merge_indirect_o0, .logical_or) + 1, try countOf(indirect, .logical_or));
    try testing.expectEqual(try countOf(&reference.glslc_merge_indirect_o0, .branch_conditional) - 1, try countOf(indirect, .branch_conditional));
    // Kept apart: a storage buffer's load, a derivative, gl_FrontFacing,
    // a system value's intrinsic, and an interpolation between the two;
    // and every terminator of a loop past which nir_lower_vars_to_ssa
    // makes a phi: a global read in a function called past the loop, an
    // output stored between two breaks, a return's flag, and a variable
    // stored between two breaks of a loop in a loop and read in it, on the
    // outer loop's next trip.
    for ([_][]const u32{ &reference.glslc_merge_ssbo, &reference.glslc_merge_derivative, &reference.glslc_merge_front_facing, &reference.glslc_merge_centroid, &reference.glslc_merge_private_call_o0, &reference.glslc_merge_output_between_o0, &reference.glslc_merge_return_o0, &reference.glslc_merge_nested_read_o0 }) |words| {
        const made = try merged(words, allocator, test_most_ids);
        try testing.expectEqual(words.ptr, made.ptr);
    }
}

test "the walk of a list ends at a merge that takes the block between out of it: three breaks past a test merged one a round, the test with the first two; an else arm's break merged once opt_if_simplification has made it one on the inot; an flt of operands of no NaN made an fge; an atan between two breaks past the limit; gl_FragCoord an input's load (since 1.300)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const allocator = arena.allocator();
    const shapes = [_]struct { words: []const u32, shape: []const u8, ids: u32 }{
        // The first two in the first round, the walk ending there; the
        // test in the second, the third in the third.
        .{ .words = &reference.glslc_merge_three, .shape = "or(f_ord_greater_than,or(or(f_ord_greater_than,f_ord_greater_than),s_greater_than_equal))", .ids = 3 },
        .{ .words = &reference.glslc_merge_three_o0, .shape = "or(f_ord_greater_than,or(or(f_ord_greater_than,f_ord_greater_than),s_greater_than_equal))", .ids = 3 },
        // Two on true merged in the first round; two in else arms, one a
        // round, each on its inverse, an OpLogicalNot of an flt of a value
        // not known to be a number.
        .{ .words = &reference.glslc_merge_sides, .shape = "or(not(f_ord_less_than),or(not(f_ord_less_than),or(f_ord_greater_than,s_greater_than_equal)))", .ids = 5 },
        .{ .words = &reference.glslc_merge_sides_o0, .shape = "or(not(f_ord_less_than),or(not(f_ord_less_than),or(f_ord_greater_than,s_greater_than_equal)))", .ids = 5 },
        // Three breaks on conditions made ahead of the first, the blocks
        // between empty: merged in the first round, the walk going on past
        // each; the test in the second.
        .{ .words = &reference.glslc_merge_early, .shape = "or(or(f_ord_greater_than,or(f_ord_greater_than,f_ord_greater_than)),s_greater_than_equal)", .ids = 3 },
        .{ .words = &reference.glslc_merge_early_o0, .shape = "or(or(load,or(load,load)),s_greater_than_equal)", .ids = 3 },
        // Each break on a comparison made in the block between, which NIR
        // keeps: the walk ends at the first merge, as for glslc_merge_three.
        .{ .words = &reference.glslc_merge_compare, .shape = "or(f_ord_greater_than,or(or(f_ord_greater_than,f_ord_greater_than),s_greater_than_equal))", .ids = 3 },
        // An output read and stores into locals between the first two, none
        // left in NIR: the walk goes on.
        .{ .words = &reference.glslc_merge_quiet_o0, .shape = "or(or(load,or(load,load)),s_greater_than_equal)", .ids = 3 },
        // abs(-float(i)) * 0.5 + 1.0 < 3.5 made >= in place.
        .{ .words = &reference.glslc_merge_number, .shape = "or(f_ord_greater_than,f_ord_greater_than_equal)", .ids = 1 },
        .{ .words = &reference.glslc_merge_number_o0, .shape = "or(f_ord_greater_than,f_ord_greater_than_equal)", .ids = 1 },
        // The two breaks merged, the if left around the atan's code never
        // flattened, the test not merged.
        .{ .words = &reference.glslc_merge_atan, .shape = "or(f_ord_greater_than,i_equal)", .ids = 1 },
        .{ .words = &reference.glslc_merge_builtin, .shape = "or(f_ord_greater_than,s_greater_than_equal)", .ids = 1 },
    };
    for (shapes) |each| {
        const made = try merged(each.words, allocator, test_most_ids);
        try testing.expect(try madeOnce(allocator, made));
        try testing.expectEqual(each.words[3] + each.ids, made[3]);
        try testing.expectEqualStrings(each.shape, try shapeOf(allocator, made));
    }
    for ([_][]const u32{ &reference.glslc_merge_number, &reference.glslc_merge_number_o0 }) |words| {
        const made = try merged(words, allocator, test_most_ids);
        try testing.expectEqual(try countOf(words, .f_ord_less_than) - 1, try countOf(made, .f_ord_less_than));
    }
    const atan = try merged(&reference.glslc_merge_atan, allocator, test_most_ids);
    try testing.expectEqual(try countOf(&reference.glslc_merge_atan, .s_less_than), try countOf(atan, .s_less_than));
    try testing.expectEqual(try countOf(&reference.glslc_merge_atan, .branch_conditional) - 1, try countOf(atan, .branch_conditional));
}

test "nir_opt_peephole_select's count of each operation, no less than Mesa's, once vtn, nir_lower_alu_to_scalar and nir_opt_algebraic have made it NIR for v3dv: fdiv 2, fmod 5, Fract 2, Pow 3, Normalize of a vec3 13, Length of a vec2 5, a dot of vec4s 7, FClamp 2, SmoothStep 9, Cross 9, a mat2 times a vec2 6, a vec4 times a scalar 4, a vec4's dynamic extract 8, an unordered comparison 2, a division by a constant and Atan2 past the limit (since 1.300)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const allocator = arena.allocator();
    const words: []const u32 = &reference.glslc_count_ops;
    const scan = try scanned(allocator, words);
    var total: u32 = 0;
    var in_function = false;
    var reader = spirv.Reader.of(words);
    while (try reader.next()) |instruction| {
        if (instruction.op == .function) in_function = true;
        if (!in_function or kindOf(&scan, instruction) != .alu) continue;
        total += peepholeCount(words, &scan, instruction);
    }
    // Those above, 13 fadds, a division by a value, an iadd, an iand, a
    // conversion and a bcsel of one each; the loads, chains, shuffles and
    // vectors made or taken apart none.
    try testing.expectEqual(@as(u32, 2 + 5 + 2 + 3 + 13 + 5 + 7 + 2 + 9 + 9 + 6 + 4 + 8 + 2 + 2 * (peephole_limit + 1) + 13 + 1 + 1 + 1 + 1 + 1), total);
}
