// SPDX-License-Identifier: MIT
//! Round r38's calc() work (css.library 1.46): in a length-percentage,
//! a comparison's percentages wait for their basis - which may be
//! negative, as a background's position's is (its area less its image)
//! - and are not compared with each other as the value is parsed, as
//! Chrome 159.0.8154.112 resolves `min(0%, 100%)` against a negative
//! basis to the basis itself.

const std = @import("std");
const testing = std.testing;
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const syntax = @import("../syntax.zig");
const calc = @import("../calc.zig");
const values_module = @import("../values.zig");

fn resolved(text: []const u8, basis: f64) !f64 {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    var tree: calc.Tree = .{};
    defer tree.deinit(test_memory);
    const parsed = (try calc.parse(&tree, test_memory, &values, 0, .{ .want = values_module.Want.length_percentage })).?;
    return calc.resolve(&tree, parsed.root, test_memory, basis, .length, null);
}

test "min() and max() of percentages alone (1.46): resolved against the basis, a negative one too, as Chrome 159 does" {
    try testing.expectApproxEqAbs(@as(f64, -200), try resolved("min(0%, 100%)", -200), 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 0), try resolved("max(0%, 100%)", -200), 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 200), try resolved("max(0%, 100%)", 200), 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 0), try resolved("min(0%, 100%)", 200), 1e-9);
    // Lengths of one unit are still compared at once.
    try testing.expectApproxEqAbs(@as(f64, 10), try resolved("min(10px, 20px)", -200), 1e-9);
}
