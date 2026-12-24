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
pub const values = @import("values.zig");
pub const calc = @import("calc.zig");
pub const matrix = @import("matrix.zig");
pub const grammar = @import("grammar.zig");
pub const properties = @import("properties.zig");
pub const serialize = @import("serialize.zig");
pub const element = @import("element.zig");
pub const computed = @import("computed.zig");
pub const media = @import("media.zig");
pub const custom = @import("custom.zig");
pub const supports = @import("supports.zig");
pub const intern = @import("intern.zig");
pub const selectors = @import("selectors.zig");
pub const sheet = @import("sheet.zig");
pub const cascade = @import("cascade.zig");
pub const anchors = @import("anchors.zig");
/// The helpers of a cascade that styles ahead on the host's threads
/// (1.30): for tests and tools, never the library.
pub const threads = @import("threads.zig");

test {
    _ = memory;
    _ = input;
    _ = tokens;
    _ = syntax;
    _ = anb;
    _ = colour;
    _ = values;
    _ = calc;
    _ = matrix;
    _ = grammar;
    _ = properties;
    _ = serialize;
    _ = element;
    _ = computed;
    _ = media;
    _ = custom;
    _ = supports;
    _ = intern;
    _ = selectors;
    _ = sheet;
    _ = cascade;
    _ = anchors;
    _ = @import("tests/suite.zig");
    _ = @import("tests/wpt.zig");
}
