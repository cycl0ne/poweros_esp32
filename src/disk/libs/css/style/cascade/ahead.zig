// SPDX-License-Identifier: MIT
//! Styling ahead on helper threads (moved out of cascade.zig): the walk
//! gathered for the workers, the jobs they run and the answers they keep.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const Memory = memory_module.Memory;
const List = memory_module.List;
const intern = @import("../intern.zig");
const element = @import("../element.zig");
const sheet_module = @import("../sheet.zig");
const none = sheet_module.none;
const cascade_mod = @import("../cascade.zig");
const Error = cascade_mod.Error;
const Stack = cascade_mod.Stack;
const Matched = cascade_mod.Matched;
const keepElement = cascade_mod.keepElement;
const Cascade = cascade_mod.Cascade;
const Walk = cascade_mod.Walk;
const pseudoOf = cascade_mod.pseudoOf;
const most_workers = cascade_mod.most_workers;
const pseudo_count = cascade_mod.pseudo_count;
const default_pseudos = cascade_mod.default_pseudos;
const cascade_custom = @import("custom.zig");
const CustomMap = cascade_custom.CustomMap;

// --- styled ahead, on several cores (1.30) ------------------------------------------

/// The element reached in a walk that gathers (`GatherElement`): kept,
/// with where it stands, for `styleAhead` to style; no style is made.
/// The first after `init`, `reset` or `restart` - or after the walk
/// `styleAhead` answers - begins the walk. False where it could not
/// be kept, and while another walk is open: the element is not
/// entered then, and its `leave` passes over it.
pub fn gather(c: *Cascade, given: *const css.Element) bool {
    if (!c.ahead.gathering) {
        const w = &c.walk;
        if (w.depth > 0 or w.roots.len > 0 or w.lost > 0 or w.shadow_depth > 0 or c.settings.mark_walk) {
            w.lost += 1;
            return false;
        }
        c.forgetAhead();
        c.ahead.gathering = true;
    }
    return c.gatherEnter(given);
}

/// Every element gathered given back, and the answers styled ahead.
pub fn forgetAhead(c: *Cascade) void {
    c.ahead.gathered.clear();
    c.ahead.gathering = false;
    c.ahead.answering = false;
}

/// `forgetAhead`, and the room they were kept in given back too: on
/// `reset` and `restart`, which end the walk that was answered - the
/// room is some hundred bytes an element gathered. The next walk that
/// gathers takes room for as many again at once.
pub fn dropAhead(c: *Cascade) void {
    c.ahead.gathered.release(c.memory);
    c.ahead.jobs.deinit(c.memory);
    c.forgetAhead();
}

/// An element nothing is styled ahead for, as the walk that gathers
/// could not keep it.
pub fn lose(c: *Cascade) bool {
    c.ahead.gathered.broken = true;
    c.walk.lost += 1;
    return false;
}

pub fn gatherEnter(c: *Cascade, given: *const css.Element) bool {
    const g = &c.ahead.gathered;
    const w = &c.walk;
    const m = c.memory;
    const d = w.depth;
    if (w.lost > 0) return c.lose();
    if (g.nodes.room.len == 0) g.reserveExpected(m);
    if (!g.nodes.reserve(m, 1) or !g.answers.reserve(m, 1) or !g.events.reserve(m, 1) or !g.open.reserve(m, 1)) return c.lose();
    // The orders are an element's place in the page: some thousand.
    const ordered = given.flags.ordered and given.order < 1 << 24;
    if (ordered) while (g.by_order.len <= given.order) if (!g.by_order.append(m, none)) return c.lose();
    const kept = keepElement(given, &g.stack) catch return c.lose();
    const shadow_top = w.shadow_depth > 0 and w.shadows.items()[w.shadow_depth - 1].base == d;
    const parent: u32 = if (d == 0 or shadow_top) none else g.open.items()[d - 1];
    _ = w.enterWith(given, kept, given) catch {
        g.broken = true;
        if (w.depth > d) _ = g.open.append(m, none);
        return false;
    };
    const n: u32 = @intCast(g.nodes.len);
    _ = g.nodes.append(m, .{
        .kept = kept,
        .given = given.*,
        .event = @intCast(g.events.len),
        .parent = parent,
        .depth = @intCast(d),
        .in_shadow = w.shadow_depth > 0,
        .plain = w.shadow_depth == 0,
    });
    _ = g.answers.append(m, .{});
    _ = g.events.append(m, .{ .kind = .enter, .at = n });
    _ = g.open.append(m, n);
    if (ordered) g.by_order.items()[given.order] = n;
    return true;
}

/// The element entered last in a walk that gathers left: the shadow
/// trees entered in it and not left with it.
pub fn gatherLeave(c: *Cascade) void {
    const w = &c.walk;
    const g = &c.ahead.gathered;
    const m = c.memory;
    if (w.lost > 0 or w.depth == 0) return;
    var k = w.shadow_depth;
    while (k > 0 and w.shadows.items()[k - 1].base >= w.depth) : (k -= 1) g.record(m, .leave_shadow, 0);
    const n = g.open.pop() orelse return;
    if (n == none) return;
    g.record(m, .leave, n);
    const node = &g.nodes.items()[n];
    node.end = @intCast(g.events.len);
    node.size = @intCast(g.nodes.len - n);
}

pub fn gatherEnterShadow(c: *Cascade, host: ?*const css.Style) Error!void {
    const w = &c.walk;
    const g = &c.ahead.gathered;
    const m = c.memory;
    const before = w.shadow_depth;
    w.enterShadow(host) catch |err| {
        g.broken = true;
        return err;
    };
    if (w.shadow_depth == before or !g.hosts.append(m, host)) {
        g.broken = true;
        return;
    }
    g.record(m, .enter_shadow, @intCast(g.hosts.len - 1));
    // Its top elements are no kids its parent may hand out.
    if (w.depth > 0) {
        const open = g.open.items()[w.depth - 1];
        if (open != none) g.nodes.items()[open].plain = false;
    } else g.top_plain = false;
}

pub fn gatherLeaveShadow(c: *Cascade) void {
    const w = &c.walk;
    if (w.lostShadow().* > 0 or w.shadow_depth == 0) return w.leaveShadow();
    const base = w.shadows.items()[w.shadow_depth - 1].base;
    while (w.depth > base) {
        c.gatherLeave();
        w.leave();
    }
    c.ahead.gathered.record(c.memory, .leave_shadow, 0);
    w.leaveShadow();
}

/// The elements gathered since the walk that gathers began styled
/// ahead (`StyleAheadTagList`): the root down, each element against
/// its parent's style as `enter` would style it there, with the
/// pseudo-elements `pseudos` names (`1 << css.CSSPE_BEFORE | ...`);
/// the kids of an element once it is styled by whichever walk is
/// free - the caller's one of them, and as many as `workers` says (0
/// for `Settings.workers`), no more than `Settings.workers` nor the
/// helpers' cores (`walksFor`). A
/// subtree under an element of `display: none` is not styled. The
/// walk that gathered is closed, and one begun as `restart` begins
/// it, whose `enter` answers an element gathered (`flags.ordered`)
/// what was styled for it. How many elements were styled ahead; 0
/// where none could be, and the walk styles them as before.
pub fn styleAhead(c: *Cascade, pseudos: u32, workers: u32) u32 {
    const a = &c.ahead;
    if (!a.gathering) return 0;
    // The walk that gathered closed: what is still open in it left.
    const w = &c.walk;
    w.lost = 0;
    while (w.depth > 0) {
        c.gatherLeave();
        w.leave();
    }
    while (w.shadow_depth > 0) c.gatherLeaveShadow();
    w.endWalk();
    c.settings.mark_walk = false;
    a.gathering = false;
    // Answered from only once there is something to answer: on 0 the
    // walk after styles as after `restart`.
    a.answering = false;
    const g = &a.gathered;
    if (g.broken or g.nodes.len == 0 or !g.finish(c.memory)) return 0;
    c.build() catch return 0;
    c.freeze() catch return 0;
    // The walks: the caller's and the helpers'.
    var walks = c.walksFor(workers);
    var made: u32 = 1;
    while (made < walks) : (made += 1) if (c.workerAt(made) == null) break;
    walks = made;
    a.walks = walks;
    // The queue, with room for a job a node.
    a.jobs.clear();
    if (!a.jobs.reserveExact(c.memory, g.nodes.len + 1)) return 0;
    a.answering = true;
    a.queue = .{};
    a.styled = 0;
    a.pseudos = pseudos;
    a.root_style = w.root_style;
    const count: u32 = @intCast(g.nodes.len);
    a.grain = if (a.check) 4 else if (walks == 1) std.math.maxInt(u32) else @max(16, count / (walks * 8));
    a.lock = if (c.helpers) |h| h.lock else a.spin.lock();
    if (g.top_plain) {
        a.pushKids(none, 0, g.tops.len);
    } else a.push(.{ .parent = none, .first = 0, .from = 0, .to = @intCast(g.events.len) });
    const several = walks > 1;
    a.desk = .{ .real = c.settings.font_hook, .lock = &a.lock.?, .table = c.tables };
    if (several) {
        c.lock = &a.lock.?;
        c.kept.lock = c.lock;
        if (c.settings.font_hook != null) {
            w.font_hook = &a.desk.here;
            for (c.workers[0 .. walks - 1]) |worker| worker.?.walk.font_hook = &a.desk.helper;
        }
    }
    const helpers = c.helpers;
    const started = if (several) helpers.?.startFn(helpers.?.context, walks - 1, runHelper, c) else 0;
    c.work(w, true);
    if (started > 0) helpers.?.waitFn(helpers.?.context);
    a.styled = w.styled_ahead;
    w.styled_ahead = 0;
    for (c.workers[0 .. walks - 1]) |worker| {
        a.styled += worker.?.walk.styled_ahead;
        worker.?.walk.styled_ahead = 0;
    }
    c.lock = null;
    c.kept.lock = null;
    w.font_hook = null;
    for (c.workers[0 .. walks - 1]) |worker| {
        worker.?.walk.font_hook = null;
        worker.?.walk.shed();
    }
    a.desk.forget();
    w.resetWalk();
    w.root_style = a.root_style;
    w.last_given = null;
    return a.styled;
}

/// `styleAhead` as css.library's StyleAheadTagList asks it, and a
/// tool on the host's threads (`threads.zig`): with a walk for each
/// `per_walk` elements gathered at most; with one walk - one core,
/// no helpers, `workers` 1, or fewer than twice `per_walk` elements
/// gathered - nothing is styled ahead, and the walk that gathered is
/// ended as `restart` ends it, so that the walk after it styles
/// every element itself.
pub fn styleAheadAsked(c: *Cascade, pseudos: u32, workers: u32) u32 {
    // A walk for each `per_walk` elements gathered, no more.
    const gathered = c.ahead.gathered.nodes.len / @max(c.per_walk, 1);
    const walks = @min(c.walksFor(workers), @max(1, @min(gathered, most_workers)));
    if (walks < 2) {
        if (c.ahead.gathering) c.restart();
        return 0;
    }
    return c.styleAhead(pseudos, @intCast(walks));
}

/// How many walks `styleAhead` styles with, `workers` asked (0 for
/// `Settings.workers`): no more than `Settings.workers` - a call asks
/// fewer (`CSSA_Workers`) -, the helpers' cores, nor `most_workers`;
/// 1 without helpers.
pub fn walksFor(c: *const Cascade, workers: u32) u32 {
    const own = @min(c.settings.workers, most_workers);
    const asked = if (workers != 0) @min(workers, own) else own;
    const h = c.helpers orelse return 1;
    return @max(1, @min(asked, @max(h.cores, 1)));
}

/// What the walks read and must not add to while several style:
/// every custom property's name a declaration the sheets, the
/// elements gathered and their hosts hold numbered, their kept names
/// made, ranked, the registered ones' initial values worked out, and
/// the custom group of an element with none of its own made.
pub fn freeze(c: *Cascade) Error!void {
    const g = &c.ahead.gathered;
    // The sheets' names once an index: some thousand on a page whose
    // root declares a theme's.
    if (!c.names_frozen) {
        for (c.index.occurrences.items()) |occurrence| {
            for (occurrence.sheet.declared.customs.items()) |cd| _ = try c.names.intern(cd.name);
        }
        c.names_frozen = true;
    }
    for (g.nodes.items()) |*n| {
        for ([_]?*const css.Declarations{ n.given.style, n.given.hints }) |held| {
            const d: *const sheet_module.Declarations = @ptrCast(@alignCast(held orelse continue));
            for (d.declared.customsOf(d.block)) |cd| _ = try c.names.intern(cd.name);
        }
    }
    for (g.hosts.items()) |held| {
        const style = held orelse continue;
        const group = style.custom;
        for (0..group.count) |i| _ = try c.names.intern(std.mem.span(group.properties.?[i].name));
    }
    try c.rankNames();
    for (0..c.names.list.len) |number| _ = try c.walk.keptName(@intCast(number));
    for (c.index.registered.items(), 0..) |r, number| {
        if (r != null) _ = try c.walk.initialOf(@intCast(number));
    }
    _ = try c.walk.customGroup(&cascade_custom.empty_customs);
}

/// Helper `index`'s walk (from 1), made the first time.
pub fn workerAt(c: *Cascade, index: u32) ?*Worker {
    if (c.workers[index - 1]) |worker| return worker;
    const h = c.helpers orelse return null;
    const m = h.memoryFn(h.context, index) orelse return null;
    const worker = c.memory.create(Worker) orelse return null;
    worker.* = .{ .arena = .{ .backing = m }, .walk = undefined };
    worker.walk.init(c, m, &worker.arena) catch {
        c.memory.destroy(Worker, worker);
        return null;
    };
    c.workers[index - 1] = worker;
    return worker;
}

/// A helper: a walk of its own taken, and jobs from the queue until
/// none is left.
pub fn runHelper(arg: *anyopaque) void {
    const c: *Cascade = @ptrCast(@alignCast(arg));
    const a = &c.ahead;
    const index = @atomicRmw(u32, &a.queue.joined, .Add, 1, .acq_rel) + 1;
    if (index >= a.walks) return;
    const worker = c.workers[index - 1] orelse return;
    c.work(&worker.walk, false);
}

/// Jobs taken and done until none is left or being done; the caller
/// answers the helpers' fonts meanwhile.
pub fn work(c: *Cascade, w: *Walk, caller: bool) void {
    const a = &c.ahead;
    while (true) {
        if (a.take()) |job| {
            w.runJob(job, caller);
            _ = @atomicRmw(u32, &a.queue.pending, .Sub, 1, .release);
            continue;
        }
        if (@atomicLoad(u32, &a.queue.pending, .acquire) == 0) return;
        if (caller) a.desk.serve();
        std.atomic.spinLoopHint();
    }
}

pub fn usesLookAhead(c: *Cascade) Error!bool {
    try c.build();
    return c.index.uses_look_ahead;
}

/// The words of marks each node keeps for the look-ahead questions.
pub fn markWords(c: *Cascade) Error!u32 {
    try c.build();
    return c.index.registry.words();
}

/// A job's elements styled: its events walked again, each element
/// entered styled and answered, a subtree under one that is not
/// styled - `display: none`, or that could not be - passed over, the
/// kids of one with many elements below it handed out to the queue.
pub fn runJob(w: *Walk, job: Job, caller: bool) void {
    const a = &w.cascade.ahead;
    const g = &a.gathered;
    w.resetWalk();
    w.root_style = a.root_style;
    defer w.resetWalk();
    w.openPath(job) catch return;
    const nodes = g.nodes.items();
    const events = g.events.items();
    var i = job.from;
    var to = job.to;
    while (i < to) {
        const e = events[i];
        switch (e.kind) {
            .enter => {
                const node = &nodes[e.at];
                w.missed = false;
                const entered = w.enterWith(&node.given, node.kept, &node.given);
                const style = entered catch null;
                const kept_on = if (entered) |_| w.keepAnswer(e.at, style) else |_| false;
                if (caller) a.desk.serve();
                const descend = kept_on and style != null and style.?.box.display.box != .none;
                if (!descend) {
                    w.leave();
                    i = node.end;
                    continue;
                }
                if (node.plain and node.kid_count > 0 and node.size > a.grain) {
                    const kids = g.kidsOf(e.at)[0..node.kid_count];
                    if (node.end != to) {
                        // More of the job after it - the top elements
                        // after it, one job where a shadow tree was
                        // entered at the top -: all its kids handed
                        // out, and this walk goes on past it.
                        a.pushKids(e.at, 0, kids.len);
                        w.leave();
                        i = node.end;
                        continue;
                    }
                    // Its kids handed out but the one with the most
                    // elements below it, which this walk goes on
                    // with: it is in its parent already, and the
                    // elements down to the many at the root of a
                    // page are styled with no wait between them.
                    var big: usize = 0;
                    for (kids, 0..) |k, at| {
                        if (nodes[k].size > nodes[kids[big]].size) big = at;
                    }
                    a.pushKids(e.at, 0, big);
                    a.pushKids(e.at, big + 1, kids.len);
                    // The kids before it, its siblings.
                    const level = &w.levels.items()[w.depth - 1];
                    if (!level.children.reserve(w.memory, big)) {
                        a.pushKids(e.at, big, big + 1);
                        w.leave();
                        i = node.end;
                        continue;
                    }
                    for (kids[0..big]) |k| _ = level.children.append(w.memory, nodes[k].kept);
                    i = nodes[kids[big]].event;
                    to = nodes[kids[big]].end;
                    w.last_given = null;
                    continue;
                }
                i += 1;
            },
            .leave => {
                w.leave();
                i += 1;
            },
            .enter_shadow => {
                const before = w.shadow_depth;
                w.enterShadow(g.hosts.items()[e.at]) catch {};
                // A tree that could not be opened: what is in it is not
                // styled ahead.
                if (w.shadow_depth == before) return;
                i += 1;
            },
            .leave_shadow => {
                w.leaveShadow();
                i += 1;
            },
        }
    }
}

/// The `css.Pseudo` values `CSSA_Pseudos` may name: those below 32
/// (the scroll bar's parts of 1.49 run past it).
const ahead_mask: u32 = if (pseudo_count >= 32) ~@as(u32, 0) else (@as(u32, 1) << pseudo_count) - 1;

/// What was styled for the element entered last kept as its answer,
/// with those of its pseudo-elements `Ahead.pseudos` names that may
/// be asked of it (`askable`). False where it is not kept.
pub fn keepAnswer(w: *Walk, n: u32, style: ?*const css.Style) bool {
    const a = &w.cascade.ahead;
    const level = &w.levels.items()[w.depth - 1];
    const values = w.arena.memory();
    var named: u64 = 0;
    for (w.pseudo_matched.items()) |found| named |= Answer.bit(found.pseudo);
    var got = Answer{ .style = style, .customs = level.customs, .unvisited = level.unvisited, .inheritable = level.inheritable, .named = named };
    if (level.firsts.len > 0) {
        const firsts = values.alloc(Matched, level.firsts.len) orelse return false;
        @memcpy(firsts, level.firsts.items());
        got.firsts = firsts;
    }
    if (style) |own| {
        var list: ?*[pseudo_count]?*const css.Style = null;
        var bits = a.pseudos & ahead_mask;
        while (bits != 0) : (bits &= bits - 1) {
            const p: u8 = @intCast(@ctz(bits));
            const pseudo: css.Pseudo = @enumFromInt(p);
            const code = p + 1;
            if (!askable(pseudo, named & Answer.bit(code) != 0, own, &a.gathered.nodes.items()[n])) continue;
            const made = w.stylePseudo(pseudo) catch return false;
            if (made != null) {
                if (list == null) {
                    list = values.create([pseudo_count]?*const css.Style) orelse return false;
                    list.?.* = @splat(null);
                }
                list.?[p] = made;
            }
            got.known |= Answer.bit(code);
        }
        got.pseudos = list;
    }
    if (w.missed) return false;
    const answer_at = &a.gathered.answers.items()[n];
    answer_at.* = got;
    @atomicStore(u32, &answer_at.done, 1, .release);
    w.styled_ahead += 1;
    return true;
}

/// Whether a pseudo-element of an element of style `own` is styled
/// ahead (`named` where a rule names it): `::before` and `::after`
/// of each, as each is asked for them; `::marker` of a list item;
/// the pseudo-elements of a field, a file field, a details and an
/// element in the top layer only of those - a sheet may name them
/// for every element, as the UA's does, and styled for every element
/// no caller asks, they cost more than styling ahead saves -; any
/// other where a rule names it. One not styled ahead is worked out
/// where it is asked (`stylePseudo`).
pub fn askable(pseudo: css.Pseudo, named: bool, own: *const css.Style, node: *const Gathered.Node) bool {
    const state = node.given.state;
    return switch (pseudo) {
        .before, .after => true,
        .marker => own.box.display.list_item,
        .placeholder => named and (isHtml(node.kept, "input") or isHtml(node.kept, "textarea")),
        .file_selector_button => named and isHtml(node.kept, "input"),
        .details_content => named and isHtml(node.kept, "details"),
        .backdrop => named and (state.modal or state.popover_open or state.fullscreen),
        // A scroll bar's parts (1.49) are asked with the part's states
        // the caller sets, never ahead.
        .webkit_scrollbar, .webkit_scrollbar_button, .webkit_scrollbar_track, .webkit_scrollbar_track_piece, .webkit_scrollbar_thumb, .webkit_scrollbar_corner, .webkit_resizer => false,
        else => named,
    };
}

pub fn isHtml(kept: *const element.Element, name: []const u8) bool {
    return std.mem.eql(u8, kept.name, name) and std.mem.eql(u8, kept.namespace, element.html_namespace);
}

/// What runs the helpers of a cascade that styles ahead: exec's workers
/// in the library (`PostWork`), the host's threads in a test or a tool
/// (`threads.zig`).
pub const Helpers = struct {
    context: ?*anyopaque = null,
    /// How many tasks may run at once (exec's `CoreCount()`): the most
    /// walks `Settings.workers` is taken for.
    cores: u32 = 1,
    /// `count` helpers started, each calling `run(arg)` once on a task
    /// of its own: how many were.
    startFn: *const fn (context: ?*anyopaque, count: u32, run: *const fn (arg: *anyopaque) void, arg: *anyopaque) u32,
    /// Returns once every helper started has returned from `run`.
    waitFn: *const fn (context: ?*anyopaque) void,
    /// The memory helper `index` (from 1) styles in, one task's: kept by
    /// the caller for the next call; null without it.
    memoryFn: *const fn (context: ?*anyopaque, index: u32) ?Memory,
    /// What the kept tables are added to under while the helpers run.
    lock: intern.Lock,
};

/// A gathered element's element as the walk after `styleAhead` takes
/// it: its place, flags and sizes as it was gathered, its declarations,
/// transitions and times as the caller hands them now.
pub fn mergedOf(n: *const Gathered.Node, given: *const css.Element) css.Element {
    var e = n.given;
    e.style = given.style;
    e.hints = given.hints;
    e.transitions = given.transitions;
    e.time = given.time;
    e.animation_time_count = given.animation_time_count;
    e.animation_times = given.animation_times;
    e.flags.starting_style = given.flags.starting_style;
    return e;
}

/// What was styled ahead for a gathered element.
pub const Answer = struct {
    /// Set - last, with release - once the rest is.
    done: u32 = 0,
    style: ?*const css.Style = null,
    customs: *const CustomMap = &cascade_custom.empty_customs,
    /// Its level's `unvisited` and `inheritable` (1.48).
    unvisited: ?*const css.Style = null,
    inheritable: ?*const css.Style = null,
    /// The pseudo-elements its rules name, by code (`1 << code`).
    named: u64 = 0,
    /// Those whose `stylePseudo` is known, by code.
    known: u64 = 0,
    /// Their styles, by `css.Pseudo`; null where none is not null.
    pseudos: ?*const [pseudo_count]?*const css.Style = null,
    /// The rules of its `::first-line` and `::first-letter`.
    firsts: []const Matched = &.{},

    fn bit(code: u8) u64 {
        return @as(u64, 1) << @intCast(code);
    }

    pub fn knows(a: *const Answer, code: u8) bool {
        return a.known & bit(code) != 0;
    }

    pub fn pseudoOf(a: *const Answer, code: u8) ?*const css.Style {
        const list = a.pseudos orelse return null;
        return list[code - 1];
    }

    /// `styleOver` of a pseudo-element over the element's own style,
    /// where it is known: `stylePseudo`'s where a rule names it, null
    /// where none does or it is one `styleOver` gives none of. Null where
    /// it is not known.
    pub fn over(a: *const Answer, which: css.Pseudo) ??*const css.Style {
        const code: u8 = @intCast(@intFromEnum(which) + 1);
        switch (which) {
            // A cue's root is always a style, as `stylePseudo` has it.
            .before, .after, .cue => {},
            .selection, .target_text, .first_line, .first_letter => if (a.named & bit(code) == 0) return @as(?*const css.Style, null),
            else => return @as(?*const css.Style, null),
        }
        if (!a.knows(code)) return null;
        return a.pseudoOf(code);
    }
};

/// The elements a walk that gathers saw (`Cascade.gather`), in its
/// order: each kept, with the element as it was handed and where it
/// stands; and the walk's steps, for the helpers to walk them again.
pub const Gathered = struct {
    const Node = struct {
        /// Its strings copied: what the selectors of every walk see.
        kept: *element.Element,
        /// As the caller handed it; its strings are not read.
        given: css.Element,
        /// Its enter in `events`, and the event after its leave.
        event: u32,
        end: u32 = 0,
        /// The node it was entered in; `none` at the top of the document
        /// or of a shadow tree.
        parent: u32,
        /// Its place among its parent's kids, or the top elements'.
        slot: u32 = 0,
        /// Its kids: `kids[first_kid..][0..kid_count]`.
        first_kid: u32 = 0,
        kid_count: u32 = 0,
        /// The elements of its subtree, itself among them.
        size: u32 = 1,
        depth: u32,
        in_shadow: bool,
        /// In no shadow tree, with none entered among its children: its
        /// children may be styled by other walks.
        plain: bool,
    };

    const Kind = enum(u8) { enter, leave, enter_shadow, leave_shadow };

    /// The chunks the elements are kept in (`stack`): large, so that a
    /// memory that keeps the small blocks it cuts until it goes - the
    /// library's cascade heap - takes them from exec, and `release` gives
    /// them back there: some hundred bytes an element (1.30).
    pub const piece = 64 * 1024;
    const Event = struct { kind: Kind, at: u32 };

    nodes: List(Node) = .{},
    answers: List(Answer) = .{},
    events: List(Event) = .{},
    /// The styles shadow trees were entered with (`enter_shadow`'s).
    hosts: List(?*const css.Style) = .{},
    /// The nodes by `css.Element.order`; `none` where none is.
    by_order: List(u32) = .{},
    /// The node open at each depth of the walk; `none` where none is.
    open: List(u32) = .{},
    kids: List(u32) = .{},
    /// The document's top elements: the kids of no node.
    tops: List(u32) = .{},
    /// Where the elements are kept.
    stack: Stack,
    /// No shadow tree was entered at the top: the top elements may be
    /// styled by several walks.
    top_plain: bool = true,
    /// An element or a shadow tree could not be gathered: nothing is
    /// styled ahead.
    broken: bool = false,
    /// How many elements were gathered before the room was given back
    /// (`release`).
    expect: usize = 0,

    pub fn deinit(g: *Gathered, m: Memory) void {
        g.nodes.deinit(m);
        g.answers.deinit(m);
        g.events.deinit(m);
        g.hosts.deinit(m);
        g.by_order.deinit(m);
        g.open.deinit(m);
        g.kids.deinit(m);
        g.tops.deinit(m);
        g.stack.deinit();
    }

    /// Every list's room given back and the stack's, as many elements as
    /// were gathered remembered.
    fn release(g: *Gathered, m: Memory) void {
        const expect = if (g.nodes.len > 0) g.nodes.len else g.expect;
        const backing = g.stack.backing;
        const size = g.stack.piece;
        g.deinit(m);
        g.* = .{ .stack = .{ .backing = backing, .piece = size }, .expect = expect };
    }

    /// Room for as many elements as were gathered last, taken at once
    /// and no more, rather than grown to by doubling; without it, grown
    /// to as before.
    fn reserveExpected(g: *Gathered, m: Memory) void {
        if (g.expect == 0) return;
        _ = g.nodes.reserveExact(m, g.expect);
        _ = g.answers.reserveExact(m, g.expect);
        _ = g.events.reserveExact(m, g.expect * 2);
        _ = g.by_order.reserveExact(m, g.expect);
    }

    fn clear(g: *Gathered) void {
        g.nodes.clear();
        g.answers.clear();
        g.events.clear();
        g.hosts.clear();
        g.by_order.clear();
        g.open.clear();
        g.kids.clear();
        g.tops.clear();
        g.stack.release(.{ .chunk = 0, .used = 0 });
        g.top_plain = true;
        g.broken = false;
    }

    /// The event recorded, where there is room for it; else nothing is
    /// styled ahead.
    fn record(g: *Gathered, m: Memory, kind: Kind, at: u32) void {
        if (!g.events.append(m, .{ .kind = kind, .at = at })) g.broken = true;
    }

    /// The kids of each node and the top elements listed, once the walk
    /// is over.
    fn finish(g: *Gathered, m: Memory) bool {
        const nodes = g.nodes.items();
        g.kids.clear();
        g.tops.clear();
        if (!g.kids.reserve(m, nodes.len) or !g.tops.reserve(m, nodes.len)) return false;
        for (nodes) |*n| n.kid_count = 0;
        for (nodes) |*n| {
            if (n.parent != none) {
                nodes[n.parent].kid_count += 1;
            } else if (n.depth == 0 and !n.in_shadow) {
                n.slot = @intCast(g.tops.len);
                _ = g.tops.append(m, @intCast(n - nodes.ptr));
            }
        }
        var first: u32 = 0;
        for (nodes) |*n| {
            n.first_kid = first;
            first += n.kid_count;
            n.kid_count = 0;
        }
        g.kids.len = first;
        const kids = g.kids.items();
        for (nodes, 0..) |*n, i| {
            if (n.parent == none) continue;
            const p = &nodes[n.parent];
            n.slot = p.kid_count;
            kids[p.first_kid + p.kid_count] = @intCast(i);
            p.kid_count += 1;
        }
        return true;
    }

    pub fn kidsOf(g: *const Gathered, n: u32) []const u32 {
        if (n == none) return g.tops.items();
        const node = &g.nodes.items()[n];
        return g.kids.items()[node.first_kid..][0..node.kid_count];
    }
};

/// The font hook as the walks that style ahead ask it: answered on the
/// caller's task alone, one call at a time - a helper asks the caller
/// and waits -, each font's measures once.
pub const FontDesk = struct {
    real: ?*const css.FontHook = null,
    /// The caller's walk's hook, and the helpers'.
    here: css.FontHook = .{ .function = askHere },
    helper: css.FontHook = .{ .function = askCaller },
    /// The measures asked so far, the last first: read without a lock.
    known: ?*Known = null,
    /// What the helpers ask, under the lock.
    asked: ?*Request = null,
    waiting: u32 = 0,
    lock: ?*const intern.Lock = null,
    table: ?Memory = null,

    const Known = struct {
        font: css.Font,
        size: f32,
        metrics: css.FontMetrics,
        ok: bool,
        next: ?*Known,
    };

    const Request = struct {
        font: *const css.Font,
        size: f32,
        metrics: css.FontMetrics = .{},
        ok: bool = false,
        done: u32 = 0,
        next: ?*Request = null,
    };

    fn forget(d: *FontDesk) void {
        var at = d.known;
        while (at) |k| {
            at = k.next;
            d.table.?.destroy(Known, k);
        }
        d.known = null;
    }

    /// What was asked for `font` at `size` in a language of `script`
    /// (1.37).
    fn find(d: *const FontDesk, font: *const css.Font, size: f32, script: css.FontScript) ?*const Known {
        var at = @atomicLoad(?*Known, &d.known, .acquire);
        while (at) |k| : (at = k.next) {
            if (k.size == size and k.metrics.script == script and intern.equal(css.Font, &k.font, font)) return k;
        }
        return null;
    }

    /// The real hook asked, its answer kept.
    fn answer(d: *FontDesk, font: *const css.Font, size: f32, metrics: *css.FontMetrics) bool {
        if (d.find(font, size, metrics.script)) |k| {
            metrics.* = k.metrics;
            return k.ok;
        }
        const real = d.real orelse return false;
        var got = metrics.*;
        const ok = real.function(real, font, size, &got);
        // What it was asked for kept, whatever the hook wrote (1.37).
        got.script = metrics.script;
        metrics.* = got;
        const k = d.table.?.create(Known) orelse return ok;
        k.* = .{ .font = font.*, .size = size, .metrics = got, .ok = ok, .next = null };
        const lock = d.lock.?;
        lock.acquire();
        k.next = d.known;
        @atomicStore(?*Known, &d.known, k, .release);
        lock.release();
        return ok;
    }

    fn askHere(hook: *const css.FontHook, font: *const css.Font, size: f32, metrics: *css.FontMetrics) callconv(.c) bool {
        const d: *FontDesk = @constCast(@fieldParentPtr("here", hook));
        return d.answer(font, size, metrics);
    }

    fn askCaller(hook: *const css.FontHook, font: *const css.Font, size: f32, metrics: *css.FontMetrics) callconv(.c) bool {
        const d: *FontDesk = @constCast(@fieldParentPtr("helper", hook));
        if (d.find(font, size, metrics.script)) |k| {
            metrics.* = k.metrics;
            return k.ok;
        }
        var request = Request{ .font = font, .size = size, .metrics = metrics.* };
        const lock = d.lock.?;
        lock.acquire();
        request.next = d.asked;
        d.asked = &request;
        _ = @atomicRmw(u32, &d.waiting, .Add, 1, .release);
        lock.release();
        while (@atomicLoad(u32, &request.done, .acquire) == 0) std.atomic.spinLoopHint();
        metrics.* = request.metrics;
        return request.ok;
    }

    /// What the helpers asked answered: on the caller's task.
    fn serve(d: *FontDesk) void {
        if (@atomicLoad(u32, &d.waiting, .acquire) == 0) return;
        const lock = d.lock.?;
        lock.acquire();
        var at = d.asked;
        d.asked = null;
        lock.release();
        while (at) |r| {
            at = r.next;
            r.ok = d.answer(r.font, r.size, &r.metrics);
            _ = @atomicRmw(u32, &d.waiting, .Sub, 1, .monotonic);
            @atomicStore(u32, &r.done, 1, .release);
        }
    }
};

/// Some of a node's kids, and the elements below them, for a walk to
/// style: the walk opens the way down to `parent` as it was styled, its
/// kids before `first` the siblings before, and walks `events[from..to]`.
pub const Job = struct { parent: u32, first: u32, from: u32, to: u32 };

/// A helper's walk, kept by the cascade for the next `styleAhead`.
pub const Worker = struct {
    arena: intern.Arena,
    walk: Walk,
};

/// What `styleAhead` works with (1.30): the elements gathered, what was
/// styled ahead for them, and the queue the walks take their work from.
pub const Ahead = struct {
    gathered: Gathered,
    /// A walk that gathers is open: `enter` keeps the elements.
    gathering: bool = false,
    /// The walk after `styleAhead`: `enter` answers what was styled
    /// ahead.
    answering: bool = false,
    /// Every element answered is styled again in the walk and held
    /// against what was styled ahead, which is answered nowhere (a test
    /// aid, as `Cascade.shortcuts`).
    check: bool = false,
    /// How many answers were held against the walk's, and how many were
    /// not the same.
    checked: usize = 0,
    mismatches: usize = 0,
    /// The queue's jobs, room for every one made before the walks begin.
    jobs: List(Job) = .{},
    queue: Queue = .{},
    /// The walks styling, the caller's among them.
    walks: u32 = 1,
    /// The elements styled.
    styled: u32 = 0,
    /// A node with more elements below it than this hands its kids out
    /// to the queue.
    grain: u32 = std.math.maxInt(u32),
    /// The pseudo-elements styled with each element (`CSSA_Pseudos`).
    pseudos: u32 = default_pseudos,
    /// The document's root's style the walk would have had at its
    /// beginning.
    root_style: ?*const css.Style = null,
    lock: ?intern.Lock = null,
    spin: intern.SpinLock = .{},
    desk: FontDesk = .{},

    /// What the walks write as they take jobs and push them, on cache
    /// lines of its own: a walk waiting for a job reads `next` and `len`
    /// over and over, without the lock, and its reads must not take the
    /// lines from the walks that style.
    const Queue = extern struct {
        apart: [64]u8 = @splat(0),
        /// The next job taken, and how many were pushed: changed under
        /// the lock.
        next: usize = 0,
        len: usize = 0,
        /// The jobs not done yet.
        pending: u32 = 0,
        /// The helpers that have taken a walk.
        joined: u32 = 0,
        apart_too: [64]u8 = @splat(0),
    };

    /// The node of an element the walk after `styleAhead` is handed.
    pub fn nodeOf(a: *const Ahead, order: u32) ?u32 {
        if (!a.answering) return null;
        const list = a.gathered.by_order.items();
        if (order >= list.len) return null;
        const n = list[order];
        return if (n == none) null else n;
    }

    pub fn compare(a: *Ahead, answered: ?*const css.Style, fresh: ?*const css.Style) void {
        a.checked += 1;
        if (answered != fresh) a.mismatches += 1;
    }

    /// The next job, null where none is queued: whether one is, read
    /// first without the lock, so that a walk that waits for one does
    /// not hold up those that push.
    fn take(a: *Ahead) ?Job {
        const q = &a.queue;
        if (@atomicLoad(usize, &q.next, .monotonic) >= @atomicLoad(usize, &q.len, .acquire)) return null;
        const lock = &a.lock.?;
        lock.acquire();
        defer lock.release();
        if (q.next == q.len) return null;
        const job = a.jobs.room[q.next];
        @atomicStore(usize, &q.next, q.next + 1, .monotonic);
        return job;
    }

    /// A job queued, under the lock: the room for every one was made
    /// before the walks began.
    fn pushLocked(a: *Ahead, job: Job) void {
        const q = &a.queue;
        a.jobs.room[q.len] = job;
        _ = @atomicRmw(u32, &q.pending, .Add, 1, .monotonic);
        @atomicStore(usize, &q.len, q.len + 1, .release);
    }

    fn push(a: *Ahead, job: Job) void {
        const lock = &a.lock.?;
        lock.acquire();
        defer lock.release();
        a.pushLocked(job);
    }

    /// The kids of `parent` from `first` to `last` handed out in jobs of
    /// about `grain` elements each.
    fn pushKids(a: *Ahead, parent: u32, first: usize, last: usize) void {
        if (first >= last) return;
        const g = &a.gathered;
        const kids = g.kidsOf(parent);
        const nodes = g.nodes.items();
        const lock = &a.lock.?;
        lock.acquire();
        defer lock.release();
        var start = first;
        var size: u32 = 0;
        for (first..last) |k| {
            size += nodes[kids[k]].size;
            if (size < a.grain and k + 1 < last) continue;
            a.pushLocked(.{ .parent = parent, .first = @intCast(start), .from = nodes[kids[start]].event, .to = nodes[kids[k]].end });
            start = k + 1;
            size = 0;
        }
    }
};
