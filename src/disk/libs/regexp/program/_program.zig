// SPDX-License-Identifier: MIT
//! What a compiled pattern is: a block of an 8-byte header, the program,
//! and the groups' names. The header is the flags (16 bits), the groups
//! with the whole match (8), the registers the loops use (8) and the
//! program's length in bytes (32). The program is a run of instructions,
//! each an opcode byte and its operands, numbers little-endian at any
//! alignment; a jump is a 32-bit offset from the end of its operand. The
//! names, when a group has one, follow: for each group after the whole
//! match its name and a NUL - an empty name for a group without one.

/// The header's fields, by their offsets.
pub const header_flags = 0;
pub const header_groups = 2;
pub const header_registers = 3;
pub const header_length = 4;
pub const header_size = 8;

/// The flags of `CompileRegExp`, and one of the library's own: the
/// pattern names a group.
pub const flag_named_groups: u16 = 1 << 15;

/// The most groups, the whole match counted, and loop registers.
pub const max_groups = 255;
pub const max_registers = 255;

/// The instructions; the comment gives the operands after the opcode.
pub const Op = enum(u8) {
    invalid,
    /// A character, 16 bits; `char_i` compares without care for case.
    char,
    char_i,
    /// A character, 32 bits.
    char32,
    char32_i,
    /// Any character but a line terminator.
    dot,
    /// Any character.
    any,
    /// `\s` and `\S`.
    space,
    not_space,
    /// `^` without `m`, and with it.
    line_start,
    line_start_m,
    /// `$` without `m`, and with it.
    line_end,
    line_end_m,
    /// A jump: offset, 32 bits.
    goto,
    /// Two ways on: the jump first, or the next instruction first.
    /// Offset, 32 bits.
    split_goto_first,
    split_next_first,
    /// The pattern matched.
    match,
    /// The end of a lookahead's or lookbehind's pattern.
    lookahead_match,
    negative_lookahead_match,
    /// A group's start and end at the place: the group, 8 bits.
    save_start,
    save_end,
    /// Groups from the first to the last unset: two bytes.
    save_reset,
    /// A register counted down, a jump while it is not 0: register 8
    /// bits, offset 32.
    loop,
    /// A register counted down, then a split while above the limit:
    /// register 8 bits, limit 32, offset 32.
    loop_split_goto_first,
    loop_split_next_first,
    /// As those, and no match when the place has not moved since the
    /// register after it was set.
    loop_check_adv_split_goto_first,
    loop_check_adv_split_next_first,
    /// A register set: register 8 bits, value 32.
    set_i32,
    /// `\b` and `\B`, without care for case and with it.
    word_boundary,
    word_boundary_i,
    not_word_boundary,
    not_word_boundary_i,
    /// A back reference: how many groups (8 bits), then each group (8
    /// bits) - the first of them that took part is compared.
    back_reference,
    back_reference_i,
    backward_back_reference,
    backward_back_reference_i,
    /// A class: how many ranges (16 bits), then each range's first and
    /// last, 16 bits each (0xFFFF as a last: everything above too).
    range,
    range_i,
    /// A class: how many ranges (16 bits), each range's first and last
    /// 32 bits.
    range32,
    range32_i,
    /// A lookahead or lookbehind: the offset past it, 32 bits.
    lookahead,
    negative_lookahead,
    /// The place kept in a register: register, 8 bits.
    set_char_pos,
    /// No match where the place is the one the register holds:
    /// register, 8 bits.
    check_advance,
    /// One character back.
    prev,
};

/// An instruction's size before what follows it: the opcode and its
/// fixed operands.
pub fn sizeOf(op: Op) u32 {
    return switch (op) {
        .invalid, .dot, .any, .space, .not_space, .line_start, .line_start_m, .line_end, .line_end_m => 1,
        .match, .lookahead_match, .negative_lookahead_match => 1,
        .word_boundary, .word_boundary_i, .not_word_boundary, .not_word_boundary_i, .prev => 1,
        .char, .char_i => 3,
        .char32, .char32_i => 5,
        .goto, .split_goto_first, .split_next_first, .lookahead, .negative_lookahead => 5,
        .save_start, .save_end, .set_char_pos, .check_advance => 2,
        .back_reference, .back_reference_i, .backward_back_reference, .backward_back_reference_i => 2,
        .save_reset => 3,
        .range, .range_i, .range32, .range32_i => 3,
        .loop, .set_i32 => 6,
        .loop_split_goto_first, .loop_split_next_first, .loop_check_adv_split_goto_first, .loop_check_adv_split_next_first => 10,
    };
}

/// The opcode at `at`.
pub fn opAt(program: [*]const u8, at: usize) Op {
    return @enumFromInt(program[at]);
}
