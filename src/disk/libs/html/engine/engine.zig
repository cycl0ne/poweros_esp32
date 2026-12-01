// SPDX-License-Identifier: MIT
//! The `html` module: pages read as the HTML standard reads them, and
//! XML read into the same tree, without exec or dos - what html.library
//! is built from, tested on the host on its own.
//!
//! Memory comes from the caller (`memory.zig`). A page's bytes are
//! decoded to UTF-8 in the encoding the standard finds for them
//! (`encoding.zig`), tokenized (`tokenizer.zig`, with `entities.zig`)
//! and built into a tree (`builder.zig`, `tree.zig`); XML goes through
//! `xml.zig`. A tree is written out as the standard serializes it
//! (`serialize.zig`), and its text read as it reads (`text.zig`).

pub const memory = @import("memory.zig");
pub const tree = @import("tree.zig");
pub const entities = @import("entities.zig");
pub const tokenizer = @import("tokenizer.zig");
pub const encoding = @import("encoding.zig");
pub const builder = @import("builder.zig");
pub const selects = @import("selects.zig");
pub const pseudo = @import("pseudo.zig");
pub const serialize = @import("serialize.zig");
pub const xml = @import("xml.zig");
pub const flat = @import("flat.zig");
pub const text = @import("text.zig");
pub const xmlchar = @import("xmlchar.zig");
pub const parse = @import("parse.zig");
pub const dom = @import("dom.zig");
pub const states = @import("states.zig");
pub const query = @import("query.zig");

test {
    _ = memory;
    _ = tree;
    _ = entities;
    _ = tokenizer;
    _ = encoding;
    _ = builder;
    _ = pseudo;
    _ = serialize;
    _ = xml;
    _ = flat;
    _ = text;
    _ = xmlchar;
    _ = selects;
    _ = parse;
    _ = dom;
    _ = states;
    _ = query;
    _ = @import("tests/tokenizer.zig");
    _ = @import("tests/tree.zig");
    _ = @import("tests/encoding.zig");
    _ = @import("tests/xmlconf.zig");
    _ = @import("tests/query.zig");
}
