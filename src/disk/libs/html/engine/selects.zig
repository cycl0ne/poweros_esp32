// SPDX-License-Identifier: MIT
//! Options, selects and `<selectedcontent>` as the parsers keep them.
//! The standard keeps, for each option, its selectedness and the select
//! whose list of options holds it, and runs steps when options and
//! `<selectedcontent>`s are put in, taken out and finish parsing: a
//! select's selected option is copied into its `<selectedcontent>`s
//! (§4.10.7, §4.10.10). The parsers - HTML's and XML's - keep that state
//! beside the tree for the elements they make and run the steps where
//! they change the tree; the copies put in run none. What a program
//! changes later is left as it is.

const std = @import("std");
const mem = std.mem;
const memory_mod = @import("memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const tree = @import("tree.zig");

const Node = tree.Node;
const Doc = tree.Doc;
const isHtml = tree.isHtml;

pub const Error = memory_mod.Error;

/// What the standard keeps on an option: its selectedness, and the
/// select whose list of options holds it (its cached nearest ancestor
/// select).
const OptionState = struct { select: ?*Node = null, selected: bool = false };

/// What a parser knows of a select without `multiple`: the option
/// selected in it, while what changes it goes through the parser.
const SelectState = struct { selected: ?*Node = null };

pub const Selects = struct {
    doc: *Doc,
    memory: Memory,
    option_states: memory_mod.PointerMap(OptionState) = .{},
    select_states: memory_mod.PointerMap(SelectState) = .{},
    /// The selects whose `<selectedcontent>`s wait for an update, as
    /// they were queued: what the standard leaves to a microtask is done
    /// when reading ends.
    pending_selects: List(*Node) = .{},
    /// Whether a select, an option or a `<selectedcontent>` was made, and
    /// how many of the last: what is put in or taken out of the tree is
    /// looked through for them only then.
    has_selects: bool = false,
    selectedcontents: usize = 0,
    /// Memory ran out where the parser could not say so at once.
    out_of_memory: bool = false,

    pub fn deinit(s: *Selects) void {
        s.option_states.deinit(s.memory);
        s.select_states.deinit(s.memory);
        s.pending_selects.deinit(s.memory);
    }

    /// What is kept beside an HTML element a parser makes: an option's
    /// selectedness - true where it has `selected` -, that there are
    /// selects.
    pub fn created(s: *Selects, element: *Node) Error!void {
        switch (tree.tagIn(element)) {
            .option => {
                s.has_selects = true;
                try s.option_states.put(s.memory, element, .{ .selected = tree.attribute(element, "selected") != null });
            },
            .select => {
                s.has_selects = true;
                try s.select_states.put(s.memory, element, .{});
            },
            .selectedcontent => {
                s.has_selects = true;
                s.selectedcontents += 1;
            },
            else => {},
        }
    }

    /// A node just put in the tree: the insertion steps of the options and
    /// `<selectedcontent>`s it holds, then their post-connection steps.
    pub fn inserted(s: *Selects, node: *Node) Error!void {
        if (!s.has_selects or node.kind != tree.ELEMENT) return;
        var at: ?*Node = node;
        while (at) |n| : (at = tree.nextInTree(n, node)) try s.insertionSteps(n);
        at = node;
        while (at) |n| : (at = tree.nextInTree(n, node)) s.postConnectionSteps(n);
    }

    /// A node just taken out of the tree: the removing steps of the
    /// options it holds. A `<selectedcontent>`'s only work out again
    /// whether it is disabled, which is read from the tree where needed.
    pub fn removed(s: *Selects, node: *Node) Error!void {
        if (!s.has_selects or node.kind != tree.ELEMENT) return;
        var at: ?*Node = node;
        while (at) |n| : (at = tree.nextInTree(n, node)) {
            if (!isHtml(n, .option)) continue;
            var selects: [2]*Node = undefined;
            for (selects[0..try s.updateNearestSelect(n, &selects)]) |select| try s.queueUpdate(select);
        }
    }

    /// Finish parsing the children of an element: the option children
    /// parsed steps, a selected option copied into its select's
    /// `<selectedcontent>`s.
    pub fn finished(s: *Selects, node: *Node) void {
        if (!isHtml(node, .option)) return;
        const state = s.option_states.get(node) orelse return;
        const select = state.select orelse return;
        if (!state.selected) return;
        s.updateSelectedContent(select);
    }

    /// Reading ends: the updates the standard leaves to a microtask.
    pub fn finish(s: *Selects) Error!void {
        while (s.pending_selects.len > 0) s.updateSelectedContent(s.pending_selects.room[0]);
        if (s.out_of_memory) return error.OutOfMemory;
    }

    fn insertionSteps(s: *Selects, n: *Node) Error!void {
        if (isHtml(n, .option)) {
            var selects: [2]*Node = undefined;
            const count = try s.updateNearestSelect(n, &selects);
            if (!isConnected(n)) return;
            for (selects[0..count]) |select| try s.queueUpdate(select);
        } else if (isHtml(n, .selectedcontent)) {
            if (!isConnected(n)) return;
            const found = selectedContentSelect(n);
            const select = found.select orelse return;
            if (found.disabled or tree.attribute(select, "multiple") != null) return;
            try s.queueUpdate(select);
        }
    }

    fn postConnectionSteps(s: *Selects, n: *Node) void {
        const select = if (isHtml(n, .option))
            (if (s.option_states.get(n)) |state| state.select else null)
        else if (isHtml(n, .selectedcontent))
            selectedContentSelect(n).select
        else
            return;
        const found = select orelse return;
        if (!s.isPending(found) or !isConnected(n)) return;
        s.updateSelectedContent(found);
    }

    fn isSelected(s: *Selects, option: *const Node) bool {
        if (s.option_states.get(option)) |state| return state.selected;
        return tree.attribute(option, "selected") != null;
    }

    fn setSelected(s: *Selects, option: *Node, selected: bool) Error!void {
        if (s.option_states.get(option)) |state| {
            state.selected = selected;
        } else {
            try s.option_states.put(s.memory, option, .{ .selected = selected });
        }
    }

    /// Update an option's nearest ancestor select: where the select that
    /// holds it changed, the selectedness setting algorithm run for the one
    /// it left and the one it joined. The selects whose
    /// `<selectedcontent>`s want updating go into `out`; their number is
    /// returned.
    fn updateNearestSelect(s: *Selects, option: *Node, out: *[2]*Node) Error!usize {
        const old = if (s.option_states.get(option)) |state| state.select else null;
        const new = nearestAncestorSelect(option);
        try s.option_states.put(s.memory, option, .{ .select = new, .selected = s.isSelected(option) });
        if (old == new) return 0;
        var count: usize = 0;
        for ([2]?*Node{ old, new }) |maybe| {
            const select = maybe orelse continue;
            const joined = if (select == new and old == null) option else null;
            const changed = try s.setSelectedness(select, joined);
            if (s.isSelected(option) or changed) {
                out[count] = select;
                count += 1;
            }
        }
        return count;
    }

    /// The selectedness setting algorithm: in a select without `multiple`
    /// only the last selected option stays selected, and where none is and
    /// the select shows one row, its first enabled option is selected.
    /// True where an option changed. `joined` is an option just put in;
    /// where it comes after everything else in the select, what changes is
    /// worked out from the option the select had selected, without going
    /// through all of them - the parser's usual case, and a select of
    /// thousands of options is read in linear time.
    fn setSelectedness(s: *Selects, select: *Node, joined: ?*Node) Error!bool {
        if (tree.attribute(select, "multiple") != null) return false;
        if (joined) |option| {
            if (s.select_states.get(select)) |state| {
                if (tree.nextSkipping(option, select) == null) {
                    const before = state.selected;
                    if (s.isSelected(option)) {
                        state.selected = option;
                        const last = before orelse return false;
                        if (last == option) return false;
                        try s.setSelected(last, false);
                        return true;
                    }
                    if (before != null or displaySize(select) != 1 or isDisabledOption(option)) return false;
                    state.selected = option;
                    try s.setSelected(option, true);
                    return true;
                }
            }
        }
        var changed = false;
        var first_enabled: ?*Node = null;
        var last_selected: ?*Node = null;
        var option = nextOption(select, null);
        while (option) |o| : (option = nextOption(select, o)) {
            if (s.isSelected(o)) {
                if (last_selected) |l| {
                    try s.setSelected(l, false);
                    changed = true;
                }
                last_selected = o;
            }
            if (first_enabled == null and !isDisabledOption(o)) first_enabled = o;
        }
        if (last_selected == null and displaySize(select) == 1) {
            if (first_enabled) |f| {
                try s.setSelected(f, true);
                changed = true;
                last_selected = f;
            }
        }
        try s.select_states.put(s.memory, select, .{ .selected = last_selected });
        return changed;
    }

    fn isPending(s: *Selects, select: *const Node) bool {
        for (s.pending_selects.items()) |pending| if (pending == select) return true;
        return false;
    }

    /// Queue an update of a select's `<selectedcontent>`s, where it has
    /// any and none is queued yet.
    fn queueUpdate(s: *Selects, select: *Node) Error!void {
        if (s.selectedcontents == 0 or s.isPending(select)) return;
        var at = select.first;
        while (at) |n| : (at = tree.nextInTree(n, select)) {
            if (isHtml(n, .selectedcontent)) return s.pending_selects.append(s.memory, select);
        }
    }

    /// Update a select's `<selectedcontent>`s: each that is not disabled
    /// given a copy of the children of the first selected option, without
    /// scripts, frames and embedded objects; emptied where none is.
    fn updateSelectedContent(s: *Selects, select: *Node) void {
        for (s.pending_selects.items(), 0..) |pending, i| {
            if (pending == select) {
                s.pending_selects.orderedRemove(i);
                break;
            }
        }
        if (s.selectedcontents == 0) return;
        if (tree.attribute(select, "multiple") != null) return;
        var first_selected: ?*Node = null;
        var option = nextOption(select, null);
        while (option) |o| : (option = nextOption(select, o)) {
            if (s.isSelected(o)) {
                first_selected = o;
                break;
            }
        }
        var at = select.first;
        while (at) |node| : (at = tree.nextInTree(node, select)) {
            if (!isHtml(node, .selectedcontent)) continue;
            const found = selectedContentSelect(node);
            if (found.disabled or found.select != select) continue;
            while (node.first) |child| tree.detach(child);
            const o = first_selected orelse continue;
            var child = o.first;
            while (child) |c| : (child = c.next) {
                const copy = s.doc.clone(c, true) orelse {
                    s.out_of_memory = true;
                    return;
                };
                if (isUnsafe(copy)) continue;
                if (copy.shadow) |shadow| dropUnsafe(shadow);
                dropUnsafe(copy);
                tree.append(node, copy);
            }
        }
    }
};

/// Whether `node` is connected: its root the document's node, through
/// the hosts of the shadow roots it is in.
pub fn isConnected(node: *const Node) bool {
    var at: *const Node = node;
    while (true) {
        while (at.parent) |p| at = p;
        if (at.kind == tree.DOCUMENT) return true;
        const host = at.host orelse return false;
        if (host.shadow != at) return false;
        at = host;
    }
}

// --- helpers on the tree ----------------------------------------------------------

/// The nearest ancestor select of an option (as the standard gets it):
/// none through a datalist, an hr, another option, or two optgroups.
/// An option's selectedness in a page nobody has touched, as reading
/// it leaves it: in a `select` with `multiple`, whether it has
/// `selected`; in another, whether it is the last of the select's
/// options with `selected`, or, where none has it and the select shows
/// one line, the first that is not disabled; outside a select, whether
/// it has `selected`.
pub fn selectedness(option: *const Node) bool {
    const has = tree.attribute(option, "selected") != null;
    const select = nearestAncestorSelect(option) orelse return has;
    if (tree.attribute(select, "multiple") != null) return has;
    var last_selected: ?*const Node = null;
    var first_enabled: ?*const Node = null;
    var at = nextOption(select, null);
    while (at) |o| : (at = nextOption(select, o)) {
        if (tree.attribute(o, "selected") != null) last_selected = o;
        if (first_enabled == null and !isDisabledOption(o)) first_enabled = o;
    }
    if (last_selected) |l| return l == option;
    // A display size of 0 shows one line too, as the browsers have it.
    return displaySize(select) <= 1 and first_enabled == option;
}

fn nearestAncestorSelect(option: *const Node) ?*Node {
    var optgroup = false;
    var at = option.parent;
    while (at) |a| : (at = a.parent) {
        if (isHtml(a, .datalist) or isHtml(a, .hr) or isHtml(a, .option)) return null;
        if (isHtml(a, .optgroup)) {
            if (optgroup) return null;
            optgroup = true;
        }
        if (isHtml(a, .select)) return a;
    }
    return null;
}

/// A `<selectedcontent>`'s select and whether it is disabled, as the
/// standard recalculates them: its nearest select; disabled where a
/// second select is above that, or an option or another
/// `<selectedcontent>` is above it before a second select.
fn selectedContentSelect(node: *const Node) struct { select: ?*Node, disabled: bool } {
    var nearest: ?*Node = null;
    var at = node.parent;
    while (at) |a| : (at = a.parent) {
        if (isHtml(a, .select)) {
            if (nearest == null) {
                nearest = a;
                continue;
            }
            return .{ .select = nearest, .disabled = true };
        }
        if (isHtml(a, .option) or isHtml(a, .selectedcontent)) return .{ .select = nearest, .disabled = true };
    }
    return .{ .select = nearest, .disabled = false };
}

/// The options of a select, as its list of options has them, one at a
/// time: `after` the last one given, null to begin.
fn nextOption(select: *const Node, after: ?*const Node) ?*Node {
    var at: ?*Node = if (after) |a| tree.nextSkipping(a, select) else select.first;
    while (at) |node| {
        if (isHtml(node, .option)) return node;
        const skip = isHtml(node, .select) or isHtml(node, .hr) or isHtml(node, .datalist) or
            (isHtml(node, .optgroup) and optgroupBetween(node, select));
        at = if (skip) tree.nextSkipping(node, select) else tree.nextInTree(node, select);
    }
    return null;
}

fn optgroupBetween(node: *const Node, select: *const Node) bool {
    var at = node.parent;
    while (at) |a| : (at = a.parent) {
        if (a == select) return false;
        if (isHtml(a, .optgroup)) return true;
    }
    return false;
}

fn isDisabledOption(option: *const Node) bool {
    if (tree.attribute(option, "disabled") != null) return true;
    if (option.parent) |p| {
        if (isHtml(p, .optgroup) and tree.attribute(p, "disabled") != null) return true;
    }
    return false;
}

/// A select's display size: its `size` read by the rules for parsing
/// non-negative integers, else 4 with `multiple` and 1 without.
fn displaySize(select: *const Node) u32 {
    if (tree.attributeValue(select, "size")) |s| {
        if (parseNonNegative(s)) |v| return v;
    }
    return if (tree.attribute(select, "multiple") != null) 4 else 1;
}

/// The rules for parsing non-negative integers; a value past u32's is
/// u32's largest.
fn parseNonNegative(s: []const u8) ?u32 {
    var i: usize = 0;
    while (i < s.len and (s[i] == ' ' or s[i] == '\t' or s[i] == '\n' or s[i] == 0x0C or s[i] == '\r')) i += 1;
    var negative = false;
    if (i < s.len and s[i] == '-') {
        negative = true;
        i += 1;
    } else if (i < s.len and s[i] == '+') {
        i += 1;
    }
    if (i >= s.len or s[i] < '0' or s[i] > '9') return null;
    var value: u32 = 0;
    while (i < s.len and s[i] >= '0' and s[i] <= '9') : (i += 1) {
        value = std.math.mul(u32, value, 10) catch std.math.maxInt(u32);
        value = std.math.add(u32, value, s[i] - '0') catch std.math.maxInt(u32);
    }
    if (negative and value != 0) return null;
    return value;
}

fn isUnsafe(node: *const Node) bool {
    if (node.kind != tree.ELEMENT) return false;
    if (node.space == tree.NS_SVG) return mem.eql(u8, tree.nameOf(node), "script");
    if (node.space != tree.NS_HTML) return false;
    return switch (tree.tagIn(node)) {
        .script, .frame, .iframe, .embed, .object => true,
        else => false,
    };
}

/// The scripts, frames and embedded objects under a copy taken away,
/// in the shadow roots it holds too.
fn dropUnsafe(root: *Node) void {
    var at = root.first;
    while (at) |node| {
        if (isUnsafe(node)) {
            const next = tree.nextSkipping(node, root);
            tree.detach(node);
            at = next;
        } else {
            if (node.shadow) |shadow| dropUnsafe(shadow);
            at = tree.nextInTree(node, root);
        }
    }
}
