// SPDX-License-Identifier: MIT
//! Host tests of libc.library's `math/` calls, through the jump table.
//!
//! Three kinds of check:
//! - against true answers (`math_vectors.zig`, made at 113 bits): each
//!   call within the bound its contract states, counted in units in the
//!   last place of the answer's type, the `float` forms within 1, and the
//!   `long double` forms the double's answer widened;
//! - the calls that are exact - rounding, remainders, exponents, signs,
//!   neighbours - against the one right answer;
//! - what every call answers at its edges - the zeros, the infinities, a
//!   NaN, outside its domain, beyond the type's range - and what it does
//!   to errno there.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const Rig = @import("rig.zig").Rig;
const LibCBase = @import("rig.zig").LibCBase;
const vectors = @import("math_vectors.zig");

const testing = std.testing;
const math = std.math;

const inf = math.inf(f64);
const nan = math.nan(f64);
const max = math.floatMax(f64);
/// The smallest number above 0: a subnormal one.
const tiny = math.floatTrueMin(f64);
const pi: f64 = @bitCast(@as(u64, 0x400921fb54442d18));
const half_pi: f64 = @bitCast(@as(u64, 0x3ff921fb54442d18));
const EDOM = libc.EDOM;
const ERANGE = libc.ERANGE;
const long_max: c_long = math.maxInt(c_long);
const long_min: c_long = math.minInt(c_long);

/// How many numbers of the type lie between two of them, the further one
/// counted: 0 for the same number, 1 for neighbours. Two NaNs are 0
/// apart, a NaN and a number as far as it goes.
fn apart(comptime T: type, a: T, b: T) u64 {
    if (math.isNan(a) or math.isNan(b)) return if (math.isNan(a) and math.isNan(b)) 0 else math.maxInt(u64);
    const Bits = std.meta.Int(.unsigned, @bitSizeOf(T));
    const Signed = std.meta.Int(.signed, @bitSizeOf(T) + 1);
    const sign_bit: Bits = 1 << (@bitSizeOf(T) - 1);
    const places = struct {
        fn of(x: T) Signed {
            const bits: Bits = @bitCast(x);
            const magnitude: Signed = bits & ~sign_bit;
            return if (bits & sign_bit != 0) -magnitude else magnitude;
        }
    };
    return @intCast(@abs(places.of(a) - places.of(b)));
}

/// The same number, to the bit - so that +0 is not -0 - or both a NaN.
fn expectSame(comptime T: type, want: T, got: T) !void {
    if (math.isNan(want)) {
        if (!math.isNan(got)) {
            std.debug.print("wanted a NaN, got {e}\n", .{got});
            return error.TestExpectedEqual;
        }
        return;
    }
    const Bits = std.meta.Int(.unsigned, @bitSizeOf(T));
    if (@as(Bits, @bitCast(want)) != @as(Bits, @bitCast(got))) {
        std.debug.print("wanted {e}, got {e}\n", .{ want, got });
        return error.TestExpectedEqual;
    }
}

fn errno(lb: *LibCBase) c_int {
    return lb.libc_errno().*;
}

fn clear(lb: *LibCBase) void {
    lb.libc_errno().* = 0;
}

/// The functions of one argument that are held to true answers, and how
/// far from the nearest number each may be, as its contract states it.
const one_bounds = .{
    .{ "sin", 1 },   .{ "cos", 1 },   .{ "tan", 1 },  .{ "asin", 1 },    .{ "acos", 1 },
    .{ "atan", 1 },  .{ "sinh", 2 },  .{ "cosh", 2 }, .{ "tanh", 3 },    .{ "asinh", 2 },
    .{ "acosh", 2 }, .{ "atanh", 2 }, .{ "exp", 1 },  .{ "exp2", 1 },    .{ "expm1", 1 },
    .{ "log", 1 },   .{ "log10", 1 }, .{ "log2", 1 }, .{ "log1p", 1 },   .{ "sqrt", 0 },
    .{ "cbrt", 1 },  .{ "erf", 1 },   .{ "erfc", 4 }, .{ "tgamma", 10 }, .{ "lgamma", 3 },
};
const two_bounds = .{ .{ "pow", 1 }, .{ "atan2", 2 }, .{ "hypot", 2 } };

test "libc: the functions of one argument answer within their stated bound of the true result" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    inline for (one_bounds) |entry| {
        const name = entry[0];
        const bound: u64 = entry[1];
        for (@field(vectors, name)) |v| {
            const x: f64 = @bitCast(v.x);
            const want: f64 = @bitCast(v.r);
            clear(lb);
            const got = @field(LibCBase, name)(lb, x);
            if (apart(f64, got, want) > bound) {
                std.debug.print("{s}({e}) = {e}, {d} from {e}; the bound is {d}\n", .{ name, x, got, apart(f64, got, want), want, bound });
                return error.TestUnexpectedResult;
            }
            try testing.expectEqual(@as(c_int, 0), errno(lb));
            // The long double form is the double's answer, widened.
            const wide = @field(LibCBase, name ++ "l")(lb, x);
            try testing.expect(wide == @as(c_longdouble, got));
        }
        // The float form: computed in double and rounded once.
        for (@field(vectors, name ++ "f")) |v| {
            const x: f32 = @bitCast(v.x);
            const want: f32 = @bitCast(v.r);
            clear(lb);
            const got = @field(LibCBase, name ++ "f")(lb, x);
            if (apart(f32, got, want) > 1) {
                std.debug.print("{s}f({e}) = {e}, {d} from {e}\n", .{ name, x, got, apart(f32, got, want), want });
                return error.TestUnexpectedResult;
            }
            try testing.expectEqual(@as(c_int, 0), errno(lb));
        }
    }
    try rig.deinit();
}

test "libc: pow, atan2 and hypot answer within their stated bound of the true result" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    inline for (two_bounds) |entry| {
        const name = entry[0];
        const bound: u64 = entry[1];
        for (@field(vectors, name)) |v| {
            const x: f64 = @bitCast(v.x);
            const y: f64 = @bitCast(v.y);
            const want: f64 = @bitCast(v.r);
            clear(lb);
            const got = @field(LibCBase, name)(lb, x, y);
            // An answer beyond the type is a range error, and the true
            // answer rounded to the type says the same.
            if (math.isInf(want) or want == 0) {
                try expectSame(f64, want, got);
                continue;
            }
            if (apart(f64, got, want) > bound) {
                std.debug.print("{s}({e}, {e}) = {e}, {d} from {e}; the bound is {d}\n", .{ name, x, y, got, apart(f64, got, want), want, bound });
                return error.TestUnexpectedResult;
            }
            try testing.expectEqual(@as(c_int, 0), errno(lb));
            const wide = @field(LibCBase, name ++ "l")(lb, x, y);
            try testing.expect(wide == @as(c_longdouble, got));
        }
        for (@field(vectors, name ++ "f")) |v| {
            const x: f32 = @bitCast(v.x);
            const y: f32 = @bitCast(v.y);
            const want: f32 = @bitCast(v.r);
            const got = @field(LibCBase, name ++ "f")(lb, x, y);
            if (apart(f32, got, want) > 1) {
                std.debug.print("{s}f({e}, {e}) = {e}, {d} from {e}\n", .{ name, x, y, got, apart(f32, got, want), want });
                return error.TestUnexpectedResult;
            }
        }
    }
    try rig.deinit();
}

/// A call of one argument at an edge: what it answers, to the bit, and
/// what errno is afterwards, having been 0.
const Edge = struct { []const u8, f64, f64, c_int };

const edges = [_]Edge{
    // Trigonometry: a zero keeps its sign, an infinity has no angle.
    .{ "sin", 0.0, 0.0, 0 },                     .{ "sin", -0.0, -0.0, 0 },           .{ "sin", inf, nan, EDOM },
    .{ "sin", -inf, nan, EDOM },                 .{ "sin", nan, nan, 0 },             .{ "cos", 0.0, 1.0, 0 },
    .{ "cos", -0.0, 1.0, 0 },                    .{ "cos", inf, nan, EDOM },          .{ "cos", nan, nan, 0 },
    .{ "tan", 0.0, 0.0, 0 },                     .{ "tan", -0.0, -0.0, 0 },           .{ "tan", -inf, nan, EDOM },
    .{ "tan", nan, nan, 0 },                     .{ "asin", 0.0, 0.0, 0 },            .{ "asin", -0.0, -0.0, 0 },
    .{ "asin", 1.0, half_pi, 0 },                .{ "asin", -1.0, -half_pi, 0 },      .{ "asin", 1.5, nan, EDOM },
    .{ "asin", -inf, nan, EDOM },                .{ "asin", nan, nan, 0 },            .{ "acos", 1.0, 0.0, 0 },
    .{ "acos", -1.0, pi, 0 },                    .{ "acos", 0.0, half_pi, 0 },        .{ "acos", 2.0, nan, EDOM },
    .{ "acos", inf, nan, EDOM },                 .{ "acos", nan, nan, 0 },            .{ "atan", 0.0, 0.0, 0 },
    .{ "atan", -0.0, -0.0, 0 },                  .{ "atan", inf, half_pi, 0 },        .{ "atan", -inf, -half_pi, 0 },
    .{ "atan", nan, nan, 0 },
    // Hyperbolic functions.
                       .{ "sinh", 0.0, 0.0, 0 },            .{ "sinh", -0.0, -0.0, 0 },
    .{ "sinh", inf, inf, 0 },                    .{ "sinh", -inf, -inf, 0 },          .{ "sinh", 711.0, inf, ERANGE },
    .{ "sinh", -711.0, -inf, ERANGE },           .{ "sinh", nan, nan, 0 },            .{ "cosh", 0.0, 1.0, 0 },
    .{ "cosh", inf, inf, 0 },                    .{ "cosh", -inf, inf, 0 },           .{ "cosh", -711.0, inf, ERANGE },
    .{ "cosh", nan, nan, 0 },                    .{ "tanh", 0.0, 0.0, 0 },            .{ "tanh", -0.0, -0.0, 0 },
    .{ "tanh", inf, 1.0, 0 },                    .{ "tanh", -inf, -1.0, 0 },          .{ "tanh", nan, nan, 0 },
    .{ "asinh", 0.0, 0.0, 0 },                   .{ "asinh", -0.0, -0.0, 0 },         .{ "asinh", inf, inf, 0 },
    .{ "asinh", -inf, -inf, 0 },                 .{ "asinh", nan, nan, 0 },           .{ "acosh", 1.0, 0.0, 0 },
    .{ "acosh", inf, inf, 0 },                   .{ "acosh", 0.5, nan, EDOM },        .{ "acosh", -inf, nan, EDOM },
    .{ "acosh", nan, nan, 0 },                   .{ "atanh", 0.0, 0.0, 0 },           .{ "atanh", -0.0, -0.0, 0 },
    .{ "atanh", 1.0, inf, ERANGE },              .{ "atanh", -1.0, -inf, ERANGE },    .{ "atanh", 2.0, nan, EDOM },
    .{ "atanh", -inf, nan, EDOM },               .{ "atanh", nan, nan, 0 },
    // Exponentials: too large is an infinity, too small a 0, both a
    // range error; an infinite power is none.
              .{ "exp", 0.0, 1.0, 0 },
    .{ "exp", -0.0, 1.0, 0 },                    .{ "exp", inf, inf, 0 },             .{ "exp", -inf, 0.0, 0 },
    .{ "exp", 710.0, inf, ERANGE },              .{ "exp", -746.0, 0.0, ERANGE },     .{ "exp", nan, nan, 0 },
    .{ "exp2", 0.0, 1.0, 0 },                    .{ "exp2", 10.0, 1024.0, 0 },        .{ "exp2", -1.0, 0.5, 0 },
    .{ "exp2", 1023.0, 0x1p1023, 0 },            .{ "exp2", -1022.0, 0x1p-1022, 0 },  .{ "exp2", -1074.0, tiny, 0 },
    .{ "exp2", 1024.0, inf, ERANGE },            .{ "exp2", -1076.0, 0.0, ERANGE },   .{ "exp2", inf, inf, 0 },
    .{ "exp2", -inf, 0.0, 0 },                   .{ "exp2", nan, nan, 0 },            .{ "expm1", 0.0, 0.0, 0 },
    .{ "expm1", -0.0, -0.0, 0 },                 .{ "expm1", -inf, -1.0, 0 },         .{ "expm1", inf, inf, 0 },
    .{ "expm1", 710.0, inf, ERANGE },            .{ "expm1", nan, nan, 0 },
    // Logarithms: 0 is a pole, below it there is none.
              .{ "log", 1.0, 0.0, 0 },
    .{ "log", inf, inf, 0 },                     .{ "log", 0.0, -inf, ERANGE },       .{ "log", -0.0, -inf, ERANGE },
    .{ "log", -1.0, nan, EDOM },                 .{ "log", -inf, nan, EDOM },         .{ "log", nan, nan, 0 },
    .{ "log10", 1.0, 0.0, 0 },                   .{ "log10", 0.0, -inf, ERANGE },     .{ "log10", -1.0, nan, EDOM },
    .{ "log10", inf, inf, 0 },                   .{ "log10", nan, nan, 0 },           .{ "log2", 1.0, 0.0, 0 },
    .{ "log2", 8.0, 3.0, 0 },                    .{ "log2", 0.0, -inf, ERANGE },      .{ "log2", -1.0, nan, EDOM },
    .{ "log2", inf, inf, 0 },                    .{ "log2", nan, nan, 0 },            .{ "log1p", 0.0, 0.0, 0 },
    .{ "log1p", -0.0, -0.0, 0 },                 .{ "log1p", -1.0, -inf, ERANGE },    .{ "log1p", -2.0, nan, EDOM },
    .{ "log1p", inf, inf, 0 },                   .{ "log1p", nan, nan, 0 },           .{ "logb", 8.0, 3.0, 0 },
    .{ "logb", -0.75, -1.0, 0 },                 .{ "logb", tiny, -1074.0, 0 },       .{ "logb", 0.0, -inf, ERANGE },
    .{ "logb", inf, inf, 0 },                    .{ "logb", -inf, inf, 0 },           .{ "logb", nan, nan, 0 },
    // Roots.
    .{ "sqrt", 0.0, 0.0, 0 },                    .{ "sqrt", -0.0, -0.0, 0 },          .{ "sqrt", 4.0, 2.0, 0 },
    .{ "sqrt", 2.0, 0x1.6a09e667f3bcdp0, 0 },    .{ "sqrt", inf, inf, 0 },            .{ "sqrt", -1.0, nan, EDOM },
    .{ "sqrt", -inf, nan, EDOM },                .{ "sqrt", nan, nan, 0 },            .{ "cbrt", 0.0, 0.0, 0 },
    .{ "cbrt", -0.0, -0.0, 0 },                  .{ "cbrt", 27.0, 3.0, 0 },           .{ "cbrt", -8.0, -2.0, 0 },
    .{ "cbrt", inf, inf, 0 },                    .{ "cbrt", -inf, -inf, 0 },          .{ "cbrt", nan, nan, 0 },
    .{ "fabs", -0.0, 0.0, 0 },                   .{ "fabs", -1.5, 1.5, 0 },           .{ "fabs", -inf, inf, 0 },
    .{ "fabs", nan, nan, 0 },
    // The error and gamma functions.
                       .{ "erf", 0.0, 0.0, 0 },             .{ "erf", -0.0, -0.0, 0 },
    .{ "erf", inf, 1.0, 0 },                     .{ "erf", -inf, -1.0, 0 },           .{ "erf", 7.0, 1.0, 0 },
    .{ "erf", nan, nan, 0 },                     .{ "erfc", 0.0, 1.0, 0 },            .{ "erfc", inf, 0.0, 0 },
    .{ "erfc", -inf, 2.0, 0 },                   .{ "erfc", -7.0, 2.0, 0 },           .{ "erfc", 28.0, 0.0, ERANGE },
    .{ "erfc", nan, nan, 0 },                    .{ "lgamma", 1.0, 0.0, 0 },          .{ "lgamma", 2.0, 0.0, 0 },
    .{ "lgamma", 0.0, inf, ERANGE },             .{ "lgamma", -0.0, inf, ERANGE },    .{ "lgamma", -1.0, inf, ERANGE },
    .{ "lgamma", -2.0, inf, ERANGE },            .{ "lgamma", inf, inf, 0 },          .{ "lgamma", -inf, inf, 0 },
    .{ "lgamma", 1e306, inf, ERANGE },           .{ "lgamma", nan, nan, 0 },          .{ "tgamma", 1.0, 1.0, 0 },
    .{ "tgamma", 2.0, 1.0, 0 },                  .{ "tgamma", 5.0, 24.0, 0 },         .{ "tgamma", 23.0, 1124000727777607680000.0, 0 },
    .{ "tgamma", 0.0, inf, ERANGE },             .{ "tgamma", -0.0, -inf, ERANGE },   .{ "tgamma", -1.0, nan, EDOM },
    .{ "tgamma", -inf, nan, EDOM },              .{ "tgamma", inf, inf, 0 },          .{ "tgamma", 172.0, inf, ERANGE },
    .{ "tgamma", -185.5, 0.0, ERANGE },          .{ "tgamma", -186.5, -0.0, ERANGE }, .{ "tgamma", nan, nan, 0 },
    // To a whole number: a half goes up, down, to zero, away from zero
    // or to the even one, as the call's name says.
    .{ "ceil", 2.5, 3.0, 0 },                    .{ "ceil", -2.5, -2.0, 0 },          .{ "ceil", -0.3, -0.0, 0 },
    .{ "ceil", 7.0, 7.0, 0 },                    .{ "ceil", -0.0, -0.0, 0 },          .{ "ceil", inf, inf, 0 },
    .{ "ceil", nan, nan, 0 },                    .{ "floor", 2.5, 2.0, 0 },           .{ "floor", -2.5, -3.0, 0 },
    .{ "floor", 0.3, 0.0, 0 },                   .{ "floor", -0.0, -0.0, 0 },         .{ "floor", -inf, -inf, 0 },
    .{ "floor", nan, nan, 0 },                   .{ "trunc", 2.7, 2.0, 0 },           .{ "trunc", -2.7, -2.0, 0 },
    .{ "trunc", -0.7, -0.0, 0 },                 .{ "trunc", inf, inf, 0 },           .{ "trunc", nan, nan, 0 },
    .{ "round", 2.5, 3.0, 0 },                   .{ "round", -2.5, -3.0, 0 },         .{ "round", 0.5, 1.0, 0 },
    .{ "round", 2.4, 2.0, 0 },                   .{ "round", -0.4, -0.0, 0 },         .{ "round", 0.49999999999999994, 0.0, 0 },
    .{ "round", 0x1p52 + 1.0, 0x1p52 + 1.0, 0 }, .{ "round", -inf, -inf, 0 },         .{ "round", nan, nan, 0 },
    .{ "rint", 2.5, 2.0, 0 },                    .{ "rint", 3.5, 4.0, 0 },            .{ "rint", -2.5, -2.0, 0 },
    .{ "rint", 0.5, 0.0, 0 },                    .{ "rint", 1.5, 2.0, 0 },            .{ "rint", -0.4, -0.0, 0 },
    .{ "rint", 2.4, 2.0, 0 },                    .{ "rint", 2.6, 3.0, 0 },            .{ "rint", 0x1p52 + 1.0, 0x1p52 + 1.0, 0 },
    .{ "rint", 0x1p51 + 0.5, 0x1p51, 0 },        .{ "rint", -0.0, -0.0, 0 },          .{ "rint", inf, inf, 0 },
    .{ "rint", nan, nan, 0 },
};

test "libc: every function of one argument at its edges - zeros, infinities, NaN, outside its domain, beyond the type" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    inline for (edges) |edge| {
        const name = edge[0];
        const x: f64 = edge[1];
        clear(lb);
        const got = @field(LibCBase, name)(lb, x);
        expectSame(f64, edge[2], got) catch |err| {
            std.debug.print("{s}({e})\n", .{ name, x });
            return err;
        };
        testing.expectEqual(@as(c_int, edge[3]), errno(lb)) catch |err| {
            std.debug.print("errno after {s}({e})\n", .{ name, x });
            return err;
        };
        // The float form answers the same at the same edge, and the long
        // double form the double's answer.
        clear(lb);
        const narrow = @field(LibCBase, name ++ "f")(lb, @floatCast(x));
        const wide = @field(LibCBase, name ++ "l")(lb, x);
        if (math.isNan(edge[2])) {
            try testing.expect(math.isNan(narrow));
            try testing.expect(math.isNan(wide));
        } else {
            try testing.expect(wide == @as(c_longdouble, got));
        }
    }
    // errno is left alone by a call that has no error.
    lb.libc_errno().* = libc.EIO;
    _ = lb.sin(1.0);
    _ = lb.pow(2.0, 3.0);
    _ = lb.lrint(2.5);
    try testing.expectEqual(libc.EIO, errno(lb));
    try rig.deinit();
}

test "libc: the float forms take their range from a float, and the long double forms round their argument to a double" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const inf_f = math.inf(f32);
    // e^89 is a double and no float.
    clear(lb);
    try testing.expectEqual(inf_f, lb.expf(89.0));
    try testing.expectEqual(ERANGE, errno(lb));
    clear(lb);
    try testing.expectEqual(@as(f32, 0), lb.expf(-104.0));
    try testing.expectEqual(ERANGE, errno(lb));
    clear(lb);
    try testing.expectEqual(inf_f, lb.powf(10.0, 39.0));
    try testing.expectEqual(ERANGE, errno(lb));
    clear(lb);
    try testing.expectEqual(@as(f32, 0), lb.powf(10.0, -46.0));
    try testing.expectEqual(ERANGE, errno(lb));
    clear(lb);
    try testing.expectEqual(inf_f, lb.scalbnf(1.0, 128));
    try testing.expectEqual(ERANGE, errno(lb));
    clear(lb);
    try testing.expectEqual(@as(f32, 0), lb.scalbnf(1.0, -150));
    try testing.expectEqual(ERANGE, errno(lb));
    clear(lb);
    try testing.expectEqual(inf_f, lb.coshf(90.0));
    try testing.expectEqual(ERANGE, errno(lb));
    clear(lb);
    try testing.expectEqual(inf_f, lb.hypotf(3e38, 3e38));
    try testing.expectEqual(ERANGE, errno(lb));
    clear(lb);
    try testing.expectEqual(inf_f, lb.tgammaf(36.0));
    try testing.expectEqual(ERANGE, errno(lb));
    clear(lb);
    try testing.expectEqual(@as(f32, 0), lb.erfcf(11.0));
    try testing.expectEqual(ERANGE, errno(lb));
    // A subnormal float answer is no error.
    clear(lb);
    try testing.expectEqual(math.floatTrueMin(f32), lb.scalbnf(1.0, -149));
    try testing.expectEqual(@as(f32, 0x1p-140), lb.exp2f(-140.0));
    try testing.expectEqual(@as(c_int, 0), errno(lb));
    // In a float's range the answers are a float's.
    try testing.expectEqual(@as(f32, 1024.0), lb.powf(2.0, 10.0));
    try testing.expectEqual(@as(f32, 5.0), lb.hypotf(3.0, 4.0));
    try testing.expectEqual(@as(f32, 1.5), lb.fmodf(5.5, 2.0));
    try testing.expectEqual(@as(f32, -1.0), lb.floorf(-0.5));
    try testing.expectEqual(@as(c_long, 3), lb.lroundf(2.5));
    try testing.expectEqual(@as(c_long, 2), lb.lrintf(2.5));
    try testing.expectEqual(@as(c_int, 3), lb.ilogbf(8.0));
    try testing.expectEqual(@as(c_int, -149), lb.ilogbf(math.floatTrueMin(f32)));
    var exponent: c_int = 0;
    try testing.expectEqual(@as(f32, 0.5), lb.frexpf(math.floatTrueMin(f32), &exponent));
    try testing.expectEqual(@as(c_int, -148), exponent);
    var whole_f: f32 = 0;
    try testing.expectEqual(@as(f32, -0.25), lb.modff(-3.25, &whole_f));
    try testing.expectEqual(@as(f32, -3.0), whole_f);
    var quotient: c_int = 0;
    try testing.expectEqual(@as(f32, -0.5), lb.remquof(5.5, 2.0, &quotient));
    try testing.expectEqual(@as(c_int, 3), quotient);
    try testing.expect(math.isNan(lb.nanf("")));
    try testing.expectEqual(@as(f32, -3.0), lb.copysignf(3.0, -0.0));
    try testing.expectEqual(@as(f32, 2.0), lb.fmaxf(math.nan(f32), 2.0));

    // A long double beyond a double's range is an infinity to the call,
    // and one a double holds is computed as the double.
    const beyond: c_longdouble = 1e400;
    try testing.expect(math.isInf(lb.sqrtl(beyond)));
    clear(lb);
    try testing.expect(math.isNan(lb.sinl(beyond)));
    try testing.expectEqual(EDOM, errno(lb));
    try testing.expect(lb.floorl(2.5) == 2.0);
    try testing.expect(lb.fmodl(5.5, 2.0) == 1.5);
    try testing.expect(lb.scalbnl(1.0, 10) == 1024.0);
    try testing.expectEqual(@as(c_long, 3), lb.lroundl(2.5));
    try testing.expectEqual(@as(c_int, 3), lb.ilogbl(8.0));
    var whole_l: c_longdouble = 0;
    try testing.expect(lb.modfl(-3.25, &whole_l) == -0.25);
    try testing.expect(whole_l == -3.0);
    try testing.expect(lb.frexpl(8.0, &exponent) == 0.5);
    try testing.expectEqual(@as(c_int, 4), exponent);
    try testing.expect(lb.fmal(2.0, 3.0, 4.0) == 10.0);
    try testing.expect(lb.nextafterl(1.0, 2.0) == @as(c_longdouble, 1.0 + math.floatEps(f64)));
    try testing.expect(math.isNan(lb.nanl("")));
    try rig.deinit();
}

test "libc: lrint and lround round as rint and round do, and answer a limit with EDOM beyond a long" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const Case = struct { x: f64, even: c_long, away: c_long, errno: c_int = 0 };
    const cases = [_]Case{
        .{ .x = 0.0, .even = 0, .away = 0 },
        .{ .x = 2.5, .even = 2, .away = 3 },
        .{ .x = 3.5, .even = 4, .away = 4 },
        .{ .x = -2.5, .even = -2, .away = -3 },
        .{ .x = -0.5, .even = 0, .away = -1 },
        .{ .x = 2.4, .even = 2, .away = 2 },
        .{ .x = -2.6, .even = -3, .away = -3 },
        .{ .x = 0x1p53, .even = 1 << 53, .away = 1 << 53 },
        .{ .x = 0x1.fffffffffffffp62, .even = 0x7FFFFFFFFFFFFC00, .away = 0x7FFFFFFFFFFFFC00 },
        .{ .x = -0x1p63, .even = long_min, .away = long_min },
        .{ .x = 0x1p63, .even = long_max, .away = long_max, .errno = EDOM },
        .{ .x = 1e19, .even = long_max, .away = long_max, .errno = EDOM },
        .{ .x = -1e19, .even = long_min, .away = long_min, .errno = EDOM },
        .{ .x = inf, .even = long_max, .away = long_max, .errno = EDOM },
        .{ .x = -inf, .even = long_min, .away = long_min, .errno = EDOM },
        .{ .x = nan, .even = 0, .away = 0, .errno = EDOM },
    };
    for (cases) |case| {
        clear(lb);
        try testing.expectEqual(case.even, lb.lrint(case.x));
        try testing.expectEqual(case.errno, errno(lb));
        clear(lb);
        try testing.expectEqual(case.away, lb.lround(case.x));
        try testing.expectEqual(case.errno, errno(lb));
        try testing.expectEqual(case.even, lb.lrintl(case.x));
        try testing.expectEqual(case.away, lb.lroundl(case.x));
    }
    try rig.deinit();
}

test "libc: frexp, scalbn, scalbln, modf, ilogb split and scale a number exactly" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var exponent: c_int = 99;
    try testing.expectEqual(@as(f64, 0.5), lb.frexp(8.0, &exponent));
    try testing.expectEqual(@as(c_int, 4), exponent);
    try testing.expectEqual(@as(f64, -0.75), lb.frexp(-3.0, &exponent));
    try testing.expectEqual(@as(c_int, 2), exponent);
    try testing.expectEqual(@as(f64, 0.5), lb.frexp(tiny, &exponent));
    try testing.expectEqual(@as(c_int, -1073), exponent);
    try testing.expectEqual(@as(f64, 0x1.fffffffffffffp-1), lb.frexp(max, &exponent));
    try testing.expectEqual(@as(c_int, 1024), exponent);
    exponent = 99;
    try expectSame(f64, -0.0, lb.frexp(-0.0, &exponent));
    try testing.expectEqual(@as(c_int, 0), exponent);
    exponent = 99;
    try expectSame(f64, inf, lb.frexp(inf, &exponent));
    try testing.expectEqual(@as(c_int, 0), exponent);
    try testing.expect(math.isNan(lb.frexp(nan, &exponent)));
    // Whatever is split is put together again by scalbn.
    for ([_]f64{ 1.0, -3.75, 1e300, 1e-300, tiny, max, 0x1p-1022 }) |x| {
        const mantissa = lb.frexp(x, &exponent);
        try testing.expect(@abs(mantissa) >= 0.5 and @abs(mantissa) < 1.0);
        try testing.expectEqual(x, lb.scalbn(mantissa, exponent));
    }

    clear(lb);
    try testing.expectEqual(@as(f64, 1024.0), lb.scalbn(1.0, 10));
    try testing.expectEqual(@as(f64, -0.375), lb.scalbn(-3.0, -3));
    try testing.expectEqual(tiny, lb.scalbn(1.0, -1074));
    try testing.expectEqual(max, lb.scalbn(0x1.fffffffffffffp0, 1023));
    try expectSame(f64, -0.0, lb.scalbn(-0.0, 5000));
    try expectSame(f64, inf, lb.scalbn(inf, -5000));
    try testing.expect(math.isNan(lb.scalbn(nan, 1)));
    try testing.expectEqual(@as(c_int, 0), errno(lb));
    try expectSame(f64, inf, lb.scalbn(1.0, 1024));
    try testing.expectEqual(ERANGE, errno(lb));
    clear(lb);
    try expectSame(f64, -0.0, lb.scalbn(-1.0, -1076));
    try testing.expectEqual(ERANGE, errno(lb));
    // A subnormal answer is rounded once, to even: 3 * 2^-1075 is 1.5
    // of the smallest number, which is 2 of them.
    clear(lb);
    try testing.expectEqual(2 * tiny, lb.scalbn(3.0, -1075));
    try testing.expectEqual(@as(c_int, 0), errno(lb));
    try expectSame(f64, inf, lb.scalbln(1.0, @as(c_long, 1) << 40));
    try testing.expectEqual(ERANGE, errno(lb));
    clear(lb);
    try expectSame(f64, 0.0, lb.scalbln(1.0, -(@as(c_long, 1) << 40)));
    try testing.expectEqual(ERANGE, errno(lb));
    try testing.expectEqual(@as(f64, 0.25), lb.scalbln(1.0, -2));

    var whole: f64 = 0;
    try testing.expectEqual(@as(f64, 0.25), lb.modf(3.25, &whole));
    try testing.expectEqual(@as(f64, 3.0), whole);
    try testing.expectEqual(@as(f64, -0.25), lb.modf(-3.25, &whole));
    try testing.expectEqual(@as(f64, -3.0), whole);
    try expectSame(f64, -0.0, lb.modf(-3.0, &whole));
    try expectSame(f64, -3.0, whole);
    try expectSame(f64, 0.0, lb.modf(inf, &whole));
    try expectSame(f64, inf, whole);
    try expectSame(f64, -0.0, lb.modf(-inf, &whole));
    try expectSame(f64, -inf, whole);
    try testing.expect(math.isNan(lb.modf(nan, &whole)));
    try testing.expect(math.isNan(whole));
    try testing.expectEqual(@as(f64, 0x1p-1022), lb.modf(0x1p-1022, &whole));
    try expectSame(f64, 0.0, whole);

    clear(lb);
    try testing.expectEqual(@as(c_int, 0), lb.ilogb(1.0));
    try testing.expectEqual(@as(c_int, 3), lb.ilogb(-8.0));
    try testing.expectEqual(@as(c_int, -1), lb.ilogb(0.75));
    try testing.expectEqual(@as(c_int, 1023), lb.ilogb(max));
    try testing.expectEqual(@as(c_int, -1074), lb.ilogb(tiny));
    try testing.expectEqual(@as(c_int, 0), errno(lb));
    try testing.expectEqual(libc.FP_ILOGB0, lb.ilogb(0.0));
    try testing.expectEqual(EDOM, errno(lb));
    clear(lb);
    try testing.expectEqual(@as(c_int, math.maxInt(c_int)), lb.ilogb(-inf));
    try testing.expectEqual(EDOM, errno(lb));
    clear(lb);
    try testing.expectEqual(libc.FP_ILOGBNAN, lb.ilogb(nan));
    try testing.expectEqual(EDOM, errno(lb));
    // Every power of two a double holds: log2 and exp2 answer it exactly.
    var power: c_int = -1074;
    while (power <= 1023) : (power += 1) {
        const x = lb.scalbn(1.0, power);
        try testing.expectEqual(power, lb.ilogb(x));
        try testing.expectEqual(@as(f64, @floatFromInt(power)), lb.log2(x));
        try testing.expectEqual(x, lb.exp2(@floatFromInt(power)));
    }
    try rig.deinit();
}

test "libc: fmod, remainder and remquo are exact, and have no value for a zero divisor or an infinite dividend" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const Case = struct { x: f64, y: f64, cut: f64, nearest: f64, quotient: c_int = 0, errno: c_int = 0 };
    const cases = [_]Case{
        .{ .x = 5.5, .y = 2.0, .cut = 1.5, .nearest = -0.5, .quotient = 3 },
        .{ .x = -5.5, .y = 2.0, .cut = -1.5, .nearest = 0.5, .quotient = -3 },
        .{ .x = 5.5, .y = -2.0, .cut = 1.5, .nearest = -0.5, .quotient = -3 },
        .{ .x = -5.5, .y = -2.0, .cut = -1.5, .nearest = 0.5, .quotient = 3 },
        // A tie goes to the even quotient: 5 / 2 is 2, 7 / 2 is 4.
        .{ .x = 5.0, .y = 2.0, .cut = 1.0, .nearest = 1.0, .quotient = 2 },
        .{ .x = 7.0, .y = 2.0, .cut = 1.0, .nearest = -1.0, .quotient = 4 },
        .{ .x = 6.0, .y = 2.0, .cut = 0.0, .nearest = 0.0, .quotient = 3 },
        .{ .x = -6.0, .y = 2.0, .cut = -0.0, .nearest = -0.0, .quotient = -3 },
        .{ .x = 1.0, .y = 3.0, .cut = 1.0, .nearest = 1.0, .quotient = 0 },
        .{ .x = 2.0, .y = 3.0, .cut = 2.0, .nearest = -1.0, .quotient = 1 },
        .{ .x = 0.0, .y = 1.0, .cut = 0.0, .nearest = 0.0 },
        .{ .x = -0.0, .y = 1.0, .cut = -0.0, .nearest = -0.0 },
        .{ .x = 1.0, .y = inf, .cut = 1.0, .nearest = 1.0 },
        .{ .x = -1.0, .y = -inf, .cut = -1.0, .nearest = -1.0 },
        // Numbers far apart in size: no digit is lost.
        .{ .x = 1e300, .y = 3.0, .cut = 0.0, .nearest = 0.0, .quotient = 0x4e2fa3d2 },
        .{ .x = 0x1p1023, .y = tiny, .cut = 0.0, .nearest = 0.0 },
        .{ .x = 0x1.8p0, .y = 0x1p-1074, .cut = 0.0, .nearest = 0.0 },
        .{ .x = 10.0, .y = 0.1, .cut = 0x1.9999999999972p-4, .nearest = -0x1.4p-51, .quotient = 100 },
        .{ .x = tiny * 5, .y = tiny * 2, .cut = tiny, .nearest = tiny, .quotient = 2 },
        .{ .x = 1.0, .y = 0.0, .cut = nan, .nearest = nan, .errno = EDOM },
        .{ .x = 1.0, .y = -0.0, .cut = nan, .nearest = nan, .errno = EDOM },
        .{ .x = inf, .y = 1.0, .cut = nan, .nearest = nan, .errno = EDOM },
        .{ .x = -inf, .y = inf, .cut = nan, .nearest = nan, .errno = EDOM },
        .{ .x = nan, .y = 1.0, .cut = nan, .nearest = nan },
        .{ .x = 1.0, .y = nan, .cut = nan, .nearest = nan },
    };
    for (cases) |case| {
        clear(lb);
        try expectSame(f64, case.cut, lb.fmod(case.x, case.y));
        try testing.expectEqual(case.errno, errno(lb));
        clear(lb);
        try expectSame(f64, case.nearest, lb.remainder(case.x, case.y));
        try testing.expectEqual(case.errno, errno(lb));
        clear(lb);
        var quotient: c_int = 99;
        try expectSame(f64, case.nearest, lb.remquo(case.x, case.y, &quotient));
        try testing.expectEqual(case.errno, errno(lb));
        // The quotient of the two far apart is not looked at: only its
        // low bits are told.
        if (case.quotient != 0x4e2fa3d2 and @abs(case.x) < 1e10 and @abs(case.y) > 1e-10) try testing.expectEqual(case.quotient, quotient);
        if (case.errno != 0) try testing.expectEqual(@as(c_int, 0), quotient);
    }
    // What both promise, on arguments of every size: the remainder is
    // smaller than the divisor, fmod's has the dividend's sign,
    // remainder's is at most half the divisor.
    var prng = std.Random.DefaultPrng.init(7);
    const random = prng.random();
    var round: usize = 0;
    while (round < 4000) : (round += 1) {
        const x: f64 = @bitCast(random.int(u64));
        const y: f64 = @bitCast(random.int(u64));
        if (!math.isFinite(x) or !math.isFinite(y) or y == 0) continue;
        const cut = lb.fmod(x, y);
        try testing.expect(@abs(cut) < @abs(y));
        try testing.expect(math.signbit(cut) == math.signbit(x));
        const nearest = lb.remainder(x, y);
        try testing.expect(@abs(nearest) <= @abs(y) / 2);
    }
    try rig.deinit();
}

test "libc: copysign, nan, nextafter, nexttoward, fdim, fmax, fmin and fma" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    try expectSame(f64, -3.0, lb.copysign(3.0, -0.0));
    try expectSame(f64, 3.0, lb.copysign(-3.0, 1.0));
    try expectSame(f64, -0.0, lb.copysign(0.0, -inf));
    try expectSame(f64, -inf, lb.copysign(inf, -1.0));
    try testing.expect(math.signbit(lb.copysign(nan, -1.0)));
    try testing.expect(math.isNan(lb.copysign(nan, -1.0)));
    try testing.expect(math.isNan(lb.nan("")));
    try testing.expect(math.isNan(lb.nan("0x7ff")));

    const eps = math.floatEps(f64);
    clear(lb);
    try testing.expectEqual(@as(f64, 1.0 + eps), lb.nextafter(1.0, 2.0));
    try testing.expectEqual(@as(f64, 1.0 - eps / 2), lb.nextafter(1.0, 0.0));
    try testing.expectEqual(@as(f64, -1.0 - eps), lb.nextafter(-1.0, -2.0));
    try testing.expectEqual(tiny, lb.nextafter(0.0, 1.0));
    try testing.expectEqual(-tiny, lb.nextafter(0.0, -1.0));
    try testing.expectEqual(tiny, lb.nextafter(-0.0, 1.0));
    try expectSame(f64, 0.0, lb.nextafter(tiny, 0.0));
    try expectSame(f64, -0.0, lb.nextafter(-tiny, 0.0));
    try expectSame(f64, -0.0, lb.nextafter(0.0, -0.0));
    try expectSame(f64, 1.0, lb.nextafter(1.0, 1.0));
    try testing.expectEqual(max, lb.nextafter(inf, 0.0));
    try testing.expectEqual(-max, lb.nextafter(-inf, 0.0));
    try testing.expectEqual(@as(f64, 0x1p-1022), lb.nextafter(0x1.ffffffffffffep-1023, 1.0));
    try testing.expect(math.isNan(lb.nextafter(nan, 1.0)));
    try testing.expect(math.isNan(lb.nextafter(1.0, nan)));
    try testing.expectEqual(@as(c_int, 0), errno(lb));
    try expectSame(f64, inf, lb.nextafter(max, inf));
    try testing.expectEqual(ERANGE, errno(lb));
    clear(lb);
    try expectSame(f64, -inf, lb.nextafter(-max, -inf));
    try testing.expectEqual(ERANGE, errno(lb));
    clear(lb);
    try testing.expectEqual(@as(f32, 1.0 + math.floatEps(f32)), lb.nextafterf(1.0, 2.0));
    try testing.expectEqual(math.floatTrueMin(f32), lb.nextafterf(0.0, 1.0));
    try testing.expectEqual(@as(c_int, 0), errno(lb));
    try testing.expect(math.isInf(lb.nextafterf(math.floatMax(f32), math.inf(f32))));
    try testing.expectEqual(ERANGE, errno(lb));

    // A long double names a side where a double cannot tell the two
    // apart: 1 + 2^-60 is 1 to a double, and above it to nexttoward.
    const above: c_longdouble = 1.0 + 0x1p-60;
    const below: c_longdouble = 1.0 - 0x1p-60;
    clear(lb);
    try testing.expectEqual(@as(f64, 1.0 + eps), lb.nexttoward(1.0, above));
    try testing.expectEqual(@as(f64, 1.0 - eps / 2), lb.nexttoward(1.0, below));
    try testing.expectEqual(@as(f64, 1.0), lb.nexttoward(1.0, 1.0));
    try testing.expectEqual(tiny, lb.nexttoward(0.0, above));
    try testing.expectEqual(@as(f32, 1.0 + math.floatEps(f32)), lb.nexttowardf(1.0, above));
    try testing.expectEqual(@as(f32, 1.0 - math.floatEps(f32) / 2), lb.nexttowardf(1.0, below));
    try testing.expect(math.isNan(lb.nexttoward(nan, 1.0)));
    try testing.expectEqual(@as(c_int, 0), errno(lb));
    try testing.expect(math.isInf(lb.nexttoward(max, @as(c_longdouble, math.inf(c_longdouble)))));
    try testing.expectEqual(ERANGE, errno(lb));

    clear(lb);
    try testing.expectEqual(@as(f64, 2.0), lb.fdim(5.0, 3.0));
    try expectSame(f64, 0.0, lb.fdim(3.0, 5.0));
    try expectSame(f64, 0.0, lb.fdim(inf, inf));
    try expectSame(f64, 0.0, lb.fdim(-0.0, 0.0));
    try expectSame(f64, inf, lb.fdim(inf, 1.0));
    try testing.expect(math.isNan(lb.fdim(nan, 1.0)));
    try testing.expect(math.isNan(lb.fdim(1.0, nan)));
    try testing.expectEqual(@as(f32, 2.0), lb.fdimf(5.0, 3.0));
    try testing.expectEqual(@as(c_int, 0), errno(lb));
    try expectSame(f64, inf, lb.fdim(max, -max));
    try testing.expectEqual(ERANGE, errno(lb));

    try testing.expectEqual(@as(f64, 2.0), lb.fmax(1.0, 2.0));
    try testing.expectEqual(@as(f64, 1.0), lb.fmin(1.0, 2.0));
    try testing.expectEqual(@as(f64, 2.0), lb.fmax(nan, 2.0));
    try testing.expectEqual(@as(f64, 2.0), lb.fmax(2.0, nan));
    try testing.expectEqual(@as(f64, 2.0), lb.fmin(nan, 2.0));
    try testing.expectEqual(@as(f64, 2.0), lb.fmin(2.0, nan));
    try testing.expect(math.isNan(lb.fmax(nan, nan)));
    try testing.expect(math.isNan(lb.fmin(nan, nan)));
    try expectSame(f64, 0.0, lb.fmax(0.0, -0.0));
    try expectSame(f64, 0.0, lb.fmax(-0.0, 0.0));
    try expectSame(f64, -0.0, lb.fmin(0.0, -0.0));
    try expectSame(f64, -0.0, lb.fmin(-0.0, 0.0));
    try expectSame(f64, inf, lb.fmax(inf, -inf));
    try expectSame(f64, -inf, lb.fmin(inf, -inf));

    clear(lb);
    try testing.expectEqual(@as(f64, 10.0), lb.fma(2.0, 3.0, 4.0));
    // (1 + 2^-30)^2 is 1 + 2^-29 + 2^-60: the last term is beyond a
    // double's product, and fma keeps it.
    const x = 1.0 + 0x1p-30;
    try testing.expectEqual(@as(f64, 0x1p-60), lb.fma(x, x, -(1.0 + 0x1p-29)));
    const x_f: f32 = 1.0 + 0x1p-12;
    try testing.expectEqual(@as(f32, 0x1p-24), lb.fmaf(x_f, x_f, -(1.0 + 0x1p-11)));
    try expectSame(f64, inf, lb.fma(inf, 2.0, 1.0));
    try testing.expect(math.isNan(lb.fma(nan, 2.0, 1.0)));
    try testing.expectEqual(@as(c_int, 0), errno(lb));
    try testing.expect(math.isNan(lb.fma(inf, 0.0, 1.0)));
    try testing.expectEqual(EDOM, errno(lb));
    clear(lb);
    try testing.expect(math.isNan(lb.fma(inf, 1.0, -inf)));
    try testing.expectEqual(EDOM, errno(lb));
    clear(lb);
    try expectSame(f64, inf, lb.fma(max, 2.0, 0.0));
    try testing.expectEqual(ERANGE, errno(lb));
    try rig.deinit();
}

test "libc: pow, atan2 and hypot at their edges" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const Case = struct { x: f64, y: f64, r: f64, errno: c_int = 0 };
    const powers = [_]Case{
        // Anything to the power 0, and 1 to any power, is 1.
        .{ .x = nan, .y = 0.0, .r = 1.0 },
        .{ .x = inf, .y = -0.0, .r = 1.0 },
        .{ .x = 0.0, .y = 0.0, .r = 1.0 },
        .{ .x = 1.0, .y = nan, .r = 1.0 },
        .{ .x = 1.0, .y = inf, .r = 1.0 },
        .{ .x = nan, .y = 1.0, .r = nan },
        .{ .x = 2.0, .y = nan, .r = nan },
        // Whole numbers are exact.
        .{ .x = 2.0, .y = 10.0, .r = 1024.0 },
        .{ .x = 10.0, .y = 2.0, .r = 100.0 },
        .{ .x = 10.0, .y = 15.0, .r = 1e15 },
        .{ .x = 3.0, .y = 4.0, .r = 81.0 },
        .{ .x = 2.0, .y = -2.0, .r = 0.25 },
        .{ .x = 2.0, .y = 0.5, .r = 0x1.6a09e667f3bcdp0 },
        .{ .x = 7.0, .y = 1.0, .r = 7.0 },
        .{ .x = 4.0, .y = -1.0, .r = 0.25 },
        // A negative base has a power for a whole exponent alone.
        .{ .x = -2.0, .y = 3.0, .r = -8.0 },
        .{ .x = -2.0, .y = 2.0, .r = 4.0 },
        .{ .x = -2.0, .y = -3.0, .r = -0.125 },
        .{ .x = -8.0, .y = 1.0 / 3.0, .r = nan, .errno = EDOM },
        .{ .x = -1.0, .y = 0.5, .r = nan, .errno = EDOM },
        .{ .x = -1.0, .y = inf, .r = 1.0 },
        .{ .x = -1.0, .y = -inf, .r = 1.0 },
        // 0 to a negative power is a pole.
        .{ .x = 0.0, .y = -1.0, .r = inf, .errno = ERANGE },
        .{ .x = -0.0, .y = -1.0, .r = -inf, .errno = ERANGE },
        .{ .x = -0.0, .y = -2.0, .r = inf, .errno = ERANGE },
        .{ .x = 0.0, .y = -0.5, .r = inf, .errno = ERANGE },
        .{ .x = 0.0, .y = 2.0, .r = 0.0 },
        .{ .x = -0.0, .y = 3.0, .r = -0.0 },
        .{ .x = -0.0, .y = 2.0, .r = 0.0 },
        .{ .x = 0.0, .y = inf, .r = 0.0 },
        .{ .x = 0.0, .y = -inf, .r = inf },
        // Infinite exponents and bases.
        .{ .x = 2.0, .y = inf, .r = inf },
        .{ .x = 2.0, .y = -inf, .r = 0.0 },
        .{ .x = 0.5, .y = inf, .r = 0.0 },
        .{ .x = 0.5, .y = -inf, .r = inf },
        .{ .x = inf, .y = 2.0, .r = inf },
        .{ .x = inf, .y = -1.0, .r = 0.0 },
        .{ .x = -inf, .y = 3.0, .r = -inf },
        .{ .x = -inf, .y = 2.0, .r = inf },
        .{ .x = -inf, .y = -3.0, .r = -0.0 },
        .{ .x = -inf, .y = 0.5, .r = inf },
        // Beyond the type: an infinity or a 0 with the answer's sign.
        .{ .x = 2.0, .y = 1024.0, .r = inf, .errno = ERANGE },
        .{ .x = -2.0, .y = 1025.0, .r = -inf, .errno = ERANGE },
        .{ .x = 2.0, .y = -1075.0, .r = 0.0, .errno = ERANGE },
        .{ .x = -2.0, .y = -1077.0, .r = -0.0, .errno = ERANGE },
        .{ .x = 1e300, .y = 1e300, .r = inf, .errno = ERANGE },
        .{ .x = 1e-300, .y = 1e300, .r = 0.0, .errno = ERANGE },
        .{ .x = 2.0, .y = 1023.0, .r = 0x1p1023 },
        .{ .x = 2.0, .y = -1074.0, .r = tiny },
        .{ .x = 0.5, .y = 1074.0, .r = tiny },
    };
    for (powers) |case| {
        clear(lb);
        expectSame(f64, case.r, lb.pow(case.x, case.y)) catch |err| {
            std.debug.print("pow({e}, {e})\n", .{ case.x, case.y });
            return err;
        };
        testing.expectEqual(case.errno, errno(lb)) catch |err| {
            std.debug.print("errno after pow({e}, {e})\n", .{ case.x, case.y });
            return err;
        };
    }
    // Whole numbers to whole powers, while a double holds the product.
    var base: f64 = 2;
    while (base <= 20) : (base += 1) {
        var product: f64 = 1;
        var power: f64 = 0;
        while (power <= 12) : (power += 1) {
            try testing.expectEqual(product, lb.pow(base, power));
            try testing.expectEqual(if (@mod(power, 2) == 0) product else -product, lb.pow(-base, power));
            product *= base;
        }
    }

    const quarter_pi: f64 = @bitCast(@as(u64, 0x3fe921fb54442d18));
    const three_quarter_pi: f64 = @bitCast(@as(u64, 0x4002d97c7f3321d2));
    const angles = [_]Case{
        .{ .x = 0.0, .y = 1.0, .r = 0.0 },
        .{ .x = -0.0, .y = 1.0, .r = -0.0 },
        .{ .x = 0.0, .y = -1.0, .r = pi },
        .{ .x = -0.0, .y = -1.0, .r = -pi },
        .{ .x = 1.0, .y = 0.0, .r = half_pi },
        .{ .x = -1.0, .y = 0.0, .r = -half_pi },
        .{ .x = 1.0, .y = -0.0, .r = half_pi },
        // The origin is no error.
        .{ .x = 0.0, .y = 0.0, .r = 0.0 },
        .{ .x = -0.0, .y = 0.0, .r = -0.0 },
        .{ .x = 0.0, .y = -0.0, .r = pi },
        .{ .x = -0.0, .y = -0.0, .r = -pi },
        .{ .x = 1.0, .y = 1.0, .r = quarter_pi },
        .{ .x = 1.0, .y = inf, .r = 0.0 },
        .{ .x = -1.0, .y = inf, .r = -0.0 },
        .{ .x = 1.0, .y = -inf, .r = pi },
        .{ .x = -1.0, .y = -inf, .r = -pi },
        .{ .x = inf, .y = 1.0, .r = half_pi },
        .{ .x = -inf, .y = 1.0, .r = -half_pi },
        .{ .x = inf, .y = inf, .r = quarter_pi },
        .{ .x = -inf, .y = inf, .r = -quarter_pi },
        .{ .x = inf, .y = -inf, .r = three_quarter_pi },
        .{ .x = -inf, .y = -inf, .r = -three_quarter_pi },
        .{ .x = nan, .y = 1.0, .r = nan },
        .{ .x = 1.0, .y = nan, .r = nan },
    };
    clear(lb);
    for (angles) |case| {
        expectSame(f64, case.r, lb.atan2(case.x, case.y)) catch |err| {
            std.debug.print("atan2({e}, {e})\n", .{ case.x, case.y });
            return err;
        };
    }
    try testing.expectEqual(@as(c_int, 0), errno(lb));

    clear(lb);
    try testing.expectEqual(@as(f64, 5.0), lb.hypot(3.0, 4.0));
    try testing.expectEqual(@as(f64, 5.0), lb.hypot(-3.0, -4.0));
    try testing.expectEqual(@as(f64, 0.0), lb.hypot(0.0, -0.0));
    try testing.expectEqual(@as(f64, 7.0), lb.hypot(-7.0, 0.0));
    try expectSame(f64, inf, lb.hypot(inf, nan));
    try expectSame(f64, inf, lb.hypot(nan, -inf));
    try expectSame(f64, inf, lb.hypot(-inf, 1.0));
    try testing.expect(math.isNan(lb.hypot(nan, 1.0)));
    // Where the squares would overflow or vanish, the root does not.
    try testing.expect(apart(f64, lb.hypot(1e200, 1e200), 0x1.6a09e667f3bcdp0 * 1e200) <= 3);
    try testing.expect(apart(f64, lb.hypot(3e-200, 4e-200), 5e-200) <= 2);
    try testing.expectEqual(@as(c_int, 0), errno(lb));
    try expectSame(f64, inf, lb.hypot(max, max));
    try testing.expectEqual(ERANGE, errno(lb));
    try rig.deinit();
}

test "libc: no argument, whatever its bits, stops a math call" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var prng = std.Random.DefaultPrng.init(11);
    const random = prng.random();
    var round: usize = 0;
    var quotient: c_int = 0;
    var exponent: c_int = 0;
    var whole: f64 = 0;
    while (round < 3000) : (round += 1) {
        // Any bits at all: NaNs, infinities, subnormal numbers, and
        // every size of number as likely as any other.
        const x: f64 = @bitCast(random.int(u64));
        const y: f64 = @bitCast(random.int(u64));
        inline for (one_bounds) |entry| _ = @field(LibCBase, entry[0])(lb, x);
        inline for (.{ "ceil", "floor", "trunc", "round", "rint", "logb", "fabs" }) |name| _ = @field(LibCBase, name)(lb, x);
        inline for (.{ "pow", "atan2", "hypot", "fmod", "remainder", "nextafter", "fdim", "fmax", "fmin", "copysign" }) |name| _ = @field(LibCBase, name)(lb, x, y);
        _ = lb.remquo(x, y, &quotient);
        _ = lb.frexp(x, &exponent);
        _ = lb.modf(x, &whole);
        _ = lb.ilogb(x);
        _ = lb.lrint(x);
        _ = lb.lround(x);
        _ = lb.scalbn(x, @truncate(@as(i64, @bitCast(@as(u64, @bitCast(y))))));
        _ = lb.scalbln(x, @bitCast(@as(u64, @bitCast(y))));
        _ = lb.fma(x, y, x);
        // The same with a small whole second argument, where pow has
        // most of its cases.
        const n: f64 = @floatFromInt(random.intRangeAtMost(i32, -1100, 1100));
        _ = lb.pow(x, n);
        _ = lb.pow(n, x);
        _ = lb.tgamma(n / 2);
        _ = lb.lgamma(n / 2);
    }
    try rig.deinit();
}
