// SPDX-License-Identifier: MIT
//! localeconv: how the locale writes numbers and money.

const std = @import("std");
const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// What a number of `lconv` says when the locale says nothing: CHAR_MAX.
const unsaid: c_char = std.math.maxInt(c_char);

/// The "C" locale: a decimal point, and nothing about money.
const c_locale: libc.lconv = .{
    .decimal_point = ".",
    .thousands_sep = "",
    .grouping = "",
    .int_curr_symbol = "",
    .currency_symbol = "",
    .mon_decimal_point = "",
    .mon_thousands_sep = "",
    .mon_grouping = "",
    .positive_sign = "",
    .negative_sign = "",
    .int_frac_digits = unsaid,
    .frac_digits = unsaid,
    .p_cs_precedes = unsaid,
    .p_sep_by_space = unsaid,
    .n_cs_precedes = unsaid,
    .n_sep_by_space = unsaid,
    .p_sign_posn = unsaid,
    .n_sign_posn = unsaid,
    .int_p_cs_precedes = unsaid,
    .int_p_sep_by_space = unsaid,
    .int_n_cs_precedes = unsaid,
    .int_n_sep_by_space = unsaid,
    .int_p_sign_posn = unsaid,
    .int_n_sign_posn = unsaid,
};

/// Answers how the locale writes numbers and money: the "C" locale's
/// way.
///
/// SYNOPSIS:
/// ```zig
/// fn localeconv(base: *LibCBase) *const libc.lconv
/// ```
///
/// SINCE: 1.1. LVO -1232.
///
/// RESULT:
/// The address of a `lconv`, the same at every call.
///
/// BEHAVIOR:
/// `decimal_point` is "."; every other text is empty, and every number
/// CHAR_MAX: the "C" locale groups no digits and says nothing about
/// money. That is how `printf` and `strtod` write and read a number,
/// whatever the user's country.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The `lconv` and its texts are the library's, one for all its
/// openers: read them, and write nothing there. They stay until the
/// library is closed.
///
/// NOTES:
/// CHAR_MAX is 255 on AArch64 and RISC-V, where a `char` has no sign,
/// and 127 on x86-64.
///
/// SEE ALSO:
/// `setlocale`
pub fn localeconv(base: *LibCBase) callconv(.c) *const libc.lconv {
    _ = base;
    return &c_locale;
}
