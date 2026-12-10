// SPDX-License-Identifier: MIT
//! QueryHTML's walk: the elements of the tree a node is in handed to a
//! cascade as css.library walks one - each described as `css.Element`
//! has it, in the order of the page -, and those at or under the node
//! that the cascade's selector matches gathered, in that order.
//!
//! The cascade is any type with the calls css.library's walk is made of
//! (`query` says which): html.library's goes through css.library's jump
//! table, a host test's to the `css` module itself.
//!
//! **Two walks where the selector looks ahead.** `:has()`, and
//! `:nth-last-child()` and `:nth-last-of-type()` with `of`, ask what
//! comes after an element: a first walk over the whole tree answers
//! them, in the words each element is given, and the second reads them.
//! **The second walk is short.** What it gathers lies at or under the
//! node, and a selector looks at nothing of an element but the elements
//! above it and the siblings before them: the walk enters the node's
//! ancestors, the siblings before each - not what they hold -, and the
//! node with all it holds, and stops when it leaves the node. The node
//! is `:scope` while it is open.
//!
//! What it walks is the tree the node is in: a document's, a template's
//! content, a shadow root's, or one placed nowhere. A template's content
//! and a shadow root are trees of their own, which a walk does not
//! enter, as `querySelector()` does not.

const std = @import("std");
const mem = std.mem;
const sdk_html = @import("sdk").html;
const memory_mod = @import("memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const tree = @import("tree.zig");
const walk = @import("walk.zig");

const Node = tree.Node;

pub const Error = memory_mod.Error;

const Walk = walk.Walk;
const Describer = walk.Describer;
const countElements = walk.countElements;

/// What a query found.
pub const Found = struct {
    /// Where the elements found go, the first as many as there is room
    /// for.
    into: []*Node = &.{},
    /// How many were found, also those there was no room for.
    count: u32 = 0,
    /// Whether to stop at the first.
    first_only: bool = false,
};

/// The elements at or under `from` the cascade's selector names, into
/// `found`, in the order of the page. `cascade` answers as css.library's
/// calls do, with its selector added (`AddSelector`):
/// `usesLookAhead() bool` (CascadeUsesHas), `markWords() u32`
/// (CascadeMarkWords), `mark(*const css.Element) bool` (MarkElement),
/// `style(*const css.Element) bool` (StyleElement, true for a style),
/// `scope()` (ScopeElement), `matches() bool` (MatchSelector of the
/// selector), `leave()` (LeaveElement) and `reset()` (ResetCascade).
/// Nothing is found under a node that is no document, fragment or
/// element. OutOfMemory where the walk or the cascade had not the
/// memory: what it found so far is in `found`, and the cascade is left
/// in the walk, to be given back.
pub fn query(memory: Memory, cascade: anytype, from: *const Node, found: *Found) Error!void {
    switch (from.kind) {
        tree.DOCUMENT, tree.FRAGMENT, tree.ELEMENT => {},
        else => return,
    }
    const top = tree.rootOf(from);
    var d = Describer{
        .memory = memory,
        .html_document = if (from.document) |doc| doc.flags & sdk_html.HTMLDF_XML == 0 else true,
    };
    defer d.deinit();

    // The first walk, over the whole tree, where the selector looks
    // ahead.
    var marks: []u32 = &.{};
    defer memory.free(u32, marks);
    var words: u32 = 0;
    if (cascade.usesLookAhead()) {
        words = cascade.markWords();
        marks = memory.alloc(u32, countElements(top) * words) orelse return error.OutOfMemory;
        @memset(marks, 0);
        var w = try Walk.init(memory, top);
        defer w.deinit();
        var order: usize = 0;
        while (try w.next()) |event| switch (event) {
            .enter => |e| {
                const element = try d.describe(e.node, e.place, marks[order * words ..].ptr);
                order += 1;
                if (!cascade.mark(&element)) return error.OutOfMemory;
            },
            .leave => cascade.leave(),
            .text, .enter_shadow, .leave_shadow => {},
        };
        cascade.reset();
    }

    // The elements above `from`, from the top down.
    var path: List(*const Node) = .{};
    defer path.deinit(memory);
    if (from.kind == tree.ELEMENT) {
        var at: ?*const Node = from;
        while (at) |n| : (at = n.parent) {
            if (n.kind == tree.ELEMENT) try path.append(memory, n);
        }
        mem.reverse(*const Node, path.items());
    }
    const whole = from.kind != tree.ELEMENT;
    var w = try Walk.init(memory, top);
    defer w.deinit();
    var order: usize = 0;
    var depth: usize = 0;
    var inside = whole;
    while (try w.next()) |event| switch (event) {
        .enter => |e| {
            const on_path = !inside and depth < path.len and path.items()[depth] == e.node;
            const element = try d.describe(e.node, e.place, if (words > 0) marks[order * words ..].ptr else null);
            order += 1;
            if (!cascade.style(&element)) return error.OutOfMemory;
            depth += 1;
            if (e.node == from) {
                inside = true;
                cascade.scope();
            }
            if (inside) {
                if (cascade.matches()) {
                    if (found.count < found.into.len) found.into[found.count] = @constCast(e.node);
                    found.count += 1;
                    if (found.first_only) return;
                }
            } else if (!on_path) {
                // A sibling before an ancestor: what it holds is passed
                // over, and its marks with it.
                w.skipChildren();
                order += countElements(e.node) - 1;
                cascade.leave();
                depth -= 1;
            }
        },
        .leave => |node| {
            cascade.leave();
            depth -= 1;
            if (node == from) return;
        },
        .text, .enter_shadow, .leave_shadow => {},
    };
}
