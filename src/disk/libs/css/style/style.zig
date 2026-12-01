// SPDX-License-Identifier: MIT
//! The `css` module: CSS read and applied without exec or dos - what
//! css.library is built from, tested on the host on its own.
//!
//! Memory comes from the caller (`memory.zig`): exec's for the library,
//! the test allocator for its tests. So far the module reads CSS's
//! syntax: a sheet's bytes decoded (`input.zig`), tokens (`tokens.zig`),
//! component values, rules and declarations (`syntax.zig`), An+B
//! (`anb.zig`), and colours (`colour.zig`).

pub const memory = @import("memory.zig");
pub const input = @import("input.zig");
pub const tokens = @import("tokens.zig");
pub const syntax = @import("syntax.zig");
pub const anb = @import("anb.zig");
pub const colour = @import("colour.zig");

test {
    _ = memory;
    _ = input;
    _ = tokens;
    _ = syntax;
    _ = anb;
    _ = colour;
    _ = @import("tests/suite.zig");
}
