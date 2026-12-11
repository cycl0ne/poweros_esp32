// SPDX-License-Identifier: MIT
//! Host tests of styling ahead on several cores (1.30,
//! `Cascade.styleAhead`): the random pages of `shared_styles.zig` -
//! custom properties, `:has()`, `:nth-child(of S)`, shadow trees, slots
//! and parts, container queries, animations and transitions, counters,
//! pseudo-elements, first lines and letters - gathered, styled ahead by
//! 1, 2, 4 and 16 walks on the host's threads, and walked again answered
//! from that: every style and pseudo-element's the one the walk alone
//! makes, by its address. And in the cascade's check mode, every
//! element answered styled again in the walk and held against its
//! answer. The walk after `styleAhead` hands what html.library hands:
//! of an element styled ahead no more than its name, `order`, marks,
//! declarations, times and transitions; some elements loose - handed
//! whole, without `order`, with their subtrees -; and some gathered
//! that it never enters, as html's inline SVG content.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const sheet_module = @import("../sheet.zig");
const cascade_module = @import("../cascade.zig");
const threads_module = @import("../threads.zig");
const shared = @import("shared_styles.zig");
const Cascade = cascade_module.Cascade;

const testing = std.testing;

/// How many pages, and how many times each is changed and styled again.
const pages = 120;
const changes = 4;

/// The walks a page is styled ahead by.
const walk_counts = [_]u32{ 1, 2, 4, 16 };

/// The cascade's own memory, as css.library's heap is: one task's. A
/// helper that took from it would fail the test; the tables and the
/// helpers' walks take from `test_memory`, which any thread may.
const OneTask = struct {
    owner: std.Thread.Id,

    fn memory(one: *OneTask) memory_module.Memory {
        return .{ .context = one, .allocFn = alloc, .freeFn = free, .sorter = test_memory.sorter };
    }

    fn check(context: ?*anyopaque) void {
        const one: *OneTask = @ptrCast(@alignCast(context.?));
        if (std.Thread.getCurrentId() != one.owner) @panic("the cascade's own memory taken from by a helper");
    }

    fn alloc(context: ?*anyopaque, bytes: usize) ?[*]align(8) u8 {
        check(context);
        return test_memory.allocFn(test_memory.context, bytes);
    }

    fn free(context: ?*anyopaque, block: [*]align(8) u8, bytes: usize) void {
        check(context);
        test_memory.freeFn(test_memory.context, block, bytes);
    }
};

fn differ(seed: u64, round: usize, walks: u32, sheet_text: []const u8, with: []const ?*const css.Style, without: []const ?*const css.Style) error{TestExpectedEqual} {
    std.debug.print("seed {d}, change {d}, {d} walks: the styles differ\n{s}\n", .{ seed, round, walks, sheet_text });
    if (with.len != without.len) {
        std.debug.print("{d} styles styled ahead, {d} not\n", .{ with.len, without.len });
    } else for (with, without, 0..) |x, y, n| {
        if (x == y) continue;
        std.debug.print("style {d}: 0x{x} ahead, 0x{x} not\n", .{ n, if (x) |p| @intFromPtr(p) else 0, if (y) |p| @intFromPtr(p) else 0 });
    }
    return error.TestExpectedEqual;
}

fn runPage(seed: u64, ahead_seen: *usize) !void {
    var prng = std.Random.DefaultPrng.init(seed);
    const r = prng.random();
    var text_buffer: [16 * 1024]u8 = undefined;
    var w = shared.Writer.fixed(&text_buffer);
    const focused = r.boolean();
    (if (focused) shared.writeFocusedSheet(&w, r) else shared.writeSheet(&w, r)) catch return;
    const text = w.buffered();
    var shadow_buffer: [8 * 1024]u8 = undefined;
    var shadow_writer = shared.Writer.fixed(&shadow_buffer);
    shared.writeShadowSheet(&shadow_writer, r) catch return;
    const shadow_text = shadow_writer.buffered();
    var settings = cascade_module.Settings{
        .width = if (r.boolean()) 400 else 1024,
        .dark = r.boolean(),
        .quirks = r.uintLessThan(u8, 4) == 0,
        .language = if (r.boolean()) "en" else "",
        .workers = 16,
    };
    if (r.boolean()) settings.font_hook = &shared.hook;
    // Kept from one call to the next, or started for each.
    var threads = threads_module.Threads{ .memory = test_memory, .cores = 16, .keep = r.boolean() };
    defer threads.deinit();
    var one = OneTask{ .owner = std.Thread.getCurrentId() };
    var page = shared.Page{ .cascade = try Cascade.initWith(one.memory(), test_memory, settings) };
    page.cascade.helpers = threads.helpers();
    // A page of a few elements styled ahead as one of many is
    // (`styleAheadAsked`): a walk for each one, or each four.
    page.cascade.per_walk = if (r.boolean()) 1 else 4;
    if (r.boolean()) page.pseudos |= 1 << css.CSSPE_FIRST_LINE | 1 << css.CSSPE_FIRST_LETTER | 1 << css.CSSPE_SELECTION;
    var made: usize = 0;
    var reference: std.ArrayList(?*const css.Style) = .empty;
    defer {
        page.cascade.deinit();
        page.styles.deinit(testing.allocator);
        reference.deinit(testing.allocator);
    }
    const sheet = try sheet_module.parse(test_memory, text, .{});
    defer sheet_module.dispose(sheet);
    const shadow_sheet = try sheet_module.parse(test_memory, shadow_text, .{ .tree = 1 });
    defer sheet_module.dispose(shadow_sheet);
    defer for (page.blocks[0..made]) |b| sheet_module.disposeDeclarations(b);
    for (shared.styles ++ shared.hints, 0..) |block, i| {
        page.blocks[i] = try sheet_module.parseDeclarations(test_memory, block);
        made += 1;
    }
    try page.cascade.addSheet(sheet);
    try page.cascade.addSheet(shadow_sheet);
    if (try page.cascade.usesLookAhead()) page.words = try page.cascade.markWords();
    if (page.words > 16) return;
    var doc = shared.Doc.random(r);
    for (0..changes) |round| {
        // As html walks: some elements loose, handed whole and styled in
        // the walk; some gathered that the walk never enters.
        page.loose = if (r.boolean()) r.int(u64) & r.int(u64) & r.int(u64) else 0;
        page.extra = if (r.boolean()) r.int(u64) & r.int(u64) & r.int(u64) else 0;
        // And some walks a restyle's: parts of the tree left out.
        page.pruned = if (r.uintLessThan(u8, 3) == 0) r.int(u64) & r.int(u64) else 0;
        // The walk alone; then styled ahead by each number of walks,
        // the walk alone before each again sometimes, so that what is
        // styled ahead is new to the cascade's tables or not.
        page.ahead = 0;
        try page.walk(&doc);
        reference.clearRetainingCapacity();
        try reference.appendSlice(testing.allocator, page.styles.items);
        for (walk_counts) |walks| {
            if (r.uintLessThan(u8, 3) == 0) page.cascade.reset(page.cascade.settings);
            page.ahead = walks;
            page.asked = r.boolean();
            try page.walk(&doc);
            if (page.styled_ahead > 0) ahead_seen.* += 1;
            if (!std.mem.eql(?*const css.Style, page.styles.items, reference.items)) {
                // Styled again alone: the reference of this cascade's
                // tables after a reset.
                page.ahead = 0;
                const ahead_styles = try testing.allocator.dupe(?*const css.Style, page.styles.items);
                defer testing.allocator.free(ahead_styles);
                try page.walk(&doc);
                if (!std.mem.eql(?*const css.Style, ahead_styles, page.styles.items)) return differ(seed, round, walks, text, ahead_styles, page.styles.items);
                reference.clearRetainingCapacity();
                try reference.appendSlice(testing.allocator, page.styles.items);
            }
        }
        // Every answer held against the walk's own.
        const c = page.cascade;
        c.ahead.check = true;
        c.ahead.checked = 0;
        c.ahead.mismatches = 0;
        page.ahead = 4;
        page.asked = false;
        try page.walk(&doc);
        c.ahead.check = false;
        if (c.ahead.mismatches != 0) {
            std.debug.print("seed {d}, change {d}: {d} of {d} answers not the walk's\n{s}\n", .{ seed, round, c.ahead.mismatches, c.ahead.checked, text });
            return error.TestExpectedEqual;
        }
        if (!std.mem.eql(?*const css.Style, page.styles.items, reference.items)) return differ(seed, round, 4, text, page.styles.items, reference.items);
        for (0..r.intRangeAtMost(usize, 1, 3)) |_| doc.change(r);
    }
}

test "the walks styled ahead (1.30): no more than the cascade's workers - a call's CSSA_Workers fewer -, nor the cores; one without helpers" {
    var threads = threads_module.Threads{ .memory = test_memory, .cores = 8, .keep = false };
    defer threads.deinit();
    const c = try Cascade.initWith(test_memory, test_memory, .{ .workers = 2 });
    defer c.deinit();
    try testing.expectEqual(@as(u32, 1), c.walksFor(0));
    c.helpers = threads.helpers();
    for ([_]u32{ 0, 1, 2, 8, 64 }, [_]u32{ 2, 1, 2, 2, 2 }) |asked, walks| try testing.expectEqual(walks, c.walksFor(asked));
    c.settings.workers = 16;
    for ([_]u32{ 0, 4, 16 }, [_]u32{ 8, 4, 8 }) |asked, walks| try testing.expectEqual(walks, c.walksFor(asked));
}

test "styled ahead (1.30) where a shadow tree is entered at the top: every element styled ahead, the top elements after one whose kids are handed out too" {
    var threads = threads_module.Threads{ .memory = test_memory, .cores = 2, .keep = false };
    defer threads.deinit();
    const c = try Cascade.initWith(test_memory, test_memory, .{ .workers = 2 });
    defer c.deinit();
    c.helpers = threads.helpers();
    const sheet = try sheet_module.parse(test_memory, "div { color: red } p { margin: 1px } span { color: blue }", .{});
    defer sheet_module.dispose(sheet);
    try c.addSheet(sheet);
    const Gather = struct {
        fn one(cascade: *Cascade, name: [*:0]const u8, order: *u32, index: u32, count: u32) !void {
            const e = css.Element{ .name = name, .index = index, .count = count, .type_index = index, .type_count = count, .order = order.*, .flags = .{ .ordered = true } };
            order.* += 1;
            try testing.expect(cascade.gather(&e));
        }
        fn top(cascade: *Cascade, order: *u32, index: u32, count: u32) !void {
            try one(cascade, "div", order, index, count);
            for (0..40) |k| {
                try one(cascade, "p", order, @intCast(k + 1), 40);
                cascade.leave();
            }
            cascade.leave();
        }
    };
    var order: u32 = 0;
    try Gather.top(c, &order, 1, 2);
    try c.enterShadow(null);
    try Gather.one(c, "span", &order, 1, 1);
    c.leave();
    c.leaveShadow();
    try Gather.top(c, &order, 2, 2);
    try testing.expect(!c.ahead.gathered.top_plain);
    try testing.expectEqual(order, c.styleAhead(0, 2));
    c.restart();
}

test "styled ahead (1.30) by 1, 2, 4 and 16 walks: the styles the walk alone makes, random pages, changed and styled again" {
    var ahead_seen: usize = 0;
    for (0..pages) |n| try runPage(0xA4EAD + n, &ahead_seen);
    // Most pages were styled ahead at all.
    try testing.expect(ahead_seen > pages * changes);
}
